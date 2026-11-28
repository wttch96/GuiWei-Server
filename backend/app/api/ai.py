"""AI 对话 / 状态 / 余额 / 工具清单 / 会话历史。"""
from flask import Blueprint, g, request

from app.schemas.common import parse_body
from app.schemas.storage import ChatIn, PromptUpdateIn
from app.services import ai_service, prompt_service, speech_service
from app.tools import get_tools
from app.utils.errors import ApiError
from app.utils.responses import ok

bp = Blueprint("ai", __name__, url_prefix="/api/ai")


@bp.post("/chat")
def chat():
    body = parse_body(ChatIn)
    return ok(_run_chat(body.message, body.session_id))


def _run_chat(message: str, session_id: str | None) -> dict:
    g.source = "ai"  # 让工具产生的操作日志标记为 AI 来源
    result = ai_service.chat(message, session_id, user_id=g.admin.id, role=g.admin.role)
    if g.admin.role == "member":
        result["tool_calls"] = []
    return result


@bp.post("/chat/voice")
def voice_chat():
    if not ai_service.chat_configured():
        raise ApiError("请在服务端配置 DEEPSEEK_API_KEY 后使用语音对话", 503)
    text = speech_service.transcribe(request.files.get("file"))
    return ok({"text": text, "chat": _run_chat(text, request.form.get("session_id"))})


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
