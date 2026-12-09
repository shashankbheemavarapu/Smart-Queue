# SmartQueue — Enterprise CI/CD, Security & Excel Reporting Guide

This pipeline automates static analysis, dependency/secret scanning, functional & responsive Flutter testing, multi-platform builds, staging-only DAST, and 15-sheet Excel test report generation on GitHub Actions.

---

## 1. Workflow Triggers (`.github/workflows/smartqueue-ci-security.yml`)

| Trigger | Scope |
|---|---|
| `pull_request` (`main`) | Runs SAST, Trivy, Gitleaks, Flutter tests, Web/Android build checks, Excel report, and Quality Gate. |
| `push` (`main`) | Same verification suite on mainline commits. |
| `workflow_dispatch` | Manual trigger with optional `staging_url` (for DAST) and `high_severity_waiver` (ticket/approval note). |
| `schedule` (`0 2 * * 1`) | Weekly Monday 02:00 UTC security, dependency, and test regression sweep. |

---

## 2. Pipeline Jobs & Phases

1. **`sast` (Phase 2)**
   - Runs `flutter analyze --no-pub`, `dart format --output=none --set-exit-if-changed lib test`, and **Semgrep** (`p/secrets`, `p/security-audit`, plus `.semgrep/smartqueue_rules.yml`).
   - Custom rules check Firestore `if true` rules, hardcoded credentials, unencrypted `http://` URLs, `runInShell: true`, sensitive logging, and Android `usesCleartextTraffic`.
2. **`dependency_scan` (Phase 4)**
   - Runs **Gitleaks** (`.gitleaks.toml` with full git history `fetch-depth: 0`) to detect secrets.
   - Runs **Trivy** filesystem vulnerability, misconfiguration, and license scanning (`trivy fs --scanners vuln,misconfig,license --format json`) across `pubspec.lock`, `functions/package.json`, and Gradle manifests.
3. **`functional_and_ui_tests` (Phase 5 & 6)**
   - Runs `flutter test --no-pub --coverage --machine` covering auth validation, booking & queue logic, OSM Overpass 502 retry/failover/cache, dark mode, accessibility semantics, and responsive widths (`360`, `768`, `1280`, `1920`).
   - Live Firebase E2E tests are marked `BLOCKED` when no Firebase Emulator Suite / non-production credentials are configured (never faked as `PASS`).
4. **`build_web_and_android` (Phase 6)**
   - Builds Flutter Web (`flutter build web --release --no-pub`) and uploads `smartqueue-web-dist` + logs.
   - Decodes `GOOGLE_SERVICES_JSON_BASE64` (if configured) to verify `flutter build apk --debug --no-pub`; otherwise records Android build as `BLOCKED` cleanly without committing `google-services.json`.
5. **`dast_zap_baseline` (Phase 3)**
   - Runs **OWASP ZAP Baseline** (`ghcr.io/zaproxy/zaproxy:stable`) **only** when a non-production `STAGING_URL` is supplied (`vars.STAGING_URL` or `workflow_dispatch` input).
   - Explicitly refuses production domains (`smart-queue-64d5f.web.app`, `smart-queue-64d5f.firebaseapp.com`).
   - If no safe staging URL exists, records `BLOCKED` in `reports/dast_status.json` rather than fabricating `PASS`.
6. **`generate_excel_report` (Phase 7 & 8 — `if: always()`)**
   - Always executes even if earlier test/security jobs fail.
   - Runs `scripts/ci/generate_test_report.py` (`openpyxl`) to generate the **15-sheet workbook**:
     - `Dashboard`, `Analysis`, `Functional Testing`, `UIUX Testing`, `Compatibility Testing`, `Performance Testing`, `Security Testing`, `Dependency Testing`, `API Testing`, `Database Testing`, `Accessibility Testing`, `MobileSpecific Testing`, `Regression Testing`, `EndtoEnd E2E Testing`, and `Defect Log`.
   - Uploads consolidated Excel + JSON/HTML/TXT artifacts under `smartqueue-ci-reports-<run_id>`.
7. **`quality_gate` (Phase 9 — `if: always()`)**
   - **FAILS pipeline** on: Critical findings, secret alerts, High findings (unless `high_severity_waiver` is documented on dispatch), `flutter analyze` errors, failed Flutter tests, or failed builds.
   - **Reports `BLOCKED`** cleanly when DAST staging URL, Firebase Emulator E2E, or external scanner tools are unavailable.

---

## 3. Required & Optional GitHub Secrets / Variables

Never commit credentials or `google-services.json` to git. Configure in **GitHub Repository → Settings → Secrets and variables → Actions**:

| Type | Name | Required? | Purpose |
|---|---|---|---|
| **Secret** | `GOOGLE_SERVICES_JSON_BASE64` | Recommended | Base64-encoded `android/app/google-services.json` so CI can compile Android APKs cleanly. |
| **Variable** | `STAGING_URL` | Optional (needed to unblock DAST) | Isolated non-production Flutter Web staging URL for OWASP ZAP Baseline (never production). |
| **Secret** | `ANDROID_KEYSTORE_BASE64` | Optional (for future release APK signing) | Base64 Android release keystore (not used until release signing is enabled). |
| **Secret** | `ANDROID_KEY_PASSWORD` / `ANDROID_ALIAS` | Optional | Release keystore credentials if signing release builds. |

To generate `GOOGLE_SERVICES_JSON_BASE64` locally in PowerShell without exposing secrets:
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("android\app\google-services.json")) | Set-Clipboard
```

---

## 4. Downloading Artifacts & Running Locally

- **GitHub UI:** Open *Actions → SmartQueue CI/CD, Security & Test Report → \<run\> → Artifacts → `smartqueue-ci-reports-<run_id>`* to download `SmartQueue_TestReport_<run_id>.xlsx`, Semgrep/Trivy/Gitleaks/ZAP reports, Flutter coverage, and build logs.
- **Local Excel Report Generation:**
  ```powershell
  mkdir reports
  flutter analyze --no-pub > reports\flutter_analyze.txt
  flutter test --no-pub --machine > reports\flutter_test_machine.ndjson
  pip install -r scripts/ci/requirements.txt
  python scripts/ci/generate_test_report.py --reports-dir reports --repo-root . --output reports\SmartQueue_Sample_TestReport.xlsx
  ```
