"""AI 对话服务：LangChain ChatDeepSeek + 工具调用循环。

采用 LangChain Core 的 Tool / Message 原语手动驱动 tool-calling 循环，
不依赖 AgentExecutor 的版本差异，同时保留完整的工具调用轨迹。
"""
import json
import time
import uuid
from datetime import date
from contextlib import contextmanager
from threading import Lock

import requests
from flask import current_app

from app.extensions import db
from app.models import Admin, AiMessage
from app.services import prompt_service, vision_service, weather_service
from app.utils.errors import ApiError
from app.utils.serialize import dumps, iso, loads


def _today() -> str:
    return date.today().isoformat()


def chat_configured() -> bool:
    return bool(current_app.config.get("DEEPSEEK_API_KEY"))


def status() -> dict:
    from app.services import detection_service, speech_service

    cfg = current_app.config
    return {
        "chat_configured": chat_configured(),
        "model": cfg.get("DEEPSEEK_MODEL"),
        "api_base": cfg.get("DEEPSEEK_API_BASE") if chat_configured() else None,
        "max_iterations": cfg.get("AI_MAX_ITERATIONS"),
        "vision": vision_service.status(),
        "detection": detection_service.status(),
        "speech": speech_service.status(),
    }


# 余额查询结果短缓存，避免每次刷新页面都请求 DeepSeek
_BALANCE_TTL = 60
_balance_cache: dict = {"at": 0.0, "data": None}


def balance(force: bool = False) -> dict:
    """查询 DeepSeek 账户余额（GET /user/balance）。失败时返回带 error 的结果。"""
    if not chat_configured():
        return {
            "configured": False,
            "available": None,
            "currency": "CNY",
            "total": None,
            "error": "未配置 DEEPSEEK_API_KEY",
        }

    now = time.time()
    cached = _balance_cache["data"]
    if not force and cached and now - _balance_cache["at"] < _BALANCE_TTL:
        return cached

    cfg = current_app.config
    base = (cfg.get("DEEPSEEK_API_BASE") or "https://api.deepseek.com").rstrip("/")
    try:
        response = requests.get(
            f"{base}/user/balance",
            headers={"Authorization": f"Bearer {cfg['DEEPSEEK_API_KEY']}"},
            timeout=8,
        )
        response.raise_for_status()
        payload = response.json()
    except Exception as exc:
        data = {
            "configured": True,
            "available": None,
            "currency": "CNY",
            "total": None,
            "error": f"余额查询失败：{str(exc)[:120]}",
        }
        _balance_cache.update(at=now, data=data)
        return data

    infos = payload.get("balance_infos") or []
    primary = infos[0] if isinstance(infos, list) and infos else {}
    data = {
        "configured": True,
        "available": bool(payload.get("is_available")),
        "currency": primary.get("currency") or "CNY",
        "total": primary.get("total_balance"),
        "granted": primary.get("granted_balance"),
        "topped_up": primary.get("topped_up_balance"),
        "balances": infos if isinstance(infos, list) else [],
        "error": None,
    }
    _balance_cache.update(at=now, data=data)
    return data


def _empty_usage(include_steps: bool = False) -> dict:
    data = {
        "input_tokens": 0,
        "output_tokens": 0,
        "total_tokens": 0,
        "llm_calls": 0,
    }
    if include_steps:
        data["steps"] = []
    return data


def _merge_usage(target: dict, usage) -> dict:
    if not isinstance(usage, dict):
        return target
    for key in ("input_tokens", "output_tokens", "total_tokens", "llm_calls"):
        try:
            target[key] = target.get(key, 0) + int(usage.get(key) or 0)
        except (TypeError, ValueError):
            continue
    return target


