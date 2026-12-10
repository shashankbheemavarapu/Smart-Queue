# SmartQueue – Manual Deployment & Wake-Up Guide

**ONLY INTENTIONALLY PENDING ACTION FOR FIRESTORE:** Deploying the locally updated and reviewed security rules to Firebase project `smart-queue-64d5f`.

> ⚠️ `firestore.rules` has **NOT** been deployed by autonomous execution.

---

## 1. Exact Firestore Rules Deployment Command

From `D:\Antigravity\smart_queue`:

```powershell
firebase deploy --only firestore:rules
```

Confirm target project first if needed:

```powershell
firebase use smart-queue-64d5f
firebase deploy --only firestore:rules
```

---

## 2. What Deploying `firestore.rules` Changes on `smart-queue-64d5f`

Deploying [firestore.rules](file:///D:/Antigravity/smart_queue/firestore.rules) enforces live in Cloud Firestore:
1. **Staff-only queue control:** Only accounts with custom claim `staff == true` or active `staff_users/{uid}` documents may advance `nowServingNumber`, pause/close queues, skip/complete user tokens, or update `kitchenStatus`.
2. **Privilege escalation protection:** Users can create/update their own `users/{uid}` document but cannot write or alter `role`, `isStaff`, `staff`, `admin`, or `isAdmin`, nor modify `staff_users`.
3. **Duplicate active-token lock:** Users can create a queue lock in `queues/{placeId}/active_users/{uid}` only alongside an atomic token creation (`getAfter`), and release it (`active: false`) upon cancellation/completion.
4. **Atomic join & cancel integrity:** Prevents users from arbitrarily writing queue counters (`waitingCount` must increase on join and cleanly decrement `>= 0` on cancel with `lastCancelledTokenId`).
5. **Owner-scoped collections:** Allows users to manage their own `tokens`, `appointments` (including `serviceType`), `bookings` (including `cartItems`), `users/{uid}/favorites`, and `users/{uid}/bus_pass_reminders`.

---

## 3. Additional Optional / Console Setup Checklist

These cannot be safely performed automatically from local source code:

1. **Verify Firebase Authentication Providers (Firebase Console → Authentication → Sign-in method):**
   - Confirm **Email/Password**, **Google**, and **Anonymous** (for *Continue as Guest*) are enabled for `smart-queue-64d5f`.
2. **Android Google Sign-In Configuration:**
   - Generate your debug/release keystore SHA-1 and SHA-256 fingerprints (`keytool -list -v ...`).
   - Add them in Firebase Console → Project Settings → Android App (`com.example.smart_queue`).
   - Download the updated `google-services.json` (so `oauth_client` is populated) and place it at `android/app/google-services.json` (plus base64-encode it into GitHub Secret `GOOGLE_SERVICES_JSON_BASE64`).
3. **Grant First Trusted Staff Account (Local Admin SDK):**
   - Obtain a Firebase Admin service account JSON (never commit to Git) and run:
     ```powershell
     $env:GOOGLE_APPLICATION_CREDENTIALS="D:\path\to\service-account.json"
     node functions/grant_staff.js --email your-staff-email@example.com
     ```
4. **Local Android SDK / NDK Fix (for local APK builds):**
   - `C:\` currently has `~0.43 GB` free space and incomplete NDK folders at `ndk\27.0.12077973` / `ndk\28.2.13676358` missing `source.properties`. Free space on `C:` or point Android Studio SDK Manager to repair/reinstall NDK cleanly (or run builds in GitHub Actions Linux runners).
5. **Cloud Functions & Web Hosting Deployment (Optional / Separate Approval):**
   - **Web Hosting** (`build/web` already built cleanly): `firebase deploy --only hosting` (when ready to publish live web).
   - **Cloud Functions (FCM push triggers + Gemini `queueBot`):** Requires Firebase Blaze billing plan and Gemini API key in Secret Manager (`firebase functions:secrets:set GEMINI_API_KEY`), followed by `firebase deploy --only functions`.
6. **GitHub Actions Secrets & Variables (`Settings → Secrets and variables → Actions`):**
   - Secrets: `GOOGLE_SERVICES_JSON_BASE64`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `FIREBASE_SERVICE_ACCOUNT`, `DEMO_PASSWORD`.
   - Variable: `STAGING_URL` (set only to a safe non-production staging URL before enabling OWASP ZAP DAST).

---

## 4. Manual Post-Deploy Live Smoke Checklist

After running `firebase deploy --only firestore:rules`:
- [ ] Sign up with new Email/Password, sign out, trigger Password Reset email, sign in again.
- [ ] Test Continue as Guest (`Anonymous`) and Google Sign-In on Chrome Web (and Android once `oauth_client` is updated).
- [ ] Join a queue from Account A and confirm Account B sees live queue updates while Account A cannot create a second duplicate token at the same venue.
- [ ] Cancel token / appointment / temple darshan / dining reservation and confirm counter decrements and status persists across reload.
- [ ] Log in with a staff-granted account (`grant_staff.js`) -> open Staff Console -> verify Call Next, Complete, Skip/Cancel, and verify a non-staff user receives `permission-denied`.
