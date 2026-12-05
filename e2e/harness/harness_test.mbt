// Copyright 2026 eprogressing
//
// Original MoonBit E2E test code in this file is licensed under the Apache
// License, Version 2.0 (see LICENSE and NOTICE).
//
// Third-party attribution:
// This test file exercises embedded GBNF grammar fixtures (`arithmetic.gbnf`,
// `c.gbnf`, `chess.gbnf`, `english.gbnf`, `japanese.gbnf`, `json.gbnf`,
// `json_arr.gbnf`, `list.gbnf`) derived verbatim from `ggml-org/llama.cpp`
// (`https://github.com/ggml-org/llama.cpp`, `grammars/*.gbnf`) under the MIT
// License:
//   Copyright (c) 2023-2026 The ggml authors
// The full verbatim MIT License text is distributed in
// `licenses/LICENSE-llama.cpp-MIT.txt`, `THIRD_PARTY_LICENSES.md`, and
// `e2e/fixtures/LICENSE_ATTRIBUTIONS.md`.

///|
test "E1-INFRA-01 harness compiles and asserts GBNF and JSON Schema via public API" {
  let gbnf =
    #|root ::= "ok:" [0-9]+
  @harness.assert_gbnf_accepts(gbnf, "ok:42")
  @harness.assert_gbnf_rejects(gbnf, "no:42")
  let err = @harness.assert_gbnf_compile_error("root ::= undefined_rule")
  match err {
    ValidationFailed(issues) => assert_true(issues.length() > 0)
    ParseFailed(_) => fail("expected ValidationFailed for undefined_rule")
  }
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "ok": { "type": "boolean" },
    #|    "tag": { "enum": ["alpha", "beta"] }
    #|  },
    #|  "required": ["ok", "tag"]
    #|}
  @harness.assert_schema_accepts(schema, "{\"ok\": true, \"tag\": \"alpha\"}")
  @harness.assert_schema_rejects(schema, "{\"ok\": true, \"tag\": \"gamma\"}")
  let serr = @harness.assert_schema_error("{not valid json")
  match serr {
    InvalidJson(_) => ()
    _ => fail("expected InvalidJson for malformed JSON schema")
  }
}

///|
test "E1-INFRA-02 harness trajectory and masked decoding helpers" {
  let gbnf =
    #|root ::= "{" ws "\"a\":" ws ("true" | "false") ws "}"
    #|ws ::= " "?
  let traj = @harness.decode_trajectory(gbnf, ["{\"a\": ", "true", "}"])
  assert_eq(traj.all_accepted, true)
  assert_eq(traj.accepted_count, 3)
  assert_eq(traj.rejected_at, None)
  assert_eq(traj.is_complete, true)
  assert_eq(traj.consumed, "{\"a\": true}")
  assert_eq(traj.step_complete, [false, false, true])
  let bad_traj = @harness.decode_trajectory(gbnf, ["{\"a\": ", "maybe", "}"])
  assert_eq(bad_traj.all_accepted, false)
  assert_eq(bad_traj.accepted_count, 1)
  assert_eq(bad_traj.rejected_at, Some(1))
  assert_eq(bad_traj.rejected_token, Some("maybe"))
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": { "flag": { "enum": ["yes", "no"] } },
    #|  "required": ["flag"]
    #|}
  let straj = @harness.decode_schema_trajectory(schema, [
    "{\"flag\": \"", "yes", "\"}",
  ])
  assert_eq(straj.all_accepted, true)
  assert_eq(straj.is_complete, true)
  let vocab = ["<eos>", "{\"a\": ", "true", "false", "bad", "}"]
  let masked = @harness.decode_masked_trajectory(
    gbnf,
    vocab,
    [1, 2, 5, 0],
    eos_token_id=0,
  )
  assert_eq(masked.all_allowed_and_accepted, true)
  assert_eq(masked.accepted_count, 4)
  assert_eq(masked.eos_allowed_at_end, true)
  assert_eq(masked.is_complete, true)
  assert_eq(masked.consumed, "{\"a\": true}")
  let masked_bad = @harness.decode_masked_trajectory(
    gbnf,
    vocab,
    [1, 4, 5],
    eos_token_id=0,
  )
  assert_eq(masked_bad.all_allowed_and_accepted, false)
  assert_eq(masked_bad.failed_step, Some(1))
  assert_eq(masked_bad.failed_token_id, Some(4))
}

