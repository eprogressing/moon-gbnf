// Copyright 2026 eprogressing
//
// Original JavaScript E2E tests in this file are licensed under the Apache
// License, Version 2.0 (see LICENSE and NOTICE).
//
// Third-party attribution:
// This test file exercises GBNF grammar fixtures (`arithmetic.gbnf`,
// `c.gbnf`, `chess.gbnf`, `japanese.gbnf`) derived verbatim from
// `ggml-org/llama.cpp` (`https://github.com/ggml-org/llama.cpp`,
// `grammars/*.gbnf`) under the MIT License:
//   Copyright (c) 2023-2026 The ggml authors
// The full verbatim MIT License text is distributed in
// `licenses/LICENSE-llama.cpp-MIT.txt`, `THIRD_PARTY_LICENSES.md`, and
// `e2e/fixtures/LICENSE_ATTRIBUTIONS.md`.

import fs from "node:fs";
import path from "node:path";
import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";

import {
  withIsolatedTargetDir,
  stripMoonBitCommentsAndStrings,
  parseBenchmarkTable,
  validateCiWorkflow,
  parseMoonMod,
  validateMoonModMetadata,
  parseMoonPackageList,
  inspectZipArchive,
  validateReleaseChecklist,
  validateLicenseSuite,
} from "./platform_e2e.mjs";

const _bridgeCache = new Map();

function walkNonE2eFiles(rootDir, exts) {
  const results = [];
  const skipDirs = new Set([
    ".git",
    "_build",
    ".mooncakes",
    "target",
    "node_modules",
    "e2e",
    ".agents",
  ]);
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (skipDirs.has(entry.name)) continue;
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(full);
      } else if (exts.some((ext) => entry.name.endsWith(ext))) {
        results.push(full);
      }
    }
  };
  walk(rootDir);
  return results.sort();
}

function stripUiComments(content, ext) {
  const src = String(content ?? "");
  const lower = ext.toLowerCase();
  if (lower === ".css") {
    return src.replace(/\/\*[\s\S]*?\*\//g, "");
  }
  const stripJsComments = (js) => {
    let out = "";
    let i = 0;
    const n = js.length;
    while (i < n) {
      const ch = js[i];
      const next = i + 1 < n ? js[i + 1] : "";
      if (ch === "/" && next === "/") {
        while (i < n && js[i] !== "\n") i += 1;
        continue;
      }
      if (ch === "/" && next === "*") {
        i += 2;
        while (i < n && !(js[i] === "*" && js[i + 1] === "/")) i += 1;
        i += 2;
        continue;
      }
      if (ch === '"' || ch === "'" || ch === "`") {
        const quote = ch;
        out += ch;
        i += 1;
        while (i < n) {
          const c = js[i];
          out += c;
          if (c === "\\" && i + 1 < n) {
            out += js[i + 1];
            i += 2;
            continue;
          }
          i += 1;
          if (c === quote) break;
        }
        continue;
      }
      out += ch;
      i += 1;
    }
    return out;
  };
  if (lower === ".js" || lower === ".mjs") {
    return stripJsComments(src);
  }
  return src
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(
      /(<script\b[^>]*>)([\s\S]*?)(<\/script>)/gi,
      (_, open, body, close) => `${open}${stripJsComments(body)}${close}`,
    )
    .replace(
      /(<style\b[^>]*>)([\s\S]*?)(<\/style>)/gi,
      (_, open, body, close) =>
        `${open}${body.replace(/\/\*[\s\S]*?\*\//g, "")}${close}`,
    );
}

function coversCp(ranges, cp) {
  return Array.isArray(ranges) && ranges.some((r) => r.start <= cp && cp <= r.end);
}

function assertMaskedIdentities(stepRes, vocab, label) {
  assert.ok(
    Array.isArray(stepRes.masked_tokens),
    `[${label}] masked_tokens must be an array`,
  );
  assert.equal(
    stepRes.masked_tokens.length,
    vocab.length,
    `[${label}] expected ${vocab.length} masked_tokens, got ${stepRes.masked_tokens.length}`,
  );
  for (let i = 0; i < vocab.length; i += 1) {
    assert.equal(
      stepRes.masked_tokens[i].id,
      i,
      `[${label}] masked_tokens[${i}].id mismatch: ${JSON.stringify(stepRes.masked_tokens[i])}`,
    );
    assert.equal(
      stepRes.masked_tokens[i].token,
      vocab[i],
      `[${label}] masked_tokens[${i}].token mismatch: ${JSON.stringify(stepRes.masked_tokens[i])}`,
    );
  }
}

function assertPositiveCliStatus(res, label, okPattern) {
  assert.equal(
    res.code,
    0,
    `[${label}] expected exit 0, got ${res.code}:\n${res.stdout}\n${res.stderr}`,
  );
  assert.ok(
    !res.stdout.includes("=== moon-gbnf Demo"),
    `M4 pending [${label}]: cmd fell back to static demo banner:\n${res.stdout}`,
  );
  assert.ok(
    okPattern.test(res.stdout) &&
      !/\b(invalid|reject|rejected|unacceptable|error|fail|failed)\b/i.test(res.stdout),
    `[${label}] expected positive output, got:\n${res.stdout}`,
  );
}

function assertNegativeCliDecode(res, label) {
  const out = `${res.stdout}\n${res.stderr}`;
  assert.ok(
    !res.stdout.includes("=== moon-gbnf Demo"),
    `M4 pending [${label}]: cmd decode fell back to static demo banner`,
  );
  assert.ok(
    !/(\[ACCEPT\]|\bACCEPT\b(?!\s*:\s*false)|accepted\s*:\s*true)/i.test(out),
    `[${label}] cmd decode must not report ACCEPT/accepted: true:\n${out}`,
  );
  assert.ok(
    res.code !== 0 || /\b(REJECT|false|invalid|incomplete)\b/i.test(out),
    `[${label}] cmd decode must exit non-zero or report REJECT/false/invalid/incomplete:\n${out}`,
  );
}

function readFixture(ctx, rootDir, filename) {
  const candidates = [
    ctx.fixturesDir ? path.join(ctx.fixturesDir, filename) : null,
    path.join(rootDir, "e2e", "fixtures", filename),
  ].filter(Boolean);
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return fs.readFileSync(p, "utf8");
    }
  }
  throw new Error(`Missing E2E fixture ${filename} in ${candidates.join(", ")}`);
}

