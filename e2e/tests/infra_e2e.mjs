// Copyright 2026 eprogressing
//
// Original JavaScript E2E infrastructure tests in this file are licensed under
// the Apache License, Version 2.0 (see LICENSE and NOTICE).

import fs from "node:fs";
import path from "node:path";
import assert from "node:assert/strict";

const FIXTURE_NAMES = [
  "arithmetic",
  "c",
  "chess",
  "english",
  "japanese",
  "json",
  "json_arr",
  "list",
];

function stripGbnfHeader(content) {
  const lines = content.split("\n");
  let idx = 0;
  while (idx < lines.length && lines[idx].startsWith("#")) {
    idx += 1;
  }
  if (idx < lines.length && lines[idx] === "") {
    idx += 1;
  }
  return lines.slice(idx).join("\n");
}

function extractMbtMultilineFixture(mbtContent, fnName) {
  const fnMarker = `pub fn ${fnName}() -> String {`;
  const start = mbtContent.indexOf(fnMarker);
  assert.ok(start !== -1, `Could not find ${fnName} in fixtures.mbt`);
  const end = mbtContent.indexOf("\n}\n", start);
  const block = end === -1 ? mbtContent.slice(start) : mbtContent.slice(start, end);
  const bodyLines = [];
  for (const line of block.split("\n")) {
    const idx = line.indexOf("#|");
    if (idx !== -1) {
      bodyLines.push(line.slice(idx + 2));
    }
  }
  return `${bodyLines.join("\n")}\n`;
}

export async function test_root_isolation_and_package_list(ctx) {
  const checkRes = ctx.runCmd(ctx.moonBin, ["check"], { cwd: ctx.repoRoot });
  assert.equal(checkRes.code, 0, `root moon check failed:\n${checkRes.stdout}\n${checkRes.stderr}`);

  const testRes = ctx.runCmd(ctx.moonBin, ["test"], { cwd: ctx.repoRoot });
  assert.equal(testRes.code, 0, `root moon test failed:\n${testRes.stdout}\n${testRes.stderr}`);
  assert.ok(
    !/eprogressing\/moon-gbnf-e2e/.test(testRes.stdout + testRes.stderr),
    `root moon test executed e2e module unexpectedly:\n${testRes.stdout}`,
  );
  assert.ok(
    /failed:\s*0\b/.test(testRes.stdout),
    `expected 0 failures in root moon test:\n${testRes.stdout}`,
  );

  const pkgListRes = ctx.runCmd(ctx.moonBin, ["package", "--list"], { cwd: ctx.repoRoot });
  assert.equal(
    pkgListRes.code,
    0,
    `root moon package --list failed:\n${pkgListRes.stdout}\n${pkgListRes.stderr}`,
  );
  const listedLines = pkgListRes.stdout.split(/\r?\n/).filter((l) => l.startsWith("e2e/"));
  assert.equal(
    listedLines.length,
    0,
    `e2e/ leaked into root moon package --list:\n${listedLines.join("\n")}`,
  );

  return { ok: true, details: { rootTestSummary: testRes.stdout.trim().split(/\r?\n/).pop() } };
}

