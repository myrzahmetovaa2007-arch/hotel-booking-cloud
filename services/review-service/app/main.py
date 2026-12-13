import json
import logging
import os
import time
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from typing import Optional

import boto3
import httpx
from botocore.config import Config
from fastapi import Depends, FastAPI, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import DateTime, ForeignKey, Integer, String, Text, UniqueConstraint, func, select, text
from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column, sessionmaker

os.environ.setdefault("SERVICE_NAME", "review-service")
from app.core import install_observability, make_engine, setup_logging  # noqa: E402

setup_logging()
log = logging.getLogger("review-service")
engine = make_engine()
SessionLocal = sessionmaker(bind=engine, expire_on_commit=False)

TARGET_LANGS = [x for x in os.getenv("TARGET_LANGS", "ru,en,kk").split(",") if x]


class Base(DeclarativeBase):
    pass


class Review(Base):
    __tablename__ = "reviews"
    id: Mapped[int] = mapped_column(primary_key=True)
    booking_id: Mapped[int] = mapped_column(Integer, index=True)
    hotel_id: Mapped[int] = mapped_column(Integer, index=True)
    guest_name: Mapped[str] = mapped_column(String(200))
    rating: Mapped[int] = mapped_column(Integer)
    text: Mapped[str] = mapped_column(Text)
    original_language: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=lambda: datetime.now(timezone.utc)
    )