function extractBenchMetrics(output) {
  const has32k = /\b(?:32,?768|32k)\b/i.test(output);
  const has64k = /\b(?:65,?536|64k)\b/i.test(output);
  const has128k = /\b(?:128,?000|128k)\b/i.test(output);
  const hasCompile = /(compil|编译)/i.test(output);
  const hasStep = /(step|valid|增量|decode)/i.test(output);
  const hasMask = /(mask|throughput|吞吐|tok\/s|tokens\/s)/i.test(output);
  const metricNumRe =
    /(?:^|[\s:|(=~≈])(-?\d[\d,]*(?:\.\d+)?)\s*(?:[kKmM]\s*)?(?:ms|µs|us|ns|s\b|tok(?:ens)?\/s(?:ec)?)/gi;
  const numbers = [...String(output ?? "").matchAll(metricNumRe)].map((m) =>
    Number(m[1].replaceAll(",", "")),
  );
  return {
    has32k,
    has64k,
    has128k,
    hasCompile,
    hasStep,
    hasMask,
    numbers,
    hasNaNOrInf: /\b(?:NaN|Infinity|-Infinity)\b/.test(output),
  };
}

function findArtifactUnder(dir, ext) {
  if (!fs.existsSync(dir)) return null;
  const stack = [dir];
  while (stack.length > 0) {
    const cur = stack.pop();
    for (const entry of fs.readdirSync(cur, { withFileTypes: true })) {
      const full = path.join(cur, entry.name);
      if (entry.isDirectory()) {
        stack.push(full);
      } else if (entry.name.endsWith(ext) && fs.statSync(full).size > 0) {
        return full;
      }
    }
  }
  return null;
}

// ============================================================================
// Exported Helpers (reusable by Challengers with /tmp mock repos)
// ============================================================================

/**
 * Build and dynamically import the `playground_bridge` JS ESM module inside an
 * isolated `--target-dir`. Throws an `M3 pending:` diagnostic if absent.
 */
export async function loadPlaygroundBridge(ctx, rootDir, args = {}) {
  const resolvedRoot = path.resolve(rootDir ?? ctx.repoRoot);
  if (!args.noCache && !args.targetDir && _bridgeCache.has(resolvedRoot)) {
    return _bridgeCache.get(resolvedRoot);
  }
  const bridgeDir = path.join(resolvedRoot, "playground_bridge");
  if (!fs.existsSync(bridgeDir)) {
    throw new Error(`M3 pending: playground_bridge/ package not found at ${bridgeDir}`);
  }

  const loaded = await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["build", "--target", "js", "--target-dir", tmpTarget, "--output-json"],
      { cwd: resolvedRoot, timeoutMs: args.timeoutMs ?? 120000 },
    );
    assert.equal(
      res.code,
      0,
      `moon build --target js failed:\n${res.stdout}\n${res.stderr}`,
    );

    let jsPath = null;
    for (const line of `${res.stdout}\n${res.stderr}`.split(/\r?\n/)) {
      const trimmed = line.trim();
      if (trimmed.startsWith("{") && trimmed.endsWith("}")) {
        try {
          const obj = JSON.parse(trimmed);
          if (
            obj.$message_type === "artifact" &&
            typeof obj.package === "string" &&
            obj.package.endsWith("/playground_bridge") &&
            obj.target_backend === "js" &&
            typeof obj.path === "string"
          ) {
            jsPath = obj.path;
            break;
          }
        } catch {
          // ignore non-JSON diagnostic lines
        }
      }
    }

    if (!jsPath) {
      for (const profile of ["debug", "release"]) {
        const candDir = path.join(tmpTarget, "js", profile, "build", "playground_bridge");
        if (fs.existsSync(candDir)) {
          const jsFiles = fs.readdirSync(candDir).filter((f) => f.endsWith(".js"));
          if (jsFiles.length > 0) {
            jsPath = path.join(candDir, jsFiles[0]);
            break;
          }
        }
      }
    }

    assert.ok(
      jsPath && fs.existsSync(jsPath),
      `Could not locate built JS ESM artifact for playground_bridge under ${tmpTarget}`,
    );

    const mod = await import(`${pathToFileURL(jsPath).href}?t=${Date.now()}`);
    for (const fnName of [
      "compile_gbnf_playground",
      "compile_schema_playground",
      "step_decode_playground",
    ]) {
      assert.equal(
        typeof mod[fnName],
        "function",
        `playground_bridge ESM missing exported function "${fnName}"`,
      );
    }
    return { mod, jsPath };
  });

  if (!args.noCache && !args.targetDir) {
    _bridgeCache.set(resolvedRoot, loaded.mod);
  }
  return loaded.mod;
}

/**
 * Invoke a `playground_bridge` export, assert string return, and parse JSON.
 */
export function callBridgeJson(fn, ...callArgs) {
  const raw = fn(...callArgs);
  assert.equal(
    typeof raw,
    "string",
    `Expected bridge function to return JSON string, got ${typeof raw}`,
  );
  return JSON.parse(raw);
}

/**
 * Extract compiled GBNF grammar text from `cmd schema` stdout, tolerating an
 * optional leading non-GBNF banner while requiring `root ::=`.
 */
export function extractGbnfFromSchemaOutput(stdout) {
  const lines = String(stdout ?? "").split(/\r?\n/);
  const startIdx = lines.findIndex((l) => /^[A-Za-z0-9_-]+\s*::=/.test(l.trim()));
  assert.ok(
    startIdx !== -1,
    `Expected GBNF rule definitions in cmd schema output:\n${stdout}`,
  );
  const gbnf = lines.slice(startIdx).join("\n").trim();
  assert.ok(
    gbnf.includes("root ::="),
    `Extracted schema GBNF missing "root ::=":\n${gbnf}`,
  );
  return gbnf;
}

/**
 * Assert static Playground UI (`web/` + `.github/workflows/pages.yml` or `docs/`)
 * satisfies dual-panel, Schema/GBNF, valid-charset/mask, and bridge API checks.
 */
