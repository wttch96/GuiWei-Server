import json

from sqlalchemy import text

from app import create_app
from app.extensions import db
from app.services import admin_service, log_service
from app.tools.item_tools import update_item
from tests.conftest import create_container, create_room


def test_company_follows_explicit_actor_not_viewer_or_editor(app, client, auth):
    room = create_room(client, auth)
    box = create_container(client, auth, room["id"])
    with app.app_context():
        member = admin_service.create_member("member", "fixture Linen river cloud 61")
        member.nickname = "小林"
        member_id = member.id
        db.session.commit()
    login = client.post("/api/auth/login", json={
        "username": "member", "password": "fixture Linen river cloud 61",
    }).json["data"]
    headers = {"Authorization": "Bearer " + login["token"]}
    created = client.post("/api/items", headers=headers, json={
        "name": "水杯", "room_id": room["id"], "container_id": box["id"],
        "status": "at_company", "company_actor_id": 999, "company_actor_name": "错误的公司",
    })
    assert created.status_code == 201, created.json
    item = created.json["data"]
    url = f"/api/items/{item['id']}"
    assert item["status_label"] == "在公司"
    assert item["location_path"] == "小林的公司"
    assert item["storage_path"] == "客厅 / 电视柜"
    assert item["company_actor_id"] == member_id
    assert client.get(url, headers=auth).json["data"]["location_path"] == "小林的公司"
    updated = client.put(url, headers=auth, json={"description": "新备注", "status": "at_company"})
    assert updated.json["data"]["company_actor_id"] == member_id
    company_rows = client.get("/api/items?status=at_company", headers=auth).json["data"]["items"]
    assert [row["id"] for row in company_rows] == [item["id"]]

    transferred = client.put(url, headers=auth, json={"status": "at_company", "remark_at_company": True})
    assert transferred.status_code == 200, transferred.json
    assert transferred.json["data"]["location_path"] == "admin的公司"

    moved = client.post(url + "/move", headers=headers, json={"room_id": room["id"], "container_id": box["id"]})
    assert moved.status_code == 200, moved.json
    assert moved.json["data"]["status"] == "in_stock"
    assert moved.json["data"]["location_path"] == "客厅 / 电视柜"
    assert moved.json["data"]["company_actor_id"] is None
    assert moved.json["data"]["company_actor_name"] == ""


def test_ai_status_and_legacy_schema(app, client, auth):
    room = create_room(client, auth)
    item = client.post("/api/items", headers=auth, json={"name": "键盘", "room_id": room["id"]}).json["data"]
    with app.app_context():
        for field in ("company_actor_id", "company_actor_name"):
            db.session.execute(text(f"ALTER TABLE items DROP COLUMN {field}"))
        db.session.commit()

    upgraded = create_app(dict(app.config))
    with upgraded.app_context():
        result = json.loads(update_item.invoke({"item_id": item["id"], "status": "at_company"}))
        assert result["status"] == 401
        log_service.set_actor(admin_service.get_by_username("admin"))
        result = json.loads(update_item.invoke({"item_id": item["id"], "status": "at_company"}))
        assert result["ok"] and result["data"]["location_path"] == "admin的公司"
    with upgraded.test_client() as c:
        url = f"/api/items/{item['id']}"
        assert c.put(url, headers=auth, json={"status": "lent", "remark_at_company": True}).status_code == 422
        cleared = c.put(url, headers=auth, json={"status": "lent"}).json["data"]
        assert cleared["location_path"] == "客厅"
        assert cleared["company_actor_id"] is None
