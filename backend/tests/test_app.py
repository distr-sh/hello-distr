def test_health(client):
    response = client.get("/health")

    assert response.status_code == 200
    assert response.json == {"status": "healthy", "database": "connected"}


def test_latest_message_default(client):
    response = client.get("/latest-message")

    assert response.status_code == 200
    assert response.text == "hello distr!"


def test_create_and_read_message(client):
    assert client.post("/messages", json={"text": "first"}).status_code == 201
    assert client.post("/messages", json={"text": "second"}).status_code == 201

    response = client.get("/latest-message")

    assert response.status_code == 200
    assert response.text == "second"


def test_create_duplicate_message(client):
    assert client.post("/messages", json={"text": "dup"}).status_code == 201

    response = client.post("/messages", json={"text": "dup"})

    assert response.status_code == 409


def test_create_message_validation(client):
    assert client.post("/messages", json={}).status_code == 400
    assert client.post("/messages", json={"text": "   "}).status_code == 400
    assert client.post("/messages", json={"text": 42}).status_code == 400
    assert client.post("/messages", json={"text": "x" * 81}).status_code == 400
    assert client.post("/messages", data="not json").status_code == 400


def test_cors_headers(client):
    response = client.get("/health")

    assert response.headers["Access-Control-Allow-Origin"] == "*"
