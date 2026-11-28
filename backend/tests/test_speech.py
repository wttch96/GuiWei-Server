from io import BytesIO
from types import SimpleNamespace

from flask import g
from langchain_core.messages import AIMessage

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


def test_voice_chat_sends_transcript_in_the_requested_session(client, auth, app, monkeypatch):
    app.config["DEEPSEEK_API_KEY"] = "sk-test"
    spoken = "请列出现在有哪些房间"

    def transcribe(upload):
        assert upload.read() == b"recording"
        return spoken

    class Model:
        def bind_tools(self, _):
            return self

        def invoke(self, messages):
            assert g.source == "ai"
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