class ReviewTranslation(Base):
    """Заполняется Cloud Function (Yandex Translate API) или mock-режимом локально."""

    __tablename__ = "review_translations"
    __table_args__ = (UniqueConstraint("review_id", "lang", name="uq_review_lang"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    review_id: Mapped[int] = mapped_column(ForeignKey("reviews.id"), index=True)
    lang: Mapped[str] = mapped_column(String(10))
    text: Mapped[str] = mapped_column(Text)
    source_lang: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)


class ReviewIn(BaseModel):
    booking_id: int = Field(gt=0)
    guest_name: str = Field(min_length=1, max_length=200)
    rating: int = Field(ge=1, le=5)
    text: str = Field(min_length=1, max_length=5000)


class ReviewOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    booking_id: int
    hotel_id: int
    guest_name: str
    rating: int
    text: str
    original_language: Optional[str] = None
    created_at: datetime
    translations: dict[str, str] = {}
    display_text: str = ""
    translation_status: str = "pending"


class BookingClient:
    """REST-клиент к booking-service: отзыв можно оставить только по подтверждённой брони."""

    def __init__(self) -> None:
        self.base = os.getenv("BOOKING_SERVICE_URL", "http://localhost:8002").rstrip("/")

    def get_booking(self, booking_id: int) -> Optional[dict]:
        try:
            resp = httpx.get(f"{self.base}/api/bookings/{booking_id}", timeout=3.0)
        except httpx.HTTPError as exc:
            log.error("booking-service unreachable: %s", exc)
            raise HTTPException(502, "booking-service unavailable") from exc
        if resp.status_code == 404:
            return None
        if resp.status_code != 200:
            raise HTTPException(502, "booking-service error")
        return resp.json()


def get_booking_client() -> BookingClient:
    return BookingClient()


class Storage:
    """Object Storage (S3-совместимый). Presigned URL — доступ к приватным файлам без раздачи ключей."""

    def __init__(self) -> None:
        self.enabled = os.getenv("S3_ENABLED", "false").lower() == "true"
        self.raw_bucket = os.getenv("RAW_BUCKET", "raw-uploads")
        self.processed_bucket = os.getenv("PROCESSED_BUCKET", "processed-data")
        self._client = None

    @property
    def client(self):
        if self._client is None:
            self._client = boto3.client(
                "s3",
                endpoint_url=os.getenv("S3_ENDPOINT", "https://storage.yandexcloud.net"),
                region_name=os.getenv("S3_REGION", "ru-central1"),
                aws_access_key_id=os.getenv("S3_ACCESS_KEY"),
                aws_secret_access_key=os.getenv("S3_SECRET_KEY"),
                config=Config(signature_version="s3v4"),
            )
        return self._client

    def put_raw_review(self, review_id: int, payload: dict) -> None:
        self.client.put_object(
            Bucket=self.raw_bucket, Key=f"reviews/{review_id}.json",
            Body=json.dumps(payload, ensure_ascii=False).encode(), ContentType="application/json",
        )

    def presign(self, method: str, bucket: str, key: str, expires: int = 900) -> str:
        return self.client.generate_presigned_url(
            method, Params={"Bucket": bucket, "Key": key}, ExpiresIn=expires
        )


def get_storage() -> Storage:
    return Storage()


def get_db():
    with SessionLocal() as db:
        yield db


def init_db(retries: int = 15) -> None:
    for attempt in range(1, retries + 1):
        try:
            Base.metadata.create_all(engine)
            return
        except Exception as exc:
            log.warning("db not ready (%s/%s): %s", attempt, retries, exc)
            time.sleep(2)
    raise RuntimeError("database is unavailable")


@asynccontextmanager
async def lifespan(_: FastAPI):
    init_db()
    yield


app = FastAPI(
    title="Review Service", version="1.0.0", lifespan=lifespan,
    docs_url="/api/reviews/docs", openapi_url="/api/reviews/openapi.json",
)
install_observability(app)


def to_out(db: Session, review: Review, lang: Optional[str] = None) -> ReviewOut:
    rows = db.scalars(select(ReviewTranslation).where(ReviewTranslation.review_id == review.id)).all()
    translations = {r.lang: r.text for r in rows}
    out = ReviewOut.model_validate(review)
    out.translations = translations
    out.translation_status = "done" if translations else "pending"
    out.display_text = translations.get(lang, review.text) if lang else review.text
    return out


@app.get("/", include_in_schema=False)
def root():
    return {"service": "review-service", "status": "ok"}


@app.get("/health", include_in_schema=False)
def health():
    return {"status": "ok"}


@app.get("/ready", include_in_schema=False)
def ready(db: Session = Depends(get_db)):
    db.execute(text("SELECT 1"))
    return {"status": "ready"}


@app.post("/api/reviews", response_model=ReviewOut, status_code=201)
def create_review(data: ReviewIn, db: Session = Depends(get_db),
                  bookings: BookingClient = Depends(get_booking_client),
                  storage: Storage = Depends(get_storage)):
    booking = bookings.get_booking(data.booking_id)
    if booking is None:
        raise HTTPException(404, "booking not found")
    if booking["status"] != "confirmed":
        raise HTTPException(400, "reviews are allowed only for confirmed bookings")

    review = Review(booking_id=data.booking_id, hotel_id=booking["hotel_id"],
                    guest_name=data.guest_name, rating=data.rating, text=data.text)
    db.add(review)
    db.commit()

    if storage.enabled:
        # Событийная архитектура: файл в raw-uploads запускает Cloud Function -> Translate API -> БД
        try:
            storage.put_raw_review(review.id, {
                "review_id": review.id, "hotel_id": review.hotel_id,
                "guest_name": review.guest_name, "text": review.text,
            })
        except Exception:
            log.exception("failed to upload review %s to object storage", review.id)
    elif os.getenv("TRANSLATE_FALLBACK", "") == "mock":
        for lang in TARGET_LANGS:  # только для локальной разработки, без облака
            db.add(ReviewTranslation(review_id=review.id, lang=lang, source_lang="auto",
                                     text=f"[mock {lang}] {review.text}"))
        db.commit()
    return to_out(db, review)


@app.get("/api/reviews", response_model=list[ReviewOut])
def list_reviews(hotel_id: Optional[int] = None, lang: Optional[str] = Query(None, max_length=10),
                 limit: int = Query(50, ge=1, le=200), db: Session = Depends(get_db)):
    stmt = select(Review).order_by(Review.id.desc()).limit(limit)
    if hotel_id:
        stmt = stmt.where(Review.hotel_id == hotel_id)
    return [to_out(db, r, lang) for r in db.scalars(stmt).all()]


@app.get("/api/reviews/summary")
def summary(hotel_id: int, db: Session = Depends(get_db)):
    count, avg = db.execute(
        select(func.count(Review.id), func.avg(Review.rating)).where(Review.hotel_id == hotel_id)
    ).one()
    return {"hotel_id": hotel_id, "reviews": count, "avg_rating": round(float(avg), 2) if avg else None}


@app.get("/api/reviews/{review_id}", response_model=ReviewOut)
def get_review(review_id: int, lang: Optional[str] = Query(None, max_length=10),
               db: Session = Depends(get_db)):
    review = db.get(Review, review_id)
    if not review:
        raise HTTPException(404, "review not found")
    return to_out(db, review, lang)


@app.post("/api/reviews/upload-url")
def upload_url(filename: str = Query(pattern=r"^[\w\-]+\.json$"), storage: Storage = Depends(get_storage)):
    """Presigned PUT: клиент загружает JSON напрямую в raw-uploads (запускает Cloud Function)."""
    if not storage.enabled:
        raise HTTPException(503, "object storage is disabled")
    key = f"reviews/{filename}"
    return {"bucket": storage.raw_bucket, "key": key, "expires_in": 900,
            "url": storage.presign("put_object", storage.raw_bucket, key)}


@app.get("/api/reviews/{review_id}/export-url")
def export_url(review_id: int, db: Session = Depends(get_db), storage: Storage = Depends(get_storage)):
    """Presigned GET на приватный файл с переводами в processed-data."""
    if not storage.enabled:
        raise HTTPException(503, "object storage is disabled")
    if not db.get(Review, review_id):
        raise HTTPException(404, "review not found")
    key = f"translations/{review_id}.json"
    return {"bucket": storage.processed_bucket, "key": key, "expires_in": 900,
            "url": storage.presign("get_object", storage.processed_bucket, key)}


if os.getenv("DEBUG_ENDPOINTS", "false").lower() == "true":

    @app.get("/api/debug/error", tags=["debug"])
    def debug_error():
        log.error("demo error triggered on purpose")
        raise HTTPException(500, "demo error")
