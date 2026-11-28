"""为未配置或仍在使用示例 JWT 密钥的单机部署生成持久随机密钥。"""
import os
import secrets
from pathlib import Path
from tempfile import NamedTemporaryFile

_EXAMPLE_KEYS = {
    "", "guiwei-dev-secret-change-me", "please-change-me-to-a-random-string",
    "please-change-me-to-another-random-string",
}


def configure_jwt_secret(app) -> None:
    if (app.config.get("JWT_SECRET") or "") not in _EXAMPLE_KEYS:
        return
    path = Path(app.instance_path) / ".jwt-secret"
    try:
        key = path.read_text(encoding="ascii").strip()
    except FileNotFoundError:
        with NamedTemporaryFile("w", encoding="ascii", dir=path.parent, delete=False) as f:
            temp = Path(f.name)
            f.write(secrets.token_urlsafe(48))
        try:
            # 发布完整文件，同时不会覆盖另一启动进程先生成的密钥。
            try:
                os.link(temp, path)
            except FileExistsError:
                pass
        finally:
            temp.unlink(missing_ok=True)
        key = path.read_text(encoding="ascii").strip()
    if len(key) < 32:
        raise RuntimeError("已保存的 JWT 密钥无效，请设置 JWT_SECRET")
    app.config["JWT_SECRET"] = key
