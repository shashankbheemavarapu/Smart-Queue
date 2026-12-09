import sqlite3
import datetime

db_path = 'smartqueue.db'

def seed_db():
    conn = sqlite3.connect(db_path)
    c = conn.cursor()

    # Clear existing data just in case
    c.execute('DELETE FROM appointments')
    c.execute('DELETE FROM queue_tokens')
    c.execute('DELETE FROM doctors')
    c.execute('DELETE FROM hospitals')

    # Insert Hospitals
    hospitals = [
        (1, "osm_1", "Saveetha Medical College Hospital", "Saveetha Nagar, Thandalam, Chennai", 13.0298, 80.0076, 4.8, "https://images.unsplash.com/photo-1587351021759-3e566b6af7cc?q=80&w=800&auto=format&fit=crop", "LOW", 10, 1),
        (2, "osm_2", "MIOT International", "4/112, Mount Poonamallee Rd, Manapakkam, Chennai", 13.0182, 80.1785, 4.5, "https://images.unsplash.com/photo-1519494026892-80bbd2d6fd0d?q=80&w=300&auto=format&fit=crop", "MODERATE", 25, 1),
        (3, "osm_3", "Sri Ramachandra Medical Centre", "1 Ramachandra Nagar, Porur, Chennai", 13.0396, 80.1472, 4.7, "https://images.unsplash.com/photo-1551076805-e1869033e561?q=80&w=300&auto=format&fit=crop", "HIGH", 45, 1),
        (4, "osm_4", "Apollo Speciality Hospital", "64, Vanagaram to Ambattur Main Rd, Chennai", 13.0645, 80.1565, 4.6, "https://images.unsplash.com/photo-1538108149393-fbbd81895907?q=80&w=300&auto=format&fit=crop", "LOW", 15, 1),
        (5, "osm_5", "Fortis Malar", "52, 1st Main Rd, Gandhi Nagar, Adyar, Chennai", 13.0117, 80.2562, 4.4, "https://images.unsplash.com/photo-1512678080530-7760d81faba6?q=80&w=300&auto=format&fit=crop", "MODERATE", 30, 1),
        (6, "osm_6", "Madras Medical Mission", "4-A, Dr. J Jayalalithaa Nagar, Mogappair, Chennai", 13.0805, 80.1740, 4.7, "https://images.unsplash.com/photo-1586773860418-d37222d8fce3?q=80&w=300&auto=format&fit=crop", "HIGH", 50, 1),
    ]

    c.executemany('''
        INSERT INTO hospitals (id, osm_id, name, address, latitude, longitude, rating, image_url, crowd_level, avg_wait_minutes, is_open)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ''', hospitals)

    # Insert Doctors
    doctors = [
        (1, 1, "Dr. Sanjay Gupta", "Cardiologist", "https://api.dicebear.com/7.x/avataaars/png?seed=DrSanjay", 1),
        (2, 1, "Dr. Neha Sharma", "Neurologist", "https://api.dicebear.com/7.x/avataaars/png?seed=DrNeha", 1),
        (3, 2, "Dr. Ramesh Kumar", "Orthopedic", "https://api.dicebear.com/7.x/avataaars/png?seed=DrRamesh", 1),
        (4, 3, "Dr. Priya Patel", "Pediatrician", "https://api.dicebear.com/7.x/avataaars/png?seed=DrPriya", 1),
        (5, 4, "Dr. Arjun Reddy", "Dermatologist", "https://api.dicebear.com/7.x/avataaars/png?seed=DrArjun", 1),
        (6, 5, "Dr. Sarah Thomas", "Gynecologist", "https://api.dicebear.com/7.x/avataaars/png?seed=DrSarah", 1)
    ]

    c.executemany('''
        INSERT INTO doctors (id, hospital_id, name, specialization, image_url, available)
        VALUES (?, ?, ?, ?, ?, ?)
    ''', doctors)

    # Insert Queue Tokens
    now_str = datetime.datetime.utcnow().strftime("%Y-%m-%d %H:%M:%S")
    tokens = [
        (1, 1, 42, 5, now_str),
        (2, 2, 115, 12, now_str),
        (3, 3, 23, 20, now_str),
        (4, 4, 88, 7, now_str),
        (5, 5, 56, 15, now_str),
        (6, 6, 102, 25, now_str)
    ]

    c.executemany('''
        INSERT INTO queue_tokens (id, hospital_id, current_token, waiting_count, updated_at)
        VALUES (?, ?, ?, ?, ?)
    ''', tokens)

    # Insert Appointments
    appointments = [
        (1, "Shashank", 1, 1, "2026-08-01", "10:00 AM", "CONFIRMED")
    ]
    
    c.executemany('''
        INSERT INTO appointments (id, user_name, hospital_id, doctor_id, appointment_date, appointment_time, status)
        VALUES (?, ?, ?, ?, ?, ?, ?)
    ''', appointments)

    conn.commit()
    conn.close()
    print("Database seeded successfully with Chennai hospitals!")

if __name__ == '__main__':
    seed_db()