export function assertPlaygroundUiReady(rootDir) {
  const webDir = path.join(rootDir, "web");
  const docsDir = path.join(rootDir, "docs");
  const pagesYml = path.join(rootDir, ".github", "workflows", "pages.yml");

  const uiDir = fs.existsSync(webDir) ? webDir : fs.existsSync(docsDir) ? docsDir : null;
  assert.ok(
    uiDir,
    "M3 pending: neither web/ nor docs/ static Playground directory exists",
  );
  if (uiDir === webDir) {
    assert.ok(
      fs.existsSync(pagesYml),
      "M3 pending: web/ exists without .github/workflows/pages.yml",
    );
  }

  const indexHtmlPath = path.join(uiDir, "index.html");
  assert.ok(fs.existsSync(indexHtmlPath), `Missing ${path.relative(rootDir, indexHtmlPath)}`);

  const assetContents = [];
  const htmlContents = [];
  const walkUi = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walkUi(full);
      else if (/\.(html|js|mjs|css)$/i.test(entry.name)) {
        const ext = path.extname(entry.name);
        const stripped = stripUiComments(fs.readFileSync(full, "utf8"), ext);
        assetContents.push(stripped);
        if (ext.toLowerCase() === ".html") {
          htmlContents.push(stripped);
        }
      }
    }
  };
  walkUi(uiDir);
  const combined = assetContents.join("\n");
  const combinedHtml = htmlContents.join("\n");

  for (const fnName of [
    "compile_gbnf_playground",
    "compile_schema_playground",
    "step_decode_playground",
  ]) {
    assert.ok(
      combined.includes(fnName),
      `Static Playground UI in ${path.basename(uiDir)}/ does not reference ${fnName}`,
    );
  }

  const interactiveControls = combinedHtml.match(/<(?:textarea|input|select)\b[^>]*>/gi) ?? [];
  const textEntryControls = interactiveControls.filter((tag) => {
    if (/^<select\b/i.test(tag)) return false;
    const typeMatch = /\btype\s*=\s*["']?([a-z0-9_-]+)["']?/i.exec(tag);
    if (
      typeMatch &&
      ["button", "submit", "reset", "hidden", "checkbox", "radio", "file", "range", "color"].includes(
        typeMatch[1].toLowerCase(),
      )
    ) {
      return false;
    }
    return true;
  });
  const editableMatches =
    combinedHtml.match(/\bcontenteditable(?:\s*=\s*["']?true["']?)?/gi) ?? [];
  assert.ok(
    interactiveControls.length >= 2 && textEntryControls.length + editableMatches.length >= 2,
    `Static Playground UI must provide dual-panel interactive controls (>=2 text entries), found ${interactiveControls.length} controls (${textEntryControls.length} text entries)`,
  );
  assert.ok(
    /(schema|json.?schema)/i.test(combined) && /gbnf/i.test(combined),
    "Static Playground UI must support both JSON Schema and GBNF input",
  );
  assert.ok(
    /(next_chars_preview|allowed_ranges|valid.?char|char)/i.test(combined) &&
      /(masked_tokens|mask)/i.test(combined),
    "Static Playground UI must display next valid chars and token mask results",
  );

  if (fs.existsSync(pagesYml)) {
    const pagesText = fs.readFileSync(pagesYml, "utf8");
    assert.ok(
      /(deploy-pages|gh-pages)/i.test(pagesText),
      ".github/workflows/pages.yml missing GitHub Pages deployment action",
    );
    assert.ok(
      /\bmoon\s+build\b[^\n]*--target(?:\s+|=)js\b/.test(pagesText),
      ".github/workflows/pages.yml missing moon build --target js step",
    );
  }
  return { uiDir: path.basename(uiDir) };
}

// ============================================================================
// Tier 3 Node.js Pairwise Cross-Feature Tests (E4-T3-10..E4-T3-13)
// ============================================================================

const COMPOUND_M1_SCHEMA = JSON.stringify({
  $defs: {
    codeField: { type: "string", pattern: "^[A-Z]{2}-[0-9]{2}$" },
  },
  type: "object",
  properties: {
    code: {},
    priority: {},
  },
  allOf: [
    {
      type: "object",
      properties: { code: { $ref: "#/$defs/codeField" } },
      required: ["code"],
    },
    {
      type: "object",
      properties: {
        priority: { type: "integer", minimum: 1, maximum: 12 },
      },
      required: ["priority"],
    },
  ],
  additionalProperties: false,
});

export async function test_e4_t3_playground_m1_schema_decode(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);

  const compiled = callBridgeJson(mod.compile_schema_playground, COMPOUND_M1_SCHEMA);
  assert.equal(compiled.ok, true, `Expected compile ok=true, got ${JSON.stringify(compiled)}`);
  assert.ok(Array.isArray(compiled.errors) && compiled.errors.length === 0);
  assert.ok(typeof compiled.gbnf === "string" && compiled.gbnf.includes("root ::="));
  assert.ok(Array.isArray(compiled.rules) && compiled.rules.length >= 1);

  const recompiled = callBridgeJson(mod.compile_gbnf_playground, compiled.gbnf);
  assert.equal(recompiled.ok, true, "Generated GBNF must compile via compile_gbnf_playground");

  const vocab = ["<eos>", "AB-12", "ab-12", "12", "99", ',"extra":1', "}"];
  const vocabJson = JSON.stringify(vocab);

  const s1 = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"code":"',
    vocabJson,
  );
  assert.equal(s1.ok, true);
  assert.equal(s1.accepted, true);
  assert.equal(s1.valid_prefix_len, 9);
  assert.equal(s1.is_complete, false);
  assert.ok(coversCp(s1.allowed_ranges, 65) && coversCp(s1.allowed_ranges, 90));
  assert.ok(
    !coversCp(s1.allowed_ranges, 97) &&
      !coversCp(s1.allowed_ranges, 48) &&
      !coversCp(s1.allowed_ranges, 34),
  );
  assertMaskedIdentities(s1, vocab, "m1_code_start");
  assert.equal(s1.masked_tokens[0].allowed, false);
  assert.equal(s1.masked_tokens[1].allowed, true);
  assert.equal(s1.masked_tokens[2].allowed, false);

  const s2 = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"code":"AB-',
    vocabJson,
  );
  assert.equal(s2.ok, true);
  assert.equal(s2.accepted, true);
  assert.equal(s2.is_complete, false);
  assert.ok(coversCp(s2.allowed_ranges, 48) && coversCp(s2.allowed_ranges, 57));
  assert.ok(!coversCp(s2.allowed_ranges, 65) && !coversCp(s2.allowed_ranges, 34));

  const s3 = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"code":"AB-12","priority":',
    vocabJson,
  );
  assert.equal(s3.ok, true);
  assert.equal(s3.accepted, true);
  assert.equal(s3.is_complete, false);
  assert.ok(coversCp(s3.allowed_ranges, 49) && coversCp(s3.allowed_ranges, 57));
  assert.ok(!coversCp(s3.allowed_ranges, 45) && !coversCp(s3.allowed_ranges, 48));
  assertMaskedIdentities(s3, vocab, "m1_priority_start");
  assert.equal(s3.masked_tokens[0].allowed, false);
  assert.equal(s3.masked_tokens[3].allowed, true); // "12"
  assert.equal(s3.masked_tokens[4].allowed, false); // "99"

  const s4 = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"code":"AB-12","priority":1',
    vocabJson,
  );
  assert.equal(s4.ok, true);
  assert.equal(s4.accepted, true);
  assert.equal(s4.is_complete, false);
  assert.ok(
    coversCp(s4.allowed_ranges, 48) &&
      coversCp(s4.allowed_ranges, 50) &&
      coversCp(s4.allowed_ranges, 125),
  );
  assert.ok(!coversCp(s4.allowed_ranges, 51) && !coversCp(s4.allowed_ranges, 44));

  const s5 = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"code":"AB-12","priority":12',
    vocabJson,
  );
  assert.equal(s5.ok, true);
  assert.equal(s5.accepted, true);
  assert.equal(s5.is_complete, false);
  assert.ok(coversCp(s5.allowed_ranges, 125));
  assert.ok(
    !coversCp(s5.allowed_ranges, 48) &&
      !coversCp(s5.allowed_ranges, 57) &&
      !coversCp(s5.allowed_ranges, 44),
  );
  assertMaskedIdentities(s5, vocab, "m1_before_close");
  assert.equal(s5.masked_tokens[0].allowed, false);
  assert.equal(s5.masked_tokens[5].allowed, false); // ,"extra":1
  assert.equal(s5.masked_tokens[6].allowed, true); // }

  const s6 = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"code":"AB-12","priority":12}',
    vocabJson,
  );
  assert.equal(s6.ok, true);
  assert.equal(s6.accepted, true);
  assert.equal(s6.valid_prefix_len, 30);
  assert.equal(s6.is_complete, true);
  assertMaskedIdentities(s6, vocab, "m1_complete");
  assert.equal(
    s6.masked_tokens[0].allowed,
    true,
    'M3 bridge bug: expected <eos> (index 0) allowed=true when is_complete=true for array vocab_json starting with "<eos>"',
  );

  // Schema-mode parity check
  const schemaMode = callBridgeJson(
    mod.step_decode_playground,
    COMPOUND_M1_SCHEMA,
    "schema",
    '{"code":"AB-12","priority":12}',
    vocabJson,
  );
  assert.equal(schemaMode.ok, true);
  assert.equal(schemaMode.accepted, true);
  assert.equal(schemaMode.is_complete, true);

  // Adversarial rejections
  const badPat = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"code":"ab-12","priority":5}',
    vocabJson,
  );
  assert.equal(badPat.accepted, false);
  assert.equal(badPat.valid_prefix_len, 9);

  for (const bad of [
    '{"code":"AB-12","priority":0}',
    '{"code":"AB-12","priority":13}',
    '{"code":"AB-12","priority":5,"extra":1}',
  ]) {
    const r = callBridgeJson(mod.step_decode_playground, compiled.gbnf, "gbnf", bad, vocabJson);
    assert.ok(r.accepted === false || r.is_complete === false, `Expected rejection for ${bad}`);
  }

  // Conflicting allOf / non-CFG pattern returns structured compile error
  const badAllOf = callBridgeJson(
    mod.compile_schema_playground,
    JSON.stringify({
      allOf: [
        { type: "string", pattern: "^[a-z]+$" },
        { type: "string", pattern: "^[0-9]+$" },
      ],
    }),
  );
  assert.equal(badAllOf.ok, false);
  assert.ok(Array.isArray(badAllOf.errors) && badAllOf.errors.length >= 1);

  return { ok: true };
}

