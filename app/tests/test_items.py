import os
os.environ.setdefault("DATABASE_URL", "sqlite:///:memory:")

from src.app import create_app

def test_items_crud():
    app = create_app()
    client = app.test_client()

    # empty to start
    r = client.get("/items")
    assert r.status_code == 200
    assert r.get_json() == []

    # create one
    r = client.post("/items", json={"name": "widget"})
    assert r.status_code == 201
    created = r.get_json()
    assert created["id"] >= 1
    assert created["name"] == "widget"

    # list shows it
    r = client.get("/items")
    data = r.get_json()
    assert len(data) == 1
    assert data[0]["name"] == "widget"