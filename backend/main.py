"""SmartQueue FastAPI Backend — fully type-annotated."""
from __future__ import annotations

import datetime
import math
import os
import uvicorn
import requests

from fastapi import Depends, FastAPI, HTTPException, Query, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from sqlalchemy.orm import Session
from typing import Any, Dict, List, Optional


import models
import schemas
from database import engine, get_db

# ── Bootstrap ────────────────────────────────────────────────────────────
models.Base.metadata.create_all(bind=engine)

def _migrate_db() -> None:
    from sqlalchemy import text
    with engine.connect() as conn:
        try:
            conn.execute(text("ALTER TABLE queue_tokens ADD COLUMN is_emergency BOOLEAN DEFAULT 0;"))
            conn.commit()
        except Exception:
            pass  # Column already exists

_migrate_db()

# ── Seed temples on startup ───────────────────────────────────────────────
_TEMPLE_SEED_DATA = [
    dict(temple_key='t1', name='Tirumala Tirupati Temple', location='Tirupati, Andhra Pradesh',
         image_url='http://127.0.0.1:8000/static/tirumala.png',
         status='OPEN NOW', queue_status='Moderate Queue', wait_time='42 min', crowd_level='Medium',
         best_time='6:00 AM – 8:30 AM', best_day='Tuesday', slots_left='2,450', next_slot='4:30 PM', booking_type='Special Darshan'),
    dict(temple_key='t2', name='Sabarimala', location='Pathanamthitta, Kerala',
         image_url='https://images.unsplash.com/photo-1601056581177-3eec57813ba6?q=80&w=800&auto=format&fit=crop',
         status='LIMITED SLOTS', queue_status='Heavy Crowd', wait_time='96 min', crowd_level='High',
         best_time='4:00 AM – 6:00 AM', best_day='Wednesday', slots_left='320', next_slot='5:15 AM', booking_type='Virtual Queue'),
    dict(temple_key='t3', name='Vaishno Devi', location='Katra, Jammu and Kashmir',
         image_url='https://images.unsplash.com/photo-1596489379685-61066d7bd492?q=80&w=800&auto=format&fit=crop',
         status='VIP AVAILABLE', queue_status='Low Queue', wait_time='14 min', crowd_level='Low',
         best_time='7:00 AM – 10:00 AM', best_day='Thursday', slots_left='1,120', next_slot='11:00 AM', booking_type='Yatra Registration'),
    dict(temple_key='t4', name='Kashi Vishwanath', location='Varanasi, Uttar Pradesh',
         image_url='https://images.unsplash.com/photo-1561361513-2d000a50f0dc?q=80&w=800&auto=format&fit=crop',
         status='SPECIAL DARSHAN', queue_status='Moderate Queue', wait_time='28 min', crowd_level='Medium',
         best_time='5:30 AM – 7:30 AM', best_day='Monday', slots_left='860', next_slot='3:00 PM', booking_type='Darshan Booking'),
    dict(temple_key='t5', name='Meenakshi Amman Temple', location='Madurai, Tamil Nadu',
         image_url='https://images.unsplash.com/photo-1627885061413-548c2bc16db9?q=80&w=800&auto=format&fit=crop',
         status='OPEN NOW', queue_status='Low Queue', wait_time='8 min', crowd_level='Low',
         best_time='2:00 PM – 4:00 PM', best_day='Wednesday', slots_left='540', next_slot='2:15 PM', booking_type='Special Entry'),
    dict(temple_key='t6', name='Yadadri Lakshmi Narasimha Temple', location='Yadadri, Telangana',
         image_url='https://images.unsplash.com/photo-1626016534601-7a7e71c05e91?q=80&w=800&auto=format&fit=crop',
         status='OPEN NOW', queue_status='Low Queue', wait_time='20 min', crowd_level='Low',
         best_time='7:00 AM – 9:00 AM', best_day='Friday', slots_left='800', next_slot='8:00 AM', booking_type='Darshan Booking'),
    dict(temple_key='t7', name='Guruvayur Temple', location='Guruvayur, Kerala',
         image_url='https://images.unsplash.com/photo-1600093463592-8e36ae95ef56?q=80&w=800&auto=format&fit=crop',
         status='OPEN NOW', queue_status='Moderate Queue', wait_time='35 min', crowd_level='Medium',
         best_time='5:00 AM – 7:00 AM', best_day='Thursday', slots_left='1,200', next_slot='6:00 AM', booking_type='Special Darshan'),
    dict(temple_key='t8', name='Sri Ranganathaswamy Temple', location='Srirangam, Tamil Nadu',
         image_url='https://images.unsplash.com/photo-1582560475093-ba66accbc424?q=80&w=800&auto=format&fit=crop',
         status='OPEN NOW', queue_status='Low Queue', wait_time='15 min', crowd_level='Low',
         best_time='8:00 AM – 10:00 AM', best_day='Saturday', slots_left='2,000', next_slot='9:00 AM', booking_type='Darshan Booking'),
    dict(temple_key='t9', name='Mahakaleshwar Temple', location='Ujjain, Madhya Pradesh',
         image_url='https://images.unsplash.com/photo-1599487488170-d11ec9c172f0?q=80&w=800&auto=format&fit=crop',
         status='SPECIAL DARSHAN', queue_status='Heavy Crowd', wait_time='60 min', crowd_level='High',
         best_time='4:00 AM – 5:30 AM', best_day='Monday', slots_left='400', next_slot='4:30 AM', booking_type='Bhasma Aarti'),
    dict(temple_key='t10', name='Somnath Temple', location='Somnath, Gujarat',
         image_url='https://images.unsplash.com/photo-1613628993003-080bbc3f2b20?q=80&w=800&auto=format&fit=crop',
         status='OPEN NOW', queue_status='Low Queue', wait_time='10 min', crowd_level='Low',
         best_time='7:00 AM – 9:00 AM', best_day='Sunday', slots_left='3,000', next_slot='8:00 AM', booking_type='General Darshan'),
]


