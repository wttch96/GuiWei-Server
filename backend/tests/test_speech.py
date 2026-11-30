import json
from io import BytesIO
from threading import Event
from types import SimpleNamespace

import pytest
from flask import g
from langchain_core.messages import AIMessage, AIMessageChunk

from app.services import ai_service, speech_service


def _upload(client, auth, audio=b"recording", content_type="audio/mp4"):
    return client.post(
        "/api/ai/transcribe",
        data={"file": (BytesIO(audio), "voice", content_type)},
        headers=auth,
    )


def test_transcription_requires_authentication_and_optional_dependency(client, auth, monkeypatch):
    monkeypatch.setattr(speech_service, "find_spec", lambda _: None)
    assert _upload(client, {}).status_code == 401
    status = client.get("/api/ai/status", headers=auth).get_json()["data"]
    assert status["speech"] == {"installed": False, "max_seconds": 60}
    response = _upload(client, auth)
    assert response.status_code == 503
    assert "requirements-voice.txt" in response.get_json()["message"]


def test_transcription_validates_upload_before_loading_model(client, auth, monkeypatch):
    monkeypatch.setattr(speech_service, "MAX_BYTES", 16)
    assert client.post("/api/ai/transcribe", headers=auth).status_code == 422
    assert _upload(client, auth, audio=b"").status_code == 422
    assert _upload(client, auth, content_type="image/jpeg").status_code == 415
    assert _upload(client, auth, audio=b"x" * 17).status_code == 413


def test_transcription_returns_an_editable_draft_without_starting_chat(client, auth, app, monkeypatch):
    app.config["WHISPER_LANGUAGE"] = "auto"
    monkeypatch.setattr(speech_service, "find_spec", lambda _: object())
    audio_samples = object()

    def decode(content, audio_format):
        assert (content, audio_format) == (b"recording", "matroska")
        return audio_samples

    def transcribe(audio, *, language, vad_filter):
        assert audio is audio_samples
        assert language is None and vad_filter is True
        return iter([SimpleNamespace(text=" 把雨伞放到"), SimpleNamespace(text="储物间。 ")]), None

    monkeypatch.setattr(speech_service, "_decode", decode)
    monkeypatch.setattr(speech_service, "_model", lambda *_: SimpleNamespace(transcribe=transcribe))
    response = _upload(client, auth, content_type="audio/webm")
    assert response.status_code == 200
    assert response.get_json()["data"] == {"text": "把雨伞放到储物间。"}
    assert client.get("/api/ai/sessions", headers=auth).get_json()["data"] == []


@pytest.mark.parametrize(
    ("language", "detected", "original", "expected"),
    [
        ("zh", None, "請把水杯放回廚房", "请把水杯放回厨房"),
        ("auto", "zh", "請把水杯放回廚房", "请把水杯放回厨房"),
        ("auto", "ja", "東京の台所", "東京の台所"),
    ],
)
def test_only_chinese_transcripts_convert_to_simplified(
    client, auth, app, monkeypatch, language, detected, original, expected,
):
    pytest.importorskip("opencc")
    app.config["WHISPER_LANGUAGE"] = language
    monkeypatch.setattr(speech_service, "find_spec", lambda _: object())
    monkeypatch.setattr(speech_service, "_decode", lambda *_: object())
    model = SimpleNamespace(transcribe=lambda *_args, **_kwargs: (
        [SimpleNamespace(text=original)], SimpleNamespace(language=detected),
    ))
    monkeypatch.setattr(speech_service, "_model", lambda *_: model)
    response = _upload(client, auth)
    assert response.status_code == 200
    assert response.get_json()["data"]["text"] == expected


def test_voice_chat_sends_transcript_in_the_requested_session(client, auth, app, monkeypatch):
    app.config["DEEPSEEK_API_KEY"] = "sk-test"
    spoken = "请列出现在有哪些房间"
    account_id = client.get("/api/auth/me", headers=auth).json["data"]["id"]
    assert client.put(
        f"/api/auth/users/{account_id}", headers=auth,
        json={"username": "admin", "nickname": "阿雨", "household_role": "女主人"},
    ).status_code == 200

    def transcribe(upload):
        assert upload.read() == b"recording"
        return spoken

    class Model:
        def bind_tools(self, _):
            return self

        def invoke(self, messages):
            assert g.source == "ai"
            assert all(value in messages[0].content for value in ("admin", "阿雨", "女主人"))
            assert messages[-1].content == spoken
            return AIMessage(content="查询完成。")

    monkeypatch.setattr(speech_service, "transcribe", transcribe)
    monkeypatch.setattr(ai_service, "_build_llm", Model)
    response = client.post(
        "/api/ai/chat/voice",
        data={"file": (BytesIO(b"recording"), "voice.m4a"), "session_id": "ongoing"},
        headers=auth,
    )
    assert response.status_code == 200
    result = response.get_json()["data"]
    assert result["text"] == spoken
    assert result["chat"]["session_id"] == "ongoing"
    assert result["chat"]["reply"] == "查询完成。"
    history = client.get("/api/ai/sessions/ongoing/messages", headers=auth).get_json()["data"]
    assert [(row["role"], row["content"]) for row in history] == [
        ("user", spoken), ("assistant", "查询完成。"),
    ]


def test_voice_stream_sends_progress_before_transcript_and_reply(client, auth, app, monkeypatch):
    app.config["DEEPSEEK_API_KEY"] = "sk-test"
    ready = Event()

    def transcribe(upload):
        assert upload.read() == b"recording"
        assert ready.wait(3)
        return "请盘点雨伞"

    class Model:
        def bind_tools(self, _):
            return self

        def stream(self, messages, *, stream_usage):
            assert stream_usage and messages[-1].content == "请盘点雨伞"
            yield AIMessageChunk(content="收到，")
            yield AIMessageChunk(content="正在盘点。")

    monkeypatch.setattr(speech_service, "transcribe", transcribe)
    monkeypatch.setattr(ai_service, "_build_llm", Model)
    response = client.post(
        "/api/ai/chat/voice/stream",
        data={"file": (BytesIO(b"recording"), "voice.m4a", "audio/mp4"), "session_id": "streamed"},
        headers=auth, buffered=False,
    )
    assert response.mimetype == "application/x-ndjson"
    with response:
        chunks = iter(response.response)
        try:
            assert json.loads(next(chunks)) == {"type": "sent", "session_id": "streamed"}
            assert json.loads(next(chunks)) == {"type": "parsing"}
        finally:
            ready.set()
        events = [json.loads(chunk) for chunk in chunks if chunk.strip()]

    assert [event["type"] for event in events] == ["parsed", "thinking", "delta", "delta", "done"]
    assert events[0]["text"] == "请盘点雨伞"
    assert events[-1]["chat"]["reply"] == "收到，正在盘点。"
    history = client.get("/api/ai/sessions/streamed/messages", headers=auth).json["data"]
    assert [row["content"] for row in history] == ["请盘点雨伞", "收到，正在盘点。"]


def test_voice_stream_parse_failure_does_not_start_ai_reply(client, auth):
    response = client.post("/api/ai/chat/voice/stream", data={"session_id": "invalid-voice"}, headers=auth)
    events = [json.loads(line) for line in response.data.splitlines() if line.strip()]
    assert [event["type"] for event in events] == ["sent", "parsing", "parse_failed"]
    assert events[-1]["status"] == 422 and events[-1]["message"]
    assert client.get("/api/ai/sessions/invalid-voice/messages", headers=auth).json["data"] == []
