"""登录 / 当前管理员 / 修改密码。"""
from flask import Blueprint, g, jsonify, request

from app.extensions import db
from app.models import Admin
from app.schemas.auth import (
    AccountProfileIn, ChangePasswordIn, CreateMemberIn, LoginIn, SetAccountStatusIn, UpdateNicknameIn,
)
from app.schemas.common import parse_body
from app.services import admin_service, login_limit_service, log_service
from app.utils.auth import admin_public, create_access_token
from app.utils.serialize import iso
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
        admin = admin_service.verify_credentials(body.username, body.password)
    except ApiError as exc:
        if exc.status == 401:
            log_service.record("login_failed", "security", detail={"source_network": source})
            db.session.commit()
        raise
    log_service.set_actor(admin)
    if admin.is_disabled:
        raise ApiError("账号暂时停用", 401)
    admin.touch_login()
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
    member = admin_service.create_member(**body.model_dump())
    return ok(_managed_account(member), status=201)


def _managed_account(account: Admin) -> dict:
    return {
        **admin_public(account),
        "disabled": account.is_disabled,
        "disabled_until": iso(account.disabled_until),
    }


@bp.get("/users")
def list_users():
    return ok([_managed_account(user) for user in Admin.query.order_by(Admin.id).all()])


@bp.put("/users/<int:user_id>")
def update_user(user_id: int):
    body = parse_body(AccountProfileIn)
    account = admin_service.get_admin(user_id)
    admin_service.update_profile(account, **body.model_dump())
    return ok(_managed_account(account))


@bp.put("/users/<int:user_id>/status")
def set_user_status(user_id: int):
    body = parse_body(SetAccountStatusIn)
    account = admin_service.get_admin(user_id)
    admin_service.set_account_status(account, body.disabled_until)
    return ok(_managed_account(account))


@bp.get("/me")
def me():
    return ok(admin_public(g.admin))


@bp.patch("/me")
def update_me():
    body = parse_body(UpdateNicknameIn)
    account = g.admin
    admin_service.update_profile(account, username=account.username, nickname=body.nickname,
                                 household_role=account.household_role)
    return ok(admin_public(account))


@bp.post("/change-password")
def change_password():
    body = parse_body(ChangePasswordIn)
    admin_service.change_password(g.admin, body.old_password, body.new_password)
    return ok({"changed": True})


@bp.post("/logout")
def logout():
    return ok({"signed_out": True})
