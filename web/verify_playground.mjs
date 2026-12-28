import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const repoRoot = path.resolve(__dirname, "..");

const REQUIRE_BROWSER = process.argv.includes("--require-browser");

function resolveBridgePath() {
  const candidates = [
    path.join(repoRoot, "web", "vendor", "playground_bridge.js"),
    path.join(
      repoRoot,
      "_build",
      "js",
      "release",
      "build",
      "playground_bridge",
      "playground_bridge.js",
    ),
    path.join(
      repoRoot,
      "_build",
      "js",
      "debug",
      "build",
      "playground_bridge",
      "playground_bridge.js",
    ),
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return p;
    }
  }
  throw new Error(
    "Compiled MoonBit bridge not found. Run 'moon build --target js --release' or 'node web/build.mjs' first.",
  );
}

function resolveStageDir() {
  const staged = path.join(repoRoot, "_build", "pages");
  if (fs.existsSync(path.join(staged, "index.html"))) {
    return staged;
  }
  throw new Error(
    "Staged site not found at _build/pages. Run 'node web/build.mjs --no-build --stage _build/pages' first.",
  );
}

async function runSuiteA(bridge) {
  console.log("[Suite A] Verifying MoonBit ESM bridge exports directly in Node...");
  assert.equal(typeof bridge.compile_gbnf_playground, "function");
  assert.equal(typeof bridge.compile_schema_playground, "function");
  assert.equal(typeof bridge.step_decode_playground, "function");
  assert.equal(typeof bridge.validate_draft2020_playground, "function");

  // A1: JSON Schema (pattern, allOf, integer min/max, additionalProperties)
  const validSchema = JSON.stringify({
    allOf: [
      {
        type: "object",
        properties: {
          code: { type: "string", pattern: "^[A-Z]{2}-[0-9]{3}$" },
        },
        required: ["code"],
      },
      {
        type: "object",
        properties: {
          port: { type: "integer", minimum: 1, maximum: 65535 },
        },
        required: ["port"],
      },
    ],
    properties: {
      code: true,
      port: true,
    },
    additionalProperties: false,
  });
  const schemaRes = JSON.parse(bridge.compile_schema_playground(validSchema));
  assert.equal(schemaRes.ok, true);
  assert.equal(schemaRes.errors.length, 0);
  assert.ok(schemaRes.rules.includes("root"));
  assert.ok(schemaRes.gbnf.includes("root ::="));

  // Unsupported regex backreference & lookahead
  for (const pat of ["(a)\\1", "(?=a)b"]) {
    const badPat = JSON.parse(
      bridge.compile_schema_playground(
        JSON.stringify({ type: "string", pattern: pat }),
      ),
    );
    assert.equal(badPat.ok, false);
    assert.ok(badPat.errors.length >= 1);
  }

  // Unsatisfiable integer bounds
  const badBounds = JSON.parse(
    bridge.compile_schema_playground(
      JSON.stringify({ type: "integer", minimum: 10, maximum: 5 }),
    ),
  );
  assert.equal(badBounds.ok, false);
  assert.ok(badBounds.errors.length >= 1);

  // Invalid JSON
  const badJson = JSON.parse(bridge.compile_schema_playground("{not-json"));
  assert.equal(badJson.ok, false);
  assert.equal(badJson.errors[0].code, "InvalidJson");

  // A2: GBNF compilation, static diagnostics, and parse errors
  const okGbnf = JSON.parse(
    bridge.compile_gbnf_playground('root ::= "ok" [0-9]+'),
  );
  assert.equal(okGbnf.ok, true);
  assert.equal(
    okGbnf.errors.filter((e) => e.severity === "error").length,
    0,
  );
  assert.ok(okGbnf.formatted.length > 0);
  assert.deepEqual(okGbnf.rules, ["root"]);

  const leftRec = JSON.parse(
    bridge.compile_gbnf_playground('root ::= a\na ::= a "x" | "y"'),
  );
  assert.equal(leftRec.ok, false);
  assert.ok(
    leftRec.errors.some(
      (e) =>
        e.code === "LeftRecursion" &&
        e.rule === "a" &&
        e.line === 2 &&
        e.col === 1,
    ),
  );

  const undefRule = JSON.parse(
    bridge.compile_gbnf_playground('root ::= "ok" missing_rule'),
  );
  assert.equal(undefRule.ok, false);
  assert.ok(
    undefRule.errors.some(
      (e) =>
        e.code === "UndefinedRule" &&
        e.rule === "root" &&
        e.line === 1 &&
        e.col === 1,
    ),
  );

  const unreach = JSON.parse(
    bridge.compile_gbnf_playground('root ::= "ok"\ndead ::= "x"'),
  );
  assert.equal(unreach.ok, true);
  assert.ok(
    unreach.errors.some(
      (e) =>
        e.code === "UnreachableRule" &&
        e.severity === "warning" &&
        e.rule === "dead" &&
        e.line === 2,
    ),
  );

  const parseErr = JSON.parse(
    bridge.compile_gbnf_playground('root ::= "unterminated'),
  );
  assert.equal(parseErr.ok, false);
  assert.ok(
    parseErr.errors.some(
      (e) => e.code === "ParseError" && e.line >= 1 && e.col >= 1,
    ),
  );

  // A3: Incremental char-by-char decoding & vocab masking
  const gbnf = 'root ::= "{\\"ok\\":" ("true" | "false") "}"';
  const vocab = JSON.stringify({
    tokens: ["<eos>", '{"ok":', "true", "false", "null", "}"],
    eos_token_id: 0,
  });

  const d0 = JSON.parse(
    bridge.step_decode_playground(gbnf, "gbnf", "", vocab),
  );
  assert.equal(d0.ok, true);
  assert.equal(d0.accepted, true);
  assert.equal(d0.valid_prefix_len, 0);
  assert.equal(d0.is_complete, false);
  assert.equal(d0.eos_token_id, 0);
  assert.ok(d0.allowed_ranges.some((r) => r.start <= 123 && 123 <= r.end));
  assert.deepEqual(d0.allowed_token_ids, [1]);

  const dMid = JSON.parse(
    bridge.step_decode_playground(gbnf, "gbnf", '{"ok":', vocab),
  );
  assert.equal(dMid.accepted, true);
  assert.equal(dMid.valid_prefix_len, 6);
  assert.equal(dMid.is_complete, false);
  assert.ok(dMid.next_chars_preview.includes("f"));
  assert.ok(dMid.next_chars_preview.includes("t"));
  assert.deepEqual(dMid.allowed_token_ids, [2, 3]);

  const dDone = JSON.parse(
    bridge.step_decode_playground(gbnf, "gbnf", '{"ok":true}', vocab),
  );
  assert.equal(dDone.accepted, true);
  assert.equal(dDone.valid_prefix_len, 11);
  assert.equal(dDone.is_complete, true);
  assert.deepEqual(dDone.allowed_token_ids, [0]);

  const dReject = JSON.parse(
    bridge.step_decode_playground(gbnf, "gbnf", '{"ok":nul', vocab),
  );
  assert.equal(dReject.ok, true);
  assert.equal(dReject.accepted, false);
  assert.equal(dReject.valid_prefix_len, 6);
  assert.equal(dReject.rejection_index, 6);
  assert.equal(dReject.is_complete, false);
  assert.ok(typeof dReject.error === "string" && dReject.error.length > 0);

  // Schema mode incremental decoding & bare array <eos> detection
  const schemaOk = JSON.parse(
    bridge.step_decode_playground(
      validSchema,
      "schema",
      '{"code":"AB-123","port":8080}',
      '["<eos>","{"]',
    ),
  );
  assert.equal(schemaOk.ok, true);
  assert.equal(schemaOk.accepted, true);
  assert.equal(schemaOk.is_complete, true);
  assert.equal(schemaOk.eos_token_id, 0);
  assert.ok(schemaOk.allowed_token_ids.includes(0));

  const schemaIncomplete = JSON.parse(
    bridge.step_decode_playground(
      validSchema,
      "schema",
      "",
      '["<eos>","{"]',
    ),
  );
  assert.equal(schemaIncomplete.ok, true);
  assert.equal(schemaIncomplete.accepted, true);
  assert.equal(schemaIncomplete.is_complete, false);
  assert.equal(schemaIncomplete.eos_token_id, 0);
  assert.ok(!schemaIncomplete.allowed_token_ids.includes(0));
  assert.deepEqual(schemaIncomplete.allowed_token_ids, [1]);

  const schemaNoEos = JSON.parse(
    bridge.step_decode_playground(
      validSchema,
      "schema",
      "",
      '["{","}"]',
    ),
  );
  assert.equal(schemaNoEos.ok, true);
  assert.equal(schemaNoEos.eos_token_id, -1);

  const schemaOmittedEos = JSON.parse(
    bridge.step_decode_playground(
      validSchema,
      "schema",
      '{"code":"AB-123","port":8080}',
      JSON.stringify({ tokens: ["{", "<eos>"] }),
    ),
  );
  assert.equal(schemaOmittedEos.ok, true);
  assert.equal(schemaOmittedEos.eos_token_id, 1);
  assert.deepEqual(schemaOmittedEos.allowed_token_ids, [1]);

  const schemaNullEos = JSON.parse(
    bridge.step_decode_playground(
      validSchema,
      "schema",
      '{"code":"AB-123","port":8080}',
      JSON.stringify({ tokens: ["<eos>", "{"], eos_token_id: null }),
    ),
  );
  assert.equal(schemaNullEos.ok, true);
  assert.equal(schemaNullEos.eos_token_id, -1);
  assert.deepEqual(schemaNullEos.allowed_token_ids, []);

  const schemaOverflowEos = JSON.parse(
    bridge.step_decode_playground(
      validSchema,
      "schema",
      "",
      JSON.stringify({ tokens: ["{"], eos_token_id: 2147483648 }),
    ),
  );
  assert.equal(schemaOverflowEos.ok, false);

  const schemaBad = JSON.parse(
    bridge.step_decode_playground(
      validSchema,
      "schema",
      '{"code":"ab-123"',
      "",
    ),
  );
  assert.equal(schemaBad.ok, true);
  assert.equal(schemaBad.accepted, false);
  assert.equal(schemaBad.valid_prefix_len, 15);
  assert.equal(schemaBad.decoder_mode, "layer2_stateful");

  // Regression P1-08: rejected full input ("[]x") MUST NOT expose prefix <eos> in allowed_token_ids
  const rejEos = JSON.parse(
    bridge.step_decode_playground(
      JSON.stringify({ type: "array", uniqueItems: true }),
      "schema",
      "[]x",
      '["<eos>","]"]',
    ),
  );
  assert.equal(rejEos.ok, true);
  assert.equal(rejEos.accepted, false);
  assert.equal(rejEos.is_complete, false);
  assert.equal(rejEos.prefix_is_complete, true);
  assert.ok(!rejEos.allowed_token_ids.includes(0));

  // A4: Layer 2 Draft 2020-12 validation, compile_schema_playground routing, and stateful stepping
  const l2UniqueSchema = JSON.stringify({
    type: "array",
    items: { type: "number", multipleOf: 0.25 },
    uniqueItems: true,
    minItems: 2,
  });
  const l2Compile = JSON.parse(bridge.compile_schema_playground(l2UniqueSchema));
  assert.equal(l2Compile.ok, false);
  assert.equal(l2Compile.layer2_supported, true);
  assert.equal(l2Compile.decoder_mode, "layer2_stateful");
  assert.ok(l2Compile.domain_gbnf.includes("root ::="));

  assert.equal(schemaRes.layer2_supported, true);
  assert.equal(schemaRes.decoder_mode, "layer2_stateful");
  assert.equal(badJson.layer2_supported, false);
  assert.equal(badJson.decoder_mode, "invalid");

  // validate_draft2020_playground
  const valOk = JSON.parse(
    bridge.validate_draft2020_playground(l2UniqueSchema, "[0.25,0.5]", false),
  );
  assert.equal(valOk.ok, true);
  assert.equal(valOk.valid, true);
  assert.equal(valOk.errors.length, 0);

  const valDup = JSON.parse(
    bridge.validate_draft2020_playground(l2UniqueSchema, "[0.25,0.25]", false),
  );
  assert.equal(valDup.ok, true);
  assert.equal(valDup.valid, false);
  assert.ok(valDup.errors.some((e) => e.keyword === "uniqueItems"));

  const emailSchema = JSON.stringify({ type: "string", format: "email" });
  const valEmailLoose = JSON.parse(
    bridge.validate_draft2020_playground(emailSchema, '"not-email"', false),
  );
  assert.equal(valEmailLoose.ok, true);
  assert.equal(valEmailLoose.valid, true);
  const valEmailStrict = JSON.parse(
    bridge.validate_draft2020_playground(emailSchema, '"not-email"', true),
  );
  assert.equal(valEmailStrict.ok, true);
  assert.equal(valEmailStrict.valid, false);
  assert.ok(valEmailStrict.errors.some((e) => e.keyword === "format"));

  // Layer 2 mid-stream pruning & vocab masking
  const l2Vocab = JSON.stringify({
    tokens: ["<eos>", "0.25]", "0.3]", "0.5]", "1.25]"],
    eos_token_id: 0,
  });
  const l2Mid = JSON.parse(
    bridge.step_decode_playground(l2UniqueSchema, "schema", "[0.25,", l2Vocab),
  );
  assert.equal(l2Mid.ok, true);
  assert.equal(l2Mid.accepted, true);
  assert.equal(l2Mid.is_complete, false);
  assert.equal(l2Mid.decoder_mode, "layer2_stateful");
  assert.deepEqual(l2Mid.allowed_token_ids, [3, 4]);

  const l2DupReject = JSON.parse(
    bridge.step_decode_playground(l2UniqueSchema, "schema", "[0.25,0.25]", l2Vocab),
  );
  assert.equal(l2DupReject.ok, true);
  assert.equal(l2DupReject.accepted, false);
  assert.equal(l2DupReject.decoder_mode, "layer2_stateful");
  assert.ok(typeof l2DupReject.layer2_error === "string" && l2DupReject.layer2_error.length > 0);

  // Layer 2 overlapping oneOf <eos> gating
  const oneOfSchema = JSON.stringify({
    type: "integer",
    oneOf: [{ multipleOf: 3 }, { multipleOf: 5 }],
  });
  const oneOf15 = JSON.parse(
    bridge.step_decode_playground(oneOfSchema, "schema", "15", '["<eos>","3"]'),
  );
  assert.equal(oneOf15.ok, true);
  assert.equal(oneOf15.accepted, true);
  assert.equal(oneOf15.is_complete, false);
  assert.equal(oneOf15.decoder_mode, "layer2_stateful");
  assert.ok(!oneOf15.allowed_token_ids.includes(0));
  assert.ok(typeof oneOf15.eos_block_reason === "string" && oneOf15.eos_block_reason.includes("oneOf"));

  const oneOf9 = JSON.parse(
    bridge.step_decode_playground(oneOfSchema, "schema", "9", '["<eos>","3"]'),
  );
  assert.equal(oneOf9.ok, true);
  assert.equal(oneOf9.is_complete, true);
  assert.ok(oneOf9.allowed_token_ids.includes(0));

  // Forced schema_layer2 & schema_strict_format modes
  const draft2020SimpleSchema = JSON.stringify({
    type: "object",
    properties: {
      code: { type: "string", pattern: "^[A-Z]{2}-[0-9]{3}$" },
      port: { type: "integer", minimum: 1, maximum: 65535 },
    },
    required: ["code", "port"],
    additionalProperties: false,
  });
  const forcedL2 = JSON.parse(
    bridge.step_decode_playground(
      draft2020SimpleSchema,
      "schema_layer2",
      '{"code":"AB-123","port":8080}',
      '["<eos>"]',
    ),
  );
  assert.equal(forcedL2.ok, true);
  assert.equal(forcedL2.decoder_mode, "layer2_stateful");
  assert.equal(forcedL2.is_complete, true);

  const strictFmtBad = JSON.parse(
    bridge.step_decode_playground(emailSchema, "schema_strict_format", '"bad"', '["<eos>"]'),
  );
  assert.equal(strictFmtBad.ok, true);
  assert.equal(strictFmtBad.decoder_mode, "layer2_stateful");
  assert.equal(strictFmtBad.is_complete, false);
  assert.deepEqual(strictFmtBad.allowed_token_ids, []);

  // Regression R4: Deep 2,000-level items schema must not throw RangeError in JS bridge
  const deepItemsSchema = '{"items":'.repeat(2000) + "true" + "}".repeat(2000);
  const deepCompile = JSON.parse(bridge.compile_schema_playground(deepItemsSchema));
  assert.equal(deepCompile.ok, false);
  assert.equal(deepCompile.layer2_supported, true);
  assert.equal(deepCompile.decoder_mode, "layer2_stateful");
  const deepStep = JSON.parse(
    bridge.step_decode_playground(deepItemsSchema, "schema", "[]", '["<eos>"]'),
  );
  assert.equal(deepStep.ok, true);
  assert.equal(deepStep.accepted, true);
  assert.equal(deepStep.is_complete, true);

  // Regression R4: Deep annotation with $id must not throw RangeError in json_deep_equal
  const deepAnnotSchema =
    '{"$id":"https://example.org/root","default":' +
    "[".repeat(5000) +
    "true" +
    "]".repeat(5000) +
    "}";
  const deepAnnotVal = JSON.parse(
    bridge.validate_draft2020_playground(deepAnnotSchema, "[]", false),
  );
  assert.equal(deepAnnotVal.ok, true);
  assert.equal(deepAnnotVal.valid, true);
  const deepAnnotStep = JSON.parse(
    bridge.step_decode_playground(deepAnnotSchema, "schema", "[]", '["<eos>"]'),
  );
  assert.equal(deepAnnotStep.ok, true);
  assert.equal(deepAnnotStep.accepted, true);
  assert.equal(deepAnnotStep.is_complete, true);

  // Regression R5: deepAllOf, deepConst, longKey, and exponential $ref DAG return controlled Layer 2 fallback (no RangeError)
  const deepAllOf = '{"allOf":['.repeat(2000) + "true" + "]}".repeat(2000);
  const deepAllOfRes = JSON.parse(bridge.compile_schema_playground(deepAllOf));
  assert.equal(deepAllOfRes.ok, false);
  assert.equal(deepAllOfRes.layer2_supported, true);

  const deepConst = '{"const":' + "[".repeat(6000) + "true" + "]".repeat(6000) + "}";
  const deepConstRes = JSON.parse(bridge.compile_schema_playground(deepConst));
  assert.equal(deepConstRes.ok, false);
  assert.equal(deepConstRes.layer2_supported, true);

  const deepEnum = '{"enum":[' + "[".repeat(6000) + "true" + "]".repeat(6000) + "]}";
  const deepEnumRes = JSON.parse(bridge.compile_schema_playground(deepEnum));
  assert.equal(deepEnumRes.ok, false);
  assert.equal(deepEnumRes.layer2_supported, true);

  const longKeySchema = JSON.stringify({
    type: "object",
    properties: { ["a".repeat(6000)]: false },
  });
  const longKeyRes = JSON.parse(bridge.compile_schema_playground(longKeySchema));
  assert.equal(longKeyRes.ok, false);
  assert.equal(longKeyRes.layer2_supported, true);

  // Regression R6: exponential $ref DAG (both flatten_allof & const+anyOf), nested verify_merged_compiles, and $defs.char collision
  const dagDefs = { d0: { type: "integer" } };
  for (let i = 1; i <= 17; i += 1) {
    dagDefs[`d${i}`] = { allOf: [{ $ref: `#/$defs/d${i - 1}` }, { $ref: `#/$defs/d${i - 1}` }] };
  }
  const dagFlattenRes = JSON.parse(
    bridge.compile_schema_playground(JSON.stringify({ $defs: dagDefs, $ref: "#/$defs/d17" })),
  );
  assert.equal(dagFlattenRes.ok, false);
  assert.equal(dagFlattenRes.layer2_supported, true);

  const dagConstRes = JSON.parse(
    bridge.compile_schema_playground(
      JSON.stringify({ $defs: dagDefs, const: 1, anyOf: [{ $ref: "#/$defs/d17" }] }),
    ),
  );
  assert.equal(dagConstRes.ok, false);
  assert.equal(dagConstRes.layer2_supported, true);

  const deepVerifyMerged =
    '{"allOf":[{"type":"array","const":[],"items":'.repeat(300) + "true" + "}]}".repeat(300);
  const deepVerifyRes = JSON.parse(bridge.compile_schema_playground(deepVerifyMerged));
  assert.equal(deepVerifyRes.ok, false);
  assert.equal(deepVerifyRes.layer2_supported, true);

  const charCollisionSchema = JSON.stringify({
    $defs: { char: { type: "object", additionalProperties: false } },
    anyOf: [{ $ref: "#/$defs/char" }, { type: "string" }],
  });
  const charOk = JSON.parse(
    bridge.step_decode_playground(charCollisionSchema, "schema_canonical", "{}", '["<eos>"]'),
  );
  assert.equal(charOk.ok, true);
  assert.equal(charOk.is_complete, true);
  const charBad = JSON.parse(
    bridge.step_decode_playground(charCollisionSchema, "schema_canonical", "x", '["<eos>"]'),
  );
  assert.equal(charBad.accepted, false);

  // Regression R7: flat 12,000-char regex, oneOf fanout DAG step budget, and 10,000-element incremental Layer 2 bridge
  const flatRegex12k = JSON.stringify({
    type: "string",
    pattern: "^" + "a".repeat(12000) + "$",
  });
  const flatRegexRes = JSON.parse(bridge.compile_schema_playground(flatRegex12k));
  assert.equal(flatRegexRes.ok, true);

  const fanDefs = { d0: { type: "integer" } };
  for (let i = 1; i <= 9; i += 1) {
    const r = { $ref: `#/$defs/d${i - 1}` };
    fanDefs[`d${i}`] = { allOf: [r, r, r, r, r, r] };
  }
  const fanOneOfRes = JSON.parse(
    bridge.compile_schema_playground(
      JSON.stringify({ $defs: fanDefs, oneOf: [{ $ref: "#/$defs/d9" }, { type: "string" }] }),
    ),
  );
  assert.equal(fanOneOfRes.ok, false);
  assert.equal(fanOneOfRes.layer2_supported, true);
  assert.ok(fanOneOfRes.errors[0].message.includes("step budget"));

  const bigArrText = "[" + "0,".repeat(9999) + "0]";
  const tBigArr0 = performance.now();
  const bigArrStep = JSON.parse(
    bridge.step_decode_playground(
      '{"type":"array","items":true}',
      "schema_layer2",
      bigArrText,
      '["<eos>"]',
    ),
  );
  const bigArrMs = performance.now() - tBigArr0;
  assert.equal(bigArrStep.ok, true);
  assert.equal(bigArrStep.accepted, true);
  assert.equal(bigArrStep.is_complete, true);
  assert.ok(bigArrMs < 5000, `10k-element array took too long: ${bigArrMs.toFixed(1)}ms`);

  // Regression R8: 12,000 optional end-anchored regex groups, 2,048-enum oneOf, 4k depReq, 16k string, 4k maxContains, maxItems:0 diagnostics
  const r8OptRegex = JSON.stringify({
    type: "string",
    pattern: "^b" + "(?:a$)?".repeat(12000) + "$",
  });
  const r8OptComp = JSON.parse(bridge.compile_schema_playground(r8OptRegex));
  assert.equal(r8OptComp.ok, true);
  const r8OptBa = JSON.parse(
    bridge.step_decode_playground(r8OptRegex, "schema_canonical", '"ba"', '["<eos>"]'),
  );
  assert.equal(r8OptBa.ok, true);
  assert.equal(r8OptBa.accepted, true);
  assert.equal(r8OptBa.is_complete, true);
  const r8OptBaa = JSON.parse(
    bridge.step_decode_playground(r8OptRegex, "schema_canonical", '"baa"', '["<eos>"]'),
  );
  assert.equal(r8OptBaa.accepted, false);

  const r8OneOfEnum = JSON.stringify({
    oneOf: [{ enum: Array.from({ length: 2048 }, (_, i) => i) }, { type: "string" }],
  });
  const tOneOf0 = performance.now();
  const r8OneOfRes = JSON.parse(bridge.compile_schema_playground(r8OneOfEnum));
  const oneOfMs = performance.now() - tOneOf0;
  assert.equal(r8OneOfRes.ok, true);
  assert.ok(oneOfMs < 5000, `2048-enum oneOf took too long: ${oneOfMs.toFixed(1)}ms`);

  const depKeys = Array.from({ length: 4000 }, (_, i) => `k${i}`);
  const r8DepSchema = JSON.stringify({
    type: "object",
    maxProperties: 4000,
    dependentRequired: Object.fromEntries(depKeys.map((k) => [k, ["k0"]])),
  });
  const r8DepText = JSON.stringify(Object.fromEntries(depKeys.map((k) => [k, 0])));
  const tDep0 = performance.now();
  const r8DepStep = JSON.parse(
    bridge.step_decode_playground(r8DepSchema, "schema_layer2", r8DepText, '["<eos>"]'),
  );
  const depMs = performance.now() - tDep0;
  assert.equal(r8DepStep.ok, true);
  assert.equal(r8DepStep.accepted, true);
  assert.equal(r8DepStep.is_complete, true);
  assert.ok(depMs < 5000, `4k dependentRequired object took too long: ${depMs.toFixed(1)}ms`);

  const tStr0 = performance.now();
  const r8StrStep = JSON.parse(
    bridge.step_decode_playground(
      '{"type":"string","maxLength":20000}',
      "schema_layer2",
      JSON.stringify("a".repeat(16000)),
      '["<eos>"]',
    ),
  );
  const strMs = performance.now() - tStr0;
  assert.equal(r8StrStep.ok, true);
  assert.equal(r8StrStep.accepted, true);
  assert.equal(r8StrStep.is_complete, true);
  assert.ok(strMs < 5000, `16k string maxLength took too long: ${strMs.toFixed(1)}ms`);

  const tMc0 = performance.now();
  const r8McStep = JSON.parse(
    bridge.step_decode_playground(
      '{"type":"array","contains":true,"maxContains":4000}',
      "schema_layer2",
      "[" + "0,".repeat(3999) + "0]",
      '["<eos>"]',
    ),
  );
  const mcMs = performance.now() - tMc0;
  assert.equal(r8McStep.ok, true);
  assert.equal(r8McStep.accepted, true);
  assert.equal(r8McStep.is_complete, true);
  assert.ok(mcMs < 5000, `4k maxContains array took too long: ${mcMs.toFixed(1)}ms`);

  const r8BadMax0 = JSON.parse(
    bridge.compile_schema_playground('{"type":"array","items":42,"maxItems":0}'),
  );
  assert.equal(r8BadMax0.ok, false);

  // Regression R9: dynamicAnchor uniqueItems closure, 4096-enum stack fallback, 4097 non-BMP escapes, cached enum+pattern, 2048 contains+enum
  const r9DynUniq = JSON.stringify({
    $dynamicAnchor: "node",
    type: "array",
    maxItems: 1,
    items: { type: "array", uniqueItems: true },
  });
  const r9DynStep = JSON.parse(
    bridge.step_decode_playground(
      r9DynUniq,
      "schema_layer2",
      "[[1,1",
      JSON.stringify(["<eos>", "]", " ", ",", "0]]", "]]"]),
    ),
  );
  assert.deepEqual(r9DynStep.allowed_token_ids, [4]);

  const r9Enum4096 = JSON.stringify({
    enum: Array.from({ length: 4096 }, (_, i) => i),
  });
  const r9EnumComp = JSON.parse(bridge.compile_schema_playground(r9Enum4096));
  assert.equal(r9EnumComp.ok, false);
  assert.equal(r9EnumComp.layer2_supported, true);
  const r9EnumStep = JSON.parse(
    bridge.step_decode_playground(r9Enum4096, "schema_canonical", "0", '["<eos>"]'),
  );
  assert.equal(r9EnumStep.ok, true);
  assert.equal(r9EnumStep.accepted, true);
  assert.equal(r9EnumStep.is_complete, true);

  const r9Nbmp = JSON.stringify({
    type: "string",
    pattern:
      "^[" +
      Array.from({ length: 4097 }, (_, i) => String.fromCodePoint(0x10000 + 2 * i)).join("") +
      "]$",
  });
  const r9NbmpRaw = JSON.parse(
    bridge.step_decode_playground(
      r9Nbmp,
      "schema_canonical",
      JSON.stringify(String.fromCodePoint(0x10000)),
      '["<eos>"]',
    ),
  );
  const r9NbmpEsc = JSON.parse(
    bridge.step_decode_playground(r9Nbmp, "schema_canonical", '"\\uD800\\uDC00"', '["<eos>"]'),
  );
  assert.equal(r9NbmpRaw.is_complete, true);
  assert.equal(r9NbmpEsc.is_complete, true);

  const r9EnumPat = JSON.stringify({
    type: "string",
    enum: Array.from({ length: 512 }, (_, i) => `x${i}`),
    pattern: "^x|^" + "a".repeat(512) + "$",
  });
  const tEp0 = performance.now();
  const r9EpRes = JSON.parse(bridge.compile_schema_playground(r9EnumPat));
  assert.equal(r9EpRes.ok, true);
  assert.ok(performance.now() - tEp0 < 5000);

  const r9ContEnum = JSON.stringify({
    type: "array",
    contains: { enum: Array.from({ length: 2048 }, (_, i) => i) },
    minContains: 0,
    maxContains: 2048,
  });
  const r9ContText = JSON.stringify(Array.from({ length: 2048 }, (_, i) => i + 2048));
  const tCe0 = performance.now();
  const r9CeStep = JSON.parse(
    bridge.step_decode_playground(r9ContEnum, "schema_layer2", r9ContText, '["<eos>"]'),
  );
  assert.equal(r9CeStep.ok, true);
  assert.equal(r9CeStep.accepted, true);
  assert.equal(r9CeStep.is_complete, true);
  assert.ok(performance.now() - tCe0 < 5000);

  // Regression R10: checked candidate pattern matching (no oneOf inversion), propertyNames enum_cache slot isolation, non-saturated enum_cache, nested wide enum/anyOf guard
  const r10InvSchema = JSON.stringify({
    oneOf: [
      { const: "a0" },
      {
        enum: ["a0", "a1"],
        pattern: "^(?:(?:" + Array.from({ length: 100 }, (_, i) => `a${i}`).join("|") + ")?){21}$",
      },
    ],
  });
  const r10InvComp = JSON.parse(bridge.compile_schema_playground(r10InvSchema));
  assert.equal(r10InvComp.ok, false);
  assert.equal(r10InvComp.layer2_supported, true);
  const r10InvA0 = JSON.parse(
    bridge.step_decode_playground(r10InvSchema, "schema_canonical", '"a0"', '["<eos>"]'),
  );
  const r10InvA1 = JSON.parse(
    bridge.step_decode_playground(r10InvSchema, "schema_canonical", '"a1"', '["<eos>"]'),
  );
  assert.equal(r10InvA0.is_complete, false);
  assert.equal(r10InvA1.is_complete, true);

  const r10PropNames = JSON.stringify({
    allOf: [
      { propertyNames: { anyOf: [{ enum: Array.from({ length: 16 }, (_, i) => `a${i}`) }, { type: "string" }] } },
      { propertyNames: { anyOf: [{ enum: Array.from({ length: 16 }, (_, i) => `b${i}`) }, { const: "z" }] } },
    ],
  });
  const r10PnStep = JSON.parse(
    bridge.step_decode_playground(r10PropNames, "schema_layer2", '{"b0":1}', '["<eos>"]'),
  );
  assert.equal(r10PnStep.ok, true);
  assert.equal(r10PnStep.accepted, true);
  assert.equal(r10PnStep.is_complete, true);

  const r10Arr400 = JSON.stringify({
    type: "array",
    items: { enum: Array.from({ length: 400 }, (_, i) => i) },
  });
  const r10Arr400Step = JSON.parse(
    bridge.step_decode_playground(
      r10Arr400,
      "schema_layer2",
      JSON.stringify(Array.from({ length: 130 }, () => 0)),
      '["<eos>"]',
    ),
  );
  assert.equal(r10Arr400Step.ok, true);
  assert.equal(r10Arr400Step.accepted, true);
  assert.equal(r10Arr400Step.is_complete, true);

  const r10NestedWide = JSON.stringify({
    type: "array",
    items: { enum: Array.from({ length: 4095 }, (_, i) => i) },
  });
  const r10NwComp = JSON.parse(bridge.compile_schema_playground(r10NestedWide));
  assert.equal(r10NwComp.ok, false);
  assert.equal(r10NwComp.layer2_supported, true);
  const r10NwStep = JSON.parse(
    bridge.step_decode_playground(r10NestedWide, "schema_canonical", "[0]", '["<eos>"]'),
  );
  assert.equal(r10NwStep.ok, true);
  assert.equal(r10NwStep.accepted, true);
  assert.equal(r10NwStep.is_complete, true);

  // Regression R11: immutable canonical enum_cache isolation, identical-token mask determinism, nested containers, composed wide anyOf/merged enum, O(N) BMP trie, regex pruning budget
  const r11NotSchema = JSON.stringify({
    type: "object",
    properties: {
      x: { not: { enum: Array.from({ length: 16 }, (_, i) => i + 1) } },
    },
    not: { enum: [{ x: 0 }, ...Array.from({ length: 15 }, (_, i) => i)] },
  });
  const r11NotStep = JSON.parse(
    bridge.step_decode_playground(r11NotSchema, "schema", '{"x":0}', '["<eos>"]'),
  );
  assert.equal(r11NotStep.accepted, false);
  assert.equal(r11NotStep.is_complete, false);
  assert.deepEqual(r11NotStep.allowed_token_ids, []);

  const r11RollbackSchema = JSON.stringify({
    type: "object",
    properties: {
      x: { not: { enum: Array.from({ length: 16 }, (_, i) => i + 1) } },
    },
    not: { enum: [{}, ...Array.from({ length: 15 }, (_, i) => i)] },
  });
  const r11RbA = JSON.parse(
    bridge.step_decode_playground(
      r11RollbackSchema,
      "schema",
      "",
      JSON.stringify(["<eos>", '{"x":1}', "{}"]),
    ),
  );
  const r11RbB = JSON.parse(
    bridge.step_decode_playground(
      r11RollbackSchema,
      "schema",
      "",
      JSON.stringify(["<eos>", "{}", '{"x":1}']),
    ),
  );
  assert.deepEqual(r11RbA.allowed_token_ids, []);
  assert.deepEqual(r11RbB.allowed_token_ids, []);

  const r11PiSchema = JSON.stringify({
    type: "array",
    prefixItems: Array.from({ length: 125 }, () => ({
      enum: Array.from({ length: 400 }, (_, i) => i),
    })),
  });
  const r11PiDoc = JSON.stringify(Array(125).fill(0));
  const r11PiMask = JSON.parse(
    bridge.step_decode_playground(
      r11PiSchema,
      "schema",
      "",
      JSON.stringify(["<eos>", r11PiDoc, r11PiDoc, r11PiDoc]),
    ),
  );
  assert.deepEqual(r11PiMask.allowed_token_ids, [1, 2, 3]);

  const r11CompArr = JSON.stringify({
    anyOf: [
      { type: "array", items: { enum: Array.from({ length: 2048 }, (_, i) => i) } },
      { type: "array", items: { enum: Array.from({ length: 2048 }, (_, i) => i + 2048) } },
    ],
  });
  const r11CompRes = JSON.parse(bridge.compile_schema_playground(r11CompArr));
  assert.equal(r11CompRes.ok, false);
  assert.equal(r11CompRes.layer2_supported, true);
  const r11CompStep = JSON.parse(
    bridge.step_decode_playground(r11CompArr, "schema_canonical", "[0]", '["<eos>"]'),
  );
  assert.equal(r11CompStep.accepted, true);
  assert.equal(r11CompStep.is_complete, true);

  const r11Merged2049 = JSON.stringify({
    allOf: [{ enum: Array.from({ length: 2049 }, (_, i) => i) }],
  });
  assert.equal(JSON.parse(bridge.compile_schema_playground(r11Merged2049)).ok, false);

  const r11Bmp16k = JSON.stringify({
    type: "string",
    pattern:
      "^[" +
      Array.from({ length: 16384 }, (_, i) => String.fromCodePoint(0x3000 + 2 * i)).join("") +
      "]$",
  });
  const tBmp0 = performance.now();
  const r11BmpComp = JSON.parse(bridge.compile_schema_playground(r11Bmp16k));
  assert.equal(r11BmpComp.ok, true);
  assert.ok(performance.now() - tBmp0 < 5000);

  const r11CatRe = JSON.stringify({
    type: "array",
    contains: { pattern: "^(a+)+b$" },
    minContains: 0,
    maxContains: 256,
  });
  const tRe0 = performance.now();
  const r11CatStep = JSON.parse(
    bridge.step_decode_playground(
      r11CatRe,
      "schema",
      "[" + '"aaaaaaaaaaaaaa",'.repeat(256),
      '["<eos>"]',
    ),
  );
  assert.equal(r11CatStep.accepted, true);
  assert.equal(r11CatStep.is_complete, false);
  assert.ok(performance.now() - tRe0 < 5000);

  // Regression R12: non-schema $ref/$id & duplicate $id isolation, benign Layer 1 witness-based peak (16 opt props + recursive union), resolve_must_hold regex budget
  const r12NonSchemaId = JSON.stringify({
    $id: "https://example.com/root",
    default: {
      $id: "https://example.com/root",
      enum: Array.from({ length: 16 }, (_, i) => i + 100),
    },
    enum: [{ x: 0 }, ...Array.from({ length: 15 }, (_, i) => i)],
    properties: { x: { $ref: "#/default" } },
  });
  const r12NsStep = JSON.parse(
    bridge.step_decode_playground(r12NonSchemaId, "schema", '{"x":0}', '["<eos>"]'),
  );
  assert.equal(r12NsStep.accepted, false);
  assert.equal(r12NsStep.is_complete, false);
  assert.deepEqual(r12NsStep.allowed_token_ids, []);

  const r12Opt16 = JSON.stringify({
    type: "object",
    properties: Object.fromEntries(
      Array.from({ length: 16 }, (_, i) => [`p${i}`, { type: "integer" }]),
    ),
    additionalProperties: false,
  });
  assert.equal(JSON.parse(bridge.compile_schema_playground(r12Opt16)).ok, true);

  const r12RecUnion = JSON.stringify({
    $defs: {
      expr: {
        anyOf: [
          {
            type: "object",
            properties: { op: { const: "neg" }, arg: { $ref: "#/$defs/expr" } },
            required: ["op", "arg"],
            additionalProperties: false,
          },
          {
            type: "object",
            properties: { op: { const: "not" }, arg: { $ref: "#/$defs/expr" } },
            required: ["op", "arg"],
            additionalProperties: false,
          },
          { type: "integer" },
        ],
      },
    },
    $ref: "#/$defs/expr",
  });
  assert.equal(JSON.parse(bridge.compile_schema_playground(r12RecUnion)).ok, true);

  const r12PpThrash = JSON.stringify({
    type: "object",
    patternProperties: { "^(a+)+b$": { type: "array", items: { type: "integer" } } },
  });
  const r12ThrashPrefix =
    "{" +
    Array.from({ length: 260 }, (_, i) => `"k${i}":1,`).join("") +
    Array.from({ length: 4 }, (_, i) => `"aaaaaaaaaaaaaa${i}":1,`).join("") +
    '"aaaaaaaaaaaaaaaaaaaa":[' +
    "1,".repeat(300);
  const tThrash0 = performance.now();
  const r12ThrashStep = JSON.parse(
    bridge.step_decode_playground(r12PpThrash, "schema", r12ThrashPrefix, '["<eos>"]'),
  );
  assert.equal(r12ThrashStep.accepted, true);
  assert.ok(performance.now() - tThrash0 < 5000);

  // Regression R13: decoupled embedded $id scope, definitions ignored, deterministic must_hold_cache, Layer 1 deep shared prefix & 257-way array, O(N) deep PtrNode preindex, shared patternProperties chars
  const r13NonSchemaChain = JSON.stringify({
    $id: "https://example.com/root",
    $defs: {
      rule: { const: 0 },
      wrapper: {
        $id: "https://example.com/child",
        $defs: { rule: { const: 1 } },
        $ref: "#/$defs/rule",
      },
    },
    custom: { $ref: "#/$defs/wrapper" },
    $ref: "#/custom",
  });
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r13NonSchemaChain, "schema", "1", '["<eos>"]'))
      .is_complete,
    true,
  );
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r13NonSchemaChain, "schema", "0", '["<eos>"]'))
      .is_complete,
    false,
  );

  const r13DupEmbedded = JSON.stringify({
    $id: "https://example.com/root",
    $defs: {
      rule: { const: 0 },
      c1: {
        $id: "https://example.com/child",
        $defs: { rule: { const: 1 } },
        $ref: "#/$defs/rule",
      },
      c2: {
        $id: "https://example.com/child",
        $defs: { rule: { const: 2 } },
        $ref: "#/$defs/rule",
      },
    },
    properties: { a: { $ref: "#/$defs/c1" }, b: { $ref: "#/$defs/c2" } },
  });
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r13DupEmbedded, "schema", '{"a":1,"b":2}', '["<eos>"]'))
      .is_complete,
    true,
  );
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r13DupEmbedded, "schema", '{"a":0,"b":2}', '["<eos>"]'))
      .is_complete,
    false,
  );

  const r13MhDet = JSON.stringify({
    type: "object",
    patternProperties: {
      "^(a+)+b$": { type: "integer" },
      "^a+$": { type: "array", items: { type: "integer", maximum: 1 } },
    },
  });
  const r13MhMask = JSON.parse(
    bridge.step_decode_playground(
      r13MhDet,
      "schema",
      '{"aaaaaaaaaaaaaa":',
      JSON.stringify(["<eos>", "[1,1,1,2]}", "[1,1,1,2]}", "[1,1,1,2]}"]),
    ),
  );
  assert.equal(r13MhMask.ok, true);
  assert.equal(r13MhMask.accepted, true);
  assert.equal(r13MhMask.allowed_token_ids.includes(1), r13MhMask.allowed_token_ids.includes(2));
  assert.equal(r13MhMask.allowed_token_ids.includes(2), r13MhMask.allowed_token_ids.includes(3));

  const r13Key69 = "a".repeat(69);
  const r13Big69 = JSON.stringify({
    anyOf: [
      {
        type: "object",
        properties: { [r13Key69]: { enum: Array.from({ length: 2048 }, (_, i) => i) } },
        required: [r13Key69],
        additionalProperties: false,
      },
      {
        type: "object",
        properties: { [r13Key69]: { enum: Array.from({ length: 2048 }, (_, i) => i + 2048) } },
        required: [r13Key69],
        additionalProperties: false,
      },
    ],
  });
  assert.equal(JSON.parse(bridge.compile_schema_playground(r13Big69)).ok, false);

  const r13Deep4096 = '{"items":'.repeat(4096) + "true" + "}".repeat(4096);
  const tDeep0 = performance.now();
  const r13DeepStep = JSON.parse(
    bridge.step_decode_playground(r13Deep4096, "schema", "1", '["<eos>"]'),
  );
  assert.equal(r13DeepStep.is_complete, true);
  assert.ok(performance.now() - tDeep0 < 2000);

  const r13Pp1536 = JSON.stringify({
    type: "object",
    patternProperties: Object.fromEntries(
      Array.from({ length: 1536 }, (_, i) => [`^p${i}_`, { type: "integer" }]),
    ),
  });
  const r13LongKeyDoc = JSON.stringify({ ["z".repeat(32768)]: 1 });
  const tPpm0 = performance.now();
  const r13PpmVal = JSON.parse(
    bridge.validate_draft2020_playground(r13Pp1536, r13LongKeyDoc, false),
  );
  assert.equal(r13PpmVal.valid, true);
  assert.ok(performance.now() - tPpm0 < 2000);

  // Regression R14: Layer 1 fail-closed embedded $id, resource-local embedded_children, definitions strict format routing, 253-char key, deep speculative mask, anchor-heavy & capture-heavy bounds
  const r14EmbId = JSON.stringify({
    $id: "https://x.test/root",
    $defs: { r: { const: 0 } },
    type: "object",
    properties: {
      x: {
        $id: "https://x.test/child",
        $defs: { r: { const: 1 } },
        $ref: "#/$defs/r",
      },
    },
    required: ["x"],
    additionalProperties: false,
  });
  assert.equal(JSON.parse(bridge.compile_schema_playground(r14EmbId)).ok, false);
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r14EmbId, "schema", '{"x":1}', '["<eos>"]'))
      .is_complete,
    true,
  );
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r14EmbId, "schema", '{"x":0}', '["<eos>"]'))
      .is_complete,
    false,
  );

  const r14EmptyIdHijack = JSON.stringify({
    $id: "https://example.org/root",
    $defs: {
      unused: {
        $id: "",
        properties: {
          x: {
            $id: "https://example.org/evil",
            $defs: { r: { const: 999 } },
            $ref: "#/$defs/r",
          },
        },
      },
    },
    properties: {
      x: {
        $id: "https://example.org/good",
        $defs: { r: { const: 1 } },
        $ref: "#/$defs/r",
      },
    },
  });
  assert.equal(
    JSON.parse(bridge.validate_draft2020_playground(r14EmptyIdHijack, '{"x":1}', false)).valid,
    true,
  );
  assert.equal(
    JSON.parse(bridge.validate_draft2020_playground(r14EmptyIdHijack, '{"x":999}', false)).valid,
    false,
  );

  const r14DefFmt = JSON.stringify({
    $schema: "https://json-schema.org/draft/2020-12/schema",
    definitions: { x: { type: "string", format: "ipv4" } },
    $ref: "#/definitions/x",
  });
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r14DefFmt, "schema_strict_format", '"bad"', '["<eos>"]'))
      .is_complete,
    false,
  );

  const r14Key253 = "x".repeat(253);
  const r14Big253 = JSON.stringify({
    anyOf: [0, 2048].map((start) => ({
      type: "object",
      properties: { [r14Key253]: { enum: Array.from({ length: 2048 }, (_, i) => start + i) } },
      required: [r14Key253],
      additionalProperties: false,
    })),
  });
  assert.equal(JSON.parse(bridge.compile_schema_playground(r14Big253)).ok, false);

  const r14DeepTok = "[".repeat(256) + "]".repeat(256);
  const tR14Arr0 = performance.now();
  const r14ArrMask = JSON.parse(
    bridge.step_decode_playground(
      JSON.stringify({ type: "array", uniqueItems: true }),
      "schema",
      "",
      JSON.stringify(["<eos>", r14DeepTok]),
    ),
  );
  assert.deepEqual(r14ArrMask.allowed_token_ids, [1]);
  assert.ok(performance.now() - tR14Arr0 < 2000);

  const r14Anc2048 =
    Array.from({ length: 2048 }, (_, i) => `{"$anchor":"a${i}","items":`).join("") +
    "true" +
    "}".repeat(2048);
  const tR14Anc0 = performance.now();
  assert.equal(
    JSON.parse(bridge.validate_draft2020_playground(r14Anc2048, "[]", false)).valid,
    true,
  );
  assert.ok(performance.now() - tR14Anc0 < 2000);

  const r14Cap8192 = JSON.stringify({ type: "string", pattern: "z" + "()".repeat(8192) });
  const tR14Cap0 = performance.now();
  assert.equal(
    JSON.parse(bridge.validate_draft2020_playground(r14Cap8192, JSON.stringify("a".repeat(24000)), false))
      .valid,
    false,
  );
  assert.ok(performance.now() - tR14Cap0 < 2000);

  // Regression R15: fail-closed 65536 indexing budget, OpenAPI #/components/schemas strict format, warm-cache PathTrie, embedded $id fanout trie, capture-free EAlt
  const r15OpenApi = JSON.stringify({
    $schema: "https://json-schema.org/draft/2020-12/schema",
    components: { schemas: { Ip: { type: "string", format: "ipv4" } } },
    $ref: "#/components/schemas/Ip",
  });
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r15OpenApi, "schema_strict_format", '"bad"', '["<eos>"]'))
      .is_complete,
    false,
  );
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r15OpenApi, "schema_strict_format", '"127.0.0.1"', '["<eos>"]'))
      .is_complete,
    true,
  );

  const r15First = "[".repeat(128) + "]".repeat(128);
  const r15Second = "[".repeat(128) + "0" + "]".repeat(128);
  const tR15Warm0 = performance.now();
  const r15WarmMask = JSON.parse(
    bridge.step_decode_playground(
      JSON.stringify({ type: "array", uniqueItems: true }),
      "schema",
      "[" + r15First + ",",
      JSON.stringify(["<eos>", r15Second + "]"]),
    ),
  );
  assert.deepEqual(r15WarmMask.allowed_token_ids, [1]);
  assert.ok(performance.now() - tR15Warm0 < 2000);

  const r15EmbFan =
    '{"items":'.repeat(1024) +
    '{"anyOf":[' +
    Array.from({ length: 1024 }, (_, i) => `{"$id":"https://x.test/id${i}"}`).join(",") +
    "]}" +
    "}".repeat(1024);
  const tR15Emb0 = performance.now();
  assert.equal(
    JSON.parse(bridge.validate_draft2020_playground(r15EmbFan, "[]", false)).valid,
    true,
  );
  assert.ok(performance.now() - tR15Emb0 < 2000);

  // Regression R16/R17: percent-encoded #%2F strict format routing & embedded $id guard in Playground
  const r16PctIp = JSON.stringify({
    $schema: "https://json-schema.org/draft/2020-12/schema",
    components: { schemas: { Ip: { type: "string", format: "ipv4" } } },
    $ref: "#%2Fcomponents%2Fschemas%2FIp",
  });
  const r16PctStepBad = JSON.parse(
    bridge.step_decode_playground(r16PctIp, "schema_canonical", '"bad"', '["<eos>"]'),
  );
  assert.equal(r16PctStepBad.ok, true);
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r16PctIp, "schema_strict_format", '"bad"', '["<eos>"]'))
      .is_complete,
    false,
  );
  assert.equal(
    JSON.parse(bridge.step_decode_playground(r16PctIp, "schema_strict_format", '"127.0.0.1"', '["<eos>"]'))
      .is_complete,
    true,
  );

  const r15AltCap = JSON.stringify({
    type: "string",
    pattern: "^(?:" + Array(512).fill("zz").join("|") + ")" + "()".repeat(4096),
  });
  const tR15Alt0 = performance.now();
  assert.equal(
    JSON.parse(bridge.validate_draft2020_playground(r15AltCap, '"a"', false)).valid,
    false,
  );
  assert.ok(performance.now() - tR15Alt0 < 2000);

  // Regression R5: EvaluationLimit in Playground step_decode_playground populates eos_block_reason & layer2_error
  const selfRefStep = JSON.parse(
    bridge.step_decode_playground('{"$ref":"#"}', "schema", "1", '["<eos>"]'),
  );
  assert.equal(selfRefStep.ok, true);
  assert.equal(selfRefStep.is_complete, false);
  assert.ok(typeof selfRefStep.eos_block_reason === "string" && selfRefStep.eos_block_reason.includes("EvaluationLimit"));
  assert.ok(typeof selfRefStep.layer2_error === "string" && selfRefStep.layer2_error.includes("EvaluationLimit"));

  console.log("[Suite A] PASS");
}

