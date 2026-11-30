"""Flask 应用工厂。"""
import re
from pathlib import Path
from uuid import uuid4

import click
from flask import Flask, abort, g, jsonify, request, send_from_directory
from werkzeug.exceptions import HTTPException

from app.config import Config
from app.extensions import cors, db
from app.utils.errors import ApiError

PUBLIC_ENDPOINTS = {"auth.login", "health.check"}
MEMBER_ENDPOINTS = {
    "auth.me", "auth.update_me", "auth.change_password", "auth.logout",
    "rooms.list_rooms", "rooms.get_room", "rooms.room_tree",
    "containers.list_containers", "containers.container_tree", "containers.get_container",
    "containers.view_label",
    "items.list_items", "items.get_item", "items.create_item", "items.create_items",
    "items.update_item", "items.move_item", "categories.list_categories", "tags.list_tags",
    "photos.list_photos", "photos.get_photo", "photos.photo_file", "photos.upload_photo",
    "photos.attach_photo", "photos.set_primary", "photos.detect_photo",
    "photos.analyze_photo", "photos.similar_photos",
    "search.search", "stats.overview", "weather.get_weather",
    "ai.chat", "ai.voice_chat", "ai.chat_stream", "ai.voice_chat_stream", "ai.transcribe", "ai.status", "ai.sessions",
    "ai.session_messages", "ai.delete_session",
}
LOCAL_MANAGEMENT_ENDPOINTS = {
    "auth.create_member", "auth.list_users", "auth.update_user", "auth.set_user_status",
    "containers.label_status", "containers.create_label", "containers.delete_label",
    "logs.list_logs", "tunnel.status", "ai.prompts", "ai.update_prompt", "ai.reset_prompt",
}

def create_app(config=None) -> Flask:
    app = Flask(__name__, instance_relative_config=True)
    app.config.from_object(Config)
    if config:
        if isinstance(config, dict):
            app.config.update(config)
        else:
            app.config.from_object(config)

    Path(app.instance_path).mkdir(parents=True, exist_ok=True)
    from app.utils.jwt_secret import configure_jwt_secret

    configure_jwt_secret(app)
    if not app.config.get("SQLALCHEMY_DATABASE_URI"):
        db_path = (Path(app.instance_path) / "guiwei.db").as_posix()
        app.config["SQLALCHEMY_DATABASE_URI"] = f"sqlite:///{db_path}"
    if str(app.config["SQLALCHEMY_DATABASE_URI"]).startswith("sqlite"):
        app.config.setdefault(
            "SQLALCHEMY_ENGINE_OPTIONS", {"connect_args": {"check_same_thread": False}}
        )
    Path(app.config["UPLOAD_FOLDER"]).mkdir(parents=True, exist_ok=True)

    app.json.ensure_ascii = False
    app.json.sort_keys = False

    db.init_app(app)
    cors.init_app(
        app,
        resources={r"/api/*": {"origins": app.config["CORS_ORIGINS"]}},
        supports_credentials=False,
    )

    _register_blueprints(app)
    _register_auth_guard(app)
    _register_audit_log(app)
    _register_error_handlers(app)
    _register_cli(app)
    from app.services.container_labels import register_label_page

    register_label_page(app)
    _register_frontend(app)

    with app.app_context():
        from app import models  # noqa: F401  确保模型注册
        from app.models import LoginLimit

        if app.config.get("AUTO_CREATE_DB"):
            db.create_all()
        else:
            LoginLimit.__table__.create(db.engine, checkfirst=True)
        _ensure_schema()
        if app.config.get("AUTO_BOOTSTRAP_ADMIN"):
            from app.models import Admin
            from app.services import admin_service

            if Admin.query.filter_by(role="admin").first() is None:
                admin = admin_service.bootstrap_admin()
                if not admin:
                    app.logger.warning(
                        "尚未创建管理员。请设置 ADMIN_USERNAME / ADMIN_PASSWORD，"
                        "或执行 flask --app run.py create-admin --username ..."
                    )

    from app.services import weather_service

    weather_service.start_scheduler(app)

    return app


