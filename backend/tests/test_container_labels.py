import base64
import re
from urllib.parse import urlsplit

from sqlalchemy import inspect, text

from app import _ensure_schema
from app.extensions import db
from tests.conftest import create_container, create_room


BASE = "http://guiwei.local:5555"


def test_container_label_requires_configuration(client, auth):
    room = create_room(client, auth)
    container = create_container(client, auth, room["id"])
    uri = f"/api/containers/{container['id']}/label"
    for method in (client.get, client.post):
        result = method(uri, headers=auth)
        assert result.status_code == 200
        assert result.json["data"] == {"configured": False, "url": None, "qr": None}
    assert client.get(f"/c/{'a' * 22}").status_code == 404


def test_container_label_lifecycle_and_permissions(app, client, auth):
    app.config["CONTAINER_LABEL_ORIGIN"] = BASE
    room = create_room(client, auth)
    target = create_room(client, auth, "书房")
    box = create_container(client, auth, room["id"], "盒子")
    child = create_container(client, auth, room["id"], "夹层", box["id"])
    sibling = create_container(client, auth, room["id"], "别的盒子")
    for index, container in enumerate((box, child, sibling)):
        result = client.post("/api/items", json={
            "name": f"物品{index}", "room_id": room["id"], "container_id": container["id"]
        }, headers=auth)
        assert result.status_code == 201, result.json

    member_form = {"username": "member", "password": "fixture orbit morning plum 2"}
    assert client.post("/api/auth/members", headers=auth, json=member_form).status_code == 201
    member_login = client.post("/api/auth/login", json=member_form)
    member_auth = {"Authorization": f"Bearer {member_login.json['data']['token']}"}
    admin_path = f"/api/containers/{box['id']}/label"
    assert client.post(admin_path, headers=member_auth).status_code == 403
    assert client.get(admin_path, headers=auth, base_url=BASE).status_code == 404
    assert client.get(admin_path, headers=auth).json["data"]["url"] is None
    created = client.post(admin_path, headers=auth).json["data"]
    assert client.post(admin_path, headers=auth).json["data"] == created
    assert base64.b64decode(created["qr"].split(",")[1]).startswith(b"\x89PNG\r\n\x1a\n")
    path = urlsplit(created["url"]).path
    assert created["url"].startswith(f"{BASE}/c/")
    assert re.fullmatch(r"/c/[A-Za-z0-9_-]{22}", path)
    endpoint = f"/api/container-labels/{path.split('/')[-1]}"

    shell = client.get(path, base_url=BASE)
    assert shell.status_code == 200
    assert "frame-ancestors 'none'" in shell.headers["Content-Security-Policy"]
    assert "盒子" not in shell.text
    assert client.get(path, base_url="https://not-guiwei.example").status_code == 404
    assert client.get(endpoint).status_code == 401
    assert client.get(endpoint + "?token=fake").status_code == 401
    result = client.get(endpoint, headers=member_auth, base_url=BASE)
    assert result.status_code == 200
    assert result.headers["Cache-Control"] == "no-store"
    data = result.json["data"]
    assert data["path"] == "客厅 / 盒子"
    assert {item["name"] for item in data["items"]} == {"物品0", "物品1"}
    assert not any("id" in item for item in data["items"])

    move = client.post(f"/api/containers/{box['id']}/move", headers=auth,
                       json={"target_room_id": target["id"]})
    assert move.status_code == 200
    assert client.put(f"/api/containers/{box['id']}", headers=auth,
                      json={"name": "新名字"}).status_code == 200
    assert client.get(endpoint, headers=member_auth).json["data"]["path"] == "书房 / 新名字"

    assert client.delete(admin_path, headers=member_auth).status_code == 403
    assert client.delete(admin_path, headers=auth).status_code == 200
    assert client.get(endpoint, headers=member_auth).status_code == 404
    assert client.post(admin_path, headers=auth).json["data"]["url"] != created["url"]


def test_existing_db_gets_label_column_and_unique_index(app):
    with app.app_context():
        db.session.execute(text("DROP INDEX ix_containers_label_key"))
        db.session.execute(text("ALTER TABLE containers DROP COLUMN label_key"))
        db.session.commit()
        _ensure_schema()
        _ensure_schema()
        schema = inspect(db.engine)
        assert "label_key" in {col["name"] for col in schema.get_columns("containers")}
        assert any(i["unique"] and i["column_names"] == ["label_key"]
                   for i in schema.get_indexes("containers"))