_RESTAURANT_SEED_DATA = [
    dict(restaurant_key='r1', name='Barbeque Nation', cuisine='North Indian, BBQ, Buffets', location='Indiranagar, Bengaluru',
         latitude=12.9716, longitude=77.5946, rating=4.6,
         image_url='https://images.unsplash.com/photo-1544025162-d76694265947?q=80&w=800&auto=format&fit=crop',
         avg_wait_minutes=25, queue_status='Moderate Queue', crowd_level='MODERATE', table_types_available='2-Seater, 4-Seater, Large Group'),
    dict(restaurant_key='r2', name='Mainland China', cuisine='Chinese, Asian', location='Jubilee Hills, Hyderabad',
         latitude=17.4319, longitude=78.4072, rating=4.5,
         image_url='https://images.unsplash.com/photo-1555396273-367ea4eb4db5?q=80&w=800&auto=format&fit=crop',
         avg_wait_minutes=15, queue_status='Low Queue', crowd_level='LOW', table_types_available='2-Seater, 4-Seater'),
    dict(restaurant_key='r3', name='Saravana Bhavan', cuisine='South Indian Vegetarian', location='Connaught Place, New Delhi',
         latitude=28.6315, longitude=77.2167, rating=4.7,
         image_url='https://images.unsplash.com/photo-1610192244261-3f33de3f55e4?q=80&w=800&auto=format&fit=crop',
         avg_wait_minutes=35, queue_status='Heavy Queue', crowd_level='HIGH', table_types_available='2-Seater, 4-Seater, Family'),
    dict(restaurant_key='r4', name='Olive Bistro & Bar', cuisine='Italian, Mediterranean', location='Cyberabad, Hyderabad',
         latitude=17.4399, longitude=78.3807, rating=4.8,
         image_url='https://images.unsplash.com/photo-1517248135467-4c7edcad34c4?q=80&w=800&auto=format&fit=crop',
         avg_wait_minutes=20, queue_status='Low Queue', crowd_level='LOW', table_types_available='Couple, 4-Seater Outdoor'),
]


def _seed_temples(db: Session) -> None:
    """Seed temple data on first run."""
    if db.query(models.Temple).count() > 0:
        return
    for t in _TEMPLE_SEED_DATA:
        db.add(models.Temple(**t))
    db.commit()


def _seed_restaurants(db: Session) -> None:
    """Seed restaurant data on first run."""
    if db.query(models.Restaurant).count() > 0:
        return
    for r in _RESTAURANT_SEED_DATA:
        db.add(models.Restaurant(**r))
    db.commit()


from database import SessionLocal as _SessionLocal

def _run_startup_seed() -> None:
    db = _SessionLocal()
    try:
        _seed_temples(db)
        _seed_restaurants(db)
    finally:
        db.close()

_run_startup_seed()

app = FastAPI(title="SmartQueue Production API")

if os.path.exists("static"):
    app.mount("/static", StaticFiles(directory="static"), name="static")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ── WebSocket Manager ───────────────────────────────────────────────────

class ConnectionManager:
    """Manages active WebSocket connections grouped by hospital/service ID."""
    def __init__(self) -> None:
        self.active_connections: Dict[int, List[WebSocket]] = {}

    async def connect(self, hospital_id: int, websocket: WebSocket) -> None:
        await websocket.accept()
        if hospital_id not in self.active_connections:
            self.active_connections[hospital_id] = []
        self.active_connections[hospital_id].append(websocket)

    def disconnect(self, hospital_id: int, websocket: WebSocket) -> None:
        if hospital_id in self.active_connections:
            if websocket in self.active_connections[hospital_id]:
                self.active_connections[hospital_id].remove(websocket)
            if not self.active_connections[hospital_id]:
                del self.active_connections[hospital_id]

    async def broadcast_queue_update(self, hospital_id: int, data: Dict[str, Any]) -> None:
        if hospital_id in self.active_connections:
            for connection in list(self.active_connections[hospital_id]):
                try:
                    await connection.send_json(data)
                except Exception:
                    self.disconnect(hospital_id, connection)


