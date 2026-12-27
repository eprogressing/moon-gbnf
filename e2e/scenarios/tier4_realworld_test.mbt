// Copyright 2026 eprogressing
//
// Original MoonBit E2E test code in this file is licensed under the Apache
// License, Version 2.0 (see LICENSE and NOTICE).
//
// Third-party attribution:
// This test file exercises GBNF grammar fixtures (`arithmetic.gbnf`, `c.gbnf`,
// `chess.gbnf`, `japanese.gbnf`, `json_arr.gbnf`) derived verbatim from
// `ggml-org/llama.cpp` (`https://github.com/ggml-org/llama.cpp`,
// `grammars/*.gbnf`) under the MIT License:
//   Copyright (c) 2023-2026 The ggml authors
// The full verbatim MIT License text is distributed in
// `licenses/LICENSE-llama.cpp-MIT.txt`, `THIRD_PARTY_LICENSES.md`, and
// `e2e/fixtures/LICENSE_ATTRIBUTIONS.md`.

///|
fn find_tok_id(vocab : Array[String], tok : String) -> Int32? {
  for i = 0; i < vocab.length(); i = i + 1 {
    if vocab[i] == tok {
      return Some(i)
    }
  }
  None
}

///|
fn ids_contains(ids : Array[Int32], target : Int32) -> Bool {
  for id in ids {
    if id == target {
      return true
    }
  }
  false
}

///|
#callsite(autofill(loc))
fn assert_masked(
  vocab : Array[String],
  mask : Array[Bool],
  tok : String,
  expected : Bool,
  label : String,
  loc~ : SourceLoc,
) -> Unit raise {
  match find_tok_id(vocab, tok) {
    Some(idx) =>
      if mask[idx] != expected {
        fail(
          "[\{label}] expected mask[\{idx}] (\{repr(tok)}) == \{expected}, got \{mask[idx]}",
          loc~,
        )
      }
    None =>
      fail(
        "[\{label}] token \{repr(tok)} missing from vocab (len=\{vocab.length()})",
        loc~,
      )
  }
}

