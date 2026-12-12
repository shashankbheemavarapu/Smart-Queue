#!/usr/bin/env python3
"""SmartQueue Consolidated CI/CD & Release Excel Report Generator.

Generates SmartQueue_Test_Report.xlsx (10 worksheets) strictly from actual
machine-readable CI and local execution outputs. Never fabricates PASS for
unconfigured, unavailable, skipped, or blocked suites.
"""

from __future__ import annotations

import argparse
import json
import os
import re
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from openpyxl import Workbook
from openpyxl.chart import BarChart, PieChart, Reference
from openpyxl.formatting.rule import CellIsRule
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter

CHECK_SHEETS = [
    "Flutter Tests",
    "Node Functions Tests",
    "Selenium Tests",
    "Appium Tests",
    "Load Tests",
    "Security Tests",
    "Build Verification",
    "Performance Metrics",
]

ALL_SHEETS = [
    "Executive Summary",
    *CHECK_SHEETS,
    "Known Issues",
]

ALLOWED_STATUSES = (
    "PASS",
    "FAIL",
    "SKIPPED",
    "BLOCKED",
    "NOT CONFIGURED",
    "NOT AVAILABLE",
)

STATUS_COLORS = {
    "PASS": ("DCFCE7", "166534"),
    "FAIL": ("FEE2E2", "991B1B"),
    "SKIPPED": ("E5E7EB", "374151"),
    "BLOCKED": ("FFEDD5", "9A3412"),
    "NOT CONFIGURED": ("FEF3C7", "92400E"),
    "NOT AVAILABLE": ("E2E8F0", "334155"),
}

SEVERITY_COLORS = {
    "CRITICAL": ("7F1D1D", "FFFFFF"),
    "HIGH": ("FEE2E2", "991B1B"),
    "MEDIUM": ("FFEDD5", "9A3412"),
    "LOW": ("FEF9C3", "854D0E"),
    "INFO": ("E0F2FE", "075985"),
}


def normalize_status(raw: str | None, fallback: str = "BLOCKED") -> str:
    val = (raw or "").strip().upper()
    if val == "SKIP":
        return "SKIPPED"
    if val in ALLOWED_STATUSES:
        return val
    return fallback


@dataclass
class CheckRecord:
    sheet: str
    test_id: str
    name: str
    status: str  # PASS | FAIL | SKIPPED | BLOCKED | NOT CONFIGURED | NOT AVAILABLE
    duration: str
    timestamp: str
    notes: str
    source: str
    severity: str = ""
    location_or_pkg: str = ""
    installed_version: str = ""
    fixed_version: str = ""


@dataclass
class IssueRecord:
    issue_id: str
    category: str
    severity: str  # CRITICAL | HIGH | MEDIUM | LOW | INFO
    status: str  # OPEN | BLOCKED | NOT CONFIGURED | NOT AVAILABLE
    source: str
    location: str
    summary: str
    details: str


@dataclass
class SecurityCounts:
    critical: int = 0
    high: int = 0
    medium: int = 0
    low: int = 0
    info: int = 0
    secrets: int = 0
    sast_status: str = "BLOCKED"
    gitleaks_status: str = "BLOCKED"
    trivy_status: str = "BLOCKED"
    dast_status: str = "BLOCKED"

    def bump(self, severity: str) -> None:
        sev = severity.upper()
        if sev == "CRITICAL":
            self.critical += 1
        elif sev == "HIGH":
            self.high += 1
        elif sev == "MEDIUM":
            self.medium += 1
        elif sev == "LOW":
            self.low += 1
        else:
            self.info += 1


@dataclass
class ReportData:
    run_id: str
    workflow_run_url: str
    commit_sha: str
    branch: str
    timestamp: str
    total_duration: str
    records_by_sheet: dict[str, list[CheckRecord]] = field(
        default_factory=lambda: {name: [] for name in CHECK_SHEETS}
    )
    issues: list[IssueRecord] = field(default_factory=list)
    security: SecurityCounts = field(default_factory=SecurityCounts)
    suite_statuses: dict[str, dict[str, str]] = field(default_factory=dict)
    android_build_status: str = "BLOCKED"
    web_build_status: str = "BLOCKED"
    flutter_analyze_errors: int = 0
    flutter_analyze_warnings: int = 0
    flutter_test_failures: int = 0
    functions_test_failures: int = 0
    build_failures: int = 0
    malformed_reports: list[str] = field(default_factory=list)
    missing_security_reports: list[str] = field(default_factory=list)
    quality_gate_status: str = "PASS"
    quality_gate_reasons: list[str] = field(default_factory=list)


def _read_text_auto(path: Path) -> str:
    raw = path.read_bytes()
    if raw.startswith((b"\xff\xfe", b"\xfe\xff")):
        return raw.decode("utf-16", errors="replace")
    if raw.startswith(b"\xef\xbb\xbf"):
        return raw.decode("utf-8-sig", errors="replace")
    return raw.decode("utf-8", errors="replace")


def _read_json_strict(path: Path) -> tuple[Any | None, str | None]:
    if not path.exists():
        return None, "missing"
    try:
        text = _read_text_auto(path).strip()
        if not text:
            return None, "malformed"
        return json.loads(text), None
    except Exception:
        return None, "malformed"


def _read_json(path: Path) -> Any | None:
    data, _ = _read_json_strict(path)
    return data


def _fmt_duration_ms(ms: int | float | None) -> str:
    if ms is None:
        return "0.00s"
    sec = max(0.0, float(ms) / 1000.0)
    return f"{sec:.2f}s"


def parse_flutter_tests(reports_dir: Path, report: ReportData, default_ts: str) -> None:
    ndjson_path = reports_dir / "flutter_test_machine.ndjson"
    status_meta = _read_json(reports_dir / "flutter_test_status.json")
    total_dur = str((status_meta or {}).get("duration", "N/A"))

    if not ndjson_path.exists():
        report.records_by_sheet["Flutter Tests"].append(
            CheckRecord(
                sheet="Flutter Tests",
                test_id="FLT-000",
                name="Flutter unit and widget test suite",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes=f"Machine test output missing ({ndjson_path.name}).",
                source="flutter test --no-pub --machine",
            )
        )
        report.suite_statuses["Flutter unit and widget tests"] = {
            "status": "BLOCKED",
            "duration": "0.00s",
            "notes": "flutter_test_machine.ndjson not found.",
        }
        report.issues.append(
            IssueRecord(
                issue_id=f"ISS-{len(report.issues) + 1:03d}",
                category="Flutter Tests",
                severity="HIGH",
                status="BLOCKED",
                source="flutter test",
                location="test/",
                summary="Flutter test execution output missing",
                details="flutter_test_machine.ndjson was not generated.",
            )
        )
        return

    suites: dict[int, str] = {}
    tests: dict[int, dict[str, Any]] = {}
    errors_by_test: dict[int, list[str]] = {}
    counter = 0

    for raw_line in _read_text_auto(ndjson_path).splitlines():
        line = raw_line.strip()
        if not line.startswith("{"):
            continue
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue

        ev_type = event.get("type")
        if ev_type == "suite":
            suite = event.get("suite", {})
            suites[suite.get("id")] = str(suite.get("path", ""))
        elif ev_type == "testStart":
            test = event.get("test", {})
            tid = test.get("id")
            if tid is not None:
                tests[tid] = {
                    "name": str(test.get("name", "Unnamed test")),
                    "suiteID": test.get("suiteID"),
                    "start_time": event.get("time", 0),
                }
        elif ev_type == "error":
            tid = event.get("testID")
            if tid is not None:
                msg = str(event.get("error", "")).strip()
                if msg:
                    errors_by_test.setdefault(tid, []).append(msg)
        elif ev_type == "testDone":
            tid = event.get("testID")
            if event.get("hidden") or tid not in tests:
                continue
            info = tests[tid]
            name = info["name"]
            raw_result = str(event.get("result", "")).lower()
            if name.startswith("loading ") and raw_result == "success":
                continue

            counter += 1
            suite_path = suites.get(info.get("suiteID"), "")
            suite_file = Path(suite_path).name or "test/"
            skipped = bool(event.get("skipped", False))

            if skipped:
                status = "SKIPPED"
            elif raw_result == "success":
                status = "PASS"
            else:
                status = "FAIL"
                report.flutter_test_failures += 1

            duration_ms = (event.get("time", 0) or 0) - (info.get("start_time", 0) or 0)
            err_notes = " | ".join(errors_by_test.get(tid, []))
            notes = err_notes if err_notes else f"Suite: {suite_file}"

            report.records_by_sheet["Flutter Tests"].append(
                CheckRecord(
                    sheet="Flutter Tests",
                    test_id=f"FLT-{counter:03d}",
                    name=name,
                    status=status,
                    duration=_fmt_duration_ms(duration_ms),
                    timestamp=default_ts,
                    notes=notes,
                    source="flutter test --machine",
                    location_or_pkg=suite_file,
                )
            )
            if status == "FAIL":
                report.issues.append(
                    IssueRecord(
                        issue_id=f"ISS-{len(report.issues) + 1:03d}",
                        category="Flutter Tests",
                        severity="HIGH",
                        status="OPEN",
                        source="flutter test",
                        location=suite_file,
                        summary=f"Failed Flutter test: {name}",
                        details=err_notes[:500] or "Assertion/runtime failure",
                    )
                )

    if counter == 0:
        report.records_by_sheet["Flutter Tests"].append(
            CheckRecord(
                sheet="Flutter Tests",
                test_id="FLT-000",
                name="Flutter automated test execution (0 executed)",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes="flutter test --machine emitted no testDone cases.",
                source="flutter test --machine",
            )
        )
        report.suite_statuses["Flutter unit and widget tests"] = {
            "status": "BLOCKED",
            "duration": "0.00s",
            "notes": "No testDone records found.",
        }
    else:
        passed_cnt = sum(1 for r in report.records_by_sheet["Flutter Tests"] if r.status == "PASS")
        skip_cnt = sum(1 for r in report.records_by_sheet["Flutter Tests"] if r.status == "SKIPPED")
        suite_stat = "FAIL" if report.flutter_test_failures > 0 else "PASS"
        report.suite_statuses["Flutter unit and widget tests"] = {
            "status": suite_stat,
            "duration": total_dur,
            "notes": f"{passed_cnt} passed, {report.flutter_test_failures} failed, {skip_cnt} skipped.",
        }