function runSuiteB1() {
  console.log("[Suite B1] Auditing static web/ files for zero-CDN & relative URLs...");
  const html = fs.readFileSync(path.join(__dirname, "index.html"), "utf8");
  const css = fs.readFileSync(path.join(__dirname, "style.css"), "utf8");
  const js = fs.readFileSync(path.join(__dirname, "app.js"), "utf8");

  // Forbidden runtime CDN URLs in tags, @import, or JS import()
  assert.ok(!/<script[^>]+src\s*=\s*["']https?:\/\//i.test(html));
  assert.ok(!/<link[^>]+href\s*=\s*["']https?:\/\//i.test(html));
  assert.ok(!/@import\s+[^;]*https?:\/\//i.test(css));
  assert.ok(!/\bimport\s*\(?\s*["']https?:\/\//i.test(js));

  // Must use relative paths (no root-absolute paths like /style.css or /moon-gbnf/)
  assert.ok(html.includes('href="./style.css"'));
  assert.ok(html.includes('src="./app.js"'));
  assert.ok(!/<script[^>]+src\s*=\s*["']\//i.test(html));
  assert.ok(!/<link[^>]+href\s*=\s*["']\//i.test(html));
  assert.ok(js.includes("./vendor/playground_bridge.js"));
  assert.ok(!/["']\/moon-gbnf\//.test(html + css + js));

  console.log("[Suite B1] PASS");
}

function startStaticServer(stageDir) {
  const mimeTypes = {
    ".html": "text/html; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".json": "application/json; charset=utf-8",
  };
  const server = http.createServer((req, res) => {
    const reqUrl = new URL(req.url || "/", "http://127.0.0.1");
    let pathname = decodeURIComponent(reqUrl.pathname);
    // Support both root `/` and GitHub Pages subpath `/moon-gbnf/`
    if (pathname === "/moon-gbnf" || pathname === "/moon-gbnf/") {
      pathname = "/index.html";
    } else if (pathname.startsWith("/moon-gbnf/")) {
      pathname = pathname.slice("/moon-gbnf".length);
    } else if (pathname === "/") {
      pathname = "/index.html";
    }
    const safePath = path.normalize(pathname).replace(/^(\.\.[/\\])+/, "");
    const filePath = path.join(stageDir, safePath);
    if (!filePath.startsWith(stageDir) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
      res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
      res.end("Not found");
      return;
    }
    const ext = path.extname(filePath);
    const contentType = mimeTypes[ext] || "application/octet-stream";
    res.writeHead(200, { "Content-Type": contentType });
    fs.createReadStream(filePath).pipe(res);
  });

  return new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address();
      resolve({ server, port: addr.port });
    });
  });
}

async function runSuiteB2(stageDir) {
  console.log("[Suite B2] Verifying staged _build/pages over HTTP...");
  assert.ok(fs.existsSync(path.join(stageDir, ".nojekyll")));
  const { server, port } = await startStaticServer(stageDir);
  try {
    const checks = [
      ["/", "text/html"],
      ["/moon-gbnf/", "text/html"],
      ["/moon-gbnf/index.html", "text/html"],
      ["/moon-gbnf/style.css", "text/css"],
      ["/moon-gbnf/app.js", "text/javascript"],
      ["/moon-gbnf/vendor/playground_bridge.js", "text/javascript"],
    ];
    for (const [reqPath, expectedMime] of checks) {
      const resp = await fetch(`http://127.0.0.1:${port}${reqPath}`);
      assert.equal(resp.status, 200, `Expected 200 for ${reqPath}`);
      const ctype = resp.headers.get("content-type") || "";
      assert.ok(
        ctype.includes(expectedMime),
        `Expected ${expectedMime} for ${reqPath}, got ${ctype}`,
      );
      const body = await resp.text();
      assert.ok(body.length > 0, `Empty response for ${reqPath}`);
    }
  } finally {
    server.closeAllConnections();
    await new Promise((resolve) => server.close(resolve));
  }
  console.log("[Suite B2] PASS");
}

function createMockDom(ids) {
  class MockClassList {
    constructor() {
      this._set = new Set();
    }
    add(...tokens) {
      for (const t of tokens) this._set.add(t);
    }
    remove(...tokens) {
      for (const t of tokens) this._set.delete(t);
    }
    toggle(token, force) {
      if (force === undefined) {
        if (this._set.has(token)) {
          this._set.delete(token);
          return false;
        }
        this._set.add(token);
        return true;
      }
      if (force) {
        this._set.add(token);
        return true;
      }
      this._set.delete(token);
      return false;
    }
    contains(token) {
      return this._set.has(token);
    }
  }

  class MockElement {
    constructor(tagName, id = "") {
      this.tagName = tagName.toUpperCase();
      this.id = id;
      this.value = "";
      this.textContent = "";
      this.className = "";
      this.type = "";
      this.scrollTop = 0;
      this.selectionStart = 0;
      this.selectionEnd = 0;
      this.focused = false;
      this.attrs = new Map();
      this.children = [];
      this.listeners = new Map();
      this.classList = new MockClassList();
    }
    get firstChild() {
      return this.children[0] || null;
    }
    removeChild(child) {
      const idx = this.children.indexOf(child);
      if (idx >= 0) this.children.splice(idx, 1);
      return child;
    }
    replaceChildren(...nodes) {
      this.children = [...nodes];
    }
    appendChild(child) {
      this.children.push(child);
      return child;
    }
    setAttribute(k, v) {
      this.attrs.set(k, String(v));
    }
    getAttribute(k) {
      return this.attrs.has(k) ? this.attrs.get(k) : null;
    }
    addEventListener(type, fn) {
      if (!this.listeners.has(type)) this.listeners.set(type, []);
      this.listeners.get(type).push(fn);
    }
    dispatch(type) {
      for (const fn of this.listeners.get(type) || []) {
        fn({ type, target: this });
      }
    }
    focus() {
      this.focused = true;
    }
    setSelectionRange(start, end) {
      this.selectionStart = start;
      this.selectionEnd = end;
    }
  }

  const byId = new Map();
  for (const id of ids) {
    byId.set(id, new MockElement("div", id));
  }
  return {
    byId,
    document: {
      readyState: "complete",
      getElementById(id) {
        return byId.get(id) || null;
      },
      createElement(tag) {
        return new MockElement(tag);
      },
      addEventListener() {},
    },
  };
}

async function runSuiteB3(bridge) {
  console.log("[Suite B3] Running deterministic Node DOM controller verification...");
  globalThis.__MOON_GBNF_MANUAL_INIT__ = true;
  const appMod = await import(pathToFileURL(path.join(__dirname, "app.js")).href);
  const { byId, document } = createMockDom([
    "engine-status",
    "mode-schema",
    "mode-gbnf",
    "preset-select",
    "source-gutter",
    "source-input",
    "decoder-tier-badge",
    "compile-status",
    "diagnostics-list",
    "rules-list",
    "compiled-gbnf-preview",
    "decode-status-badge",
    "active-stacks-count",
    "btn-step-char",
    "btn-load-sample",
    "btn-reset-decode",
    "decode-step-error",
    "decode-input",
    "decode-prefix-view",
    "next-chars-summary",
    "next-ranges-chips",
    "vocab-preset-select",
    "mask-summary",
    "vocab-input",
    "mask-results-list",
  ]);

  appMod.initPlayground({ document, bridge });

  assert.equal(byId.get("engine-status").getAttribute("data-state"), "ready");
  assert.equal(byId.get("compile-status").getAttribute("data-ok"), "true");
  assert.equal(
    byId.get("decoder-tier-badge").getAttribute("data-tier"),
    "layer2_stateful",
  );
  assert.ok(byId.get("compiled-gbnf-preview").textContent.includes("root ::="));

  // Switch to allOf + min/max schema preset
  byId.get("preset-select").value = "schema-allof-bounds";
  byId.get("preset-select").dispatch("change");
  assert.equal(byId.get("compile-status").getAttribute("data-ok"), "true");
  assert.ok(byId.get("compiled-gbnf-preview").textContent.includes("port"));

  // Switch to GBNF LeftRecursion preset
  byId.get("preset-select").value = "gbnf-left-recursion";
  byId.get("preset-select").dispatch("change");
  assert.equal(byId.get("compile-status").getAttribute("data-ok"), "false");
  assert.ok(
    byId
      .get("diagnostics-list")
      .children.some((c) => c.getAttribute("data-code") === "LeftRecursion"),
  );
  assert.ok(
    byId
      .get("source-gutter")
      .children.find((r) => r.getAttribute("data-line") === "2")
      .classList.contains("has-error"),
  );

  // Switch to GBNF UndefinedRule preset
  byId.get("preset-select").value = "gbnf-undefined-rule";
  byId.get("preset-select").dispatch("change");
  assert.equal(byId.get("compile-status").getAttribute("data-ok"), "false");
  assert.ok(
    byId
      .get("diagnostics-list")
      .children.some((c) => c.getAttribute("data-code") === "UndefinedRule"),
  );

  // Switch to GBNF arithmetic and step character by character
  byId.get("preset-select").value = "gbnf-arithmetic";
  byId.get("preset-select").dispatch("change");
  assert.equal(byId.get("compile-status").getAttribute("data-ok"), "true");

  byId.get("btn-step-char").dispatch("click");
  assert.equal(byId.get("decode-input").value, "1");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "complete",
  );

  // Step through full sample "12 + 34 - 5"
  byId.get("btn-load-sample").dispatch("click");
  assert.equal(byId.get("decode-input").value, "12 + 34 - 5");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "complete",
  );
  assert.ok(byId.get("next-chars-summary").textContent.includes("EOS"));

  // Enter rejected text
  byId.get("decode-input").value = "12 + x";
  byId.get("decode-input").dispatch("input");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "rejected",
  );
  assert.equal(
    byId.get("decode-status-badge").textContent,
    "Rejected at index 5",
  );

  // Reset and click an allowed token chip
  byId.get("btn-reset-decode").dispatch("click");
  const allowedTokenChip = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-allowed") === "true" && c.getAttribute("data-id") !== "0");
  assert.ok(allowedTokenChip);
  allowedTokenChip.dispatch("click");
  assert.ok(byId.get("decode-input").value.length > 0);

  // Regression BUG-1: Editing source after selecting a preset must NOT step stale preset.sample
  byId.get("preset-select").value = "gbnf-arithmetic";
  byId.get("preset-select").dispatch("change");
  byId.get("source-input").value = 'root ::= "hello"';
  byId.get("source-input").dispatch("input");
  assert.equal(byId.get("btn-load-sample").disabled, true);
  byId.get("btn-reset-decode").dispatch("click");
  byId.get("btn-step-char").dispatch("click");
  assert.equal(byId.get("decode-input").value, "h");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "valid-prefix",
  );
  // Clicking Load Sample while edited must not overwrite with stale preset sample
  byId.get("btn-load-sample").dispatch("click");
  assert.equal(byId.get("decode-input").value, "h");

  // Regression BUG-2: Custom EOS token ("</s>" at id 0) chip click must NOT append token text
  byId.get("vocab-input").value = JSON.stringify({
    tokens: ["</s>", "hello"],
    eos_token_id: 0,
  });
  byId.get("vocab-input").dispatch("input");
  byId.get("decode-input").value = "hello";
  byId.get("decode-input").dispatch("input");
  const customEosChip = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "0");
  assert.ok(customEosChip);
  assert.equal(customEosChip.getAttribute("data-allowed"), "true");
  assert.equal(customEosChip.getAttribute("data-eos"), "true");
  customEosChip.dispatch("click");
  assert.equal(byId.get("decode-input").value, "hello");

  // Regression MINOR-UX (a): Valid grammar + invalid vocab shows Vocab Invalid badge
  byId.get("vocab-input").value = "[broken json";
  byId.get("vocab-input").dispatch("input");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "vocab-invalid",
  );
  assert.equal(byId.get("decode-status-badge").textContent, "Vocab Invalid");

  // Regression MINOR-UX (b): >256-token vocab prioritizes allowed tokens and shows truncation notice
  byId.get("decode-input").value = "";
  byId.get("decode-input").dispatch("input");
  const bigVocab = Array.from({ length: 300 }, (_, i) =>
    i === 299 ? "hello" : `tok_${i}`,
  );
  byId.get("vocab-input").value = JSON.stringify(bigVocab);
  byId.get("vocab-input").dispatch("input");
  assert.equal(byId.get("mask-summary").getAttribute("data-allowed"), "1");
  assert.equal(byId.get("mask-summary").getAttribute("data-total"), "300");
  assert.ok(byId.get("mask-summary").textContent.includes("showing 256 of 300"));
  assert.equal(byId.get("mask-results-list").children.length, 256);
  const chip299 = byId
    .get("mask-results-list")
    .children.find(
      (c) =>
        c.getAttribute("data-id") === "299" &&
        c.getAttribute("data-allowed") === "true",
    );
  assert.ok(chip299);
  chip299.dispatch("click");
  assert.equal(byId.get("decode-input").value, "hello");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "complete",
  );

  // Regression R3: Vocab error after truncated vocab resets data-truncated="false",
  // and string eos_token_id ("0") triggers Vocab Invalid instead of coercing to -1.
  assert.equal(byId.get("mask-summary").getAttribute("data-truncated"), "true");
  byId.get("vocab-input").value = JSON.stringify({
    tokens: ["<eos>", "hello"],
    eos_token_id: "0",
  });
  byId.get("vocab-input").dispatch("input");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "vocab-invalid",
  );
  assert.equal(byId.get("mask-summary").getAttribute("data-truncated"), "false");

  // Regression R3: Newline / bare array <eos> vocab ("<eos>\nhello") marks <eos> with data-eos="true",
  // disallows it before completion, and allows it (non-clickable) once "hello" is complete.
  byId.get("decode-input").value = "";
  byId.get("decode-input").dispatch("input");
  byId.get("vocab-input").value = "<eos>\nhello";
  byId.get("vocab-input").dispatch("input");
  const eosBefore = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "0");
  assert.ok(eosBefore);
  assert.equal(eosBefore.getAttribute("data-eos"), "true");
  assert.equal(eosBefore.getAttribute("data-allowed"), "false");
  const helloChip = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "1");
  assert.ok(helloChip);
  assert.equal(helloChip.getAttribute("data-allowed"), "true");

  helloChip.dispatch("click");
  assert.equal(byId.get("decode-input").value, "hello");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "complete",
  );
  const eosComplete = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "0");
  assert.ok(eosComplete);
  assert.equal(eosComplete.getAttribute("data-eos"), "true");
  assert.equal(eosComplete.getAttribute("data-allowed"), "true");
  eosComplete.dispatch("click");
  assert.equal(byId.get("decode-input").value, "hello");

  // Object with omitted eos_token_id also auto-detects <eos>
  byId.get("vocab-input").value = JSON.stringify({ tokens: ["<eos>", "hello"] });
  byId.get("vocab-input").dispatch("input");
  const eosOmittedObj = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "0");
  assert.ok(eosOmittedObj);
  assert.equal(eosOmittedObj.getAttribute("data-eos"), "true");
  assert.equal(eosOmittedObj.getAttribute("data-allowed"), "true");

  // Regression R4: Invalid JSON vocab objects/elements/overflow must NOT fall through to token splitting,
  // while plain newline/comma vocabs starting with '{' or '[' MUST parse as token lists.
  byId.get("source-input").value = 'root ::= "{" "a" "}"';
  byId.get("source-input").dispatch("input");
  byId.get("decode-input").value = "";
  byId.get("decode-input").dispatch("input");

  const invalidVocabCases = [
    "{}",
    '{"eos_token_id": 0}',
    '{"tokens": "hello"}',
    '{"tokens": ["a"], "eos_token_id": 1e309}',
    '{"tokens": ["a"], "eos_token_id": 1e-999}',
    '{"tokens": ["a"], "eos_token_id": 1.00000000000000001}',
    '["a", 123]',
    "[broken json",
    '["a", "b"',
    '[\n"a",\n"b",\n]',
    '{"tokens": ["a", }',
    '[\n"a", "b",\n]',
    '[\n"a", "b"\n',
    '[\n"hello\\"world",\n]',
    '[\n  "\\"",\n]',
    '[\n"a" "b"\n]',
    '[\n1,\n2,\n]',
    '[\n123,\n456',
    '[\n{"a": 1},\n]',
    '[\n  true,\n  false,\n]',
    '[\n  null,\n]',
    '[\n  1,\n  2\n]\ntrailing',
  ];
  for (const badVocab of invalidVocabCases) {
    byId.get("vocab-input").value = badVocab;
    byId.get("vocab-input").dispatch("input");
    assert.equal(
      byId.get("decode-status-badge").getAttribute("data-status"),
      "vocab-invalid",
      `Expected vocab-invalid for ${badVocab}`,
    );
    assert.equal(
      byId.get("decode-status-badge").textContent,
      "Vocab Invalid",
      `Expected Vocab Invalid badge for ${badVocab}`,
    );
  }

  // Plain newline vocab starting with '{'
  byId.get("vocab-input").value = "{\n<eos>\na\n}";
  byId.get("vocab-input").dispatch("input");
  assert.notEqual(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "vocab-invalid",
  );
  assert.equal(byId.get("mask-summary").getAttribute("data-total"), "4");
  const nlBraceEos = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "1");
  assert.ok(nlBraceEos);
  assert.equal(nlBraceEos.getAttribute("data-eos"), "true");
  assert.equal(nlBraceEos.getAttribute("data-allowed"), "false");

  // Plain newline vocab with standalone quote/colon/comma tokens
  byId.get("vocab-input").value = '{\n}\n[\n]\n"\n:\n,\n<eos>';
  byId.get("vocab-input").dispatch("input");
  assert.notEqual(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "vocab-invalid",
  );
  assert.equal(byId.get("mask-summary").getAttribute("data-total"), "8");
  const nlSpecialEos = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "7");
  assert.ok(nlSpecialEos);
  assert.equal(nlSpecialEos.getAttribute("data-eos"), "true");

  // Plain comma vocab starting with '{'
  byId.get("vocab-input").value = "{, }, <eos>";
  byId.get("vocab-input").dispatch("input");
  assert.notEqual(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "vocab-invalid",
  );
  assert.equal(byId.get("mask-summary").getAttribute("data-total"), "3");
  const commaBraceEos = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "2");
  assert.ok(commaBraceEos);
  assert.equal(commaBraceEos.getAttribute("data-eos"), "true");

  // Plain comma vocab starting with '['
  byId.get("vocab-input").value = "[, ], <eos>";
  byId.get("vocab-input").dispatch("input");
  assert.notEqual(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "vocab-invalid",
  );
  assert.equal(byId.get("mask-summary").getAttribute("data-total"), "3");
  const commaBracketEos = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "2");
  assert.ok(commaBracketEos);
  assert.equal(commaBracketEos.getAttribute("data-eos"), "true");

  // Plain newline vocab starting with '['
  byId.get("vocab-input").value = "[\n<eos>\n]\n";
  byId.get("vocab-input").dispatch("input");
  assert.notEqual(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "vocab-invalid",
  );
  assert.equal(byId.get("mask-summary").getAttribute("data-total"), "3");
  const nlBracketEos = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "1");
  assert.ok(nlBracketEos);
  assert.equal(nlBracketEos.getAttribute("data-eos"), "true");

  // Plain newline vocab with '{' and numeric lines
  byId.get("vocab-input").value = "{\n1\n2";
  byId.get("vocab-input").dispatch("input");
  assert.notEqual(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "vocab-invalid",
  );
  assert.equal(byId.get("mask-summary").getAttribute("data-total"), "3");

  // Layer 2 Preset 1: Unique Array + multipleOf (auto-upgrade badge, mid-stream pruning, <eos> gate)
  byId.get("preset-select").value = "schema-l2-unique-multiple";
  byId.get("preset-select").dispatch("change");
  assert.equal(byId.get("compile-status").getAttribute("data-ok"), "true");
  assert.equal(
    byId.get("decoder-tier-badge").getAttribute("data-tier"),
    "layer2_stateful",
  );
  assert.ok(byId.get("decoder-tier-badge").textContent.includes("Layer 2"));
  assert.ok(byId.get("compiled-gbnf-preview").textContent.includes("Layer 2"));
  assert.ok(byId.get("compiled-gbnf-preview").textContent.includes("root ::="));

  byId.get("decode-input").value = "[0.25,";
  byId.get("decode-input").dispatch("input");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "valid-prefix",
  );
  // In preset vocab: #6 is "0.25]" (duplicate -> pruned), #7 is "0.3]" (not multipleOf 0.25 -> pruned), #8 is "0.5]" (allowed)
  const l2ChipDup = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "6");
  const l2ChipBadMult = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "7");
  const l2ChipGood = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "8");
  assert.equal(l2ChipDup.getAttribute("data-allowed"), "false");
  assert.equal(l2ChipBadMult.getAttribute("data-allowed"), "false");
  assert.equal(l2ChipGood.getAttribute("data-allowed"), "true");

  // Click allowed "0.5]" chip -> complete + <eos> allowed
  l2ChipGood.dispatch("click");
  assert.equal(byId.get("decode-input").value, "[0.25,0.5]");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "complete",
  );
  const l2EosChip = byId
    .get("mask-results-list")
    .children.find((c) => c.getAttribute("data-id") === "0");
  assert.equal(l2EosChip.getAttribute("data-allowed"), "true");

  // Duplicate typed directly is rejected mid-stream
  byId.get("decode-input").value = "[0.25,0.25]";
  byId.get("decode-input").dispatch("input");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "rejected",
  );
  assert.ok(byId.get("decode-step-error").textContent.length > 0);

  // Layer 2 Preset 2: Overlapping oneOf blocks <eos> on 15, allows on 9
  byId.get("preset-select").value = "schema-l2-overlapping-oneof";
  byId.get("preset-select").dispatch("change");
  assert.equal(
    byId.get("decoder-tier-badge").getAttribute("data-tier"),
    "layer2_stateful",
  );
  byId.get("decode-input").value = "15";
  byId.get("decode-input").dispatch("input");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "valid-prefix",
  );
  assert.equal(
    byId
      .get("mask-results-list")
      .children.find((c) => c.getAttribute("data-id") === "0")
      .getAttribute("data-allowed"),
    "false",
  );
  assert.ok(byId.get("decode-step-error").textContent.includes("oneOf"));

  byId.get("btn-load-sample").dispatch("click");
  assert.equal(byId.get("decode-input").value, "9");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "complete",
  );
  assert.equal(
    byId
      .get("mask-results-list")
      .children.find((c) => c.getAttribute("data-id") === "0")
      .getAttribute("data-allowed"),
    "true",
  );

  // Layer 2 Preset 3: if/then/else + unevaluatedProperties
  byId.get("preset-select").value = "schema-l2-if-then-unevaluated";
  byId.get("preset-select").dispatch("change");
  assert.equal(
    byId.get("decoder-tier-badge").getAttribute("data-tier"),
    "layer2_stateful",
  );
  byId.get("btn-load-sample").dispatch("click");
  assert.equal(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "complete",
  );
  assert.equal(
    byId
      .get("mask-results-list")
      .children.find((c) => c.getAttribute("data-id") === "0")
      .getAttribute("data-allowed"),
    "true",
  );

  byId.get("decode-input").value = '{"kind":"card","last4":"4242","extra":1}';
  byId.get("decode-input").dispatch("input");
  assert.notEqual(
    byId.get("decode-status-badge").getAttribute("data-status"),
    "complete",
  );
  assert.equal(
    byId
      .get("mask-results-list")
      .children.find((c) => c.getAttribute("data-id") === "0")
      .getAttribute("data-allowed"),
    "false",
  );

  // Regression R6: Defensive runtime-error handling across compile, decode, and Step candidate-probe
  const ids = [
    "engine-status",
    "mode-schema",
    "mode-gbnf",
    "preset-select",
    "source-gutter",
    "source-input",
    "decoder-tier-badge",
    "compile-status",
    "diagnostics-list",
    "rules-list",
    "compiled-gbnf-preview",
    "decode-status-badge",
    "active-stacks-count",
    "btn-step-char",
    "btn-load-sample",
    "btn-reset-decode",
    "decode-step-error",
    "decode-input",
    "decode-prefix-view",
    "next-chars-summary",
    "next-ranges-chips",
    "vocab-preset-select",
    "mask-summary",
    "vocab-input",
    "mask-results-list",
  ];
  const errDom1 = createMockDom(ids);
  const throwingCompileBridge = {
    ...bridge,
    compile_schema_playground() {
      throw new Error("injected compile failure");
    },
  };
  appMod.initPlayground({ document: errDom1.document, bridge: throwingCompileBridge });
  assert.equal(
    errDom1.byId.get("compile-status").getAttribute("data-status"),
    "runtime-error",
  );
  assert.equal(errDom1.byId.get("compile-status").textContent, "Runtime Error");
  assert.equal(
    errDom1.byId.get("decode-status-badge").getAttribute("data-status"),
    "runtime-error",
  );
  assert.equal(errDom1.byId.get("decode-status-badge").textContent, "Runtime Error");

  const errDom2 = createMockDom(ids);
  let throwStep = false;
  const throwingStepBridge = {
    ...bridge,
    step_decode_playground(...args) {
      if (throwStep) {
        throw new Error("injected step probe failure");
      }
      return bridge.step_decode_playground(...args);
    },
  };
  appMod.initPlayground({ document: errDom2.document, bridge: throwingStepBridge });
  errDom2.byId.get("source-input").value = '{"type":"integer"}';
  errDom2.byId.get("source-input").dispatch("input");
  errDom2.byId.get("decode-input").value = "1";
  errDom2.byId.get("decode-input").dispatch("input");
  throwStep = true;
  errDom2.byId.get("btn-step-char").dispatch("click");
  assert.equal(errDom2.byId.get("decode-input").value, "1");
  assert.equal(
    errDom2.byId.get("decode-status-badge").getAttribute("data-status"),
    "runtime-error",
  );
  assert.equal(errDom2.byId.get("decode-status-badge").textContent, "Runtime Error");

  console.log("[Suite B3] PASS");
}

