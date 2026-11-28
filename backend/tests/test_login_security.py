from concurrent.futures import ThreadPoolExecutor
from types import SimpleNamespace

from app.extensions import db
from app.models import Admin
from app.services import admin_service, login_limit_service as limits
from app.utils.jwt_secret import configure_jwt_secret


def sign_in(client, ip, password="wrong", username="admin", headers=None):
    return client.post(
        "/api/auth/login",
        json={"username": username, "password": password},
        environ_overrides={"REMOTE_ADDR": ip},
        headers=headers or {},
    )


def test_ipv6_login_cooldown_and_existing_session(client, auth, monkeypatch):
    now = [1_000]
    monkeypatch.setattr(limits, "time", SimpleNamespace(time=lambda: now[0]))
    for n in range(limits.PAIR_LIMIT):
        response = sign_in(client, f"2001:db8:0:8::{n + 1}",
                           headers={"X-Forwarded-For": f"192.0.2.{n + 1}"})
        assert response.status_code == 401
    good = "fixture Saturn jade river 27"
    response = sign_in(client, "2001:db8:0:8::20", good)
    assert response.status_code == 429
    assert response.headers["Retry-After"] == str(limits.WINDOW)
    assert response.json["data"]["retry_after"] == limits.WINDOW
    assert client.get("/api/auth/me", headers=auth).status_code == 200
    assert sign_in(client, "2001:db8:0:9::20", good).status_code == 200
    now[0] += limits.WINDOW - 1
    assert sign_in(client, "2001:db8:0:8::20", good).headers["Retry-After"] == "1"
    now[0] += 1
    assert sign_in(client, "2001:db8:0:8::20", good).status_code == 200


def test_multi_source_account_budget_and_unknown_response(client):
    first = sign_in(client, "192.0.2.1")
    missing = sign_in(client, "192.0.2.1", username="not-a-user")
    assert first.json == missing.json
    for n in range(2, limits.ACCOUNT_LIMIT + 1):
        assert sign_in(client, f"192.0.2.{n}", username="ADMIN").status_code == 401
    assert sign_in(client, "192.0.2.240").status_code == 429
    assert sign_in(client, "192.0.2.240", username="different").status_code == 401


def test_source_budget_covers_invalid_json(client):
    for _ in range(limits.SOURCE_LIMIT):
        assert client.post("/api/auth/login", data="malformed").status_code == 400
    assert sign_in(client, "::ffff:127.0.0.1").status_code == 429


def test_shared_db_reservations_are_atomic(app):
    def reserve(_):
        with app.app_context():
            return limits.reserve_account("192.0.2.7", "test")
    with ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(reserve, range(12)))
    assert results.count(None) == limits.PAIR_LIMIT
    assert all(retry is None or retry > 0 for retry in results)


def test_new_password_rules_do_not_break_legacy_account(client, app):
    old = "legacy123"
    new = "  一条适合在家使用的长口令不需要混合符号  "
    with app.app_context():
        admin = admin_service.get_by_username("admin")
        admin.set_password(old)
        db.session.commit()
    signed = sign_in(client, "192.0.2.2", old)
    assert signed.status_code == 200
    headers = {"Authorization": "Bearer " + signed.json["data"]["token"]}
    for weak in ["short123", "PASSWORDPASSWORD", "admin12345678900", "xy" * 12]:
        response = client.post("/api/auth/change-password", headers=headers,
                               json={"old_password": old, "new_password": weak})
        assert response.status_code == 422
    response = client.post("/api/auth/change-password", headers=headers,
                           json={"old_password": old, "new_password": new})
    assert response.status_code == 200
    assert sign_in(client, "192.0.2.2", new.strip()).status_code == 401
    assert sign_in(client, "192.0.2.2", new).status_code == 200


def test_member_and_cli_password_policy(client, app, auth):
    response = client.post("/api/auth/members", headers=auth,
                           json={"username": "new", "password": "passwordpassword"})
    assert response.status_code == 422
    r = app.test_cli_runner().invoke(args=["reset-password", "--username", "admin"],
                                    input="passwordpassword\npasswordpassword\n")
    assert r.exit_code != 0
    assert "太常见" in r.output
    with app.app_context():
        assert Admin.query.count() == 1


def test_example_jwt_secret_replaced_and_persisted(tmp_path):
    def config():
        return SimpleNamespace(instance_path=str(tmp_path),
                               config={"JWT_SECRET": "guiwei-dev-secret-change-me"})
    one, two = config(), config()
    configure_jwt_secret(one)
    configure_jwt_secret(two)
    assert one.config["JWT_SECRET"] == two.config["JWT_SECRET"]
    assert len(one.config["JWT_SECRET"]) >= 32
    assert one.config["JWT_SECRET"] != "guiwei-dev-secret-change-me"