def parse_node_functions_tests(reports_dir: Path, report: ReportData, default_ts: str) -> None:
    fn_report, fn_err = _read_json_strict(reports_dir / "functions_test_report.json")
    fn_status = _read_json(reports_dir / "functions_test_status.json")

    if isinstance(fn_report, dict) and isinstance(fn_report.get("cases"), list) and fn_report["cases"]:
        cases = fn_report["cases"]
        for idx, item in enumerate(cases, start=1):
            if not isinstance(item, dict):
                continue
            stat = normalize_status(item.get("status"), "BLOCKED")
            dur_ms = item.get("duration_ms")
            dur_str = _fmt_duration_ms(dur_ms) if dur_ms is not None else str(item.get("duration", "0.00s"))
            if stat == "FAIL":
                report.functions_test_failures += 1
                report.issues.append(
                    IssueRecord(
                        issue_id=f"ISS-{len(report.issues) + 1:03d}",
                        category="Node Functions Tests",
                        severity="HIGH",
                        status="OPEN",
                        source="node --test",
                        location="functions/",
                        summary=f"Node Functions failure: {item.get('name', 'check')}",
                        details=str(item.get("notes", ""))[:500],
                    )
                )
            report.records_by_sheet["Node Functions Tests"].append(
                CheckRecord(
                    sheet="Node Functions Tests",
                    test_id=str(item.get("id", f"FN-{idx:03d}")),
                    name=str(item.get("name", f"Node check #{idx}")),
                    status=stat,
                    duration=dur_str,
                    timestamp=str(item.get("timestamp", default_ts)),
                    notes=str(item.get("notes", "")),
                    source=str(item.get("source", "node --test")),
                )
            )
        overall = normalize_status(fn_report.get("status"), "FAIL" if report.functions_test_failures else "PASS")
        report.suite_statuses["Firebase Functions Node.js tests"] = {
            "status": overall,
            "duration": str(fn_report.get("duration", (fn_status or {}).get("duration", "0.00s"))),
            "notes": f"{len(cases)} checks ({fn_report.get('passed', 0)} passed, {report.functions_test_failures} failed).",
        }
        return

    if isinstance(fn_status, dict):
        stat = normalize_status(fn_status.get("status"), "BLOCKED")
        if stat == "FAIL":
            report.functions_test_failures += 1
        report.records_by_sheet["Node Functions Tests"].append(
            CheckRecord(
                sheet="Node Functions Tests",
                test_id="FN-001",
                name="Firebase Functions syntax check & unit tests",
                status=stat,
                duration=str(fn_status.get("duration", "0.00s")),
                timestamp=default_ts,
                notes=str(fn_status.get("notes", "")),
                source="node --test functions/test_functions.js",
            )
        )
        report.suite_statuses["Firebase Functions Node.js tests"] = {
            "status": stat,
            "duration": str(fn_status.get("duration", "0.00s")),
            "notes": str(fn_status.get("notes", "")),
        }
        return

    report.records_by_sheet["Node Functions Tests"].append(
        CheckRecord(
            sheet="Node Functions Tests",
            test_id="FN-000",
            name="Firebase Functions Node.js tests",
            status="BLOCKED",
            duration="0.00s",
            timestamp=default_ts,
            notes="functions_test_report.json and functions_test_status.json not found.",
            source="node --test",
        )
    )
    report.suite_statuses["Firebase Functions Node.js tests"] = {
        "status": "BLOCKED",
        "duration": "0.00s",
        "notes": "Node Functions test output not present.",
    }


def _parse_external_suite(
    reports_dir: Path,
    report: ReportData,
    default_ts: str,
    *,
    sheet_name: str,
    suite_label: str,
    report_filename: str,
    status_filename: str,
    default_id: str,
    default_name: str,
    default_status: str,
    default_notes: str,
    default_source: str,
) -> None:
    rep_json = _read_json(reports_dir / report_filename)
    stat_json = _read_json(reports_dir / status_filename)

    if isinstance(rep_json, dict) and isinstance(rep_json.get("cases"), list) and rep_json["cases"]:
        fail_cnt = 0
        for idx, item in enumerate(rep_json["cases"], start=1):
            if not isinstance(item, dict):
                continue
            stat = normalize_status(item.get("status"), default_status)
            if stat == "FAIL":
                fail_cnt += 1
                report.issues.append(
                    IssueRecord(
                        issue_id=f"ISS-{len(report.issues) + 1:03d}",
                        category=sheet_name,
                        severity="HIGH",
                        status="OPEN",
                        source=default_source,
                        location=suite_label,
                        summary=f"{sheet_name} failure: {item.get('name', 'check')}",
                        details=str(item.get("notes", ""))[:500],
                    )
                )
            report.records_by_sheet[sheet_name].append(
                CheckRecord(
                    sheet=sheet_name,
                    test_id=str(item.get("id", f"{default_id}-{idx}")),
                    name=str(item.get("name", f"{suite_label} #{idx}")),
                    status=stat,
                    duration=str(item.get("duration", "0.00s")),
                    timestamp=str(item.get("timestamp", default_ts)),
                    notes=str(item.get("notes", "")),
                    source=str(item.get("source", default_source)),
                )
            )
        overall = normalize_status(rep_json.get("status"), "FAIL" if fail_cnt else "PASS")
        report.suite_statuses[suite_label] = {
            "status": overall,
            "duration": str(rep_json.get("duration", "0.00s")),
            "notes": f"{len(rep_json['cases'])} checks executed ({fail_cnt} failed).",
        }
        return

    meta = stat_json if isinstance(stat_json, dict) else {}
    stat = normalize_status(meta.get("status"), default_status)
    dur = str(meta.get("duration", "0.00s"))
    notes = str(meta.get("notes") or default_notes)
    name = str(meta.get("name") or default_name)

    report.records_by_sheet[sheet_name].append(
        CheckRecord(
            sheet=sheet_name,
            test_id=default_id,
            name=name,
            status=stat,
            duration=dur,
            timestamp=default_ts,
            notes=notes,
            source=str(meta.get("source") or default_source),
        )
    )
    report.suite_statuses[suite_label] = {
        "status": stat,
        "duration": dur,
        "notes": notes,
    }
    if stat in ("FAIL", "BLOCKED", "NOT CONFIGURED", "NOT AVAILABLE"):
        report.issues.append(
            IssueRecord(
                issue_id=f"ISS-{len(report.issues) + 1:03d}",
                category=sheet_name,
                severity="MEDIUM" if stat == "FAIL" else "INFO",
                status="OPEN" if stat == "FAIL" else stat,
                source=default_source,
                location=suite_label,
                summary=f"{suite_label}: {stat}",
                details=notes,
            )
        )


