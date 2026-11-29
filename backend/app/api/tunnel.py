"""管理员使用的公网 HTTPS 健康检测。"""
from json import loads
from time import perf_counter
from urllib.parse import urlsplit

import requests
from flask import Blueprint, current_app

from app.models.base import utcnow
from app.utils.responses import ok
from app.utils.serialize import iso

bp = Blueprint("tunnel", __name__, url_prefix="/api/tunnel")


@bp.get("/status")
def status():
    address = current_app.config["TUNNEL_PUBLIC_URL"].strip().rstrip("/")
    if not address:
        return ok({"status": "unconfigured"})

    try:
        url = urlsplit(address)
        valid_url = (
            url.scheme == "https"
            and bool(url.hostname)
            and url.username is None
            and not (url.path or url.query or url.fragment)
            and (url.port is None or 1 <= url.port <= 65535)
        )
    except ValueError:
        valid_url = False
    if not valid_url:
        return ok({"status": "invalid"})

    started = perf_counter()
    http_status = None
    healthy = False
    try:
        with requests.Session() as session:
            session.trust_env = False
            with session.get(
                f"{address}/api/health", timeout=(3, 5), allow_redirects=False, stream=True
            ) as response:
                http_status = response.status_code
                if http_status == 200:
                    # 健康检查只需返回少量 JSON，避免下载误配的大文件。
                    payload = bytearray()
                    for chunk in response.iter_content(chunk_size=4096):
                        payload.extend(chunk)
                        if len(payload) > 4096:
                            break
                    result = loads(payload) if len(payload) <= 4096 else None
                    data = result.get("data") if isinstance(result, dict) else None
                    healthy = (
                        isinstance(data, dict)
                        and result.get("code") == 0
                        and data.get("status") == "ok"
                        and data.get("database") == "ok"
                    )
    except (requests.RequestException, OSError, ValueError):
        pass

    return ok({
        "status": "online" if healthy else "unavailable",
        "public_url": address,
        "http_status": http_status,
        "latency_ms": round((perf_counter() - started) * 1000),
        "checked_at": iso(utcnow()),
    })
