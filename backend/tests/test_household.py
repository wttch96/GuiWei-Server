import pytest
from langchain_core.messages import AIMessage

from app import create_app
from app.extensions import db
from app.models.base import utcnow
from app.services import admin_service, ai_service
from tests.conftest import create_room
from tests.test_ai import FakeModel


@pytest.fixture
def member(app, client):
    with app.app_context():
        user_id = admin_service.create_member("member", "fixture Linen river cloud 61").id
    data = client.post("/api/auth/login", json={"username": "member", "password": "fixture Linen river cloud 61"}).json["data"]
    assert data["admin"]["role"] == "member"
    return user_id, {"Authorization": "Bearer " + data["token"]}


def test_cli_provisions_member(app):
    result = app.test_cli_runner().invoke(
        args=["create-member", "--username", "guest"], input="fixture Lake orchid rain 52\nfixture Lake orchid rain 52\n"
    )
    assert result.exit_code == 0, result.output
    with app.app_context():
        assert admin_service.get_by_username("guest").role == "member"


def test_inventory_is_shared_but_management_denied(client, auth, member):
    user_id, headers = member
    room = create_room(client, auth)
    assert client.get("/api/auth/me", headers=headers).json["data"]["role"] == "member"
    assert client.get("/api/rooms", headers=headers).json["data"][0]["id"] == room["id"]
    item = client.post("/api/items", headers=headers, json={"name": "水杯", "room_id": room["id"]})
    assert item.status_code == 201, item.json
    item_id = item.json["data"]["id"]
    assert client.get(f"/api/items/{item_id}", headers=auth).status_code == 200
    for method, route in [
        ("GET", "/api/logs"), ("GET", "/api/ai/balance"), ("GET", "/api/ai/tools"),
        ("GET", "/api/ai/prompts"), ("PUT", "/api/ai/prompts/chat"),
        ("GET", "/api/photos"), ("GET", "/api/photos?item_id=bad"),
        ("DELETE", f"/api/items/{item_id}"), ("POST", "/api/rooms"),
        ("POST", "/api/photos/batch-delete"),
    ]:
        assert client.open(route, method=method, headers=headers).status_code == 403, route
    assert client.get(f"/api/photos?item_id={item_id}", headers=headers).status_code == 200
    logs = client.get("/api/logs?entity_type=item", headers=auth).json["data"]["items"]
    assert any(row["entity_id"] == item_id and row["actor_id"] == user_id for row in logs)


def test_member_ai_is_isolated_and_cannot_execute_admin_tool(app, client, auth, member, monkeypatch):
    app.config["DEEPSEEK_API_KEY"] = "synthetic"
    member_id, headers = member
    admin_id = client.get("/api/auth/me", headers=auth).json["data"]["id"]
    assert client.put(
        f"/api/auth/users/{admin_id}", headers=auth,
        json={"username": "admin", "nickname": "松柏", "household_role": "男主人"},
    ).status_code == 200
    assert client.put(
        f"/api/auth/users/{member_id}", headers=auth,
        json={"username": "member", "household_role": "女主人"},
    ).status_code == 200
    assert client.patch("/api/auth/me", headers=headers, json={"nickname": "玉兰"}).status_code == 200
    model = FakeModel([
        AIMessage(content="admin answer"),
        AIMessage(content="", tool_calls=[
            {"name": "create_room", "args": {"name": "不应写入"}, "id": "denied", "type": "tool_call"}
        ]),
        AIMessage(content="member answer"),
    ])
    monkeypatch.setattr(ai_service, "_build_llm", lambda: model)
    session = "same-session"
    base = "/api/ai/sessions/" + session
    assert client.post("/api/ai/chat", headers=auth, json={"session_id": session, "message": "admin private"}).status_code == 200
    assert client.get("/api/ai/sessions", headers=headers).json["data"] == []
    assert client.get(base + "/messages", headers=headers).json["data"] == []
    assert client.delete(base, headers=headers).status_code == 404
    result = client.post("/api/ai/chat", headers=headers, json={"session_id": session, "message": "member private"})
    assert result.status_code == 200, result.json
    assert result.json["data"]["tool_calls"] == []
    assert "create_room" not in {tool.name for tool in model.tools}
    assert "move_item" in {tool.name for tool in model.tools}
    assert "玉兰" not in model.received[0][0].content
    assert "松柏" in model.received[0][0].content and "男主人" in model.received[0][0].content
    assert all(value in model.received[1][0].content for value in ("member", "玉兰", "女主人"))
    assert "松柏" not in model.received[1][0].content
    assert not any("admin private" in str(message.content) for message in model.received[1])
    assert client.get("/api/rooms", headers=auth).json["data"] == []
    assert client.get(base + "/messages", headers=auth).json["data"][0]["content"] == "admin private"
    assert client.get(base + "/messages", headers=headers).json["data"][0]["content"] == "member private"
    assert client.delete(base, headers=headers).status_code == 200
    assert client.get(base + "/messages", headers=auth).json["data"][0]["content"] == "admin private"


