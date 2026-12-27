// Copyright 2026 eprogressing
//
// Original MoonBit E2E test code in this file is licensed under the Apache
// License, Version 2.0 (see LICENSE and NOTICE).
//
// Third-party attribution:
// This test file exercises GBNF grammar fixtures (`c.gbnf`, `chess.gbnf`,
// `japanese.gbnf`, `json_arr.gbnf`) derived verbatim from `ggml-org/llama.cpp`
// (`https://github.com/ggml-org/llama.cpp`, `grammars/*.gbnf`) under the MIT
// License:
//   Copyright (c) 2023-2026 The ggml authors
// The full verbatim MIT License text is distributed in
// `licenses/LICENSE-llama.cpp-MIT.txt`, `THIRD_PARTY_LICENSES.md`, and
// `e2e/fixtures/LICENSE_ATTRIBUTIONS.md`.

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
#callsite(autofill(loc))
fn assert_schema_unsupported(schema : String, loc~ : SourceLoc) -> Unit raise {
  let err = @harness.assert_schema_error(schema, loc~)
  match err {
    UnsupportedSchema(msg) => assert_true(msg.length() > 0)
    _ => fail("expected UnsupportedSchema error, got: \{err}", loc~)
  }
}

///|
#callsite(autofill(loc))
fn assert_parse_span(
  gbnf : String,
  expected_line : Int32,
  expected_col : Int32,
  expected_offset : Int32,
  loc~ : SourceLoc,
) -> Unit raise {
  match @gbnf.parse(gbnf) {
    Ok(_) =>
      fail(
        "expected ParseError at line=\{expected_line}, col=\{expected_col}, offset=\{expected_offset}, but parse succeeded",
        loc~,
      )
    Err(err) => {
      assert_eq(err.span.line, expected_line)
      assert_eq(err.span.col, expected_col)
      assert_eq(err.span.offset, expected_offset)
    }
  }
}