///|
test "E4-T4-01 Scenario 1 multi-tool API function calling with allOf pattern bounds additionalProperties and 32k mask" {
  let schema =
    #|{
    #|  "$defs": {
    #|    "Envelope": {
    #|      "type": "object",
    #|      "properties": {
    #|        "call_id": { "type": "string", "pattern": "^call_[A-Za-z0-9]{4}$" },
    #|        "timeout_ms": { "type": "integer", "minimum": 100, "maximum": 30000 },
    #|        "retries": { "type": "integer", "minimum": 0, "maximum": 5 }
    #|      },
    #|      "required": ["call_id", "timeout_ms"]
    #|    }
    #|  },
    #|  "allOf": [
    #|    { "$ref": "#/$defs/Envelope" },
    #|    {
    #|      "properties": {
    #|        "action": { "enum": ["search", "fetch"] },
    #|        "query": { "type": "string", "pattern": "^[A-Za-z0-9_ .-]{1,24}$" },
    #|        "limit": { "type": "integer", "exclusiveMinimum": 0, "maximum": 100 },
    #|        "tags": {
    #|          "type": "object",
    #|          "additionalProperties": { "type": "string", "pattern": "^[a-z0-9-]+$" }
    #|        }
    #|      },
    #|      "required": ["action", "query", "limit"]
    #|    }
    #|  ],
    #|  "properties": {
    #|    "call_id": true,
    #|    "timeout_ms": true,
    #|    "retries": true,
    #|    "action": true,
    #|    "query": true,
    #|    "limit": true,
    #|    "tags": true
    #|  },
    #|  "additionalProperties": false
    #|}
  let valid_full = "{\"call_id\": \"call_Ab12\", \"timeout_ms\": 1500, \"action\": \"search\", \"query\": \"moon gbnf 1.0\", \"limit\": 25, \"retries\": 2, \"tags\": {\"env\": \"prod-1\", \"tier\": \"api\"}}"
  let valid_minimal = "{\"call_id\": \"call_9999\", \"timeout_ms\": 100, \"action\": \"fetch\", \"query\": \"doc\", \"limit\": 1}"
  @harness.assert_schema_accepts(schema, valid_full)
  @harness.assert_schema_accepts(schema, valid_minimal)

  // Negative validations across F1, F2, F3, F4
  @harness.assert_schema_rejects(
    schema, "{\"call_id\": \"bad_Ab12\", \"timeout_ms\": 100, \"action\": \"fetch\", \"query\": \"doc\", \"limit\": 1}",
  )
  @harness.assert_schema_rejects(
    schema, "{\"call_id\": \"call_Ab12\", \"timeout_ms\": 99, \"action\": \"fetch\", \"query\": \"doc\", \"limit\": 1}",
  )
  @harness.assert_schema_rejects(
    schema, "{\"call_id\": \"call_Ab12\", \"timeout_ms\": 30001, \"action\": \"fetch\", \"query\": \"doc\", \"limit\": 1}",
  )
  @harness.assert_schema_rejects(
    schema, "{\"call_id\": \"call_Ab12\", \"timeout_ms\": 100, \"action\": \"fetch\", \"query\": \"doc\", \"limit\": 0}",
  )
  @harness.assert_schema_rejects(
    schema, "{\"call_id\": \"call_Ab12\", \"timeout_ms\": 100, \"action\": \"fetch\", \"query\": \"doc\", \"limit\": 1, \"tags\": {\"env\": \"BAD_TAG\"}}",
  )
  @harness.assert_schema_rejects(
    schema, "{\"call_id\": \"call_Ab12\", \"timeout_ms\": 100, \"action\": \"fetch\", \"query\": \"doc\", \"limit\": 1, \"extra\": true}",
  )

  let traj = @harness.decode_schema_trajectory(schema, [
    "{\"call_id\": \"call_Ab12\", ", "\"timeout_ms\": 1500, ", "\"action\": \"search\", ",
    "\"query\": \"moon gbnf\", ", "\"limit\": 10, ", "\"tags\": {\"env\": \"prod-1\"}}",
  ])
  assert_eq(traj.all_accepted, true)
  assert_eq(traj.is_complete, true)
  assert_eq(traj.step_complete, [false, false, false, false, false, true])

  // 4-checkpoint 32768-vocab mask_vocab + EOS gating
  let cg = @harness.compile_schema_ok(schema)
  let vocab = @harness.build_vocab(32768)
  let st = @gbnf.GrammarState::new(cg)
  // Checkpoint 1: inside call_id after "call_"
  assert_true(st.accept_str("{\"call_id\": \"call_"))
  let m1 = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m1[0], false)
  assert_masked(vocab, m1, "a", true, "s1_call_id")
  assert_masked(vocab, m1, "0", true, "s1_call_id")
  assert_masked(vocab, m1, "\"", false, "s1_call_id")
  // Checkpoint 2: timeout_ms value
  assert_true(st.accept_str("Ab12\", \"timeout_ms\": "))
  let m2 = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m2[0], false)
  assert_masked(vocab, m2, "100", true, "s1_timeout")
  assert_masked(vocab, m2, "99", true, "s1_timeout")
  assert_masked(vocab, m2, "0", false, "s1_timeout")
  assert_masked(vocab, m2, "-1", false, "s1_timeout")
  assert_masked(vocab, m2, "true", false, "s1_timeout")
  // Checkpoint 3: tags extra key/value
  assert_true(
    st.accept_str(
      "1500, \"action\": \"search\", \"query\": \"moon\", \"limit\": 5, \"tags\": {\"env\": \"",
    ),
  )
  let m3 = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m3[0], false)
  assert_masked(vocab, m3, "ok", true, "s1_tags_val")
  assert_masked(vocab, m3, "The", false, "s1_tags_val")
  // Checkpoint 4: closing } (trailing ws also allowed by json_schema root)
  assert_true(st.accept_str("ok\"}}"))
  let m4 = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m4[0], true)
  assert_eq(st.is_complete(), true)
  assert_masked(vocab, m4, "}", false, "s1_done")
  assert_masked(vocab, m4, "true", false, "s1_done")
  assert_masked(vocab, m4, "0", false, "s1_done")
}