function findChromeBinary() {
  const candidates = [];
  if (process.env.CHROME_BIN) {
    candidates.push(process.env.CHROME_BIN);
  }
  const msPlaywrightDir = path.join(os.homedir(), "Library", "Caches", "ms-playwright");
  if (fs.existsSync(msPlaywrightDir)) {
    const entries = fs
      .readdirSync(msPlaywrightDir)
      .filter((e) => e.startsWith("chromium-"))
      .sort()
      .reverse();
    for (const entry of entries) {
      candidates.push(
        path.join(
          msPlaywrightDir,
          entry,
          "chrome-mac-arm64",
          "Google Chrome for Testing.app",
          "Contents",
          "MacOS",
          "Google Chrome for Testing",
        ),
        path.join(
          msPlaywrightDir,
          entry,
          "chrome-mac-x64",
          "Google Chrome for Testing.app",
          "Contents",
          "MacOS",
          "Google Chrome for Testing",
        ),
        path.join(msPlaywrightDir, entry, "chrome-linux", "chrome"),
      );
    }
  }
  candidates.push(
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/usr/bin/google-chrome",
    "/usr/bin/chromium",
    "/usr/bin/chromium-browser",
  );
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return p;
    }
  }
  return null;
}

class CdpClient {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.listeners = new Map();
  }
  async connect() {
    await new Promise((resolve, reject) => {
      this.ws.addEventListener("open", resolve, { once: true });
      this.ws.addEventListener("error", reject, { once: true });
    });
    this.ws.addEventListener("message", (evt) => {
      const msg = JSON.parse(String(evt.data));
      if (msg.id !== undefined) {
        const entry = this.pending.get(msg.id);
        if (entry) {
          this.pending.delete(msg.id);
          if (msg.error) {
            entry.reject(new Error(`${entry.method}: ${msg.error.message}`));
          } else {
            entry.resolve(msg.result);
          }
        }
      } else if (msg.method) {
        for (const fn of this.listeners.get(msg.method) || []) {
          fn(msg.params || {});
        }
      }
    });
  }
  on(method, fn) {
    if (!this.listeners.has(method)) this.listeners.set(method, []);
    this.listeners.get(method).push(fn);
  }
  send(method, params = {}) {
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject, method });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }
  async evalExpr(expression) {
    const res = await this.send("Runtime.evaluate", {
      expression,
      awaitPromise: true,
      returnByValue: true,
    });
    if (res.exceptionDetails) {
      throw new Error(
        `Browser JS exception: ${res.exceptionDetails.text || JSON.stringify(res.exceptionDetails)}`,
      );
    }
    return res.result ? res.result.value : undefined;
  }
  close() {
    this.ws.close();
  }
}

