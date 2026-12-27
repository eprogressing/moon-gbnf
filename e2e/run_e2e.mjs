#!/usr/bin/env node
// Copyright 2026 eprogressing
//
// Original JavaScript E2E CLI entrypoint in this file is licensed under the
// Apache License, Version 2.0 (see LICENSE and NOTICE).

import { parseArgs } from "node:util";
import {
  VALID_FEATURES,
  VALID_TARGETS,
  loadManifests,
  filterCases,
  summarizeInventory,
  executeCases,
} from "./lib/runner.mjs";

function printHelp() {
  console.log(`Usage: node e2e/run_e2e.mjs [options]

Options:
  --list                         List registered E2E cases from e2e/manifests/*.json without running tests
  --tier <1|2|3|4|all>           Filter by test tier (default: all)
  --feature <F1..F11|INFRA|all>  Filter by feature (repeatable or comma-separated)
  --target <wasm-gc|native|js|all> MoonBit test target (default: wasm-gc)
  --json                         Emit structured JSON output
  --allow-empty                  Exit 0 if filter matches 0 cases during execution
  -h, --help                     Show this help text
`);
}

function parseFeatureFlags(rawList) {
  if (!rawList || rawList.length === 0) {
    return [];
  }
  const out = [];
  for (const item of rawList) {
    for (const part of item.split(",")) {
      const trimmed = part.trim();
      if (!trimmed) continue;
      if (trimmed !== "all" && !VALID_FEATURES.has(trimmed)) {
        throw new Error(
          `Invalid --feature value "${trimmed}". Expected one of: all, ${[...VALID_FEATURES].join(", ")}`,
        );
      }
      out.push(trimmed);
    }
  }
  return out;
}

async function main() {
  let parsed;
  try {
    parsed = parseArgs({
      options: {
        list: { type: "boolean", default: false },
        tier: { type: "string", default: "all" },
        feature: { type: "string", multiple: true, default: [] },
        target: { type: "string", default: "wasm-gc" },
        json: { type: "boolean", default: false },
        "allow-empty": { type: "boolean", default: false },
        help: { type: "boolean", short: "h", default: false },
      },
      strict: true,
      allowPositionals: false,
    });
  } catch (err) {
    console.error(`Argument error: ${err.message}`);
    process.exit(2);
  }

  const values = parsed.values;
  if (values.help) {
    printHelp();
    process.exit(0);
  }

  const tier = values.tier;
  if (!["all", "1", "2", "3", "4"].includes(tier)) {
    console.error(`Invalid --tier value "${tier}". Expected 1, 2, 3, 4, or all.`);
    process.exit(2);
  }

  let features;
  try {
    features = parseFeatureFlags(values.feature);
  } catch (err) {
    console.error(err.message);
    process.exit(2);
  }

  const targetFlag = values.target;
  if (targetFlag !== "all" && !VALID_TARGETS.includes(targetFlag)) {
    console.error(
      `Invalid --target value "${targetFlag}". Expected wasm-gc, native, js, or all.`,
    );
    process.exit(2);
  }
  const requestedTargets = targetFlag === "all" ? [...VALID_TARGETS] : [targetFlag];

  let loaded;
  try {
    loaded = loadManifests();
  } catch (err) {
    console.error(`Manifest error: ${err.message}`);
    process.exit(1);
  }

  const selected = filterCases(loaded.cases, { tier, features });

  if (values.list) {
    const summary = summarizeInventory(selected);
    const payload = {
      mode: "list",
      filters: {
        tier,
        feature: features.length === 0 ? null : features.length === 1 ? features[0] : features,
        target: targetFlag,
      },
      manifests: loaded.manifests,
      summary,
      tests: selected.map((c) => ({
        id: c.id,
        manifest: c.manifest,
        milestone: c.milestone,
        tier: c.tier,
        features: c.features,
        kind: c.kind,
        title: c.title,
      })),
    };
    if (values.json) {
      console.log(JSON.stringify(payload, null, 2));
    } else {
      console.log(
        `Registered E2E tests: ${summary.total} (T1=${summary.by_tier["1"]}, T2=${summary.by_tier["2"]}, T3=${summary.by_tier["3"]}, T4=${summary.by_tier["4"]})`,
      );
      for (const t of payload.tests) {
        console.log(
          `  [${t.manifest}] T${t.tier} [${t.features.join(",")}] ${t.id} (${t.kind}): ${t.title}`,
        );
      }
    }
    process.exit(0);
  }

  if (selected.length === 0) {
    const emptyPayload = {
      mode: "run",
      filters: {
        tier,
        feature: features.length === 0 ? null : features.length === 1 ? features[0] : features,
        target: targetFlag,
      },
      summary: { total: 0, passed: 0, failed: 0, duration_ms: 0 },
      results: [],
      error: "No E2E test cases matched the requested filters.",
    };
    if (values.json) {
      console.log(JSON.stringify(emptyPayload, null, 2));
    } else {
      console.error(emptyPayload.error);
    }
    process.exit(values["allow-empty"] ? 0 : 1);
  }

  const t0 = performance.now();
  const results = await executeCases(selected, requestedTargets);
  const totalDurationMs = Math.round(performance.now() - t0);
  const passed = results.filter((r) => r.status === "pass").length;
  const failed = results.length - passed;

  const runPayload = {
    mode: "run",
    filters: {
      tier,
      feature: features.length === 0 ? null : features.length === 1 ? features[0] : features,
      target: targetFlag,
    },
    summary: {
      total: results.length,
      passed,
      failed,
      duration_ms: totalDurationMs,
    },
    results,
  };

  if (values.json) {
    console.log(JSON.stringify(runPayload, null, 2));
  } else {
    for (const r of results) {
      const tgtSuffix = r.target ? ` (${r.target})` : "";
      const tag = r.status === "pass" ? "PASS" : "FAIL";
      console.log(`[${tag}] ${r.id}${tgtSuffix} [${r.duration_ms}ms] - T${r.tier} ${r.features.join(",")}`);
      if (r.status !== "pass" && r.error) {
        console.log(`  Error: ${r.error}`);
      }
    }
    console.log(
      `E2E Summary: ${passed}/${results.length} passed, ${failed} failed (${totalDurationMs}ms).`,
    );
  }

  process.exitCode = failed === 0 ? 0 : 1;
}

main();
