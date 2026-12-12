#!/usr/bin/env node
/**
 * Runs Firebase Cloud Functions unit tests (`functions/test_functions.js`)
 * and emits machine-readable JSON reports for SmartQueue_Test_Report.xlsx.
 */
const fs = require("node:fs");
const path = require("node:path");
const { run } = require("node:test");

function parseArgs(argv) {
  const args = {
    syntaxStatus: 0,
    reportOut: "reports/functions_test_report.json",
    statusOut: "reports/functions_test_status.json",
  };
  for (let i = 2; i < argv.length; i += 1) {
    if (argv[i] === "--syntax-status" && argv[i + 1]) {
      args.syntaxStatus = Number(argv[++i]) || 0;
    } else if (argv[i] === "--report-out" && argv[i + 1]) {
      args.reportOut = argv[++i];
    } else if (argv[i] === "--status-out" && argv[i + 1]) {
      args.statusOut = argv[++i];
    }
  }
  return args;
}

async function main() {
  const { syntaxStatus, reportOut, statusOut } = parseArgs(process.argv);
  const startedAt = Date.now();
  const cases = [];

  cases.push({
    id: "FN-SYNTAX-001",
    name: "Cloud Functions JS syntax check (`node --check functions/*.js`)",
    status: syntaxStatus === 0 ? "PASS" : "FAIL",
    duration_ms: 1,
    timestamp: new Date().toISOString(),
    notes:
      syntaxStatus === 0
        ? "All Cloud Functions CommonJS files passed node --check."
        : `node --check exited with code ${syntaxStatus}.`,
    source: "node --check",
  });

  const testFile = path.resolve("functions/test_functions.js");
  if (!fs.existsSync(testFile)) {
    cases.push({
      id: "FN-TEST-000",
      name: "Cloud Functions unit test suite (functions/test_functions.js)",
      status: "BLOCKED",
      duration_ms: 0,
      timestamp: new Date().toISOString(),
      notes: "functions/test_functions.js not found.",
      source: "node:test",
    });
  } else {
    const stream = run({ files: [testFile] });
    for await (const event of stream) {
      if (event.type === "test:pass" || event.type === "test:fail") {
        const d = event.data || {};
        if (d.name && d.name.endsWith("test_functions.js") && d.nesting === 0) {
          continue;
        }
        const skipped = Boolean(d.skip);
        const passed = event.type === "test:pass";
        const status = skipped ? "SKIPPED" : passed ? "PASS" : "FAIL";
        const errMsg =
          !passed && d.details && d.details.error
            ? String(d.details.error.message || d.details.error)
            : "";
        cases.push({
          id: `FN-TEST-${cases.length + 1}`,
          name: String(d.name || "Unnamed Cloud Function test"),
          status,
          duration_ms: Number((d.details && d.details.duration_ms) || 0),
          timestamp: new Date().toISOString(),
          notes: skipped
            ? `Skipped: ${d.skip}`
            : passed
              ? "Cloud Function helper unit test passed."
              : errMsg.slice(0, 400),
          source: "node --test functions/test_functions.js",
        });
      }
    }
  }

  const totalDurationSec = ((Date.now() - startedAt) / 1000).toFixed(2);
  const failed = cases.filter((c) => c.status === "FAIL").length;
  const blocked = cases.filter((c) => c.status === "BLOCKED").length;
  const overallStatus = failed > 0 ? "FAIL" : blocked > 0 ? "BLOCKED" : "PASS";

  fs.mkdirSync(path.dirname(reportOut), { recursive: true });
  fs.mkdirSync(path.dirname(statusOut), { recursive: true });

  fs.writeFileSync(
    reportOut,
    JSON.stringify(
      {
        status: overallStatus,
        duration: `${totalDurationSec}s`,
        timestamp: new Date().toISOString(),
        total: cases.length,
        passed: cases.filter((c) => c.status === "PASS").length,
        failed,
        skipped: cases.filter((c) => c.status === "SKIPPED").length,
        blocked,
        cases,
      },
      null,
      2
    ),
    "utf8"
  );

  fs.writeFileSync(
    statusOut,
    JSON.stringify(
      {
        status: overallStatus,
        duration: `${totalDurationSec}s`,
        notes: `Node.js checks=${cases.length}, passed=${cases.filter((c) => c.status === "PASS").length}, failed=${failed}, skipped=${cases.filter((c) => c.status === "SKIPPED").length}, blocked=${blocked}.`,
      },
      null,
      2
    ),
    "utf8"
  );

  for (const c of cases) {
    console.log(`[${c.status}] ${c.name} (${c.duration_ms.toFixed(2)}ms)`);
  }
  if (failed > 0) {
    process.exitCode = 1;
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