def parse_security_and_static(reports_dir: Path, repo_root: Path, report: ReportData, default_ts: str) -> None:
    # 1. Flutter Static Analyzer -> Security Tests + Build Verification + Suite Status
    analyze_txt = reports_dir / "flutter_analyze.txt"
    analyze_meta = _read_json(reports_dir / "flutter_analyze_status.json")
    analyze_dur = str((analyze_meta or {}).get("duration", "N/A"))

    if not analyze_txt.exists():
        report.missing_security_reports.append("flutter_analyze.txt")
        report.suite_statuses["Flutter static analysis"] = {
            "status": "BLOCKED",
            "duration": "0.00s",
            "notes": "flutter_analyze.txt not found.",
        }
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-ANALYZE",
                name="Flutter static analyzer (flutter analyze --no-pub)",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes="flutter_analyze.txt missing.",
                source="flutter analyze --no-pub",
                severity="HIGH",
            )
        )
    else:
        content = _read_text_auto(analyze_txt)
        issue_lines = [
            ln.strip()
            for ln in content.splitlines()
            if re.match(r"^(error|warning|info)\s+•|^(error|warning|info)\s+-", ln.strip(), re.I)
        ]
        errors = [ln for ln in issue_lines if ln.lower().startswith("error")]
        warnings = [ln for ln in issue_lines if not ln.lower().startswith("error")]
        report.flutter_analyze_errors = len(errors)
        report.flutter_analyze_warnings = len(warnings)
        stat = "FAIL" if (errors or warnings) else "PASS"
        notes = "No analyzer issues found." if not issue_lines else f"{len(errors)} error(s), {len(warnings)} warning/info issue(s)."
        report.suite_statuses["Flutter static analysis"] = {
            "status": stat,
            "duration": analyze_dur,
            "notes": notes,
        }
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-ANALYZE",
                name="Flutter static analyzer (flutter analyze --no-pub)",
                status=stat,
                duration=analyze_dur,
                timestamp=default_ts,
                notes=notes,
                source="flutter analyze --no-pub",
                severity="NONE" if stat == "PASS" else ("HIGH" if errors else "LOW"),
            )
        )
        for line in issue_lines[:50]:
            sev = "HIGH" if line.lower().startswith("error") else "LOW"
            report.security.bump(sev)
            report.issues.append(
                IssueRecord(
                    issue_id=f"ISS-{len(report.issues) + 1:03d}",
                    category="Static Analysis",
                    severity=sev,
                    status="OPEN",
                    source="flutter analyze",
                    location="lib/ or test/",
                    summary=line[:140],
                    details=line,
                )
            )

    # 2. Semgrep SAST
    semgrep_json, semgrep_err = _read_json_strict(reports_dir / "semgrep.json")
    semgrep_meta = _read_json(reports_dir / "semgrep_status.json")
    sg_dur = str((semgrep_meta or {}).get("duration", "0.00s"))

    if semgrep_err == "missing":
        reason = (semgrep_meta or {}).get("notes") or "Semgrep CLI did not execute or semgrep.json missing."
        report.missing_security_reports.append("semgrep.json")
        report.security.sast_status = "BLOCKED"
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-SAST",
                name="Semgrep SAST security rules & custom SmartQueue rules",
                status="BLOCKED",
                duration=sg_dur,
                timestamp=default_ts,
                notes=str(reason),
                source="Semgrep",
                severity="INFO",
            )
        )
    elif semgrep_err == "malformed" or not isinstance(semgrep_json, dict) or not isinstance(semgrep_json.get("results"), list):
        report.malformed_reports.append("semgrep.json")
        report.security.sast_status = "FAIL"
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-SAST",
                name="Semgrep SAST security rules",
                status="FAIL",
                duration=sg_dur,
                timestamp=default_ts,
                notes="semgrep.json is malformed JSON or missing results list.",
                source="Semgrep",
                severity="HIGH",
            )
        )
        report.issues.append(
            IssueRecord(
                issue_id=f"ISS-{len(report.issues) + 1:03d}",
                category="SAST / Semgrep",
                severity="HIGH",
                status="OPEN",
                source="Semgrep",
                location="reports/semgrep.json",
                summary="Malformed Semgrep JSON report",
                details="Could not parse Semgrep output schema.",
            )
        )
    else:
        results = semgrep_json.get("results", []) or []
        scan_errors = semgrep_json.get("errors", []) or []
        if not results and not scan_errors:
            report.security.sast_status = "PASS"
            report.records_by_sheet["Security Tests"].append(
                CheckRecord(
                    sheet="Security Tests",
                    test_id="SEC-SAST",
                    name="Semgrep SAST security scan",
                    status="PASS",
                    duration=sg_dur,
                    timestamp=default_ts,
                    notes="0 Semgrep security findings detected.",
                    source="Semgrep",
                    severity="NONE",
                )
            )
        else:
            has_high_crit = False
            seen_sg: set[tuple[str, str, int]] = set()
            idx = 0
            for finding in results:
                if not isinstance(finding, dict):
                    continue
                extra = finding.get("extra", {}) or {}
                raw_sev = str(extra.get("severity", "WARNING")).upper()
                check_id = str(finding.get("check_id", "semgrep-rule"))
                path = str(finding.get("path", ""))
                line = int((finding.get("start") or {}).get("line", 0) or 0)
                if (check_id, path, line) in seen_sg:
                    continue
                seen_sg.add((check_id, path, line))
                idx += 1
                cwe = str((extra.get("metadata") or {}).get("cwe", ""))
                if raw_sev == "ERROR":
                    sev = "CRITICAL" if ("open-allow-all" in check_id or "secret" in check_id or "CWE-798" in cwe) else "HIGH"
                    has_high_crit = True
                elif raw_sev == "WARNING":
                    sev = "MEDIUM"
                else:
                    sev = "LOW"
                report.security.bump(sev)
                msg = str(extra.get("message", ""))
                report.records_by_sheet["Security Tests"].append(
                    CheckRecord(
                        sheet="Security Tests",
                        test_id=f"SEC-SAST-{idx:03d}",
                        name=f"Semgrep: {check_id}",
                        status="FAIL" if sev in ("CRITICAL", "HIGH") else "PASS",
                        duration="N/A",
                        timestamp=default_ts,
                        notes=f"{path}:{line} - {msg[:180]}",
                        source="Semgrep",
                        severity=sev,
                        location_or_pkg=f"{path}:{line}",
                    )
                )
                report.issues.append(
                    IssueRecord(
                        issue_id=f"ISS-{len(report.issues) + 1:03d}",
                        category="SAST / Semgrep",
                        severity=sev,
                        status="OPEN",
                        source="Semgrep",
                        location=f"{path}:{line}",
                        summary=check_id,
                        details=msg[:500],
                    )
                )
            report.security.sast_status = "FAIL" if has_high_crit else "PASS"

    # 3. Gitleaks Secret Scanning
    gitleaks_json, gitleaks_err = _read_json_strict(reports_dir / "gitleaks.json")
    gitleaks_meta = _read_json(reports_dir / "gitleaks_status.json")
    gl_dur = str((gitleaks_meta or {}).get("duration", "0.00s"))

    if gitleaks_err == "missing":
        reason = (gitleaks_meta or {}).get("notes") or "Gitleaks did not run or gitleaks.json missing."
        report.missing_security_reports.append("gitleaks.json")
        report.security.gitleaks_status = "BLOCKED"
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-GITLEAKS",
                name="Gitleaks full-history secret scan",
                status="BLOCKED",
                duration=gl_dur,
                timestamp=default_ts,
                notes=str(reason),
                source="Gitleaks",
                severity="INFO",
            )
        )
    elif gitleaks_err == "malformed" or not isinstance(gitleaks_json, list):
        report.malformed_reports.append("gitleaks.json")
        report.security.gitleaks_status = "FAIL"
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-GITLEAKS",
                name="Gitleaks full-history secret scan",
                status="FAIL",
                duration=gl_dur,
                timestamp=default_ts,
                notes="gitleaks.json malformed.",
                source="Gitleaks",
                severity="HIGH",
            )
        )
        report.issues.append(
            IssueRecord(
                issue_id=f"ISS-{len(report.issues) + 1:03d}",
                category="Secret Scanning",
                severity="HIGH",
                status="OPEN",
                source="Gitleaks",
                location="reports/gitleaks.json",
                summary="Malformed Gitleaks JSON report",
                details="Gitleaks output could not be parsed.",
            )
        )
    elif not gitleaks_json:
        report.security.gitleaks_status = "PASS"
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-GITLEAKS",
                name="Gitleaks full-history secret scan",
                status="PASS",
                duration=gl_dur,
                timestamp=default_ts,
                notes="0 leaked secrets detected across repository history.",
                source="Gitleaks",
                severity="NONE",
            )
        )
    else:
        report.security.gitleaks_status = "FAIL"
        seen_gl: set[tuple[str, str, int, str]] = set()
        for idx, hit in enumerate(gitleaks_json, start=1):
            if not isinstance(hit, dict):
                continue
            rule_id = str(hit.get("RuleID", "secret-rule"))
            fpath = str(hit.get("File", ""))
            line = int(hit.get("StartLine", 0) or 0)
            fp = str(hit.get("Fingerprint", ""))
            key = (rule_id, fpath, line, fp)
            if key in seen_gl:
                continue
            seen_gl.add(key)
            report.security.secrets += 1
            desc = str(hit.get("Description", "Potential secret"))
            report.records_by_sheet["Security Tests"].append(
                CheckRecord(
                    sheet="Security Tests",
                    test_id=f"SEC-GL-{len(seen_gl):03d}",
                    name=f"Gitleaks secret alert: {rule_id}",
                    status="FAIL",
                    duration="N/A",
                    timestamp=default_ts,
                    notes=f"{fpath}:{line} - {desc} (secret value redacted)",
                    source="Gitleaks",
                    severity="CRITICAL",
                    location_or_pkg=f"{fpath}:{line}",
                )
            )
            report.issues.append(
                IssueRecord(
                    issue_id=f"ISS-{len(report.issues) + 1:03d}",
                    category="Secret Scanning",
                    severity="CRITICAL",
                    status="OPEN",
                    source="Gitleaks",
                    location=f"{fpath}:{line}",
                    summary=f"Secret rule triggered: {rule_id}",
                    details=f"{desc}. Raw secret intentionally redacted.",
                )
            )

    # 4. Trivy Vulnerability, Misconfig & License Scan
    trivy_json, trivy_err = _read_json_strict(reports_dir / "trivy_fs.json")
    trivy_meta = _read_json(reports_dir / "trivy_status.json")
    tv_dur = str((trivy_meta or {}).get("duration", "0.00s"))

    if trivy_err == "missing":
        reason = (trivy_meta or {}).get("notes") or "Trivy CLI did not run or trivy_fs.json missing."
        report.missing_security_reports.append("trivy_fs.json")
        report.security.trivy_status = "BLOCKED"
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-TRIVY",
                name="Trivy filesystem vulnerability, misconfig & license scan",
                status="BLOCKED",
                duration=tv_dur,
                timestamp=default_ts,
                notes=str(reason),
                source="Trivy",
                severity="INFO",
            )
        )
    elif trivy_err == "malformed" or not isinstance(trivy_json, dict) or not isinstance(trivy_json.get("Results"), list):
        report.malformed_reports.append("trivy_fs.json")
        report.security.trivy_status = "FAIL"
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-TRIVY",
                name="Trivy filesystem vulnerability scan",
                status="FAIL",
                duration=tv_dur,
                timestamp=default_ts,
                notes="trivy_fs.json malformed JSON.",
                source="Trivy",
                severity="HIGH",
            )
        )
        report.issues.append(
            IssueRecord(
                issue_id=f"ISS-{len(report.issues) + 1:03d}",
                category="Dependency Security",
                severity="HIGH",
                status="OPEN",
                source="Trivy",
                location="reports/trivy_fs.json",
                summary="Malformed Trivy filesystem report",
                details="Trivy JSON missing valid Results schema.",
            )
        )
    else:
        vuln_count = 0
        mis_count = 0
        has_high_crit = False
        seen_vulns: set[tuple[str, str, str, str]] = set()
        seen_mis: set[tuple[str, str, str]] = set()
        seen_sec: set[tuple[str, str, int]] = set()

        for target in trivy_json.get("Results", []) or []:
            if not isinstance(target, dict):
                continue
            target_name = str(target.get("Target", ""))
            for vuln in target.get("Vulnerabilities", []) or []:
                if not isinstance(vuln, dict):
                    continue
                pkg = str(vuln.get("PkgName", ""))
                inst = str(vuln.get("InstalledVersion", ""))
                vid = str(vuln.get("VulnerabilityID", "CVE"))
                if (target_name, vid, pkg, inst) in seen_vulns:
                    continue
                seen_vulns.add((target_name, vid, pkg, inst))
                vuln_count += 1
                sev = str(vuln.get("Severity", "LOW")).upper()
                report.security.bump(sev)
                if sev in ("CRITICAL", "HIGH"):
                    has_high_crit = True
                fixed = str(vuln.get("FixedVersion", "Not available"))
                title = str(vuln.get("Title", ""))
                report.records_by_sheet["Security Tests"].append(
                    CheckRecord(
                        sheet="Security Tests",
                        test_id=f"SEC-CVE-{vuln_count:03d}",
                        name=f"{vid}: {pkg}",
                        status="FAIL" if sev in ("CRITICAL", "HIGH") else "PASS",
                        duration="N/A",
                        timestamp=default_ts,
                        notes=title[:180] or f"Vulnerability in {pkg}",
                        source="Trivy",
                        severity=sev,
                        location_or_pkg=target_name,
                        installed_version=inst,
                        fixed_version=fixed,
                    )
                )
                report.issues.append(
                    IssueRecord(
                        issue_id=f"ISS-{len(report.issues) + 1:03d}",
                        category="Dependency Vulnerability",
                        severity=sev,
                        status="OPEN",
                        source="Trivy",
                        location=f"{pkg}@{inst}",
                        summary=vid,
                        details=f"{title} | Fixed version: {fixed}",
                    )
                )

            for mis in target.get("Misconfigurations", []) or []:
                if not isinstance(mis, dict):
                    continue
                mid = str(mis.get("ID", "TRIVY-MISCONF"))
                title = str(mis.get("Title", "Misconfiguration"))
                if (target_name, mid, title) in seen_mis:
                    continue
                seen_mis.add((target_name, mid, title))
                mis_count += 1
                sev = str(mis.get("Severity", "MEDIUM")).upper()
                report.security.bump(sev)
                if sev in ("CRITICAL", "HIGH"):
                    has_high_crit = True
                report.records_by_sheet["Security Tests"].append(
                    CheckRecord(
                        sheet="Security Tests",
                        test_id=f"SEC-MIS-{mis_count:03d}",
                        name=f"{mid}: {title[:100]}",
                        status="FAIL" if sev in ("CRITICAL", "HIGH") else "PASS",
                        duration="N/A",
                        timestamp=default_ts,
                        notes=f"{target_name}: {str(mis.get('Description', title))[:160]}",
                        source="Trivy",
                        severity=sev,
                        location_or_pkg=target_name,
                    )
                )
                report.issues.append(
                    IssueRecord(
                        issue_id=f"ISS-{len(report.issues) + 1:03d}",
                        category="Misconfiguration",
                        severity=sev,
                        status="OPEN",
                        source="Trivy",
                        location=target_name or "repo",
                        summary=mid,
                        details=str(mis.get("Resolution", title))[:500],
                    )
                )

            for sec in target.get("Secrets", []) or []:
                if not isinstance(sec, dict):
                    continue
                srule = str(sec.get("RuleID", "trivy-secret"))
                sline = int(sec.get("StartLine", 0) or 0)
                if (target_name, srule, sline) in seen_sec:
                    continue
                seen_sec.add((target_name, srule, sline))
                has_high_crit = True
                report.security.secrets += 1
                report.issues.append(
                    IssueRecord(
                        issue_id=f"ISS-{len(report.issues) + 1:03d}",
                        category="Secret Scanning",
                        severity="CRITICAL",
                        status="OPEN",
                        source="Trivy",
                        location=f"{target_name}:{sline}",
                        summary=f"Trivy secret alert: {srule}",
                        details="Secret value intentionally redacted.",
                    )
                )

        report.security.trivy_status = "FAIL" if has_high_crit else "PASS"
        if vuln_count == 0 and mis_count == 0 and not seen_sec:
            report.records_by_sheet["Security Tests"].append(
                CheckRecord(
                    sheet="Security Tests",
                    test_id="SEC-TRIVY",
                    name="Trivy filesystem, pubspec.lock & npm dependency scan",
                    status="PASS",
                    duration=tv_dur,
                    timestamp=default_ts,
                    notes="0 vulnerabilities, misconfigurations, or secrets reported.",
                    source="Trivy",
                    severity="NONE",
                )
            )

    # 5. DAST (OWASP ZAP Staging Only)
    dast_meta = _read_json(reports_dir / "dast_status.json")
    zap_json, zap_err = _read_json_strict(reports_dir / "zap_report.json")
    if zap_err == "malformed" or (zap_json is not None and not isinstance(zap_json, dict)):
        report.malformed_reports.append("zap_report.json")
        report.security.dast_status = "FAIL"
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-DAST",
                name="OWASP ZAP Baseline DAST (Staging Only)",
                status="FAIL",
                duration="0.00s",
                timestamp=default_ts,
                notes="zap_report.json malformed.",
                source="OWASP ZAP",
                severity="HIGH",
            )
        )
    elif zap_json is None:
        notes = (dast_meta or {}).get("notes") or "DAST BLOCKED: No safe staging URL configured (production excluded)."
        report.security.dast_status = "BLOCKED"
        report.records_by_sheet["Security Tests"].append(
            CheckRecord(
                sheet="Security Tests",
                test_id="SEC-DAST",
                name="OWASP ZAP Baseline DAST (Staging Only)",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes=str(notes),
                source="OWASP ZAP",
                severity="INFO",
            )
        )
    else:
        sites = zap_json.get("site", []) or []
        has_high = False
        alert_cnt = 0
        for site in sites:
            for alert in site.get("alerts", []) or []:
                alert_cnt += 1
                risk_code = str(alert.get("riskcode", "0"))
                sev = {"3": "HIGH", "2": "MEDIUM", "1": "LOW", "0": "INFO"}.get(risk_code, "INFO")
                if sev == "HIGH":
                    has_high = True
                report.security.bump(sev)
                name = str(alert.get("name", alert.get("alert", "ZAP Alert")))
                report.records_by_sheet["Security Tests"].append(
                    CheckRecord(
                        sheet="Security Tests",
                        test_id=f"SEC-DAST-{alert_cnt:03d}",
                        name=f"ZAP Alert: {name}",
                        status="FAIL" if sev in ("HIGH", "MEDIUM") else "PASS",
                        duration="N/A",
                        timestamp=default_ts,
                        notes=f"[{sev}] Instances={alert.get('count', 1)}",
                        source="OWASP ZAP",
                        severity=sev,
                    )
                )
        report.security.dast_status = "FAIL" if has_high else "PASS"
        if alert_cnt == 0:
            report.records_by_sheet["Security Tests"].append(
                CheckRecord(
                    sheet="Security Tests",
                    test_id="SEC-DAST",
                    name="OWASP ZAP Baseline DAST (Staging URL)",
                    status="PASS",
                    duration=str((dast_meta or {}).get("duration", "N/A")),
                    timestamp=default_ts,
                    notes="0 ZAP alerts reported.",
                    source="OWASP ZAP",
                    severity="NONE",
                )
            )

    sec_overall = (
        "FAIL"
        if "FAIL" in (report.security.sast_status, report.security.gitleaks_status, report.security.trivy_status)
        else (
            "BLOCKED"
            if "BLOCKED" in (report.security.sast_status, report.security.gitleaks_status, report.security.trivy_status)
            else "PASS"
        )
    )
    report.suite_statuses["Security scans (Gitleaks and Trivy)"] = {
        "status": "FAIL"
        if "FAIL" in (report.security.gitleaks_status, report.security.trivy_status)
        else (
            "BLOCKED"
            if "BLOCKED" in (report.security.gitleaks_status, report.security.trivy_status)
            else "PASS"
        ),
        "duration": f"GL:{gl_dur} / TV:{tv_dur}",
        "notes": f"Gitleaks={report.security.gitleaks_status} (secrets={report.security.secrets}), Trivy={report.security.trivy_status} (crit={report.security.critical}, high={report.security.high}, med={report.security.medium}, low={report.security.low}), SAST={report.security.sast_status}, DAST={report.security.dast_status}.",
    }
    _ = sec_overall