def _extract_usage(ai_message) -> dict:
    """从 LangChain 返回消息中读取 token 用量，兼容两种元数据位置。"""
    usage = getattr(ai_message, "usage_metadata", None) or {}
    input_tokens = usage.get("input_tokens")
    output_tokens = usage.get("output_tokens")
    total_tokens = usage.get("total_tokens")
    if input_tokens is None and output_tokens is None and total_tokens is None:
        metadata = getattr(ai_message, "response_metadata", None) or {}
        token_usage = metadata.get("token_usage") or metadata.get("usage") or {}
        input_tokens = token_usage.get("prompt_tokens", token_usage.get("input_tokens"))
        output_tokens = token_usage.get(
            "completion_tokens", token_usage.get("output_tokens")
        )
        total_tokens = token_usage.get("total_tokens")

    def _int(value) -> int:
        try:
            return max(0, int(value or 0))
        except (TypeError, ValueError):
            return 0

    prompt = _int(input_tokens)
    completion = _int(output_tokens)
    total = _int(total_tokens) or prompt + completion
    return {
        "input_tokens": prompt,
        "output_tokens": completion,
        "total_tokens": total,
    }


def _build_llm():
    """独立出来便于测试替换。"""
    from langchain_deepseek import ChatDeepSeek

    cfg = current_app.config
    common = {
        "model": cfg["DEEPSEEK_MODEL"],
        "api_key": cfg["DEEPSEEK_API_KEY"],
        "temperature": cfg["DEEPSEEK_TEMPERATURE"],
        "max_tokens": 2048,
        "timeout": 90,
    }
    try:
        return ChatDeepSeek(api_base=cfg["DEEPSEEK_API_BASE"], **common)
    except TypeError:
        # 兼容不同版本的参数名
        return ChatDeepSeek(base_url=cfg["DEEPSEEK_API_BASE"], **common)


def _content_to_text(content) -> str:
    if content is None:
        return ""
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts: list[str] = []
        for part in content:
            if isinstance(part, str):
                parts.append(part)
            elif isinstance(part, dict):
                parts.append(str(part.get("text") or ""))
            else:
                parts.append(str(part))
        return "\n".join(p for p in parts if p)
    return str(content)


def _load_history(session_id: str, user_id: int) -> list:
    from langchain_core.messages import AIMessage as LcAIMessage
    from langchain_core.messages import HumanMessage

    limit = int(current_app.config.get("AI_HISTORY_LIMIT") or 20)
    rows = (
        AiMessage.query.filter_by(session_id=session_id, user_id=user_id)
        .order_by(AiMessage.id.desc())
        .limit(limit)
        .all()
    )
    messages = []
    for row in reversed(rows):
        if row.role == "user":
            messages.append(HumanMessage(content=row.content))
        elif row.role == "assistant" and row.content:
            messages.append(LcAIMessage(content=row.content))
    return messages


def get_messages(session_id: str, user_id: int) -> list[dict]:
    rows = (
        AiMessage.query.filter_by(session_id=session_id, user_id=user_id)
        .order_by(AiMessage.id.asc())
        .all()
    )
    payload = []
    for row in rows:
        data = row.to_dict()
        data["cards"] = (
            _extract_cards(data.get("tool_trace") or [])
            if row.role == "assistant"
            else []
        )
        payload.append(data)
    return payload


def session_usage(session_id: str, user_id: int) -> dict:
    rows = AiMessage.query.filter_by(
        session_id=session_id, user_id=user_id, role="assistant"
    ).all()
    total = _empty_usage()
    for row in rows:
        _merge_usage(total, loads(row.usage, None))
    return total


def list_sessions(user_id: int, limit: int = 100) -> list[dict]:
    """按会话聚合消息数、首条用户消息与 token 总量。"""
    rows = AiMessage.query.filter_by(user_id=user_id).order_by(AiMessage.id.asc()).all()
    groups: dict[str, dict] = {}
    for row in rows:
        entry = groups.get(row.session_id)
        if entry is None:
            entry = {
                "session_id": row.session_id,
                "title": "",
                "preview": "",
                "created_at": iso(row.created_at),
                "updated_at": iso(row.updated_at),
                "message_count": 0,
                "user_messages": 0,
                "usage": _empty_usage(),
            }
            groups[row.session_id] = entry
        entry["message_count"] += 1
        entry["updated_at"] = iso(row.updated_at)
        entry["preview"] = (row.content or "").strip()[:80]
        if row.role == "user":
            entry["user_messages"] += 1
            if not entry["title"]:
                entry["title"] = (row.content or "").strip()[:60] or "未命名会话"
        elif row.role == "assistant":
            _merge_usage(entry["usage"], loads(row.usage, None))

    sessions = sorted(
        groups.values(), key=lambda item: item["updated_at"] or "", reverse=True
    )
    for entry in sessions:
        if not entry["title"]:
            entry["title"] = "未命名会话"
    return sessions[: max(1, int(limit or 100))]


