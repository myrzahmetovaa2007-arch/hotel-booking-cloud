from app.main import app, get_booking_client, get_storage
from fastapi.testclient import TestClient


class FakeBookings:
    def get_booking(self, booking_id):
        if booking_id == 404:
            return None
        status = "cancelled" if booking_id == 13 else "confirmed"
        return {"id": booking_id, "hotel_id": 5, "status": status}


class FakeStorage:
    enabled = True
    raw_bucket = "raw-uploads"
    processed_bucket = "processed-data"
    uploaded = []

    def put_raw_review(self, review_id, payload):
        self.uploaded.append((review_id, payload))

    def presign(self, method, bucket, key, expires=900):
        return f"https://signed.example/{bucket}/{key}?m={method}"


app.dependency_overrides[get_booking_client] = lambda: FakeBookings()

REVIEW = {"booking_id": 1, "guest_name": "John", "rating": 5, "text": "Great hotel!"}


def test_review_with_mock_translation_when_storage_disabled():
    class Disabled(FakeStorage):
        enabled = False

    app.dependency_overrides[get_storage] = lambda: Disabled()
    with TestClient(app) as client:
        body = client.post("/api/reviews", json=REVIEW).json()
        assert body["hotel_id"] == 5
        assert set(body["translations"]) == {"ru", "en", "kk"}
        got = client.get(f"/api/reviews/{body['id']}", params={"lang": "ru"}).json()
        assert got["display_text"].startswith("[mock ru]")


def test_review_is_sent_to_object_storage_when_enabled():
    storage = FakeStorage()
    app.dependency_overrides[get_storage] = lambda: storage
    with TestClient(app) as client:
        body = client.post("/api/reviews", json=REVIEW).json()
        assert body["translation_status"] == "pending"
        assert storage.uploaded and storage.uploaded[-1][0] == body["id"]
        url = client.get(f"/api/reviews/{body['id']}/export-url").json()["url"]
        assert "processed-data/translations/" in url
        up = client.post("/api/reviews/upload-url", params={"filename": "batch-1.json"}).json()
        assert up["key"] == "reviews/batch-1.json"


def test_rules_and_summary():
    app.dependency_overrides[get_storage] = lambda: FakeStorage()
    with TestClient(app) as client:
        assert client.post("/api/reviews", json={**REVIEW, "booking_id": 404}).status_code == 404
        assert client.post("/api/reviews", json={**REVIEW, "booking_id": 13}).status_code == 400
        assert client.post("/api/reviews", json={**REVIEW, "rating": 9}).status_code == 422
        client.post("/api/reviews", json={**REVIEW, "rating": 3})
        s = client.get("/api/reviews/summary", params={"hotel_id": 5}).json()
        assert s["reviews"] >= 1 and s["avg_rating"] is not None
