# SmartQueue – Security & Firestore Rules Audit Report

**Scope:** `firestore.rules`, client authentication/authorization boundaries, Android/Web configs, Cloud Functions, and GitHub Actions security gates.  
**Firestore Rules Deployment State:** **NOT DEPLOYED** (local review complete; manual `firebase deploy --only firestore:rules` pending).

---

## 1. Firestore Security Rules Review (`firestore.rules`)

Reviewed full contents of [firestore.rules](file:///D:/Antigravity/smart_queue/firestore.rules):

### Enforced Protections
1. **Trusted Staff Helper (`isStaff()`):** Grants staff permissions only when Firebase Auth token has custom claim `request.auth.token.staff == true` OR active record `staff_users/{uid}.active == true`.
2. **Self-Escalation Blocked (`users/{uid}` & `staff_users/{uid}`):**
   - `staff_users` denies all client writes (`allow write: if false`). Staff privileges must be assigned via trusted Firebase Admin SDK ([functions/grant_staff.js](file:///D:/Antigravity/smart_queue/functions/grant_staff.js)).
   - Users creating/updating `users/{uid}` cannot set or modify `role`, `isStaff`, `staff`, `admin`, or `isAdmin`.
   - Allows `users/{uid}/bus_pass_reminders/{reminderId}` strictly for the signed-in owner (`isOwner(userId)`).
3. **Duplicate Active Token Lock (`queues/{placeId}/active_users/{userId}`):**
   - Create allowed only when `request.auth.uid == userId`, `request.resource.data.userId == userId`, and `getAfter(/databases/$(database)/documents/tokens/$(request.resource.data.tokenId))` creates an active `'waiting'` token for the same user & place.
   - Update allowed only while releasing the lock (`active == false`) during completion or cancellation.
   - Delete denied (`allow delete: if false`) so stale client deletes cannot bypass active-token checks.
4. **Atomic Queue Counter Integrity (`queues/{placeId}`):**
   - Normal users cannot arbitrarily mutate `nowServingNumber`, `status`, or counter fields.
   - Queue join requires matching `token` creation via `getAfter(...)`, `lastIssuedNumber == resource.data.lastIssuedNumber + 1`, and `waitingCount == resource.data.waitingCount + 1` (or `1` on queue creation).
   - Queue cancellation requires `lastCancelledTokenId` pointing via `getAfter(...)` to an owner-owned `'cancelled'` token and `waitingCount >= 0` (`resource.data.waitingCount - 1`).
   - Staff progression validates `nowServingNumber >= old && nowServingNumber <= lastIssuedNumber`, `waitingCount >= 0`, and non-increasing waiting count bounds.
5. **Owner-Isolated Bookings & Appointments:**
   - `appointments/{appointmentId}` allows owner read/create/cancel-only update with schema checks (`userId`, `placeId`, `placeName`, `date`, `timeSlot`, `status`, optional `serviceType`).
   - `bookings/{bookingId}` validates `userId`, `bookingType`, `itemId`, `itemName`, `slotOrTime`, `partySize` (positive integer), `status`, optional `cartItems` (`list`), and permits staff kitchen progression updates (`kitchenStatus`) alongside owner cancellation.

### Residual Risks / Unverified Live Behavior
- **Live Emulator Testing `BLOCKED`:** No Firebase Emulator JARs or `@firebase/rules-unit-testing` are cached locally (`~0.43 GB` free on `C:`), so cross-user deny/allow assertions remain verified by static inspection rather than live emulator execution.
- **Un-deployed Gap:** Until `firebase deploy --only firestore:rules` runs, live `smart-queue-64d5f` still enforces whatever older rules are currently deployed. Features depending on new paths (`active_users`, `bus_pass_reminders`, `staff_users`, `lastCancelledTokenId`) will encounter `permission-denied` against stale live rules.

---

## 2. Authentication & Secret Hygiene Review

| Control / File | Finding | Status |
| --- | --- | --- |
| Debug Demo Login (`lib/screens/auth/login_screen.dart`) | Guarded by `kDebugMode`; reads password only from `--dart-define=DEMO_PASSWORD`. Not compiled into Web/Android release builds. | **PASS** |
| Gemini / AI API Keys | Absent from Flutter client code; `functions/index.js` keeps AI/FCM orchestration server-side. | **PASS** |
| Firebase Web & Android Keys (`lib/firebase_options.dart`, `android/app/google-services.json`) | Public Firebase client identifiers matching `smart-queue-64d5f`; Google Maps unused key removed previously. | **PASS** |
| Android OAuth Clients (`android/app/google-services.json`) | `oauth_client: []` is empty; Google Sign-In on Android requires adding SHA-1/SHA-256 in Firebase Console and regenerating `google-services.json`. | **BLOCKED** |
| Android Release Keystore (`android/app/build.gradle.kts`) | Release config falls back to debug signing locally; real Play Store `.jks` must be supplied securely via CI secrets. | **BLOCKED** |

---

## 3. CI/CD Security Pipeline Status

Defined in [smartqueue-ci-security.yml](file:///D:/Antigravity/smart_queue/.github/workflows/smartqueue-ci-security.yml):
- **SAST:** Semgrep + `flutter analyze --no-pub` (Semgrep CLI unavailable locally -> `BLOCKED` locally; active in GitHub Actions Linux job).
- **Dependency & Secret Scanning:** Trivy tarball install + Gitleaks in CI (unavailable locally -> `BLOCKED` locally; active in GitHub Actions).
- **OWASP ZAP DAST:** Intentionally **BLOCKED** unless `STAGING_URL` repository variable is configured to a non-production staging target (never attacks production Firebase Hosting).
- **Quality Gate:** Fails on any Critical finding, unwaived High finding, secret hit, analyzer error, test failure, or production build failure; reports `BLOCKED` honestly whenever security scanners or DAST URLs are absent.