manager = ConnectionManager()

# ── Helpers ───────────────────────────────────────────────────────────────


def haversine_distance_km(
    lat1: float, lon1: float, lat2: float, lon2: float
) -> float:
    """Return great-circle distance in kilometres."""
    R = 6371.0
    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lon2 - lon1)
    a = (
        math.sin(dlat / 2) ** 2
        + math.cos(math.radians(lat1))
        * math.cos(math.radians(lat2))
        * math.sin(dlon / 2) ** 2
    )
    c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))
    return R * c


def _seed_doctors_and_queue(db: Session, hospital: models.Hospital) -> None:
    """Attach two default doctors and a queue token to a newly-created hospital."""
    doc1 = models.Doctor(
        hospital_id=hospital.id,
        name="Dr. Alice Smith",
        specialization="Cardiologist",
    )
    doc2 = models.Doctor(
        hospital_id=hospital.id,
        name="Dr. Bob Johnson",
        specialization="Neurologist",
    )
    db.add_all([doc1, doc2])
    queue = models.QueueToken(
        hospital_id=hospital.id, current_token=12, waiting_count=4
    )
    db.add(queue)
    db.commit()


def fetch_and_store_osm_hospitals(
    db: Session, lat: float, lon: float, radius: int = 5000
) -> None:
    """Pull hospitals from the OSM Overpass API and persist new ones."""
    query = f"""
    [out:json][timeout:25];
    (
      node["amenity"="hospital"](around:{radius},{lat},{lon});
      way["amenity"="hospital"](around:{radius},{lat},{lon});
      relation["amenity"="hospital"](around:{radius},{lat},{lon});
    );
    out center 300;
    """
    try:
        hdrs: Dict[str, str] = {"User-Agent": "SmartQueueApp/1.0"}
        response = requests.post(
            "https://overpass-api.de/api/interpreter",
            data={"data": query},
            headers=hdrs,
        )
        if response.status_code != 200:
            return

        elements: List[Dict[str, Any]] = response.json().get("elements", [])
        for el in elements:
            osm_id = str(el["id"])
            if db.query(models.Hospital).filter(models.Hospital.osm_id == osm_id).first():
                continue

            tags: Dict[str, Any] = el.get("tags", {})
            name: str = tags.get("name", "Unknown Hospital")
            if name == "Unknown Hospital":
                continue

            center: Dict[str, Any] = el.get("center", {})
            h_lat = float(el.get("lat") or center.get("lat") or 0.0)
            h_lon = float(el.get("lon") or center.get("lon") or 0.0)

            raw_parts: List[Optional[str]] = [
                tags.get("addr:street"),
                tags.get("addr:city"),
            ]
            address: str = ", ".join(p for p in raw_parts if p) or "Nearby Location"

            hospital = models.Hospital(
                osm_id=osm_id,
                name=name,
                address=address,
                latitude=h_lat,
                longitude=h_lon,
                rating=4.5,
                image_url=(
                    "https://images.unsplash.com/photo-1519494026892-80bbd2d6fd0d"
                    "?q=80&w=300&auto=format&fit=crop"
                ),
                crowd_level="LOW",
                avg_wait_minutes=15,
                is_open=True,
            )
            db.add(hospital)
            db.commit()
            db.refresh(hospital)
            _seed_doctors_and_queue(db, hospital)

    except Exception as exc:  # noqa: BLE001
        print(f"Error fetching from OSM: {exc}")


# ── Endpoints ────────────────────────────────────────────────────────────

@app.get("/api/hospitals/nearby", response_model=List[schemas.HospitalResponse])
def get_nearby_hospitals(
    lat: float,
    lon: float,
    radius: int = 5000,
    db: Session = Depends(get_db),
) -> List[schemas.HospitalResponse]:
    fetch_and_store_osm_hospitals(db, lat, lon, radius)

    hospitals: List[models.Hospital] = db.query(models.Hospital).all()
    results: List[schemas.HospitalResponse] = []
    for h in hospitals:
        dist = haversine_distance_km(lat, lon, h.latitude, h.longitude)
        if dist <= (radius / 1000.0):
            h_model = schemas.HospitalResponse.model_validate(h)
            h_model.distance_km = dist
            results.append(h_model)

    results.sort(key=lambda x: x.distance_km or 0.0)
    return results[:100]


