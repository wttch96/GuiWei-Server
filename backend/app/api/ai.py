"""AI 对话 / 状态 / 余额 / 工具清单 / 会话历史。"""
from io import BytesIO
from queue import Empty, SimpleQueue
from threading import BoundedSemaphore, Thread
from uuid import uuid4

from flask import Blueprint, Response, current_app, g, request
from werkzeug.datastructures import FileStorage

from app.extensions import db
from app.models import Admin
from app.schemas.common import parse_body
from app.schemas.storage import ChatIn, PromptUpdateIn
from app.services import ai_service, log_service, prompt_service, speech_service
from app.tools import get_tools
from app.utils.errors import ApiError
from app.utils.responses import ok
from app.utils.serialize import dumps

bp = Blueprint("ai", __name__, url_prefix="/api/ai")
_stream_slots = BoundedSemaphore(4)


@bp.post("/chat")
def chat():
    body = parse_body(ChatIn)
    return ok(_run_chat(body.message, body.session_id))


def _run_chat(message: str, session_id: str | None) -> dict:
    g.source = "ai"  # 让工具产生的操作日志标记为 AI 来源
    result = ai_service.chat(message, session_id, user=g.admin)
    if g.admin.role == "member":
        result["tool_calls"] = []
    return result


@bp.post("/chat/voice")
def voice_chat():
    if not ai_service.chat_configured():
        raise ApiError("请在服务端配置 DEEPSEEK_API_KEY 后使用语音对话", 503)
    text = speech_service.transcribe(request.files.get("file"))
    return ok({"text": text, "chat": _run_chat(text, request.form.get("session_id"))})


@bp.post("/chat/stream")
def chat_stream():
    body = parse_body(ChatIn)
    return _stream(body.session_id, message=body.message)


@bp.post("/chat/voice/stream")
def voice_chat_stream():
    upload = request.files.get("file")
    recording = None
    if upload is not None:
        # Flask closes uploaded files when the request returns its streaming response.
        recording = FileStorage(
            BytesIO(upload.stream.read(speech_service.MAX_BYTES + 1)),
            filename="voice", content_type=upload.content_type,
        )
    return _stream(request.form.get("session_id"), recording=recording)


def _stream(session_id: str | None, *, message: str | None = None, recording=None):
    if not _stream_slots.acquire(blocking=False):
        raise ApiError("助手正在处理其他消息，请稍后重试", 429)
    g.source = "ai"
    app = current_app._get_current_object()
    account_id, version = g.admin.id, g.admin.session_version
    sid = ai_service.normalize_session(session_id)
    events = SimpleQueue()

    def produce():
        try:
            with app.app_context():
                parsing = False
                try:
                    account = db.session.get(Admin, account_id)
                    if account is None or account.is_disabled or account.session_version != version:
                        raise ApiError("登录状态已失效，请重新登录", 401)
                    log_service.set_actor(account)
                    g.source = "ai"
                    with ai_service.session_operation(sid, account_id):
                        events.put({"type": "sent", "session_id": sid})
                        text = message
                        if text is None:
                            parsing = True
                            events.put({"type": "parsing"})
                            text = speech_service.transcribe(recording)
                            events.put({"type": "parsed", "text": text})
                            parsing = False
                        events.put({"type": "thinking"})
                        for event in ai_service.chat_events(text, sid, user=account):
                            if event["type"] == "done" and account.role == "member":
                                event["chat"]["tool_calls"] = []
                            events.put(event)
                except Exception as exc:
                    db.session.rollback()
                    status = exc.status if isinstance(exc, ApiError) else 500
                    if isinstance(exc, ApiError) and (parsing or status < 500):
                        reason = exc.message
                    else:
                        reason = "助手暂时没能完成，请稍后查看会话或重试。"
                    ref = uuid4().hex[:12]
                    events.put({"type": "parse_failed" if parsing else "error", "message": reason, "status": status})
                    try:
                        log_service.record(
                            "ai_stream_failed", "support",
                            detail={"ref": ref, "status": status, "reason": type(exc).__name__},
                        )
                        db.session.commit()
                    except Exception:
                        db.session.rollback()
                        app.logger.exception("未能登记 AI 对话故障 %s", ref)
        finally:
            events.put(None)
            _stream_slots.release()

    try:
        Thread(target=produce, name="guiwei-chat", daemon=True).start()
    except Exception:
        _stream_slots.release()
        raise

    def read_events():
        # 断连时服务端仍处理已接受的消息，避免工具已经执行却丢失会话结果。
        while True:
            try:
                event = events.get(timeout=8)
            except Empty:
                yield "\n"
                continue
            if event is None:
                break
            yield dumps(event) + "\n"

    return Response(read_events(), mimetype="application/x-ndjson", headers={
        "Cache-Control": "no-cache, no-transform", "X-Accel-Buffering": "no",
    })


@bp.post("/transcribe")
def transcribe():
    return ok({"text": speech_service.transcribe(request.files.get("file"))})


@bp.get("/status")
def status():
    return ok(ai_service.status())


@bp.get("/balance")
def balance():
    """DeepSeek 账户剩余余额，?refresh=1 可跳过 60 秒缓存。"""
    force = request.args.get("refresh") in {"1", "true", "yes"}
    return ok(ai_service.balance(force=force))


@bp.get("/sessions")
def sessions():
    """会话列表：标题、消息数与累计 token。"""
    return ok(ai_service.list_sessions(g.admin.id))


@bp.get("/sessions/<session_id>/messages")
def session_messages(session_id: str):
    rows = ai_service.get_messages(session_id[:64], g.admin.id)
    if g.admin.role == "member":
        for row in rows:
            row["tool_trace"] = []
    return ok(rows)


@bp.delete("/sessions/<session_id>")
def delete_session(session_id: str):
    return ok(ai_service.delete_session(session_id[:64], g.admin.id))


@bp.get("/prompts")
def prompts():
    """可编辑的对话 / 识图提示词。"""
    return ok(prompt_service.list_prompts())


@bp.put("/prompts/<key>")
def update_prompt(key: str):
    body = parse_body(PromptUpdateIn)
    return ok(prompt_service.update_prompt(key, body.content))


@bp.post("/prompts/<key>/reset")
def reset_prompt(key: str):
    return ok(prompt_service.reset_prompt(key))


@bp.get("/tools")
def tools():
    payload = []
    for item in get_tools(g.admin.role):
        try:
            parameters = item.args_schema.model_json_schema() if item.args_schema else {}
        except Exception:
            parameters = {}
        payload.append(
            {
                "name": item.name,
                "description": item.description,
                "parameters": parameters,
            }
        )
    return ok(payload)
