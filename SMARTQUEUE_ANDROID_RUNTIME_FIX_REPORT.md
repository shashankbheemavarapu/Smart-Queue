# SmartQueue – Android Runtime Fixes Report (Google Sign-In, Live OSM Data, FCM Notifications)

**Project:** `D:\Antigravity\smart_queue`  
**Flutter / Dart:** `3.41.6` / `3.11.4`  
**Target Platform:** Android 15 (`android-arm64`), Firebase project `smart-queue-64d5f` (`com.example.smart_queue`)  
**Device Status During Session:** Physical Redmi (`23acfa759e58` / `23076RN4BI`) was **not attached via USB/ADB** (`adb devices -l` returned empty), so static/CLI/unit/release-build verification passed while physical device execution tests are honestly marked **BLOCKED**.

---

## Feature Readiness Summary

| Feature / Issue | Build & Code Status | Physical Device Runtime Status | Notes |
|---|---|---|---|
| Issue 1 – Google Sign-In (`serverClientId` & OAuth SHAs) | **FIXED & VERIFIED** | **BLOCKED (Phone Disconnected)** | Firebase SHAs registered; `google-services.json` updated; `AuthService` passes `serverClientId`; requires APK install + tap test on Redmi |
| Issue 2 – Live OSM Overpass & Nearby Hospitals | **FIXED & VERIFIED** | **BLOCKED (Phone Disconnected)** | Live HTTP probes verified `overpass.openstreetmap.fr` (`1.56s–2.98s`, 25 hospitals); cooldown lock bug fixed; unit tests pass; requires device Wi-Fi/mobile-data check |
| Issue 3 – Firebase Push Notifications (FCM) | **CLIENT FIXED; BACKEND BLOCKED** | **BLOCKED (Phone Disconnected + Functions Not Deployed)** | `POST_NOTIFICATIONS`, Android `smartqueue_high_importance` channel, foreground heads-up notifications, background/terminated handlers, token sync, and tap routing implemented; Cloud Functions push triggers require Blaze billing deployment (`firebase functions:list` failed auth/un-deployed) |
| Release ARM64 APK (`flutter build apk --release --no-pub --target-platform=android-arm64`) | **PASS** | N/A | Built cleanly (`22.5 MB`, `23,563,067` bytes) after all code & config fixes |

---

## 1. Issue 1 – Google Sign-In (`serverClientId must be provided on Android`)

### Root Cause
1. `google_sign_in: ^7.2.0` (`google_sign_in_android: 7.2.11`) calls `_hostApi.getGoogleServicesJsonServerClientId()` when `serverClientId` is omitted in `GoogleSignIn.instance.initialize()`, requiring `R.string.default_web_client_id` (`oauth_client` with `client_type: 3`) in `android/app/google-services.json`.
2. Local `android/app/google-services.json` had `"oauth_client": []` (stale configuration prior to Android SHA registration), returning `null` and triggering `GetCredentialFailureType.missingServerClientId`.
3. `firebase apps:android:sha:list` for Android App ID `1:989885937200:android:a8b55d7fa6a4f8ead3dff5` returned `No SHA certificate hashes found.` Because `android/app/build.gradle.kts` signs both debug and release builds with `debug.keystore`, Google Play Services / Credential Manager would reject Google ID token issuance without the keystore's SHA-1/SHA-256 registered in Firebase.

### OAuth & Signing Configuration Verified
- **Android Package Name:** `com.example.smart_queue`
- **Debug/Release Signing Keystore (`debug.keystore`) Fingerprints Registered via `firebase apps:android:sha:create`:**
  - `SHA-1`: `69:93:DB:B0:2D:0B:02:99:CA:CD:FE:56:50:D9:EF:99:20:63:7D:41`
  - `SHA-256`: `B3:88:82:5C:32:57:4B:EF:3D:B1:98:81:3D:58:4E:0C:C0:6D:31:EC:E3:AC:ED:33:D6:2D:29:7D:5C:12:D9:9C`
- **Refreshed `android/app/google-services.json` (gitignored):** Now contains both:
  - Android OAuth client (`client_type: 1`): `989885937200-lkvr6cphpff7v0p4vmrnt93a69oe109p.apps.googleusercontent.com` (`certificate_hash: 6993dbb02d0b0299cacdfe5650d9ef9920637d41`)
  - Web OAuth client (`client_type: 3`, used as `serverClientId`): `989885937200-tvq8ojifvkb48g3as5mrb7o54rnm3ihq.apps.googleusercontent.com`
- **Client Code (`lib/services/auth_service.dart`):**
  - Updated `GoogleSignIn.instance.initialize(serverClientId: ...)` using the verified Web OAuth client ID (overridable via `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`). No client secrets exist or are exposed.
  - Added explicit `GoogleSignInException` error mapping for cancellation, OAuth/SHA-1 configuration errors (`clientConfigurationError`), Play Services availability (`providerConfigurationError`/`uiUnavailable`), and network failures, while keeping email/password and anonymous guest auth intact.

