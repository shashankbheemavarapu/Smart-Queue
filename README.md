# SmartQueue

[![CI & Security Pipeline](https://github.com/shashankbheemavarapu/Smart-Queue/actions/workflows/smartqueue-ci-security.yml/badge.svg)](https://github.com/shashankbheemavarapu/Smart-Queue/actions/workflows/smartqueue-ci-security.yml)
[![Release Automation](https://github.com/shashankbheemavarapu/Smart-Queue/actions/workflows/smartqueue-release.yml/badge.svg)](https://github.com/shashankbheemavarapu/Smart-Queue/actions/workflows/smartqueue-release.yml)

**SmartQueue** is a multi-platform Flutter (Android + Web) public queue, appointment, and crowd discovery platform backed by Firebase Authentication, Cloud Firestore, Firebase Cloud Messaging, Firebase Cloud Functions (Node.js 20), and live OpenStreetMap Overpass/Nominatim geospatial discovery.

---

## Deployment & Downloads

### Live Web App

[https://smart-queue-64d5f.web.app](https://smart-queue-64d5f.web.app)

### Latest GitHub Release

[https://github.com/shashankbheemavarapu/Smart-Queue/releases/latest](https://github.com/shashankbheemavarapu/Smart-Queue/releases/latest)

### Download Android APK

[Download `SmartQueue.apk` (Android ARM64 Release)](https://github.com/shashankbheemavarapu/Smart-Queue/releases/latest/download/SmartQueue.apk)

> **Publication Note:** Official GitHub Releases and `SmartQueue.apk` assets are published automatically by [`.github/workflows/smartqueue-release.yml`](.github/workflows/smartqueue-release.yml) only when a verified semantic version tag (for example `v1.0.0`) passes all mandatory quality/security gates and `GOOGLE_SERVICES_JSON_BASE64` is configured in Repository Secrets. Before the first tagged release is published, `releases/latest` has no published assets yet (see [`SMARTQUEUE_GITHUB_RELEASE_REPORT.md`](SMARTQUEUE_GITHUB_RELEASE_REPORT.md)).

### Installation Instructions

#### Android (APK)
1. Download `SmartQueue.apk` from the Latest GitHub Release page (once a semantic release tag is published) or build locally via:
   ```powershell
   flutter build apk --release --no-pub --target-platform=android-arm64
   ```
2. On your Android device, allow installation from trusted sources if prompted and install `SmartQueue.apk`.
3. Grant location permissions (for nearby hospitals, temples, restaurants, govt offices, and depots) and notification permissions on Android 13+.

#### Web
- Open [https://smart-queue-64d5f.web.app](https://smart-queue-64d5f.web.app) directly in Chrome/Edge/Safari, or serve a local production build:
  ```powershell
  flutter build web --release --no-pub
  ```

---

## Automated Verification & Test Reports

- **Consolidated Excel Workbook:** `SmartQueue_Test_Report.xlsx` (10 worksheets: `Executive Summary`, `Flutter Tests`, `Node Functions Tests`, `Selenium Tests`, `Appium Tests`, `Load Tests`, `Security Tests`, `Build Verification`, `Performance Metrics`, `Known Issues`).
- **How to Access CI Reports:** Open [GitHub Actions](https://github.com/shashankbheemavarapu/Smart-Queue/actions) → select the latest `SmartQueue CI/CD, Security & Test Report` run → download **`SmartQueue-Test-Report-And-Docs`** (containing `SmartQueue_Test_Report.xlsx`, `summary.json`, and audit docs).
- **Security Scanning:** Automated full-history secret detection with **Gitleaks** (`.gitleaks.toml`), dependency & license auditing with **Trivy**, static analysis with **`flutter analyze --no-pub`** + **Semgrep** (`.semgrep/smartqueue_rules.yml`), and staging-only **OWASP ZAP** DAST policy.
- **Audit & Release Documentation:**
  - [`SMARTQUEUE_FINAL_SUBMISSION_AUDIT.md`](SMARTQUEUE_FINAL_SUBMISSION_AUDIT.md)
  - [`SMARTQUEUE_GITHUB_RELEASE_REPORT.md`](SMARTQUEUE_GITHUB_RELEASE_REPORT.md)
  - [`SMARTQUEUE_SECURITY_REPORT.md`](SMARTQUEUE_SECURITY_REPORT.md)
  - [`docs/CI_CD_SECURITY_GUIDE.md`](docs/CI_CD_SECURITY_GUIDE.md)

---

## Features

- **Real-Time Live Queues & Digital Tokens:** Atomic Firestore queue join (`active_users/{uid}` duplicate lock), live serving counter tracking (`waiting` / `serving` / `completed` / `cancelled`), QR token wallet, wait-time estimation, and owner-only cancellation.
- **Nearby Public Service Discovery (OpenStreetMap):** Resilient Overpass + Nominatim discovery with CORS support (`overpass.openstreetmap.fr`), HTTP 403/429/502/503/504 failover, 1400ms client rate spacing, request cancellation, `SharedPreferences` stale-while-revalidate caching, and genuine verified metadata (`Not available` when untagged).
- **Service Modules:**
  - **Hospitals:** Emergency priority tokens, department appointments, verified OSM contact/hours/distance.
  - **Temples & Darshan:** Verified OSM temples with coordinates/directions/facilities, Darshan slot booking, and honest demo-reference segregation.
  - **Restaurants & Smart Dining:** Table reservations, party-size validation, menu pre-order cart items.
  - **Government Offices & Bus Pass Services:** Civic office & transit depot discovery, document checklists, and renewal reminders.
- **Staff Queue Console & Security:** Role-gated via Admin-assigned Firebase Custom Claims or server-only `staff_users/{uid}` docs in `firestore.rules` (call next, complete, skip/cancel, kitchen progression).
- **AI QueueBot Assistant:** Cloud Function (`functions/index.js`) with Google Generative AI support + grounded offline rule-based fallback.
- **Responsive UI & Theme Support:** Adaptive mobile bottom nav, tablet `NavigationRail`, desktop extended sidebar (`360px`–`1920px`), plus Light and Dark modes.

---

## Architecture & Project Structure

```text
smart_queue/
├── .github/workflows/
│   ├── smartqueue-ci-security.yml    # PR/Push/Weekly CI, SAST, Gitleaks, Trivy, Tests & 10-sheet Excel report
│   └── smartqueue-release.yml        # Semantic tag (v*.*.*) gated GitHub Release automation
├── android/                          # Android Gradle config & manifest (FCM channel + location permissions)
├── functions/                        # Node.js 20 Cloud Functions (queueBot, notification triggers, staff CLI)
├── lib/
│   ├── config/                       # Overpass, Nominatim, Photon & Cloud Function URL config
│   ├── core/responsive/              # Breakpoints, ResponsiveCenter, AdaptiveSheet, text scaling
│   ├── firebase/                     # FlutterFire configuration & Firebase init
│   ├── models/                       # Place, Queue, Token, Appointment, Booking, Temple, Restaurant models
│   ├── repositories/                 # Atomic Firestore transactions & snapshot streams
│   ├── screens/                      # Auth, Dashboard, Services, Details, Staff Console, Tracking, Profile
│   ├── services/                     # AuthService, OsmPlacesService, ApiService, NotificationService
│   ├── theme/                        # Light/Dark themes & ThemeProvider
│   └── widgets/                      # Reusable cards, filters & QueueBot sheet
├── scripts/ci/
│   ├── generate_test_report.py       # Generates 10-sheet SmartQueue_Test_Report.xlsx + summary.json
│   ├── run_functions_tests.js        # Structured Node.js test runner emitting JSON per-case metrics
│   └── test_generate_test_report.py  # Python unit tests verifying Excel formulas & security gates
├── test/                             # Flutter unit & widget test suites
├── firestore.rules                   # Owner-scoped & server-staff-enforced Cloud Firestore security rules
└── pubspec.yaml                      # Flutter & Firebase dependencies
```

---

## Technology Stack

| Layer | Technology |
|---|---|
| **Frontend** | Flutter `3.41.6`, Dart `^3.11.4`, `flutter_map`, `cached_network_image`, `fl_chart`, `provider` |
| **Authentication** | Firebase Authentication (`Email/Password`, `Google Sign-In`, `Anonymous Guest`) |
| **Database & Security** | Cloud Firestore with atomic transactions & strict `firestore.rules` |
| **Backend / Notifications** | Node.js `20` Firebase Cloud Functions (`firebase-functions v6`, `firebase-admin`), FCM |
| **Maps & Geospatial** | OpenStreetMap Tiles, Overpass API (`overpass.openstreetmap.fr`), Nominatim, Photon |
| **CI/CD & Security** | GitHub Actions, Semgrep, Gitleaks (`8.30.1`), Trivy (`0.77.0`), OWASP ZAP (staging-only), `openpyxl` |

---

## Local Development Setup

```powershell
# 1. Install Flutter dependencies
flutter pub get

# 2. Verify static analysis, formatting, and tests
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub

# 3. Verify Firebase Cloud Functions unit tests
node scripts/ci/run_functions_tests.js --report-out reports/functions_test_report.json --status-out reports/functions_test_status.json

# 4. Generate SmartQueue_Test_Report.xlsx locally
pip install -r scripts/ci/requirements.txt
python scripts/ci/generate_test_report.py --reports-dir reports --repo-root . --output SmartQueue_Test_Report.xlsx
```

*(Note: Live Android Firebase builds require `android/app/google-services.json`, which is gitignored locally and supplied in CI via `GOOGLE_SERVICES_JSON_BASE64`.)*