@app.get("/api/hospitals/search", response_model=List[schemas.HospitalResponse])
def search_hospitals(
    q: str,
    lat: float,
    lon: float,
    db: Session = Depends(get_db),
) -> List[schemas.HospitalResponse]:
    osm_ids_fetched: List[str] = []
    try:
        hdrs: Dict[str, str] = {"User-Agent": "SmartQueueApp/1.0"}
        params: Dict[str, Any] = {
            "q": q,
            "format": "json",
            "addressdetails": 1,
            "limit": 10,
        }
        response = requests.get(
            "https://nominatim.openstreetmap.org/search",
            params=params,
            headers=hdrs,
        )

        if response.status_code == 200:
            data: List[Dict[str, Any]] = response.json()
            for el in data:
                osm_id = str(el.get("osm_id", ""))
                if not osm_id:
                    continue
                osm_ids_fetched.append(osm_id)

                if db.query(models.Hospital).filter(
                    models.Hospital.osm_id == osm_id
                ).first():
                    continue

                name: str = el.get("name") or el.get("display_name", "").split(",")[0]

                addr_dict: Dict[str, Any] = el.get("address", {})
                raw_parts: List[Optional[str]] = [
                    addr_dict.get("road"),
                    addr_dict.get("suburb"),
                    addr_dict.get("city"),
                    addr_dict.get("state"),
                ]
                address: str = (
                    ", ".join(p for p in raw_parts if p)
                    or el.get("display_name", "Unknown Location")
                )

                h_lat = float(el.get("lat", 0))
                h_lon = float(el.get("lon", 0))

                hospital = models.Hospital(
                    osm_id=osm_id,
                    name=name,
                    address=address,
                    latitude=h_lat,
                    longitude=h_lon,
                    rating=4.5,
                    image_url=(
                        "https://images.unsplash.com/photo-1519494026892-80bbd2d6fd0d"
                        "?q=80&w=300&auto=format&fit=crop"
                    ),
                    crowd_level="LOW",
                    avg_wait_minutes=15,
                    is_open=True,
                )
                db.add(hospital)
                db.commit()
                db.refresh(hospital)
                _seed_doctors_and_queue(db, hospital)

    except Exception as exc:  # noqa: BLE001
        print(f"Error fetching from Nominatim: {exc}")

    if osm_ids_fetched:
        hospitals: List[models.Hospital] = (
            db.query(models.Hospital)
            .filter(
                (models.Hospital.name.ilike(f"%{q}%"))
                | (models.Hospital.osm_id.in_(osm_ids_fetched))
            )
            .all()
        )
    else:
        hospitals = (
            db.query(models.Hospital)
            .filter(models.Hospital.name.ilike(f"%{q}%"))
            .all()
        )

    results: List[schemas.HospitalResponse] = []
    for h in hospitals:
        dist = haversine_distance_km(lat, lon, h.latitude, h.longitude)
        h_model = schemas.HospitalResponse.model_validate(h)
        h_model.distance_km = dist
        results.append(h_model)

    results.sort(key=lambda x: x.distance_km or 0.0)
    return results


@app.get(
    "/api/hospitals/{hospital_id}/doctors",
    response_model=List[schemas.DoctorResponse],
)
def get_hospital_doctors(
    hospital_id: int, db: Session = Depends(get_db)
) -> List[models.Doctor]:
    return (
        db.query(models.Doctor)
        .filter(models.Doctor.hospital_id == hospital_id)
        .all()
    )


@app.get("/api/queue/{hospital_id}", response_model=schemas.QueueTokenResponse)
def get_hospital_queue(
    hospital_id: int, db: Session = Depends(get_db)
) -> models.QueueToken:
    queue: Optional[models.QueueToken] = (
        db.query(models.QueueToken)
        .filter(models.QueueToken.hospital_id == hospital_id)
        .first()
    )
    if not queue:
        raise HTTPException(status_code=404, detail="Queue not found")
    return queue


@app.websocket("/ws/queue/{hospital_id}")
async def websocket_queue_endpoint(websocket: WebSocket, hospital_id: int) -> None:
    """Real-time WebSocket connection for live queue token updates."""
    await manager.connect(hospital_id, websocket)
    try:
        while True:
            # Keep connection open and await ping/pong messages
            data = await websocket.receive_text()
            if data == "ping":
                await websocket.send_text("pong")
    except WebSocketDisconnect:
        manager.disconnect(hospital_id, websocket)
    except Exception:
        manager.disconnect(hospital_id, websocket)