///|
test "E4-T3-01 allOf and pattern merging with defs ref minLength maxLength and negated shorthands" {
  // Part A: standalone \D, \W, \S JSON-string-safe checks
  let neg_shorthand_schema =
    #|{"type": "string", "pattern": "^\\D{2}\\W\\S+$"}
  @harness.assert_schema_accepts(neg_shorthand_schema, "\"ab!xy\"")
  @harness.assert_schema_accepts(neg_shorthand_schema, "\"_Z-1\"")
  @harness.assert_schema_accepts(neg_shorthand_schema, "\"\\\"!@x\"")
  @harness.assert_schema_accepts(neg_shorthand_schema, "\"ab@\\\\\\\"\"")
  @harness.assert_schema_rejects(neg_shorthand_schema, "\"a1!xy\"")
  @harness.assert_schema_rejects(neg_shorthand_schema, "\"ab_xy\"")
  @harness.assert_schema_rejects(neg_shorthand_schema, "\"ab!x y\"")
  // \n (0x0A) is in space_ranges(), so \S must reject "\n" inside JSON strings
  @harness.assert_schema_rejects(neg_shorthand_schema, "\"ab!x\\ny\"")
  @harness.assert_schema_rejects(neg_shorthand_schema, "\"ab!x\\ty\"")
  @harness.assert_schema_rejects(neg_shorthand_schema, "\"ab!x\"y\"")

  // Part B: allOf + pattern merging with $defs/$ref & sibling minLength/maxLength on sibling properties
  let merged_schema =
    #|{
    #|  "$defs": {
    #|    "Base": {
    #|      "type": "object",
    #|      "properties": {
    #|        "code": { "type": "string", "pattern": "^\\D[A-Z]{2}-\\d{2}$" }
    #|      },
    #|      "required": ["code"]
    #|    },
    #|    "TagPart": {
    #|      "properties": {
    #|        "tag": { "type": "string", "pattern": "^\\S{3,6}$" }
    #|      },
    #|      "required": ["tag"]
    #|    }
    #|  },
    #|  "allOf": [
    #|    { "$ref": "#/$defs/Base" },
    #|    { "$ref": "#/$defs/TagPart" },
    #|    {
    #|      "properties": {
    #|        "code": {
    #|          "allOf": [{ "type": "string", "pattern": "^\\D[A-Z]{2}-\\d{2}$" }]
    #|        },
    #|        "summary": {
    #|          "allOf": [{ "type": "string", "minLength": 2 }],
    #|          "maxLength": 5
    #|        }
    #|      }
    #|    }
    #|  ],
    #|  "properties": {
    #|    "note": { "type": "string", "pattern": "^\\W*$" }
    #|  }
    #|}
  @harness.assert_schema_accepts(
    merged_schema, "{\"code\": \"xAB-12\", \"tag\": \"ok!\"}",
  )
  @harness.assert_schema_accepts(
    merged_schema, "{\"code\": \"_XY-99\", \"tag\": \"tag123\", \"summary\": \"abc\", \"note\": \"!--\"}",
  )
  @harness.assert_schema_rejects(
    merged_schema, "{\"code\": \"1AB-12\", \"tag\": \"ok!\"}",
  )
  @harness.assert_schema_rejects(
    merged_schema, "{\"code\": \"xAB-12\", \"tag\": \"ok 1\"}",
  )
  @harness.assert_schema_rejects(
    merged_schema, "{\"code\": \"xAB-12\", \"tag\": \"a\\nb\"}",
  )
  @harness.assert_schema_rejects(
    merged_schema, "{\"code\": \"xAB-12\", \"tag\": \"ok!\", \"summary\": \"a\"}",
  )
  @harness.assert_schema_rejects(
    merged_schema, "{\"code\": \"xAB-12\", \"tag\": \"ok!\", \"summary\": \"abcdef\"}",
  )
  @harness.assert_schema_rejects(
    merged_schema, "{\"code\": \"xAB-12\", \"tag\": \"ok!\", \"note\": \"abc\"}",
  )

  let traj = @harness.decode_schema_trajectory(merged_schema, [
    "{\"code\": \"", "xAB-12", "\", \"tag\": \"", "ok!", "\"}",
  ])
  assert_eq(traj.all_accepted, true)
  assert_eq(traj.is_complete, true)

  // Distinct multi-pattern allOf conflict, pattern+minLength conflict, & non-CFG backreference
  assert_schema_unsupported(
    "{\"allOf\": [{\"type\": \"string\", \"pattern\": \"^[a-z]+$\"}, {\"pattern\": \"^[0-9]+$\"}]}",
  )
  assert_schema_unsupported(
    "{\"allOf\": [{\"type\": \"string\", \"pattern\": \"^[a-z]+$\"}], \"minLength\": 2, \"maxLength\": 5}",
  )
  assert_schema_unsupported(
    "{\"allOf\": [{\"type\": \"string\"}, {\"pattern\": \"(a)\\\\1\"}]}",
  )
}

