import logging
import os
import time
from contextlib import asynccontextmanager
from datetime import date, datetime, timezone
from typing import Optional

import httpx
from fastapi import Depends, FastAPI, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field, model_validator
from sqlalchemy import Date, DateTime, Integer, String, select, text
from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column, sessionmaker

os.environ.setdefault("SERVICE_NAME", "booking-service")
from app.core import install_observability, make_engine, setup_logging  # noqa: E402

setup_logging()
log = logging.getLogger("booking-service")
engine = make_engine()
SessionLocal = sessionmaker(bind=engine, expire_on_commit=False)


class Base(DeclarativeBase):
    pass


class Booking(Base):
    __tablename__ = "bookings"
    id: Mapped[int] = mapped_column(primary_key=True)
    room_id: Mapped[int] = mapped_column(Integer, index=True)
    hotel_id: Mapped[int] = mapped_column(Integer, index=True)
    guest_name: Mapped[str] = mapped_column(String(200))
    guest_email: Mapped[str] = mapped_column(String(200), index=True)
    check_in: Mapped[date] = mapped_column(Date)
    check_out: Mapped[date] = mapped_column(Date)
    nights: Mapped[int] = mapped_column(Integer)
    total_price: Mapped[int] = mapped_column(Integer)
    status: Mapped[str] = mapped_column(String(20), default="confirmed")
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=lambda: datetime.now(timezone.utc)
    )


class BookingIn(BaseModel):
    room_id: int = Field(gt=0)
    guest_name: str = Field(min_length=1, max_length=200)
    guest_email: str = Field(pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
    check_in: date
    check_out: date

    @model_validator(mode="after")
    def dates_ok(self):
        if self.check_out <= self.check_in:
            raise ValueError("check_out must be later than check_in")
        return self


class BookingOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    room_id: int
    hotel_id: int
    guest_name: str
    guest_email: str
    check_in: date
    check_out: date
    nights: int
    total_price: int
    status: str


class HotelClient:
    """REST-клиент к hotel-service (межсервисное взаимодействие)."""

    def __init__(self) -> None:
        self.base = os.getenv("HOTEL_SERVICE_URL", "http://localhost:8001").rstrip("/")

    def get_room(self, room_id: int) -> Optional[dict]:
        try:
            resp = httpx.get(f"{self.base}/api/rooms/{room_id}", timeout=3.0)
        except httpx.HTTPError as exc:
            log.error("hotel-service unreachable: %s", exc)
            raise HTTPException(502, "hotel-service unavailable") from exc
        if resp.status_code == 404:
            return None
        if resp.status_code != 200:
            log.error("hotel-service returned %s", resp.status_code)
            raise HTTPException(502, "hotel-service error")
        return resp.json()


def get_hotel_client() -> HotelClient:
    return HotelClient()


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
    title="Booking Service", version="1.0.0", lifespan=lifespan,
    docs_url="/api/bookings/docs", openapi_url="/api/bookings/openapi.json",
)
install_observability(app)


@app.get("/", include_in_schema=False)
def root():
    return {"service": "booking-service", "status": "ok"}


@app.get("/health", include_in_schema=False)
def health():
    return {"status": "ok"}


@app.get("/ready", include_in_schema=False)
def ready(db: Session = Depends(get_db)):
    db.execute(text("SELECT 1"))
    return {"status": "ready"}


@app.post("/api/bookings", response_model=BookingOut, status_code=201)
def create_booking(data: BookingIn, db: Session = Depends(get_db),
                   hotels: HotelClient = Depends(get_hotel_client)):
    room = hotels.get_room(data.room_id)
    if room is None:
        raise HTTPException(404, "room not found")

    # пересечение интервалов: существующий.in < новый.out И существующий.out > новый.in
    conflict = db.scalar(
        select(Booking.id).where(
            Booking.room_id == data.room_id,
            Booking.status == "confirmed",
            Booking.check_in < data.check_out,
            Booking.check_out > data.check_in,
        ).limit(1)
    )
    if conflict:
        raise HTTPException(409, "room is already booked for these dates")

    nights = (data.check_out - data.check_in).days
    booking = Booking(
        room_id=data.room_id, hotel_id=room["hotel_id"],
        guest_name=data.guest_name, guest_email=data.guest_email,
        check_in=data.check_in, check_out=data.check_out, nights=nights,
        total_price=nights * room["price_per_night"],
    )
    db.add(booking)
    db.commit()
    log.info("booking %s created for room %s", booking.id, booking.room_id)
    return booking


@app.get("/api/bookings", response_model=list[BookingOut])
def list_bookings(guest_email: Optional[str] = None, room_id: Optional[int] = None,
                  limit: int = Query(50, ge=1, le=200), db: Session = Depends(get_db)):
    stmt = select(Booking).order_by(Booking.id.desc()).limit(limit)
    if guest_email:
        stmt = stmt.where(Booking.guest_email == guest_email)
    if room_id:
        stmt = stmt.where(Booking.room_id == room_id)
    return db.scalars(stmt).all()


@app.get("/api/bookings/{booking_id}", response_model=BookingOut)
def get_booking(booking_id: int, db: Session = Depends(get_db)):
    booking = db.get(Booking, booking_id)
    if not booking:
        raise HTTPException(404, "booking not found")
    return booking


@app.post("/api/bookings/{booking_id}/cancel", response_model=BookingOut)
def cancel_booking(booking_id: int, db: Session = Depends(get_db)):
    booking = db.get(Booking, booking_id)
    if not booking:
        raise HTTPException(404, "booking not found")
    booking.status = "cancelled"
    db.commit()
    return booking


if os.getenv("DEBUG_ENDPOINTS", "false").lower() == "true":

    @app.get("/api/debug/error", tags=["debug"])
    def debug_error():
        log.error("demo error triggered on purpose")
        raise HTTPException(500, "demo error")