def _register_blueprints(app: Flask) -> None:
    from app.api import register_blueprints

    register_blueprints(app)


def _ensure_schema() -> None:
    """轻量迁移：为旧数据库补齐新增列，避免升级后启动报错。"""
    from sqlalchemy import inspect, text

    inspector = inspect(db.engine)
    tables = set(inspector.get_table_names())

    def add_column(table, name, definition):
        if table not in tables or name in {col["name"] for col in inspector.get_columns(table)}:
            return
        db.session.execute(text(f"ALTER TABLE {table} ADD COLUMN {name} {definition}"))

    add_column("admins", "role", "VARCHAR(16) NOT NULL DEFAULT 'admin'")
    add_column("admins", "nickname", "VARCHAR(64) NOT NULL DEFAULT ''")
    add_column("admins", "household_role", "VARCHAR(16) NOT NULL DEFAULT ''")
    add_column("admins", "disabled_until", "TIMESTAMP")
    add_column("admins", "session_version", "INTEGER NOT NULL DEFAULT 0")
    add_column("operation_logs", "actor_id", "INTEGER REFERENCES admins(id)")
    add_column("operation_logs", "actor_username", "VARCHAR(64) NOT NULL DEFAULT ''")
    if "operation_logs" in tables:
        db.session.execute(text("CREATE INDEX IF NOT EXISTS ix_operation_logs_actor_id ON operation_logs (actor_id)"))
    add_column("items", "company_actor_id", "INTEGER")
    add_column("items", "company_actor_name", "VARCHAR(64) NOT NULL DEFAULT ''")
    add_column("rooms", "icon", "VARCHAR(24) NOT NULL DEFAULT ''")
    add_column("containers", "icon", "VARCHAR(24) NOT NULL DEFAULT ''")
    add_column("containers", "label_key", "VARCHAR(22)")
    if "containers" in tables:
        db.session.execute(text(
            "CREATE UNIQUE INDEX IF NOT EXISTS ix_containers_label_key ON containers (label_key)"
        ))
    add_column("ai_messages", "user_id", "INTEGER REFERENCES admins(id)")
    if "ai_messages" in tables and "admins" in tables:
        db.session.execute(text("CREATE INDEX IF NOT EXISTS ix_ai_messages_user_id ON ai_messages (user_id)"))
        db.session.execute(text(
            "UPDATE ai_messages SET user_id = (SELECT MIN(id) FROM admins WHERE role = 'admin') "
            "WHERE user_id IS NULL AND EXISTS (SELECT 1 FROM admins WHERE role = 'admin')"
        ))
    db.session.commit()
    if "items" not in tables:
        return
    columns = {column["name"] for column in inspector.get_columns("items")}
    if "color_family" not in columns:
        db.session.execute(
            text("ALTER TABLE items ADD COLUMN color_family VARCHAR(20) NOT NULL DEFAULT ''")
        )
        db.session.execute(
            text(
                "CREATE INDEX IF NOT EXISTS ix_items_color_family "
                "ON items (color_family)"
            )
        )
        db.session.commit()

    for column, length in (
        ("purchase_date", 20),
        ("production_date", 20),
        ("valid_period", 40),
        ("expiry_date", 20),
    ):
        if column not in columns:
            db.session.execute(
                text(
                    f"ALTER TABLE items ADD COLUMN {column} VARCHAR({length}) "
                    "NOT NULL DEFAULT ''"
                )
            )
    if "expiry_date" not in columns:
        db.session.execute(
            text("CREATE INDEX IF NOT EXISTS ix_items_expiry_date ON items (expiry_date)")
        )
    db.session.commit()

    if "containers" in inspector.get_table_names():
        container_columns = {
            column["name"] for column in inspector.get_columns("containers")
        }
        if "nickname" not in container_columns:
            db.session.execute(
                text("ALTER TABLE containers ADD COLUMN nickname VARCHAR(80) NOT NULL DEFAULT ''")
            )
            db.session.commit()

    if "photos" in inspector.get_table_names():
        # 多物品检测的裁切图标记：未入库前不在图片库展示，并会被 TTL 清理
        photo_columns = {column["name"] for column in inspector.get_columns("photos")}
        if "is_temp" not in photo_columns:
            db.session.execute(
                text("ALTER TABLE photos ADD COLUMN is_temp BOOLEAN NOT NULL DEFAULT 0")
            )
            db.session.execute(
                text("CREATE INDEX IF NOT EXISTS ix_photos_is_temp ON photos (is_temp)")
            )
            db.session.commit()

    if "ai_messages" in inspector.get_table_names():
        message_columns = {
            column["name"] for column in inspector.get_columns("ai_messages")
        }
        if "usage" not in message_columns:
            db.session.execute(
                text("ALTER TABLE ai_messages ADD COLUMN usage TEXT NOT NULL DEFAULT ''")
            )
            db.session.commit()