///|
test "E4-T3-02 pattern combined with integer bounds and exclusive boundaries" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "id": { "type": "string", "pattern": "^[A-Z]{2}-[1-9][0-9]{2}$" },
    #|    "delta": { "type": "integer", "minimum": -50, "maximum": 50 },
    #|    "seq": { "type": "integer", "exclusiveMinimum": 999, "exclusiveMaximum": 1002 }
    #|  },
    #|  "required": ["id", "delta", "seq"],
    #|  "additionalProperties": false
    #|}
  @harness.assert_schema_accepts(
    schema, "{\"id\": \"US-100\", \"delta\": -50, \"seq\": 1000}",
  )
  @harness.assert_schema_accepts(
    schema, "{\"id\": \"JP-999\", \"delta\": 0, \"seq\": 1001}",
  )
  @harness.assert_schema_accepts(
    schema, "{\"id\": \"DE-120\", \"delta\": 50, \"seq\": 1000}",
  )

  // Negative rejections: -0, out-of-range, pattern violation
  @harness.assert_schema_rejects(
    schema, "{\"id\": \"US-010\", \"delta\": 0, \"seq\": 1000}",
  )
  @harness.assert_schema_rejects(
    schema, "{\"id\": \"US-100\", \"delta\": -51, \"seq\": 1000}",
  )
  @harness.assert_schema_rejects(
    schema, "{\"id\": \"US-100\", \"delta\": 51, \"seq\": 1000}",
  )
  @harness.assert_schema_rejects(
    schema, "{\"id\": \"US-100\", \"delta\": -0, \"seq\": 1000}",
  )
  @harness.assert_schema_rejects(
    schema, "{\"id\": \"US-100\", \"delta\": 0, \"seq\": 999}",
  )
  @harness.assert_schema_rejects(
    schema, "{\"id\": \"US-100\", \"delta\": 0, \"seq\": 1002}",
  )

  let traj = @harness.decode_schema_trajectory(schema, [
    "{\"id\": \"US-100\", ", "\"delta\": -50, ", "\"seq\": 1001}",
  ])
  assert_eq(traj.all_accepted, true)
  assert_eq(traj.is_complete, true)

  // Invalid regex alongside valid integer bounds still fails cleanly
  assert_schema_unsupported(
    "{\"type\": \"object\", \"properties\": {\"id\": {\"type\": \"string\", \"pattern\": \"(?=a)b\"}, \"n\": {\"type\": \"integer\", \"minimum\": 1, \"maximum\": 10}}}",
  )
}

///|
test "E4-T3-03 pattern combined with additionalProperties false and typed extra keys" {
  let closed_schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "key": { "type": "string", "pattern": "^[A-Z]{3}$" }
    #|  },
    #|  "required": ["key"],
    #|  "additionalProperties": false
    #|}
  @harness.assert_schema_accepts(closed_schema, "{\"key\": \"ABC\"}")
  @harness.assert_schema_rejects(closed_schema, "{\"key\": \"abc\"}")
  @harness.assert_schema_rejects(
    closed_schema, "{\"key\": \"ABC\", \"extra\": \"xyz\"}",
  )

  let typed_extra_schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "id": { "type": "string", "pattern": "^[0-9]{4}$" },
    #|    "tag": { "type": "integer", "minimum": 1, "maximum": 9 }
    #|  },
    #|  "required": ["id"],
    #|  "additionalProperties": { "type": "string", "pattern": "^[a-z_]+$" }
    #|}
  @harness.assert_schema_accepts(typed_extra_schema, "{\"id\": \"1234\"}")
  @harness.assert_schema_accepts(
    typed_extra_schema, "{\"id\": \"1234\", \"tag\": 5, \"extra_a\": \"ok_val\"}",
  )
  // Declared keys cannot bypass via additionalProperties
  @harness.assert_schema_rejects(typed_extra_schema, "{\"id\": \"abcd\"}")
  @harness.assert_schema_rejects(
    typed_extra_schema, "{\"id\": \"1234\", \"tag\": \"ok\"}",
  )
  @harness.assert_schema_rejects(
    typed_extra_schema, "{\"id\": \"1234\", \"extra_a\": \"BAD\"}",
  )
  @harness.assert_schema_rejects(
    typed_extra_schema, "{\"id\": \"1234\", \"extra_a\": 42}",
  )
}

