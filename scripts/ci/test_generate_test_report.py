#!/usr/bin/env python3
"""Unit tests for SmartQueue openpyxl report generator & quality gates."""

import json
import sys
import tempfile
import unittest
from pathlib import Path

from openpyxl import load_workbook

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_test_report as gen  # noqa: E402


class TestGenerateTestReport(unittest.TestCase):
    def test_generates_all_15_sheets_and_blocked_dast_honestly(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            reports_dir = Path(tmp) / "reports"
            reports_dir.mkdir()

            # Simulate real flutter analyze output with 0 issues
            (reports_dir / "flutter_analyze.txt").write_text(
                "Analyzing smart_queue...\nNo issues found!\n", encoding="utf-8"
            )
            # Simulate 1 passing test + 1 failing test in flutter --machine NDJSON
            ndjson_lines = [
                json.dumps({"type": "suite", "suite": {"id": 0, "path": "test/sample_test.dart"}}),
                json.dumps({"type": "testStart", "time": 100, "test": {"id": 1, "name": "Functional - Auth valid login", "suiteID": 0}}),
                json.dumps({"type": "testDone", "time": 250, "testID": 1, "result": "success", "skipped": False, "hidden": False}),
                json.dumps({"type": "testStart", "time": 260, "test": {"id": 2, "name": "API - Overpass 502 retry", "suiteID": 0}}),
                json.dumps({"type": "error", "testID": 2, "error": "Expected 200, got 502", "stackTrace": ""}),
                json.dumps({"type": "testDone", "time": 460, "testID": 2, "result": "failure", "skipped": False, "hidden": False}),
            ]
            (reports_dir / "flutter_test_machine.ndjson").write_text(
                "\n".join(ndjson_lines), encoding="utf-8"
            )
            # Simulate DAST blocked
            (reports_dir / "dast_status.json").write_text(
                json.dumps({"status": "BLOCKED", "notes": "No staging URL configured"}),
                encoding="utf-8",
            )
            # Simulate Trivy high CVE
            (reports_dir / "trivy_fs.json").write_text(
                json.dumps(
                    {
                        "Results": [
                            {
                                "Target": "functions/package.json",
                                "Vulnerabilities": [
                                    {
                                        "VulnerabilityID": "CVE-2026-0001",
                                        "PkgName": "example-pkg",
                                        "InstalledVersion": "1.0.0",
                                        "FixedVersion": "1.0.2",
                                        "Severity": "HIGH",
                                        "Title": "Sample vulnerability",
                                    }
                                ],
                            }
                        ]
                    }
                ),
                encoding="utf-8",
            )

            out_xlsx = Path(tmp) / "out.xlsx"
            summary_json = Path(tmp) / "summary.json"
            report = gen.ReportData(
                run_id="999",
                commit_sha="abc1234567",
                branch="main",
                timestamp="2026-12-09 18:00:00 UTC",
                total_duration="10s",
            )
            gen.parse_flutter_machine_tests(
                reports_dir / "flutter_test_machine.ndjson", report, report.timestamp
            )
            gen.parse_flutter_analyze(reports_dir, report, report.timestamp)
            gen.parse_semgrep(reports_dir, report, report.timestamp)
            gen.parse_gitleaks(reports_dir, report, report.timestamp)
            gen.parse_trivy_and_dependencies(reports_dir, Path("."), report, report.timestamp)
            gen.parse_dast(reports_dir, report, report.timestamp)
            gen.parse_builds_and_environment_gates(reports_dir, report, report.timestamp)
            gen.evaluate_quality_gates(report)
            gen.build_workbook(report, out_xlsx)
            gen.write_summary_json(report, summary_json)

            wb = load_workbook(out_xlsx)
            self.assertEqual(wb.sheetnames, gen.ALL_SHEETS)
            self.assertEqual(len(wb.sheetnames), 15)
            self.assertGreaterEqual(len(wb["Dashboard"]._charts), 2)
            self.assertGreaterEqual(len(wb["Analysis"]._charts), 1)
            self.assertGreaterEqual(len(wb["Functional Testing"].conditional_formatting), 1)

            summary = json.loads(summary_json.read_text(encoding="utf-8"))
            self.assertEqual(summary["quality_gate"], "FAIL")
            self.assertEqual(summary["security"]["dast_status"], "BLOCKED")
            self.assertEqual(summary["security"]["high"], 1)
            self.assertGreaterEqual(summary["defect_count"], 2)


if __name__ == "__main__":
    unittest.main()