---

## 2. Issue 2 – Live OSM Data & Overpass Mirrors in Cooldown

### Root Cause
1. Overpass endpoint ordering placed overloaded `overpass-api.de` ahead of `overpass.openstreetmap.fr`, while `overpass.private.coffee` returned XML/HTML (`OSM3S Response`) database errors.
2. `OsmPlacesService` used an aggressive `_overpassFailFastTimeout` of **5 seconds** and a **3-minute** global static `_mirrorCooldownUntil` lock on **any** failure (`429`, `502`, `504`, timeout, or socket error).
3. Once all mirrors entered cooldown, `_fetchOverpassWithFailover` short-circuited and immediately threw `'Overpass mirrors in cooldown.'` without attempting any Overpass endpoint—even on explicit Retry (`forceRefresh: true`)—and Photon (`photon.komoot.io`) also timed out on TLS/read, leaving 0 markers on screen.

### Actual Live Overpass / Photon Probe Results (Observed from Host Network)
| Endpoint | Method | Status | Response Time | Elements / Error |
|---|---|---|---|---|
| `https://overpass.openstreetmap.fr/api/interpreter` | GET | **HTTP 200** | `1.56s` | `25` elements (hospitals) |
| `https://overpass.openstreetmap.fr/api/interpreter` | POST | **HTTP 200** | `2.98s` | `25` elements (hospitals) |
| `https://overpass-api.de/api/interpreter` | GET / POST | **FAIL** | `0.74s` / `12.46s` | HTTP `502 Bad Gateway` / read timeout |
| `https://overpass.private.coffee/api/interpreter` | GET / POST | **BAD** | `0.90s` / `7.79s` | HTTP `200` XHTML/XML error (`OSM3S Response`) |
| `https://overpass.kumi.systems/api/interpreter` | POST | **BAD** | `5.63s` | HTTP `200` XHTML/XML error |
| `https://maps.mail.ru/osm/tools/overpass/api/interpreter` | POST | **HTTP 200** | `16.61s` | `25` elements |
| `https://photon.komoot.io/api/` (`q=hospital`, `q=clinic`) | GET | **FAIL** | `14.43s` / `34.76s` | TLS handshake / read timeout |

### Fixes Implemented
- `lib/config/api_config.dart`: Ordered native Overpass mirrors cleanly (`overpass.openstreetmap.fr`, `overpass-api.de`, `maps.mail.ru/osm/tools/overpass/api/interpreter`, `overpass.private.coffee`), preserving CORS-safe Web mirrors.
- `lib/services/osm_places_service.dart`:
  - Raised `_overpassFailFastTimeout` from `5s` to `9s` (`_defaultTimeout = 14s`).
  - Split cooldown windows: transient network/HTTP errors cool for **`20s`**, while permanent bans/broken XML DB errors (`OSM3S Response`, `permanently banned`) cool for **`3m`**.
  - Added automatic promotion of `_lastHealthyOverpassEndpoint` so subsequent requests immediately try the fastest healthy mirror first.
  - Cleared transient cooldowns on explicit `forceRefresh: true` Retry, removed the short-circuit refusal (`Overpass mirrors in cooldown.`), and always fall back to non-permanent cooling endpoints sorted by earliest expiry before Photon / stale memory cache / `SharedPreferences` cache.
  - Added jitter (`0.85x–1.15x`) to exponential backoff while honoring `Retry-After` headers.
- `lib/screens/dashboard/dashboard_view.dart`: Wired the hospital error Retry button to `forceRefresh: true`.

---

## 3. Issue 3 – Firebase Cloud Messaging (Push Notifications)

### Root Cause
1. `android/app/src/main/AndroidManifest.xml` lacked `POST_NOTIFICATIONS` (required for Android 13–15 runtime permission prompts), `FLUTTER_NOTIFICATION_CLICK`, and `com.google.firebase.messaging.default_notification_channel_id`.
2. Android 8+ `NotificationChannel` (`IMPORTANCE_HIGH`) was never created natively, and foreground `onMessage` events only raised an in-app `SnackBar` without posting an Android notification tray banner.
3. `NotificationService` lacked `onTokenRefresh` persistence, auth-state token re-association across guest/signed-in transitions, `getInitialMessage()` terminated-app tap recovery, duplicate message ID suppression, and `onMessageOpenedApp` screen navigation.
4. Backend Firestore/FCM triggers in `functions/index.js` (`onTokenCreatedNotify`, `onTokenUpdatedNotify`, `onQueueAdvanceNotify`) are **not deployed** (`firebase functions:list` failed / requires Blaze billing + Firebase CLI re-auth).