export async function test_e4_t3_playground_llama_and_diagnostics(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);

  const chessGbnf = readFixture(ctx, rootDir, "chess.gbnf");
  const japaneseGbnf = readFixture(ctx, rootDir, "japanese.gbnf");

  const cChess = callBridgeJson(mod.compile_gbnf_playground, chessGbnf);
  assert.equal(cChess.ok, true, `chess.gbnf compile failed: ${JSON.stringify(cChess)}`);
  const cJp = callBridgeJson(mod.compile_gbnf_playground, japaneseGbnf);
  assert.equal(cJp.ok, true, `japanese.gbnf compile failed: ${JSON.stringify(cJp)}`);

  // Chess turn-1 incomplete (EOS false) -> turn-2 complete (EOS true)
  const chessVocab = ["<eos>", "2. ", "Nf3 ", "Nc6\n", "Ze4 "];
  const chessTurn1 = callBridgeJson(
    mod.step_decode_playground,
    chessGbnf,
    "gbnf",
    "1. e4 e5\n",
    JSON.stringify(chessVocab),
  );
  assert.equal(chessTurn1.ok, true);
  assert.equal(chessTurn1.accepted, true);
  assert.equal(chessTurn1.is_complete, false);
  assertMaskedIdentities(chessTurn1, chessVocab, "chess_turn1");
  assert.equal(chessTurn1.masked_tokens[0].allowed, false);
  assert.equal(chessTurn1.masked_tokens[1].allowed, true);
  assert.equal(chessTurn1.masked_tokens[4].allowed, false);

  const chessTurn2 = callBridgeJson(
    mod.step_decode_playground,
    chessGbnf,
    "gbnf",
    "1. e4 e5\n2. Nf3 Nc6\n",
    JSON.stringify(chessVocab),
  );
  assert.equal(chessTurn2.ok, true);
  assert.equal(chessTurn2.accepted, true);
  assert.equal(chessTurn2.is_complete, true);
  assert.equal(
    chessTurn2.masked_tokens[0].allowed,
    true,
    'M3 bridge bug: expected <eos> (index 0) allowed=true when is_complete=true for array vocab_json starting with "<eos>"',
  );

  // Japanese UTF-8 stepping & masking
  const jpVocab = ["<eos>", "日本語", "東京", " ", "café", "🚀"];
  const jpInit = callBridgeJson(
    mod.step_decode_playground,
    japaneseGbnf,
    "gbnf",
    "",
    JSON.stringify(jpVocab),
  );
  assert.equal(jpInit.ok, true);
  assert.equal(jpInit.accepted, true);
  assert.equal(jpInit.is_complete, false);
  assert.ok(coversCp(jpInit.allowed_ranges, 0x3042)); // 'あ'
  assert.ok(!coversCp(jpInit.allowed_ranges, 97)); // 'a'
  assertMaskedIdentities(jpInit, jpVocab, "jp_init");
  assert.equal(jpInit.masked_tokens[0].allowed, false);
  assert.equal(jpInit.masked_tokens[1].allowed, true);
  assert.equal(jpInit.masked_tokens[3].allowed, false);
  assert.equal(jpInit.masked_tokens[4].allowed, false);
  assert.equal(jpInit.masked_tokens[5].allowed, false);

  const jpMid = callBridgeJson(
    mod.step_decode_playground,
    japaneseGbnf,
    "gbnf",
    "日本語",
    JSON.stringify(jpVocab),
  );
  assert.equal(jpMid.ok, true);
  assert.equal(jpMid.accepted, true);
  assert.equal(jpMid.is_complete, true);
  assert.equal(jpMid.masked_tokens[0].allowed, true);
  assert.equal(jpMid.masked_tokens[2].allowed, true);
  assert.equal(jpMid.masked_tokens[3].allowed, true);
  assert.equal(jpMid.masked_tokens[4].allowed, false);

  const jpBad = callBridgeJson(
    mod.step_decode_playground,
    japaneseGbnf,
    "gbnf",
    "日本語 🚀",
    JSON.stringify(jpVocab),
  );
  assert.equal(jpBad.ok, true);
  assert.equal(jpBad.accepted, false);
  assert.equal(jpBad.valid_prefix_len, 4);

  // LeftRecursion & UndefinedRule diagnostics with accurate line/col
  const lrRes = callBridgeJson(
    mod.compile_gbnf_playground,
    'root ::= expr\nws ::= [ ]*\nexpr ::= expr "+" "1" | "1"',
  );
  assert.equal(lrRes.ok, false);
  const lrErr = (lrRes.errors ?? []).find((e) => /LeftRecursion/i.test(String(e.code ?? "")));
  assert.ok(lrErr, `Expected LeftRecursion error, got ${JSON.stringify(lrRes.errors)}`);
  assert.equal(String(lrErr.severity).toLowerCase(), "error");
  assert.equal(lrErr.rule, "expr");
  assert.equal(lrErr.line, 3);
  assert.ok(typeof lrErr.col === "number" && lrErr.col >= 1);

  const undefRes = callBridgeJson(mod.compile_gbnf_playground, 'root ::= "a" missing_rule');
  assert.equal(undefRes.ok, false);
  const undefErr = (undefRes.errors ?? []).find((e) =>
    /UndefinedRule/i.test(String(e.code ?? "")),
  );
  assert.ok(undefErr, `Expected UndefinedRule error, got ${JSON.stringify(undefRes.errors)}`);
  assert.equal(undefErr.rule, "root");
  assert.equal(undefErr.line, 1);
  assert.ok(typeof undefErr.col === "number" && undefErr.col >= 1);
  assert.ok(String(undefErr.message ?? "").includes("missing_rule"));

  return { ok: true };
}