def parse_builds_and_performance(reports_dir: Path, report: ReportData, default_ts: str) -> None:
    format_status = _read_json(reports_dir / "dart_format_status.json")
    if isinstance(format_status, dict):
        fmt_stat = normalize_status(format_status.get("status"), "BLOCKED")
        report.records_by_sheet["Build Verification"].append(
            CheckRecord(
                sheet="Build Verification",
                test_id="BLD-FMT",
                name="Dart source formatting (dart format --output=none --set-exit-if-changed lib test)",
                status=fmt_stat,
                duration=str(format_status.get("duration", "0.00s")),
                timestamp=default_ts,
                notes=str(format_status.get("notes", "")),
                source="dart format",
            )
        )
        if fmt_stat == "FAIL":
            report.issues.append(
                IssueRecord(
                    issue_id=f"ISS-{len(report.issues) + 1:03d}",
                    category="Code Quality / Format",
                    severity="LOW",
                    status="OPEN",
                    source="dart format",
                    location="lib/ or test/",
                    summary="Unformatted Dart source files detected",
                    details=str(format_status.get("notes", "")),
                )
            )

    analyze_suite = report.suite_statuses.get("Flutter static analysis", {})
    report.records_by_sheet["Build Verification"].append(
        CheckRecord(
            sheet="Build Verification",
            test_id="BLD-ANALYZE",
            name="Flutter static analyzer (flutter analyze --no-pub)",
            status=normalize_status(analyze_suite.get("status"), "BLOCKED"),
            duration=str(analyze_suite.get("duration", "N/A")),
            timestamp=default_ts,
            notes=str(analyze_suite.get("notes", "")),
            source="flutter analyze --no-pub",
        )
    )

    build_status = _read_json(reports_dir / "build_status.json") or {}
    web = build_status.get("web", {}) if isinstance(build_status, dict) else {}
    web_stat = normalize_status(web.get("status"), "BLOCKED")
    report.web_build_status = web_stat
    if web_stat == "FAIL":
        report.build_failures += 1
        report.issues.append(
            IssueRecord(
                issue_id=f"ISS-{len(report.issues) + 1:03d}",
                category="Web Build",
                severity="HIGH",
                status="OPEN",
                source="flutter build web",
                location="build/web",
                summary="Production Web release build failed",
                details=str(web.get("notes", "")),
            )
        )
    report.records_by_sheet["Build Verification"].append(
        CheckRecord(
            sheet="Build Verification",
            test_id="BLD-WEB-001",
            name="Production Web Release Build (flutter build web --release --no-pub)",
            status=web_stat,
            duration=str(web.get("duration", "0.00s")),
            timestamp=default_ts,
            notes=str(web.get("notes", "Web build status not provided.")),
            source="flutter build web --release",
            location_or_pkg="build/web",
        )
    )
    report.suite_statuses["Production Web build"] = {
        "status": web_stat,
        "duration": str(web.get("duration", "0.00s")),
        "notes": str(web.get("notes", "Not executed")),
    }

    android = build_status.get("android", {}) if isinstance(build_status, dict) else {}
    and_stat = normalize_status(android.get("status"), "BLOCKED")
    report.android_build_status = and_stat
    if and_stat == "FAIL":
        report.build_failures += 1
        report.issues.append(
            IssueRecord(
                issue_id=f"ISS-{len(report.issues) + 1:03d}",
                category="Android ARM64 Build",
                severity="HIGH",
                status="OPEN",
                source="flutter build apk",
                location="android/",
                summary="Android ARM64 release APK build failed",
                details=str(android.get("notes", "")),
            )
        )
    elif and_stat == "BLOCKED":
        report.issues.append(
            IssueRecord(
                issue_id=f"ISS-{len(report.issues) + 1:03d}",
                category="Android ARM64 Build",
                severity="INFO",
                status="BLOCKED",
                source="flutter build apk",
                location="android/app/google-services.json",
                summary="Android CI APK build BLOCKED without GOOGLE_SERVICES_JSON_BASE64 secret",
                details=str(android.get("notes", "Configure GOOGLE_SERVICES_JSON_BASE64 repository secret.")),
            )
        )
    report.records_by_sheet["Build Verification"].append(
        CheckRecord(
            sheet="Build Verification",
            test_id="BLD-AND-001",
            name="Android ARM64 Release APK Build (flutter build apk --release --target-platform=android-arm64)",
            status=and_stat,
            duration=str(android.get("duration", "0.00s")),
            timestamp=default_ts,
            notes=str(android.get("notes", "Android build status not provided.")),
            source="flutter build apk --release",
            location_or_pkg=str(android.get("artifact", "SmartQueue.apk")),
        )
    )
    report.suite_statuses["Android ARM64 release build"] = {
        "status": and_stat,
        "duration": str(android.get("duration", "0.00s")),
        "notes": str(android.get("notes", "Not executed")),
    }

    # Performance Metrics
    perf_json = _read_json(reports_dir / "performance_metrics.json")
    if isinstance(perf_json, dict) and isinstance(perf_json.get("metrics"), list) and perf_json["metrics"]:
        for idx, m in enumerate(perf_json["metrics"], start=1):
            if not isinstance(m, dict):
                continue
            report.records_by_sheet["Performance Metrics"].append(
                CheckRecord(
                    sheet="Performance Metrics",
                    test_id=str(m.get("id", f"PERF-{idx:03d}")),
                    name=str(m.get("name", f"Metric #{idx}")),
                    status=normalize_status(m.get("status"), "PASS"),
                    duration=str(m.get("value", m.get("duration", "N/A"))),
                    timestamp=default_ts,
                    notes=str(m.get("notes", "")),
                    source=str(m.get("source", "CI Profiler")),
                )
            )
    else:
        if web_stat == "PASS":
            report.records_by_sheet["Performance Metrics"].append(
                CheckRecord(
                    sheet="Performance Metrics",
                    test_id="PERF-WEB-BUILD",
                    name="Production Web Release Compile Duration",
                    status="PASS",
                    duration=str(web.get("duration", "N/A")),
                    timestamp=default_ts,
                    notes="Measured actual release web compile time.",
                    source="flutter build web",
                )
            )
        if and_stat == "PASS":
            report.records_by_sheet["Performance Metrics"].append(
                CheckRecord(
                    sheet="Performance Metrics",
                    test_id="PERF-APK-BUILD",
                    name="Android ARM64 Release APK Compile Duration",
                    status="PASS",
                    duration=str(android.get("duration", "N/A")),
                    timestamp=default_ts,
                    notes="Measured actual release APK compile time.",
                    source="flutter build apk",
                )
            )
        report.records_by_sheet["Performance Metrics"].append(
            CheckRecord(
                sheet="Performance Metrics",
                test_id="PERF-LIGHTHOUSE",
                name="Headless Browser Lighthouse FCP / TTI / FPS Audit",
                status="NOT CONFIGURED",
                duration="0.00s",
                timestamp=default_ts,
                notes="Requires hosted non-production staging URL and Lighthouse CI budget config.",
                source="Lighthouse CI",
            )
        )


