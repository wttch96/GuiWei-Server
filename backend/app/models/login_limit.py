"""短期登录限速桶，所有进程共用持久化数据库。"""
from app.extensions import db


class LoginLimit(db.Model):
    __tablename__ = "login_limits"

    key = db.Column(db.String(64), primary_key=True)
    attempts = db.Column(db.Integer, nullable=False)
    expires_at = db.Column(db.BigInteger, nullable=False, index=True)
