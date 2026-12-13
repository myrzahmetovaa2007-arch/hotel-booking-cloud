import logging
import os
import time
from contextlib import asynccontextmanager
from typing import Optional

from fastapi import Depends, FastAPI, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import ForeignKey, Integer, String, select, text
from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column, sessionmaker

os.environ.setdefault("SERVICE_NAME", "hotel-service")
from app.core import install_observability, make_engine, setup_logging  # noqa: E402

setup_logging()
log = logging.getLogger("hotel-service")
engine = make_engine()
SessionLocal = sessionmaker(bind=engine, expire_on_commit=False)


class Base(DeclarativeBase):
    pass


class Hotel(Base):
    __tablename__ = "hotels"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(200))
    city: Mapped[str] = mapped_column(String(100), index=True)
    stars: Mapped[int] = mapped_column(Integer, default=3)
    description: Mapped[str] = mapped_column(String(2000), default="")


class Room(Base):
    __tablename__ = "rooms"
    id: Mapped[int] = mapped_column(primary_key=True)
    hotel_id: Mapped[int] = mapped_column(ForeignKey("hotels.id"), index=True)
    number: Mapped[str] = mapped_column(String(20))
    room_type: Mapped[str] = mapped_column(String(50), default="standard")
    capacity: Mapped[int] = mapped_column(Integer, default=2)
    price_per_night: Mapped[int] = mapped_column(Integer)  # тенге


class HotelIn(BaseModel):
    name: str = Field(min_length=1, max_length=200)
    city: str = Field(min_length=1, max_length=100)
    stars: int = Field(default=3, ge=1, le=5)
    description: str = ""


class HotelOut(HotelIn):
    model_config = ConfigDict(from_attributes=True)
    id: int


class RoomIn(BaseModel):
    number: str = Field(min_length=1, max_length=20)
    room_type: str = "standard"
    capacity: int = Field(default=2, ge=1, le=10)
    price_per_night: int = Field(gt=0)


class RoomOut(RoomIn):
    model_config = ConfigDict(from_attributes=True)
    id: int
    hotel_id: int


def get_db():
    with SessionLocal() as db:
        yield db


def init_db(retries: int = 15) -> None:
    for attempt in range(1, retries + 1):
        try:
            Base.metadata.create_all(engine)
            return
        except Exception as exc:  # БД может подниматься дольше приложения
            log.warning("db not ready (%s/%s): %s", attempt, retries, exc)
            time.sleep(2)
    raise RuntimeError("database is unavailable")


def seed_demo() -> None:
    with SessionLocal() as db:
        if db.scalar(select(Hotel.id).limit(1)) is not None:
            return
        demo = [
            ("Nomad Palace", "Astana", 5, [("101", "standard", 2, 45000), ("201", "suite", 4, 95000)]),
            ("Silk Road Inn", "Almaty", 4, [("12", "standard", 2, 32000), ("14", "family", 4, 52000)]),
            ("Steppe Hostel", "Shymkent", 2, [("1", "dorm", 6, 6000)]),
        ]
        for name, city, stars, rooms in demo:
            hotel = Hotel(name=name, city=city, stars=stars, description=f"{name} — демо-отель")
            db.add(hotel)
            db.flush()
            for number, rtype, cap, price in rooms:
                db.add(Room(hotel_id=hotel.id, number=number, room_type=rtype,
                            capacity=cap, price_per_night=price))
        db.commit()
        log.info("demo data seeded")


@asynccontextmanager
async def lifespan(_: FastAPI):
    init_db()
    if os.getenv("SEED_DEMO", "false").lower() == "true":
        seed_demo()
    yield


app = FastAPI(
    title="Hotel Service", version="1.0.0", lifespan=lifespan,
    docs_url="/api/hotels/docs", openapi_url="/api/hotels/openapi.json",
)
install_observability(app)


@app.get("/", include_in_schema=False)
def root():
    return {"service": "hotel-service", "status": "ok"}


@app.get("/health", include_in_schema=False)
def health():
    return {"status": "ok"}


@app.get("/ready", include_in_schema=False)
def ready(db: Session = Depends(get_db)):
    db.execute(text("SELECT 1"))
    return {"status": "ready"}


@app.post("/api/hotels", response_model=HotelOut, status_code=201)
def create_hotel(data: HotelIn, db: Session = Depends(get_db)):
    hotel = Hotel(**data.model_dump())
    db.add(hotel)
    db.commit()
    return hotel


@app.get("/api/hotels", response_model=list[HotelOut])
def list_hotels(city: Optional[str] = None, min_stars: int = Query(1, ge=1, le=5),
                db: Session = Depends(get_db)):
    stmt = select(Hotel).where(Hotel.stars >= min_stars).order_by(Hotel.id)
    if city:
        stmt = stmt.where(Hotel.city.ilike(city))
    return db.scalars(stmt).all()


@app.get("/api/hotels/{hotel_id}", response_model=HotelOut)
def get_hotel(hotel_id: int, db: Session = Depends(get_db)):
    hotel = db.get(Hotel, hotel_id)
    if not hotel:
        raise HTTPException(404, "hotel not found")
    return hotel


@app.post("/api/hotels/{hotel_id}/rooms", response_model=RoomOut, status_code=201)
def create_room(hotel_id: int, data: RoomIn, db: Session = Depends(get_db)):
    if not db.get(Hotel, hotel_id):
        raise HTTPException(404, "hotel not found")
    room = Room(hotel_id=hotel_id, **data.model_dump())
    db.add(room)
    db.commit()
    return room


@app.get("/api/hotels/{hotel_id}/rooms", response_model=list[RoomOut])
def list_rooms(hotel_id: int, max_price: Optional[int] = None, db: Session = Depends(get_db)):
    stmt = select(Room).where(Room.hotel_id == hotel_id).order_by(Room.id)
    if max_price:
        stmt = stmt.where(Room.price_per_night <= max_price)
    return db.scalars(stmt).all()


@app.get("/api/rooms/{room_id}", response_model=RoomOut)
def get_room(room_id: int, db: Session = Depends(get_db)):
    room = db.get(Room, room_id)
    if not room:
        raise HTTPException(404, "room not found")
    return room


if os.getenv("DEBUG_ENDPOINTS", "false").lower() == "true":

    @app.get("/api/stress", tags=["debug"])
    def stress(ms: int = Query(200, ge=1, le=2000)):
        """Нагружает CPU на ms миллисекунд — для демонстрации срабатывания HPA."""
        end = time.perf_counter() + ms / 1000
        n = 0
        while time.perf_counter() < end:
            n += sum(i * i for i in range(500))
        return {"burned_ms": ms, "iterations": n}

    @app.get("/api/debug/error", tags=["debug"])
    def debug_error():
        """Пишет ERROR в лог — для демонстрации фильтра level=ERROR в Cloud Logging."""
        log.error("demo error triggered on purpose")
        raise HTTPException(500, "demo error")