///|
test "E4-T4-02 Scenario 2 C and arithmetic constrained code generation with clone and masking" {
  let vocab = @harness.build_vocab(32768)

  // Part A: c.gbnf with comments, while, return, strict ws rules, and GrammarState::clone()
  let c_gbnf = @harness.fixture_c()
  let cg_c = @harness.compile_gbnf_ok(c_gbnf)
  let st_c = @gbnf.GrammarState::new(cg_c)
  assert_true(
    st_c.accept_str(
      "int sum(int n){/* loop */int s = 0;while(n>0){s = s+n;n = n-1;}// done\n",
    ),
  )
  let m_stmt = st_c.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_stmt[0], false)
  assert_masked(vocab, m_stmt, "}", true, "c_stmt_boundary")
  assert_masked(vocab, m_stmt, "int", true, "c_stmt_boundary")

  let branch_ok = st_c.clone()
  let branch_bad = st_c.clone()
  assert_true(branch_ok.accept_str("return s;}"))
  assert_eq(branch_ok.is_complete(), true)
  assert_eq(branch_ok.mask_vocab(vocab, eos_token_id=0)[0], true)
  assert_false(branch_bad.accept_str("returnx;}"))

  // Enforce c.gbnf ws asymmetry (no space after while, space required around =)
  @harness.assert_gbnf_rejects(c_gbnf, "int main(){int x=1;}")
  @harness.assert_gbnf_rejects(c_gbnf, "int main(){while (x>0){}}")

  // Part B: arithmetic.gbnf multi-equation + ws asymmetry + EOS gating
  let arith_gbnf = @harness.fixture_arithmetic()
  let cg_a = @harness.compile_gbnf_ok(arith_gbnf)
  let st_a = @gbnf.GrammarState::new(cg_a)
  assert_true(st_a.accept_str("x+2*(y-3)="))
  let m_a_mid = st_a.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_a_mid[0], false)
  assert_masked(vocab, m_a_mid, "10", true, "arith_rhs")
  assert_masked(vocab, m_a_mid, " ", true, "arith_rhs")
  assert_true(st_a.accept_str("10\na = 1"))
  let m_a_pre_nl = st_a.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_a_pre_nl[0], false)
  assert_masked(vocab, m_a_pre_nl, "\n", true, "arith_pre_nl")
  assert_true(st_a.accept_str("\n"))
  assert_eq(st_a.is_complete(), true)
  assert_eq(st_a.mask_vocab(vocab, eos_token_id=0)[0], true)

  // arithmetic.gbnf forbids whitespace directly after operator
  @harness.assert_gbnf_rejects(arith_gbnf, "1 + 2 = 3\n")
  @harness.assert_gbnf_accepts(arith_gbnf, "1 +2 = 3\n")
}

