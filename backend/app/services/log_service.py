"""操作日志服务。日志与业务写入处于同一事务，由调用方统一 commit。"""
from typing import Any

from flask import g, has_app_context, has_request_context, request

from app.extensions import db
from app.models import OperationLog
from app.utils.serialize import dumps


def current_source() -> str:
    default = "api" if has_request_context() else "system"
    return getattr(g, "source", default) if has_app_context() else default


def set_actor(actor) -> None:
    g.admin = actor
    g.audit_actor_username = actor.username


def record(
    action: str,
    entity_type: str = "",
    entity_id: int | None = None,
    detail: Any = None,
    source: str | None = None,
) -> OperationLog:
    actor = getattr(g, "admin", None) if has_app_context() else None
    log = OperationLog(
        actor_id=actor.id if actor else None,
        actor_username=getattr(g, "audit_actor_username", actor.username) if actor else "",
        action=action,
        entity_type=entity_type,
        entity_id=entity_id,
        detail=dumps(detail if detail is not None else {}),
        source=source or current_source(),
    )
    db.session.add(log)
    return log


def record_request(status: int) -> None:
    """Record the response separately from any business changes."""
    actor = getattr(g, "admin", None)
    if actor is None or request.url_rule is None or request.method == "OPTIONS":
        return
    detail = {
        "method": request.method,
        "route": request.url_rule.rule,
        "status": status,
    }
    if targets := {key: value for key, value in (request.view_args or {}).items() if isinstance(value, int)}:
        detail["target_ids"] = targets
    with db.engine.begin() as connection:
        connection.execute(OperationLog.__table__.insert().values(
            actor_id=actor.id,
            actor_username=g.audit_actor_username,
            action="logout" if request.endpoint == "auth.logout" else "request",
            entity_type="request",
            detail=dumps(detail),
            source=current_source(),
        ))


def list_logs(
    page: int = 1, page_size: int = 20, entity_type: str = "", source: str = "",
    actor_id: int | None = None,
):
    query = OperationLog.query
    if entity_type:
        query = query.filter(OperationLog.entity_type == entity_type)
    if source:
        query = query.filter(OperationLog.source == source)
    if actor_id is not None:
        query = query.filter(OperationLog.actor_id == actor_id)
    total = query.count()
    rows = (
        query.order_by(OperationLog.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return [row.to_dict() for row in rows], total
