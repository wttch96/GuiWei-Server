"""发布已构建的归位 IPA 到本机 AltStore 源。"""
import argparse
import hashlib
import json
import plistlib
import re
import shutil
import tempfile
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath
from urllib.parse import urlsplit
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parent
BUNDLE_ID = "com.wttch.GuiWei"


def publish(ipa: Path, origin: str, notes: str) -> None:
    url = urlsplit(origin)
    if url.scheme != "https" or not url.hostname or url.username is not None or url.path or url.query or url.fragment:
        raise ValueError("请提供发布源的 HTTPS 根地址")
    base = f"{origin}/altstore"

    with ZipFile(ipa) as archive:
        entries = [PurePosixPath(name) for name in archive.namelist()]
        if any(part == "__MACOSX" or part.startswith("._") for entry in entries for part in entry.parts):
            raise ValueError("IPA 含有 macOS 隐藏元数据，请清理后重新打包")
        apps = {entry.parts[1] for entry in entries
                if len(entry.parts) >= 2 and entry.parts[0] == "Payload" and entry.parts[1].endswith(".app")}
        if apps != {"GuiWei.app"} or archive.testzip() is not None:
            raise ValueError("IPA 须包含完整的 Payload/GuiWei.app")
        info = plistlib.loads(archive.read("Payload/GuiWei.app/Info.plist"))
        archive.getinfo(f"Payload/GuiWei.app/{info['CFBundleExecutable']}")
    version, build = info["CFBundleShortVersionString"], info["CFBundleVersion"]
    if info["CFBundleIdentifier"] != BUNDLE_ID:
        raise ValueError("IPA 的 Bundle ID 必须与已安装的归位一致")
    if not re.fullmatch(r"\d+(?:\.\d+)*", version) or not build.isascii() or not build.isdigit():
        raise ValueError("IPA 的版本号或 Build 号格式不正确")

    directory = ROOT.parent / "backend" / "instance" / "ios-releases"
    directory.mkdir(parents=True, exist_ok=True)
    source_path = directory / "source.json"
    source = json.loads(source_path.read_text()) if source_path.exists() else {"name": "归位", "apps": []}
    previous = next((app for app in source["apps"] if app["bundleIdentifier"] == BUNDLE_ID), None)
    versions = previous["versions"] if previous else []
    filename = f"GuiWei-{version}-{build}.ipa"
    with ipa.open("rb") as handle:
        checksum = hashlib.file_digest(handle, "sha256").hexdigest()
    if versions and int(build) <= int(versions[0]["buildVersion"]):
        if versions[0]["sha256"] == checksum:
            print(f"归位 {version}（Build {build}）已发布")
            return
        raise ValueError("新版本的 Build 号须大于已发布版本")

    release = {
        "version": version, "buildVersion": build,
        "date": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "localizedDescription": notes,
        "downloadURL": f"{base}/{filename}", "size": ipa.stat().st_size,
        "minOSVersion": info["MinimumOSVersion"], "sha256": checksum,
    }
    source["apps"] = [{
        "name": "归位", "bundleIdentifier": BUNDLE_ID, "developerName": "wttch",
        "localizedDescription": "家庭物品管理与 AI 收纳助手。",
        "iconURL": f"{base}/icon.png", "versions": [release, *versions],
        "appPermissions": {
            "entitlements": [],
            "privacy": {key: value for key, value in info.items() if key.endswith("UsageDescription")},
        },
    }]

    with tempfile.TemporaryDirectory(dir=directory) as temporary:
        staging = Path(temporary)
        shutil.copyfile(ipa, staging / filename)
        shutil.copyfile(ROOT / "GuiWei/Assets.xcassets/AppIcon.appiconset/AppIcon.png", staging / "icon.png")
        (staging / "source.json").write_text(json.dumps(source, ensure_ascii=False, indent=2) + "\n")
        for name in (filename, "icon.png", "source.json"):
            (staging / name).replace(directory / name)
    print(f"归位 {version}（Build {build}）已发布 · {base}/source.json")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    parser.add_argument("origin", help="AltStore 可访问的公网 HTTPS 根地址")
    parser.add_argument("--notes", required=True, help="此版本的更新说明")
    args = parser.parse_args()
    publish(args.ipa, args.origin.rstrip("/"), args.notes)