def _register_auth_guard(app: Flask) -> None:
    from app.services import log_service
    from app.utils.auth import authenticate_request

    @app.before_request
    def _authenticate():
        if request.method == "OPTIONS":
            return None
        if not request.path.startswith("/api/"):
            return None
        if request.endpoint is None or request.endpoint in PUBLIC_ENDPOINTS:
            return None
        admin, error = authenticate_request()
        if admin is not None:
            log_service.set_actor(admin)
        if error:
            return error
        if request.endpoint in LOCAL_MANAGEMENT_ENDPOINTS and not _local_management_request(app):
            abort(404)
        if admin.role == "member" and request.endpoint not in MEMBER_ENDPOINTS:
            raise ApiError("此功能由管理员管理", 403)
        if admin.role == "member" and request.endpoint == "photos.list_photos" and request.args.get("item_id", type=int) is None:
            raise ApiError("此功能由管理员管理", 403)
        return None


def _register_audit_log(app: Flask) -> None:
    from app.services import log_service

    @app.after_request
    def _audit(response):
        try:
            log_service.record_request(response.status_code)
        except Exception:
            app.logger.exception("未能登记请求操作日志")
        return response


def _register_error_handlers(app: Flask) -> None:
    def support_reply(status: int, reason: str):
        from app.services import log_service

        ref = uuid4().hex[:12]
        try:
            log_service.record(
                "request_failed", "support",
                detail={"ref": ref, "endpoint": request.endpoint, "status": status, "reason": reason},
            )
            db.session.commit()
        except Exception:
            db.session.rollback()
            app.logger.error("未能登记诊断编号 %s", ref)
        return jsonify({"code": status, "message": f"暂时没能完成，请稍后重试。问题编号：{ref}",
                        "data": {"support_ref": ref}}), status

    @app.errorhandler(ApiError)
    def _api_error(exc: ApiError):
        db.session.rollback()
        if exc.status >= 500 and getattr(getattr(g, "admin", None), "role", None) == "member":
            return support_reply(exc.status, type(exc.__cause__ or exc).__name__)
        return (
            jsonify({"code": exc.status, "message": exc.message, "data": exc.data}),
            exc.status,
        )

    @app.errorhandler(HTTPException)
    def _http_error(exc: HTTPException):
        message = exc.description
        if exc.code == 413:
            message = "上传内容超过大小限制"
        if exc.code == 404:
            message = "接口不存在"
        return jsonify({"code": exc.code, "message": message, "data": None}), exc.code

    @app.errorhandler(Exception)
    def _unexpected(exc: Exception):
        db.session.rollback()
        if getattr(getattr(g, "admin", None), "role", None) == "member":
            return support_reply(500, type(exc).__name__)
        app.logger.exception("未处理异常: %s", exc)
        return jsonify({"code": 500, "message": "服务器内部错误", "data": None}), 500


