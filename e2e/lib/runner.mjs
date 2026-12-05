// Copyright 2026 eprogressing
//
// Original JavaScript E2E runner library in this file is licensed under the
// Apache License, Version 2.0 (see LICENSE and NOTICE).

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { pathToFileURL } from "node:url";
import { buildVocab, assertVocabInvariants } from "./vocab.mjs";

export const E2E_DIR = path.resolve(import.meta.dirname, "..");
export const REPO_ROOT = path.resolve(E2E_DIR, "..");
export const MANIFESTS_DIR = path.join(E2E_DIR, "manifests");
export const FIXTURES_DIR = path.join(E2E_DIR, "fixtures");

export const VALID_TIERS = new Set([1, 2, 3, 4]);
export const VALID_FEATURES = new Set([
  "F1",
  "F2",
  "F3",
  "F4",
  "F5",
  "F6",
  "F7",
  "F8",
  "F9",
  "F10",
  "F11",
  "INFRA",
]);
export const VALID_TARGETS = ["wasm-gc", "native", "js"];
const VALID_TARGET_SET = new Set(VALID_TARGETS);
const VALID_ID_RE = /^[A-Z0-9][A-Z0-9_-]*$/;

/**
 * Augment PATH with `$HOME/.moon/bin` and `/opt/homebrew/bin` (deduplicated).
 *
 * @param {Record<string, string>} extraEnv
 * @returns {Record<string, string>}
 */
export function buildAugmentedEnv(extraEnv = {}) {
  const homeMoonBin = path.join(os.homedir(), ".moon", "bin");
  const homebrewBin = "/opt/homebrew/bin";
  const currentPath = process.env.PATH ?? "";
  const parts = [homeMoonBin, homebrewBin, ...currentPath.split(path.delimiter)].filter(
    Boolean,
  );
  const deduped = [];
  const seen = new Set();
  for (const p of parts) {
    if (!seen.has(p)) {
      seen.add(p);
      deduped.push(p);
    }
  }
  return {
    ...process.env,
    ...extraEnv,
    PATH: deduped.join(path.delimiter),
  };
}

/**
 * Resolve `moon` executable path.
 *
 * @returns {string}
 */
export function resolveMoonBin() {
  const candidate = path.join(os.homedir(), ".moon", "bin", "moon");
  if (fs.existsSync(candidate)) {
    return candidate;
  }
  return "moon";
}

/**
 * Run a subprocess synchronously and capture exit code, stdout, stderr, and elapsed ms.
 *
 * @param {string} cmd
 * @param {string[]} args
 * @param {{ cwd?: string, env?: Record<string, string>, timeoutMs?: number }} [opts]
 */
export function runCmd(cmd, args, opts = {}) {
  const cwd = opts.cwd ?? REPO_ROOT;
  const env = buildAugmentedEnv(opts.env ?? {});
  const timeout = opts.timeoutMs ?? 120000;
  const start = performance.now();
  const res = spawnSync(cmd, args, {
    cwd,
    env,
    encoding: "utf8",
    timeout,
    maxBuffer: 32 * 1024 * 1024,
  });
  const durationMs = Math.round(performance.now() - start);
  if (res.error) {
    return {
      code: res.status ?? 1,
      stdout: res.stdout ?? "",
      stderr: `${res.stderr ?? ""}\n${res.error.message}`.trim(),
      durationMs,
      error: res.error,
    };
  }
  return {
    code: res.status ?? 1,
    stdout: res.stdout ?? "",
    stderr: res.stderr ?? "",
    durationMs,
  };
}

/**
 * Load and validate all `e2e/manifests/*.json` files (schema_version: 1).
 *
 * @returns {{ manifests: any[], cases: any[] }}
 */