@app.post("/api/queue/{hospital_id}/book")
async def book_queue_token(
    hospital_id: int,
    request_data: Optional[schemas.BookTokenRequest] = None,
    db: Session = Depends(get_db),
) -> Dict[str, Any]:
    queue: Optional[models.QueueToken] = (
        db.query(models.QueueToken)
        .filter(models.QueueToken.hospital_id == hospital_id)
        .first()
    )
    if not queue:
        raise HTTPException(status_code=404, detail="Queue not found")

    is_emergency = request_data.is_emergency if request_data else False
    if is_emergency:
        queue.is_emergency = True
        # Emergency tokens jump ahead in waiting calculation
        token_prefix = "EMERGENCY-E"
    else:
        token_prefix = "A"

    queue.waiting_count = queue.waiting_count + 1
    queue.updated_at = datetime.datetime.now(datetime.timezone.utc)
    db.commit()
    db.refresh(queue)

    token_num = queue.current_token + queue.waiting_count
    token_code = f"{token_prefix}-{token_num}"

    # Broadcast live queue update to all WebSocket subscribers
    payload = {
        "event": "queue_updated",
        "hospital_id": hospital_id,
        "current_token": queue.current_token,
        "waiting_count": queue.waiting_count,
        "token_number": token_num,
        "token_code": token_code,
        "is_emergency": is_emergency,
        "updated_at": queue.updated_at.isoformat(),
    }
    await manager.broadcast_queue_update(hospital_id, payload)

    return {
        "message": "Emergency Priority Token booked!" if is_emergency else "Token booked",
        "token_number": token_num,
        "token_code": token_code,
        "waiting": queue.waiting_count,
        "is_emergency": is_emergency,
    }



@app.post("/api/appointments", response_model=schemas.AppointmentResponse)
def create_appointment(
    appointment: schemas.AppointmentCreate, db: Session = Depends(get_db)
) -> schemas.AppointmentResponse:
    new_app = models.Appointment(**appointment.model_dump())
    db.add(new_app)
    db.commit()
    db.refresh(new_app)

    hospital: Optional[models.Hospital] = (
        db.query(models.Hospital)
        .filter(models.Hospital.id == new_app.hospital_id)
        .first()
    )
    doctor: Optional[models.Doctor] = (
        db.query(models.Doctor)
        .filter(models.Doctor.id == new_app.doctor_id)
        .first()
    )

    resp = schemas.AppointmentResponse.model_validate(new_app)
    resp.hospital_name = hospital.name if hospital else None
    resp.doctor_name = doctor.name if doctor else None
    return resp


@app.get("/api/appointments", response_model=List[schemas.AppointmentResponse])
def get_appointments(
    user_name: str, db: Session = Depends(get_db)
) -> List[schemas.AppointmentResponse]:
    apps: List[models.Appointment] = (
        db.query(models.Appointment)
        .filter(models.Appointment.user_name == user_name)
        .all()
    )
    results: List[schemas.AppointmentResponse] = []
    for a in apps:
        resp = schemas.AppointmentResponse.model_validate(a)
        hospital: Optional[models.Hospital] = (
            db.query(models.Hospital)
            .filter(models.Hospital.id == a.hospital_id)
            .first()
        )
        doctor: Optional[models.Doctor] = (
            db.query(models.Doctor)
            .filter(models.Doctor.id == a.doctor_id)
            .first()
        )
        resp.hospital_name = hospital.name if hospital else None
        resp.doctor_name = doctor.name if doctor else None
        results.append(resp)
    return results


@app.get("/api/recommendation")
def get_recommendation(
    lat: float, lon: float, db: Session = Depends(get_db)
) -> Dict[str, Any]:
    hospitals: List[models.Hospital] = db.query(models.Hospital).all()
    nearest: Optional[models.Hospital] = None
    min_dist: float = float("inf")
    for h in hospitals:
        dist = haversine_distance_km(lat, lon, h.latitude, h.longitude)
        if dist < min_dist:
            min_dist = dist
            nearest = h

    if nearest:
        return {
            "hospital_name": nearest.name,
            "message": (
                f"Best time to visit {nearest.name} today: 2:00 PM - 4:00 PM. "
                f"Crowd level is {nearest.crowd_level}."
            ),
            "crowd_level": nearest.crowd_level,
        }
    return {
        "hospital_name": "Nearest Hospital",
        "message": "Best time to visit Nearest Hospital today: 2:00 PM - 4:00 PM. Crowd level is LOW.",
        "crowd_level": "LOW",
    }


@app.get("/api/dashboard/stats")
def get_dashboard_stats(
    user_name: str = Query("Guest", description="User's name"),
    db: Session = Depends(get_db),
) -> Dict[str, Any]:
    apps: List[models.Appointment] = (
        db.query(models.Appointment)
        .filter(models.Appointment.user_name == user_name)
        .all()
    )
    queues_joined: int = len(apps)
    time_saved_mins: int = queues_joined * 45
    hours: int = time_saved_mins // 60
    mins: int = time_saved_mins % 60
    time_saved_str: str = f"{hours}h {mins}m" if hours > 0 else f"{mins}m"

    return {
        "queues_joined": queues_joined,
        "time_saved": time_saved_str,
        "most_visited": "Hospitals",
        "avg_duration": "22m",
        "ai_score": 98,
        "eco_impact_kg": queues_joined * 1.5,
        "monthly_time_saved_hours": [5, 8, 6, 12, 15, 14.5],
        "weekly_activity_percentages": [0.2, 0.8, 0.4, 0.1, 0.9, 0.3, 0.0],
    }