def evaluate_quality_gates(report: ReportData, allow_high_waiver: bool = False) -> None:
    reasons: list[str] = []
    if report.malformed_reports:
        reasons.append(
            f"Malformed or invalid security report(s): {', '.join(sorted(set(report.malformed_reports)))}."
        )
    if report.missing_security_reports:
        reasons.append(
            f"Required security/static-analysis report(s) missing: {', '.join(sorted(set(report.missing_security_reports)))}."
        )
    if report.security.critical > 0 or report.security.secrets > 0:
        reasons.append(
            f"Critical/secret security findings detected (critical={report.security.critical}, secrets={report.security.secrets})."
        )
    if report.security.high > 0 and not allow_high_waiver:
        reasons.append(
            f"High-severity security findings detected (high={report.security.high}) without documented approval."
        )
    if report.flutter_test_failures > 0:
        reasons.append(f"{report.flutter_test_failures} Flutter test case(s) failed.")
    if report.functions_test_failures > 0:
        reasons.append(f"{report.functions_test_failures} Cloud Functions check(s) failed.")
    if report.flutter_analyze_errors > 0:
        reasons.append(f"{report.flutter_analyze_errors} Flutter static analyzer error(s) found.")
    if report.build_failures > 0:
        reasons.append(f"{report.build_failures} build verification job(s) failed.")

    if reasons or "FAIL" in (
        report.security.sast_status,
        report.security.trivy_status,
        report.security.gitleaks_status,
        report.security.dast_status,
    ):
        report.quality_gate_status = "FAIL"
    elif "BLOCKED" in (
        report.security.sast_status,
        report.security.trivy_status,
        report.security.gitleaks_status,
    ):
        report.quality_gate_status = "FAIL"
        reasons.append("Mandatory security gate (SAST, Gitleaks, or Trivy) was BLOCKED / did not run.")
    elif report.security.dast_status == "BLOCKED" or report.android_build_status == "BLOCKED":
        report.quality_gate_status = "BLOCKED"
        if report.security.dast_status == "BLOCKED":
            reasons.append("OWASP ZAP DAST is BLOCKED: no safe staging URL configured (production excluded).")
        if report.android_build_status == "BLOCKED":
            reasons.append("Android ARM64 release APK build is BLOCKED: GOOGLE_SERVICES_JSON_BASE64 secret not set.")
    else:
        report.quality_gate_status = "PASS"

    report.quality_gate_reasons = reasons