export function loadManifests() {
  if (!fs.existsSync(MANIFESTS_DIR)) {
    throw new Error(`Manifests directory not found: ${MANIFESTS_DIR}`);
  }
  const files = fs
    .readdirSync(MANIFESTS_DIR)
    .filter((f) => f.endsWith(".json"))
    .sort();

  const rawManifests = [];
  for (const filename of files) {
    const fullPath = path.join(MANIFESTS_DIR, filename);
    let parsed;
    try {
      parsed = JSON.parse(fs.readFileSync(fullPath, "utf8"));
    } catch (err) {
      throw new Error(`Invalid JSON in manifest ${filename}: ${err.message}`);
    }
    if (parsed.schema_version !== 1) {
      throw new Error(
        `Unsupported schema_version in ${filename}: ${JSON.stringify(parsed.schema_version)}`,
      );
    }
    if (!parsed.manifest_id || typeof parsed.manifest_id !== "string") {
      throw new Error(`Missing manifest_id in ${filename}`);
    }
    if (!Array.isArray(parsed.tests)) {
      throw new Error(`Missing tests array in ${filename}`);
    }
    rawManifests.push({ filename, fullPath, data: parsed });
  }

  rawManifests.sort((a, b) => {
    const orderA = typeof a.data.order === "number" ? a.data.order : 100;
    const orderB = typeof b.data.order === "number" ? b.data.order : 100;
    if (orderA !== orderB) {
      return orderA - orderB;
    }
    return a.filename.localeCompare(b.filename);
  });

  const seenIds = new Set();
  const manifests = [];
  const cases = [];

  for (const { filename, data } of rawManifests) {
    const defaults = data.defaults ?? {};
    manifests.push({
      manifest_id: data.manifest_id,
      milestone: data.milestone ?? null,
      order: data.order ?? 100,
      filename,
      count: data.tests.length,
    });

    for (let idx = 0; idx < data.tests.length; idx += 1) {
      const t = data.tests[idx];
      if (!t || typeof t !== "object") {
        throw new Error(`Invalid test entry #${idx} in ${filename}`);
      }
      if (typeof t.id !== "string" || !VALID_ID_RE.test(t.id)) {
        throw new Error(`Invalid test id ${JSON.stringify(t.id)} in ${filename}`);
      }
      if (seenIds.has(t.id)) {
        throw new Error(`Duplicate test id ${t.id} across manifests (found in ${filename})`);
      }
      seenIds.add(t.id);

      if (typeof t.title !== "string" || t.title.trim().length === 0) {
        throw new Error(`Missing title for ${t.id} in ${filename}`);
      }
      if (!VALID_TIERS.has(t.tier)) {
        throw new Error(`Invalid tier ${JSON.stringify(t.tier)} for ${t.id} in ${filename}`);
      }
      if (!Array.isArray(t.features) || t.features.length === 0) {
        throw new Error(`Missing features array for ${t.id} in ${filename}`);
      }
      for (const feat of t.features) {
        if (!VALID_FEATURES.has(feat)) {
          throw new Error(`Invalid feature ${JSON.stringify(feat)} for ${t.id} in ${filename}`);
        }
      }
      if (t.kind !== "moon_test" && t.kind !== "node_test") {
        throw new Error(`Invalid kind ${JSON.stringify(t.kind)} for ${t.id} in ${filename}`);
      }

      const timeoutMs = t.timeout_ms ?? defaults.timeout_ms ?? 120000;
      if (t.kind === "moon_test") {
        const pkg = t.package ?? defaults.package;
        if (typeof pkg !== "string" || pkg.length === 0) {
          throw new Error(`Missing package for moon_test ${t.id} in ${filename}`);
        }
        if (typeof t.test_name !== "string" || t.test_name.length === 0) {
          throw new Error(`Missing test_name for moon_test ${t.id} in ${filename}`);
        }
        const matchMode = t.match_mode ?? "exact";
        if (matchMode !== "exact" && matchMode !== "glob") {
          throw new Error(`Invalid match_mode ${matchMode} for ${t.id} in ${filename}`);
        }
        const targets = t.targets ?? defaults.targets ?? ["wasm-gc"];
        if (!Array.isArray(targets) || targets.length === 0) {
          throw new Error(`Invalid targets for ${t.id} in ${filename}`);
        }
        for (const tgt of targets) {
          if (!VALID_TARGET_SET.has(tgt)) {
            throw new Error(`Invalid target ${JSON.stringify(tgt)} for ${t.id} in ${filename}`);
          }
        }
        cases.push({
          id: t.id,
          title: t.title,
          manifest: data.manifest_id,
          milestone: data.milestone ?? null,
          tier: t.tier,
          features: [...t.features],
          kind: "moon_test",
          package: pkg,
          test_name: t.test_name,
          match_mode: matchMode,
          file: t.file ?? null,
          targets: [...targets],
          tags: Array.isArray(t.tags) ? [...t.tags] : [],
          timeout_ms: timeoutMs,
          requires_artifacts: Array.isArray(t.requires_artifacts)
            ? [...t.requires_artifacts]
            : [],
        });
      } else {
        const modPath = t.module ?? defaults.module;
        if (typeof modPath !== "string" || modPath.length === 0) {
          throw new Error(`Missing module for node_test ${t.id} in ${filename}`);
        }
        if (typeof t.export !== "string" || t.export.length === 0) {
          throw new Error(`Missing export for node_test ${t.id} in ${filename}`);
        }
        cases.push({
          id: t.id,
          title: t.title,
          manifest: data.manifest_id,
          milestone: data.milestone ?? null,
          tier: t.tier,
          features: [...t.features],
          kind: "node_test",
          module: modPath,
          export: t.export,
          args: t.args ?? {},
          tags: Array.isArray(t.tags) ? [...t.tags] : [],
          timeout_ms: timeoutMs,
          requires_artifacts: Array.isArray(t.requires_artifacts)
            ? [...t.requires_artifacts]
            : [],
        });
      }
    }
  }

  return { manifests, cases };
}

