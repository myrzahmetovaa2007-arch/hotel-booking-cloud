from app.main import app, get_hotel_client
from fastapi.testclient import TestClient


class FakeHotels:
    def get_room(self, room_id):
        if room_id == 404:
            return None
        return {"id": room_id, "hotel_id": 1, "price_per_night": 10000}


app.dependency_overrides[get_hotel_client] = lambda: FakeHotels()

PAYLOAD = {"room_id": 1, "guest_name": "Aigerim", "guest_email": "a@example.com",
           "check_in": "2027-01-10", "check_out": "2027-01-13"}


def test_create_booking_calculates_price():
    with TestClient(app) as client:
        resp = client.post("/api/bookings", json=PAYLOAD)
        assert resp.status_code == 201
        body = resp.json()
        assert body["nights"] == 3
        assert body["total_price"] == 30000
        assert body["hotel_id"] == 1


def test_overlapping_booking_conflicts():
    with TestClient(app) as client:
        first = {**PAYLOAD, "room_id": 2}
        assert client.post("/api/bookings", json=first).status_code == 201
        overlap = {**first, "check_in": "2027-01-12", "check_out": "2027-01-15"}
        assert client.post("/api/bookings", json=overlap).status_code == 409
        adjacent = {**first, "check_in": "2027-01-13", "check_out": "2027-01-15"}
        assert client.post("/api/bookings", json=adjacent).status_code == 201


def test_cancel_frees_the_room():
    with TestClient(app) as client:
        data = {**PAYLOAD, "room_id": 3}
        bid = client.post("/api/bookings", json=data).json()["id"]
        assert client.post(f"/api/bookings/{bid}/cancel").json()["status"] == "cancelled"
        assert client.post("/api/bookings", json=data).status_code == 201


def test_validation_errors():
    with TestClient(app) as client:
        bad_dates = {**PAYLOAD, "check_out": "2027-01-09"}
        assert client.post("/api/bookings", json=bad_dates).status_code == 422
        bad_mail = {**PAYLOAD, "guest_email": "nope"}
        assert client.post("/api/bookings", json=bad_mail).status_code == 422
        assert client.post("/api/bookings", json={**PAYLOAD, "room_id": 404}).status_code == 404
        assert client.get("/api/bookings/99999").status_code == 404