export async function test_e4_t3_cli_m1_and_llama_workflow(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const timeoutMs = args.timeoutMs ?? 180000;
  const cGbnf = readFixture(ctx, rootDir, "c.gbnf");
  const arithGbnf = readFixture(ctx, rootDir, "arithmetic.gbnf");

  await withIsolatedTargetDir(args, async (tmpTarget) => {
    const runCmd = (cmdArgs) =>
      ctx.runCmd(ctx.moonBin, ["run", "-q", "--target-dir", tmpTarget, ...cmdArgs], {
        cwd: rootDir,
        timeoutMs,
      });

    // 1. cmd schema on compound M1 schema
    const schemaRes = runCmd(["cmd", "--", "schema", COMPOUND_M1_SCHEMA]);
    assert.equal(
      schemaRes.code,
      0,
      `cmd schema failed:\n${schemaRes.stdout}\n${schemaRes.stderr}`,
    );
    assert.ok(
      !schemaRes.stdout.includes("=== moon-gbnf Demo"),
      `M4 pending: cmd schema fell back to static demo banner:\n${schemaRes.stdout}`,
    );
    const compiledGbnf = extractGbnfFromSchemaOutput(schemaRes.stdout);

    // 2. cmd validate positive & negative (LeftRecursion)
    const valOk = runCmd(["cmd", "--", "validate", compiledGbnf]);
    assertPositiveCliStatus(valOk, "validate_compiled_schema", /\b(valid|ok|pass|passed)\b/i);

    const valLr = runCmd(["cmd", "--", "validate", 'root ::= root "x" | "y"']);
    assert.notEqual(valLr.code, 0, "cmd validate must exit non-zero on LeftRecursion");
    assert.ok(
      /(LeftRecursion|left recursion)/i.test(`${valLr.stdout}\n${valLr.stderr}`),
      `Expected LeftRecursion diagnostic:\n${valLr.stdout}\n${valLr.stderr}`,
    );

    // 3. cmd decode positive (wasm-gc + native parity) & adversarial M1 rejections
    const validPayload = '{"code":"AB-12","priority":12}';
    const decOk = runCmd(["cmd", "--", "decode", compiledGbnf, validPayload]);
    assertPositiveCliStatus(decOk, "decode_valid_m1", /\b(accept|accepted|true|valid|ok)\b/i);

    const decNative = runCmd([
      "--target",
      "native",
      "cmd",
      "--",
      "decode",
      compiledGbnf,
      validPayload,
    ]);
    assertPositiveCliStatus(
      decNative,
      "decode_valid_m1_native",
      /\b(accept|accepted|true|valid|ok)\b/i,
    );

    for (const [label, bad] of [
      ["bad_pattern", '{"code":"ab-12","priority":5}'],
      ["below_min", '{"code":"AB-12","priority":0}'],
      ["above_max", '{"code":"AB-12","priority":13}'],
      ["extra_prop", '{"code":"AB-12","priority":5,"extra":1}'],
      ["incomplete", '{"code":"AB-12"'],
    ]) {
      assertNegativeCliDecode(runCmd(["cmd", "--", "decode", compiledGbnf, bad]), label);
    }

    // 4. llama.cpp c.gbnf & arithmetic.gbnf CLI validate + decode
    assertPositiveCliStatus(
      runCmd(["cmd", "--", "validate", cGbnf]),
      "validate_c_gbnf",
      /\b(valid|ok|pass|passed)\b/i,
    );
    assertPositiveCliStatus(
      runCmd(["cmd", "--", "validate", arithGbnf]),
      "validate_arith_gbnf",
      /\b(valid|ok|pass|passed)\b/i,
    );
    assertPositiveCliStatus(
      runCmd(["cmd", "--", "decode", cGbnf, "int main(){return 0;}"]),
      "decode_c_valid",
      /\b(accept|accepted|true|valid|ok)\b/i,
    );
    assertNegativeCliDecode(
      runCmd(["cmd", "--", "decode", cGbnf, "int main(){int x=1;}"]),
      "decode_c_bad_ws",
    );
    assertPositiveCliStatus(
      runCmd(["cmd", "--", "decode", arithGbnf, "1 +2 = 3\n"]),
      "decode_arith_valid",
      /\b(accept|accepted|true|valid|ok)\b/i,
    );
    assertNegativeCliDecode(
      runCmd(["cmd", "--", "decode", arithGbnf, "1 + 2 = 3\n"]),
      "decode_arith_bad_ws",
    );

    // 5. F6 demo & F7 bench CLI checks
    const demoRes = runCmd(["cmd", "--", "demo"]);
    assert.equal(demoRes.code, 0, `cmd demo failed:\n${demoRes.stdout}\n${demoRes.stderr}`);
    assert.ok(
      demoRes.stdout.includes("[ACCEPT]") &&
        demoRes.stdout.includes("[REJECT]") &&
        /(allowed|token|id)/i.test(demoRes.stdout),
      `cmd demo missing [ACCEPT]/[REJECT]/allowed IDs:\n${demoRes.stdout}`,
    );

    const benchRes = runCmd(["cmd", "--", "bench"]);
    assert.equal(benchRes.code, 0, `cmd bench failed:\n${benchRes.stdout}\n${benchRes.stderr}`);
    assert.ok(
      !benchRes.stdout.includes("=== moon-gbnf Demo"),
      `M2 pending: cmd bench fell back to static demo banner:\n${benchRes.stdout}`,
    );
    const bm = extractBenchMetrics(benchRes.stdout);
    assert.ok(bm.has32k && bm.has64k && bm.has128k, "cmd bench missing 32k/64k/128k metrics");
    assert.ok(!bm.hasNaNOrInf, "cmd bench emitted NaN/Infinity");
    assert.ok(
      bm.numbers.length >= 3 && bm.numbers.every((n) => Number.isFinite(n) && n > 0),
      `cmd bench must emit positive numeric metrics, got ${JSON.stringify(bm.numbers)}`,
    );
  });

  return { ok: true };
}