/**
 * Filter cases by tier and feature list.
 *
 * @param {any[]} cases
 * @param {{ tier?: string, features?: string[] }} filters
 * @returns {any[]}
 */
export function filterCases(cases, { tier = "all", features = [] } = {}) {
  const tierNum = tier === "all" ? null : Number(tier);
  const featureSet =
    features.length === 0 || features.includes("all") ? null : new Set(features);
  return cases.filter((c) => {
    if (tierNum !== null && c.tier !== tierNum) {
      return false;
    }
    if (featureSet !== null && !c.features.some((f) => featureSet.has(f))) {
      return false;
    }
    return true;
  });
}

/**
 * Compute inventory summary counts by tier, feature, and manifest.
 *
 * @param {any[]} cases
 */
export function summarizeInventory(cases) {
  const byTier = { "1": 0, "2": 0, "3": 0, "4": 0 };
  const byFeature = {};
  for (const f of VALID_FEATURES) {
    byFeature[f] = 0;
  }
  const byManifest = {};
  for (const c of cases) {
    byTier[String(c.tier)] = (byTier[String(c.tier)] ?? 0) + 1;
    for (const f of c.features) {
      byFeature[f] = (byFeature[f] ?? 0) + 1;
    }
    byManifest[c.manifest] = (byManifest[c.manifest] ?? 0) + 1;
  }
  return {
    total: cases.length,
    by_tier: byTier,
    by_feature: byFeature,
    by_manifest: byManifest,
  };
}

function globToRegex(pattern) {
  const escaped = pattern.replace(/[.+^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".");
  return new RegExp(`^${escaped}$`);
}

function parseMoonTestOutput(stdout, stderr) {
  const combined = `${stdout}\n${stderr}`;
  const lines = combined.split(/\r?\n/);
  const statusMap = new Map();
  const failureMessages = new Map();
  const testLineRe = /^\[([^\]]+)\]\s+test\s+([^:]+):(\d+)\s+\("(.+)"\)\s+(ok|failed:.*)$/;

  for (const line of lines) {
    const trimmed = line.trim();
    if (trimmed.startsWith("{") && trimmed.endsWith("}")) {
      try {
        const obj = JSON.parse(trimmed);
        if (obj && typeof obj.test_name === "string" && typeof obj.message === "string") {
          failureMessages.set(obj.test_name, obj.message);
        }
      } catch {
        // Ignore non-JSON lines that happen to start/end with braces
      }
    }
    const m = testLineRe.exec(trimmed);
    if (m) {
      const testName = m[4];
      const outcome = m[5];
      statusMap.set(testName, {
        passed: outcome === "ok",
        rawOutcome: outcome,
      });
    }
  }
  return { statusMap, failureMessages };
}