def delete_session(session_id: str, user_id: int) -> dict:
    sid = (session_id or "")[:64]
    with session_operation(sid, user_id):
        deleted = AiMessage.query.filter_by(session_id=sid, user_id=user_id).delete(
            synchronize_session=False
        )
        db.session.commit()
    if not deleted:
        raise ApiError("会话不存在", 404)
    return {"session_id": sid, "deleted": deleted}


# 这些工具的 data 直接就是一件物品；列表类工具则从 data.items 中提取。
ITEM_CARD_TOOLS = {"get_item", "create_item", "update_item", "move_item", "set_item_tags"}
ITEM_LIST_TOOLS = {"search_items", "global_search"}
ITEM_CARD_LIMIT = 8


def _item_card(item: dict) -> dict | None:
    """把物品序列化结果压缩成前端卡片需要的字段。"""
    if not isinstance(item, dict) or not item.get("id") or not item.get("name"):
        return None
    category = item.get("category")
    photo = item.get("primary_photo")
    tags = item.get("tags") or []
    return {
        "id": item["id"],
        "name": item["name"],
        "description": (item.get("description") or item.get("ai_summary") or "").strip()[:200],
        "location_path": item.get("location_path") or "",
        "category": category.get("name") if isinstance(category, dict) else category,
        "tags": [
            tag.get("name") if isinstance(tag, dict) else str(tag) for tag in tags
        ][:8],
        "quantity": item.get("quantity", 1),
        "unit": item.get("unit", "件"),
        "status": item.get("status") or "",
        "status_label": item.get("status_label") or "",
        "primary_photo": photo if isinstance(photo, dict) else None,
    }


def _extract_cards(trace: list[dict]) -> list[dict]:
    """从工具调用结果中提取物品卡片，去重并限制数量。"""
    cards: list[dict] = []
    seen: set[int] = set()
    for call in trace or []:
        if not isinstance(call, dict):
            continue
        result = call.get("result")
        if not isinstance(result, dict) or not result.get("ok"):
            continue
        data = result.get("data")
        if not isinstance(data, dict):
            continue
        tool = call.get("tool")
        if tool in ITEM_CARD_TOOLS:
            raw_items = [data]
        elif tool in ITEM_LIST_TOOLS:
            raw_items = data.get("items") or []
        else:
            continue
        if not isinstance(raw_items, list):
            continue
        for raw in raw_items:
            card = _item_card(raw)
            if not card or card["id"] in seen:
                continue
            seen.add(card["id"])
            cards.append(card)
            if len(cards) >= ITEM_CARD_LIMIT:
                return cards
    return cards


_sessions_lock = Lock()
_active_sessions: set[tuple[int, str]] = set()


def normalize_session(session_id: str | None) -> str:
    return (session_id or uuid.uuid4().hex)[:64]


@contextmanager
def session_operation(session_id: str, user_id: int):
    key = (user_id, session_id)
    with _sessions_lock:
        if key in _active_sessions:
            raise ApiError("此会话正在处理上一条消息", 409)
        _active_sessions.add(key)
    try:
        yield
    finally:
        with _sessions_lock:
            _active_sessions.remove(key)


def chat(message: str, session_id: str | None, *, user: Admin) -> dict:
    sid = normalize_session(session_id)
    with session_operation(sid, user.id):
        for event in chat_events(message, sid, user=user, streaming=False):
            if event["type"] == "done":
                return event["chat"]


