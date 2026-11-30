"""稳定的容器标签链接；标签不是访问凭据。"""
import base64
import io
import re
import secrets
from urllib.parse import urlsplit

import qrcode
from flask import abort, current_app, make_response, render_template, request

from app.extensions import db
from app.models import Container
from app.services import container_service, item_service
from app.utils.errors import ApiError

_LABEL_KEY = re.compile(r"[A-Za-z0-9_-]{22}")
_PAGE_SIZE = 30


def origin() -> str:
    value = current_app.config.get("CONTAINER_LABEL_ORIGIN", "").strip().rstrip("/")
    try:
        parsed = urlsplit(value)
        port = parsed.port
    except ValueError:
        return ""
    if (
        parsed.scheme not in {"https", "http"}
        or not parsed.hostname
        or not re.fullmatch(r"[A-Za-z0-9.:-]+", parsed.hostname)
        or parsed.path or parsed.query or parsed.fragment or parsed.username is not None
        or (port is not None and port < 1)
        or len(value) > 100
        or value != f"{parsed.scheme}://{parsed.netloc}"
    ):
        return ""
    return value


def label_status(container_id: int, *, create: bool = False) -> dict:
    container = container_service.get_container(container_id)
    base = origin()
    if not base:
        return {"configured": False, "url": None, "qr": None}
    if create and not container.label_key:
        Container.query.filter_by(id=container_id, label_key=None).update(
            {"label_key": secrets.token_urlsafe(16)}, synchronize_session=False
        )
        db.session.commit()
        db.session.refresh(container)
    if not container.label_key:
        return {"configured": True, "url": None, "qr": None}

    url = f"{base}/c/{container.label_key}"
    image = io.BytesIO()
    qrcode.make(url).save(image, format="PNG")
    qr = base64.b64encode(image.getvalue()).decode("ascii")
    return {"configured": True, "url": url, "qr": f"data:image/png;base64,{qr}"}


def delete_label(container_id: int) -> None:
    container = container_service.get_container(container_id)
    container.label_key = None
    db.session.commit()


def view_label(key: str, page: int) -> dict:
    if not origin() or not _LABEL_KEY.fullmatch(key):
        raise ApiError("容器标签不存在或已失效", 404)
    container = Container.query.filter_by(label_key=key).first()
    if container is None:
        raise ApiError("容器标签不存在或已失效", 404)
    rows, total = item_service.list_items(
        {"container_id": container.id, "include_descendants": True},
        page=page, page_size=_PAGE_SIZE,
    )
    return {
        "name": container.display_name,
        "path": container_service.container_path(container),
        "page": page,
        "page_size": _PAGE_SIZE,
        "total": total,
        "items": [
            {field: row[field] for field in ("name", "quantity", "location_path", "status_label")}
            for row in rows
        ],
    }


def register_label_page(app) -> None:
    @app.get("/c/<key>")
    def container_label_page(key):
        base = origin()
        if (
            not base
            or request.host.lower() != urlsplit(base).netloc.lower()
            or not _LABEL_KEY.fullmatch(key)
        ):
            abort(404)
        # 页面本身不查询库存或检查标签存在性，登录后才读取数据。
        response = make_response(render_template("container_label.html", label_key=key))
        response.headers.update({
            "Cache-Control": "no-store",
            "Content-Security-Policy": (
                "default-src 'none'; script-src 'self'; style-src 'self'; "
                "connect-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'"
            ),
            "Referrer-Policy": "no-referrer",
            "X-Content-Type-Options": "nosniff",
            "X-Robots-Tag": "noindex, nofollow",
        })
        return response