///|
test "E4-T3-04 allOf narrowing integer bounds with fractional rounding and conflict errors" {
  // Multi-branch + $ref + negative + fractional ceil/floor narrowing
  let narrowed_schema =
    #|{
    #|  "$defs": {
    #|    "PositiveFrac": { "type": "integer", "exclusiveMinimum": 2.1, "maximum": 10.9 }
    #|  },
    #|  "type": "integer",
    #|  "minimum": -100,
    #|  "allOf": [
    #|    { "$ref": "#/$defs/PositiveFrac" },
    #|    { "minimum": 1, "exclusiveMaximum": 8.0 }
    #|  ]
    #|}
  // Effective integer range: [3, 7]
  @harness.assert_schema_accepts(narrowed_schema, "3")
  @harness.assert_schema_accepts(narrowed_schema, "5")
  @harness.assert_schema_accepts(narrowed_schema, "7")
  @harness.assert_schema_rejects(narrowed_schema, "2")
  @harness.assert_schema_rejects(narrowed_schema, "8")
  @harness.assert_schema_rejects(narrowed_schema, "0")
  @harness.assert_schema_rejects(narrowed_schema, "-1")
  @harness.assert_schema_rejects(narrowed_schema, "5.0")

  let neg_narrowed =
    #|{
    #|  "allOf": [
    #|    { "type": "integer", "minimum": -20.5, "maximum": -1 },
    #|    { "exclusiveMaximum": -5.0 }
    #|  ]
    #|}
  // Effective integer range: [-20, -6]
  @harness.assert_schema_accepts(neg_narrowed, "-20")
  @harness.assert_schema_accepts(neg_narrowed, "-6")
  @harness.assert_schema_rejects(neg_narrowed, "-21")
  @harness.assert_schema_rejects(neg_narrowed, "-5")
  @harness.assert_schema_rejects(neg_narrowed, "0")

  // Unsatisfiable intersection errors
  assert_schema_unsupported(
    "{\"allOf\": [{\"type\": \"integer\", \"minimum\": 20}, {\"exclusiveMaximum\": 20}]}",
  )
  assert_schema_unsupported(
    "{\"allOf\": [{\"type\": \"integer\", \"minimum\": 5}, {\"maximum\": 4}]}",
  )
  assert_schema_unsupported(
    "{\"allOf\": [{\"type\": \"integer\", \"exclusiveMinimum\": 1.0}, {\"exclusiveMaximum\": 2.0}]}",
  )
}

///|
test "E4-T3-05 allOf with additionalProperties conflict vs outer closed and typed schemas" {
  // Inner branch additionalProperties: false conflicts with property/required in sibling branch
  assert_schema_unsupported(
    "{\"allOf\": [{\"type\": \"object\", \"properties\": {\"a\": {\"type\": \"integer\"}}, \"additionalProperties\": false}, {\"properties\": {\"b\": {\"type\": \"string\"}}, \"required\": [\"b\"]}]}",
  )

  // Draft 2020-12 §10.3.2.3: outer additionalProperties: false without sibling properties
  // forbids properties declared inside allOf -> unsatisfiable.
  assert_schema_unsupported(
    "{\"allOf\": [{\"type\": \"object\", \"properties\": {\"a\": {\"type\": \"integer\"}}, \"required\": [\"a\"]}, {\"properties\": {\"b\": {\"type\": \"string\"}}, \"required\": [\"b\"]}], \"additionalProperties\": false}",
  )

  // Valid Draft 2020-12 outer closed allOf declares allowed keys in sibling `properties`
  let outer_closed =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer", "minimum": 1, "maximum": 9 } }, "required": ["a"] },
    #|    { "properties": { "b": { "type": "string", "pattern": "^[a-z]+$" } }, "required": ["b"] }
    #|  ],
    #|  "properties": { "a": true, "b": true },
    #|  "additionalProperties": false
    #|}
  @harness.assert_schema_accepts(outer_closed, "{\"a\": 1, \"b\": \"ok\"}")
  @harness.assert_schema_rejects(
    outer_closed, "{\"a\": 1, \"b\": \"ok\", \"c\": 2}",
  )

  // Valid Draft 2020-12 outer typed additionalProperties declares allowed keys in sibling `properties`
  let outer_typed =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer", "minimum": 1, "maximum": 9 } }, "required": ["a"] },
    #|    { "properties": { "b": { "type": "string" } }, "required": ["b"] }
    #|  ],
    #|  "properties": { "a": true, "b": true },
    #|  "additionalProperties": { "type": "integer", "minimum": 1, "maximum": 9 }
    #|}
  @harness.assert_schema_accepts(
    outer_typed, "{\"a\": 1, \"b\": \"ok\", \"ext\": 9}",
  )
  @harness.assert_schema_rejects(
    outer_typed, "{\"a\": 1, \"b\": \"ok\", \"ext\": 10}",
  )
  @harness.assert_schema_rejects(
    outer_typed, "{\"a\": 1, \"b\": \"ok\", \"ext\": \"str\"}",
  )
  @harness.assert_schema_rejects(outer_typed, "{\"a\": 5, \"b\": 5}")

  // Cross-branch typed additionalProperties propagation constrains sibling branch properties
  let cross_branch_typed =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": { "a": { "type": "integer", "minimum": 1, "maximum": 100 } },
    #|      "required": ["a"],
    #|      "additionalProperties": { "type": "integer", "minimum": 10, "maximum": 20 }
    #|    },
    #|    {
    #|      "properties": { "b": { "type": "integer", "minimum": 5, "maximum": 30 } },
    #|      "required": ["b"]
    #|    }
    #|  ]
    #|}
  // b is absent from branch 0, so branch 0's additionalProperties [10, 20] narrows b to [10, 20]
  @harness.assert_schema_accepts(cross_branch_typed, "{\"a\": 1, \"b\": 15}")
  @harness.assert_schema_rejects(cross_branch_typed, "{\"a\": 1, \"b\": 9}")
  @harness.assert_schema_rejects(cross_branch_typed, "{\"a\": 1, \"b\": 21}")
}

