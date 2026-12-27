// Copyright 2026 eprogressing
//
// Original MoonBit E2E test code in this file is licensed under the
// Apache License, Version 2.0 (see LICENSE and NOTICE).

///|
fn first_codepoint_and_len(s : String) -> (Int32, Int32) {
  let mut first_cp : Int32 = -1
  let mut count = 0
  for c in s {
    if count == 0 {
      first_cp = c.to_int()
    }
    count += 1
    if count > 1 {
      break
    }
  }
  (first_cp, count)
}

///|
fn find_token_id(vocab : Array[String], tok : String) -> Int32? {
  for i = 0; i < vocab.length(); i = i + 1 {
    if vocab[i] == tok {
      return Some(i)
    }
  }
  None
}

///|
#callsite(autofill(loc))
fn assert_token_mask_is(
  vocab : Array[String],
  mask : Array[Bool],
  tok : String,
  expected : Bool,
  label : String,
  loc~ : SourceLoc,
) -> Unit raise {
  match find_token_id(vocab, tok) {
    Some(idx) =>
      if mask[idx] != expected {
        fail(
          "[\{label}] expected mask[\{idx}] (\{repr(tok)}) == \{expected}, got \{mask[idx]}",
          loc~,
        )
      }
    None =>
      fail(
        "[\{label}] expected token \{repr(tok)} to exist in vocab (len=\{vocab.length()})",
        loc~,
      )
  }
}

///|
#callsite(autofill(loc))
fn assert_mask_equiv(
  st : @gbnf.GrammarState,
  vocab : Array[String],
  eos_id : Int32,
  label : String,
  loc~ : SourceLoc,
) -> Unit raise {
  let mask = st.mask_vocab(vocab, eos_token_id=eos_id)
  if mask.length() != vocab.length() {
    fail(
      "[\{label}] mask length \{mask.length()} != vocab length \{vocab.length()}",
      loc~,
    )
  }
  let ids = st.allowed_token_ids(vocab, eos_token_id=eos_id)
  let expected_ids : Array[Int32] = []
  let ranges = st.allowed_ranges()
  let complete = st.is_complete()
  for i = 0; i < vocab.length(); i = i + 1 {
    if mask[i] {
      expected_ids.push(i)
    }
    if i == eos_id {
      if mask[i] != complete {
        fail(
          "[\{label}] EOS slot \{i} mask=\{mask[i]} != is_complete()=\{complete}",
          loc~,
        )
      }
      continue
    }
    let tok = vocab[i]
    if tok.length() == 0 {
      if mask[i] {
        fail("[\{label}] empty token at index \{i} must be false", loc~)
      }
      continue
    }
    let (first_cp, count) = first_codepoint_and_len(tok)
    if !@gbnf.ranges_contains(ranges, first_cp) {
      if mask[i] {
        fail(
          "[\{label}] token \{i} (\{repr(tok)}) allowed despite first_cp=\{first_cp} outside allowed_ranges",
          loc~,
        )
      }
      if i < 2000 || i % 64 == 0 {
        if st.can_accept_str(tok) {
          fail(
            "[\{label}] oracle mismatch: ranges_contains=false but can_accept_str(\{repr(tok)})=true",
            loc~,
          )
        }
      }
    } else if count == 1 {
      if !mask[i] {
        fail(
          "[\{label}] single-char token \{i} (\{repr(tok)}) rejected despite first_cp in allowed_ranges",
          loc~,
        )
      }
      if i < 2000 || i % 16 == 0 {
        if !st.can_accept_str(tok) {
          fail(
            "[\{label}] oracle mismatch: single-char \{repr(tok)} in ranges but can_accept_str=false",
            loc~,
          )
        }
      }
    } else {
      let expected = st.can_accept_str(tok)
      if mask[i] != expected {
        fail(
          "[\{label}] token \{i} (\{repr(tok)}) mask=\{mask[i]} != can_accept_str=\{expected}",
          loc~,
        )
      }
    }
  }
  if ids != expected_ids {
    fail(
      "[\{label}] allowed_token_ids (len=\{ids.length()}) does not match ascending true indices of mask_vocab (len=\{expected_ids.length()})",
      loc~,
    )
  }
}