///|
test "E4-T4-03 Scenario 3 chess PGN 4-turn game and structured JSON array streaming" {
  // Part A: chess.gbnf 4-turn PGN with capture, promotion =Q#, check +, castling O-O
  let chess_gbnf = @harness.fixture_chess()
  let chess_vocab = [
    "<eos>", "1. ", "e4 ", "c5\n", "2. ", "exd5 ", "Qxd5\n", "3. ", "Nbd2 ", "O-O-O+\n",
    "4. ", "e8=Q# ", "O-O\n", "0-0 ",
  ]
  let chess_res = @harness.decode_masked_trajectory(
    chess_gbnf,
    chess_vocab,
    [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 0],
    eos_token_id=0,
  )
  assert_eq(chess_res.all_allowed_and_accepted, true)
  assert_eq(chess_res.is_complete, true)
  assert_eq(chess_res.eos_allowed_at_end, true)
  assert_eq(
    chess_res.consumed,
    "1. e4 c5\n2. exd5 Qxd5\n3. Nbd2 O-O-O+\n4. e8=Q# O-O\n",
  )

  // Reject 0-0 digit castling & turn-1 premature EOS
  let chess_bad_castle = @harness.decode_masked_trajectory(
    chess_gbnf,
    chess_vocab,
    [1, 2, 3, 4, 13],
    eos_token_id=0,
  )
  assert_eq(chess_bad_castle.all_allowed_and_accepted, false)
  assert_eq(chess_bad_castle.failed_step, Some(4))

  let chess_early_eos = @harness.decode_masked_trajectory(
    chess_gbnf,
    chess_vocab,
    [1, 2, 3, 0],
    eos_token_id=0,
  )
  assert_eq(chess_early_eos.all_allowed_and_accepted, false)
  assert_eq(chess_early_eos.failed_step, Some(3))

  // Part B: json_arr.gbnf multi-element array streaming
  let jarr_gbnf = @harness.fixture_json_arr()
  let jarr_vocab = [
    "<eos>", "[\n", " ", "{\"id\": ", "1", "}", ",\n", "[true, false, null]", "\n",
    "]", "]",
  ]
  // Note index 9 is "]" (distinct from index 10 unused)
  let ja_res = @harness.decode_masked_trajectory(
    jarr_gbnf,
    jarr_vocab,
    [1, 2, 3, 4, 5, 6, 2, 7, 8, 9, 0],
    eos_token_id=0,
  )
  assert_eq(ja_res.all_allowed_and_accepted, true)
  assert_eq(ja_res.is_complete, true)
  assert_eq(ja_res.eos_allowed_at_end, true)
  assert_eq(ja_res.consumed, "[\n {\"id\": 1},\n [true, false, null]\n]")

  let cg_ja = @harness.compile_gbnf_ok(jarr_gbnf)
  let st_ja = @gbnf.GrammarState::new(cg_ja)
  assert_true(st_ja.accept_str("[\n {\"id\": 1},\n [true, false, null]\n]"))
  assert_eq(st_ja.allowed_token_ids(jarr_vocab, eos_token_id=0), [0])
  @harness.assert_gbnf_rejects(jarr_gbnf, "[\n1\n] ")
  @harness.assert_gbnf_rejects(jarr_gbnf, "[\n1,\n]")
}

///|
test "E4-T4-04 Scenario 4 Japanese Unicode structured generation on 65536 vocab" {
  let vocab = @harness.build_vocab(65536)

  // Part A: japanese.gbnf over 65536 vocab
  let jp_gbnf = @harness.fixture_japanese()
  let cg_jp = @harness.compile_gbnf_ok(jp_gbnf)
  let st_jp = @gbnf.GrammarState::new(cg_jp)
  let m0 = st_jp.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m0[0], false)
  assert_masked(vocab, m0, "日本語", true, "jp64k_init")
  assert_masked(vocab, m0, "東京", true, "jp64k_init")
  assert_masked(vocab, m0, "あ", true, "jp64k_init")
  assert_masked(vocab, m0, "ア", true, "jp64k_init")
  assert_masked(vocab, m0, "café", false, "jp64k_init")
  assert_masked(vocab, m0, "🚀", false, "jp64k_init")
  assert_masked(vocab, m0, "α", false, "jp64k_init")
  assert_masked(vocab, m0, "true", false, "jp64k_init")

  assert_true(st_jp.accept_str("日本語"))
  let m1 = st_jp.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m1[0], true)
  assert_masked(vocab, m1, " ", true, "jp64k_after_word")
  assert_masked(vocab, m1, "東京", true, "jp64k_after_word")
  assert_masked(vocab, m1, "café", false, "jp64k_after_word")

  assert_true(st_jp.accept_str(" 東京"))
  assert_eq(st_jp.is_complete(), true)
  assert_false(st_jp.can_accept_str("\u3000"))

  // Part B: Japanese JSON Schema with pattern & additionalProperties over 65536 vocab
  let jp_schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "title": { "type": "string", "pattern": "^[ぁ-ゟァ-ヿ一-鿿]+$" }
    #|  },
    #|  "required": ["title"],
    #|  "additionalProperties": { "type": "string", "pattern": "^[ぁ-ゟァ-ヿ一-鿿]+$" }
    #|}
  @harness.assert_schema_accepts(
    jp_schema, "{\"title\": \"日本語\", \"都市\": \"東京\"}",
  )
  @harness.assert_schema_rejects(jp_schema, "{\"title\": \"café\"}")
  @harness.assert_schema_rejects(
    jp_schema, "{\"title\": \"日本語\", \"note\": \"🚀\"}",
  )

  let cg_js = @harness.compile_schema_ok(jp_schema)
  let st_js = @gbnf.GrammarState::new(cg_js)
  assert_true(st_js.accept_str("{\"title\": \""))
  let ms = st_js.mask_vocab(vocab, eos_token_id=0)
  assert_eq(ms[0], false)
  assert_masked(vocab, ms, "日本語", true, "jp_schema_val")
  assert_masked(vocab, ms, "東京", true, "jp_schema_val")
  assert_masked(vocab, ms, "あ", true, "jp_schema_val")
  assert_masked(vocab, ms, "ア", true, "jp_schema_val")
  assert_masked(vocab, ms, "café", false, "jp_schema_val")
  assert_masked(vocab, ms, "🚀", false, "jp_schema_val")
  assert_masked(vocab, ms, "α", false, "jp_schema_val")
  assert_masked(vocab, ms, "true", false, "jp_schema_val")

  assert_true(st_js.accept_str("日本語\"}"))
  let ms_done = st_js.mask_vocab(vocab, eos_token_id=0)
  assert_eq(ms_done[0], true)
  assert_eq(st_js.is_complete(), true)
  assert_masked(vocab, ms_done, "}", false, "jp_schema_done")
  assert_masked(vocab, ms_done, "true", false, "jp_schema_done")
  assert_masked(vocab, ms_done, "日本語", false, "jp_schema_done")
}