/**
 * Run a batch of `moon_test` cases for a single `(package, target)` pair.
 * Never invokes bare `moon test`; always passes `-p <pkg>`.
 */
export function runMoonBitPackageBatch({ pkg, target, cases }) {
  const moonBin = resolveMoonBin();
  const baseArgs = ["-C", "e2e", "test", "-p", pkg, "--target", target];
  const maxTimeout = Math.max(...cases.map((c) => c.timeout_ms ?? 120000));
  const res = runCmd(moonBin, [...baseArgs, "-v"], {
    cwd: REPO_ROOT,
    timeoutMs: maxTimeout,
  });
  let { statusMap, failureMessages } = parseMoonTestOutput(res.stdout, res.stderr);
  if (res.code !== 0) {
    const jsonFailRes = runCmd(moonBin, [...baseArgs, "--test-failure-json"], {
      cwd: REPO_ROOT,
      timeoutMs: maxTimeout,
    });
    const parsedFail = parseMoonTestOutput(jsonFailRes.stdout, jsonFailRes.stderr);
    for (const [k, v] of parsedFail.failureMessages.entries()) {
      failureMessages.set(k, v);
    }
  }

  const perCaseMs = cases.length > 0 ? Math.round(res.durationMs / cases.length) : 0;
  const results = [];

  for (const c of cases) {
    if (c.match_mode === "glob") {
      const re = globToRegex(c.test_name);
      const matched = [];
      for (const [name, info] of statusMap.entries()) {
        if (re.test(name)) {
          matched.push([name, info]);
        }
      }
      if (matched.length === 0) {
        results.push({
          id: c.id,
          manifest: c.manifest,
          tier: c.tier,
          features: c.features,
          kind: c.kind,
          target,
          status: "fail",
          duration_ms: perCaseMs,
          error: `Registered MoonBit glob "${c.test_name}" matched 0 tests in ${pkg} (${target}). Exit=${res.code}`,
        });
      } else {
        const failed = matched.filter(([, info]) => !info.passed);
        if (failed.length > 0) {
          const firstName = failed[0][0];
          results.push({
            id: c.id,
            manifest: c.manifest,
            tier: c.tier,
            features: c.features,
            kind: c.kind,
            target,
            status: "fail",
            duration_ms: perCaseMs,
            error:
              failureMessages.get(firstName) ??
              `${failed.length} test(s) failed for "${c.test_name}": ${firstName}`,
          });
        } else {
          results.push({
            id: c.id,
            manifest: c.manifest,
            tier: c.tier,
            features: c.features,
            kind: c.kind,
            target,
            status: "pass",
            duration_ms: perCaseMs,
          });
        }
      }
    } else {
      const info = statusMap.get(c.test_name);
      if (!info) {
        const diag = [res.stdout.trim(), res.stderr.trim()].filter(Boolean).join("\n");
        results.push({
          id: c.id,
          manifest: c.manifest,
          tier: c.tier,
          features: c.features,
          kind: c.kind,
          target,
          status: "fail",
          duration_ms: perCaseMs,
          error: `Registered MoonBit test "${c.test_name}" not found in moon test output for ${pkg} (${target}).${diag ? `\n${diag.slice(0, 800)}` : ""}`,
        });
      } else if (!info.passed) {
        results.push({
          id: c.id,
          manifest: c.manifest,
          tier: c.tier,
          features: c.features,
          kind: c.kind,
          target,
          status: "fail",
          duration_ms: perCaseMs,
          error: failureMessages.get(c.test_name) ?? info.rawOutcome,
        });
      } else if (res.code !== 0 && failureMessages.size > 0 && failureMessages.has(c.test_name)) {
        results.push({
          id: c.id,
          manifest: c.manifest,
          tier: c.tier,
          features: c.features,
          kind: c.kind,
          target,
          status: "fail",
          duration_ms: perCaseMs,
          error: failureMessages.get(c.test_name),
        });
      } else {
        results.push({
          id: c.id,
          manifest: c.manifest,
          tier: c.tier,
          features: c.features,
          kind: c.kind,
          target,
          status: "pass",
          duration_ms: perCaseMs,
        });
      }
    }
  }

  return results;
}