export async function test_e4_t3_bench_readme_ci_package_consistency(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const timeoutMs = args.timeoutMs ?? 180000;

  await withIsolatedTargetDir(args, async (tmpTarget) => {
    // 1. fmt, +missing_doc check, zero-FFI scan
    const fmtRes = ctx.runCmd(ctx.moonBin, ["fmt", "--check"], { cwd: rootDir, timeoutMs });
    assert.equal(fmtRes.code, 0, `moon fmt --check failed:\n${fmtRes.stdout}\n${fmtRes.stderr}`);

    const checkRes = ctx.runCmd(
      ctx.moonBin,
      ["check", "--deny-warn", "--warn-list", "+missing_doc", "--no-mbti", "--target-dir", tmpTarget],
      { cwd: rootDir, timeoutMs },
    );
    assert.equal(
      checkRes.code,
      0,
      `moon check --deny-warn +missing_doc failed:\n${checkRes.stdout}\n${checkRes.stderr}`,
    );

    for (const full of walkNonE2eFiles(rootDir, [".mbt"])) {
      const stripped = stripMoonBitCommentsAndStrings(fs.readFileSync(full, "utf8"));
      assert.ok(
        !/\bextern\b/.test(stripped),
        `FFI extern declaration found in ${path.relative(rootDir, full)}`,
      );
    }

    // 2. Multi-target builds (wasm-gc, native, js + node --check)
    for (const tgt of ["wasm-gc", "native", "js"]) {
      const b = ctx.runCmd(
        ctx.moonBin,
        ["build", "--target", tgt, "--target-dir", tmpTarget],
        { cwd: rootDir, timeoutMs },
      );
      assert.equal(b.code, 0, `moon build --target ${tgt} failed:\n${b.stdout}\n${b.stderr}`);
    }
    const wasmArt = findArtifactUnder(path.join(tmpTarget, "wasm-gc"), ".wasm");
    assert.ok(wasmArt, `Missing built .wasm artifact under ${tmpTarget}/wasm-gc`);
    const nativeArt = findArtifactUnder(path.join(tmpTarget, "native"), ".exe");
    assert.ok(nativeArt, `Missing built .exe native artifact under ${tmpTarget}/native`);
    const jsArt = findArtifactUnder(path.join(tmpTarget, "js"), ".js");
    assert.ok(jsArt, `Missing built .js artifact under ${tmpTarget}/js`);
    const nodeChk = ctx.runCmd(ctx.nodeBin, ["--check", jsArt], { cwd: rootDir, timeoutMs });
    assert.equal(nodeChk.code, 0, `node --check failed on ${jsArt}:\n${nodeChk.stderr}`);

    // 3. moon package --list & ZIP 1:1 parity + symlink/metadata/license checks
    const listRes = ctx.runCmd(
      ctx.moonBin,
      ["package", "--list", "--target-dir", tmpTarget],
      { cwd: rootDir, timeoutMs },
    );
    assert.equal(listRes.code, 0, `moon package --list failed:\n${listRes.stderr}`);
    const listed = parseMoonPackageList(`${listRes.stdout}\n${listRes.stderr}`)
      .files.filter((f) => !f.startsWith("Warning:"))
      .sort();
    const leaked = listed.filter(
      (f) => /^e2e(?:\/|$)/.test(f) || /(?:^|\/)(?:\.agents|_build|\.mooncakes|target|node_modules)(?:\/|$)/.test(f),
    );
    assert.equal(leaked.length, 0, `Excluded path(s) in package list: ${leaked.join(", ")}`);

    const pkgRes = ctx.runCmd(
      ctx.moonBin,
      ["package", "--target-dir", tmpTarget],
      { cwd: rootDir, timeoutMs },
    );
    assert.equal(pkgRes.code, 0, `moon package failed:\n${pkgRes.stderr}`);
    const zipPath = parseMoonPackageList(`${pkgRes.stdout}\n${pkgRes.stderr}`).packageTo;
    assert.ok(zipPath && fs.existsSync(zipPath), "Missing generated package ZIP");

    const parsedMod = parseMoonMod(fs.readFileSync(path.join(rootDir, "moon.mod"), "utf8"));
    const modCheck = validateMoonModMetadata(parsedMod, rootDir);
    assert.ok(modCheck.ok, `moon.mod metadata invalid: ${modCheck.errors.join("; ")}`);
    assert.equal(
      path.basename(zipPath),
      `${parsedMod.name.replace("/", "-")}-${parsedMod.version}.zip`,
    );

    const zipInfo = inspectZipArchive(fs.readFileSync(zipPath));
    assert.deepEqual(
      zipInfo.entries.map((e) => e.name).sort(),
      listed,
      "ZIP entries mismatch moon package --list",
    );
    for (const entry of zipInfo.entries) {
      assert.equal(entry.isSymlink, false, `ZIP contains symlink: ${entry.name}`);
      assert.ok(!entry.name.startsWith("/") && !entry.name.split("/").includes(".."));
      if (
        ["LICENSE", "NOTICE", "THIRD_PARTY_LICENSES.md", "licenses/LICENSE-llama.cpp-MIT.txt", "moon.mod", "README.md"].includes(
          entry.name,
        )
      ) {
        assert.ok(entry.uncompressedSize > 0, `Empty ZIP entry: ${entry.name}`);
      }
    }

    const licCheck = validateLicenseSuite(rootDir);
    assert.ok(licCheck.ok, `License suite failed: ${licCheck.errors.join("; ")}`);

    const e2eModPath = path.join(rootDir, "e2e", "moon.mod");
    if (fs.existsSync(e2eModPath)) {
      assert.ok(
        fs.readFileSync(e2eModPath, "utf8").includes(`${parsedMod.name}@${parsedMod.version}`),
        "e2e/moon.mod dependency version out of sync with root moon.mod",
      );
    }

    // 4. CI workflow & RELEASE checklist
    const ciPath = path.join(rootDir, ".github", "workflows", "ci.yml");
    assert.ok(fs.existsSync(ciPath), "M4 pending: missing .github/workflows/ci.yml");
    const ciCheck = validateCiWorkflow(fs.readFileSync(ciPath, "utf8"), {
      requireCoverage: true,
      requireTriggers: true,
    });
    assert.ok(
      ciCheck.ok,
      `M4 pending: .github/workflows/ci.yml incomplete/non-strict. Missing=[${ciCheck.missing.join(", ")}] Failures=[${ciCheck.failures.join(", ")}]`,
    );

    const releasePath = path.join(rootDir, "RELEASE.md");
    const readmeText = fs.readFileSync(path.join(rootDir, "README.md"), "utf8");
    const checklistSrc = fs.existsSync(releasePath)
      ? fs.readFileSync(releasePath, "utf8")
      : /mooncakes\.io/i.test(readmeText) && /\bmoon\s+publish\b/.test(readmeText)
        ? readmeText
        : "";
    assert.ok(
      checklistSrc.length > 0,
      "M4 pending: neither RELEASE.md nor a mooncakes.io publish checklist in README.md exists",
    );
    const relCheck = validateReleaseChecklist(checklistSrc);
    assert.ok(
      relCheck.ok,
      `Release checklist invalid. Missing=[${relCheck.missing.join(", ")}] Bypasses=[${relCheck.bypasses.join(", ")}]`,
    );

    // 5. cmd bench & README benchmark table consistency
    const benchRes = ctx.runCmd(
      ctx.moonBin,
      ["run", "-q", "--target-dir", tmpTarget, "cmd", "--", "bench"],
      { cwd: rootDir, timeoutMs },
    );
    assert.equal(benchRes.code, 0, `cmd bench failed:\n${benchRes.stderr}`);
    assert.ok(
      !benchRes.stdout.includes("=== moon-gbnf Demo"),
      "M2 pending: cmd bench fell back to static demo banner",
    );
    const cliMetrics = extractBenchMetrics(benchRes.stdout);
    assert.ok(
      cliMetrics.has32k && cliMetrics.has64k && cliMetrics.has128k && !cliMetrics.hasNaNOrInf,
      "cmd bench output missing 32k/64k/128k or emitted NaN/Infinity",
    );

    const table = parseBenchmarkTable(readmeText);
    assert.ok(
      table.hasTable && table.rows.length >= 3,
      "M2 pending: README.md missing benchmark table with >=3 rows",
    );
    const rowStrings = table.rows.map((r) => r.join(" | "));
    assert.ok(
      rowStrings.some((r) => /\b(?:32,?768|32k)\b/i.test(r)) &&
        rowStrings.some((r) => /\b(?:65,?536|64k)\b/i.test(r)) &&
        rowStrings.some((r) => /\b(?:128,?000|128k)\b/i.test(r)),
      "README.md benchmark table missing 32k/64k/128k rows",
    );
  });

  return { ok: true };
}