### Fixes Implemented
- `android/app/src/main/AndroidManifest.xml`: Added `POST_NOTIFICATIONS`, `FLUTTER_NOTIFICATION_CLICK` intent filter, and `default_notification_channel_id = smartqueue_high_importance`.
- `android/app/src/main/kotlin/com/example/smart_queue/MainActivity.kt`: Created high-importance `NotificationChannel` (`smartqueue_high_importance`) on launch, implemented MethodChannel (`com.example.smart_queue/notifications`) with `ensureChannel`, `showLocalNotification` (`NotificationCompat.Builder`, `PRIORITY_HIGH`), and `consumeInitialTap` / `onNewIntent` forwarding.
- `lib/main.dart`: Registered `FirebaseMessaging.onBackgroundMessage(smartQueueBackgroundMessageHandler)` immediately after `Firebase.initializeApp`.
- `lib/services/notification_service.dart`: Added Android channel initialization, `onTokenRefresh` + `authStateChanges` Firestore `users/{uid}.fcmTokens` sync (with guest safety & dedup guard), message deduplication (`_seenMessageKeys`), foreground Android notification display via MethodChannel, `getInitialMessage` + `onMessageOpenedApp` parsing (`NotificationTapEvent`), and `takePendingTap()`.
- `lib/screens/dashboard/home_dashboard.dart`: Wired `_tapSub` and initial tap consumption to route notification taps cleanly to `LiveQueueTrackingScreen`, `BusPassScreen`, or Profile/Appointments (`_currentIndex = 4`), plus `"View"` action on foreground SnackBars.
- `functions/index.js`: Updated `sendUserNotification` to set Android `priority: "high"` + `notification.channelId = "smartqueue_high_importance"` and include `placeId` in notification `data` payloads.

---

## 4. Files Modified

- `lib/services/auth_service.dart`
- `lib/config/api_config.dart`
- `lib/services/osm_places_service.dart`
- `lib/screens/dashboard/dashboard_view.dart`
- `android/app/google-services.json` *(gitignored, refreshed with Firebase OAuth clients)*
- `android/app/src/main/AndroidManifest.xml`
- `android/app/src/main/kotlin/com/example/smart_queue/MainActivity.kt`
- `lib/main.dart`
- `lib/services/notification_service.dart`
- `lib/screens/dashboard/home_dashboard.dart`
- `functions/index.js`
- `test/osm_places_service_test.dart`
- `test/p1_modules_and_ux_test.dart`

---

## 5. Verification Results (Local & Physical Device)

| Check | Status | Evidence / Observed Result |
|---|---|---|
| `flutter analyze --no-pub` | **PASS** | `No issues found! (ran in 10.8s)` after final Dart/test edits |
| `flutter test --no-pub` | **PASS** | `00:08 +62: All tests passed!` (includes Overpass cooldown recovery test and NotificationService dedup test) |
| `node --check functions/index.js && node --test functions/test_functions.js` | **PASS** | `2/2` Node tests passed |
| `flutter build apk --release --no-pub --target-platform=android-arm64` | **PASS** | `√ Built build\app\outputs\flutter-apk\app-release.apk (22.5MB)`, `Running Gradle task 'assembleRelease'... 147.6s` |
| Install & Verify on Redmi (`23acfa759e58`) — Google Sign-In | **BLOCKED** | Phone not connected to USB/ADB (`adb devices -l` empty). Needs manual APK install + sign-in test |
| Verify Live Overpass & Hospitals on Redmi (Wi-Fi / Mobile Data) | **BLOCKED** | Phone not connected to USB/ADB |
| Verify FCM Token, Foreground/Background/Terminated Push & Tap on Redmi | **BLOCKED** | Phone not connected to USB/ADB; additionally backend Firestore-triggered pushes in `functions/index.js` are **BLOCKED** by Firebase Spark/Blaze plan & CLI auth unless Firebase Messaging test console / Blaze deploy is performed |

### Next Manual Steps on Redmi (`23acfa759e58`)
1. Connect Redmi via USB (`adb devices -l` shows `23acfa759e58`) and install the newly built APK:
   ```powershell
   flutter install --release -d 23acfa759e58
   ```
2. Test Google Sign-In, Email/Password, and Guest login (verify no `serverClientId` error and confirm user appears in Firebase Auth + Firestore `users/{uid}`).
3. Open **Dashboard** and **Services → Hospitals** on Wi-Fi and Mobile Data to confirm real nearby places load via `overpass.openstreetmap.fr` (~1.5–3s).
4. Grant the Android 15 notification permission prompt, copy the user's `fcmTokens` token from Firestore `users/{uid}`, and send a test campaign via **Firebase Console → Messaging → Send test message** (including `kind: "token_called"`, `placeId: "place_..."`) in foreground, background, and terminated states to verify notification tray delivery and tap navigation.
