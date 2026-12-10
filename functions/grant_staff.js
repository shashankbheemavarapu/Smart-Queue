// Trusted server-side staff assignment script (run ONLY by an administrator).
// Never embed service account keys or admin credentials inside the Flutter client.
//
// Usage:
//   GOOGLE_APPLICATION_CREDENTIALS=serviceAccountKey.json node functions/grant_staff.js <uid> grant [assignedName]
//   GOOGLE_APPLICATION_CREDENTIALS=serviceAccountKey.json node functions/grant_staff.js <uid> revoke
const admin = require("firebase-admin");

if (!admin.apps.length) {
  admin.initializeApp();
}

async function main() {
  const [, , uid, action = "grant", staffLabel = "Queue Operator"] = process.argv;
  if (!uid || !["grant", "revoke"].includes(action)) {
    console.error(
      "Usage: node functions/grant_staff.js <firebase-uid> <grant|revoke> [staffLabel]"
    );
    process.exit(1);
  }

  const db = admin.firestore();
  const userRecord = await admin.auth().getUser(uid);
  const existingClaims = userRecord.customClaims || {};

  if (action === "grant") {
    await admin.auth().setCustomUserClaims(uid, {
      ...existingClaims,
      staff: true,
    });
    await db.collection("staff_users").doc(uid).set(
      {
        uid,
        active: true,
        role: "staff",
        label: staffLabel,
        email: userRecord.email || "",
        grantedAt: admin.firestore.FieldValue.serverTimestamp(),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
    console.log(`Granted staff privileges to ${uid} (${userRecord.email || "no-email"}).`);
  } else {
    const nextClaims = { ...existingClaims };
    delete nextClaims.staff;
    await admin.auth().setCustomUserClaims(uid, nextClaims);
    await db.collection("staff_users").doc(uid).set(
      {
        active: false,
        revokedAt: admin.firestore.FieldValue.serverTimestamp(),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
    console.log(`Revoked staff privileges for ${uid}.`);
  }
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error("Staff management failed:", err);
    process.exit(1);
  });
