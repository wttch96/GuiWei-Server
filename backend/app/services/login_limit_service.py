"""在校验密码前原子预占次数，避免并发请求同时绕过上限。"""
import hashlib
import hmac
import ipaddress
import math
import time
import unicodedata

from flask import current_app
from sqlalchemy import case, delete, or_, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert

from app.extensions import db
from app.models.login_limit import LoginLimit

WINDOW = 15 * 60
SOURCE_LIMIT = 30
ACCOUNT_LIMIT = 12
PAIR_LIMIT = 5


def source_network(remote_addr: str | None) -> str:
    """不信任客户端转发头；同一 IPv6 /64 共享额度。"""
    try:
        addr = ipaddress.ip_address(remote_addr or "")
    except ValueError:
        return "unknown"
    if isinstance(addr, ipaddress.IPv6Address):
        if addr.ipv4_mapped:
            return str(addr.ipv4_mapped)
        return str(ipaddress.IPv6Network((int(addr), 64), strict=False))
    return str(addr)


def reserve_source(source: str) -> int | None:
    return _reserve([("source", source, SOURCE_LIMIT)])


def reserve_account(source: str, username: str) -> int | None:
    account = unicodedata.normalize("NFKC", username.strip()).casefold()
    return _reserve([("account", account, ACCOUNT_LIMIT), ("pair", (source, account), PAIR_LIMIT)])


def _reserve(entries: list[tuple]) -> int | None:
    """拒绝时回滚本次预占，不延长冷却。成功返回 None，拒绝返回等待秒数。"""
    table = LoginLimit.__table__
    dialect = db.engine.dialect.name
    if dialect == "sqlite":
        insert = sqlite_insert
    elif dialect == "postgresql":
        insert = pg_insert
    else:
        raise RuntimeError("登录限速支持 SQLite 和 PostgreSQL")
    now = math.floor(time.time())
    secret = current_app.config["JWT_SECRET"].encode()
    keys = sorted(
        (hmac.new(secret, repr((scope, value)).encode(), hashlib.sha256).hexdigest(), limit)
        for scope, value, limit in entries
    )
    with db.engine.connect() as connection, connection.begin() as transaction:
        # 有索引，按需清除过期数据；回滚的拒绝项不会延长窗口。
        connection.execute(delete(table).where(table.c.expires_at <= now))
        for key, limit in keys:
            expired = table.c.expires_at <= now
            stmt = insert(table).values(key=key, attempts=1, expires_at=now + WINDOW)
            stmt = stmt.on_conflict_do_update(
                index_elements=[table.c.key],
                set_={
                    "attempts": case((expired, 1), else_=table.c.attempts + 1),
                    "expires_at": case((expired, now + WINDOW), else_=table.c.expires_at),
                },
                where=or_(expired, table.c.attempts < limit),
            ).returning(table.c.expires_at)
            if connection.execute(stmt).scalar_one_or_none() is None:
                expires_at = connection.execute(
                    select(table.c.expires_at).where(table.c.key == key)
                ).scalar_one()
                transaction.rollback()
                return max(1, expires_at - now)
    return None