# ── Global Search ────────────────────────────────────────────────────────────────

@app.get("/api/search", response_model=List[schemas.SearchResult])
async def global_search(
    q: str,
    db: Session = Depends(get_db),
) -> List[schemas.SearchResult]:
    """Combined hospital + temple autocomplete search."""
    if not q or len(q.strip()) < 2:
        return []

    pattern = f"%{q.strip()}%"

    hospitals: List[models.Hospital] = (
        db.query(models.Hospital)
        .filter(models.Hospital.name.ilike(pattern))
        .limit(5)
        .all()
    )

    temples: List[models.Temple] = (
        db.query(models.Temple)
        .filter(models.Temple.name.ilike(pattern))
        .limit(5)
        .all()
    )

    restaurants: List[models.Restaurant] = (
        db.query(models.Restaurant)
        .filter(models.Restaurant.name.ilike(pattern) | models.Restaurant.cuisine.ilike(pattern))
        .limit(5)
        .all()
    )

    results: List[schemas.SearchResult] = []
    for h in hospitals:
        results.append(
            schemas.SearchResult(
                type="hospital",
                id=h.id,
                name=h.name,
                subtitle=h.address,
            )
        )
    for t in temples:
        results.append(
            schemas.SearchResult(
                type="temple",
                id=t.id,
                name=t.name,
                subtitle=t.location,
            )
        )
    for r in restaurants:
        results.append(
            schemas.SearchResult(
                type="restaurant",
                id=r.id,
                name=r.name,
                subtitle=f"{r.cuisine} • {r.location}",
            )
        )
    return results


@app.get("/api/temples", response_model=List[schemas.TempleResponse])
def get_all_temples(db: Session = Depends(get_db)) -> List[models.Temple]:
    """Return all seeded temples."""
    return db.query(models.Temple).all()


@app.get("/api/temples/{temple_id}", response_model=schemas.TempleResponse)
def get_temple(
    temple_id: int, db: Session = Depends(get_db)
) -> models.Temple:
    temple: Optional[models.Temple] = (
        db.query(models.Temple).filter(models.Temple.id == temple_id).first()
    )
    if not temple:
        raise HTTPException(status_code=404, detail="Temple not found")
    return temple


# ── Restaurants & Smart Dining ───────────────────────────────────────────────────

@app.get("/api/restaurants", response_model=List[schemas.RestaurantResponse])
def get_all_restaurants(db: Session = Depends(get_db)) -> List[models.Restaurant]:
    """Return all seeded restaurants."""
    return db.query(models.Restaurant).all()


@app.get("/api/restaurants/{restaurant_id}", response_model=schemas.RestaurantResponse)
def get_restaurant(
    restaurant_id: int, db: Session = Depends(get_db)
) -> models.Restaurant:
    r: Optional[models.Restaurant] = (
        db.query(models.Restaurant).filter(models.Restaurant.id == restaurant_id).first()
    )
    if not r:
        raise HTTPException(status_code=404, detail="Restaurant not found")
    return r


@app.post("/api/restaurants/{restaurant_id}/join_queue", response_model=schemas.DiningQueueResponse)
def join_dining_queue(
    restaurant_id: int,
    request: schemas.DiningQueueCreate,
    db: Session = Depends(get_db),
) -> models.DiningQueue:
    r: Optional[models.Restaurant] = (
        db.query(models.Restaurant).filter(models.Restaurant.id == restaurant_id).first()
    )
    if not r:
        raise HTTPException(status_code=404, detail="Restaurant not found")

    existing_count = db.query(models.DiningQueue).filter(
        models.DiningQueue.restaurant_id == restaurant_id,
        models.DiningQueue.status == "WAITING"
    ).count()

    token_num = existing_count + 1
    est_wait = r.avg_wait_minutes + (existing_count * 5)

    queue_entry = models.DiningQueue(
        restaurant_id=restaurant_id,
        user_name=request.user_name,
        party_size=request.party_size,
        token_number=token_num,
        status="WAITING",
        estimated_wait_minutes=est_wait,
    )
    db.add(queue_entry)
    db.commit()
    db.add(queue_entry)
    db.commit()
    db.refresh(queue_entry)
    return queue_entry


# ── AI QueueBot & Geo-Fence Proximity Alert Engine ──────────────────────────────

