"""Pydantic v2 schemas for SmartQueue API — fully type-annotated."""
from __future__ import annotations

from datetime import datetime
from typing import ClassVar, List, Optional

from pydantic import BaseModel, ConfigDict, Field

# ── Queue Token ────────────────────────────────────────────────────────────

class QueueTokenBase(BaseModel):
    current_token: int
    waiting_count: int


class QueueTokenResponse(QueueTokenBase):
    id: int
    hospital_id: int
    updated_at: datetime

    model_config: ClassVar[ConfigDict] = ConfigDict(from_attributes=True)  # type: ignore[assignment]


# ── Doctor ─────────────────────────────────────────────────────────────────

class DoctorBase(BaseModel):
    name: str
    specialization: str
    image_url: Optional[str] = None
    available: bool = True


class DoctorResponse(DoctorBase):
    id: int
    hospital_id: int

    model_config: ClassVar[ConfigDict] = ConfigDict(from_attributes=True)  # type: ignore[assignment]


# ── Appointment ────────────────────────────────────────────────────────────

class AppointmentCreate(BaseModel):
    user_name: str
    hospital_id: int
    doctor_id: int
    appointment_date: str
    appointment_time: str


class AppointmentResponse(BaseModel):
    id: int
    user_name: str
    hospital_id: int
    doctor_id: int
    appointment_date: str
    appointment_time: str
    status: str
    hospital_name: Optional[str] = None
    doctor_name: Optional[str] = None

    model_config: ClassVar[ConfigDict] = ConfigDict(from_attributes=True)  # type: ignore[assignment]


# ── Hospital ───────────────────────────────────────────────────────────────

class HospitalBase(BaseModel):
    osm_id: Optional[str] = None
    name: str
    address: str
    latitude: float
    longitude: float
    rating: float = 4.5
    image_url: Optional[str] = None
    crowd_level: str = "LOW"
    avg_wait_minutes: int = 15
    is_open: bool = True


class HospitalCreate(HospitalBase):
    pass


class HospitalResponse(HospitalBase):
    id: int
    doctors: List[DoctorResponse] = Field(default_factory=list)
    queue_tokens: Optional[QueueTokenResponse] = None

    # Injected dynamically from user query — not stored in DB
    distance_km: Optional[float] = None

    model_config: ClassVar[ConfigDict] = ConfigDict(from_attributes=True)  # type: ignore[assignment]


# ── Queue Token Booking Request ────────────────────────────────────────────

class BookTokenRequest(BaseModel):
    is_emergency: bool = False
    notes: Optional[str] = None


# ── Search ─────────────────────────────────────────────────────────────────

class SearchResult(BaseModel):
    type: str        # "hospital", "temple", or "restaurant"
    id: int
    name: str
    subtitle: str    # address/location/cuisine


# ── Temple ─────────────────────────────────────────────────────────────────

class TempleResponse(BaseModel):
    id: int
    temple_key: str
    name: str
    location: str
    image_url: Optional[str] = None
    status: str
    queue_status: str
    wait_time: str
    crowd_level: str
    best_time: str
    best_day: str
    slots_left: str
    next_slot: str
    booking_type: str

    model_config: ClassVar[ConfigDict] = ConfigDict(from_attributes=True)  # type: ignore[assignment]


# ── Restaurant & Dining Queue ────────────────────────────────────────────────

class RestaurantResponse(BaseModel):
    id: int
    restaurant_key: str
    name: str
    cuisine: str
    location: str
    latitude: float
    longitude: float
    rating: float
    image_url: Optional[str] = None
    avg_wait_minutes: int
    queue_status: str
    crowd_level: str
    table_types_available: str
    is_open: bool

    model_config: ClassVar[ConfigDict] = ConfigDict(from_attributes=True)  # type: ignore[assignment]


class DiningQueueCreate(BaseModel):
    user_name: str = "Guest"
    party_size: int = 2


class DiningQueueResponse(BaseModel):
    id: int
    restaurant_id: int
    user_name: str
    party_size: int
    token_number: int
    status: str
    estimated_wait_minutes: int
    created_at: datetime

    model_config: ClassVar[ConfigDict] = ConfigDict(from_attributes=True)  # type: ignore[assignment]


# ── AI QueueBot & Geo-Fence ──────────────────────────────────────────────────

class AIChatRequest(BaseModel):
    message: str
    latitude: Optional[float] = None
    longitude: Optional[float] = None


class AIChatResponse(BaseModel):
    reply: str
    action_type: Optional[str] = None  # "NAVIGATE_HOSPITAL", "NAVIGATE_TEMPLE", "NAVIGATE_DINING"
    action_payload: Optional[dict] = None


class GeofenceCheckRequest(BaseModel):
    latitude: float
    longitude: float
    target_place_id: int
    place_type: str = "hospital"  # "hospital", "temple", "restaurant"


class GeofenceCheckResponse(BaseModel):
    is_inside: bool
    distance_meters: float
    message: str
    suggested_action: Optional[str] = None


# ── User Profile & Wallet Schemas ──────────────────────────────────────────

class UserProfileResponse(BaseModel):
    id: int
    full_name: str
    email: str
    phone: str
    member_tier: str
    queues_completed: int
    time_saved_hours: float
    eco_score: int
    geofence_enabled: bool
    notifications_enabled: bool

    model_config: ClassVar[ConfigDict] = ConfigDict(from_attributes=True)  # type: ignore[assignment]


class UserProfileUpdate(BaseModel):
    full_name: Optional[str] = None
    email: Optional[str] = None
    phone: Optional[str] = None
    geofence_enabled: Optional[bool] = None
    notifications_enabled: Optional[bool] = None


class SavedServiceResponse(BaseModel):
    id: int
    user_id: int
    service_type: str
    title: str
    subtitle: str
    image_url: Optional[str] = None

    model_config: ClassVar[ConfigDict] = ConfigDict(from_attributes=True)  # type: ignore[assignment]


class SavedServiceToggle(BaseModel):
    service_type: str
    title: str
    subtitle: str
    image_url: Optional[str] = None


class QueueHistoryItem(BaseModel):
    id: int
    title: str
    category: str
    token_number: str
    status: str
    date_str: str
    wait_time: str