///|
test "E4-T4-05 Scenario 5 high-throughput 32k 64k 128k autoregressive decoding loop" {
  let schema =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "tool": { "enum": ["str", "int", "bool"] }
    #|      },
    #|      "required": ["tool"]
    #|    },
    #|    {
    #|      "properties": {
    #|        "count": { "type": "integer", "minimum": 1, "maximum": 50 },
    #|        "status": { "type": "string", "pattern": "^(ok|err)$" }
    #|      },
    #|      "required": ["count", "status"]
    #|    }
    #|  ],
    #|  "properties": { "tool": true, "count": true, "status": true },
    #|  "additionalProperties": false
    #|}
  let cg = @harness.compile_schema_ok(schema)
  let target_tokens = [
    "{", "\"tool\": ", "\"", "str", "\"", ",", " ", "\"count\": ", "25", ",", " ",
    "\"status\": ", "\"", "ok", "\"}",
  ]
  let scales = [32768, 65536, 128000]
  for size in scales {
    let vocab = @harness.build_vocab(size)
    let target_ids : Array[Int32] = []
    for tok in target_tokens {
      match find_tok_id(vocab, tok) {
        Some(tid) => target_ids.push(tid)
        None => fail("token \{repr(tok)} missing from build_vocab(\{size})")
      }
    }

    let st = @gbnf.GrammarState::new(cg)
    let generated = StringBuilder()
    for step = 0; step < target_ids.length(); step = step + 1 {
      let mask = st.mask_vocab(vocab, eos_token_id=0)
      let ids = st.allowed_token_ids(vocab, eos_token_id=0)
      assert_eq(mask[0], st.is_complete())
      assert_eq(mask[0], false)

      let tid = target_ids[step]
      assert_eq(mask[tid], true)
      assert_true(ids_contains(ids, tid))

      // Verify clone() isolation without mutating main decoder state
      let probe = st.clone()
      assert_true(probe.accept_str(vocab[tid]))
      assert_eq(st.is_complete(), false)

      assert_true(st.accept_str(vocab[tid]))
      generated.write_string(vocab[tid])
    }

    let final_mask = st.mask_vocab(vocab, eos_token_id=0)
    let final_ids = st.allowed_token_ids(vocab, eos_token_id=0)
    assert_eq(st.is_complete(), true)
    assert_eq(final_mask[0], true)
    assert_true(ids_contains(final_ids, 0))
    assert_masked(vocab, final_mask, "}", false, "s5_done_\{size}")
    assert_masked(vocab, final_mask, "true", false, "s5_done_\{size}")
    assert_masked(vocab, final_mask, "0", false, "s5_done_\{size}")

    let out = generated.to_string()
    assert_eq(out, "{\"tool\": \"str\", \"count\": 25, \"status\": \"ok\"}")
    assert_true(cg.matches(out))
  }
}