///|
test "E4-T3-06 compound M1 schema mask_vocab and allowed_token_ids on 32768 vocab" {
  let schema =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "code": { "type": "string", "pattern": "^[a-z]{2}[0-9]{2}$" }
    #|      },
    #|      "required": ["code"]
    #|    },
    #|    {
    #|      "properties": {
    #|        "val": { "type": "integer", "minimum": 10, "maximum": 99 }
    #|      },
    #|      "required": ["val"]
    #|    }
    #|  ],
    #|  "properties": { "code": true, "val": true },
    #|  "additionalProperties": false
    #|}
  let cg = @harness.compile_schema_ok(schema)
  let vocab = @harness.build_vocab(32768)
  let st = @gbnf.GrammarState::new(cg)

  assert_mask_equiv(st, vocab, 0, "m1_init")
  assert_true(st.accept_str("{\"code\": \"ab"))
  assert_mask_equiv(st, vocab, 0, "m1_mid_code")
  let m_code = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_code[0], false)
  assert_token_mask_is(vocab, m_code, "12", true, "m1_mid_code")
  assert_token_mask_is(vocab, m_code, "0", true, "m1_mid_code")
  assert_token_mask_is(vocab, m_code, "a", false, "m1_mid_code")
  assert_token_mask_is(vocab, m_code, "str", false, "m1_mid_code")
  assert_token_mask_is(vocab, m_code, "}", false, "m1_mid_code")

  assert_true(st.accept_str("12\", \"val\": "))
  assert_mask_equiv(st, vocab, 0, "m1_val_start")
  let m_val = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_val[0], false)
  assert_token_mask_is(vocab, m_val, "10", true, "m1_val_start")
  assert_token_mask_is(vocab, m_val, "99", true, "m1_val_start")
  assert_token_mask_is(vocab, m_val, "9", true, "m1_val_start")
  assert_token_mask_is(vocab, m_val, "0", false, "m1_val_start")
  assert_token_mask_is(vocab, m_val, "-1", false, "m1_val_start")
  assert_token_mask_is(vocab, m_val, "100", false, "m1_val_start")
  assert_token_mask_is(vocab, m_val, "true", false, "m1_val_start")

  assert_true(st.accept_str("42}"))
  assert_mask_equiv(st, vocab, 0, "m1_complete")
  let m_done = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_done[0], true)
  assert_token_mask_is(vocab, m_done, "}", false, "m1_complete")
  assert_token_mask_is(vocab, m_done, "true", false, "m1_complete")
  assert_token_mask_is(vocab, m_done, "0", false, "m1_complete")
}