def chat_events(message: str, session_id: str, *, user: Admin, streaming: bool = True):
    from langchain_core.messages import HumanMessage, SystemMessage, ToolMessage

    from app.tools import get_tools

    message = (message or "").strip()
    if not message:
        raise ApiError("消息不能为空")
    if not chat_configured():
        raise ApiError(
            "未配置 DEEPSEEK_API_KEY。请在 backend/.env 中填写后重启服务。", 503
        )
    if len(message) > 4000:
        raise ApiError("单条消息不能超过 4000 字", 422)

    user_id = user.id
    role = user.role
    tools = get_tools(role)
    tool_map = {tool.name: tool for tool in tools}

    system_prompt = prompt_service.get_chat_prompt(user, today=_today(), weather=weather_service.prompt_context())
    if role == "member":
        system_prompt += (
            "\n当前是家庭成员模式。用日常语言简洁回答，不展示工具名、调用细节或服务配置。"
            "只能使用本轮提供的工具。遇到管理操作，说明需要管理员处理，不要假装已完成。"
        )
    messages = [
        SystemMessage(content=system_prompt),
        *_load_history(session_id, user_id),
        HumanMessage(content=message),
    ]

    bound = _build_llm().bind_tools(tools)
    trace: list[dict] = []
    final = ""
    max_iterations = int(current_app.config.get("AI_MAX_ITERATIONS") or 8)
    usage_total = _empty_usage(include_steps=True)

    try:
        for step in range(max_iterations):
            if streaming:
                ai_message = None
                for chunk in bound.stream(messages, stream_usage=True):
                    ai_message = chunk if ai_message is None else ai_message + chunk
                    if text := _content_to_text(chunk.content):
                        yield {"type": "delta", "text": text}
                if ai_message is None:
                    raise RuntimeError("模型没有返回消息")
            else:
                ai_message = bound.invoke(messages)
            step_usage = _extract_usage(ai_message)
            _merge_usage(usage_total, step_usage)
            usage_total["llm_calls"] += 1
            usage_total["steps"].append(dict(step_usage))
            messages.append(ai_message)
            tool_calls = getattr(ai_message, "tool_calls", None) or []
            if not tool_calls:
                final = _content_to_text(ai_message.content)
                break
            if streaming:
                yield {"type": "working"}
            for call in tool_calls:
                name = call.get("name") or ""
                args = call.get("args") or {}
                tool = tool_map.get(name)
                if not tool:
                    output = dumps({"ok": False, "error": f"未知工具：{name}"})
                else:
                    try:
                        output = tool.invoke(args)
                    except Exception as exc:  # 工具异常交还给模型自行处理
                        output = dumps({"ok": False, "error": str(exc)})
                    if not isinstance(output, str):
                        output = dumps(output)
                trace.append(
                    {
                        "tool": name,
                        "args": args,
                        "step": step + 1,
                        "usage": dict(step_usage),
                        "result": loads(output, output),
                    }
                )
                messages.append(
                    ToolMessage(
                        content=output,
                        tool_call_id=call.get("id") or f"call_{len(trace)}",
                        name=name,
                    )
                )
            if streaming:
                yield {"type": "thinking"}
        else:
            final = "已达到最大工具调用轮数，操作可能没有全部完成。请拆分需求后重试。"
    except Exception as exc:
        raise ApiError(f"AI 调用失败：{str(exc)[:500]}", 502) from exc

    if not final:
        final = "已完成。"

    db.session.add(
        AiMessage(session_id=session_id, user_id=user_id, role="user", content=message, tool_trace="")
    )
    db.session.add(
        AiMessage(
            session_id=session_id,
            user_id=user_id,
            role="assistant",
            content=final,
            tool_trace=dumps(trace),
            usage=dumps(usage_total),
        )
    )
    db.session.commit()

    yield {"type": "done", "chat": {
        "session_id": session_id,
        "reply": final,
        "tool_calls": trace,
        "cards": _extract_cards(trace),
        "usage": usage_total,
        "session_usage": session_usage(session_id, user_id),
    }}
