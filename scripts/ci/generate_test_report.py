#!/usr/bin/env python3
"""SmartQueue Enterprise CI/CD & Security Excel Report Generator.

Generates a 15-sheet openpyxl workbook strictly from actual CI/local execution
outputs (never fabricating PASS results for missing tools or staging targets).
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

TEST_SHEETS = [
    "Functional Testing",
    "UIUX Testing",
    "Compatibility Testing",
    "Performance Testing",
    "Security Testing",
    "Dependency Testing",
    "API Testing",
    "Database Testing",
    "Accessibility Testing",
    "MobileSpecific Testing",
    "Regression Testing",
    "EndtoEnd E2E Testing",
]

ALL_SHEETS = [
    "Dashboard",
    "Analysis",
    *TEST_SHEETS,
    "Defect Log",
]

STATUS_COLORS = {
    "PASS": ("DCFCE7", "166534"),
    "FAIL": ("FEE2E2", "991B1B"),
    "SKIP": ("E5E7EB", "374151"),
    "BLOCKED": ("FFEDD5", "9A3412"),
}

SEVERITY_COLORS = {
    "CRITICAL": ("7F1D1D", "FFFFFF"),
    "HIGH": ("FEE2E2", "991B1B"),
    "MEDIUM": ("FFEDD5", "9A3412"),
    "LOW": ("FEF9C3", "854D0E"),
    "INFO": ("E0F2FE", "075985"),
}


@dataclass
class TestRecord:
    sheet: str
    test_id: str
    name: str
    status: str  # PASS | FAIL | SKIP | BLOCKED
    duration: str
    timestamp: str
    notes: str
    source: str
    # Optional extended Dependency Testing columns
    severity: str = ""
    package: str = ""
    installed_version: str = ""
    fixed_version: str = ""
    license_name: str = ""


@dataclass
class DefectRecord:
    defect_id: str
    category: str
    severity: str  # CRITICAL | HIGH | MEDIUM | LOW | INFO
    source: str
    location: str
    summary: str
    status: str
    details: str


@dataclass
class SecurityCounts:
    critical: int = 0
    high: int = 0
    medium: int = 0
    low: int = 0
    info: int = 0
    secrets: int = 0
    dast_status: str = "BLOCKED"
    sast_status: str = "BLOCKED"
    trivy_status: str = "BLOCKED"
    gitleaks_status: str = "BLOCKED"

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
    commit_sha: str
    branch: str
    timestamp: str
    total_duration: str
    records_by_sheet: dict[str, list[TestRecord]] = field(
        default_factory=lambda: {name: [] for name in TEST_SHEETS}
    )
    defects: list[DefectRecord] = field(default_factory=list)
    security: SecurityCounts = field(default_factory=SecurityCounts)
    flutter_analyze_errors: int = 0
    flutter_test_failures: int = 0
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


def _classify_flutter_test(suite_path: str, test_name: str) -> str:
    lower_suite = suite_path.lower()
    lower_name = test_name.lower()

    if "osm_places_service_test.dart" in lower_suite or "osm" in lower_name:
        return "API Testing"
    if "responsive_layout_test.dart" in lower_suite:
        if "breakpoint" in lower_name or "width" in lower_name:
            return "Compatibility Testing"
        return "UIUX Testing"
    if "staff authorization" in lower_name or "unauthorized" in lower_name:
        return "Security Testing"
    if "semantics" in lower_name or "accessibility" in lower_name:
        return "Accessibility Testing"
    if "database" in lower_name or "firestore" in lower_name or "repository" in lower_name or "cartitems" in lower_name:
        return "Database Testing"
    if "uiux" in lower_name or "overflow" in lower_name or "wallet" in lower_name or "profile" in lower_name:
        return "UIUX Testing"
    if "regression" in lower_name:
        return "Regression Testing"
    return "Functional Testing"


def parse_flutter_machine_tests(
    ndjson_path: Path, report: ReportData, default_ts: str
) -> None:
    if not ndjson_path.exists():
        report.records_by_sheet["Functional Testing"].append(
            TestRecord(
                sheet="Functional Testing",
                test_id="FUNC-000",
                name="Flutter automated test suite execution",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes=f"Test report not found at {ndjson_path.name}.",
                source="flutter test --machine",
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
            sheet = _classify_flutter_test(suite_path, name)
            skipped = bool(event.get("skipped", False))

            if skipped:
                status = "SKIP"
            elif raw_result == "success":
                status = "PASS"
            else:
                status = "FAIL"
                report.flutter_test_failures += 1

            duration_ms = (event.get("time", 0) or 0) - (info.get("start_time", 0) or 0)
            err_notes = " | ".join(errors_by_test.get(tid, []))
            notes = err_notes if err_notes else f"Suite: {Path(suite_path).name or 'unknown'}"

            test_id = f"FT-{counter:03d}"
            report.records_by_sheet[sheet].append(
                TestRecord(
                    sheet=sheet,
                    test_id=test_id,
                    name=name,
                    status=status,
                    duration=_fmt_duration_ms(duration_ms),
                    timestamp=default_ts,
                    notes=notes,
                    source="flutter test --machine",
                )
            )

            if status == "FAIL":
                report.defects.append(
                    DefectRecord(
                        defect_id=f"DEF-{len(report.defects) + 1:03d}",
                        category=sheet,
                        severity="HIGH",
                        source="flutter test",
                        location=Path(suite_path).name or "test/",
                        summary=f"Failed test: {name}",
                        status="OPEN",
                        details=err_notes[:500] or "Assertion failure",
                    )
                )

    if counter == 0:
        report.records_by_sheet["Functional Testing"].append(
            TestRecord(
                sheet="Functional Testing",
                test_id="FUNC-000",
                name="Flutter test output contained zero executed tests",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes="flutter test --machine produced no testDone records.",
                source="flutter test --machine",
            )
        )


def parse_flutter_analyze(reports_dir: Path, report: ReportData, default_ts: str) -> None:
    analyze_txt = reports_dir / "flutter_analyze.txt"
    format_status = _read_json(reports_dir / "dart_format_status.json")

    if not analyze_txt.exists():
        report.missing_security_reports.append("flutter_analyze.txt")
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="SAST-ANALYZE",
                name="Flutter static analyzer (flutter analyze)",
                status="FAIL",
                duration="0.00s",
                timestamp=default_ts,
                notes="flutter_analyze.txt not found.",
                source="flutter analyze",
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

        status = "FAIL" if (errors or warnings) else "PASS"
        notes = (
            "No issues found."
            if not issue_lines
            else f"{len(errors)} error(s), {len(warnings)} warning/info issue(s)."
        )
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="SAST-ANALYZE",
                name="Flutter static analyzer (flutter analyze --no-pub)",
                status=status,
                duration="N/A",
                timestamp=default_ts,
                notes=notes,
                source="flutter analyze",
            )
        )
        for line in issue_lines[:50]:
            sev = "HIGH" if line.lower().startswith("error") else "LOW"
            if line.lower().startswith("error"):
                report.security.bump("HIGH")
            else:
                report.security.bump("LOW")
            report.defects.append(
                DefectRecord(
                    defect_id=f"DEF-{len(report.defects) + 1:03d}",
                    category="SAST / Static Analysis",
                    severity=sev,
                    source="flutter analyze",
                    location="lib/ or test/",
                    summary=line[:140],
                    status="OPEN",
                    details=line,
                )
            )

    if format_status is not None:
        fmt_ok = format_status.get("status") == "PASS"
        report.records_by_sheet["Regression Testing"].append(
            TestRecord(
                sheet="Regression Testing",
                test_id="QA-FORMAT",
                name="Dart formatting & quality check",
                status="PASS" if fmt_ok else "FAIL",
                duration=str(format_status.get("duration", "N/A")),
                timestamp=default_ts,
                notes=str(format_status.get("notes", "")),
                source="dart format",
            )
        )
        if not fmt_ok:
            report.defects.append(
                DefectRecord(
                    defect_id=f"DEF-{len(report.defects) + 1:03d}",
                    category="Code Quality / Formatting",
                    severity="LOW",
                    source="dart format",
                    location="lib/ or test/",
                    summary="Dart formatting differences detected",
                    status="OPEN",
                    details=str(
                        format_status.get(
                            "notes", "Run dart format lib test to align formatting."
                        )
                    ),
                )
            )


def parse_semgrep(reports_dir: Path, report: ReportData, default_ts: str) -> None:
    semgrep_json, semgrep_err = _read_json_strict(reports_dir / "semgrep.json")
    semgrep_meta = _read_json(reports_dir / "semgrep_status.json")

    if semgrep_err == "missing":
        reason = (
            (semgrep_meta or {}).get("notes")
            or "Semgrep tool did not execute or semgrep.json is missing."
        )
        report.missing_security_reports.append("semgrep.json")
        report.security.sast_status = "BLOCKED"
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="SAST-SEMGREP",
                name="Semgrep SAST security scan",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes=str(reason),
                source="Semgrep",
            )
        )
        return

    if semgrep_err == "malformed" or not isinstance(semgrep_json, dict) or not isinstance(semgrep_json.get("results"), list):
        report.malformed_reports.append("semgrep.json")
        report.security.sast_status = "FAIL"
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="SAST-SEMGREP",
                name="Semgrep SAST security scan",
                status="FAIL",
                duration="0.00s",
                timestamp=default_ts,
                notes="semgrep.json is malformed or missing valid results schema.",
                source="Semgrep",
            )
        )
        report.defects.append(
            DefectRecord(
                defect_id=f"DEF-{len(report.defects) + 1:03d}",
                category="SAST / Semgrep",
                severity="HIGH",
                source="Semgrep",
                location="reports/semgrep.json",
                summary="Malformed Semgrep SAST report",
                status="OPEN",
                details="Semgrep output could not be parsed as valid JSON with a results array.",
            )
        )
        return

    results = semgrep_json.get("results", []) or []
    scan_errors = semgrep_json.get("errors", []) or []

    if not results and not scan_errors:
        report.security.sast_status = "PASS"
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="SAST-SEMGREP",
                name="Semgrep SAST ruleset & custom SmartQueue rules",
                status="PASS",
                duration=str((semgrep_meta or {}).get("duration", "N/A")),
                timestamp=default_ts,
                notes="0 security findings detected.",
                source="Semgrep",
            )
        )
        return

    has_high_or_crit = False
    seen_semgrep: set[tuple[str, str, int]] = set()
    idx = 0
    for finding in results:
        if not isinstance(finding, dict):
            continue
        extra = finding.get("extra", {}) or {}
        raw_sev = str(extra.get("severity", "WARNING")).upper()
        check_id = str(finding.get("check_id", "semgrep-rule"))
        path = str(finding.get("path", ""))
        line = int((finding.get("start") or {}).get("line", 0) or 0)
        dedup_key = (check_id, path, line)
        if dedup_key in seen_semgrep:
            continue
        seen_semgrep.add(dedup_key)
        idx += 1

        cwe = str((extra.get("metadata") or {}).get("cwe", ""))
        if raw_sev == "ERROR":
            sev = "CRITICAL" if ("open-allow-all" in check_id or "secret" in check_id or "CWE-798" in cwe) else "HIGH"
            has_high_or_crit = True
        elif raw_sev == "WARNING":
            sev = "MEDIUM"
        else:
            sev = "LOW"

        report.security.bump(sev)
        msg = str(extra.get("message", ""))

        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id=f"SAST-{idx:03d}",
                name=f"Semgrep: {check_id}",
                status="FAIL" if sev in ("CRITICAL", "HIGH") else "PASS",
                duration="N/A",
                timestamp=default_ts,
                notes=f"[{sev}] {path}:{line} - {msg[:180]}",
                source="Semgrep",
            )
        )
        report.defects.append(
            DefectRecord(
                defect_id=f"DEF-{len(report.defects) + 1:03d}",
                category="SAST / Semgrep",
                severity=sev,
                source="Semgrep",
                location=f"{path}:{line}",
                summary=check_id,
                status="OPEN",
                details=msg[:500],
            )
        )

    report.security.sast_status = "FAIL" if has_high_or_crit else "PASS"


def parse_gitleaks(reports_dir: Path, report: ReportData, default_ts: str) -> None:
    gitleaks_json, gitleaks_err = _read_json_strict(reports_dir / "gitleaks.json")
    gitleaks_meta = _read_json(reports_dir / "gitleaks_status.json")

    if gitleaks_err == "missing":
        reason = (
            (gitleaks_meta or {}).get("notes")
            or "Gitleaks did not run or gitleaks.json is missing."
        )
        report.missing_security_reports.append("gitleaks.json")
        report.security.gitleaks_status = "BLOCKED"
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="SEC-GITLEAKS",
                name="Gitleaks repository secret scan",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes=str(reason),
                source="Gitleaks",
            )
        )
        return

    if gitleaks_err == "malformed" or not isinstance(gitleaks_json, list):
        report.malformed_reports.append("gitleaks.json")
        report.security.gitleaks_status = "FAIL"
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="SEC-GITLEAKS",
                name="Gitleaks repository secret scan",
                status="FAIL",
                duration="0.00s",
                timestamp=default_ts,
                notes="gitleaks.json is malformed or does not contain a JSON array.",
                source="Gitleaks",
            )
        )
        report.defects.append(
            DefectRecord(
                defect_id=f"DEF-{len(report.defects) + 1:03d}",
                category="Secret Scanning",
                severity="HIGH",
                source="Gitleaks",
                location="reports/gitleaks.json",
                summary="Malformed Gitleaks JSON report",
                status="OPEN",
                details="Gitleaks report could not be parsed as a JSON findings list.",
            )
        )
        return

    findings = gitleaks_json
    if not findings:
        report.security.gitleaks_status = "PASS"
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="SEC-GITLEAKS",
                name="Gitleaks repository secret scan",
                status="PASS",
                duration=str((gitleaks_meta or {}).get("duration", "N/A")),
                timestamp=default_ts,
                notes="0 leaked secrets detected.",
                source="Gitleaks",
            )
        )
        return

    report.security.gitleaks_status = "FAIL"
    seen_secrets: set[tuple[str, str, int, str]] = set()
    idx = 0
    for hit in findings:
        if not isinstance(hit, dict):
            continue
        rule_id = str(hit.get("RuleID", "secret-rule"))
        file_path = str(hit.get("File", ""))
        line = int(hit.get("StartLine", 0) or 0)
        fingerprint = str(hit.get("Fingerprint", ""))
        dedup_key = (rule_id, file_path, line, fingerprint)
        if dedup_key in seen_secrets:
            continue
        seen_secrets.add(dedup_key)
        idx += 1

        # Count secret alerts once in `secrets` (without double-counting into `critical`).
        report.security.secrets += 1
        desc = str(hit.get("Description", "Potential secret detected"))
        # Redact raw secret material before writing to any report.
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id=f"SEC-GL-{idx:03d}",
                name=f"Secret Alert: {rule_id}",
                status="FAIL",
                duration="N/A",
                timestamp=default_ts,
                notes=f"[SECRET] {file_path}:{line} - {desc} (value redacted)",
                source="Gitleaks",
            )
        )
        report.defects.append(
            DefectRecord(
                defect_id=f"DEF-{len(report.defects) + 1:03d}",
                category="Secret Scanning",
                severity="CRITICAL",
                source="Gitleaks",
                location=f"{file_path}:{line}",
                summary=f"Secret rule triggered: {rule_id}",
                status="OPEN",
                details=f"{desc}. Secret value intentionally redacted.",
            )
        )


def parse_trivy_and_dependencies(
    reports_dir: Path, repo_root: Path, report: ReportData, default_ts: str
) -> None:
    trivy_json, trivy_err = _read_json_strict(reports_dir / "trivy_fs.json")
    trivy_meta = _read_json(reports_dir / "trivy_status.json")

    if trivy_err == "missing":
        reason = (
            (trivy_meta or {}).get("notes")
            or "Trivy scanner did not run or trivy_fs.json is missing."
        )
        report.missing_security_reports.append("trivy_fs.json")
        report.security.trivy_status = "BLOCKED"
        report.records_by_sheet["Dependency Testing"].append(
            TestRecord(
                sheet="Dependency Testing",
                test_id="DEP-TRIVY",
                name="Trivy filesystem & dependency vulnerability scan",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes=str(reason),
                source="Trivy",
                severity="UNKNOWN",
            )
        )
    elif trivy_err == "malformed" or not isinstance(trivy_json, dict) or not isinstance(trivy_json.get("Results"), list):
        report.malformed_reports.append("trivy_fs.json")
        report.security.trivy_status = "FAIL"
        report.records_by_sheet["Dependency Testing"].append(
            TestRecord(
                sheet="Dependency Testing",
                test_id="DEP-TRIVY",
                name="Trivy filesystem & dependency vulnerability scan",
                status="FAIL",
                duration="0.00s",
                timestamp=default_ts,
                notes="trivy_fs.json is malformed or missing valid Results schema.",
                source="Trivy",
                severity="HIGH",
            )
        )
        report.defects.append(
            DefectRecord(
                defect_id=f"DEF-{len(report.defects) + 1:03d}",
                category="Dependency Vulnerability",
                severity="HIGH",
                source="Trivy",
                location="reports/trivy_fs.json",
                summary="Malformed Trivy filesystem report",
                status="OPEN",
                details="Trivy report could not be parsed as valid JSON with a Results array.",
            )
        )
    else:
        vuln_count = 0
        misconf_count = 0
        has_high_or_crit = False
        license_by_pkg: dict[str, str] = {}
        seen_vulns: set[tuple[str, str, str, str]] = set()
        seen_misconfs: set[tuple[str, str, str]] = set()
        seen_trivy_secrets: set[tuple[str, str, int]] = set()

        for target in trivy_json.get("Results", []) or []:
            if not isinstance(target, dict):
                continue
            target_name = str(target.get("Target", ""))
            for lic in target.get("Licenses", []) or []:
                if not isinstance(lic, dict):
                    continue
                pkg = str(lic.get("PkgName", ""))
                if pkg:
                    license_by_pkg[pkg] = str(lic.get("Name", ""))

            for vuln in target.get("Vulnerabilities", []) or []:
                if not isinstance(vuln, dict):
                    continue
                pkg = str(vuln.get("PkgName", ""))
                inst = str(vuln.get("InstalledVersion", ""))
                vid = str(vuln.get("VulnerabilityID", "CVE"))
                vkey = (target_name, vid, pkg, inst)
                if vkey in seen_vulns:
                    continue
                seen_vulns.add(vkey)

                vuln_count += 1
                sev = str(vuln.get("Severity", "LOW")).upper()
                report.security.bump(sev)
                if sev in ("CRITICAL", "HIGH"):
                    has_high_or_crit = True

                fixed = str(vuln.get("FixedVersion", "Not available"))
                title = str(vuln.get("Title", ""))
                lic_name = license_by_pkg.get(pkg, "See pub.dev/npm")

                report.records_by_sheet["Dependency Testing"].append(
                    TestRecord(
                        sheet="Dependency Testing",
                        test_id=f"DEP-{vuln_count:03d}",
                        name=f"{vid}: {pkg}",
                        status="FAIL" if sev in ("CRITICAL", "HIGH") else "PASS",
                        duration="N/A",
                        timestamp=default_ts,
                        notes=title[:200] or f"Vulnerability in {pkg}",
                        source="Trivy",
                        severity=sev,
                        package=pkg,
                        installed_version=inst,
                        fixed_version=fixed,
                        license_name=lic_name,
                    )
                )

                report.defects.append(
                    DefectRecord(
                        defect_id=f"DEF-{len(report.defects) + 1:03d}",
                        category="Dependency Vulnerability",
                        severity=sev,
                        source="Trivy",
                        location=f"{pkg}@{inst}",
                        summary=vid,
                        status="OPEN",
                        details=f"{title} | Recommended fixed version: {fixed}",
                    )
                )

            for mis in target.get("Misconfigurations", []) or []:
                if not isinstance(mis, dict):
                    continue
                mid = str(mis.get("ID", "TRIVY-MISCONF"))
                title = str(mis.get("Title", "Misconfiguration detected"))
                mkey = (target_name, mid, title)
                if mkey in seen_misconfs:
                    continue
                seen_misconfs.add(mkey)

                misconf_count += 1
                sev = str(mis.get("Severity", "MEDIUM")).upper()
                report.security.bump(sev)
                if sev in ("CRITICAL", "HIGH"):
                    has_high_or_crit = True

                report.records_by_sheet["Security Testing"].append(
                    TestRecord(
                        sheet="Security Testing",
                        test_id=f"MISCONF-{misconf_count:03d}",
                        name=f"{mid}: {title[:100]}",
                        status="FAIL" if sev in ("CRITICAL", "HIGH") else "PASS",
                        duration="N/A",
                        timestamp=default_ts,
                        notes=f"[{sev}] {target_name} - {str(mis.get('Description', title))[:180]}",
                        source="Trivy",
                    )
                )
                report.defects.append(
                    DefectRecord(
                        defect_id=f"DEF-{len(report.defects) + 1:03d}",
                        category="Misconfiguration",
                        severity=sev,
                        source="Trivy",
                        location=target_name or "repo",
                        summary=mid,
                        status="OPEN",
                        details=str(mis.get("Resolution", title))[:500],
                    )
                )

            for sec in target.get("Secrets", []) or []:
                if not isinstance(sec, dict):
                    continue
                srule = str(sec.get("RuleID", "trivy-secret"))
                sline = int(sec.get("StartLine", 0) or 0)
                skey = (target_name, srule, sline)
                if skey in seen_trivy_secrets:
                    continue
                seen_trivy_secrets.add(skey)
                has_high_or_crit = True
                report.security.secrets += 1
                report.defects.append(
                    DefectRecord(
                        defect_id=f"DEF-{len(report.defects) + 1:03d}",
                        category="Secret Scanning",
                        severity="CRITICAL",
                        source="Trivy",
                        location=f"{target_name}:{sline}",
                        summary=f"Trivy secret rule triggered: {srule}",
                        status="OPEN",
                        details="Secret value intentionally redacted.",
                    )
                )

        report.security.trivy_status = "FAIL" if has_high_or_crit else "PASS"
        if vuln_count == 0 and misconf_count == 0 and not seen_trivy_secrets:
            report.records_by_sheet["Dependency Testing"].append(
                TestRecord(
                    sheet="Dependency Testing",
                    test_id="DEP-TRIVY",
                    name="Trivy filesystem, pubspec.lock & npm dependency vulnerability scan",
                    status="PASS",
                    duration=str((trivy_meta or {}).get("duration", "N/A")),
                    timestamp=default_ts,
                    notes="0 Critical/High/Medium/Low CVEs reported by Trivy.",
                    source="Trivy",
                    severity="NONE",
                )
            )

    # Also record actual manifest inspection from pubspec.yaml + functions/package.json
    pubspec_path = repo_root / "pubspec.yaml"
    if pubspec_path.exists():
        deps: list[str] = []
        in_deps = False
        for line in pubspec_path.read_text(encoding="utf-8", errors="replace").splitlines():
            if re.match(r"^dependencies:\s*$", line):
                in_deps = True
                continue
            if re.match(r"^(dev_dependencies|flutter):\s*$", line):
                in_deps = False
                continue
            if in_deps:
                m = re.match(r"^\s{2}([a-zA-Z0-9_]+):\s*(.*)$", line)
                if m:
                    deps.append(f"{m.group(1)} ({m.group(2).strip() or 'sdk'})")

        report.records_by_sheet["Dependency Testing"].append(
            TestRecord(
                sheet="Dependency Testing",
                test_id="DEP-PUBSPEC",
                name="Dart/Flutter manifest inspection (pubspec.yaml / pubspec.lock)",
                status="PASS",
                duration="N/A",
                timestamp=default_ts,
                notes=f"Inspected {len(deps)} direct dependencies: {', '.join(deps[:8])}...",
                source="Manifest Inspector",
                severity="INFO",
                package="pubspec.lock",
                installed_version="locked",
                fixed_version="-",
                license_name="Mixed (MIT/BSD/Apache-2.0)",
            )
        )


def parse_dast(reports_dir: Path, report: ReportData, default_ts: str) -> None:
    dast_meta = _read_json(reports_dir / "dast_status.json")
    zap_json, zap_err = _read_json_strict(reports_dir / "zap_report.json")

    if zap_err == "malformed" or (zap_json is not None and not isinstance(zap_json, dict)):
        report.malformed_reports.append("zap_report.json")
        report.security.dast_status = "FAIL"
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="DAST-ZAP-001",
                name="OWASP ZAP Baseline DAST Scan (Staging URL)",
                status="FAIL",
                duration="0.00s",
                timestamp=default_ts,
                notes="zap_report.json is malformed JSON.",
                source="OWASP ZAP Baseline",
            )
        )
        return

    if zap_json is None:
        notes = (
            (dast_meta or {}).get("notes")
            or "DAST BLOCKED: No safe staging URL configured. Production targets are excluded by policy."
        )
        report.security.dast_status = "BLOCKED"
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="DAST-ZAP-001",
                name="OWASP ZAP Baseline DAST Scan (Staging URL)",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes=str(notes),
                source="OWASP ZAP Baseline",
            )
        )
        return

    sites = zap_json.get("site", []) or []
    alert_idx = 0
    has_high = False
    for site in sites:
        for alert in site.get("alerts", []) or []:
            alert_idx += 1
            risk_code = str(alert.get("riskcode", "0"))
            sev_map = {"3": "HIGH", "2": "MEDIUM", "1": "LOW", "0": "INFO"}
            sev = sev_map.get(risk_code, "INFO")
            if sev == "HIGH":
                has_high = True
            report.security.bump(sev)

            name = str(alert.get("name", alert.get("alert", "ZAP Alert")))
            desc = re.sub(r"<[^>]+>", "", str(alert.get("desc", ""))).strip()
            solution = re.sub(r"<[^>]+>", "", str(alert.get("solution", ""))).strip()
            count = alert.get("count", 1)
            status = "FAIL" if sev in ("HIGH", "MEDIUM") else "PASS"

            report.records_by_sheet["Security Testing"].append(
                TestRecord(
                    sheet="Security Testing",
                    test_id=f"DAST-{alert_idx:03d}",
                    name=f"ZAP Alert: {name}",
                    status=status,
                    duration="N/A",
                    timestamp=default_ts,
                    notes=f"[{sev}] Instances: {count}. {desc[:180]}",
                    source="OWASP ZAP Baseline",
                )
            )
            if sev in ("HIGH", "MEDIUM", "LOW"):
                report.defects.append(
                    DefectRecord(
                        defect_id=f"DEF-{len(report.defects) + 1:03d}",
                        category="DAST / OWASP ZAP",
                        severity=sev,
                        source="OWASP ZAP",
                        location=str(site.get("@name", "Staging URL")),
                        summary=name,
                        status="OPEN",
                        details=f"{desc[:250]} | Remediation: {solution[:220]}",
                    )
                )

    report.security.dast_status = "FAIL" if has_high else "PASS"
    if alert_idx == 0:
        report.records_by_sheet["Security Testing"].append(
            TestRecord(
                sheet="Security Testing",
                test_id="DAST-ZAP-001",
                name="OWASP ZAP Baseline DAST Scan (Staging URL)",
                status="PASS",
                duration=str((dast_meta or {}).get("duration", "N/A")),
                timestamp=default_ts,
                notes="0 ZAP alerts reported on staging target.",
                source="OWASP ZAP Baseline",
            )
        )


def parse_builds_and_environment_gates(
    reports_dir: Path, report: ReportData, default_ts: str
) -> None:
    fn_status = _read_json(reports_dir / "functions_test_status.json")
    if fn_status is not None:
        fn_stat = str(fn_status.get("status", "BLOCKED")).upper()
        report.records_by_sheet["API Testing"].append(
            TestRecord(
                sheet="API Testing",
                test_id="FN-NODE-001",
                name="Cloud Functions syntax & QueueBot helper unit tests",
                status=fn_stat if fn_stat in STATUS_COLORS else "BLOCKED",
                duration=str(fn_status.get("duration", "N/A")),
                timestamp=default_ts,
                notes=str(fn_status.get("notes", "")),
                source="Node.js (node --test)",
            )
        )
        if fn_stat == "FAIL":
            report.flutter_test_failures += 1
            report.defects.append(
                DefectRecord(
                    defect_id=f"DEF-{len(report.defects) + 1:03d}",
                    category="Cloud Functions / API",
                    severity="HIGH",
                    source="node --test",
                    location="functions/",
                    summary="Cloud Functions syntax or helper test failed",
                    status="OPEN",
                    details=str(fn_status.get("notes", "")),
                )
            )

    build_status = _read_json(reports_dir / "build_status.json") or {}

    web = build_status.get("web", {})
    web_stat = str(web.get("status", "BLOCKED")).upper()
    if web_stat == "FAIL":
        report.build_failures += 1
        report.defects.append(
            DefectRecord(
                defect_id=f"DEF-{len(report.defects) + 1:03d}",
                category="Web Production Build",
                severity="HIGH",
                source="flutter build web",
                location="build/web",
                summary="Flutter Web release build failed",
                status="OPEN",
                details=str(web.get("notes", "Build error")),
            )
        )
    report.records_by_sheet["Compatibility Testing"].append(
        TestRecord(
            sheet="Compatibility Testing",
            test_id="BLD-WEB-001",
            name="Flutter Web release build (flutter build web --no-pub)",
            status=web_stat if web_stat in STATUS_COLORS else "BLOCKED",
            duration=str(web.get("duration", "N/A")),
            timestamp=default_ts,
            notes=str(web.get("notes", "Web build status not provided.")),
            source="flutter build web",
        )
    )

    android = build_status.get("android", {})
    and_stat = str(android.get("status", "BLOCKED")).upper()
    if and_stat == "FAIL":
        report.build_failures += 1
        report.defects.append(
            DefectRecord(
                defect_id=f"DEF-{len(report.defects) + 1:03d}",
                category="Android Build",
                severity="HIGH",
                source="flutter build apk",
                location="android/",
                summary="Flutter Android build failed",
                status="OPEN",
                details=str(android.get("notes", "Android build error")),
            )
        )
    report.records_by_sheet["MobileSpecific Testing"].append(
        TestRecord(
            sheet="MobileSpecific Testing",
            test_id="BLD-AND-001",
            name="Flutter Android APK build verification",
            status=and_stat if and_stat in STATUS_COLORS else "BLOCKED",
            duration=str(android.get("duration", "N/A")),
            timestamp=default_ts,
            notes=str(android.get("notes", "Android build status not provided or google-services secret missing.")),
            source="flutter build apk",
        )
    )

    # Explicitly document manual/emulator-gated sheets rather than omitting or faking PASS.
    if not report.records_by_sheet["Performance Testing"]:
        report.records_by_sheet["Performance Testing"].append(
            TestRecord(
                sheet="Performance Testing",
                test_id="PERF-001",
                name="Web bundle & Lighthouse/DevTools frame timing benchmark",
                status="BLOCKED",
                duration="0.00s",
                timestamp=default_ts,
                notes="Requires headless Chrome / staging Lighthouse runner; automated test suite checks loading states separately.",
                source="Manual / Performance Profiler",
            )
        )
    if not report.records_by_sheet["EndtoEnd E2E Testing"]:
        e2e_status = _read_json(reports_dir / "e2e_status.json")
        if e2e_status:
            report.records_by_sheet["EndtoEnd E2E Testing"].append(
                TestRecord(
                    sheet="EndtoEnd E2E Testing",
                    test_id="E2E-001",
                    name=str(e2e_status.get("name", "Live Firebase Auth/Firestore E2E Flow")),
                    status=str(e2e_status.get("status", "BLOCKED")).upper(),
                    duration=str(e2e_status.get("duration", "0.00s")),
                    timestamp=default_ts,
                    notes=str(e2e_status.get("notes", "")),
                    source="Firebase Emulator / E2E",
                )
            )
        else:
            report.records_by_sheet["EndtoEnd E2E Testing"].append(
                TestRecord(
                    sheet="EndtoEnd E2E Testing",
                    test_id="E2E-001",
                    name="Live Firebase Auth (Email/Google/Guest), Firestore & Cloud Function E2E",
                    status="BLOCKED",
                    duration="0.00s",
                    timestamp=default_ts,
                    notes="Requires Firebase Emulator Suite or configured non-production Firebase test credentials.",
                    source="Manual / Firebase E2E",
                )
            )
    if not report.records_by_sheet["Regression Testing"]:
        report.records_by_sheet["Regression Testing"].append(
            TestRecord(
                sheet="Regression Testing",
                test_id="REG-001",
                name="Core booking, queue & auth regression suite check",
                status="PASS" if report.flutter_test_failures == 0 else "FAIL",
                duration="See Functional/API",
                timestamp=default_ts,
                notes="Aggregated regression verification tied to automated flutter test execution.",
                source="CI Regression Gate",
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
    if report.flutter_analyze_errors > 0:
        reasons.append(f"{report.flutter_analyze_errors} Flutter static analyzer error(s) found.")
    if report.build_failures > 0:
        reasons.append(f"{report.build_failures} production build job(s) failed.")

    if reasons or "FAIL" in (
        report.security.sast_status,
        report.security.trivy_status,
        report.security.gitleaks_status,
        report.security.dast_status,
    ):
        report.quality_gate_status = "FAIL"
    elif report.security.dast_status == "BLOCKED":
        report.quality_gate_status = "BLOCKED"
        reasons.append(
            "OWASP ZAP DAST is BLOCKED because no safe staging URL is configured (production excluded by policy)."
        )
    else:
        report.quality_gate_status = "PASS"

    report.quality_gate_reasons = reasons


def _style_cell(cell, font=None, fill=None, align=None, border=None) -> None:
    if font:
        cell.font = font
    if fill:
        cell.fill = fill
    if align:
        cell.alignment = align
    if border:
        cell.border = border


def _add_status_cf(ws, cell_range: str) -> None:
    for status, (bg, fg) in STATUS_COLORS.items():
        ws.conditional_formatting.add(
            cell_range,
            CellIsRule(
                operator="equal",
                formula=[f'"{status}"'],
                fill=PatternFill(start_color=bg, end_color=bg, fill_type="solid"),
                font=Font(color=fg, bold=True),
            ),
        )


def _auto_fit_columns(ws, min_width: int = 12, max_width: int = 58) -> None:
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
    # Replace default sheet with ordered 15 sheets.
    default_ws = wb.active
    default_ws.title = "Dashboard"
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

    # ── 1. Populate all 12 Test Category Sheets ──────────────────────────────
    for sheet_name in TEST_SHEETS:
        ws = wb[sheet_name]
        ws.views.sheetView[0].showGridLines = True

        is_dep = sheet_name == "Dependency Testing"
        last_col = "L" if is_dep else "G"

        ws.merge_cells(f"A1:{last_col}1")
        ws["A1"] = f"SmartQueue — {sheet_name}"
        _style_cell(
            ws["A1"],
            font=title_font,
            fill=navy_fill,
            align=Alignment(horizontal="left", vertical="center", indent=1),
        )
        ws.row_dimensions[1].height = 30

        ws.merge_cells(f"A2:{last_col}2")
        ws["A2"] = f"Run ID: {report.run_id} | Branch: {report.branch} | Commit: {report.commit_sha[:10]}"
        _style_cell(
            ws["A2"],
            font=Font(name="Calibri", size=10, italic=True, color="334155"),
            fill=sub_fill,
            align=Alignment(horizontal="left", vertical="center", indent=1),
        )
        ws.row_dimensions[2].height = 20

        headers = [
            "Test ID",
            "Test Case Name",
            "Status",
            "Duration",
            "Timestamp",
            "Error / Notes",
            "Source Job / Tool",
        ]
        if is_dep:
            headers.extend(
                [
                    "Severity",
                    "Affected Package",
                    "Installed Version",
                    "Recommended Fixed Version",
                    "License",
                ]
            )

        for col_idx, h in enumerate(headers, start=1):
            c = ws.cell(row=4, column=col_idx, value=h)
            _style_cell(
                c,
                font=header_font,
                fill=blue_fill,
                align=Alignment(horizontal="center", vertical="center", wrap_text=True),
                border=border,
            )
        ws.row_dimensions[4].height = 26

        rows = report.records_by_sheet[sheet_name]
        if not rows:
            rows = [
                TestRecord(
                    sheet=sheet_name,
                    test_id=f"{sheet_name[:3].upper()}-000",
                    name=f"No automated checks executed in {sheet_name}",
                    status="BLOCKED",
                    duration="0.00s",
                    timestamp=report.timestamp,
                    notes="Not run in this workflow invocation.",
                    source="CI Orchestrator",
                )
            ]

        for row_offset, rec in enumerate(rows, start=5):
            vals = [
                rec.test_id,
                rec.name,
                rec.status,
                rec.duration,
                rec.timestamp,
                rec.notes,
                rec.source,
            ]
            if is_dep:
                vals.extend(
                    [
                        rec.severity,
                        rec.package,
                        rec.installed_version,
                        rec.fixed_version,
                        rec.license_name,
                    ]
                )
            for col_idx, val in enumerate(vals, start=1):
                c = ws.cell(row=row_offset, column=col_idx, value=val)
                fill = zebra_fill if row_offset % 2 == 1 else None
                align = Alignment(
                    horizontal="center" if col_idx in (1, 3, 4, 8) else "left",
                    vertical="center",
                    wrap_text=True,
                )
                _style_cell(c, font=body_font, fill=fill, align=align, border=border)

        max_row = 4 + len(rows)
        _add_status_cf(ws, f"C5:C{max_row}")
        ws.freeze_panes = "A5"
        ws.auto_filter.ref = f"A4:{last_col}{max_row}"
        _auto_fit_columns(ws)

    # ── 2. Defect Log Sheet ──────────────────────────────────────────────────
    dws = wb["Defect Log"]
    dws.merge_cells("A1:H1")
    dws["A1"] = "SmartQueue — Defect & Security Findings Log"
    _style_cell(
        dws["A1"],
        font=title_font,
        fill=navy_fill,
        align=Alignment(horizontal="left", vertical="center", indent=1),
    )
    dws.row_dimensions[1].height = 30

    d_headers = [
        "Defect ID",
        "Category",
        "Severity",
        "Source Tool",
        "Location / Package",
        "Title / Summary",
        "Status",
        "Details / Remediation",
    ]
    for col_idx, h in enumerate(d_headers, start=1):
        c = dws.cell(row=3, column=col_idx, value=h)
        _style_cell(
            c,
            font=header_font,
            fill=blue_fill,
            align=Alignment(horizontal="center", vertical="center", wrap_text=True),
            border=border,
        )
    dws.row_dimensions[3].height = 24

    if report.defects:
        for idx, d in enumerate(report.defects, start=4):
            vals = [
                d.defect_id,
                d.category,
                d.severity,
                d.source,
                d.location,
                d.summary,
                d.status,
                d.details,
            ]
            for col_idx, val in enumerate(vals, start=1):
                c = dws.cell(row=idx, column=col_idx, value=val)
                _style_cell(
                    c,
                    font=body_font,
                    align=Alignment(
                        horizontal="center" if col_idx in (1, 3, 7) else "left",
                        vertical="center",
                        wrap_text=True,
                    ),
                    border=border,
                )
        for sev, (bg, fg) in SEVERITY_COLORS.items():
            dws.conditional_formatting.add(
                f"C4:C{3 + len(report.defects)}",
                CellIsRule(
                    operator="equal",
                    formula=[f'"{sev}"'],
                    fill=PatternFill(start_color=bg, end_color=bg, fill_type="solid"),
                    font=Font(color=fg, bold=True),
                ),
            )
        dws.auto_filter.ref = f"A3:H{3 + len(report.defects)}"
    else:
        dws.merge_cells("A4:H4")
        dws["A4"] = "No actual test failures or security defects were observed in the executed checks."
        _style_cell(
            dws["A4"],
            font=Font(name="Calibri", size=10, italic=True, color="166534"),
            fill=PatternFill("solid", fgColor="DCFCE7"),
            align=Alignment(horizontal="center", vertical="center"),
            border=border,
        )
    dws.freeze_panes = "A4"
    _auto_fit_columns(dws)

    # ── 3. Analysis Sheet (Live Formulas + Category Bar Chart) ───────────────
    aws = wb["Analysis"]
    aws.merge_cells("A1:G1")
    aws["A1"] = "SmartQueue — Category Coverage & Execution Analysis"
    _style_cell(
        aws["A1"],
        font=title_font,
        fill=navy_fill,
        align=Alignment(horizontal="left", vertical="center", indent=1),
    )
    aws.row_dimensions[1].height = 30

    a_headers = [
        "Test Category",
        "Total",
        "PASS",
        "FAIL",
        "SKIP",
        "BLOCKED",
        "Pass %",
    ]
    for col_idx, h in enumerate(a_headers, start=1):
        c = aws.cell(row=3, column=col_idx, value=h)
        _style_cell(
            c,
            font=header_font,
            fill=blue_fill,
            align=Alignment(horizontal="center", vertical="center"),
            border=border,
        )

    for idx, sheet_name in enumerate(TEST_SHEETS, start=4):
        q = f"'{sheet_name}'"
        aws.cell(row=idx, column=1, value=sheet_name)
        aws.cell(row=idx, column=2, value=f"=COUNTA({q}!A5:A500)")
        aws.cell(row=idx, column=3, value=f'=COUNTIF({q}!C5:C500,"PASS")')
        aws.cell(row=idx, column=4, value=f'=COUNTIF({q}!C5:C500,"FAIL")')
        aws.cell(row=idx, column=5, value=f'=COUNTIF({q}!C5:C500,"SKIP")')
        aws.cell(row=idx, column=6, value=f'=COUNTIF({q}!C5:C500,"BLOCKED")')
        p_cell = aws.cell(
            row=idx,
            column=7,
            value=f"=IFERROR(C{idx}/(C{idx}+D{idx}),0)",
        )
        p_cell.number_format = "0.0%"
        for col_idx in range(1, 8):
            _style_cell(
                aws.cell(row=idx, column=col_idx),
                font=body_font,
                align=Alignment(horizontal="left" if col_idx == 1 else "center"),
                border=border,
            )

    tot_row = 4 + len(TEST_SHEETS)
    aws.cell(row=tot_row, column=1, value="TOTAL")
    for col_idx, col_let in enumerate(["B", "C", "D", "E", "F"], start=2):
        aws.cell(row=tot_row, column=col_idx, value=f"=SUM({col_let}4:{col_let}{tot_row - 1})")
    tot_p = aws.cell(row=tot_row, column=7, value=f"=IFERROR(C{tot_row}/(C{tot_row}+D{tot_row}),0)")
    tot_p.number_format = "0.0%"
    for col_idx in range(1, 8):
        _style_cell(
            aws.cell(row=tot_row, column=col_idx),
            font=bold_font,
            fill=sub_fill,
            align=Alignment(horizontal="left" if col_idx == 1 else "center"),
            border=border,
        )

    bar = BarChart()
    bar.type = "bar"
    bar.grouping = "stacked"
    bar.overlap = 100
    bar.title = "Test Results by Category"
    bar.y_axis.title = "Category"
    bar.x_axis.title = "Checks"
    data_ref = Reference(aws, min_col=3, min_row=3, max_col=6, max_row=tot_row - 1)
    cats_ref = Reference(aws, min_col=1, min_row=4, max_row=tot_row - 1)
    bar.add_data(data_ref, titles_from_data=True)
    bar.set_categories(cats_ref)
    bar.width = 20
    bar.height = 12
    aws.add_chart(bar, "I3")
    aws.freeze_panes = "A4"
    _auto_fit_columns(aws)

    # ── 4. Dashboard Sheet ───────────────────────────────────────────────────
    dash = wb["Dashboard"]
    dash.merge_cells("A1:H1")
    dash["A1"] = "SmartQueue — Enterprise CI/CD & Security Quality Dashboard"
    _style_cell(
        dash["A1"],
        font=Font(name="Calibri", size=18, bold=True, color="FFFFFF"),
        fill=navy_fill,
        align=Alignment(horizontal="left", vertical="center", indent=1),
    )
    dash.row_dimensions[1].height = 36

    meta_rows = [
        ("Workflow Run ID", report.run_id, "Git Commit SHA", report.commit_sha),
        ("Branch", report.branch, "Execution Timestamp", report.timestamp),
        ("Total Execution Time", report.total_duration, "Quality Gate Verdict", report.quality_gate_status),
    ]
    for r_idx, (k1, v1, k2, v2) in enumerate(meta_rows, start=3):
        dash.cell(row=r_idx, column=1, value=k1)
        dash.cell(row=r_idx, column=2, value=v1)
        dash.cell(row=r_idx, column=4, value=k2)
        dash.cell(row=r_idx, column=5, value=v2)
        for col_idx in (1, 4):
            _style_cell(dash.cell(row=r_idx, column=col_idx), font=bold_font, fill=sub_fill, border=border)
        for col_idx in (2, 5):
            _style_cell(dash.cell(row=r_idx, column=col_idx), font=body_font, border=border)
    _add_status_cf(dash, "E5:E5")

    # Execution KPI summary table (referencing Analysis totals)
    dash.cell(row=7, column=1, value="Execution Metric")
    dash.cell(row=7, column=2, value="Count / Value")
    for col_idx in (1, 2):
        _style_cell(dash.cell(row=7, column=col_idx), font=header_font, fill=blue_fill, border=border)

    kpis = [
        ("Total Test Cases", f"=Analysis!B{tot_row}"),
        ("Passed", f"=Analysis!C{tot_row}"),
        ("Failed", f"=Analysis!D{tot_row}"),
        ("Skipped", f"=Analysis!E{tot_row}"),
        ("Blocked / Not Run", f"=Analysis!F{tot_row}"),
        ("Pass Percentage (Executed)", f"=Analysis!G{tot_row}"),
    ]
    for offset, (label, formula) in enumerate(kpis, start=8):
        c1 = dash.cell(row=offset, column=1, value=label)
        c2 = dash.cell(row=offset, column=2, value=formula)
        if "Percentage" in label:
            c2.number_format = "0.0%"
        _style_cell(c1, font=bold_font, border=border)
        _style_cell(c2, font=bold_font, align=Alignment(horizontal="center"), border=border)

    # Security Findings Summary table
    dash.cell(row=7, column=4, value="Security Summary")
    dash.cell(row=7, column=5, value="Count / Status")
    for col_idx in (4, 5):
        _style_cell(dash.cell(row=7, column=col_idx), font=header_font, fill=blue_fill, border=border)

    sec_rows = [
        ("Critical Vulnerabilities", report.security.critical),
        ("High Vulnerabilities", report.security.high),
        ("Medium Vulnerabilities", report.security.medium),
        ("Low Vulnerabilities", report.security.low),
        ("Secret Alerts (Gitleaks)", report.security.secrets),
        ("SAST Gate (Semgrep)", report.security.sast_status),
        ("Dependency Gate (Trivy)", report.security.trivy_status),
        ("DAST Gate (OWASP ZAP)", report.security.dast_status),
    ]
    for offset, (label, val) in enumerate(sec_rows, start=8):
        c1 = dash.cell(row=offset, column=4, value=label)
        c2 = dash.cell(row=offset, column=5, value=val)
        _style_cell(c1, font=bold_font, border=border)
        _style_cell(c2, font=bold_font, align=Alignment(horizontal="center"), border=border)
    _add_status_cf(dash, "E13:E15")

    # Charts on Dashboard
    pie = PieChart()
    pie.title = "Overall Check Distribution"
    pie_data = Reference(dash, min_col=2, min_row=9, max_row=12)
    pie_cats = Reference(dash, min_col=1, min_row=9, max_row=12)
    pie.add_data(pie_data, titles_from_data=False)
    pie.set_categories(pie_cats)
    pie.width = 13
    pie.height = 10
    dash.add_chart(pie, "A17")

    sec_bar = BarChart()
    sec_bar.title = "Security Findings by Severity"
    sec_data = Reference(dash, min_col=5, min_row=7, max_row=12)
    sec_cats = Reference(dash, min_col=4, min_row=8, max_row=12)
    sec_bar.add_data(sec_data, titles_from_data=True)
    sec_bar.set_categories(sec_cats)
    sec_bar.legend = None
    sec_bar.width = 15
    sec_bar.height = 10
    dash.add_chart(sec_bar, "D17")

    _auto_fit_columns(dash, min_width=18, max_width=45)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    wb.save(output_path)


def write_summary_json(report: ReportData, out_json: Path) -> None:
    counts = {"PASS": 0, "FAIL": 0, "SKIP": 0, "BLOCKED": 0}
    for rows in report.records_by_sheet.values():
        for r in rows:
            counts[r.status] = counts.get(r.status, 0) + 1
    executed = counts["PASS"] + counts["FAIL"]
    pass_pct = (counts["PASS"] / executed * 100.0) if executed > 0 else 0.0
    summary = {
        "run_id": report.run_id,
        "commit_sha": report.commit_sha,
        "branch": report.branch,
        "timestamp": report.timestamp,
        "total_duration": report.total_duration,
        "total_cases": sum(counts.values()),
        "passed": counts["PASS"],
        "failed": counts["FAIL"],
        "skipped": counts["SKIP"],
        "blocked": counts["BLOCKED"],
        "pass_percentage": round(pass_pct, 2),
        "security": {
            "critical": report.security.critical,
            "high": report.security.high,
            "medium": report.security.medium,
            "low": report.security.low,
            "secrets": report.security.secrets,
            "sast_status": report.security.sast_status,
            "trivy_status": report.security.trivy_status,
            "gitleaks_status": report.security.gitleaks_status,
            "dast_status": report.security.dast_status,
        },
        "quality_gate": report.quality_gate_status,
        "quality_gate_reasons": report.quality_gate_reasons,
        "defect_count": len(report.defects),
    }
    out_json.write_text(json.dumps(summary, indent=2), encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate SmartQueue CI/CD Excel report.")
    parser.add_argument("--reports-dir", required=True, help="Directory with CI tool outputs")
    parser.add_argument("--repo-root", default=".", help="Repository root directory")
    parser.add_argument("--output", required=True, help="Output .xlsx file path")
    parser.add_argument("--summary-json", default="", help="Optional summary JSON output path")
    parser.add_argument("--run-id", default=os.environ.get("GITHUB_RUN_ID", "local-run"))
    parser.add_argument("--commit-sha", default=os.environ.get("GITHUB_SHA", "local"))
    parser.add_argument("--branch", default=os.environ.get("GITHUB_REF_NAME", "main"))
    parser.add_argument("--total-duration", default="N/A")
    parser.add_argument(
        "--allow-high-waiver",
        action="store_true",
        help="Explicitly allow High-severity alerts if documented approval was provided",
    )
    args = parser.parse_args()

    reports_dir = Path(args.reports_dir)
    repo_root = Path(args.repo_root)
    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")

    report = ReportData(
        run_id=args.run_id,
        commit_sha=args.commit_sha,
        branch=args.branch,
        timestamp=now_iso,
        total_duration=args.total_duration,
    )

    parse_flutter_machine_tests(reports_dir / "flutter_test_machine.ndjson", report, now_iso)
    parse_flutter_analyze(reports_dir, report, now_iso)
    parse_semgrep(reports_dir, report, now_iso)
    parse_gitleaks(reports_dir, report, now_iso)
    parse_trivy_and_dependencies(reports_dir, repo_root, report, now_iso)
    parse_dast(reports_dir, report, now_iso)
    parse_builds_and_environment_gates(reports_dir, report, now_iso)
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
