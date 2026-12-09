from sqlalchemy import Boolean, Column, Integer, String, Float, ForeignKey, DateTime
from sqlalchemy.orm import relationship, Mapped, mapped_column
import datetime
from database import Base

class Hospital(Base):
    __tablename__ = "hospitals"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    osm_id: Mapped[str | None] = mapped_column(String, unique=True, index=True, nullable=True)
    name: Mapped[str] = mapped_column(String, index=True)
    address: Mapped[str] = mapped_column(String)
    latitude: Mapped[float] = mapped_column(Float)
    longitude: Mapped[float] = mapped_column(Float)
    rating: Mapped[float] = mapped_column(Float, default=4.5)
    image_url: Mapped[str | None] = mapped_column(String, nullable=True)
    crowd_level: Mapped[str] = mapped_column(String, default="LOW")  # LOW, MODERATE, HIGH
    avg_wait_minutes: Mapped[int] = mapped_column(Integer, default=15)
    is_open: Mapped[bool] = mapped_column(Boolean, default=True)

    doctors = relationship("Doctor", back_populates="hospital")
    appointments = relationship("Appointment", back_populates="hospital")
    queue_tokens = relationship("QueueToken", back_populates="hospital", uselist=False)

class Doctor(Base):
    __tablename__ = "doctors"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    hospital_id: Mapped[int] = mapped_column(Integer, ForeignKey("hospitals.id"))
    name: Mapped[str] = mapped_column(String, index=True)
    specialization: Mapped[str] = mapped_column(String)
    image_url: Mapped[str | None] = mapped_column(String, nullable=True)
    available: Mapped[bool] = mapped_column(Boolean, default=True)

    hospital = relationship("Hospital", back_populates="doctors")
    appointments = relationship("Appointment", back_populates="doctor")

class Appointment(Base):
    __tablename__ = "appointments"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_name: Mapped[str] = mapped_column(String, index=True)
    hospital_id: Mapped[int] = mapped_column(Integer, ForeignKey("hospitals.id"))
    doctor_id: Mapped[int] = mapped_column(Integer, ForeignKey("doctors.id"))
    appointment_date: Mapped[str] = mapped_column(String)  # YYYY-MM-DD
    appointment_time: Mapped[str] = mapped_column(String)  # HH:MM AM/PM
    status: Mapped[str] = mapped_column(String, default="CONFIRMED")  # CONFIRMED, CANCELLED, COMPLETED

    hospital = relationship("Hospital", back_populates="appointments")
    doctor = relationship("Doctor", back_populates="appointments")

class QueueToken(Base):
    __tablename__ = "queue_tokens"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    hospital_id: Mapped[int] = mapped_column(Integer, ForeignKey("hospitals.id"), unique=True)
    current_token: Mapped[int] = mapped_column(Integer, default=1)
    waiting_count: Mapped[int] = mapped_column(Integer, default=0)
    is_emergency: Mapped[bool] = mapped_column(Boolean, default=False)
    updated_at: Mapped[datetime.datetime] = mapped_column(
        DateTime,
        default=lambda: datetime.datetime.now(datetime.timezone.utc),
        onupdate=lambda: datetime.datetime.now(datetime.timezone.utc)
    )

    hospital = relationship("Hospital", back_populates="queue_tokens")


class Temple(Base):
    __tablename__ = "temples"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    temple_key: Mapped[str] = mapped_column(String, unique=True, index=True)  # e.g. 't1'
    name: Mapped[str] = mapped_column(String, index=True)
    location: Mapped[str] = mapped_column(String)  # "City, State"
    image_url: Mapped[str | None] = mapped_column(String, nullable=True)
    status: Mapped[str] = mapped_column(String, default="OPEN NOW")
    queue_status: Mapped[str] = mapped_column(String, default="Moderate Queue")
    wait_time: Mapped[str] = mapped_column(String, default="30 min")
    crowd_level: Mapped[str] = mapped_column(String, default="Medium")
    best_time: Mapped[str] = mapped_column(String, default="6:00 AM – 8:00 AM")
    best_day: Mapped[str] = mapped_column(String, default="Monday")
    slots_left: Mapped[str] = mapped_column(String, default="500")
    next_slot: Mapped[str] = mapped_column(String, default="10:00 AM")
    booking_type: Mapped[str] = mapped_column(String, default="Darshan Booking")


class Restaurant(Base):
    __tablename__ = "restaurants"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    restaurant_key: Mapped[str] = mapped_column(String, unique=True, index=True)
    name: Mapped[str] = mapped_column(String, index=True)
    cuisine: Mapped[str] = mapped_column(String)
    location: Mapped[str] = mapped_column(String)
    latitude: Mapped[float] = mapped_column(Float, default=0.0)
    longitude: Mapped[float] = mapped_column(Float, default=0.0)
    rating: Mapped[float] = mapped_column(Float, default=4.5)
    image_url: Mapped[str | None] = mapped_column(String, nullable=True)
    avg_wait_minutes: Mapped[int] = mapped_column(Integer, default=20)
    queue_status: Mapped[str] = mapped_column(String, default="Low Queue")  # Low Queue, Moderate, Heavy
    crowd_level: Mapped[str] = mapped_column(String, default="LOW")
    table_types_available: Mapped[str] = mapped_column(String, default="2-Seater, 4-Seater, Family")
    is_open: Mapped[bool] = mapped_column(Boolean, default=True)

    dining_queues = relationship("DiningQueue", back_populates="restaurant")


class DiningQueue(Base):
    __tablename__ = "dining_queues"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    restaurant_id: Mapped[int] = mapped_column(Integer, ForeignKey("restaurants.id"))
    user_name: Mapped[str] = mapped_column(String, index=True)
    party_size: Mapped[int] = mapped_column(Integer, default=2)
    token_number: Mapped[int] = mapped_column(Integer)
    status: Mapped[str] = mapped_column(String, default="WAITING")  # WAITING, SEATED, CANCELLED
    estimated_wait_minutes: Mapped[int] = mapped_column(Integer, default=15)
    created_at: Mapped[datetime.datetime] = mapped_column(
        DateTime,
        default=lambda: datetime.datetime.now(datetime.timezone.utc)
    )

    restaurant = relationship("Restaurant", back_populates="dining_queues")


class UserProfile(Base):
    __tablename__ = "user_profiles"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    full_name: Mapped[str] = mapped_column(String, default="Alex Johnson")
    email: Mapped[str] = mapped_column(String, default="alex.johnson@example.com")
    phone: Mapped[str] = mapped_column(String, default="+1 (555) 234-5678")
    member_tier: Mapped[str] = mapped_column(String, default="FastPass VIP")
    queues_completed: Mapped[int] = mapped_column(Integer, default=24)
    time_saved_hours: Mapped[float] = mapped_column(Float, default=18.5)
    eco_score: Mapped[int] = mapped_column(Integer, default=98)
    geofence_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    notifications_enabled: Mapped[bool] = mapped_column(Boolean, default=True)


class SavedService(Base):
    __tablename__ = "saved_services"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, default=1)
    service_type: Mapped[str] = mapped_column(String)  # hospital, restaurant, temple
    title: Mapped[str] = mapped_column(String)
    subtitle: Mapped[str] = mapped_column(String)
    image_url: Mapped[str | None] = mapped_column(String, nullable=True)

