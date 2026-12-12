#!/usr/bin/env python3
"""Unit tests for SmartQueue 10-sheet Excel report generator & quality gates."""

import json
import sys
import tempfile
import unittest
from pathlib import Path

from openpyxl import load_workbook

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_test_report as gen  # noqa: E402


class TestGenerateTestReport(unittest.TestCase):
    def _write_clean_base_reports(self, reports_dir: Path) -> None:
        (reports_dir / "flutter_analyze.txt").write_text(
            "Analyzing smart_queue...\nNo issues found!\n", encoding="utf-8"
        )
        (reports_dir / "dart_format_status.json").write_text(
            json.dumps({"status": "PASS", "duration": "1.2s", "notes": "Formatted cleanly."}),
            encoding="utf-8",
        )
        ndjson_lines = [
            json.dumps({"type": "suite", "suite": {"id": 0, "path": "test/sample_test.dart"}}),
            json.dumps({"type": "testStart", "time": 100, "test": {"id": 1, "name": "Smoke pass", "suiteID": 0}}),
            json.dumps({"type": "testDone", "time": 250, "testID": 1, "result": "success", "skipped": False, "hidden": False}),
            json.dumps({"type": "testStart", "time": 260, "test": {"id": 2, "name": "Smoke skipped", "suiteID": 0}}),
            json.dumps({"type": "testDone", "time": 280, "testID": 2, "result": "success", "skipped": True, "hidden": False}),
        ]
        (reports_dir / "flutter_test_machine.ndjson").write_text("\n".join(ndjson_lines), encoding="utf-8")
        (reports_dir / "functions_test_report.json").write_text(
            json.dumps(
                {
                    "status": "PASS",
                    "duration": "0.10s",
                    "passed": 2,
                    "failed": 0,
                    "skipped": 0,
                    "blocked": 0,
                    "cases": [
                        {"id": "FN-1", "name": "Syntax functions/index.js", "status": "PASS", "duration_ms": 15, "notes": "OK", "source": "node --check"},
                        {"id": "FN-2", "name": "Wait estimator test", "status": "PASS", "duration_ms": 5, "notes": "OK", "source": "node --test"},
                    ],
                }
            ),
            encoding="utf-8",
        )
        (reports_dir / "semgrep.json").write_text(json.dumps({"results": [], "errors": []}), encoding="utf-8")
        (reports_dir / "gitleaks.json").write_text("[]", encoding="utf-8")
        (reports_dir / "trivy_fs.json").write_text(json.dumps({"Results": []}), encoding="utf-8")
        (reports_dir / "dast_status.json").write_text(
            json.dumps({"status": "BLOCKED", "notes": "No staging URL configured"}),
            encoding="utf-8",
        )
        (reports_dir / "build_status.json").write_text(
            json.dumps(
                {
                    "web": {"status": "PASS", "duration": "45s", "notes": "Built web bundle."},
                    "android": {"status": "PASS", "duration": "80s", "notes": "Built SmartQueue.apk", "artifact": "SmartQueue.apk"},
                }
            ),
            encoding="utf-8",
        )

    def _run_parsers(self, reports_dir: Path) -> gen.ReportData:
        report = gen.ReportData(
            run_id="1001",
            workflow_run_url="https://github.com/shashankbheemavarapu/Smart-Queue/actions/runs/1001",
            commit_sha="deadbeef1234",
            branch="main",
            timestamp="2026-12-12 10:30:00 UTC",
            total_duration="2m10s",
        )
        gen.parse_flutter_tests(reports_dir, report, report.timestamp)
        gen.parse_node_functions_tests(reports_dir, report, report.timestamp)
        gen._parse_external_suite(
            reports_dir, report, report.timestamp,
            sheet_name="Selenium Tests", suite_label="Selenium browser tests",
            report_filename="selenium_report.json", status_filename="selenium_status.json",
            default_id="SEL-001", default_name="Selenium Suite", default_status="NOT CONFIGURED",
            default_notes="Not configured.", default_source="Selenium",
        )
        gen._parse_external_suite(
            reports_dir, report, report.timestamp,
            sheet_name="Appium Tests", suite_label="Appium Android tests",
            report_filename="appium_report.json", status_filename="appium_status.json",
            default_id="APP-001", default_name="Appium Suite", default_status="NOT AVAILABLE",
            default_notes="Not available.", default_source="Appium",
        )
        gen._parse_external_suite(
            reports_dir, report, report.timestamp,
            sheet_name="Load Tests", suite_label="Load and performance tests",
            report_filename="load_report.json", status_filename="load_status.json",
            default_id="LOAD-001", default_name="Load Suite", default_status="NOT CONFIGURED",
            default_notes="Not configured.", default_source="Load Runner",
        )
        gen.parse_security_and_static(reports_dir, Path("."), report, report.timestamp)
        gen.parse_builds_and_performance(reports_dir, report, report.timestamp)
        gen.evaluate_quality_gates(report)
        return report

    def test_generates_exact_10_worksheets_and_exec_summary_kpis(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            reports_dir = Path(tmp) / "reports"
            reports_dir.mkdir()
            self._write_clean_base_reports(reports_dir)
            report = self._run_parsers(reports_dir)

            out_xlsx = Path(tmp) / "SmartQueue_Test_Report.xlsx"
            summary_json = Path(tmp) / "summary.json"
            gen.build_workbook(report, out_xlsx)
            gen.write_summary_json(report, summary_json)

            wb = load_workbook(out_xlsx)
            self.assertEqual(
                wb.sheetnames,
                [
                    "Executive Summary",
                    "Flutter Tests",
                    "Node Functions Tests",
                    "Selenium Tests",
                    "Appium Tests",
                    "Load Tests",
                    "Security Tests",
                    "Build Verification",
                    "Performance Metrics",
                    "Known Issues",
                ],
            )
            self.assertGreaterEqual(len(wb["Executive Summary"]._charts), 2)
            self.assertEqual(wb["Selenium Tests"]["C5"].value, "NOT CONFIGURED")
            self.assertEqual(wb["Appium Tests"]["C5"].value, "NOT AVAILABLE")
            self.assertEqual(wb["Load Tests"]["C5"].value, "NOT CONFIGURED")
            self.assertEqual(wb["Flutter Tests"]["C5"].value, "PASS")
            self.assertEqual(wb["Flutter Tests"]["C6"].value, "SKIPPED")

            summary = json.loads(summary_json.read_text(encoding="utf-8"))
            self.assertEqual(summary["total_suites"], 9)
            self.assertEqual(summary["android_build_status"], "PASS")
            self.assertEqual(summary["web_build_status"], "PASS")
            self.assertEqual(summary["skipped"], 1)
            self.assertEqual(summary["failed"], 0)
            self.assertEqual(summary["pass_percentage"], 100.0)
            self.assertEqual(summary["quality_gate"], "BLOCKED")

    def test_zero_executed_tests_reports_na_pass_percentage(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            reports_dir = Path(tmp)
            report = gen.ReportData(
                run_id="empty",
                workflow_run_url="https://github.com/shashankbheemavarapu/Smart-Queue/actions",
                commit_sha="0000",
                branch="main",
                timestamp="2026-12-12 10:30:00 UTC",
                total_duration="0s",
            )
            gen.parse_flutter_tests(reports_dir, report, report.timestamp)
            summary_json = reports_dir / "summary.json"
            gen.write_summary_json(report, summary_json)
            summary = json.loads(summary_json.read_text(encoding="utf-8"))
            self.assertEqual(summary["total_executed_tests"], 0)
            self.assertEqual(summary["pass_percentage"], "N/A")

    def test_failed_test_or_high_cve_fails_quality_gate_without_masking(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            reports_dir = Path(tmp)
            self._write_clean_base_reports(reports_dir)
            (reports_dir / "trivy_fs.json").write_text(
                json.dumps(
                    {
                        "Results": [
                            {
                                "Target": "functions/package.json",
                                "Vulnerabilities": [
                                    {
                                        "VulnerabilityID": "CVE-2026-0001",
                                        "PkgName": "pkg",
                                        "InstalledVersion": "1.0.0",
                                        "FixedVersion": "1.0.2",
                                        "Severity": "HIGH",
                                        "Title": "High issue",
                                    }
                                ],
                            }
                        ]
                    }
                ),
                encoding="utf-8",
            )
            report = self._run_parsers(reports_dir)
            self.assertEqual(report.security.high, 1)
            self.assertEqual(report.security.trivy_status, "FAIL")
            self.assertEqual(report.quality_gate_status, "FAIL")

    def test_gitleaks_dedup_and_no_critical_double_count(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            reports_dir = Path(tmp)
            self._write_clean_base_reports(reports_dir)
            hit = {
                "RuleID": "generic-api-key",
                "File": "lib/example.dart",
                "StartLine": 12,
                "Fingerprint": "abc:lib/example.dart:generic-api-key:12",
                "Description": "Generic API Key",
            }
            (reports_dir / "gitleaks.json").write_text(json.dumps([hit, hit]), encoding="utf-8")
            report = self._run_parsers(reports_dir)
            self.assertEqual(report.security.secrets, 1)
            self.assertEqual(report.security.critical, 0)
            self.assertEqual(report.quality_gate_status, "FAIL")

    def test_malformed_or_missing_scan_report_fails_safely(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            reports_dir = Path(tmp)
            self._write_clean_base_reports(reports_dir)
            (reports_dir / "trivy_fs.json").write_text("{corrupt", encoding="utf-8")
            (reports_dir / "gitleaks.json").unlink()
            report = self._run_parsers(reports_dir)
            self.assertEqual(report.security.trivy_status, "FAIL")
            self.assertEqual(report.security.gitleaks_status, "BLOCKED")
            self.assertEqual(report.quality_gate_status, "FAIL")


if __name__ == "__main__":
    unittest.main()