///|
test "E3-F6-T1-01 mask_vocab and allowed_token_ids 32768 equivalence across JSON schema and arithmetic" {
  let vocab = @harness.build_vocab(32768)
  // 1. JSON tool grammar across initial, tool-enum, and bool states
  let json_gbnf =
    #|root ::= "{\"tool\":\"" ("search" | "calc" | "weather") "\",\"n\":" [0-9]+ ",\"ok\":" ("true" | "false") "}"
  let cg_json = @harness.compile_gbnf_ok(json_gbnf)
  let st_json = @gbnf.GrammarState::new(cg_json)
  assert_mask_equiv(st_json, vocab, 0, "json_init")
  assert_true(st_json.accept_str("{\"tool\":\""))
  assert_mask_equiv(st_json, vocab, 0, "json_tool_enum")
  assert_true(st_json.accept_str("search\",\"n\":42,\"ok\":"))
  assert_mask_equiv(st_json, vocab, 0, "json_ok_bool")

  // 2. Compiled JSON Schema grammar
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "tool": { "enum": ["search", "calc"] },
    #|    "ok": { "type": "boolean" }
    #|  },
    #|  "required": ["tool", "ok"],
    #|  "additionalProperties": false
    #|}
  let cg_schema = @harness.compile_schema_ok(schema)
  let st_schema = @gbnf.GrammarState::new(cg_schema)
  assert_mask_equiv(st_schema, vocab, 0, "schema_init")
  assert_true(st_schema.accept_str("{\"tool\": \"search\", \"ok\": "))
  assert_mask_equiv(st_schema, vocab, 0, "schema_after_ok_key")

  // 3. Arithmetic grammar
  let arith_gbnf =
    #|root ::= [0-9]+ ("+" | "-" | "*" | "/") [0-9]+
  let cg_arith = @harness.compile_gbnf_ok(arith_gbnf)
  let st_arith = @gbnf.GrammarState::new(cg_arith)
  assert_mask_equiv(st_arith, vocab, 0, "arith_init")
  assert_true(st_arith.accept_str("12"))
  assert_mask_equiv(st_arith, vocab, 0, "arith_after_lhs")
  assert_true(st_arith.accept_str("+"))
  assert_mask_equiv(st_arith, vocab, 0, "arith_after_op")
}

///|
test "E3-F6-T1-02 mask_vocab 65536 shared-prefix subword discrimination" {
  let vocab = @harness.build_vocab(65536)
  let gbnf =
    #|root ::= "{\"user" ("Id" | "Name") "\":" ("true" | "false") "}"
  let cg = @harness.compile_gbnf_ok(gbnf)
  let st = @gbnf.GrammarState::new(cg)

  assert_true(st.accept_str("{\"user"))
  assert_mask_equiv(st, vocab, 0, "after_prefix_user")
  let m1 = st.mask_vocab(vocab, eos_token_id=0)
  assert_token_mask_is(vocab, m1, "user", false, "after_prefix_user")
  assert_token_mask_is(vocab, m1, "user_", false, "after_prefix_user")
  assert_token_mask_is(vocab, m1, "userId", false, "after_prefix_user")
  assert_token_mask_is(vocab, m1, "userName", false, "after_prefix_user")

  assert_true(st.accept_str("Id\":"))
  assert_mask_equiv(st, vocab, 0, "after_id_colon")
  let m2 = st.mask_vocab(vocab, eos_token_id=0)
  assert_token_mask_is(vocab, m2, "true", true, "after_id_colon")
  assert_token_mask_is(vocab, m2, "true}", true, "after_id_colon")
  assert_token_mask_is(vocab, m2, "true,", false, "after_id_colon")
  assert_token_mask_is(vocab, m2, "tr", true, "after_id_colon")

  assert_true(st.accept_str("tr"))
  assert_mask_equiv(st, vocab, 0, "after_tr")
  let m3 = st.mask_vocab(vocab, eos_token_id=0)
  assert_token_mask_is(vocab, m3, "ue}", true, "after_tr")
  assert_token_mask_is(vocab, m3, "true", false, "after_tr")

  assert_true(st.accept_str("ue}"))
  assert_mask_equiv(st, vocab, 0, "terminal")
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [0])
}

