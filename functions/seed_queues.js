// Run with Firebase Admin credentials to pre-populate initial queue docs in Firestore:
// GOOGLE_APPLICATION_CREDENTIALS=serviceAccountKey.json node functions/seed_queues.js
const admin = require("firebase-admin");

if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();

const SAMPLE_QUEUES = [
  {
    id: "sample_hospital_apollo",
    rawPlaceId: "sample_hospital_apollo",
    placeName: "Apollo Multi-Specialty Hospital",
    category: "Hospital",
    prefix: "H",
    lastIssuedNumber: 1,
    nowServingNumber: 0,
    waitingCount: 1,
    avgServiceMinutes: 5,
  },
  {
    id: "sample_temple_tirumala",
    rawPlaceId: "sample_temple_tirumala",
    placeName: "Sri Venkateswara Swamy Temple (Tirumala)",
    category: "Temple",
    prefix: "T",
    lastIssuedNumber: 1,
    nowServingNumber: 0,
    waitingCount: 1,
    avgServiceMinutes: 3,
  },
  {
    id: "sample_restaurant_murugan",
    rawPlaceId: "sample_restaurant_murugan",
    placeName: "Murugan Idli Shop",
    category: "Restaurant",
    prefix: "R",
    lastIssuedNumber: 1,
    nowServingNumber: 0,
    waitingCount: 1,
    avgServiceMinutes: 4,
  },
  {
    id: "sample_govt_rto",
    rawPlaceId: "sample_govt_rto",
    placeName: "Regional Transport Office (RTO Central)",
    category: "Govt Office",
    prefix: "G",
    lastIssuedNumber: 1,
    nowServingNumber: 0,
    waitingCount: 1,
    avgServiceMinutes: 4,
  },
];

async function seed() {
  for (const item of SAMPLE_QUEUES) {
    const ref = db.collection("queues").doc(item.id);
    const snap = await ref.get();
    if (!snap.exists) {
      await ref.set({
        placeId: item.id,
        rawPlaceId: item.rawPlaceId,
        placeName: item.placeName,
        category: item.category,
        prefix: item.prefix,
        lastIssuedNumber: item.lastIssuedNumber,
        nowServingNumber: item.nowServingNumber,
        waitingCount: item.waitingCount,
        avgServiceMinutes: item.avgServiceMinutes,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      console.log(`Seeded queue: ${item.id}`);
    } else {
      console.log(`Skipped existing queue: ${item.id}`);
    }
  }
}

seed()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error(err);
    process.exit(1);
  });
