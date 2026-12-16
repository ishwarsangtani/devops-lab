from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


def test_root_reports_version():
    r = client.get("/")
    assert r.status_code == 200
    assert r.json()["service"] == "demo-app"


def test_health():
    assert client.get("/healthz").json() == {"status": "ok"}


def test_create_and_get_order():
    r = client.post("/orders", json={"item": "book", "quantity": 2})
    assert r.status_code == 201
    order_id = r.json()["id"]
    r = client.get(f"/orders/{order_id}")
    assert r.status_code == 200
    assert r.json()["item"] == "book"


def test_rejects_bad_quantity():
    assert client.post("/orders", json={"item": "book", "quantity": 0}).status_code == 400


def test_missing_order_is_404():
    assert client.get("/orders/999999").status_code == 404