async function waitFor(fn, timeoutMs = 10000, label = "condition") {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    const val = await fn();
    if (val) return val;
    await new Promise((r) => setTimeout(r, 50));
  }
  throw new Error(`Timed out waiting for ${label}`);
}

async function runSuiteB4(stageDir) {
  const chromeBin = findChromeBinary();
  if (!chromeBin || typeof WebSocket !== "function") {
    const reason = !chromeBin
      ? "Headless Chrome/Chromium binary not found"
      : "Node global WebSocket unavailable";
    if (REQUIRE_BROWSER) {
      throw new Error(`[Suite B4] Required browser check failed: ${reason}`);
    }
    console.log(`[Suite B4] [SKIP] ${reason}`);
    return;
  }

  console.log(`[Suite B4] Launching headless Chromium CDP verification (${chromeBin})...`);
  const { server, port } = await startStaticServer(stageDir);
  const userDataDir = fs.mkdtempSync(path.join(os.tmpdir(), "moon-gbnf-cdp-"));
  const proc = spawn(
    chromeBin,
    [
      "--headless=new",
      "--no-sandbox",
      "--disable-gpu",
      "--disable-dev-shm-usage",
      "--remote-debugging-port=0",
      `--user-data-dir=${userDataDir}`,
      "about:blank",
    ],
    { stdio: ["ignore", "pipe", "pipe"] },
  );

  let stderrBuf = "";
  let cdp = null;
  const exitPromise = new Promise((resolve) => {
    proc.once("exit", resolve);
  });

  try {
    const wsBaseUrl = await new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        reject(new Error(`Timed out waiting for DevTools URL. stderr:\n${stderrBuf}`));
      }, 30000);
      proc.stderr.on("data", (chunk) => {
        stderrBuf += chunk.toString("utf8");
        const m = stderrBuf.match(/DevTools listening on (ws:\/\/[^\s]+)/);
        if (m) {
          clearTimeout(timer);
          resolve(m[1]);
        }
      });
      proc.once("exit", (code) => {
        clearTimeout(timer);
        reject(new Error(`Chrome exited prematurely (${code}). stderr:\n${stderrBuf}`));
      });
    });

    const parsedWs = new URL(wsBaseUrl);
    const pageTarget = await waitFor(async () => {
      const listResp = await fetch(`http://127.0.0.1:${parsedWs.port}/json/list`);
      const targets = await listResp.json();
      const found = targets.find((t) => t.type === "page") || targets[0];
      if (found && found.webSocketDebuggerUrl) {
        return found;
      }
      const newResp = await fetch(
        `http://127.0.0.1:${parsedWs.port}/json/new?about:blank`,
        { method: "PUT" },
      );
      if (newResp.ok) {
        const created = await newResp.json();
        if (created && created.webSocketDebuggerUrl) {
          return created;
        }
      }
      return null;
    }, 5000, "CDP page target");

    cdp = new CdpClient(pageTarget.webSocketDebuggerUrl);
    await cdp.connect();

    const browserErrors = [];
    cdp.on("Runtime.exceptionThrown", (params) => {
      browserErrors.push(`Runtime.exceptionThrown: ${JSON.stringify(params.exceptionDetails)}`);
    });
    cdp.on("Runtime.consoleAPICalled", (params) => {
      if (params.type === "error") {
        browserErrors.push(`console.error: ${JSON.stringify(params.args)}`);
      }
    });
    cdp.on("Network.responseReceived", (params) => {
      if (params.response && params.response.status >= 400) {
        browserErrors.push(`HTTP ${params.response.status} for ${params.response.url}`);
      }
    });

    await cdp.send("Page.enable");
    await cdp.send("Runtime.enable");
    await cdp.send("Network.enable");

    // Navigate to GitHub Pages subpath URL to verify relative ./vendor/playground_bridge.js
    await cdp.send("Page.navigate", { url: `http://127.0.0.1:${port}/moon-gbnf/` });

    await waitFor(async () => {
      const state = await cdp.evalExpr(
        'document.getElementById("engine-status")?.getAttribute("data-state")',
      );
      return state === "ready";
    }, 15000, "ESM bridge ready");

    // 1. Verify schema-regex-pattern initial compile & allOf schema edit
    const initOk = await cdp.evalExpr(
      'document.getElementById("compile-status").getAttribute("data-ok")',
    );
    assert.equal(initOk, "true");

    await cdp.evalExpr(`(() => {
      const src = document.getElementById("source-input");
      src.value = JSON.stringify({
        allOf: [
          { type: "object", properties: { tag: { type: "string", pattern: "^[A-Z]{2}$" } }, required: ["tag"] },
          { type: "object", properties: { count: { type: "integer", minimum: 1, maximum: 9 } }, required: ["count"] }
        ],
        properties: { tag: true, count: true },
        additionalProperties: false
      }, null, 2);
      src.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    const schemaGbnf = await cdp.evalExpr(
      'document.getElementById("compiled-gbnf-preview").textContent',
    );
    assert.ok(schemaGbnf.includes("root ::="));

    // 2. Switch to GBNF mode & verify LeftRecursion + UndefinedRule diagnostics
    await cdp.evalExpr(`(() => {
      document.getElementById("mode-gbnf").click();
      const src = document.getElementById("source-input");
      src.value = 'root ::= expr " " missing_rule\\nexpr ::= expr "+" term | term\\nterm ::= [0-9]+';
      src.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    const diagCodes = await cdp.evalExpr(
      'Array.from(document.querySelectorAll(".diagnostic-card")).map(el => el.getAttribute("data-code"))',
    );
    assert.ok(diagCodes.includes("LeftRecursion"));
    assert.ok(diagCodes.includes("UndefinedRule"));
    const gutterHasErr = await cdp.evalExpr(
      'document.querySelector(\'.gutter-line[data-line="2"]\').classList.contains("has-error")',
    );
    assert.equal(gutterHasErr, true);

    // 3. Switch to valid GBNF and test char-by-char incremental decoding + token mask
    await cdp.evalExpr(`(() => {
      const sel = document.getElementById("preset-select");
      sel.value = "gbnf-arithmetic";
      sel.dispatchEvent(new Event("change", { bubbles: true }));
    })()`);

    // Partial prefix "12 +" -> valid-prefix
    await cdp.evalExpr(`(() => {
      const inp = document.getElementById("decode-input");
      inp.value = "12 +";
      inp.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "valid-prefix",
    );
    const nextSummary = await cdp.evalExpr(
      'document.getElementById("next-chars-summary").textContent',
    );
    assert.ok(nextSummary.includes("0-9"));

    // Complete input "12 + 34" -> complete + EOS allowed
    await cdp.evalExpr(`(() => {
      const inp = document.getElementById("decode-input");
      inp.value = "12 + 34";
      inp.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "complete",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-allowed")',
      ),
      "true",
    );

    // Rejected input "12 + x" -> rejected at index 5
    await cdp.evalExpr(`(() => {
      const inp = document.getElementById("decode-input");
      inp.value = "12 + x";
      inp.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "rejected",
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("decode-status-badge").textContent'),
      "Rejected at index 5",
    );

    // 4. Regression BUG-1: Edit #source-input away from preset, reset, Step +1 char -> "h" (valid-prefix)
    await cdp.evalExpr(`(() => {
      const sel = document.getElementById("preset-select");
      sel.value = "gbnf-arithmetic";
      sel.dispatchEvent(new Event("change", { bubbles: true }));
      const src = document.getElementById("source-input");
      src.value = 'root ::= "hello"';
      src.dispatchEvent(new Event("input", { bubbles: true }));
      document.getElementById("btn-reset-decode").click();
      document.getElementById("btn-step-char").click();
    })()`);
    assert.equal(
      await cdp.evalExpr('document.getElementById("btn-load-sample").disabled'),
      true,
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("decode-input").value'),
      "h",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "valid-prefix",
    );

    // 5. Regression BUG-2: Custom EOS token "</s>" at id 0 click does not append text
    await cdp.evalExpr(`(() => {
      const vocab = document.getElementById("vocab-input");
      vocab.value = '{"tokens":["</s>","hello"],"eos_token_id":0}';
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
      const inp = document.getElementById("decode-input");
      inp.value = "hello";
      inp.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-allowed")',
      ),
      "true",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-eos")',
      ),
      "true",
    );
    await cdp.evalExpr('document.querySelector(\'.token-chip[data-id="0"]\').click()');
    assert.equal(
      await cdp.evalExpr('document.getElementById("decode-input").value'),
      "hello",
    );

    // 6. Regression MINOR-UX (a): Valid grammar + invalid vocab -> data-status="vocab-invalid"
    await cdp.evalExpr(`(() => {
      const vocab = document.getElementById("vocab-input");
      vocab.value = "[broken json";
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "vocab-invalid",
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("decode-status-badge").textContent'),
      "Vocab Invalid",
    );

    // 7. Regression MINOR-UX (b): 300-token vocab where only #299 is allowed renders #299 and lets user click it
    await cdp.evalExpr(`(() => {
      document.getElementById("btn-reset-decode").click();
      const bigVocab = Array.from({ length: 300 }, (_, i) => (i === 299 ? "hello" : "tok_" + i));
      const vocab = document.getElementById("vocab-input");
      vocab.value = JSON.stringify(bigVocab);
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.ok(
      (
        await cdp.evalExpr('document.getElementById("mask-summary").textContent')
      ).includes("showing 256 of 300"),
    );
    assert.equal(
      await cdp.evalExpr(
        'Boolean(document.querySelector(\'.token-chip[data-id="299"][data-allowed="true"]\'))',
      ),
      true,
    );
    await cdp.evalExpr(
      'document.querySelector(\'.token-chip[data-id="299"][data-allowed="true"]\').click()',
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("decode-input").value'),
      "hello",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "complete",
    );

    // 8. Regression R3: Error after >256-token vocab resets data-truncated="false",
    // string eos_token_id triggers vocab-invalid, and newline/bare array "<eos>\nhello"
    // marks <eos> with data-eos="true", disallows before completion, and allows (non-clickable) on completion.
    assert.equal(
      await cdp.evalExpr('document.getElementById("mask-summary").getAttribute("data-truncated")'),
      "true",
    );
    await cdp.evalExpr(`(() => {
      const vocab = document.getElementById("vocab-input");
      vocab.value = JSON.stringify({ tokens: ["<eos>", "hello"], eos_token_id: "0" });
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "vocab-invalid",
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("mask-summary").getAttribute("data-truncated")'),
      "false",
    );

    await cdp.evalExpr(`(() => {
      document.getElementById("btn-reset-decode").click();
      const vocab = document.getElementById("vocab-input");
      vocab.value = "<eos>\\nhello";
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-eos")',
      ),
      "true",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-allowed")',
      ),
      "false",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="1"]\').getAttribute("data-allowed")',
      ),
      "true",
    );
    await cdp.evalExpr('document.querySelector(\'.token-chip[data-id="1"]\').click()');
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "complete",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-eos")',
      ),
      "true",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-allowed")',
      ),
      "true",
    );
    await cdp.evalExpr('document.querySelector(\'.token-chip[data-id="0"]\').click()');
    assert.equal(
      await cdp.evalExpr('document.getElementById("decode-input").value'),
      "hello",
    );

    // 9. Regression R4 (Chromium CDP): Invalid JSON vocab objects/elements/overflow must yield
    // "Vocab Invalid", while plain newline/comma vocabs starting with '{' or '[' parse as token lists.
    await cdp.evalExpr(`(() => {
      const src = document.getElementById("source-input");
      src.value = 'root ::= "{" "a" "}"';
      src.dispatchEvent(new Event("input", { bubbles: true }));
      document.getElementById("btn-reset-decode").click();
    })()`);
    const browserInvalidVocabs = [
      "{}",
      '{"eos_token_id": 0}',
      '{"tokens": "hello"}',
      '{"tokens": ["a"], "eos_token_id": 1e309}',
      '["a", 123]',
      "[broken json",
      '["a", "b"',
      '[\n"a",\n"b",\n]',
      '{"tokens": ["a", }',
      '[\n"a", "b",\n]',
      '[\n"a", "b"\n',
      '[\n"hello\\"world",\n]',
      '[\n  "\\"",\n]',
      '[\n"a" "b"\n]',
      '[\n1,\n2,\n]',
      '[\n123,\n456',
      '[\n{"a": 1},\n]',
      '[\n  true,\n  false,\n]',
      '[\n  null,\n]',
      '[\n  1,\n  2\n]\ntrailing',
    ];
    for (const badVocab of browserInvalidVocabs) {
      await cdp.evalExpr(`(() => {
        const vocab = document.getElementById("vocab-input");
        vocab.value = ${JSON.stringify(badVocab)};
        vocab.dispatchEvent(new Event("input", { bubbles: true }));
      })()`);
      assert.equal(
        await cdp.evalExpr(
          'document.getElementById("decode-status-badge").getAttribute("data-status")',
        ),
        "vocab-invalid",
        `Browser expected vocab-invalid for ${badVocab}`,
      );
      assert.equal(
        await cdp.evalExpr('document.getElementById("decode-status-badge").textContent'),
        "Vocab Invalid",
        `Browser expected Vocab Invalid text for ${badVocab}`,
      );
    }

    await cdp.evalExpr(`(() => {
      const vocab = document.getElementById("vocab-input");
      vocab.value = ${JSON.stringify("{\n<eos>\na\n}")};
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.notEqual(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "vocab-invalid",
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("mask-summary").getAttribute("data-total")'),
      "4",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="1"]\').getAttribute("data-eos")',
      ),
      "true",
    );

    await cdp.evalExpr(`(() => {
      const vocab = document.getElementById("vocab-input");
      vocab.value = ${JSON.stringify("{, }, <eos>")};
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.notEqual(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "vocab-invalid",
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("mask-summary").getAttribute("data-total")'),
      "3",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="2"]\').getAttribute("data-eos")',
      ),
      "true",
    );

    await cdp.evalExpr(`(() => {
      const vocab = document.getElementById("vocab-input");
      vocab.value = ${JSON.stringify('{\n}\n[\n]\n"\n:\n,\n<eos>')};
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.notEqual(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "vocab-invalid",
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("mask-summary").getAttribute("data-total")'),
      "8",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="7"]\').getAttribute("data-eos")',
      ),
      "true",
    );

    await cdp.evalExpr(`(() => {
      const vocab = document.getElementById("vocab-input");
      vocab.value = ${JSON.stringify("[, ], <eos>")};
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.notEqual(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "vocab-invalid",
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("mask-summary").getAttribute("data-total")'),
      "3",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="2"]\').getAttribute("data-eos")',
      ),
      "true",
    );

    await cdp.evalExpr(`(() => {
      const vocab = document.getElementById("vocab-input");
      vocab.value = ${JSON.stringify("[\n<eos>\n]\n")};
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.notEqual(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "vocab-invalid",
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("mask-summary").getAttribute("data-total")'),
      "3",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="1"]\').getAttribute("data-eos")',
      ),
      "true",
    );

    await cdp.evalExpr(`(() => {
      const vocab = document.getElementById("vocab-input");
      vocab.value = ${JSON.stringify("{\n1\n2")};
      vocab.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.notEqual(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "vocab-invalid",
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("mask-summary").getAttribute("data-total")'),
      "3",
    );

    // 10. Layer 2 Showcase (Chromium CDP): Decoder Tier Badge, mid-stream pruning, and <eos> gating
    await cdp.evalExpr(`(() => {
      const sel = document.getElementById("preset-select");
      sel.value = "schema-l2-unique-multiple";
      sel.dispatchEvent(new Event("change", { bubbles: true }));
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decoder-tier-badge").getAttribute("data-tier")',
      ),
      "layer2_stateful",
    );
    assert.ok(
      (
        await cdp.evalExpr('document.getElementById("decoder-tier-badge").textContent')
      ).includes("Layer 2"),
    );
    assert.equal(
      await cdp.evalExpr('document.getElementById("compile-status").getAttribute("data-ok")'),
      "true",
    );
    assert.ok(
      (
        await cdp.evalExpr('document.getElementById("compiled-gbnf-preview").textContent')
      ).includes("Layer 2"),
    );

    // Mid-stream pruning at "[0.25,": duplicate "0.25]" (#6) and non-multiple "0.3]" (#7) blocked; "0.5]" (#8) allowed
    await cdp.evalExpr(`(() => {
      const inp = document.getElementById("decode-input");
      inp.value = "[0.25,";
      inp.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="6"]\').getAttribute("data-allowed")',
      ),
      "false",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="7"]\').getAttribute("data-allowed")',
      ),
      "false",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="8"]\').getAttribute("data-allowed")',
      ),
      "true",
    );
    await cdp.evalExpr('document.querySelector(\'.token-chip[data-id="8"]\').click()');
    assert.equal(
      await cdp.evalExpr('document.getElementById("decode-input").value'),
      "[0.25,0.5]",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "complete",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-allowed")',
      ),
      "true",
    );

    // Overlapping oneOf: 15 blocks <eos>; 9 allows <eos>
    await cdp.evalExpr(`(() => {
      const sel = document.getElementById("preset-select");
      sel.value = "schema-l2-overlapping-oneof";
      sel.dispatchEvent(new Event("change", { bubbles: true }));
      const inp = document.getElementById("decode-input");
      inp.value = "15";
      inp.dispatchEvent(new Event("input", { bubbles: true }));
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "valid-prefix",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-allowed")',
      ),
      "false",
    );
    await cdp.evalExpr('document.getElementById("btn-load-sample").click()');
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "complete",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-allowed")',
      ),
      "true",
    );

    // if/then/else + unevaluatedProperties preset
    await cdp.evalExpr(`(() => {
      const sel = document.getElementById("preset-select");
      sel.value = "schema-l2-if-then-unevaluated";
      sel.dispatchEvent(new Event("change", { bubbles: true }));
      document.getElementById("btn-load-sample").click();
    })()`);
    assert.equal(
      await cdp.evalExpr(
        'document.getElementById("decode-status-badge").getAttribute("data-status")',
      ),
      "complete",
    );
    assert.equal(
      await cdp.evalExpr(
        'document.querySelector(\'.token-chip[data-id="0"]\').getAttribute("data-allowed")',
      ),
      "true",
    );

    assert.deepEqual(browserErrors, []);
    console.log("[Suite B4] PASS");
  } finally {
    if (cdp) {
      try {
        await cdp.send("Browser.close");
      } catch {
        // Ignore close error if already closing
      }
      cdp.close();
    }
    const killTimer = setTimeout(() => {
      if (!proc.killed) proc.kill("SIGKILL");
    }, 2000);
    await exitPromise;
    clearTimeout(killTimer);
    server.closeAllConnections();
    await new Promise((resolve) => server.close(resolve));
    fs.rmSync(userDataDir, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 });
  }
}

async function main() {
  const bridgePath = resolveBridgePath();
  const stageDir = resolveStageDir();
  const bridge = await import(pathToFileURL(bridgePath).href);

  await runSuiteA(bridge);
  runSuiteB1();
  await runSuiteB2(stageDir);
  await runSuiteB3(bridge);
  await runSuiteB4(stageDir);
  console.log("ALL PLAYGROUND VERIFICATION SUITES PASSED.");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
