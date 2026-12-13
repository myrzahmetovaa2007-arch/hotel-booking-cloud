from app.main import app
from fastapi.testclient import TestClient


def test_health_and_ready():
    with TestClient(app) as client:
        assert client.get("/health").json() == {"status": "ok"}
        assert client.get("/ready").status_code == 200


def test_seeded_hotels_and_filter():
    with TestClient(app) as client:
        all_hotels = client.get("/api/hotels").json()
        assert len(all_hotels) >= 3
        astana = client.get("/api/hotels", params={"city": "astana"}).json()
        assert [h["city"] for h in astana] == ["Astana"]


def test_create_hotel_and_room():
    with TestClient(app) as client:
        hotel = client.post("/api/hotels", json={"name": "Test", "city": "Aktau", "stars": 4}).json()
        room = client.post(f"/api/hotels/{hotel['id']}/rooms",
                           json={"number": "7", "price_per_night": 20000}).json()
        assert room["hotel_id"] == hotel["id"]
        got = client.get(f"/api/rooms/{room['id']}").json()
        assert got["price_per_night"] == 20000


def test_validation_and_404():
    with TestClient(app) as client:
        assert client.post("/api/hotels", json={"name": "", "city": "X"}).status_code == 422
        assert client.get("/api/hotels/99999").status_code == 404
        assert client.get("/api/rooms/99999").status_code == 404


def test_metrics_exposed():
    with TestClient(app) as client:
        client.get("/api/hotels")
        body = client.get("/metrics").text
        assert "http_requests_total" in body
