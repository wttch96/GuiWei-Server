"""AltStore 下载，仅提供已发布的归位文件。"""
import json
import re
from pathlib import Path
from urllib.parse import urlencode

from flask import Blueprint, abort, current_app, render_template_string, send_from_directory

bp = Blueprint("ios_releases", __name__, url_prefix="/altstore")


def _directory() -> Path:
    return Path(current_app.instance_path) / "ios-releases"


@bp.get("")
def index():
    public_url = current_app.config["TUNNEL_PUBLIC_URL"].rstrip("/")
    if not public_url.startswith("https://") or not (_directory() / "source.json").is_file():
        abort(404)
    source_url = f"{public_url}/altstore/source.json"
    source = json.loads((_directory() / "source.json").read_text())
    app = source["apps"][0]
    release = app["versions"][0]
    add_source = "altstore-classic://source?" + urlencode({"url": source_url})
    open_app = "altstore-classic://viewApp?" + urlencode({"bundleID": app["bundleIdentifier"]})
    return render_template_string(
        """<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>归位更新</title>
<style>
body{font:16px system-ui,sans-serif;max-width:32rem;margin:3rem auto;padding:0 1.25rem;line-height:1.6}
a.action{display:inline-block;border-radius:8px;padding:.55rem .9rem;background:#24684f;color:#fff;text-decoration:none}
li+li{margin-top:1rem}
</style>
</head><body><main>
<h1>归位 {{ release.version }}</h1>
<p>Build {{ release.buildVersion }} · iOS {{ release.minOSVersion }} 及以上</p>
<ol>
<li><a class="action" href="{{ add_source }}">添加归位源</a><br>在 AltStore Classic 确认添加。已经添加过可以跳过。</li>
<li><a class="action" href="{{ open_app }}">在 AltStore 打开新版</a><br>在详情点「FREE」或「更新」。沿用安装旧版时的 Apple ID，直接覆盖安装。</li>
</ol>
<p>也可复制<a href="{{ source_url }}">发布源地址</a>，在 AltStore 的 Sources 页面添加。</p>
</main></body></html>""",
        add_source=add_source,
        open_app=open_app,
        release=release,
        source_url=source_url,
    )


@bp.get("/<filename>")
def artifact(filename: str):
    fixed = filename in {"source.json", "icon.png"}
    if not fixed and not re.fullmatch(r"GuiWei-\d+(?:\.\d+)*-\d+\.ipa", filename):
        abort(404)
    return send_from_directory(
        _directory(), filename, as_attachment=not fixed, conditional=True,
        max_age=0 if fixed else 3600,
    )