///|
test "E4-T3-07 llama.cpp c.gbnf and json_arr.gbnf mask_vocab with ParseError and issue_span" {
  let vocab = @harness.build_vocab(32768)

  // c.gbnf stepping + EOS gating + mask_vocab equivalence
  let c_gbnf = @harness.fixture_c()
  let cg_c = @harness.compile_gbnf_ok(c_gbnf)
  let st_c = @gbnf.GrammarState::new(cg_c)
  assert_true(st_c.accept_str("int main(){"))
  assert_mask_equiv(st_c, vocab, 0, "c_inside_block")
  let m_c_mid = st_c.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_c_mid[0], false)
  assert_token_mask_is(vocab, m_c_mid, "}", true, "c_inside_block")
  assert_token_mask_is(vocab, m_c_mid, "int", true, "c_inside_block")
  assert_token_mask_is(vocab, m_c_mid, "true}", false, "c_inside_block")
  assert_token_mask_is(vocab, m_c_mid, "[]", false, "c_inside_block")
  assert_true(st_c.accept_str("return 0;}"))
  assert_mask_equiv(st_c, vocab, 0, "c_complete")
  let m_c_done = st_c.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_c_done[0], true)

  // json_arr.gbnf stepping + EOS gating + mask_vocab equivalence
  let jarr_gbnf = @harness.fixture_json_arr()
  let cg_ja = @harness.compile_gbnf_ok(jarr_gbnf)
  let st_ja = @gbnf.GrammarState::new(cg_ja)
  assert_true(st_ja.accept_str("[\n "))
  assert_mask_equiv(st_ja, vocab, 0, "json_arr_after_open")
  let m_ja_open = st_ja.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_ja_open[0], false)
  assert_token_mask_is(vocab, m_ja_open, "true", true, "json_arr_after_open")
  assert_token_mask_is(vocab, m_ja_open, "false", true, "json_arr_after_open")
  assert_token_mask_is(vocab, m_ja_open, "null", true, "json_arr_after_open")
  assert_token_mask_is(vocab, m_ja_open, "{", true, "json_arr_after_open")
  assert_token_mask_is(vocab, m_ja_open, "[", true, "json_arr_after_open")
  assert_token_mask_is(vocab, m_ja_open, "]", true, "json_arr_after_open")
  assert_true(st_ja.accept_str("true"))
  let m_ja_val = st_ja.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m_ja_val[0], false)
  assert_token_mask_is(vocab, m_ja_val, "]", true, "json_arr_after_true")
  assert_true(st_ja.accept_str("]"))
  assert_eq(st_ja.allowed_token_ids(vocab, eos_token_id=0), [0])

  // ParseError.span.{offset, line, col} checks
  assert_parse_span("root ::= \"ok\"\nbad ::= [z-a]", 2, 9, 22)
  assert_parse_span("root ::= \"ok\"\nbad ::= \"unterm", 2, 9, 22)
  assert_parse_span("root ::= \"a\"{5,2}", 1, 13, 12)
  assert_parse_span("root = \"a\"", 1, 6, 5)

  // Grammar::issue_span on ValidationIssue (UndefinedRule, DuplicateRule)
  let g_undef = match @gbnf.parse("root ::= \"ok\"\nentry ::= missing_target") {
    Ok(g) => g
    Err(e) => fail("unexpected parse error: \{e}")
  }
  let r_undef = g_undef.validate()
  let mut saw_undef = false
  for iss in r_undef.errors() {
    match iss.code {
      UndefinedRule => {
        saw_undef = true
        assert_eq(iss.rule_name, "entry")
        match g_undef.issue_span(iss) {
          Some(sp) => {
            assert_eq(sp.line, 2)
            assert_eq(sp.col, 1)
          }
          None => fail("expected Some(Span) for UndefinedRule issue")
        }
      }
      _ => ()
    }
  }
  assert_true(saw_undef)

  let g_dup = match @gbnf.parse("root ::= \"a\"\nroot ::= \"b\"") {
    Ok(g) => g
    Err(e) => fail("unexpected parse error: \{e}")
  }
  let r_dup = g_dup.validate()
  let mut saw_dup = false
  for iss in r_dup.errors() {
    match iss.code {
      DuplicateRule => {
        saw_dup = true
        match g_dup.issue_span(iss) {
          Some(sp) => assert_true(sp.line >= 1)
          None => fail("expected Some(Span) for DuplicateRule issue")
        }
      }
      _ => ()
    }
  }
  assert_true(saw_dup)
}

