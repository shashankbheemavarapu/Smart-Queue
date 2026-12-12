#!/usr/bin/env python3
"""Unit tests for automated SmartQueue release notes generation and asset checks."""

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_release_notes as rn  # noqa: E402


class TestGenerateReleaseNotes(unittest.TestCase):
    def _sample_summary(self) -> dict:
        return {
            "run_id": "48945600593",
            "workflow_run_url": "https://github.com/shashankbheemavarapu/Smart-Queue/actions/runs/48945600593",
            "commit_sha": "9638dc5abcde",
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

    def test_release_notes_include_all_required_links_instructions_and_changes(self) -> None:
        md = rn.build_release_notes(
            tag_name="v1.0.0",
            summary=self._sample_summary(),
            commits=["- 9638dc5 docs: record verified CI run", "- 1d7fd5b ci(release): add ARM64 automation"],
            previous_tag="v0.9.0",
            diffstat="12 files changed, 420 insertions(+), 30 deletions(-)",
            build_status={
                "android": {"status": "PASS", "notes": "ARM64 Release APK (22.47 MB)"},
                "web": {"status": "PASS", "notes": "Release Web zip (13.2 MB)"},
            },
            live_web_status="Verified Online (HTTP 200)",
        )

        self.assertIn("https://smart-queue-64d5f.web.app", md)
        self.assertIn("Verified Online (HTTP 200)", md)
        self.assertIn(
            "https://github.com/shashankbheemavarapu/Smart-Queue/releases/latest/download/SmartQueue.apk",
            md,
        )
        self.assertIn(
            "https://github.com/shashankbheemavarapu/Smart-Queue/releases/download/v1.0.0/SmartQueue.apk",
            md,
        )
        self.assertIn("https://github.com/shashankbheemavarapu/Smart-Queue", md)
        self.assertIn("SmartQueue_Test_Report.xlsx", md)
        self.assertIn("## Android Installation Instructions", md)
        self.assertIn("Allow from this source", md)
        self.assertIn("`v0.9.0..v1.0.0`", md)
        self.assertIn("12 files changed, 420 insertions(+), 30 deletions(-)", md)
        self.assertIn("- 9638dc5 docs: record verified CI run", md)
        self.assertIn("`NOT CONFIGURED`", md)
        self.assertIn("`PASS`: `72`, `FAIL`: `0`", md)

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

            errors = rn.verify_release_package(notes_path=notes, apk_path=wrong_apk, report_path=xlsx)
            joined = "\n".join(errors)
            self.assertIn("APK filename mismatch", joined)
            self.assertIn("empty (0 bytes)", joined)
            self.assertIn("Live Web App URL", joined)
            self.assertIn("Latest Android APK download URL", joined)


if __name__ == "__main__":
    unittest.main()
