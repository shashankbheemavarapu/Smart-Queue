#!/usr/bin/env python3
"""Unit tests for automated SmartQueue release notes generation and in-place updates."""

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_release_notes as rn  # noqa: E402


class TestGenerateReleaseNotes(unittest.TestCase):
    def _sample_summary(self) -> dict:
        return {
            "run_id": "48946317044",
            "workflow_run_url": "https://github.com/shashankbheemavarapu/Smart-Queue/actions/runs/48946317044",
            "commit_sha": "42699c8abcde",
            "branch": "v1.0.0",
            "total_executed_tests": 72,
            "passed": 72,
            "failed": 0,
            "skipped": 0,
            "blocked": 4,
            "pass_percentage": 100.0,
            "android_build_status": "PASS",
            "web_build_status": "PASS",
            "quality_gate": "PASS",
            "security": {
                "critical": 0,
                "high": 0,
                "secrets": 0,
                "sast_status": "PASS",
                "gitleaks_status": "PASS",
                "trivy_status": "PASS",
                "dast_status": "BLOCKED",
            },
            "suite_statuses": {
                "Flutter unit and widget tests": {"status": "PASS", "duration": "12s", "notes": "69 passed, 0 failed"},
                "Firebase Functions Node.js tests": {"status": "PASS", "duration": "0.1s", "notes": "3 checks executed"},
                "Selenium browser tests": {"status": "NOT CONFIGURED", "duration": "0.00s", "notes": "Not configured."},
                "Android ARM64 release build": {"status": "PASS", "duration": "240s", "notes": "ARM64 Release APK (22.47 MB)"},
            },
        }

    def test_release_notes_include_prominent_live_url_links_and_preserved_sections(self) -> None:
        md = rn.build_release_notes(
            tag_name="v1.0.0",
            summary=self._sample_summary(),
            commits=["- 42699c8 ci(release): auto-include live URLs", "- 1d7fd5b ci(release): add ARM64 automation"],
            previous_tag="v0.9.0",
            diffstat="12 files changed, 420 insertions(+), 30 deletions(-)",
            build_status={
                "android": {"status": "PASS", "notes": "ARM64 Release APK (22.47 MB)"},
                "web": {"status": "PASS", "notes": "Release Web zip (13.2 MB)"},
            },
            live_web_status="Verified Online (HTTP 200)",
        )

        self.assertIn("# SmartQueue — Version 1.0.0", md)
        self.assertIn("🚀 **Try SmartQueue Live**", md)
        self.assertIn("[OPEN SMARTQUEUE APPLICATION](https://smart-queue-64d5f.web.app)", md)
        self.assertIn("📱 **Download Android App**", md)
        self.assertIn(
            "[DOWNLOAD SMARTQUEUE APK](https://github.com/shashankbheemavarapu/Smart-Queue/releases/latest/download/SmartQueue.apk)",
            md,
        )
        self.assertIn("💻 **Source Code**", md)
        self.assertIn("**LIVE APPLICATION**", md)
        self.assertIn("**ANDROID APK DOWNLOAD**", md)
        self.assertIn("**PROJECT SOURCE**", md)
        self.assertIn("**TEST REPORT**", md)
        self.assertIn("Verified Online (HTTP 200)", md)
        self.assertIn("SmartQueue_Test_Report.xlsx", md)
        self.assertIn("## Android Installation Instructions", md)
        self.assertIn("## Automated Test & Quality Gate Results", md)
        self.assertIn("`v0.9.0..v1.0.0`", md)
        self.assertIn("12 files changed, 420 insertions(+), 30 deletions(-)", md)
        self.assertIn("- 42699c8 ci(release): auto-include live URLs", md)
        self.assertIn("`NOT CONFIGURED`", md)
        self.assertIn("`PASS`: `72`, `FAIL`: `0`", md)

    def test_upsert_release_links_preserves_existing_notes_and_is_idempotent(self) -> None:
        legacy_notes = (
            "## Quality Gate & Test Results\n\n"
            "- Executed Tests: 72 passed\n\n"
            "## Version Changes\n\n"
            "- abc1234 Existing changelog entry\n"
        )
        once = rn.upsert_release_links(
            tag_name="v1.0.0",
            existing_body=legacy_notes,
            live_web_status="Verified Online (HTTP 200)",
        )
        twice = rn.upsert_release_links(
            tag_name="v1.0.0",
            existing_body=once,
            live_web_status="Verified Online (HTTP 200)",
        )

        self.assertEqual(once, twice)
        self.assertEqual(twice.count("[OPEN SMARTQUEUE APPLICATION](https://smart-queue-64d5f.web.app)"), 1)
        self.assertIn("## Quality Gate & Test Results", twice)
        self.assertIn("- Executed Tests: 72 passed", twice)
        self.assertIn("- abc1234 Existing changelog entry", twice)

    def test_upsert_cleans_double_wrapped_manual_v1_header_preserving_about(self) -> None:
        manual_v1 = (
            "# 🚀 SmartQueue v1.0.0\n\n"
            "## 🌐 Live Application\n\n"
            "[[OPEN SMARTQUEUE — USE THE LIVE APPLICATION](https://smart-queue-64d5f.web.app/)](https://smart-queue-64d5f.web.app)\n\n"
            "## 📱 Android Application\n\n"
            "[[Download SmartQueue APK](https://github.com/shashankbheemavarapu/Smart-Queue/releases/latest/download/SmartQueue.apk)](https://github.com/shashankbheemavarapu/Smart-Queue/releases/latest/download/SmartQueue.apk)\n\n"
            "## 💻 Source Code\n\n"
            "[[View SmartQueue on GitHub](https://github.com/shashankbheemavarapu/Smart-Queue)](https://github.com/shashankbheemavarapu/Smart-Queue)\n\n"
            "## 📊 Test Reports\n\n"
            "Download `SmartQueue_Test_Report.xlsx` from the release assets.\n\n"
            "## About\n\n"
            "SmartQueue is a multi-service queue and appointment management application.\n"
        )
        updated = rn.upsert_release_links(
            tag_name="v1.0.0",
            existing_body=manual_v1,
            live_web_status="Verified Online (HTTP 200)",
        )
        self.assertNotIn("[[OPEN SMARTQUEUE", updated)
        self.assertIn("[OPEN SMARTQUEUE APPLICATION](https://smart-queue-64d5f.web.app)", updated)
        self.assertIn("## About", updated)
        self.assertIn("SmartQueue is a multi-service queue and appointment management application.", updated)

    def test_verify_release_markdown_rejects_swapped_live_url(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            notes = Path(tmp) / "bad.md"
            notes.write_text(
                "# SmartQueue — Version 1.0.0\n\n"
                "[OPEN SMARTQUEUE APPLICATION](https://github.com/shashankbheemavarapu/Smart-Queue)\n",
                encoding="utf-8",
            )
            errors = rn.verify_release_markdown(notes_path=notes)
            joined = "\n".join(errors)
            self.assertIn("Clickable Live Application Markdown link", joined)
            self.assertIn("mistakenly replaced with repository or APK URL", joined)

    def test_verify_release_package_passes_when_assets_and_urls_align(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            apk = root / "SmartQueue.apk"
            apk.write_bytes(b"PK\x03\x04dummy-apk-payload")
            xlsx = root / "SmartQueue_Test_Report.xlsx"
            xlsx.write_bytes(b"PK\x03\x04dummy-xlsx-payload")
            notes = root / "release_notes.md"
            notes.write_text(
                rn.build_release_notes(
                    tag_name="v1.0.0",
                    summary=self._sample_summary(),
                    commits=["- abcdef1 Initial official release"],
                ),
                encoding="utf-8",
            )
            errors = rn.verify_release_package(notes_path=notes, apk_path=apk, report_path=xlsx)
            self.assertEqual(errors, [])

    def test_verify_release_package_rejects_wrong_apk_name_or_missing_url(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            wrong_apk = root / "app-release.apk"
            wrong_apk.write_bytes(b"PK\x03\x04dummy")
            xlsx = root / "SmartQueue_Test_Report.xlsx"
            xlsx.write_bytes(b"")
            notes = root / "release_notes.md"
            notes.write_text("# Incomplete notes\n", encoding="utf-8")

            errors = rn.verify_release_markdown(notes_path=notes) + rn.verify_release_package(
                notes_path=notes, apk_path=wrong_apk, report_path=xlsx
            )
            joined = "\n".join(errors)
            self.assertIn("APK filename mismatch", joined)
            self.assertIn("empty (0 bytes)", joined)
            self.assertIn("Live Web App URL", joined)
            self.assertIn("Latest Android APK download URL", joined)


if __name__ == "__main__":
    unittest.main()