///|
fn vocab_fnv1a(vocab : Array[String]) -> UInt32 {
  let mut h : UInt32 = 0x811c9dc5U
  for s in vocab {
    for ch in s {
      let cp = ch.to_int().reinterpret_as_uint()
      h = h ^ (cp & 0xffU)
      h = h * 0x01000193U
      h = h ^ ((cp >> 8) & 0xffU)
      h = h * 0x01000193U
      h = h ^ ((cp >> 16) & 0xffU)
      h = h * 0x01000193U
    }
    h = h ^ 0xffU
    h = h * 0x01000193U
  }
  h
}

///|
test "E1-INFRA-03 harness build_vocab 32768 65536 128000 invariants" {
  let sizes = [32768, 65536, 128000]
  let expected_hashes : Array[UInt32] = [0x30c85600U, 0x95b9870aU, 0xa5c5e0b6U]
  for i = 0; i < sizes.length(); i = i + 1 {
    let size = sizes[i]
    let vocab = @harness.build_vocab(size)
    assert_eq(vocab.length(), size)
    assert_eq(vocab[0], "<eos>")
    let seen : Map[String, Bool] = Map([])
    for tok in vocab {
      if seen.contains(tok) {
        fail("duplicate token in build_vocab(\{size}): \{repr(tok)}")
      }
      seen[tok] = true
    }
    assert_true(seen.contains("true"))
    assert_true(seen.contains("中文"))
    assert_true(seen.contains("🚀"))
    assert_eq(vocab_fnv1a(vocab), expected_hashes[i])
  }
  // Verify determinism and prefix consistency across sizes
  let v32 = @harness.build_vocab(32768)
  let v64 = @harness.build_vocab(65536)
  for i = 0; i < 1000; i = i + 1 {
    assert_eq(v32[i], v64[i])
  }
  assert_eq(v32[16], "!")
  assert_eq(v32[111], "[]")
  assert_eq(v32[1167], "café")
  assert_eq(v32[10000], "中fy/kzé")
  assert_eq(v32[32767], "-ih0zé")
}

///|
test "E1-INFRA-04 harness compiles all 8 verbatim llama.cpp fixtures" {
  let names = @harness.all_fixture_names()
  assert_eq(names.length(), 8)
  for name in names {
    match @harness.get_fixture_gbnf(name) {
      Some(gbnf) => {
        let _ = @harness.compile_gbnf_ok(gbnf)
      }
      None => fail("missing fixture \{name}")
    }
  }
  @harness.assert_gbnf_accepts(@harness.fixture_arithmetic(), "x+2*(y-3)=10\n")
  @harness.assert_gbnf_accepts(
    @harness.fixture_c(),
    "int main(){int x = 1;return x;}",
  )
  @harness.assert_gbnf_accepts(
    @harness.fixture_chess(),
    "1. e4 e5\n2. Nf3 Nc6\n",
  )
  @harness.assert_gbnf_accepts(@harness.fixture_english(), "Hello, world! 2026")
  @harness.assert_gbnf_accepts(
    @harness.fixture_japanese(),
    "こんにちは 世界",
  )
  @harness.assert_gbnf_accepts(
    @harness.fixture_json(),
    "{\"k\": [1, true, null]}",
  )
  @harness.assert_gbnf_accepts(@harness.fixture_json_arr(), "[\n1,\n\"a\"\n]")
  @harness.assert_gbnf_accepts(@harness.fixture_list(), "- first\n- second\n")
}