// ============================================================================
// Tier 4 Node.js Real-World Workflow (E4-T4-06: Scenario 6)
// ============================================================================

export async function test_e4_t4_playground_cli_ci_release_e2e(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const timeoutMs = args.timeoutMs ?? 180000;

  // 1. Static Playground UI & GitHub Pages workflow
  assertPlaygroundUiReady(rootDir);

  // 2. Playground ESM bridge + LeftRecursion/UndefinedRule spans + schema compile + char-by-char decode
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);

  const lrRes = callBridgeJson(
    mod.compile_gbnf_playground,
    'root ::= expr\nws ::= [ ]*\nexpr ::= expr "+" "1" | "1"',
  );
  assert.equal(lrRes.ok, false);
  const lrErr = (lrRes.errors ?? []).find((e) => /LeftRecursion/i.test(String(e.code ?? "")));
  assert.ok(lrErr && lrErr.rule === "expr" && lrErr.line === 3 && lrErr.col >= 1);

  const undefRes = callBridgeJson(mod.compile_gbnf_playground, 'root ::= "{" missing_val "}"');
  assert.equal(undefRes.ok, false);
  const undefErr = (undefRes.errors ?? []).find((e) =>
    /UndefinedRule/i.test(String(e.code ?? "")),
  );
  assert.ok(
    undefErr &&
      undefErr.rule === "root" &&
      undefErr.line === 1 &&
      undefErr.col >= 1 &&
      String(undefErr.message ?? "").includes("missing_val"),
  );

  const scenarioSchema = JSON.stringify({
    type: "object",
    properties: {
      action: { enum: ["search", "calc"] },
      limit: { type: "integer", minimum: 1, maximum: 50 },
      tag: { type: "string", pattern: "^[a-z]{2,4}$" },
    },
    required: ["action", "limit", "tag"],
    additionalProperties: false,
  });

  const compiled = callBridgeJson(mod.compile_schema_playground, scenarioSchema);
  assert.equal(compiled.ok, true);
  assert.ok(typeof compiled.gbnf === "string" && compiled.gbnf.includes("root ::="));
  assert.equal(callBridgeJson(mod.compile_gbnf_playground, compiled.gbnf).ok, true);

  const customTokens = [
    "<eos>",
    '{"action":"',
    "search",
    "delete",
    "25",
    "99",
    "go",
    "BAD",
    "}",
  ];
  const extraVocab = ctx.vocab.buildVocab(32).filter((t) => !customTokens.includes(t));
  const vocab = [...customTokens, ...extraVocab];
  const vocabJson = JSON.stringify(vocab);

  const p0 = callBridgeJson(mod.step_decode_playground, compiled.gbnf, "gbnf", "", vocabJson);
  assert.equal(p0.ok, true);
  assert.equal(p0.accepted, true);
  assert.equal(p0.is_complete, false);
  assert.ok(coversCp(p0.allowed_ranges, 123)); // '{'
  assert.ok(String(p0.next_chars_preview ?? "").includes("{"));
  assertMaskedIdentities(p0, vocab, "s6_p0");
  assert.equal(p0.masked_tokens[0].allowed, false);
  assert.equal(p0.masked_tokens[1].allowed, true);

  const p1 = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"action":"',
    vocabJson,
  );
  assert.equal(p1.accepted, true);
  assert.equal(p1.is_complete, false);
  assert.ok(coversCp(p1.allowed_ranges, 115) && coversCp(p1.allowed_ranges, 99)); // 's','c'
  assert.ok(!coversCp(p1.allowed_ranges, 100)); // 'd'
  assertMaskedIdentities(p1, vocab, "s6_p1");
  assert.equal(p1.masked_tokens[2].allowed, true); // "search"
  assert.equal(p1.masked_tokens[3].allowed, false); // "delete"

  const p2 = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"action":"search","limit":',
    vocabJson,
  );
  assert.equal(p2.accepted, true);
  assert.equal(p2.is_complete, false);
  assert.ok(coversCp(p2.allowed_ranges, 49) && coversCp(p2.allowed_ranges, 53)); // '1','5'
  assert.ok(!coversCp(p2.allowed_ranges, 48) && !coversCp(p2.allowed_ranges, 45)); // '0','-'
  assert.equal(p2.masked_tokens[4].allowed, true); // "25"
  assert.equal(p2.masked_tokens[5].allowed, false); // "99"

  const p3 = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"action":"search","limit":25,"tag":"go',
    vocabJson,
  );
  assert.equal(p3.accepted, true);
  assert.equal(p3.is_complete, false);
  assert.ok(coversCp(p3.allowed_ranges, 97) && coversCp(p3.allowed_ranges, 34)); // 'a','"'
  assert.ok(!coversCp(p3.allowed_ranges, 65)); // 'A'

  const p4 = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"action":"search","limit":25,"tag":"go"}',
    vocabJson,
  );
  assert.equal(p4.ok, true);
  assert.equal(p4.accepted, true);
  assert.equal(p4.is_complete, true);
  assertMaskedIdentities(p4, vocab, "s6_p4");
  assert.equal(
    p4.masked_tokens[0].allowed,
    true,
    'M3 bridge bug: expected <eos> (index 0) allowed=true when is_complete=true for array vocab_json starting with "<eos>"',
  );

  const pBad = callBridgeJson(
    mod.step_decode_playground,
    compiled.gbnf,
    "gbnf",
    '{"action":"search","limit":25,"tag":"BAD"}',
    vocabJson,
  );
  assert.equal(pBad.accepted, false);
  assert.equal(pBad.valid_prefix_len, 37);

  // 3. CLI round-trip on the exact same schema
  await withIsolatedTargetDir(args, async (tmpTarget) => {
    const runCmd = (cmdArgs) =>
      ctx.runCmd(ctx.moonBin, ["run", "-q", "--target-dir", tmpTarget, ...cmdArgs], {
        cwd: rootDir,
        timeoutMs,
      });

    const cliSchema = runCmd(["cmd", "--", "schema", scenarioSchema]);
    assert.equal(cliSchema.code, 0, `cmd schema failed:\n${cliSchema.stderr}`);
    assert.ok(!cliSchema.stdout.includes("=== moon-gbnf Demo"), "M4 pending: cmd schema demo fallback");
    const cliGbnf = extractGbnfFromSchemaOutput(cliSchema.stdout);

    assertPositiveCliStatus(
      runCmd(["cmd", "--", "validate", cliGbnf]),
      "s6_cli_validate",
      /\b(valid|ok|pass|passed)\b/i,
    );
    assertPositiveCliStatus(
      runCmd(["cmd", "--", "decode", cliGbnf, '{"action":"search","limit":25,"tag":"go"}']),
      "s6_cli_decode_ok",
      /\b(accept|accepted|true|valid|ok)\b/i,
    );
    assertNegativeCliDecode(
      runCmd(["cmd", "--", "decode", cliGbnf, '{"action":"search","limit":99,"tag":"go"}']),
      "s6_cli_decode_reject",
    );

    // 4. Packaging, License, README, CI & Release checklist
    const listRes = ctx.runCmd(
      ctx.moonBin,
      ["package", "--list", "--target-dir", tmpTarget],
      { cwd: rootDir, timeoutMs },
    );
    assert.equal(listRes.code, 0);
    const listed = parseMoonPackageList(`${listRes.stdout}\n${listRes.stderr}`)
      .files.filter((f) => !f.startsWith("Warning:"))
      .sort();
    assert.equal(
      listed.filter((f) => /^e2e(?:\/|$)/.test(f) || f.includes("_build/")).length,
      0,
    );

    const pkgRes = ctx.runCmd(
      ctx.moonBin,
      ["package", "--target-dir", tmpTarget],
      { cwd: rootDir, timeoutMs },
    );
    assert.equal(pkgRes.code, 0);
    const zipPath = parseMoonPackageList(`${pkgRes.stdout}\n${pkgRes.stderr}`).packageTo;
    const zipInfo = inspectZipArchive(fs.readFileSync(zipPath));
    assert.deepEqual(zipInfo.entries.map((e) => e.name).sort(), listed);
    assert.ok(zipInfo.entries.every((e) => !e.isSymlink));
  });

  const lic = validateLicenseSuite(rootDir);
  assert.ok(lic.ok, `License suite failed: ${lic.errors.join("; ")}`);

  const readme = fs.readFileSync(path.join(rootDir, "README.md"), "utf8");
  assert.ok(/eprogressing\.github\.io\/moon-gbnf/i.test(readme), "README missing Playground URL");
  for (const sub of ["validate", "schema", "decode"]) {
    assert.ok(new RegExp(`\\b${sub}\\b`).test(readme), `README missing CLI doc for ${sub}`);
  }
  assert.ok(parseBenchmarkTable(readme).hasTable, "README missing benchmark table");

  const ciPath = path.join(rootDir, ".github", "workflows", "ci.yml");
  assert.ok(fs.existsSync(ciPath), "M4 pending: missing ci.yml");
  const ci = validateCiWorkflow(fs.readFileSync(ciPath, "utf8"), {
    requireCoverage: true,
    requireTriggers: true,
  });
  assert.ok(ci.ok, `M4 pending: ci.yml incomplete: ${ci.missing.concat(ci.failures).join(", ")}`);

  const releasePath = path.join(rootDir, "RELEASE.md");
  const checklist = fs.existsSync(releasePath) ? fs.readFileSync(releasePath, "utf8") : readme;
  const rel = validateReleaseChecklist(checklist);
  assert.ok(rel.ok, `Release checklist invalid: ${rel.missing.concat(rel.bypasses).join(", ")}`);

  return { ok: true };
}
