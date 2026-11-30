import pytest
from sqlalchemy import text

from app import create_app
from app.extensions import db
from tests.conftest import create_container, create_room


@pytest.mark.parametrize(("name", "icon"), [
    ("卫生间", "toilet"), ("厨房", "kitchen"), ("客厅", "living"),
    ("主卧", "bedroom"), ("其他", "home"),
])
def test_existing_room_names_auto_resolve(client, auth, name, icon):
    room = create_room(client, auth, name)
    assert room["icon"] == "" and room["display_icon"] == icon


def test_container_icon_override_survives_rename_and_can_reset(client, auth):
    room = create_room(client, auth, "卧室")
    box = create_container(client, auth, room["id"], "衣柜")
    assert box["display_icon"] == "wardrobe"
    url = f"/api/containers/{box['id']}"
    changed = client.put(url, headers=auth, json={"icon": "tools"})
    assert changed.status_code == 200
    assert changed.json["data"]["display_icon"] == "tools"
    assert client.put(url, headers=auth, json={"name": "抽屉"}).json["data"]["display_icon"] == "tools"
    assert client.put(url, headers=auth, json={"icon": "<svg>"}).status_code == 422
    assert client.put(url, headers=auth, json={"icon": ""}).json["data"]["display_icon"] == "drawer"
    tree = client.get(f"/api/rooms/{room['id']}/tree", headers=auth).json["data"]
    assert tree["containers"][0]["display_icon"] == "drawer"


def test_icon_fields_are_added_to_an_existing_database(app, client, auth):
    room = create_room(client, auth, "客厅")
    box = create_container(client, auth, room["id"], "电视柜")
    with app.app_context():
        for table in ("rooms", "containers"):
            db.session.execute(text(f"ALTER TABLE {table} DROP COLUMN icon"))
        db.session.commit()
    upgraded = create_app(dict(app.config))
    with upgraded.test_client() as c:
        assert c.get(f"/api/rooms/{room['id']}", headers=auth).json["data"]["room"]["display_icon"] == "living"
        assert c.get(f"/api/containers/{box['id']}", headers=auth).json["data"]["display_icon"] == "cabinet"