///|
test "E4-T3-08 llama.cpp chess.gbnf and japanese.gbnf utf8 mask_vocab with multibyte ParseError offset" {
  // 1. chess.gbnf multi-step EOS gating & mask_vocab
  let chess_gbnf = @harness.fixture_chess()
  let chess_vocab = [
    "<eos>", "1. ", "e4 ", "e5\n", "2. ", "Nf3 ", "Nc6\n", "O-O\n", "Ze4 ",
  ]
  let chess_turn1 = @harness.decode_masked_trajectory(
    chess_gbnf,
    chess_vocab,
    [1, 2, 3],
    eos_token_id=0,
  )
  assert_eq(chess_turn1.all_allowed_and_accepted, true)
  assert_eq(chess_turn1.is_complete, false)
  assert_eq(chess_turn1.eos_allowed_at_end, false)

  let chess_bad_eos = @harness.decode_masked_trajectory(
    chess_gbnf,
    chess_vocab,
    [1, 2, 3, 0],
    eos_token_id=0,
  )
  assert_eq(chess_bad_eos.all_allowed_and_accepted, false)
  assert_eq(chess_bad_eos.failed_step, Some(3))

  let chess_two_turns = @harness.decode_masked_trajectory(
    chess_gbnf,
    chess_vocab,
    [1, 2, 3, 4, 5, 6, 0],
    eos_token_id=0,
  )
  assert_eq(chess_two_turns.all_allowed_and_accepted, true)
  assert_eq(chess_two_turns.is_complete, true)
  assert_eq(chess_two_turns.eos_allowed_at_end, true)
  assert_eq(chess_two_turns.consumed, "1. e4 e5\n2. Nf3 Nc6\n")

  // 2. japanese.gbnf multi-byte UTF-8 mask_vocab on 32768 vocab
  let vocab32 = @harness.build_vocab(32768)
  let jp_gbnf = @harness.fixture_japanese()
  let cg_jp = @harness.compile_gbnf_ok(jp_gbnf)
  let st_jp = @gbnf.GrammarState::new(cg_jp)
  assert_mask_equiv(st_jp, vocab32, 0, "jp_init")
  let m_jp0 = st_jp.mask_vocab(vocab32, eos_token_id=0)
  assert_eq(m_jp0[0], false)
  assert_token_mask_is(vocab32, m_jp0, "あ", true, "jp_init")
  assert_token_mask_is(vocab32, m_jp0, "ア", true, "jp_init")
  assert_token_mask_is(vocab32, m_jp0, "日本語", true, "jp_init")
  assert_token_mask_is(vocab32, m_jp0, "東京", true, "jp_init")
  assert_token_mask_is(vocab32, m_jp0, " ", false, "jp_init")
  assert_token_mask_is(vocab32, m_jp0, "café", false, "jp_init")
  assert_token_mask_is(vocab32, m_jp0, "🚀", false, "jp_init")
  assert_token_mask_is(vocab32, m_jp0, "true", false, "jp_init")

  assert_true(st_jp.accept_str("日本語"))
  assert_mask_equiv(st_jp, vocab32, 0, "jp_after_word")
  let m_jp1 = st_jp.mask_vocab(vocab32, eos_token_id=0)
  assert_eq(m_jp1[0], true)
  assert_token_mask_is(vocab32, m_jp1, " ", true, "jp_after_word")
  assert_token_mask_is(vocab32, m_jp1, "東京", true, "jp_after_word")
  assert_token_mask_is(vocab32, m_jp1, "café", false, "jp_after_word")
  assert_token_mask_is(vocab32, m_jp1, "🚀", false, "jp_after_word")
  assert_false(st_jp.can_accept_str("\u3000"))

  assert_true(st_jp.accept_str(" "))
  let m_jp_sep = st_jp.mask_vocab(vocab32, eos_token_id=0)
  assert_eq(m_jp_sep[0], false)
  assert_token_mask_is(vocab32, m_jp_sep, " ", false, "jp_after_space")
  assert_token_mask_is(vocab32, m_jp_sep, "東京", true, "jp_after_space")

  // 3. ParseError.span.offset with multi-byte UTF-8 prefix ("あ" is 1 Char in Lexer)
  assert_parse_span("root ::= \"あ\"\nbad ::= [z-a]", 2, 9, 21)
}

