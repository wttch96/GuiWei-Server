"""登录 / 当前管理员 / 修改密码。"""
from flask import Blueprint, g, jsonify, request

from app.extensions import db
from app.schemas.auth import ChangePasswordIn, CreateMemberIn, LoginIn
from app.schemas.common import parse_body
from app.services import admin_service, login_limit_service, log_service
from app.utils.auth import admin_public, create_access_token
from app.utils.responses import ok
from app.utils.errors import ApiError

bp = Blueprint("auth", __name__, url_prefix="/api/auth")


@bp.post("/login")
def login():
    request.max_content_length = 16 * 1024
    source = login_limit_service.source_network(request.remote_addr)
    retry = login_limit_service.reserve_source(source)
    if retry is not None:
        return _throttled(retry)
    body = parse_body(LoginIn)
    retry = login_limit_service.reserve_account(source, body.username)
    if retry is not None:
        return _throttled(retry)
    try:
        admin = admin_service.login(body.username, body.password)
    except ApiError as exc:
        if exc.status == 401:
            log_service.record("login_failed", "security", detail={"source_network": source})
            db.session.commit()
        raise
    g.admin = admin
    token, expires_in = create_access_token(admin)
    log_service.record("login", "admin", admin.id, {"username": admin.username})
    db.session.commit()
    return ok(
        {
            "token": token,
            "token_type": "Bearer",
            "expires_in": expires_in,
            "admin": admin_public(admin),
        }
    )


def _throttled(seconds: int):
    message = f"登录尝试过多，请在 {seconds} 秒后重试"
    response = jsonify({"code": 429, "message": message, "data": {"retry_after": seconds}})
    response.status_code = 429
    response.headers["Retry-After"] = str(seconds)
    response.headers["Cache-Control"] = "no-store"
    return response


@bp.post("/members")
def create_member():
    body = parse_body(CreateMemberIn)
    member = admin_service.create_member(body.username, body.password)
    log_service.record("create_member", "account", member.id)
    db.session.commit()
    return ok(admin_public(member), status=201)


@bp.get("/me")
def me():
    return ok(admin_public(g.admin))


@bp.post("/change-password")
def change_password():
    body = parse_body(ChangePasswordIn)
    admin_service.change_password(g.admin, body.old_password, body.new_password)
    log_service.record("change_password", "admin", g.admin.id)
    db.session.commit()
    return ok({"changed": True})