///|
test "E3-F6-T1-03 mask_vocab 128000 full vocab ASCII bitmap and UTF-8 parity" {
  let vocab = @harness.build_vocab(128000)
  let ascii_gbnf =
    #|root ::= ("true" | "false" | "userId") (" " [a-z]+)?
  let cg1 = @harness.compile_gbnf_ok(ascii_gbnf)
  let st1 = @gbnf.GrammarState::new(cg1)
  assert_mask_equiv(st1, vocab, 0, "128k_ascii")
  let m1 = st1.mask_vocab(vocab, eos_token_id=0)
  assert_token_mask_is(vocab, m1, "true", true, "128k_ascii")
  assert_token_mask_is(vocab, m1, "false", true, "128k_ascii")
  assert_token_mask_is(vocab, m1, "userId", true, "128k_ascii")
  assert_token_mask_is(vocab, m1, "中", false, "128k_ascii")
  assert_token_mask_is(vocab, m1, "中文", false, "128k_ascii")
  assert_token_mask_is(vocab, m1, "café", false, "128k_ascii")
  assert_token_mask_is(vocab, m1, "🚀", false, "128k_ascii")

  let utf8_gbnf =
    #|root ::= ("中" | "中文" | "日本語" | "café" | "🚀" | "ok")+
  let cg2 = @harness.compile_gbnf_ok(utf8_gbnf)
  let st2 = @gbnf.GrammarState::new(cg2)
  assert_mask_equiv(st2, vocab, 0, "128k_utf8")
  let m2 = st2.mask_vocab(vocab, eos_token_id=0)
  assert_token_mask_is(vocab, m2, "中", true, "128k_utf8")
  assert_token_mask_is(vocab, m2, "中文", true, "128k_utf8")
  assert_token_mask_is(vocab, m2, "日本語", true, "128k_utf8")
  assert_token_mask_is(vocab, m2, "café", true, "128k_utf8")
  assert_token_mask_is(vocab, m2, "🚀", true, "128k_utf8")
  assert_token_mask_is(vocab, m2, "ok", true, "128k_utf8")
  assert_token_mask_is(vocab, m2, "{", false, "128k_utf8")
}

///|
test "E3-F6-T1-04 mask_vocab non-mutating invariant and clone isolation on 32768 vocab" {
  let vocab = @harness.build_vocab(32768)
  let gbnf =
    #|root ::= "{\"k\":" ("true" | "false") "}"
  let cg = @harness.compile_gbnf_ok(gbnf)
  let base = @gbnf.GrammarState::new(cg)
  assert_true(base.accept_str("{\"k\":"))

  let ranges_before = base.allowed_ranges()
  let complete_before = base.is_complete()
  let stacks_before = base.active_stack_count()
  let m1 = base.mask_vocab(vocab, eos_token_id=0)
  let m2 = base.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m1, m2)
  assert_eq(base.allowed_ranges(), ranges_before)
  assert_eq(base.is_complete(), complete_before)
  assert_eq(base.active_stack_count(), stacks_before)

  let branch_a = base.clone()
  let branch_b = base.clone()
  assert_true(branch_a.accept_str("true}"))
  assert_true(branch_b.accept_str("false"))

  assert_eq(branch_a.allowed_token_ids(vocab, eos_token_id=0), [0])
  let mb = branch_b.mask_vocab(vocab, eos_token_id=0)
  assert_eq(mb[0], false)
  assert_token_mask_is(vocab, mb, "}", true, "branch_b")
  assert_eq(base.mask_vocab(vocab, eos_token_id=0), m1)
}

///|
test "E3-F6-T1-05 mask_vocab EOS gating across incomplete extensible and terminal states" {
  let vocab = @harness.build_vocab(32768)
  let gbnf =
    #|root ::= [a-z]+ ("!" | "?")?
  let cg = @harness.compile_gbnf_ok(gbnf)
  let st = @gbnf.GrammarState::new(cg)

  let m_init = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_init[0], false)

  assert_true(st.accept_str("ab"))
  assert_true(st.is_complete())
  let m_ext = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_ext[0], true)
  assert_token_mask_is(vocab, m_ext, "a", true, "extensible_complete")
  assert_token_mask_is(vocab, m_ext, "!", true, "extensible_complete")
  assert_token_mask_is(vocab, m_ext, "?", true, "extensible_complete")

  let m_no_eos = st.mask_vocab(vocab, eos_token_id=-1)
  assert_eq(m_no_eos[0], false)
  let m_oob_eos = st.mask_vocab(vocab, eos_token_id=99999)
  assert_eq(m_oob_eos[0], false)

  assert_true(st.accept_str("!"))
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [0])
}