///|
test "E4-T3-09 large vocab 32768 65536 128000 mask_vocab allowed_token_ids and can_accept_str equivalence" {
  let schema =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "tool": { "type": "string", "pattern": "^(search|calc)$" }
    #|      },
    #|      "required": ["tool"]
    #|    },
    #|    {
    #|      "properties": {
    #|        "count": { "type": "integer", "minimum": 1, "maximum": 99 }
    #|      },
    #|      "required": ["count"]
    #|    }
    #|  ],
    #|  "properties": { "tool": true, "count": true },
    #|  "additionalProperties": false
    #|}
  let cg_schema = @harness.compile_schema_ok(schema)
  let cg_jarr = @harness.compile_gbnf_ok(@harness.fixture_json_arr())
  let sizes = [32768, 65536, 128000]
  for size in sizes {
    let vocab = @harness.build_vocab(size)
    // Trajectory 1: M1 compound schema across initial, mid-tool, and terminal states
    let st_s = @gbnf.GrammarState::new(cg_schema)
    assert_mask_equiv(st_s, vocab, 0, "schema_\{size}_init")
    assert_true(st_s.accept_str("{\"tool\": \""))
    assert_mask_equiv(st_s, vocab, 0, "schema_\{size}_tool")
    assert_true(st_s.accept_str("search\", \"count\": 42}"))
    assert_mask_equiv(st_s, vocab, 0, "schema_\{size}_done")
    let m_s_done = st_s.mask_vocab(vocab, eos_token_id=0)
    assert_eq(m_s_done[0], true)
    assert_token_mask_is(vocab, m_s_done, "}", false, "schema_\{size}_done")
    assert_token_mask_is(vocab, m_s_done, "true", false, "schema_\{size}_done")

    // Trajectory 2: llama.cpp json_arr.gbnf across open, element, and closed states
    let st_j = @gbnf.GrammarState::new(cg_jarr)
    assert_true(st_j.accept_str("[\n "))
    assert_mask_equiv(st_j, vocab, 0, "jarr_\{size}_open")
    assert_true(st_j.accept_str("true"))
    assert_mask_equiv(st_j, vocab, 0, "jarr_\{size}_after_true")
    assert_true(st_j.accept_str("]"))
    assert_mask_equiv(st_j, vocab, 0, "jarr_\{size}_done")
    assert_eq(st_j.allowed_token_ids(vocab, eos_token_id=0), [0])
  }
}