/**
 * Dynamically import and run a single `node_test` case.
 */
export async function runNodeCase(c) {
  const start = performance.now();
  const ctx = {
    repoRoot: REPO_ROOT,
    e2eDir: E2E_DIR,
    fixturesDir: FIXTURES_DIR,
    moonBin: resolveMoonBin(),
    nodeBin: process.execPath,
    env: buildAugmentedEnv(),
    runCmd,
    vocab: { buildVocab, assertVocabInvariants },
  };
  try {
    const modAbsPath = path.resolve(E2E_DIR, c.module);
    const mod = await import(pathToFileURL(modAbsPath).href);
    const fn = mod[c.export];
    if (typeof fn !== "function") {
      throw new Error(`Export "${c.export}" is not a function in ${c.module}`);
    }
    const out = await fn(ctx, c.args ?? {});
    const durationMs = Math.round(performance.now() - start);
    if (out && typeof out === "object" && out.ok === false) {
      return {
        id: c.id,
        manifest: c.manifest,
        tier: c.tier,
        features: c.features,
        kind: c.kind,
        status: "fail",
        duration_ms: durationMs,
        error: out.error ?? "node_test returned { ok: false }",
      };
    }
    return {
      id: c.id,
      manifest: c.manifest,
      tier: c.tier,
      features: c.features,
      kind: c.kind,
      status: "pass",
      duration_ms: durationMs,
      details: out && typeof out === "object" && "details" in out ? out.details : undefined,
    };
  } catch (err) {
    const durationMs = Math.round(performance.now() - start);
    return {
      id: c.id,
      manifest: c.manifest,
      tier: c.tier,
      features: c.features,
      kind: c.kind,
      status: "fail",
      duration_ms: durationMs,
      error: err instanceof Error ? err.message : String(err),
    };
  }
}

/**
 * Execute all selected cases across requested target(s) in manifest order.
 *
 * @param {any[]} cases
 * @param {string[]} requestedTargets
 */
export async function executeCases(cases, requestedTargets) {
  const moonGroups = new Map();
  for (const c of cases) {
    if (c.kind !== "moon_test") {
      continue;
    }
    const targetsToRun = requestedTargets.filter((t) => c.targets.includes(t));
    const effectiveTargets = targetsToRun.length > 0 ? targetsToRun : [requestedTargets[0]];
    for (const tgt of effectiveTargets) {
      const key = `${c.package}@@${tgt}`;
      if (!moonGroups.has(key)) {
        moonGroups.set(key, { pkg: c.package, target: tgt, cases: [] });
      }
      moonGroups.get(key).cases.push(c);
    }
  }

  const moonResultsByCaseTarget = new Map();
  for (const group of moonGroups.values()) {
    const batchResults = runMoonBitPackageBatch(group);
    for (const r of batchResults) {
      moonResultsByCaseTarget.set(`${r.id}@@${r.target}`, r);
    }
  }

  const results = [];
  for (const c of cases) {
    if (c.kind === "moon_test") {
      const targetsToRun = requestedTargets.filter((t) => c.targets.includes(t));
      const effectiveTargets = targetsToRun.length > 0 ? targetsToRun : [requestedTargets[0]];
      for (const tgt of effectiveTargets) {
        results.push(moonResultsByCaseTarget.get(`${c.id}@@${tgt}`));
      }
    } else {
      results.push(await runNodeCase(c));
    }
  }
  return results;
}