function fnv1aVocab(vocab) {
  let h = 0x811c9dc5 >>> 0;
  for (const s of vocab) {
    for (const ch of s) {
      const cp = ch.codePointAt(0) >>> 0;
      h = (h ^ (cp & 0xff)) >>> 0;
      h = Math.imul(h, 0x01000193) >>> 0;
      h = (h ^ ((cp >>> 8) & 0xff)) >>> 0;
      h = Math.imul(h, 0x01000193) >>> 0;
      h = (h ^ ((cp >>> 16) & 0xff)) >>> 0;
      h = Math.imul(h, 0x01000193) >>> 0;
    }
    h = (h ^ 0xff) >>> 0;
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h >>> 0;
}

export async function test_vocab_invariants_and_parity(ctx) {
  const expectedHashes = new Map([
    [32768, 0x30c85600],
    [65536, 0x95b9870a],
    [128000, 0xa5c5e0b6],
  ]);
  for (const size of [32768, 65536, 128000]) {
    const vocab = ctx.vocab.buildVocab(size);
    ctx.vocab.assertVocabInvariants(vocab, size);
    assert.equal(
      fnv1aVocab(vocab),
      expectedHashes.get(size),
      `FNV-1a checksum mismatch for JS buildVocab(${size})`,
    );
  }

  // Verify sample tokens match MoonBit build_vocab(32768) 1:1
  const v32Js = ctx.vocab.buildVocab(32768);
  assert.equal(v32Js[0], "<eos>");
  assert.equal(v32Js[16], "!");
  assert.equal(v32Js[111], "[]");
  assert.equal(v32Js[1167], "café");
  assert.equal(v32Js[10000], "中fy/kzé");
  assert.equal(v32Js[32767], "-ih0zé");

  // Run MoonBit harness vocab parity test (E1-INFRA-03) and check +missing_doc
  const harnessCheck = ctx.runCmd(
    ctx.moonBin,
    ["-C", "e2e", "check", "-d", "--warn-list", "+missing_doc", "harness"],
    { cwd: ctx.repoRoot },
  );
  assert.equal(
    harnessCheck.code,
    0,
    `e2e/harness moon check failed:\n${harnessCheck.stdout}\n${harnessCheck.stderr}`,
  );

  const mbtVocabTest = ctx.runCmd(
    ctx.moonBin,
    [
      "-C",
      "e2e",
      "test",
      "-p",
      "eprogressing/moon-gbnf-e2e/harness",
      "-f",
      "*E1-INFRA-03*",
      "-v",
    ],
    { cwd: ctx.repoRoot },
  );
  assert.equal(
    mbtVocabTest.code,
    0,
    `MoonBit E1-INFRA-03 vocab parity test failed:\n${mbtVocabTest.stdout}\n${mbtVocabTest.stderr}`,
  );
  assert.ok(
    mbtVocabTest.stdout.includes("E1-INFRA-03") && mbtVocabTest.stdout.includes("ok"),
    `Expected E1-INFRA-03 ok in MoonBit output:\n${mbtVocabTest.stdout}`,
  );

  return { ok: true, details: { sizesVerified: [32768, 65536, 128000] } };
}

export async function test_fixtures_attributions_and_parity(ctx) {
  const attrPath = path.join(ctx.fixturesDir, "LICENSE_ATTRIBUTIONS.md");
  assert.ok(fs.existsSync(attrPath), "Missing e2e/fixtures/LICENSE_ATTRIBUTIONS.md");
  const attrText = fs.readFileSync(attrPath, "utf8");
  for (const needle of [
    "ggml-org/llama.cpp",
    "Copyright (c) 2023-2026 The ggml authors",
    "MIT License",
    "LICENSE-llama.cpp-MIT.txt",
    "THIRD_PARTY_LICENSES.md",
  ]) {
    assert.ok(attrText.includes(needle), `LICENSE_ATTRIBUTIONS.md missing "${needle}"`);
  }

  const fixturesMbtPath = path.join(ctx.e2eDir, "harness", "fixtures.mbt");
  assert.ok(fs.existsSync(fixturesMbtPath), "Missing e2e/harness/fixtures.mbt");
  const fixturesMbtText = fs.readFileSync(fixturesMbtPath, "utf8");
  assert.ok(
    fixturesMbtText.includes("Copyright (c) 2023-2026 The ggml authors"),
    "fixtures.mbt missing MIT attribution header",
  );

  for (const name of FIXTURE_NAMES) {
    const gbnfPath = path.join(ctx.fixturesDir, `${name}.gbnf`);
    assert.ok(fs.existsSync(gbnfPath), `Missing fixture file e2e/fixtures/${name}.gbnf`);
    const raw = fs.readFileSync(gbnfPath, "utf8");
    for (const needle of [
      "ggml-org/llama.cpp",
      "Copyright (c) 2023-2026 The ggml authors",
      "licenses/LICENSE-llama.cpp-MIT.txt",
      "THIRD_PARTY_LICENSES.md",
      "LICENSE_ATTRIBUTIONS.md",
    ]) {
      assert.ok(raw.includes(needle), `${name}.gbnf missing attribution text "${needle}"`);
    }
    const stripped = stripGbnfHeader(raw);
    const fromMbt = extractMbtMultilineFixture(fixturesMbtText, `fixture_${name}`);
    assert.equal(
      stripped,
      fromMbt,
      `Byte-for-byte parity mismatch between e2e/fixtures/${name}.gbnf (header-stripped) and fixtures.mbt:fixture_${name}()`,
    );
  }

  return { ok: true, details: { fixturesVerified: FIXTURE_NAMES.length } };
}

export async function test_cli_and_runner_list_contract(ctx) {
  const cmdRes = ctx.runCmd(ctx.moonBin, ["run", "cmd"], { cwd: ctx.repoRoot });
  assert.equal(cmdRes.code, 0, `moon run cmd failed:\n${cmdRes.stdout}\n${cmdRes.stderr}`);
  assert.ok(
    cmdRes.stdout.includes("moon-gbnf Demo"),
    `unexpected moon run cmd output:\n${cmdRes.stdout}`,
  );
  assert.ok(
    cmdRes.stdout.includes("[ACCEPT]") && cmdRes.stdout.includes("[REJECT]"),
    `moon run cmd missing expected ACCEPT/REJECT demo output:\n${cmdRes.stdout}`,
  );

  const listRes = ctx.runCmd(
    ctx.nodeBin,
    [path.join(ctx.e2eDir, "run_e2e.mjs"), "--list", "--json"],
    { cwd: ctx.repoRoot },
  );
  assert.equal(listRes.code, 0, `run_e2e --list --json failed:\n${listRes.stderr}`);
  const parsed = JSON.parse(listRes.stdout);
  assert.equal(parsed.mode, "list");
  assert.ok(parsed.summary && typeof parsed.summary.total === "number" && parsed.summary.total >= 8);
  assert.ok(Array.isArray(parsed.tests) && parsed.tests.length === parsed.summary.total);

  return { ok: true, details: { listedCases: parsed.summary.total } };
}
