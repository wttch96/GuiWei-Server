"""统一设置新密码的规则。旧账号验证不在这里执行。"""
import re
import unicodedata

from app.utils.errors import ApiError

MIN_LENGTH = 15
MAX_LENGTH = 128
_COMMON_PASSWORDS = frozenset({
    "123456789012345", "1234567890123456", "123456789123456789",
    "01234567890123456789", "123451234512345", "111111111111111",
    "passwordpassword", "password12345678", "password123456789",
    "password1234567890", "admin1234567890", "administrator123",
    "qwertyuiopasdfgh", "qwertyuiop123456", "qwerty123456789",
    "qwertyuiopasdfghjkl", "qwertyuiopasdfghjklzxcvbnm",
    "iloveyouiloveyou", "letmeinletmeinletmein", "welcome123456789",
    "changemechangeme", "changeme123456789", "correcthorsebatterystaple",
    "abcdefghijklmnopqrstuvwxyz", "abcdabcdabcdabcd", "abc123abc123abc123",
    "guiweiguiweiguiwei", "guiwei123456789", "adminpasswordadmin",
})


def validate_new_password(password: str, username: str) -> None:
    if not MIN_LENGTH <= len(password or "") <= MAX_LENGTH:
        raise ApiError(f"新密码须为 {MIN_LENGTH} 至 {MAX_LENGTH} 个字符", 422)
    value = unicodedata.normalize("NFKC", password).casefold().strip()
    account = unicodedata.normalize("NFKC", username).casefold().strip()
    if (
        not value
        or value in _COMMON_PASSWORDS
        or re.fullmatch(r"(.{1,4})\1+", value, re.DOTALL)
        or (account and re.fullmatch(re.escape(account) + r"[\d!@#$%^&*_.-]*", value))
        or (account and value in {account * n for n in range(2, 8)})
    ):
        raise ApiError("该密码太常见、重复或与账号过于相似，请换一个长口令", 422)