def _style_cell(cell: Any, font=None, fill=None, align=None, border=None) -> None:
    if font:
        cell.font = font
    if fill:
        cell.fill = fill
    if align:
        cell.alignment = align
    if border:
        cell.border = border


def _add_status_cf(ws: Any, cell_range: str) -> None:
    for status, (bg, fg) in STATUS_COLORS.items():
        ws.conditional_formatting.add(
            cell_range,
            CellIsRule(
                operator="equal",
                formula=[f'"{status}"'],
                fill=PatternFill(start_color=bg, end_color=bg, fill_type="solid"),
                font=Font(name="Calibri", size=10, color=fg, bold=True),
            ),
        )


def _auto_fit_columns(ws: Any, min_width: int = 12, max_width: int = 58) -> None:
    for col in ws.columns:
        max_len = 0
        col_letter = get_column_letter(col[0].column)
        for cell in col:
            val = "" if cell.value is None else str(cell.value)
            if val.startswith("="):
                val = "100.0%"
            max_len = max(max_len, len(val.splitlines()[0]) if val else 0)
        ws.column_dimensions[col_letter].width = max(min_width, min(max_len + 4, max_width))


def build_workbook(report: ReportData, output_path: Path) -> None:
    wb = Workbook()
    default_ws = wb.active
    default_ws.title = "Executive Summary"
    for name in ALL_SHEETS[1:]:
        wb.create_sheet(title=name)

    thin_side = Side(style="thin", color="CBD5E1")
    border = Border(left=thin_side, right=thin_side, top=thin_side, bottom=thin_side)
    title_font = Font(name="Calibri", size=16, bold=True, color="FFFFFF")
    header_font = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
    bold_font = Font(name="Calibri", size=11, bold=True, color="0F172A")
    body_font = Font(name="Calibri", size=10, color="1E293B")

    navy_fill = PatternFill("solid", fgColor="0F172A")
    blue_fill = PatternFill("solid", fgColor="1E3A8A")
    sub_fill = PatternFill("solid", fgColor="EFF6FF")
    zebra_fill = PatternFill("solid", fgColor="F8FAFC")

    # ── 1. Populate all 8 Test / Verification Sheets ─────────────────────────
    for sheet_name in CHECK_SHEETS:
        ws = wb[sheet_name]
        ws.views.sheetView[0].showGridLines = True
        has_sec_cols = sheet_name == "Security Tests"
        last_col = "K" if has_sec_cols else "G"

        ws.merge_cells(f"A1:{last_col}1")
        ws["A1"] = f"SmartQueue — {sheet_name}"
        _style_cell(ws["A1"], font=title_font, fill=navy_fill, align=Alignment(horizontal="left", vertical="center", indent=1))
        ws.row_dimensions[1].height = 30

        ws.merge_cells(f"A2:{last_col}2")
        ws["A2"] = f"Run ID: {report.run_id} | Branch: {report.branch} | Commit: {report.commit_sha[:10]} | Workflow: {report.workflow_run_url}"
        _style_cell(ws["A2"], font=Font(name="Calibri", size=10, italic=True, color="334155"), fill=sub_fill, align=Alignment(horizontal="left", vertical="center", indent=1))
        ws.row_dimensions[2].height = 20

        headers = ["Test ID", "Test Case Name", "Status", "Duration", "Timestamp", "Error / Notes", "Source Job / Tool"]
        if has_sec_cols:
            headers.extend(["Severity", "Location / Package", "Installed Version", "Fixed Version"])

        for col_idx, h in enumerate(headers, start=1):
            c = ws.cell(row=4, column=col_idx, value=h)
            _style_cell(c, font=header_font, fill=blue_fill, align=Alignment(horizontal="center", vertical="center", wrap_text=True), border=border)
        ws.row_dimensions[4].height = 26

        rows = report.records_by_sheet[sheet_name]
        if not rows:
            rows = [
                CheckRecord(
                    sheet=sheet_name,
                    test_id=f"{sheet_name[:3].upper()}-000",
                    name=f"No checks executed in {sheet_name}",
                    status="NOT AVAILABLE",
                    duration="0.00s",
                    timestamp=report.timestamp,
                    notes="Not run in this workflow invocation.",
                    source="CI Orchestrator",
                )
            ]

        for row_offset, rec in enumerate(rows, start=5):
            vals = [rec.test_id, rec.name, rec.status, rec.duration, rec.timestamp, rec.notes, rec.source]
            if has_sec_cols:
                vals.extend([rec.severity, rec.location_or_pkg, rec.installed_version, rec.fixed_version])
            for col_idx, val in enumerate(vals, start=1):
                c = ws.cell(row=row_offset, column=col_idx, value=val)
                fill = zebra_fill if row_offset % 2 == 1 else None
                align = Alignment(horizontal="center" if col_idx in (1, 3, 4, 8) else "left", vertical="center", wrap_text=True)
                _style_cell(c, font=body_font, fill=fill, align=align, border=border)

        max_row = 4 + len(rows)
        _add_status_cf(ws, f"C5:C{max_row}")
        ws.freeze_panes = "A5"
        ws.auto_filter.ref = f"A4:{last_col}{max_row}"
        _auto_fit_columns(ws)

    # ── 2. Known Issues Sheet ────────────────────────────────────────────────
    iws = wb["Known Issues"]
    iws.merge_cells("A1:H1")
    iws["A1"] = "SmartQueue — Known Issues, Test Failures & Security Findings"
    _style_cell(iws["A1"], font=title_font, fill=navy_fill, align=Alignment(horizontal="left", vertical="center", indent=1))
    iws.row_dimensions[1].height = 30

    i_headers = ["Issue ID", "Category", "Severity", "Status", "Source Tool", "Location / Package", "Title / Summary", "Details / Remediation"]
    for col_idx, h in enumerate(i_headers, start=1):
        c = iws.cell(row=3, column=col_idx, value=h)
        _style_cell(c, font=header_font, fill=blue_fill, align=Alignment(horizontal="center", vertical="center", wrap_text=True), border=border)
    iws.row_dimensions[3].height = 24

    if report.issues:
        for idx, d in enumerate(report.issues, start=4):
            vals = [d.issue_id, d.category, d.severity, d.status, d.source, d.location, d.summary, d.details]
            for col_idx, val in enumerate(vals, start=1):
                c = iws.cell(row=idx, column=col_idx, value=val)
                align = Alignment(horizontal="center" if col_idx in (1, 3, 4) else "left", vertical="center", wrap_text=True)
                _style_cell(c, font=body_font, align=align, border=border)
        for sev, (bg, fg) in SEVERITY_COLORS.items():
            iws.conditional_formatting.add(
                f"C4:C{3 + len(report.issues)}",
                CellIsRule(operator="equal", formula=[f'"{sev}"'], fill=PatternFill(start_color=bg, end_color=bg, fill_type="solid"), font=Font(name="Calibri", size=10, color=fg, bold=True)),
            )
        _add_status_cf(iws, f"D4:D{3 + len(report.issues)}")
        iws.auto_filter.ref = f"A3:H{3 + len(report.issues)}"
    else:
        iws.merge_cells("A4:H4")
        iws["A4"] = "No open failures, CVEs, or blocked items were observed."
        _style_cell(iws["A4"], font=Font(name="Calibri", size=10, italic=True, color="166534"), fill=PatternFill("solid", fgColor="DCFCE7"), align=Alignment(horizontal="center", vertical="center"), border=border)
    iws.freeze_panes = "A4"
    _auto_fit_columns(iws)

    # ── 3. Executive Summary Sheet ───────────────────────────────────────────
    es = wb["Executive Summary"]
    es.merge_cells("A1:H1")
    es["A1"] = "SmartQueue — GitHub Actions Test & Release Executive Summary"
    _style_cell(es["A1"], font=Font(name="Calibri", size=18, bold=True, color="FFFFFF"), fill=navy_fill, align=Alignment(horizontal="left", vertical="center", indent=1))
    es.row_dimensions[1].height = 36

    meta_rows = [
        ("Workflow Run ID", report.run_id, "Git Commit SHA", report.commit_sha),
        ("Branch", report.branch, "Execution Timestamp", report.timestamp),
        ("Total Execution Duration", report.total_duration, "Quality Gate Verdict", report.quality_gate_status),
        ("Latest Workflow Run URL", report.workflow_run_url, "Security Findings (Crit/High/Sec)", f"Critical={report.security.critical}, High={report.security.high}, Secrets={report.security.secrets}"),
    ]
    for r_idx, (k1, v1, k2, v2) in enumerate(meta_rows, start=3):
        es.cell(row=r_idx, column=1, value=k1)
        c_v1 = es.cell(row=r_idx, column=2, value=v1)
        if k1 == "Latest Workflow Run URL" and str(v1).startswith("http"):
            c_v1.hyperlink = str(v1)
        es.cell(row=r_idx, column=4, value=k2)
        es.cell(row=r_idx, column=5, value=v2)
        for col_idx in (1, 4):
            _style_cell(es.cell(row=r_idx, column=col_idx), font=bold_font, fill=sub_fill, border=border)
        for col_idx in (2, 5):
            _style_cell(es.cell(row=r_idx, column=col_idx), font=body_font, border=border)
    _add_status_cf(es, "E5:E5")

    # Per-sheet aggregate breakdown (Rows 24..32) referenced by KPI formulas above
    bd_header_row = 22
    es.cell(row=bd_header_row, column=1, value="Worksheet Summary Table").font = Font(name="Calibri", size=12, bold=True, color="0F172A")
    bd_cols = ["Worksheet", "Total Logged", "PASS", "FAIL", "SKIPPED", "BLOCKED", "NOT CONFIGURED", "NOT AVAILABLE"]
    for col_idx, h in enumerate(bd_cols, start=1):
        _style_cell(es.cell(row=23, column=col_idx, value=h), font=header_font, fill=blue_fill, align=Alignment(horizontal="center", vertical="center"), border=border)

    first_bd = 24
    for offset, sname in enumerate(CHECK_SHEETS):
        r = first_bd + offset
        q = f"'{sname}'"
        es.cell(row=r, column=1, value=sname)
        es.cell(row=r, column=2, value=f"=COUNTA({q}!A5:A1000)")
        es.cell(row=r, column=3, value=f'=COUNTIF({q}!C5:C1000,"PASS")')
        es.cell(row=r, column=4, value=f'=COUNTIF({q}!C5:C1000,"FAIL")')
        es.cell(row=r, column=5, value=f'=COUNTIF({q}!C5:C1000,"SKIPPED")')
        es.cell(row=r, column=6, value=f'=COUNTIF({q}!C5:C1000,"BLOCKED")')
        es.cell(row=r, column=7, value=f'=COUNTIF({q}!C5:C1000,"NOT CONFIGURED")')
        es.cell(row=r, column=8, value=f'=COUNTIF({q}!C5:C1000,"NOT AVAILABLE")')
        for col_idx in range(1, 9):
            _style_cell(es.cell(row=r, column=col_idx), font=body_font, align=Alignment(horizontal="left" if col_idx == 1 else "center"), border=border)

    tot_bd = first_bd + len(CHECK_SHEETS)
    es.cell(row=tot_bd, column=1, value="TOTAL")
    for col_idx, let in enumerate(["B", "C", "D", "E", "F", "G", "H"], start=2):
        es.cell(row=tot_bd, column=col_idx, value=f"=SUM({let}{first_bd}:{let}{tot_bd - 1})")
    for col_idx in range(1, 9):
        _style_cell(es.cell(row=tot_bd, column=col_idx), font=bold_font, fill=sub_fill, align=Alignment(horizontal="left" if col_idx == 1 else "center"), border=border)

    # Required Suite Audit Matrix (Cols D..F rows 8..17)
    es.cell(row=8, column=4, value="Suite Audit Name")
    es.cell(row=8, column=5, value="Suite Status")
    es.cell(row=8, column=6, value="Duration")
    es.cell(row=8, column=7, value="Evidence / Notes")
    for col_idx in (4, 5, 6, 7):
        _style_cell(es.cell(row=8, column=col_idx), font=header_font, fill=blue_fill, align=Alignment(horizontal="center"), border=border)

    ordered_suite_names = [
        "Flutter unit and widget tests",
        "Flutter static analysis",
        "Firebase Functions Node.js tests",
        "Selenium browser tests",
        "Appium Android tests",
        "Load and performance tests",
        "Security scans (Gitleaks and Trivy)",
        "Android ARM64 release build",
        "Production Web build",
    ]
    for idx, sname in enumerate(ordered_suite_names, start=9):
        meta = report.suite_statuses.get(sname, {"status": "NOT AVAILABLE", "duration": "0.00s", "notes": "Not run"})
        es.cell(row=idx, column=4, value=sname)
        es.cell(row=idx, column=5, value=meta.get("status", "NOT AVAILABLE"))
        es.cell(row=idx, column=6, value=meta.get("duration", "0.00s"))
        es.cell(row=idx, column=7, value=meta.get("notes", ""))
        for col_idx in (4, 5, 6, 7):
            _style_cell(es.cell(row=idx, column=col_idx), font=body_font, align=Alignment(horizontal="center" if col_idx in (5, 6) else "left", wrap_text=True), border=border)
    _add_status_cf(es, "E9:E17")

    # Executive KPI Table (Cols A..B rows 8..18)
    es.cell(row=8, column=1, value="Executive Metric")
    es.cell(row=8, column=2, value="Value")
    for col_idx in (1, 2):
        _style_cell(es.cell(row=8, column=col_idx), font=header_font, fill=blue_fill, align=Alignment(horizontal="center"), border=border)

    kpi_rows = [
        ("Total Test Suites", "=COUNTA(D9:D17)"),
        ("Total Executed Tests", f"=C{tot_bd}+D{tot_bd}"),
        ("Passed Tests", f"=C{tot_bd}"),
        ("Failed Tests", f"=D{tot_bd}"),
        ("Skipped Tests", f"=E{tot_bd}"),
        ("Blocked Tests", f"=F{tot_bd}+G{tot_bd}+H{tot_bd}"),
        ("Overall Pass Percentage", f'=IF((C{tot_bd}+D{tot_bd})=0,"N/A",C{tot_bd}/(C{tot_bd}+D{tot_bd}))'),
        ("Android Build Status", report.android_build_status),
        ("Web Build Status", report.web_build_status),
    ]
    for offset, (label, val) in enumerate(kpi_rows, start=9):
        c1 = es.cell(row=offset, column=1, value=label)
        c2 = es.cell(row=offset, column=2, value=val)
        if "Percentage" in label:
            c2.number_format = "0.0%"
        _style_cell(c1, font=bold_font, border=border)
        _style_cell(c2, font=bold_font, align=Alignment(horizontal="center"), border=border)
    _add_status_cf(es, "B16:B17")

    # Pie Chart of Passed / Failed / Skipped / Blocked on Executive Summary
    pie = PieChart()
    pie.title = "Check Execution Breakdown"
    pie_data = Reference(es, min_col=2, min_row=11, max_row=14)
    pie_cats = Reference(es, min_col=1, min_row=11, max_row=14)
    pie.add_data(pie_data, titles_from_data=False)
    pie.set_categories(pie_cats)
    pie.width = 13
    pie.height = 9
    es.add_chart(pie, "A35")

    bar = BarChart()
    bar.type = "bar"
    bar.grouping = "stacked"
    bar.overlap = 100
    bar.title = "Results by Test Worksheet"
    data_ref = Reference(es, min_col=3, min_row=23, max_col=8, max_row=tot_bd - 1)
    cats_ref = Reference(es, min_col=1, min_row=24, max_row=tot_bd - 1)
    bar.add_data(data_ref, titles_from_data=True)
    bar.set_categories(cats_ref)
    bar.width = 18
    bar.height = 10
    es.add_chart(bar, "D35")

    _auto_fit_columns(es, min_width=16, max_width=52)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    wb.save(output_path)