def _register_cli(app: Flask) -> None:
    @app.cli.command("init-db")
    def init_db_command():
        """创建数据库表并按配置初始化管理员。"""
        db.create_all()
        from app.services import admin_service

        admin = admin_service.bootstrap_admin()
        if admin:
            click.echo(f"数据库已初始化，管理员已创建：{admin.username}")
        else:
            click.echo("数据库已初始化。管理员已存在或未配置 ADMIN_USERNAME/ADMIN_PASSWORD。")

    @app.cli.command("create-member")
    @click.option("--username", prompt="成员账号")
    @click.password_option()
    def create_member_command(username, password):
        """创建家庭成员账号，密码默认交互输入。"""
        from app.services import admin_service

        try:
            member = admin_service.create_member(username, password)
        except ApiError as exc:
            raise click.ClickException(exc.message) from exc
        click.echo(f"已创建家庭成员：{member.username}")

    @app.cli.command("create-admin")
    @click.option("--username", default=None, help="管理员用户名")
    @click.option("--password", default=None, help="管理员密码（至少 15 个字符）")
    def create_admin_command(username, password):
        """创建唯一的管理员账号。"""
        from app.services import admin_service

        username = username or app.config.get("ADMIN_USERNAME")
        password = password or app.config.get("ADMIN_PASSWORD")
        if not password:
            password = click.prompt("管理员密码", hide_input=True, confirmation_prompt=True)
        try:
            admin = admin_service.create_admin(username, password)
        except ApiError as exc:
            raise click.ClickException(exc.message) from exc
        click.echo(f"管理员已创建：{admin.username}")

    @app.cli.command("reset-password")
    @click.option("--username", required=True)
    @click.password_option()
    def reset_password_command(username, password):
        """重置管理员密码。"""
        from app.services import admin_service

        try:
            admin_service.reset_password(username, password)
        except ApiError as exc:
            raise click.ClickException(exc.message) from exc
        click.echo(f"已重置 {username} 的密码")

    @app.cli.command("seed-demo")
    def seed_demo_command():
        """写入一套演示数据（仅空库可用）。"""
        from app.seed import seed_demo

        try:
            result = seed_demo()
        except ApiError as exc:
            raise click.ClickException(exc.message) from exc
        click.echo(result["note"])

    @app.cli.command("routes")
    def routes_command():
        """打印所有路由。"""
        for rule in sorted(app.url_map.iter_rules(), key=lambda r: str(r)):
            click.echo(f"{','.join(sorted(rule.methods - {'HEAD', 'OPTIONS'})):16} {rule}")


def _register_frontend(app: Flask) -> None:
    """可选：仅在本机托管构建后的管理后台。"""
    if not app.config.get("SERVE_FRONTEND"):
        return
    dist = Path(app.root_path).parent.parent / "frontend" / "dist"
    if not dist.is_dir():
        app.logger.warning("SERVE_FRONTEND 已开启，但未找到 %s", dist)
        return

    @app.route("/", defaults={"path": ""})
    @app.route("/<path:path>")
    def spa(path: str):
        if not _local_management_request(app):
            abort(404)
        if path.startswith(("api/", "uploads/")):
            return jsonify({"code": 404, "message": "接口不存在", "data": None}), 404
        target = dist / path
        if path and target.is_file():
            return send_from_directory(str(dist), path)
        response = send_from_directory(str(dist), "index.html")
        response.headers["Cache-Control"] = "no-cache"
        return response


def _local_management_request(app: Flask) -> bool:
    return (
        request.environ.get("guiwei.local_management", app.testing)
        and request.remote_addr in {"127.0.0.1", "::1"}
        and bool(re.fullmatch(
            r"(?:localhost|127\.0\.0\.1|\[::1\])(?::[0-9]+)?", request.host, re.IGNORECASE
        ))
    )
