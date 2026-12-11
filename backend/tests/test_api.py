import base64
import uuid
from datetime import datetime, timedelta, timezone

import pytest
from fastapi.testclient import TestClient

from main import make_app

JPEG = b"\xff\xd8\xff\xe0" + b"0" * 100


def user():
    return {"X-User-Id": str(uuid.uuid4()), "X-User-Token": uuid.uuid4().hex}


def report(**over):
    body = {
        "report_id": str(uuid.uuid4()),
        "category": "ROCKFALL",
        "severity": "HIGH",
        "description": "Rocks on the trail",
        "latitude": 42.55,
        "longitude": 74.5,
        "location_accuracy": 8,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    body.update(over)
    return body


@pytest.fixture()
def client(tmp_path):
    app = make_app(str(tmp_path / "t.db"), str(tmp_path / "photos"), "mod-secret")
    return TestClient(app)


def test_create_list_and_no_duplicates(client):
    a = user()
    body = report(photo_base64=base64.b64encode(JPEG).decode(), photo_type="image/jpeg")
    r1 = client.post("/api/hazards", json=body, headers=a)
    assert r1.status_code == 201, r1.text
    j = r1.json()
    assert j["verification_status"] == "UNVERIFIED"
    assert j["confirmation_count"] == 0
    assert j["photo_url"].endswith("/photo")
    # The same report sent again (retry) is not copied.
    r2 = client.post("/api/hazards", json=body, headers=a)
    assert r2.status_code == 201
    items = client.get("/api/hazards", headers=user()).json()["items"]
    assert [x["report_id"] for x in items] == [body["report_id"]]
    assert client.get(j["photo_url"]).content == JPEG


def test_client_cannot_set_status(client):
    a = user()
    j = client.post("/api/hazards", json=report(verification_status="VERIFIED"), headers=a).json()
    assert j["verification_status"] == "UNVERIFIED"


def test_three_confirmations_and_one_vote_per_user(client):
    author = user()
    rid = client.post("/api/hazards", json=report(), headers=author).json()["report_id"]
    assert client.post(f"/api/hazards/{rid}/confirm", headers=author).status_code == 403
    b = user()
    for _ in range(3):  # the same person three times counts once
        j = client.post(f"/api/hazards/{rid}/confirm", headers=b).json()
    assert j["confirmation_count"] == 1
    assert j["my_vote"] == "confirm"
    client.post(f"/api/hazards/{rid}/confirm", headers=user())
    j = client.post(f"/api/hazards/{rid}/confirm", headers=user()).json()
    assert j["verification_status"] == "COMMUNITY_CONFIRMED"
    # Changing a vote replaces it.
    j = client.post(f"/api/hazards/{rid}/resolve", headers=b).json()
    assert j["confirmation_count"] == 2
    assert j["verification_status"] == "UNVERIFIED"


def test_resolved_by_votes(client):
    rid = client.post("/api/hazards", json=report(), headers=user()).json()["report_id"]
    for _ in range(3):
        j = client.post(f"/api/hazards/{rid}/resolve", headers=user()).json()
    assert j["verification_status"] == "RESOLVED"


def test_only_moderator_verifies(client):
    a = user()
    rid = client.post("/api/hazards", json=report(), headers=a).json()["report_id"]
    r = client.post(f"/api/hazards/{rid}/moderate", json={"status": "VERIFIED"}, headers=a)
    assert r.status_code == 403
    r = client.post(f"/api/hazards/{rid}/moderate", json={"status": "VERIFIED"},
                    headers={**a, "X-Moderator-Token": "mod-secret"})
    assert r.json()["verification_status"] == "VERIFIED"


def test_flags_hide_from_others_only(client):
    a = user()
    rid = client.post("/api/hazards", json=report(), headers=a).json()["report_id"]
    for _ in range(3):
        client.post(f"/api/hazards/{rid}/flag", headers=user())
    assert client.get("/api/hazards", headers=user()).json()["items"] == []
    assert len(client.get("/api/hazards", headers=a).json()["items"]) == 1


def test_identity(client):
    a = user()
    client.post("/api/hazards", json=report(), headers=a)
    wrong = {**a, "X-User-Token": uuid.uuid4().hex}
    assert client.get("/api/hazards", headers=wrong).status_code == 401
    assert client.get("/api/hazards").status_code == 422
    bad = {"X-User-Id": "x", "X-User-Token": uuid.uuid4().hex}
    assert client.get("/api/hazards", headers=bad).status_code == 401


def test_report_id_taken_by_someone_else(client):
    body = report()
    client.post("/api/hazards", json=body, headers=user())
    assert client.post("/api/hazards", json=body, headers=user()).status_code == 409


@pytest.mark.parametrize("over,code", [
    ({"latitude": 91}, 422),
    ({"category": "VOLCANO"}, 422),
    ({"severity": "EXTREME"}, 422),
    ({"report_id": "a b"}, 422),
    ({"description": "x" * 1001}, 422),
    ({"created_at": (datetime.now(timezone.utc) + timedelta(days=2)).isoformat()}, 422),
    ({"photo_base64": base64.b64encode(b"not an image").decode(), "photo_type": "image/jpeg"}, 422),
    ({"photo_base64": base64.b64encode(JPEG).decode(), "photo_type": "image/gif"}, 422),
    ({"photo_base64": base64.b64encode(b"\xff\xd8\xff" + b"0" * (3 * 1024 * 1024)).decode(),
      "photo_type": "image/jpeg"}, 413),
])
def test_validation(client, over, code):
    assert client.post("/api/hazards", json=report(**over), headers=user()).status_code == code


def test_unknown_report(client):
    assert client.get("/api/hazards/does-not-exist", headers=user()).status_code == 404


def test_assistant(tmp_path, monkeypatch):
    seen = {}

    def fake(system, messages):
        seen["system"] = system
        seen["messages"] = messages
        return "Позвоните 112."

    app = make_app(str(tmp_path / "a.db"), str(tmp_path / "p"), ai_call=fake)
    c = TestClient(app)
    a = user()
    body = {"language": "ru",
            "messages": [{"role": "user", "content": "Опасно сегодня?"}],
            "context": {"route": {"name": "Ала-Арча"}, "safe_risk": {"score_0_100": 41}}}
    r = c.post("/api/assistant", json=body, headers=a)
    assert r.status_code == 200, r.text
    assert r.json()["answer"] == "Позвоните 112."
    assert "Ала-Арча" in seen["system"] and "Russian" in seen["system"]
    assert "Never promise" in seen["system"]
    assert seen["messages"][-1]["content"] == "Опасно сегодня?"
    # Rules on input.
    bad = dict(body, messages=[{"role": "assistant", "content": "hi"}])
    assert c.post("/api/assistant", json=bad, headers=a).status_code == 422
    big = dict(body, context={"x": "y" * 13000})
    assert c.post("/api/assistant", json=big, headers=a).status_code == 413
    assert c.post("/api/assistant", json=body).status_code == 422
    # Limit per hour.
    for _ in range(29):
        c.post("/api/assistant", json=body, headers=a)
    assert c.post("/api/assistant", json=body, headers=a).status_code == 429


def test_assistant_without_key(tmp_path, monkeypatch):
    monkeypatch.delenv("ANTHROPIC_API_KEY", raising=False)
    c = TestClient(make_app(str(tmp_path / "b.db"), str(tmp_path / "p")))
    body = {"messages": [{"role": "user", "content": "hi"}]}
    assert c.post("/api/assistant", json=body, headers=user()).status_code == 503
