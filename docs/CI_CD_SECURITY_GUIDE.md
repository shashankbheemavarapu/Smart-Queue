# SmartQueue — Enterprise CI/CD, Security & Release Guide

This repository uses two GitHub Actions workflows to verify every pull request/commit and gate official semantic releases:

1. **`.github/workflows/smartqueue-ci-security.yml`** — Continuous Integration, Security & 10-Sheet Test Report (`SmartQueue_Test_Report.xlsx`).
2. **`.github/workflows/smartqueue-release.yml`** — Tagged Release Automation (`v1.0.0`, etc.) attaching `SmartQueue.apk`, `SmartQueue-web.zip`, `SmartQueue_Test_Report.xlsx`, and audit reports only if all mandatory quality gates pass.

---

## 1. CI/CD Pipeline Architecture (`.github/workflows/smartqueue-ci-security.yml`)

| Job | Phase | Outputs / Artifacts (`retention-days: 30`) |
|---|---|---|
| `sast` | Phase 2 | `flutter analyze --no-pub`, `dart format`, Semgrep (`sast-reports`) |
| `dependency_scan` | Phase 4 | Full-history **Gitleaks** + **Trivy** (`vuln,misconfig,license`) (`security-reports`) |
| `functional_and_ui_tests` | Phase 5 & 6 | `flutter test --machine` + coverage + Node Functions JSON runner (`flutter-test-reports`), plus explicit `NOT CONFIGURED` / `NOT AVAILABLE` reports (`selenium-test-reports`, `appium-test-reports`, `load-test-reports`) |
| `build_web_and_android` | Phase 6 | Release Web (`web-build-output`), ARM64 Release `SmartQueue.apk` (`android-release-apk` when `GOOGLE_SERVICES_JSON_BASE64` set), and `build-reports` (`build_status.json`, `performance_metrics.json`) |
| `dast_zap_baseline` | Phase 3 | Staging-only OWASP ZAP scan (`dast-reports`), `BLOCKED` by policy without `STAGING_URL` |
| `generate_excel_report` | Phase 7 & 8 | Downloads upstream `*-reports`, generates 10-sheet `SmartQueue_Test_Report.xlsx` + `summary.json`, uploads `SmartQueue-Test-Report-And-Docs` |
| `quality_gate` | Phase 9 | Enforces zero failed mandatory jobs/tests, zero critical/secret/unwaived-high alerts |

---

## 2. Official Release Workflow (`.github/workflows/smartqueue-release.yml`)

Triggered on semantic tag push (`v[0-9]+.[0-9]+.[0-9]+`) with `contents: read` at top-level and `contents: write` scoped exclusively to `publish_release`:

1. `quality_gates`: Runs `flutter analyze`, `dart format`, `flutter test`, Node Functions tests, Semgrep, Gitleaks, and Trivy without high-severity waivers.
2. `build_release_artifacts`: Requires `GOOGLE_SERVICES_JSON_BASE64` (and optional keystore secrets) to compile `SmartQueue.apk` (`--release --target-platform=android-arm64`) and `SmartQueue-web.zip`.
3. `generate_release_report`: Generates `SmartQueue_Test_Report.xlsx` and dynamic git-log release notes (`release_notes.md`).
4. `publish_release`: Runs only if all upstream jobs succeed cleanly on a tag push; publishes GitHub Release with attached APK, Excel report, Web bundle, and audit markdown deliverables.

---

## 3. GitHub Repository Secrets & Variables

Configure in **GitHub Repository → Settings → Secrets and variables → Actions**:

| Type | Name | Purpose |
|---|---|---|
| **Secret** | `GOOGLE_SERVICES_JSON_BASE64` | Required for CI/Release ARM64 APK builds |
| **Secret** | `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Optional signed release keystore |
| **Variable** | `STAGING_URL` | Non-production staging Web URL for OWASP ZAP DAST (production excluded) |
