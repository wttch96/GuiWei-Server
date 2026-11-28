"""家庭账号服务。保留唯一管理员。"""
from flask import current_app
from secrets import token_hex
from werkzeug.security import check_password_hash, generate_password_hash

from app.extensions import db
from app.models import Admin
from app.utils.errors import ApiError
from app.utils.passwords import validate_new_password


# 不存在的账号也消耗一次同等强度的密码校验。
_DUMMY_HASH = generate_password_hash(token_hex(32))


def get_admin(admin_id: int) -> Admin:
    admin = db.session.get(Admin, admin_id)
    if not admin:
        raise ApiError("管理员不存在", 404)
    return admin


def get_by_username(username: str) -> Admin | None:
    return Admin.query.filter_by(username=username).first()


def create_admin(username: str, password: str) -> Admin:
    username = (username or "").strip()
    if not username:
        raise ApiError("管理员用户名不能为空")
    validate_new_password(password, username)
    if Admin.query.filter_by(role="admin").first() is not None:
        raise ApiError("管理员已存在，系统只允许一个管理员", 409)
    admin = Admin(username=username)
    admin.set_password(password)
    db.session.add(admin)
    db.session.commit()
    return admin


def create_member(username: str, password: str) -> Admin:
    username = (username or "").strip()
    if not username or len(username) > 64:
        raise ApiError("账号长度须为 1 至 64 字符")
    validate_new_password(password, username)
    if get_by_username(username):
        raise ApiError("账号已存在", 409)
    member = Admin(username=username, role="member")
    member.set_password(password)
    db.session.add(member)
    db.session.commit()
    return member


def bootstrap_admin() -> Admin | None:
    """数据库为空且配置了账号密码时，自动创建第一个管理员。"""
    if Admin.query.filter_by(role="admin").first() is not None:
        return None
    username = (current_app.config.get("ADMIN_USERNAME") or "").strip()
    password = current_app.config.get("ADMIN_PASSWORD") or ""
    if not username or not password:
        return None
    try:
        validate_new_password(password, username)
    except ApiError as exc:
        current_app.logger.warning("未创建初始管理员：%s。请更新 ADMIN_PASSWORD。", exc.message)
        return None
    admin = Admin(username=username)
    admin.set_password(password)
    db.session.add(admin)
    db.session.commit()
    current_app.logger.info("已创建初始管理员: %s", username)
    return admin


def login(username: str, password: str) -> Admin:
    admin = get_by_username((username or "").strip())
    verified = check_password_hash(admin.password_hash if admin else _DUMMY_HASH, password or "")
    if not admin or not verified:
        raise ApiError("用户名或密码错误", 401)
    admin.touch_login()
    db.session.commit()
    return admin


def change_password(admin: Admin, old_password: str, new_password: str) -> None:
    if not admin.check_password(old_password or ""):
        raise ApiError("原密码不正确", 400)
    validate_new_password(new_password, admin.username)
    admin.set_password(new_password)
    db.session.commit()


def reset_password(username: str, new_password: str) -> Admin:
    admin = get_by_username(username)
    if not admin:
        raise ApiError("管理员不存在", 404)
    validate_new_password(new_password, admin.username)
    admin.set_password(new_password)
    db.session.commit()
    return admin