def test_member_can_update_own_nickname_on_public_api(client, auth, member):
    member_id, headers = member
    endpoint = "/api/auth/me"
    public_listener = {"guiwei.local_management": False}
    before = client.get(endpoint, headers=auth).json["data"]
    change = {"nickname": "  小雨  ", "username": "admin", "role": "admin", "household_role": "男主人"}
    assert client.patch(endpoint, json=change).status_code == 401
    updated = client.patch(endpoint, headers=headers, json=change, environ_overrides=public_listener)
    assert updated.status_code == 200, updated.json
    user = updated.json["data"]
    assert user["id"] == member_id and user["nickname"] == "小雨"
    assert user["username"] == "member" and user["role"] == "member" and not user["household_role"]
    assert client.get(endpoint, headers=auth).json["data"] == before
    logs = client.get(f"/api/logs?actor_id={member_id}", headers=auth).json["data"]["items"]
    profile_change = next(row for row in logs if row["action"] == "update_account")
    assert profile_change["actor_id"] == member_id and profile_change["entity_id"] == member_id
    assert profile_change["detail"] == {"nickname": {"before": "", "after": "小雨"}}
    assert client.patch(endpoint, headers=headers, json={"nickname": "长" * 65}).status_code == 422
    cleared = client.patch(endpoint, headers=headers, json={"nickname": ""})
    assert cleared.json["data"]["nickname"] == ""


def test_support_number_links_to_sanitized_admin_log(client, auth, member):
    user_id, headers = member
    response = client.post("/api/ai/chat", headers=headers, json={"message": "not part of logs"})
    assert response.status_code == 503
    ref = response.json["data"]["support_ref"]
    assert ref in response.json["message"]
    assert "DEEPSEEK" not in response.text
    log = client.get("/api/logs?entity_type=support", headers=auth).json["data"]["items"][0]
    assert log["actor_id"] == user_id
    assert log["detail"]["ref"] == ref
    assert log["detail"]["endpoint"] == "ai.chat"
    assert log["detail"]["status"] == 503
    assert "not part of logs" not in str(log)


def test_migrates_legacy_admin_and_chat(app, client, auth):
    from sqlalchemy import text
    with app.app_context():
        db.session.execute(text("DROP TABLE ai_messages"))
        db.session.execute(text(
            "CREATE TABLE ai_messages (id INTEGER PRIMARY KEY, session_id VARCHAR(64) NOT NULL, "
            "role VARCHAR(16) NOT NULL, content TEXT NOT NULL, tool_trace TEXT NOT NULL, "
            "usage TEXT NOT NULL, created_at DATETIME NOT NULL, updated_at DATETIME NOT NULL)"
        ))
        db.session.execute(text("ALTER TABLE admins DROP COLUMN role"))
        db.session.execute(text(
            "INSERT INTO ai_messages (session_id, role, content, tool_trace, usage, created_at, updated_at) "
            "VALUES ('legacy', 'user', 'old history', '', '', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)"
        ))
        db.session.commit()
    upgraded = create_app(dict(app.config))
    with upgraded.test_client() as c:
        assert c.get("/api/auth/me", headers=auth).json["data"]["role"] == "admin"
        history = c.get("/api/ai/sessions/legacy/messages", headers=auth).json["data"]
        assert history[0]["content"] == "old history"


def test_web_member_provisioning_is_admin_only(client, auth, member):
    _, headers = member
    data = {"username": "onboarded", "password": "fixture Reef oak feather 53"}
    assert client.post("/api/auth/members", headers=headers, json=data).status_code == 403
    created = client.post("/api/auth/members", headers=auth, json=data)
    assert created.status_code == 201
    assert created.json["data"]["role"] == "member"
    assert "password" not in created.text
    assert client.post("/api/auth/members", headers=auth, json=data).status_code == 409
    assert client.post("/api/auth/login", json=data).status_code == 200


def test_user_management_requires_admin_on_local_listener(client, auth, member):
    _, headers = member
    for path in ("/api/auth/users", "/api/logs", "/api/tunnel/status"):
        assert client.get(path, headers=headers).status_code == 403
        assert client.get(path, headers=auth, environ_overrides={"guiwei.local_management": False}).status_code == 404
    assert client.get("/api/auth/me", headers=auth, environ_overrides={"guiwei.local_management": False}).status_code == 200


def test_temporary_disable_and_user_audit(client, auth, member, monkeypatch):
    from datetime import timedelta
    from app.models import admin as admin_model

    member_id, headers = member
    base = f"/api/auth/users/{member_id}"
    assert client.get("/api/rooms?private=do-not-copy", headers=headers).status_code == 200
    assert client.put(base, headers=auth, json={"username": "renamed"}).status_code == 200
    assert client.get("/api/auth/me", headers=headers).json["data"]["username"] == "renamed"
    until = utcnow() + timedelta(hours=1)
    disabled = client.put(f"{base}/status", headers=auth, json={"disabled_until": until.isoformat()})
    assert disabled.json["data"]["disabled"] is True
    assert client.get("/api/auth/me", headers=headers).status_code == 401
    credentials = {"username": "renamed", "password": "fixture Linen river cloud 61"}
    assert client.post("/api/auth/login", json=credentials).status_code == 401
    monkeypatch.setattr(admin_model, "utcnow", lambda: until + timedelta(seconds=1))
    assert client.get("/api/auth/me", headers=headers).status_code == 401
    assert client.post("/api/auth/login", json=credentials).status_code == 200
    logged = client.get(f"/api/logs?actor_id={member_id}", headers=auth).json["data"]["items"]
    assert all(row["actor_id"] == member_id for row in logged)
    room_log = next(row for row in logged if row["detail"].get("route") == "/api/rooms")
    assert room_log["actor_username"] == "member"
    assert room_log["detail"]["status"] == 200
    assert any(row["detail"].get("status") == 401 for row in logged)
    assert "do-not-copy" not in str(logged) and credentials["password"] not in str(logged)
