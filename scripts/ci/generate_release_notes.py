#!/usr/bin/env python3
"""Generate, update, and verify release notes for SmartQueue GitHub Releases.

Automatically embeds canonical SmartQueue links (Live Web App, Android APK
download URL, GitHub repository, downloadable Excel test report, and Android
installation instructions) together with real git version changes and CI test
results from summary.json so maintainers never paste links manually. Also
supports idempotently updating existing GitHub Release descriptions without
duplicating links or stripping changelog/test history.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Any

LIVE_WEB_URL = "https://smart-queue-64d5f.web.app"
REPO_URL = "https://github.com/shashankbheemavarapu/Smart-Queue"
APK_FILENAME = "SmartQueue.apk"
WEB_BUNDLE_FILENAME = "SmartQueue-web.zip"
TEST_REPORT_FILENAME = "SmartQueue_Test_Report.xlsx"
LATEST_APK_URL = f"{REPO_URL}/releases/latest/download/{APK_FILENAME}"

LINKS_START_MARKER = "<!-- smartqueue-release-links:start -->"
LINKS_END_MARKER = "<!-- smartqueue-release-links:end -->"


def _read_json(path: Path | None) -> dict[str, Any]:
    if path is None or not path.exists():
        return {}
    return json.loads(path.read_text(encoding="utf-8-sig"))


def _read_lines(path: Path | None) -> list[str]:
    if path is None or not path.exists():
        return []
    return [ln.strip() for ln in path.read_text(encoding="utf-8-sig", errors="replace").splitlines() if ln.strip()]


def format_version_label(tag_name: str) -> str:
    clean = tag_name.strip()
    if clean.startswith(("v", "V")) and len(clean) > 1 and clean[1].isdigit():
        return clean[1:]
    return clean or "1.0.0"


def build_featured_links_block(
    *,
    tag_name: str,
    live_web_status: str = "",
    repo_url: str = REPO_URL,
    live_web_url: str = LIVE_WEB_URL,
) -> str:
    """Build the prominent top SmartQueue links banner wrapped in markers."""
    repo = repo_url.rstrip("/")
    web_url = live_web_url.rstrip("/")
    latest_apk_url = f"{repo}/releases/latest/download/{APK_FILENAME}"
    tag_apk_url = f"{repo}/releases/download/{tag_name}/{APK_FILENAME}"
    tag_report_url = f"{repo}/releases/download/{tag_name}/{TEST_REPORT_FILENAME}"
    version_label = format_version_label(tag_name)
    web_check_suffix = f" *({live_web_status.strip()})*" if live_web_status.strip() else ""

    lines: list[str] = [
        LINKS_START_MARKER,
        f"# SmartQueue — Version {version_label}",
        "",
    ]
    if "-" in tag_name:
        lines.extend(
            [
                f"> **Pre-release `{tag_name}`:** Download assets below or at `releases/download/{tag_name}/`; `releases/latest` tracks the newest stable release.",
                "",
            ]
        )

    lines.extend(
        [
            "🚀 **Try SmartQueue Live**",
            "",
            f"[OPEN SMARTQUEUE APPLICATION]({web_url})",
            "",
            "📱 **Download Android App**",
            "",
            f"[DOWNLOAD SMARTQUEUE APK]({latest_apk_url})",
            "",
            "📊 **Download Test Report**",
            "",
            f"Download [{TEST_REPORT_FILENAME}]({tag_report_url}) from the release assets.",
            "",
            "💻 **Source Code**",
            "",
            f"[{repo}]({repo})",
            "",
            "---",
            "",
            "**LIVE APPLICATION**",
            f"[{web_url}]({web_url}){web_check_suffix}",
            "",
            "**ANDROID APK DOWNLOAD**",
            f"[{latest_apk_url}]({latest_apk_url}) *(this tag: [`{APK_FILENAME}`]({tag_apk_url}))*",
            "",
            "**PROJECT SOURCE**",
            f"[{repo}]({repo})",
            "",
            "**TEST REPORT**",
            f"`{TEST_REPORT_FILENAME}` attached to the release ([direct link]({tag_report_url})).",
            LINKS_END_MARKER,
        ]
    )
    return "\n".join(lines)


def build_release_notes(
    *,
    tag_name: str,
    summary: dict[str, Any],
    commits: list[str],
    previous_tag: str = "",
    diffstat: str = "",
    build_status: dict[str, Any] | None = None,
    live_web_status: str = "",
    repo_url: str = REPO_URL,
    live_web_url: str = LIVE_WEB_URL,
) -> str:
    repo = repo_url.rstrip("/")
    sec = summary.get("security") or {}
    suite_statuses = summary.get("suite_statuses") or {}
    build_meta = build_status or {}
    and_meta = build_meta.get("android") or {}
    web_meta = build_meta.get("web") or {}

    executed = summary.get("total_executed_tests", 0)
    passed = summary.get("passed", 0)
    failed = summary.get("failed", 0)
    skipped = summary.get("skipped", 0)
    blocked = summary.get("blocked", 0)
    pass_pct = summary.get("pass_percentage", "N/A")
    pass_rate_str = f"{pass_pct}%" if isinstance(pass_pct, (int, float)) else str(pass_pct)
    and_status = summary.get("android_build_status", "UNKNOWN")
    web_status = summary.get("web_build_status", "UNKNOWN")
    gate_verdict = summary.get("quality_gate", "UNKNOWN")
    run_url = summary.get("workflow_run_url") or f"{repo}/actions"
    commit_sha = str(summary.get("commit_sha") or "")[:12]

    apk_notes = str(and_meta.get("notes") or "Android ARM64 Release APK").strip()
    web_notes = str(web_meta.get("notes") or "Production Flutter Web release bundle").strip()
    latest_apk_url = f"{repo}/releases/latest/download/{APK_FILENAME}"

    lines: list[str] = [
        build_featured_links_block(
            tag_name=tag_name,
            live_web_status=live_web_status,
            repo_url=repo,
            live_web_url=live_web_url,
        ),
        "",
        "## Release Assets Included",
        "",
        "| Asset Filename | Description | Details |",
        "|---|---|---|",
        f"| `{APK_FILENAME}` | Android ARM64 Release APK | {apk_notes} |",
        f"| `{WEB_BUNDLE_FILENAME}` | Production Flutter Web Release Bundle | {web_notes} |",
        f"| `{TEST_REPORT_FILENAME}` | Consolidated 10-Sheet Verification Report | Excel workbook with KPIs, suite sheets, security & defects |",
        "| `SMARTQUEUE_FINAL_SUBMISSION_AUDIT.md` | Full Product Readiness & Security Audit | Included when present in repository |",
        "| `SMARTQUEUE_GITHUB_RELEASE_REPORT.md` | CI/CD & Release Automation Report | Included when present in repository |",
        "",
        "## Android Installation Instructions",
        "",
        f"1. Download **`{APK_FILENAME}`** from {latest_apk_url} (or directly from **Assets** below).",
        f"2. Open **`{APK_FILENAME}`** on your Android device (Android 8.0+ / ARM64).",
        "3. If Android prompts that installation from this source is blocked, tap **Settings** and enable **Allow from this source** for your browser or file manager.",
        "4. Tap **Install** and launch **SmartQueue**.",
        "5. Grant **Location** access (for nearby OpenStreetMap hospitals, temples, restaurants, government offices, and bus pass centers) and **Notifications** access (Android 13+, for live queue turn alerts).",
        "",
        "## Automated Test & Quality Gate Results",
        "",
        f"- **Quality Gate Verdict:** `{gate_verdict}`" + (f" (Commit `{commit_sha}`)" if commit_sha else ""),
        f"- **Executed Tests:** `{executed}` (`PASS`: `{passed}`, `FAIL`: `{failed}`, `SKIPPED`: `{skipped}`, `BLOCKED / Unconfigured`: `{blocked}`, `Pass Rate`: `{pass_rate_str}`)",
        f"- **Builds:** Android ARM64 (`{APK_FILENAME}`) = `{and_status}` | Production Web = `{web_status}`",
        (
            f"- **Security Scans:** `SAST={sec.get('sast_status', 'UNKNOWN')}`, "
            f"`Gitleaks={sec.get('gitleaks_status', 'UNKNOWN')}`, "
            f"`Trivy={sec.get('trivy_status', 'UNKNOWN')}`, "
            f"`DAST={sec.get('dast_status', 'UNKNOWN')}` "
            f"(`critical={sec.get('critical', 0)}`, `high={sec.get('high', 0)}`, `secrets={sec.get('secrets', 0)}`)"
        ),
        f"- **Release Workflow Run:** {run_url}",
        "",
    ]

    if suite_statuses:
        lines.extend(
            [
                "| Suite / Verification Check | Status | Duration | Notes |",
                "|---|---|---|---|",
            ]
        )
        for suite_name, meta in suite_statuses.items():
            if not isinstance(meta, dict):
                continue
            s_stat = str(meta.get("status", "UNKNOWN"))
            s_dur = str(meta.get("duration", "N/A"))
            s_notes = str(meta.get("notes", "")).replace("|", "\\|").replace("\n", " ")[:140]
            lines.append(f"| {suite_name} | `{s_stat}` | `{s_dur}` | {s_notes} |")
        lines.append("")

    compare_label = f"`{previous_tag}..{tag_name}`" if previous_tag else f"Commits included in `{tag_name}`"
    lines.extend(
        [
            f"## Version Changes ({compare_label})",
            "",
        ]
    )
    if diffstat.strip():
        lines.extend([f"*{diffstat.strip()}*", ""])
    if commits:
        lines.extend(commits)
    else:
        lines.append("- Initial official verified SmartQueue release.")
    lines.append("")

    return "\n".join(lines)


def upsert_release_links(
    *,
    tag_name: str,
    existing_body: str,
    live_web_status: str = "",
    repo_url: str = REPO_URL,
    live_web_url: str = LIVE_WEB_URL,
) -> str:
    """Insert or replace the featured live-links block inside an existing release description."""
    banner = build_featured_links_block(
        tag_name=tag_name,
        live_web_status=live_web_status,
        repo_url=repo_url,
        live_web_url=live_web_url,
    )
    cleaned = existing_body.replace("\r\n", "\n").strip()

    marker_pattern = re.compile(
        rf"{re.escape(LINKS_START_MARKER)}.*?{re.escape(LINKS_END_MARKER)}\s*",
        flags=re.DOTALL,
    )
    if marker_pattern.search(cleaned):
        updated = marker_pattern.sub(f"{banner}\n\n", cleaned, count=1).strip()
        return updated + "\n"

    # Strip an older un-fenced `# SmartQueue ...` links header if present while preserving About/Tests/Changes.
    legacy_header_pattern = re.compile(
        r"^#\s+(?:🚀\s*)?SmartQueue[^\n]*\n+(?:>[^\n]*\n+)?##\s+(?:Official Links & Downloads|🌐\s*Live Application)\n+.*?(?=\n##\s+(?!🌐\s*Live Application|📱\s*Android Application|💻\s*Source Code|📊\s*Test Reports)|\Z)",
        flags=re.DOTALL,
    )
    cleaned = legacy_header_pattern.sub("", cleaned, count=1).lstrip()

    if not cleaned:
        return banner + "\n"
    return f"{banner}\n\n{cleaned}\n"


def verify_release_markdown(
    *,
    notes_path: Path,
    repo_url: str = REPO_URL,
    live_web_url: str = LIVE_WEB_URL,
    require_install_instructions: bool = True,
) -> list[str]:
    """Validate release description Markdown contains distinct clickable URLs and sections."""
    errors: list[str] = []
    if not notes_path.exists():
        return [f"Release notes file missing: {notes_path}"]

    body = notes_path.read_text(encoding="utf-8", errors="replace")
    web_url = live_web_url.rstrip("/")
    repo = repo_url.rstrip("/")
    expected_latest_apk_url = f"{repo}/releases/latest/download/{APK_FILENAME}"

    required_tokens = [
        (f"[OPEN SMARTQUEUE APPLICATION]({web_url})", "Clickable Live Application Markdown link"),
        (f"[DOWNLOAD SMARTQUEUE APK]({expected_latest_apk_url})", "Clickable Android APK Markdown link"),
        ("**LIVE APPLICATION**", "LIVE APPLICATION heading"),
        ("**ANDROID APK DOWNLOAD**", "ANDROID APK DOWNLOAD heading"),
        ("**PROJECT SOURCE**", "PROJECT SOURCE heading"),
        ("**TEST REPORT**", "TEST REPORT heading"),
        (web_url, "Live Web App URL"),
        (expected_latest_apk_url, "Latest Android APK download URL"),
        (repo, "GitHub Repository URL"),
        (TEST_REPORT_FILENAME, "Downloadable SmartQueue_Test_Report.xlsx reference"),
    ]
    if require_install_instructions:
        required_tokens.append(("Android Installation Instructions", "Android installation instructions section"))

    for token, label in required_tokens:
        if token not in body:
            errors.append(f"Release notes missing {label}: '{token}'")

    if body.count(LINKS_START_MARKER) != 1 or body.count(LINKS_END_MARKER) != 1:
        errors.append("Release notes must contain exactly one featured links marker block.")

    if f"[OPEN SMARTQUEUE APPLICATION]({repo})" in body or f"[OPEN SMARTQUEUE APPLICATION]({expected_latest_apk_url})" in body:
        errors.append("Live application link was mistakenly replaced with repository or APK URL.")

    return errors


def verify_release_package(
    *,
    notes_path: Path,
    apk_path: Path,
    report_path: Path,
    repo_url: str = REPO_URL,
    live_web_url: str = LIVE_WEB_URL,
) -> list[str]:
    """Validate release assets, exact APK filename/URL alignment, and required sections."""
    errors = verify_release_markdown(
        notes_path=notes_path,
        repo_url=repo_url,
        live_web_url=live_web_url,
        require_install_instructions=True,
    )

    if not apk_path.exists():
        errors.append(f"APK file does not exist: {apk_path}")
    else:
        if apk_path.name != APK_FILENAME:
            errors.append(f"APK filename mismatch: expected '{APK_FILENAME}', found '{apk_path.name}'")
        if apk_path.stat().st_size <= 0:
            errors.append(f"APK file is empty (0 bytes): {apk_path}")

    if not report_path.exists():
        errors.append(f"Test report Excel file does not exist: {report_path}")
    else:
        if report_path.name != TEST_REPORT_FILENAME:
            errors.append(
                f"Test report filename mismatch: expected '{TEST_REPORT_FILENAME}', found '{report_path.name}'"
            )
        if report_path.stat().st_size <= 0:
            errors.append(f"Test report Excel file is empty (0 bytes): {report_path}")

    expected_latest_apk_url = f"{repo_url.rstrip('/')}/releases/latest/download/{APK_FILENAME}"
    if apk_path.exists() and not expected_latest_apk_url.endswith(f"/{apk_path.name}"):
        errors.append(
            f"Download URL filename does not match attached APK filename: '{expected_latest_apk_url}' vs '{apk_path.name}'"
        )

    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate, update, and verify SmartQueue release notes.")
    parser.add_argument("--tag", default="v1.0.0", help="Release tag name (e.g. v1.0.0)")
    parser.add_argument("--summary-json", default="", help="Path to summary.json from generate_test_report.py")
    parser.add_argument("--commits-file", default="", help="Path to newline-separated git log commits")
    parser.add_argument("--previous-tag", default="", help="Previous semantic version tag if present")
    parser.add_argument("--diffstat-file", default="", help="Optional path to git diff --shortstat text")
    parser.add_argument("--build-status-json", default="", help="Optional path to build_status.json")
    parser.add_argument("--live-web-status", default="", help="Optional verified HTTP status string for Live Web App")
    parser.add_argument("--output", default="release_pkg/release_notes.md", help="Output markdown path")
    parser.add_argument(
        "--update-existing",
        action="store_true",
        help="Update an existing release body in-place using --existing-body-file",
    )
    parser.add_argument("--existing-body-file", default="", help="Path to existing GitHub release markdown body")
    parser.add_argument("--verify-notes", default="", help="Verify generated release notes & attachments")
    parser.add_argument("--verify-notes-only", default="", help="Verify release notes Markdown without local binary files")
    parser.add_argument("--apk-path", default="", help="Attached APK path for --verify-notes")
    parser.add_argument("--report-path", default="", help="Attached Excel report path for --verify-notes")
    args = parser.parse_args()

    if args.verify_notes_only:
        errs = verify_release_markdown(
            notes_path=Path(args.verify_notes_only),
            require_install_instructions=False,
        )
        if errs:
            for err in errs:
                print(f"VERIFY FAIL: {err}", file=sys.stderr)
            return 1
        print(f"Verified updated release description ({args.verify_notes_only}) -> {LIVE_WEB_URL}")
        return 0

    if args.verify_notes:
        if not args.apk_path or not args.report_path:
            print("ERROR: --apk-path and --report-path are required with --verify-notes", file=sys.stderr)
            return 2
        errs = verify_release_package(
            notes_path=Path(args.verify_notes),
            apk_path=Path(args.apk_path),
            report_path=Path(args.report_path),
        )
        if errs:
            for err in errs:
                print(f"VERIFY FAIL: {err}", file=sys.stderr)
            return 1
        print(
            f"Verified release notes ({args.verify_notes}), APK ({args.apk_path} -> {LATEST_APK_URL}), "
            f"and test report ({args.report_path})."
        )
        return 0

    out_path = Path(args.output)
    out_path.parent.mkdir(parents=True, exist_ok=True)

    if args.update_existing:
        existing_path = Path(args.existing_body_file) if args.existing_body_file else None
        existing_text = existing_path.read_text(encoding="utf-8-sig", errors="replace") if (existing_path and existing_path.exists()) else ""
        updated = upsert_release_links(
            tag_name=args.tag,
            existing_body=existing_text,
            live_web_status=args.live_web_status,
        )
        out_path.write_text(updated, encoding="utf-8")
        print(f"Updated existing release description safely: {out_path}")
        return 0

    summary = _read_json(Path(args.summary_json)) if args.summary_json else {}
    build_status = _read_json(Path(args.build_status_json)) if args.build_status_json else {}
    commits = _read_lines(Path(args.commits_file)) if args.commits_file else []
    diffstat_lines = _read_lines(Path(args.diffstat_file)) if args.diffstat_file else []
    diffstat = diffstat_lines[0] if diffstat_lines else ""

    markdown = build_release_notes(
        tag_name=args.tag,
        summary=summary,
        commits=commits,
        previous_tag=args.previous_tag,
        diffstat=diffstat,
        build_status=build_status,
        live_web_status=args.live_web_status,
    )
    out_path.write_text(markdown, encoding="utf-8")
    print(f"Generated release notes: {out_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