@app.post("/api/ai/chat", response_model=schemas.AIChatResponse)
def ai_queue_bot_chat(
    req: schemas.AIChatRequest, db: Session = Depends(get_db)
) -> schemas.AIChatResponse:
    """Conversational AI Assistant for queue recommendations and intelligent insights."""
    msg = req.message.lower().strip()

    if any(k in msg for k in ["hospital", "doctor", "health", "emergency", "clinic", "wait time", "shortest"]):
        # Find hospital with shortest queue
        hospitals = db.query(models.Hospital).order_by(models.Hospital.avg_wait_minutes.asc()).all()
        if hospitals:
            best = hospitals[0]
            return schemas.AIChatResponse(
                reply=(
                    f"⚡ **Top Recommendation**: {best.name} currently has the shortest queue with an average wait of only "
                    f"**{best.avg_wait_minutes} minutes** ({best.crowd_level} crowd level). Would you like to book a token now?"
                ),
                action_type="NAVIGATE_HOSPITAL",
                action_payload={"hospital_id": best.id, "name": best.name},
            )
        return schemas.AIChatResponse(
            reply="All nearby hospitals currently have low wait times (approx 15 mins). Check the Hospitals tab for instant booking!"
        )

    if any(k in msg for k in ["temple", "darshan", "tirupati", "sabarimala", "kashi", "slots", "pooja"]):
        temples = db.query(models.Temple).all()
        if temples:
            t = temples[0]
            return schemas.AIChatResponse(
                reply=(
                    f"🙏 **Temple Insight**: {t.name} has **{t.slots_left} slots left** for Special Darshan today! "
                    f"Best recommended window is **{t.best_time}** ({t.best_day})."
                ),
                action_type="NAVIGATE_TEMPLE",
                action_payload={"temple_id": t.id, "name": t.name},
            )
        return schemas.AIChatResponse(
            reply="Temple Darshan virtual queue slots are open! Head to the Temples tab to register your slot."
        )

    if any(k in msg for k in ["restaurant", "food", "dining", "table", "dinner", "lunch", "eat"]):
        restaurants = db.query(models.Restaurant).order_by(models.Restaurant.avg_wait_minutes.asc()).all()
        if restaurants:
            r = restaurants[0]
            return schemas.AIChatResponse(
                reply=(
                    f"🍽️ **Dining Recommendation**: {r.name} ({r.cuisine}) currently has a **{r.queue_status}** "
                    f"with an estimated wait of {r.avg_wait_minutes} mins for 2-Seater / 4-Seater tables."
                ),
                action_type="NAVIGATE_DINING",
                action_payload={"restaurant_id": r.id, "name": r.name},
            )
        return schemas.AIChatResponse(
            reply="Popular restaurants nearby have table availability! Browse the Smart Dining tab to join a virtual queue."
        )

    # General AI Queue Assistant response
    return schemas.AIChatResponse(
        reply=(
            "🤖 **SmartQueue AI**: I monitor real-time crowd density across Hospitals, Temples, and Dining venues! "
            "Ask me things like *'Which hospital has the shortest queue?'*, *'What are the Tirupati Darshan slots?'*, or *'Where can I eat without waiting?'*."
        )
    )


@app.post("/api/geofence/check", response_model=schemas.GeofenceCheckResponse)
def check_geofence_proximity(
    req: schemas.GeofenceCheckRequest, db: Session = Depends(get_db)
) -> schemas.GeofenceCheckResponse:
    """Evaluates if the user's GPS position is within the 500m proximity zone of their destination."""
    target_lat = 0.0
    target_lon = 0.0
    place_name = "Target Destination"

    if req.place_type == "hospital":
        h = db.query(models.Hospital).filter(models.Hospital.id == req.target_place_id).first()
        if h:
            target_lat, target_lon, place_name = h.latitude, h.longitude, h.name
    elif req.place_type == "restaurant":
        r = db.query(models.Restaurant).filter(models.Restaurant.id == req.target_place_id).first()
        if r:
            target_lat, target_lon, place_name = r.latitude, r.longitude, r.name

    if target_lat == 0.0 and target_lon == 0.0:
        # Default mock target near user for testing
        target_lat = req.latitude + 0.002
        target_lon = req.longitude + 0.002
        place_name = "SmartQueue Desk"

    dist_km = haversine_distance_km(req.latitude, req.longitude, target_lat, target_lon)
    dist_meters = dist_km * 1000.0
    is_inside = dist_meters <= 500.0

    if is_inside:
        msg = f"📍 Arrived! You are within {int(dist_meters)}m of {place_name}. Head to Counter 1 for check-in."
        action = "PROMPT_KIOSK_CHECKIN"
    else:
        msg = f"🚗 On the way! You are {dist_km:.2f}km away from {place_name}. We will alert you when you enter the 500m zone."
        action = "KEEP_TRACKING"

    return schemas.GeofenceCheckResponse(
        is_inside=is_inside,
        distance_meters=dist_meters,
        message=msg,
        suggested_action=action,
    )


# ── User Profile & Wallet API Endpoints ─────────────────────────────────────