///|
test "E3-F6-T1-06 mask_vocab 32768 negated char class and escape boundary equivalence" {
  let vocab = @harness.build_vocab(32768)
  let gbnf =
    #|root ::= "\"" ([^"\\\n\r] | "\\" ["\\nrt])+ "\""
  let cg = @harness.compile_gbnf_ok(gbnf)
  let st = @gbnf.GrammarState::new(cg)
  assert_true(st.accept_str("\""))
  assert_mask_equiv(st, vocab, 0, "negated_char_class")
  let m = st.mask_vocab(vocab, eos_token_id=0)
  assert_token_mask_is(vocab, m, "true}", true, "negated_char_class")
  assert_token_mask_is(vocab, m, "\"}", false, "negated_char_class")
  assert_token_mask_is(vocab, m, "\\\"", true, "negated_char_class")
}

///|
test "E3-F7-T1-01 repeated multi-rule GBNF and complex JSON Schema compilation determinism" {
  let gbnf =
    #|root ::= "{" ws "\"op\":" ws op "," ws "\"args\":" ws args ws "}"
    #|op ::= "\"add\"" | "\"mul\"" | "\"div\""
    #|args ::= "[" ws num ("," ws num)* ws "]"
    #|num ::= "-"? ([0-9] | [1-9][0-9]+)
    #|ws ::= [ \t\n]*
  let schema =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "code": { "type": "string", "pattern": "^[A-Z]{2}[0-9]{2}$" },
    #|        "score": { "type": "integer", "minimum": -10, "maximum": 100 }
    #|      },
    #|      "required": ["code"]
    #|    },
    #|    {
    #|      "type": "object",
    #|      "required": ["score"]
    #|    }
    #|  ],
    #|  "properties": { "code": true, "score": true },
    #|  "additionalProperties": false
    #|}
  let valid_gbnf = "{\"op\": \"add\", \"args\": [1, -2, 30]}"
  let invalid_gbnf = "{\"op\": \"sub\", \"args\": [1]}"
  let valid_json = "{\"code\": \"AB12\", \"score\": -10}"
  let invalid_pattern = "{\"code\": \"ab12\", \"score\": 50}"
  let invalid_bounds = "{\"code\": \"AB12\", \"score\": 101}"
  let invalid_extra = "{\"code\": \"AB12\", \"score\": 50, \"extra\": 1}"

  for round = 0; round < 10; round = round + 1 {
    let cg_g = @harness.compile_gbnf_ok(gbnf)
    assert_true(cg_g.matches(valid_gbnf))
    assert_false(cg_g.matches(invalid_gbnf))

    let cg_s = @harness.compile_schema_ok(schema)
    assert_true(cg_s.matches(valid_json))
    assert_false(cg_s.matches(invalid_pattern))
    assert_false(cg_s.matches(invalid_bounds))
    assert_false(cg_s.matches(invalid_extra))
  }
}

///|
test "E3-F7-T1-02 large-vocab 32768 65536 128000 mask_vocab and allowed_token_ids consistency" {
  let gbnf =
    #|root ::= "{\"tool\":\"" ("search" | "calc") "\",\"ok\":" ("true" | "false") "}"
  let cg = @harness.compile_gbnf_ok(gbnf)
  let sizes = [32768, 65536, 128000]
  let mut prev_count = 0
  for size in sizes {
    let vocab = @harness.build_vocab(size)
    let st = @gbnf.GrammarState::new(cg)
    assert_true(st.accept_str("{\"tool\":\"search\",\"ok\":"))
    let mask = st.mask_vocab(vocab, eos_token_id=0)
    assert_eq(mask.length(), size)
    let ids = st.allowed_token_ids(vocab, eos_token_id=0)
    assert_true(ids.length() > 0)
    let mut expected_count = 0
    for i = 0; i < mask.length(); i = i + 1 {
      if mask[i] {
        assert_eq(ids[expected_count], i)
        expected_count += 1
      }
    }
    assert_eq(ids.length(), expected_count)
    assert_token_mask_is(vocab, mask, "true", true, "scale_\{size}")
    assert_token_mask_is(vocab, mask, "false", true, "scale_\{size}")
    assert_token_mask_is(vocab, mask, "null", false, "scale_\{size}")
    assert_true(expected_count >= prev_count)
    prev_count = expected_count
  }
}