def write_summary_json(report: ReportData, out_json: Path) -> None:
    counts = {s: 0 for s in ALLOWED_STATUSES}
    for rows in report.records_by_sheet.values():
        for r in rows:
            counts[r.status] = counts.get(r.status, 0) + 1
    executed = counts["PASS"] + counts["FAIL"]
    pass_pct: float | str = round((counts["PASS"] / executed) * 100.0, 2) if executed > 0 else "N/A"
    blocked_total = counts["BLOCKED"] + counts["NOT CONFIGURED"] + counts["NOT AVAILABLE"]

    summary = {
        "run_id": report.run_id,
        "workflow_run_url": report.workflow_run_url,
        "commit_sha": report.commit_sha,
        "branch": report.branch,
        "timestamp": report.timestamp,
        "total_duration": report.total_duration,
        "total_suites": len(report.suite_statuses),
        "total_cases": sum(counts.values()),
        "total_executed_tests": executed,
        "passed": counts["PASS"],
        "failed": counts["FAIL"],
        "skipped": counts["SKIPPED"],
        "blocked": blocked_total,
        "blocked_breakdown": {
            "BLOCKED": counts["BLOCKED"],
            "NOT CONFIGURED": counts["NOT CONFIGURED"],
            "NOT AVAILABLE": counts["NOT AVAILABLE"],
        },
        "pass_percentage": pass_pct,
        "android_build_status": report.android_build_status,
        "web_build_status": report.web_build_status,
        "suite_statuses": report.suite_statuses,
        "security": {
            "critical": report.security.critical,
            "high": report.security.high,
            "medium": report.security.medium,
            "low": report.security.low,
            "info": report.security.info,
            "secrets": report.security.secrets,
            "sast_status": report.security.sast_status,
            "trivy_status": report.security.trivy_status,
            "gitleaks_status": report.security.gitleaks_status,
            "dast_status": report.security.dast_status,
        },
        "quality_gate": report.quality_gate_status,
        "quality_gate_reasons": report.quality_gate_reasons,
        "defect_count": len(report.issues),
    }
    out_json.parent.mkdir(parents=True, exist_ok=True)
    out_json.write_text(json.dumps(summary, indent=2), encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate SmartQueue_Test_Report.xlsx.")
    parser.add_argument("--reports-dir", required=True, help="Directory with CI tool outputs")
    parser.add_argument("--repo-root", default=".", help="Repository root directory")
    parser.add_argument("--output", default="SmartQueue_Test_Report.xlsx", help="Output .xlsx file path")
    parser.add_argument("--summary-json", default="", help="Optional summary JSON output path")
    parser.add_argument("--run-id", default=os.environ.get("GITHUB_RUN_ID", "local-run"))
    parser.add_argument("--run-url", default="", help="Latest workflow run URL")
    parser.add_argument("--commit-sha", default=os.environ.get("GITHUB_SHA", "local"))
    parser.add_argument("--branch", default=os.environ.get("GITHUB_REF_NAME", "main"))
    parser.add_argument("--total-duration", default="N/A")
    parser.add_argument("--allow-high-waiver", action="store_true")
    args = parser.parse_args()

    reports_dir = Path(args.reports_dir)
    repo_root = Path(args.repo_root)
    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")

    run_url = args.run_url.strip()
    if not run_url:
        srv = os.environ.get("GITHUB_SERVER_URL", "").strip()
        repo = os.environ.get("GITHUB_REPOSITORY", "").strip()
        if srv and repo and args.run_id and args.run_id != "local-run":
            run_url = f"{srv}/{repo}/actions/runs/{args.run_id}"
        else:
            run_url = "https://github.com/shashankbheemavarapu/Smart-Queue/actions"

    report = ReportData(
        run_id=args.run_id,
        workflow_run_url=run_url,
        commit_sha=args.commit_sha,
        branch=args.branch,
        timestamp=now_iso,
        total_duration=args.total_duration,
    )

    parse_flutter_tests(reports_dir, report, now_iso)
    parse_node_functions_tests(reports_dir, report, now_iso)
    _parse_external_suite(
        reports_dir,
        report,
        now_iso,
        sheet_name="Selenium Tests",
        suite_label="Selenium browser tests",
        report_filename="selenium_report.json",
        status_filename="selenium_status.json",
        default_id="SEL-001",
        default_name="Selenium WebDriver End-to-End Browser Suite",
        default_status="NOT CONFIGURED",
        default_notes="No Selenium browser test suite is configured in the repository.",
        default_source="Selenium WebDriver",
    )
    _parse_external_suite(
        reports_dir,
        report,
        now_iso,
        sheet_name="Appium Tests",
        suite_label="Appium Android tests",
        report_filename="appium_report.json",
        status_filename="appium_status.json",
        default_id="APP-001",
        default_name="Appium Android Mobile Device Automation Suite",
        default_status="NOT AVAILABLE",
        default_notes="Appium mobile automation & Android device farm are not available on hosted GitHub Actions runners.",
        default_source="Appium",
    )
    _parse_external_suite(
        reports_dir,
        report,
        now_iso,
        sheet_name="Load Tests",
        suite_label="Load and performance tests",
        report_filename="load_report.json",
        status_filename="load_status.json",
        default_id="LOAD-001",
        default_name="Load & Stress Testing Suite (Staging Only)",
        default_status="NOT CONFIGURED",
        default_notes="No staging load test harness configured; live Firebase and Overpass endpoints are excluded from stress testing.",
        default_source="Load Runner",
    )
    parse_security_and_static(reports_dir, repo_root, report, now_iso)
    parse_builds_and_performance(reports_dir, report, now_iso)
    evaluate_quality_gates(report, allow_high_waiver=args.allow_high_waiver)

    out_xlsx = Path(args.output)
    build_workbook(report, out_xlsx)

    if args.summary_json:
        write_summary_json(report, Path(args.summary_json))
    else:
        write_summary_json(report, out_xlsx.with_suffix(".summary.json"))

    print(f"Generated Excel report: {out_xlsx}")
    print(f"Quality Gate: {report.quality_gate_status}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