@app.get("/api/user/profile", response_model=schemas.UserProfileResponse)
def get_user_profile(db: Session = Depends(get_db)):
    profile = db.query(models.UserProfile).filter(models.UserProfile.id == 1).first()
    if not profile:
        profile = models.UserProfile(
            id=1,
            full_name="Alex Johnson",
            email="alex.johnson@example.com",
            phone="+1 (555) 234-5678",
            member_tier="FastPass VIP",
            queues_completed=24,
            time_saved_hours=18.5,
            eco_score=98,
            geofence_enabled=True,
            notifications_enabled=True,
        )
        db.add(profile)
        db.commit()
        db.refresh(profile)
    return profile


@app.put("/api/user/profile", response_model=schemas.UserProfileResponse)
def update_user_profile(req: schemas.UserProfileUpdate, db: Session = Depends(get_db)):
    profile = db.query(models.UserProfile).filter(models.UserProfile.id == 1).first()
    if not profile:
        profile = models.UserProfile(id=1)
        db.add(profile)

    if req.full_name is not None:
        profile.full_name = req.full_name
    if req.email is not None:
        profile.email = req.email
    if req.phone is not None:
        profile.phone = req.phone
    if req.geofence_enabled is not None:
        profile.geofence_enabled = req.geofence_enabled
    if req.notifications_enabled is not None:
        profile.notifications_enabled = req.notifications_enabled

    db.commit()
    db.refresh(profile)
    return profile


@app.get("/api/user/queue_history", response_model=List[schemas.QueueHistoryItem])
def get_user_queue_history(db: Session = Depends(get_db)):
    history = [
        schemas.QueueHistoryItem(
            id=1,
            title="Apollo Hospital - Cardiology OPD",
            category="Hospital",
            token_number="A-14",
            status="COMPLETED",
            date_str="Today, 10:30 AM",
            wait_time="12 mins",
        ),
        schemas.QueueHistoryItem(
            id=2,
            title="Barbeque Nation - Table for 4",
            category="Dining",
            token_number="T-08",
            status="ACTIVE",
            date_str="Today, 7:15 PM",
            wait_time="20 mins",
        ),
        schemas.QueueHistoryItem(
            id=3,
            title="Tirumala Tirupati Temple - Special Darshan",
            category="Temple",
            token_number="VIP-402",
            status="BOOKED",
            date_str="Tomorrow, 6:00 AM",
            wait_time="35 mins",
        ),
        schemas.QueueHistoryItem(
            id=4,
            title="Naz Unani Hospital - General OPD",
            category="Hospital",
            token_number="E-03",
            status="COMPLETED",
            date_str="Yesterday, 2:15 PM",
            wait_time="8 mins",
        ),
    ]
    return history


@app.get("/api/user/saved_services", response_model=List[schemas.SavedServiceResponse])
def get_saved_services(db: Session = Depends(get_db)):
    services = db.query(models.SavedService).filter(models.SavedService.user_id == 1).all()
    if not services:
        s1 = models.SavedService(
            user_id=1,
            service_type="hospital",
            title="Apollo Hospital",
            subtitle="Greams Road, Chennai • Emergency & Cardiology",
            image_url="https://images.unsplash.com/photo-1519494026892-80bbd2d6fd0d?q=80&w=300&auto=format&fit=crop",
        )
        s2 = models.SavedService(
            user_id=1,
            service_type="restaurant",
            title="Barbeque Nation",
            subtitle="T. Nagar, Chennai • Buffet & Grill",
            image_url="https://images.unsplash.com/photo-1555396273-367ea4eb4db5?q=80&w=300&auto=format&fit=crop",
        )
        db.add_all([s1, s2])
        db.commit()
        services = [s1, s2]
    return services


@app.post("/api/user/saved_services/toggle", response_model=schemas.SavedServiceResponse)
def toggle_saved_service(req: schemas.SavedServiceToggle, db: Session = Depends(get_db)):
    existing = db.query(models.SavedService).filter(
        models.SavedService.user_id == 1,
        models.SavedService.title == req.title
    ).first()
    if existing:
        db.delete(existing)
        db.commit()
        return schemas.SavedServiceResponse(
            id=existing.id,
            user_id=1,
            service_type=req.service_type,
            title=req.title,
            subtitle="REMOVED",
            image_url=req.image_url,
        )
    else:
        new_s = models.SavedService(
            user_id=1,
            service_type=req.service_type,
            title=req.title,
            subtitle=req.subtitle,
            image_url=req.image_url,
        )
        db.add(new_s)
        db.commit()
        db.refresh(new_s)
        return new_s


# ── Static frontend (if built) ───────────────────────────────────────────
_frontend_path = os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "build", "web"
)
if os.path.exists(_frontend_path):
    app.mount("/", StaticFiles(directory=_frontend_path, html=True), name="frontend")
else:
    @app.get("/")
    def read_root() -> Dict[str, str]:
        return {
            "status": "ok",
            "message": "SmartQueue Production API (Frontend build not found)",
        }


if __name__ == "__main__":
    uvicorn.run("main:app", host="127.0.0.1", port=8000, reload=True)
