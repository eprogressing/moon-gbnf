// Copyright 2026 eprogressing
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
test "adversarial: escaped object keys cannot bypass declared properties" {
  let s1 = "{\"type\":\"object\",\"properties\":{\"admin\":{\"const\":false}},\"additionalProperties\":true}"
  let cg1 = @moon-gbnf.compile_json_schema(s1).unwrap()
  assert_false(cg1.matches("{\"\\u0061dmin\": true}"))
  assert_true(cg1.matches("{\"admin\": false}"))
  assert_true(cg1.matches("{\"\\u0061_other\": true}"))

  let dec1 = @moon-gbnf.SchemaDecoder::new(s1).unwrap()
  assert_false(dec1.matches("{\"\\u0061dmin\": true}"))
  assert_true(dec1.matches("{\"\\u0061dmin\": false}"))
  assert_true(dec1.matches("{\"\\u0061_other\": true}"))

  let s2 = "{\"type\":\"object\",\"properties\":{\"a\":{\"type\":\"integer\",\"minimum\":100}},\"additionalProperties\":{\"type\":\"string\"}}"
  let cg2 = @moon-gbnf.compile_json_schema(s2).unwrap()
  assert_false(cg2.matches("{\"\\u0061\": \"hacked\"}"))
  let dec2 = @moon-gbnf.SchemaDecoder::new(s2).unwrap()
  assert_false(dec2.matches("{\"\\u0061\": \"hacked\"}"))
  assert_true(dec2.matches("{\"\\u0061\": 100}"))

  let s3 = "{\"type\":\"object\",\"properties\":{\"a/b\":{\"const\":1}},\"additionalProperties\":true}"
  let cg3 = @moon-gbnf.compile_json_schema(s3).unwrap()
  assert_false(cg3.matches("{\"a\\/b\": 2}"))
  let dec3 = @moon-gbnf.SchemaDecoder::new(s3).unwrap()
  assert_false(dec3.matches("{\"a\\/b\": 2}"))
  assert_true(dec3.matches("{\"a\\/b\": 1}"))
}

///|
test "adversarial: allOf + anyOf never silently drops unsupported Draft 2020-12 branches" {
  let schema = "{\"allOf\":[{\"type\":\"integer\"},{\"anyOf\":[{\"minimum\":1,\"maximum\":5},{\"multipleOf\":10}]}]}"
  // Layer 1 MUST fail-closed instead of silently dropping `multipleOf: 10`
  match @moon-gbnf.compile_json_schema(schema) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => fail("expected Layer 1 fail-closed UnsupportedSchema")
  }
  // SchemaDecoder automatically upgrades to Layer 2 and accepts both branches
  let dec = @moon-gbnf.SchemaDecoder::new(schema).unwrap()
  assert_eq(dec.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec.matches("3"))
  assert_true(dec.matches("10"))
  assert_true(dec.matches("20"))
  assert_false(dec.matches("7"))
}

///|
test "adversarial: SchemaDecoder exact Draft 2020-12 parity on custom vocab, untyped, format, integers" {
  // 1. Built-in meta/core disables validation vocabulary -> "type": "string" must accept 123
  let core_schema = "{\"$schema\":\"https://json-schema.org/draft/2020-12/meta/core\",\"type\":\"string\"}"
  let v_core = @moon-gbnf.Draft202012Validator::new(core_schema).unwrap()
  assert_true(v_core.is_valid("123"))
  let d_core = @moon-gbnf.SchemaDecoder::new(core_schema).unwrap()
  assert_true(d_core.matches("123"))
  let d_core_l2 = @moon-gbnf.SchemaDecoder::new(core_schema, force_layer2=true).unwrap()
  assert_true(d_core_l2.matches("123"))

  // 2. Untyped schemas ignore non-matching JSON types
  let d_minlen = @moon-gbnf.SchemaDecoder::new("{\"minLength\":3}").unwrap()
  assert_true(d_minlen.matches("42"))
  assert_false(d_minlen.matches("\"ab\""))
  assert_true(d_minlen.matches("\"abc\""))

  let d_req = @moon-gbnf.SchemaDecoder::new("{\"required\":[\"a\"]}").unwrap()
  assert_true(d_req.matches("123"))
  assert_false(d_req.matches("{}"))

  let d_minitems = @moon-gbnf.SchemaDecoder::new("{\"minItems\":2}").unwrap()
  assert_true(d_minitems.matches("\"hi\""))
  assert_false(d_minitems.matches("[1]"))

  // 3. Draft 2020-12 integer accepts 1.0 and 1e2
  let d_int = @moon-gbnf.SchemaDecoder::new("{\"type\":\"integer\"}").unwrap()
  assert_true(d_int.matches("1.0"))
  assert_true(d_int.matches("1e2"))
  assert_false(d_int.matches("1.5"))

  // 4. Format annotation-only accepts non-strings and non-matching strings
  let d_fmt = @moon-gbnf.SchemaDecoder::new("{\"format\":\"date\"}").unwrap()
  assert_true(d_fmt.matches("12"))
  assert_true(d_fmt.matches("false"))
  assert_true(d_fmt.matches("\"not-a-date\""))
}

///|
test "adversarial: Unicode surrogate pair length, raw U+007F, and non-BMP escaped regex" {
  // Surrogate pair "\uD83D\uDCA9" is 1 Unicode scalar in BOTH Layer 1 and Layer 2
  let cg_min2 = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"minLength\":2}",
  ).unwrap()
  assert_false(cg_min2.matches("\"\\uD83D\\uDCA9\""))
  assert_true(cg_min2.matches("\"\\uD83D\\uDCA9\\uD83D\\uDCA9\""))

  let cg_max1 = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"maxLength\":1}",
  ).unwrap()
  assert_true(cg_max1.matches("\"\\uD83D\\uDCA9\""))
  assert_false(cg_max1.matches("\"\\uD800\""))

  let dec_min2 = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"string\",\"minLength\":2}",
  ).unwrap()
  assert_false(dec_min2.matches("\"\\uD83D\\uDCA9\""))

  // Raw U+007F is valid per RFC 8259
  let cg_str = @moon-gbnf.compile_json_schema("{\"type\":\"string\"}").unwrap()
  assert_true(cg_str.matches("\"\u{007F}\""))

  // Non-BMP regex matches both raw emoji and UTF-16 surrogate escape
  let cg_emoji = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^[😀]$\"}",
  ).unwrap()
  assert_true(cg_emoji.matches("\"😀\""))
  assert_true(cg_emoji.matches("\"\\uD83D\\uDE00\""))
  assert_false(cg_emoji.matches("\"a\""))
}

///|
test "adversarial: oneOf Int64::MAX boundary, exact decimals, and huge exponents" {
  // Probe A: [0, Int64::MAX] XOR [-10, -1] MUST accept Int64::MAX
  let oneof_a = "{\"oneOf\":[{\"type\":\"integer\",\"minimum\":0,\"maximum\":9223372036854775807},{\"type\":\"integer\",\"minimum\":-10,\"maximum\":-1}]}"
  let cg_a = @moon-gbnf.compile_json_schema(oneof_a).unwrap()
  assert_true(cg_a.matches("9223372036854775807"))
  assert_true(cg_a.matches("9223372036854775806"))
  assert_true(cg_a.matches("-5"))
  assert_false(cg_a.matches("9223372036854775808"))

  // Probe B: (-inf, Int64::MAX] XOR [0, +inf) MUST reject Int64::MAX (overlaps BOTH!) and accept Int64::MAX + 1
  let oneof_b = "{\"oneOf\":[{\"type\":\"integer\",\"maximum\":9223372036854775807},{\"type\":\"integer\",\"minimum\":0}]}"
  let cg_b = @moon-gbnf.compile_json_schema(oneof_b).unwrap()
  assert_false(cg_b.matches("9223372036854775807"))
  assert_false(cg_b.matches("9223372036854775806"))
  assert_true(cg_b.matches("9223372036854775808"))
  assert_true(cg_b.matches("-1"))

  // Exact decimal const in Layer 1 (no Float64 rounding!)
  let cg_dec = @moon-gbnf.compile_json_schema(
    "{\"const\":0.123456789123456789}",
  ).unwrap()
  assert_true(cg_dec.matches("0.123456789123456789"))
  assert_false(cg_dec.matches("0.12345678912345678"))

  // Huge exponents in Layer 2 (zero exponent clamping!)
  let v_huge = @moon-gbnf.Draft202012Validator::new(
    "{\"const\":1e1000000000000000}",
  ).unwrap()
  assert_true(v_huge.is_valid("1e1000000000000000"))
  assert_false(v_huge.is_valid("1e1000000000000001"))
}

///|
test "adversarial: stack safety, ReDoS budget propagation, lexer overflow, and Unicode scalar checks" {
  // 1. Long regex match (15,000 chars) must NOT overflow JS/WASM call stack
  let buf = StringBuilder()
  for i = 0; i < 15000; i = i + 1 {
    buf.write_char('a')
  }
  let long_a = buf.to_string()
  assert_eq(@moon-gbnf.ecma_regex_matches("^a+$", long_a), Ok(true))

  // 2. Deeply nested GBNF parens must return clean Err(ParseError), never stack overflow
  let pbuf = StringBuilder()
  pbuf.write_string("root ::= ")
  for i = 0; i < 6000; i = i + 1 {
    pbuf.write_char('(')
  }
  pbuf.write_string("\"a\"")
  for i = 0; i < 6000; i = i + 1 {
    pbuf.write_char(')')
  }
  match @moon-gbnf.parse(pbuf.to_string()) {
    Err(pe) => assert_true(pe.message.contains("depth"))
    Ok(_) => fail("expected ParseError on excessive nesting depth")
  }

  // 3. ReDoS step exhaustion inside `not` MUST return EvaluationLimit (NEVER valid=true + EOS!)
  let redos_schema = "{\"not\":{\"pattern\":\"^(a+)+b$|^a+$\"}}"
  match
    @moon-gbnf.validate_draft2020_12(
      redos_schema, "\"aaaaaaaaaaaaaaaaaaaaaaaaa\"",
    ) {
    Err(@moon-gbnf.Draft202012Error::EvaluationLimit(_)) => ()
    _ => fail("expected EvaluationLimit on ReDoS step exhaustion")
  }
  let redos_dec = @moon-gbnf.SchemaDecoder::new(redos_schema).unwrap()
  assert_false(redos_dec.matches("\"aaaaaaaaaaaaaaaaaaaaaaaaa\""))

  // 4. Negative lookahead step exhaustion MUST NOT invert to Ok(true)
  match
    @moon-gbnf.ecma_regex_matches(
      "^(?!(a+)+b|a+$)", "aaaaaaaaaaaaaaaaaaaaaaaaa",
    ) {
    Err(msg) => assert_true(msg.contains("limit"))
    Ok(v) => fail("expected Err on lookahead budget exhaustion, got Ok(\{v})")
  }

  // 5. GBNF repetition Int32 overflow and invalid Unicode scalar escapes rejected cleanly
  match @moon-gbnf.parse("root ::= \"a\"{4294967296}") {
    Err(_) => ()
    Ok(_) => fail("expected ParseError on repetition overflow")
  }
  match @moon-gbnf.parse("root ::= \"a\"{2147483648}") {
    Err(_) => ()
    Ok(_) => fail("expected ParseError on Int32 repetition overflow")
  }
  match @moon-gbnf.parse("root ::= \"\\uD800\"") {
    Err(_) => ()
    Ok(_) => fail("expected ParseError on lone surrogate escape")
  }
  match @moon-gbnf.parse("root ::= \"\\U00110000\"") {
    Err(_) => ()
    Ok(_) => fail("expected ParseError on > U+10FFFF escape")
  }
}

///|
test "adversarial: RFC 6901 JSON Pointer ~1/~0 and percent-encoded fragments in Layer 1 & Layer 2" {
  let ptr_schema = "{\"$defs\":{\"a/b\":{\"type\":\"integer\"},\"a~1b\":{\"type\":\"string\"}},\"$ref\":\"#/$defs/a~1b\"}"
  let cg = @moon-gbnf.compile_json_schema(ptr_schema).unwrap()
  assert_true(cg.matches("1"))
  assert_false(cg.matches("\"x\""))

  let pct_schema = "{\"$defs\":{\"a\":{\"type\":\"integer\"}},\"$ref\":\"#%2F$defs%2Fa\"}"
  let cg_pct = @moon-gbnf.compile_json_schema(pct_schema).unwrap()
  assert_true(cg_pct.matches("42"))
  assert_false(cg_pct.matches("\"no\""))
  let v_pct = @moon-gbnf.Draft202012Validator::new(pct_schema).unwrap()
  assert_true(v_pct.is_valid("42"))
  assert_false(v_pct.is_valid("\"no\""))
}

///|
test "adversarial: Layer 2 early pruning, IncJsonState clone isolation, bounded stacks, Unicode & format" {
  // 1. maxItems: 1 rejects comma immediately after `[1`
  let d_arr = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"array\",\"uniqueItems\":true,\"maxItems\":1}",
  ).unwrap()
  assert_true(d_arr.accept_str("[1"))
  assert_eq(d_arr.allowed_token_ids(["<eos>", ",", "]"], eos_token_id=0), [2])

  // 2. maxProperties: 1 + dependentRequired rejects `{"a"` immediately at key close
  let d_dep = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"object\",\"maxProperties\":1,\"dependentRequired\":{\"a\":[\"b\"]}}",
  ).unwrap()
  assert_false(d_dep.accept_str("{\"a\""))

  // 3. maxLength: 1 rejects overlength string prefix `"aa` before closing quote
  let d_len = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"string\",\"maxLength\":1,\"not\":{\"const\":\"b\"}}",
  ).unwrap()
  assert_true(d_len.accept_str("\"a"))
  assert_false(d_len.accept_str("a"))
  assert_true(d_len.accept_str("\""))
  assert_true(d_len.is_complete())

  // 4. IncJsonState clone & current_root_json deep-copy isolation
  let inc = @moon-gbnf.IncJsonState::new()
  let _ = inc.accept_str("[1,2]").unwrap()
  let inc2 = inc.clone()
  match inc.current_root_json() {
    Some(Array(arr)) => arr.push(Json::number(99.0))
    _ => fail("expected array")
  }
  match inc2.current_root_json() {
    Some(Array(arr2)) => assert_eq(arr2.length(), 2)
    _ => fail("expected independent cloned array")
  }

  // 5. Exponential ambiguous grammar is bounded cleanly by max_active_stacks
  let ambig = @moon-gbnf.compile(
    "root ::= \"a\" root \"b\" | \"a\" root \"c\" | \"\"",
  ).unwrap()
  let st = @moon-gbnf.GrammarState::new(ambig)
  let mut hit_limit = false
  for i = 0; i < 20; i = i + 1 {
    if !st.accept_char('a') {
      hit_limit = st.stack_limit_exceeded()
      break
    }
  }
  assert_true(hit_limit)

  // 6. Extended Unicode properties, IPv4 leading zeros, and RFC 3339 leap-second date
  assert_eq(@moon-gbnf.ecma_regex_matches("^\\p{Lu}$", "Ā"), Ok(true))
  assert_eq(
    @moon-gbnf.ecma_regex_matches("^\\p{Script=Greek}$", "Ω"),
    Ok(true),
  )
  assert_false(@moon-gbnf.validate_format_value("ipv4", "01.02.03.04"))
  assert_true(@moon-gbnf.validate_format_value("ipv4", "192.168.0.1"))
  assert_false(
    @moon-gbnf.validate_format_value("date-time", "2024-01-15T23:59:60Z"),
  )
  assert_true(
    @moon-gbnf.validate_format_value("date-time", "1998-12-31T23:59:60Z"),
  )
}

///|
test "adversarial R2: embedded $id vocabulary inheritance & static array domain" {
  // 1. Static array domain must not narrow child resource declaring meta/core
  let s_core_child =
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "type": "array",
    #|  "items": {
    #|    "$id": "https://example.com/sub-no-val",
    #|    "$schema": "https://json-schema.org/draft/2020-12/meta/core",
    #|    "type": "string"
    #|  }
    #|}
  let v1 = @moon-gbnf.Draft202012Validator::new(s_core_child).unwrap()
  assert_true(v1.is_valid("[123]"))
  let d1 = @moon-gbnf.SchemaDecoder::new(s_core_child).unwrap()
  assert_true(d1.matches("[123]"))
  let d1_l2 = @moon-gbnf.SchemaDecoder::new(s_core_child, force_layer2=true).unwrap()
  assert_true(d1_l2.matches("[123]"))

  // 2. Embedded $id without its own $schema inherits enclosing dialect (meta/applicator disables validation)
  let s_inherit =
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/meta/applicator",
    #|  "properties": {
    #|    "a": {
    #|      "$id": "https://example.com/sub-inherit",
    #|      "type": "string"
    #|    }
    #|  }
    #|}
  let v2 = @moon-gbnf.Draft202012Validator::new(s_inherit).unwrap()
  assert_true(v2.is_valid("{\"a\":123}"))
  let d2 = @moon-gbnf.SchemaDecoder::new(s_inherit).unwrap()
  assert_true(d2.matches("{\"a\":123}"))
  let d2_l2 = @moon-gbnf.SchemaDecoder::new(s_inherit, force_layer2=true).unwrap()
  assert_true(d2_l2.matches("{\"a\":123}"))

  // 3. Referenced embedded $id child inside $defs inherits enclosing dialect
  let s_inherit_ref =
    #|{
    #|  "$id": "https://example.org/root",
    #|  "$schema": "https://json-schema.org/draft/2020-12/meta/applicator",
    #|  "$defs": {
    #|    "c": { "$id": "child", "type": "string" }
    #|  },
    #|  "items": { "$ref": "child" }
    #|}
  let v3 = @moon-gbnf.Draft202012Validator::new(s_inherit_ref).unwrap()
  assert_true(v3.is_valid("[1]"))
  let d3 = @moon-gbnf.SchemaDecoder::new(s_inherit_ref).unwrap()
  assert_true(d3.matches("[1]"))
}

///|
test "adversarial R2: oneOf full Int64 range no overflow & exact DecNum Layer 1" {
  // 1. Full signed Int64 span in oneOf must NOT overflow hi - lo into finite enumeration
  let s_full = "{\"oneOf\":[{\"type\":\"integer\",\"minimum\":-9223372036854775808,\"maximum\":9223372036854775807},{\"type\":\"null\"}]}"
  let cg_full = @moon-gbnf.compile_json_schema(s_full).unwrap()
  assert_true(cg_full.matches("0"))
  assert_true(cg_full.matches("null"))
  assert_true(cg_full.matches("-9223372036854775808"))
  assert_true(cg_full.matches("9223372036854775807"))

  let s_half = "{\"oneOf\":[{\"type\":\"integer\",\"minimum\":-9223372036854775808,\"maximum\":0},{\"type\":\"null\"}]}"
  let cg_half = @moon-gbnf.compile_json_schema(s_half).unwrap()
  assert_true(cg_half.matches("0"))
  assert_false(cg_half.matches("1"))

  // 2. Exact DecNum bounds in Layer 1 never authorize mathematically invalid integers
  let cg_min_eps = @moon-gbnf.compile_json_schema(
    "{\"type\":\"integer\",\"minimum\":1.0000000000000001}",
  ).unwrap()
  assert_false(cg_min_eps.matches("1"))
  assert_true(cg_min_eps.matches("2"))

  let cg_max_eps = @moon-gbnf.compile_json_schema(
    "{\"type\":\"integer\",\"maximum\":0.99999999999999999}",
  ).unwrap()
  assert_false(cg_max_eps.matches("1"))
  assert_true(cg_max_eps.matches("0"))

  let cg_tiny = @moon-gbnf.compile_json_schema(
    "{\"type\":\"integer\",\"minimum\":1e-400}",
  ).unwrap()
  assert_false(cg_tiny.matches("0"))
  assert_true(cg_tiny.matches("1"))

  // 3. High-precision decimal const collisions in allOf / oneOf
  let s_allof_const = "{\"allOf\":[{\"const\":0.123456789123456789},{\"const\":0.12345678912345678}]}"
  assert_true(@moon-gbnf.compile_json_schema(s_allof_const) is Err(_))
  let s_oneof_const = "{\"oneOf\":[{\"const\":0.123456789123456789},{\"const\":0.12345678912345678}]}"
  let cg_oneof_const = @moon-gbnf.compile_json_schema(s_oneof_const).unwrap()
  assert_true(cg_oneof_const.matches("0.123456789123456789"))
  assert_true(cg_oneof_const.matches("0.12345678912345678"))

  // 4. Default SchemaDecoder routes non-integer minLength repr to Layer 2
  let d_ml = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"string\",\"minLength\":1.00000000000000001}",
  ).unwrap()
  assert_false(d_ml.matches("\"a\""))
  assert_true(d_ml.matches("\"ab\""))
}

///|
test "adversarial R2: regex stack safety, budget charging, Unicode 16, postfix GBNF depth" {
  // 1. Grouped repetitions survive large inputs without JS/WASM stack overflow
  let buf_a = StringBuilder()
  for i = 0; i < 4000; i = i + 1 {
    buf_a.write_char('a')
  }
  let long_a = buf_a.to_string()
  assert_eq(@moon-gbnf.ecma_regex_matches("^(a)+$", long_a), Ok(true))

  let buf_ab = StringBuilder()
  for i = 0; i < 600; i = i + 1 {
    buf_ab.write_string("ab")
  }
  let long_ab = buf_ab.to_string()
  assert_eq(@moon-gbnf.ecma_regex_matches("^(?:ab)+$", long_ab), Ok(true))
  assert_eq(
    @moon-gbnf.ecma_regex_matches("^((((((((((ab))))))))))+$", long_ab),
    Ok(true),
  )

  // 2. Iterative scan budget charging prevents uncharged quadratic scans
  let buf_q = StringBuilder()
  for i = 0; i < 2000; i = i + 1 {
    buf_q.write_char('a')
  }
  assert_true(
    @moon-gbnf.ecma_regex_matches("a{2001}", buf_q.to_string()) is Err(_),
  )

  // 3. Exact Unicode 16 property tables (zero White_Space/Lu/Script/Script_Extensions discrepancies)
  assert_eq(
    @moon-gbnf.ecma_regex_matches("^\\p{White_Space}$", "\uFEFF"),
    Ok(false),
  )
  assert_eq(@moon-gbnf.ecma_regex_matches("^\\p{White_Space}$", " "), Ok(true))
  assert_eq(@moon-gbnf.ecma_regex_matches("^\\p{Lu}$", "Ǆ"), Ok(true))
  assert_eq(
    @moon-gbnf.ecma_regex_matches("^\\p{Script=Latin}$", "ᴦ"),
    Ok(false),
  )
  assert_eq(
    @moon-gbnf.ecma_regex_matches("^\\p{Script_Extensions=Katakana}$", "ー"),
    Ok(true),
  )
  assert_eq(
    @moon-gbnf.ecma_regex_matches("^\\p{Script=Katakana}$", "ー"),
    Ok(false),
  )
  assert_eq(@moon-gbnf.ecma_regex_matches("^\\p{ID_Start}$", "A"), Ok(true))

  // 4. Deep GBNF postfix repetition returns clean ParseError (no RangeError)
  let q_buf = StringBuilder()
  q_buf.write_string("root ::= \"a\"")
  for i = 0; i < 6000; i = i + 1 {
    q_buf.write_char('?')
  }
  assert_true(@moon-gbnf.compile(q_buf.to_string()) is Err(_))
}

///|
test "adversarial R2: allOf+anyOf optional prop, non-BMP >64 ranges, surrogates, anchors, leap seconds, stack-cap mask, event clone" {
  // 1. allOf + anyOf + additionalProperties:false preserves satisfiable `{}` branch
  let s_opt =
    #|{
    #|  "allOf": [
    #|    {"additionalProperties": false},
    #|    {"anyOf": [{"type": "object", "properties": {"foo": {"type": "integer"}}}, {"type": "string"}]}
    #|  ]
    #|}
  let cg_opt = @moon-gbnf.compile_json_schema(s_opt).unwrap()
  assert_true(cg_opt.matches("{}"))
  assert_false(cg_opt.matches("{\"foo\":1}"))
  assert_true(cg_opt.matches("\"hi\""))

  // 2. Non-BMP regex range with 65 elements (`^[😀-🙀]$`) and non-BMP property trie
  let cg_65 = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^[😀-🙀]$\"}",
  ).unwrap()
  assert_true(cg_65.matches("\"\\uD83D\\uDE00\""))
  assert_true(cg_65.matches("\"\\uD83D\\uDE40\""))
  assert_false(cg_65.matches("\"\\uD83D\\uDE41\""))

  let cg_nonbmp_prop = @moon-gbnf.compile_json_schema(
    "{\"type\":\"object\",\"properties\":{\"😀\":{\"const\":false}},\"additionalProperties\":true}",
  ).unwrap()
  assert_true(cg_nonbmp_prop.matches("{\"\\uD83D\\uDE01\":true}"))
  assert_false(cg_nonbmp_prop.matches("{\"\\uD83D\\uDE00\":true}"))

  // 3. Positive GBNF range spanning surrogate block excludes U+D800..U+DFFF
  let cg_sur = @moon-gbnf.compile("root ::= [\\uD7FF-\\uE000]").unwrap()
  let st_sur = @moon-gbnf.GrammarState::new(cg_sur)
  assert_true(st_sur.can_accept_codepoint(0xD7FF))
  assert_true(st_sur.can_accept_codepoint(0xE000))
  assert_false(st_sur.can_accept_codepoint(0xD800))
  assert_false(st_sur.accept_codepoint(0xD800))

  // 4. Active-stack cap: mask_vocab agrees with can_accept_codepoint & accept_str
  let ambig = @moon-gbnf.compile(
    "root ::= \"a\" root \"b\" | \"a\" root \"c\" | \"\"",
  ).unwrap()
  let st_ambig = @moon-gbnf.GrammarState::new(ambig)
  for i = 0; i < 10; i = i + 1 {
    assert_true(st_ambig.accept_char('a'))
  }
  let m = st_ambig.mask_vocab(["a", "aa", "b"])
  assert_eq(m[0], st_ambig.can_accept_codepoint(97))
  assert_eq(m[0], st_ambig.can_accept_str("a"))
  assert_eq(m[0], st_ambig.clone().accept_str("a"))

  // 5. Percent-encoded plain-name $anchor and $dynamicAnchor (`#%61`)
  let s_anc = "{\"$defs\":{\"a\":{\"$anchor\":\"a\",\"type\":\"number\"}},\"$ref\":\"#%61\"}"
  let v_anc = @moon-gbnf.Draft202012Validator::new(s_anc).unwrap()
  assert_true(v_anc.is_valid("1"))
  assert_false(v_anc.is_valid("\"x\""))

  // 6. Strict RFC 3339 leap seconds reject unannounced month-end dates
  assert_false(
    @moon-gbnf.validate_format_value("date-time", "2024-01-31T23:59:60Z"),
  )
  assert_false(
    @moon-gbnf.validate_format_value("date-time", "2024-02-29T23:59:60Z"),
  )
  assert_true(
    @moon-gbnf.validate_format_value("date-time", "2016-12-31T23:59:60Z"),
  )
  assert_true(
    @moon-gbnf.validate_format_value("date-time", "2017-01-01T00:59:60+01:00"),
  )

  // 7. patternProperties regex exhaustion propagates as EvaluationLimit (not additionalProperties)
  let s_pp = "{\"patternProperties\":{\"^(a+)+b$|^a+$\":true},\"additionalProperties\":false}"
  let d_pp = @moon-gbnf.SchemaDecoder::new(s_pp).unwrap()
  assert_false(d_pp.accept_str("{\"aaaaaaaaaaaaaaaaaaaaaaaaa\":1}"))
  match d_pp.last_error() {
    Some(msg) => assert_true(msg.contains("EvaluationLimit"))
    None =>
      fail(
        "expected EvaluationLimit diagnostic on patternProperties exhaustion",
      )
  }

  // 8. Public IncJsonEvent payloads are isolated snapshots (mutating event cannot corrupt parser)
  let inc = @moon-gbnf.IncJsonState::new()
  let evts = inc.accept_str("[[1]]").unwrap()
  for e in evts {
    match e {
      @moon-gbnf.IncJsonEvent::RootClosed(Array(arr)) => arr.clear()
      _ => ()
    }
  }
  match inc.current_root_json() {
    Some(Array(arr)) => assert_eq(arr.length(), 1)
    _ =>
      fail("IncJsonState root corrupted by mutating RootClosed event payload")
  }
}

///|
test "adversarial R3: cumulative GBNF AST height, deep schema indexing, Layer 1 DecNum length bounds, linear-time alternation regex, gc= scoping" {
  // 1. R3-01: Cumulative parens + postfix quantifiers return structured ParseError (never JS RangeError)
  let mut g_bomb = "\"a\""
  for d = 20; d >= 0; d = d - 1 {
    let qs = StringBuilder()
    for q = 0; q < 256 - d; q = q + 1 {
      qs.write_char('?')
    }
    g_bomb = "(\{g_bomb})\{qs.to_string()}"
  }
  assert_true(@moon-gbnf.compile("root ::= \{g_bomb}") is Err(_))

  // 2. R3-02: Deeply nested schema registration succeeds with O(1) call stack (no RangeError)
  let s_open = StringBuilder()
  let s_close = StringBuilder()
  for i = 0; i < 2000; i = i + 1 {
    s_open.write_string("{\"items\":")
    s_close.write_char('}')
  }
  let deep_schema = "\{s_open.to_string()}true\{s_close.to_string()}"
  match @moon-gbnf.Draft202012Validator::new(deep_schema) {
    Ok(v_deep) => assert_true(v_deep.is_valid("[]"))
    Err(@moon-gbnf.Draft202012Error::InvalidJson(_)) => ()
    Err(e) => fail("unexpected error on deep schema: \{e}")
  }
  match @moon-gbnf.SchemaDecoder::new(deep_schema) {
    Ok(d_deep) => assert_true(d_deep.matches("[]"))
    Err(@moon-gbnf.SchemaError::InvalidJson(_)) => ()
    Err(e) => fail("unexpected decoder error on deep schema: \{e}")
  }

  // 3. R3-03: Layer 1 parse_non_neg_int_opt uses exact DecNum (never rounds near-integers or 1e-400)
  for
    bad_s in [
      "{\"type\":\"string\",\"minLength\":1.00000000000000001}", "{\"type\":\"string\",\"maxLength\":1.99999999999999999}",
      "{\"type\":\"string\",\"minLength\":1e-400}", "{\"type\":\"array\",\"minItems\":1.00000000000000001}",
      "{\"type\":\"array\",\"maxItems\":1.99999999999999999}",
    ] {
    assert_true(@moon-gbnf.compile_json_schema(bad_s) is Err(_))
  }

  // 4. R3-04: Linear-time alternation & delimited repeated regexes succeed on long inputs
  let a200 = StringBuilder()
  for i = 0; i < 200; i = i + 1 {
    a200.write_char(if i % 2 == 0 { 'a' } else { 'b' })
  }
  assert_eq(
    @moon-gbnf.ecma_regex_matches("^(a|b)+$", a200.to_string()),
    Ok(true),
  )

  let qstr = StringBuilder()
  qstr.write_char('"')
  for i = 0; i < 200; i = i + 1 {
    qstr.write_string(if i % 10 == 0 { "\\\"" } else { "x" })
  }
  qstr.write_char('"')
  assert_eq(
    @moon-gbnf.ecma_regex_matches(
      "^\"(?:\\\\.|[^\"\\\\])*\"$",
      qstr.to_string(),
    ),
    Ok(true),
  )

  let dom = StringBuilder()
  for i = 0; i < 100; i = i + 1 {
    dom.write_string("ab.")
  }
  dom.write_string("com")
  assert_eq(
    @moon-gbnf.ecma_regex_matches(
      "^(?:[a-z0-9]+\\.)+[a-z]{2,}$",
      dom.to_string(),
    ),
    Ok(true),
  )

  let hex_col = StringBuilder()
  for i = 0; i < 100; i = i + 1 {
    hex_col.write_string("ab:")
  }
  hex_col.write_string("cd")
  assert_eq(
    @moon-gbnf.ecma_regex_matches(
      "^(?:[0-9a-f]{2}:)*[0-9a-f]{2}$",
      hex_col.to_string(),
    ),
    Ok(true),
  )

  let csv = StringBuilder()
  for i = 0; i < 100; i = i + 1 {
    csv.write_string("abc,")
  }
  assert_eq(
    @moon-gbnf.ecma_regex_matches("^(?:[a-z]+,)+$", csv.to_string()),
    Ok(true),
  )

  // 5. R3-05: General_Category= / gc= strictly scoped; Any / Assigned / Cs supported
  assert_false(@moon-gbnf.ecma_regex_is_valid("^\\p{General_Category=ASCII}$"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("^\\p{gc=White_Space}$"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("^\\p{gc=Emoji}$"))
  assert_eq(@moon-gbnf.ecma_regex_matches("^\\p{Any}$", "A"), Ok(true))
  assert_eq(@moon-gbnf.ecma_regex_matches("^\\p{Assigned}$", "A"), Ok(true))
  assert_eq(@moon-gbnf.ecma_regex_matches("^\\p{Cs}$", "A"), Ok(false))
  assert_eq(@moon-gbnf.ecma_regex_matches("^\\P{Cs}$", "A"), Ok(true))
}

///|
test "adversarial R4: Layer 1 depth guard, iterative json_deep_equal, optional-false allOf+anyOf, backref & lazy regex, validator DAG step budget" {
  // 1. P0-01A / R4-01: Deeply nested Layer 1 schema returns UnsupportedSchema (no RangeError)
  let s_open = StringBuilder()
  let s_close = StringBuilder()
  for i = 0; i < 2000; i = i + 1 {
    s_open.write_string("{\"items\":")
    s_close.write_char('}')
  }
  let deep_items = "\{s_open.to_string()}true\{s_close.to_string()}"
  assert_true(
    @moon-gbnf.compile_json_schema(deep_items)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  // Moderate nesting (depth 50) succeeds with bounded GBNF size (no O(d^2) rule-name bloat)
  let m_open = StringBuilder()
  let m_close = StringBuilder()
  for i = 0; i < 50; i = i + 1 {
    m_open.write_string("{\"items\":")
    m_close.write_char('}')
  }
  let mod_items = "\{m_open.to_string()}true\{m_close.to_string()}"
  let mod_gbnf = @moon-gbnf.json_schema_to_gbnf(mod_items).unwrap()
  assert_true(mod_gbnf.length() < 32768)

  // 2. P0-01B / R4-02: Deeply nested annotation with $id must not overflow json_deep_equal
  let a_open = StringBuilder()
  let a_close = StringBuilder()
  for i = 0; i < 5000; i = i + 1 {
    a_open.write_char('[')
    a_close.write_char(']')
  }
  let deep_annot = "{\"$id\":\"https://example.org/root\",\"default\":\{a_open.to_string()}true\{a_close.to_string()}}"
  let v_annot = @moon-gbnf.Draft202012Validator::new(deep_annot).unwrap()
  assert_true(v_annot.is_valid("[]"))
  let d_annot = @moon-gbnf.SchemaDecoder::new(deep_annot).unwrap()
  assert_true(d_annot.matches("[]"))

  // 3. P1-01: Optional property with unsatisfiable value schema (`"a": false`) inside allOf+anyOf preserves `{}`
  let s_opt_false =
    #|{
    #|  "allOf": [
    #|    {"type": "object"},
    #|    {
    #|      "anyOf": [
    #|        {"required": ["b"]},
    #|        {"properties": {"a": false}, "additionalProperties": false}
    #|      ]
    #|    }
    #|  ]
    #|}
  let cg_opt_false = @moon-gbnf.compile_json_schema(s_opt_false).unwrap()
  assert_true(cg_opt_false.matches("{}"))
  assert_true(cg_opt_false.matches("{\"b\":1}"))
  assert_false(cg_opt_false.matches("{\"a\":1}"))
  assert_false(cg_opt_false.matches("{\"x\":1}"))
  // Required property with unsatisfiable value schema still prunes that object branch
  let s_req_false =
    #|{
    #|  "allOf": [
    #|    {"type": "object"},
    #|    {
    #|      "anyOf": [
    #|        {"required": ["b"]},
    #|        {"properties": {"a": false}, "required": ["a"], "additionalProperties": false}
    #|      ]
    #|    }
    #|  ]
    #|}
  let cg_req_false = @moon-gbnf.compile_json_schema(s_req_false).unwrap()
  assert_false(cg_req_false.matches("{}"))
  assert_true(cg_req_false.matches("{\"b\":1}"))

  // Unsatisfiable `items: false` with `minItems == 0` preserves `[]` inside allOf+anyOf
  let s_arr_false =
    #|{
    #|  "allOf": [
    #|    {"type": "array"},
    #|    {"anyOf": [{"minItems": 1}, {"items": false}]}
    #|  ]
    #|}
  let cg_arr_false = @moon-gbnf.compile_json_schema(s_arr_false).unwrap()
  assert_true(cg_arr_false.matches("[]"))
  assert_true(cg_arr_false.matches("[1]"))

  // Unsatisfiable `additionalProperties` object schema preserves `{}` inside allOf+anyOf
  let s_ap_unsat =
    #|{
    #|  "allOf": [
    #|    {"type": "object"},
    #|    {"anyOf": [{"required": ["b"]}, {"additionalProperties": {"type": "integer", "minimum": 10, "maximum": 5}}]}
    #|  ]
    #|}
  let cg_ap_unsat = @moon-gbnf.compile_json_schema(s_ap_unsat).unwrap()
  assert_true(cg_ap_unsat.matches("{}"))
  assert_true(cg_ap_unsat.matches("{\"b\":1}"))
  assert_false(cg_ap_unsat.matches("{\"x\":1}"))

  // 4. P1-02: Backreference comparison loop charges steps budget and returns EvaluationLimit
  let aaa = StringBuilder()
  for i = 0; i < 4000; i = i + 1 {
    aaa.write_char('a')
  }
  assert_true(
    @moon-gbnf.ecma_regex_matches("^(a+)\\1b$", aaa.to_string()) is Err(_),
  )

  // 5. R4-03: Lazy repeated delimited group probes continuation incrementally without eager full-input scan
  let lazy_in = StringBuilder()
  lazy_in.write_string("a,a,")
  for i = 0; i < 10000; i = i + 1 {
    lazy_in.write_string("a,")
  }
  assert_eq(
    @moon-gbnf.ecma_regex_matches("^(?:[a-z]+,)+?a,", lazy_in.to_string()),
    Ok(true),
  )

  // 6. P1-03: Exponential acyclic $ref DAG hits Draft202012Error::EvaluationLimit (step budget)
  let defs_buf = StringBuilder()
  defs_buf.write_string("{\"$defs\":{\"d0\":{\"type\":\"integer\"}")
  for i = 1; i <= 17; i = i + 1 {
    defs_buf.write_string(
      ",\"d\{i}\":{\"allOf\":[{\"$ref\":\"#/$defs/d\{i - 1}\"},{\"$ref\":\"#/$defs/d\{i - 1}\"}]}",
    )
  }
  defs_buf.write_string("},\"$ref\":\"#/$defs/d17\"}")
  let dag_schema = defs_buf.to_string()
  let v_dag = @moon-gbnf.Draft202012Validator::new(dag_schema).unwrap()
  assert_true(
    v_dag.validate("1") is Err(@moon-gbnf.Draft202012Error::EvaluationLimit(_)),
  )
  let d_dag = @moon-gbnf.SchemaDecoder::new(dag_schema).unwrap()
  assert_true(d_dag.accept_str("1"))
  assert_false(d_dag.is_complete())
  assert_true(
    d_dag.validate_current()
    is Some(Err(@moon-gbnf.Draft202012Error::EvaluationLimit(_))),
  )
}

///|
test "adversarial R5: transactional $ref rollback, allOf/const/key depth+work bounds, type-scoped contradictions, regex class+alt budgets, iterative clone" {
  // 1. P0-01 / P0-R5-02: Failed $ref compilation rolls back cleanly (never leaves empty epsilon production)
  let ref_arr_unsat =
    #|{"$defs":{"x":false},"anyOf":[{"$ref":"#/$defs/x"},{"type":"array","items":{"$ref":"#/$defs/x"},"minItems":1}]}
  assert_true(@moon-gbnf.compile_json_schema(ref_arr_unsat) is Err(_))

  let ref_obj_opt =
    #|{"$defs":{"x":false},"type":"object","properties":{"a":{"$ref":"#/$defs/x"},"b":{"$ref":"#/$defs/x"}}}
  let cg_ref_opt = @moon-gbnf.compile_json_schema(ref_obj_opt).unwrap()
  assert_true(cg_ref_opt.matches("{}"))
  assert_false(cg_ref_opt.matches("{\"b\":}"))
  assert_false(cg_ref_opt.matches("{\"b\":1}"))

  let ref_obj_req =
    #|{"$defs":{"never":false},"type":"object","properties":{"a":{"$ref":"#/$defs/never"},"b":{"$ref":"#/$defs/never"}},"required":["b"]}
  assert_true(@moon-gbnf.compile_json_schema(ref_obj_req) is Err(_))

  let ref_any_unsat =
    #|{"$defs":{"never":false},"anyOf":[{"$ref":"#/$defs/never"},{"$ref":"#/$defs/never"}]}
  assert_true(@moon-gbnf.compile_json_schema(ref_any_unsat) is Err(_))

  let ref_any_valid =
    #|{"$defs":{"never":false},"anyOf":[{"$ref":"#/$defs/never"},{"type":"integer"}]}
  let gbnf_ref_valid = @moon-gbnf.json_schema_to_gbnf(ref_any_valid).unwrap()
  let parsed_ref_valid = @moon-gbnf.parse(gbnf_ref_valid).unwrap()
  assert_eq(parsed_ref_valid.validate().issues.length(), 0)
  let cg_ref_valid = @moon-gbnf.compile(gbnf_ref_valid).unwrap()
  assert_true(cg_ref_valid.matches("42"))
  assert_false(cg_ref_valid.matches(""))

  // 2. P0-02 / P0-R5-01: Deep allOf, deep const/enum, and long property keys return controlled UnsupportedSchema (no RangeError)
  let ao_open = StringBuilder()
  let ao_close = StringBuilder()
  for i = 0; i < 2000; i = i + 1 {
    ao_open.write_string("{\"allOf\":[")
    ao_close.write_string("]}")
  }
  assert_true(
    @moon-gbnf.compile_json_schema(
      "\{ao_open.to_string()}true\{ao_close.to_string()}",
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  let c_open = StringBuilder()
  let c_close = StringBuilder()
  for i = 0; i < 6000; i = i + 1 {
    c_open.write_char('[')
    c_close.write_char(']')
  }
  assert_true(
    @moon-gbnf.compile_json_schema(
      "{\"const\":\{c_open.to_string()}true\{c_close.to_string()}}",
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  let long_key = StringBuilder()
  for i = 0; i < 6000; i = i + 1 {
    long_key.write_char('a')
  }
  let long_key_schema = "{\"type\":\"object\",\"properties\":{\"" +
    long_key.to_string() +
    "\":false}}"
  assert_true(
    @moon-gbnf.compile_json_schema(long_key_schema)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 3. P1-01 / P1-R5-01: Type-scoped contradiction pruning respects Draft 2020-12 §7.6.1 keyword applicability
  let s_int_strlen =
    #|{"anyOf":[{"allOf":[{"type":"integer"},{"minLength":2,"maxLength":1}]},{"type":"null"}]}
  let cg_int_strlen = @moon-gbnf.compile_json_schema(s_int_strlen).unwrap()
  assert_true(cg_int_strlen.matches("1"))
  assert_true(cg_int_strlen.matches("null"))
  assert_false(cg_int_strlen.matches("\"a\""))

  let s_str_num =
    #|{"anyOf":[{"type":"boolean"},{"allOf":[{"type":"string"},{"minimum":10,"maximum":5}]}]}
  let cg_str_num = @moon-gbnf.compile_json_schema(s_str_num).unwrap()
  assert_true(cg_str_num.matches("\"hello\""))
  assert_true(cg_str_num.matches("true"))

  let s_int_arr =
    #|{"anyOf":[{"type":"boolean"},{"allOf":[{"type":"integer"},{"minItems":5,"maxItems":2}]}]}
  let cg_int_arr = @moon-gbnf.compile_json_schema(s_int_arr).unwrap()
  assert_true(cg_int_arr.matches("1"))

  let s_int_obj =
    #|{"anyOf":[{"type":"boolean"},{"allOf":[{"type":"integer"},{"required":["x"]},{"additionalProperties":false}]}]}
  let cg_int_obj = @moon-gbnf.compile_json_schema(s_int_obj).unwrap()
  assert_true(cg_int_obj.matches("1"))

  let s_untyped_allof_anyof =
    #|{"allOf":[{"anyOf":[{"type":"boolean"},{"minLength":5,"maxLength":2}]}]}
  let cg_untyped = @moon-gbnf.compile_json_schema(s_untyped_allof_anyof).unwrap()
  assert_true(cg_untyped.matches("1"))
  assert_true(cg_untyped.matches("true"))
  assert_false(cg_untyped.matches("\"abc\""))

  let s_multi_type =
    #|{"allOf":[{"type":["string","integer"]},{"minLength":5,"maxLength":2}]}
  let cg_multi = @moon-gbnf.compile_json_schema(s_multi_type).unwrap()
  assert_true(cg_multi.matches("1"))
  assert_false(cg_multi.matches("\"abc\""))

  // 4. P1-02: Normalized regex char classes & compile-time bounded unique-body alternation
  let b8000 = StringBuilder()
  let a8000 = StringBuilder()
  for i = 0; i < 8000; i = i + 1 {
    b8000.write_char('b')
    a8000.write_char('a')
  }
  assert_eq(
    @moon-gbnf.ecma_regex_matches(
      "^[^\{b8000.to_string()}]+$",
      a8000.to_string(),
    ),
    Ok(true),
  )
  let alt512 = StringBuilder()
  alt512.write_string("^(?:")
  for i = 0; i < 512; i = i + 1 {
    if i > 0 {
      alt512.write_char('|')
    }
    alt512.write_string("a\{i}")
  }
  alt512.write_string(")+$")
  assert_eq(
    @moon-gbnf.ecma_regex_matches(alt512.to_string(), "a0a511"),
    Ok(true),
  )

  // 5. P1-03: Layer 1 compilation step budget bounds exponential acyclic $ref DAG
  let defs_buf = StringBuilder()
  defs_buf.write_string("{\"$defs\":{\"d0\":{\"type\":\"integer\"}")
  for i = 1; i <= 17; i = i + 1 {
    defs_buf.write_string(
      ",\"d\{i}\":{\"allOf\":[{\"$ref\":\"#/$defs/d\{i - 1}\"},{\"$ref\":\"#/$defs/d\{i - 1}\"}]}",
    )
  }
  defs_buf.write_string("},\"$ref\":\"#/$defs/d17\"}")
  assert_true(
    @moon-gbnf.compile_json_schema(defs_buf.to_string())
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 6. P2-R5-01: IncJsonState iterative deep clone handles deeply nested arrays cleanly
  let deep_arr_open = StringBuilder()
  let deep_arr_close = StringBuilder()
  for i = 0; i < 300; i = i + 1 {
    deep_arr_open.write_char('[')
    deep_arr_close.write_char(']')
  }
  let deep_arr_json = "\{deep_arr_open.to_string()}1\{deep_arr_close.to_string()}"
  let inc_deep = @moon-gbnf.IncJsonState::new()
  assert_true(inc_deep.accept_str(deep_arr_json) is Ok(_))
  assert_true(inc_deep.clone().current_root_json() is Some(_))
}

///|
test "adversarial R6: reserved builtin rule collision, nested verify_merged_compiles, untyped Draft 2020-12 union, regex sort+EAlt, candidate DAG budget" {
  // 1. R6-P0-01: `$defs` named after built-in rule (`char`) never collides with `need_char()`
  let s_char_def =
    #|{"$defs":{"char":{"type":"object","additionalProperties":false}},"anyOf":[{"$ref":"#/$defs/char"},{"type":"string"}]}
  let cg_char_def = @moon-gbnf.compile_json_schema(s_char_def).unwrap()
  assert_true(cg_char_def.matches("{}"))
  assert_true(cg_char_def.matches("\"a\""))
  assert_false(cg_char_def.matches("1"))
  assert_false(cg_char_def.matches("x"))

  // Pruned branch with primitive (`string`/`char`) rolls back cleanly with zero UnreachableRule warnings
  let s_pruned_prim =
    #|{"anyOf":[{"type":"object","properties":{"s":{"type":"string"},"x":false},"required":["x"]},{"type":"integer"}]}
  let gbnf_pruned_prim = @moon-gbnf.json_schema_to_gbnf(s_pruned_prim).unwrap()
  assert_eq(
    @moon-gbnf.parse(gbnf_pruned_prim).unwrap().validate().issues.length(),
    0,
  )

  // 2. R6-P0-02: Nested verify_merged_compiles shares depth & step budgets (no JS RangeError)
  let vm_open = StringBuilder()
  let vm_close = StringBuilder()
  for i = 0; i < 300; i = i + 1 {
    vm_open.write_string(
      "{\"allOf\":[{\"type\":\"array\",\"const\":[],\"items\":",
    )
    vm_close.write_string("}]}")
  }
  assert_true(
    @moon-gbnf.compile_json_schema(
      "\{vm_open.to_string()}true\{vm_close.to_string()}",
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 3. R6-P1-01: Satisfiable untyped constraints preserve all other 5 JSON primitive types (§7.6.1)
  let s_untyped_str =
    #|{"allOf":[{"anyOf":[{"minLength":1,"maxLength":1},{"type":"null"}]}]}
  let cg_untyped_str = @moon-gbnf.compile_json_schema(s_untyped_str).unwrap()
  assert_true(cg_untyped_str.matches("1"))
  assert_true(cg_untyped_str.matches("\"a\""))
  assert_true(cg_untyped_str.matches("null"))
  assert_false(cg_untyped_str.matches("\"ab\""))

  let s_untyped_arr = "{\"minItems\":1}"
  let cg_untyped_arr = @moon-gbnf.compile_json_schema(s_untyped_arr).unwrap()
  assert_true(cg_untyped_arr.matches("1"))
  assert_true(cg_untyped_arr.matches("[1]"))
  assert_false(cg_untyped_arr.matches("[]"))

  // 4. R6-P1-02 / P1-R6-02: O(N log N) descending char class & O(1) EAlt single-atom check
  let desc_cls = StringBuilder()
  desc_cls.write_string("^[^")
  for i = 0; i < 4000; i = i + 1 {
    desc_cls.write_char(Int32::unsafe_to_char(0x1000 + 4000 - i))
  }
  desc_cls.write_string("]+$")
  assert_eq(@moon-gbnf.ecma_regex_matches(desc_cls.to_string(), "a"), Ok(true))

  let alt_sa = StringBuilder()
  alt_sa.write_string("^(?:a")
  for i = 0; i < 2048; i = i + 1 {
    alt_sa.write_string("|b")
  }
  alt_sa.write_string(")+$")
  let a2000 = StringBuilder()
  for i = 0; i < 2000; i = i + 1 {
    a2000.write_char('a')
  }
  assert_eq(
    @moon-gbnf.ecma_regex_matches(alt_sa.to_string(), a2000.to_string()),
    Ok(true),
  )

  // 5. R6-P1-03 / P1-R6-01: Candidate validation shares Layer 1 compilation step budget on const+anyOf DAG
  let defs_buf = StringBuilder()
  defs_buf.write_string("{\"$defs\":{\"d0\":{\"type\":\"integer\"}")
  for i = 1; i <= 17; i = i + 1 {
    defs_buf.write_string(
      ",\"d\{i}\":{\"allOf\":[{\"$ref\":\"#/$defs/d\{i - 1}\"},{\"$ref\":\"#/$defs/d\{i - 1}\"}]}",
    )
  }
  defs_buf.write_string("},\"const\":1,\"anyOf\":[{\"$ref\":\"#/$defs/d17\"}]}")
  assert_true(
    @moon-gbnf.compile_json_schema(defs_buf.to_string())
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
}

///|
test "adversarial R7: flat 12000-char regex, oneOf type-mask & sweep-line budgets, O(1) incremental Layer 2 undo, maxItems:0 & shared depth" {
  // 1. R7-P0-01: Flat 12,000-char regex compiles without JS RangeError
  let a12000 = StringBuilder()
  for i = 0; i < 12000; i = i + 1 {
    a12000.write_char('a')
  }
  let pat_schema = "{\"type\":\"string\",\"pattern\":\"^\{a12000.to_string()}$\"}"
  let cg_flat = @moon-gbnf.compile_json_schema(pat_schema).unwrap()
  assert_true(cg_flat.matches("\"\{a12000.to_string()}\""))
  assert_false(cg_flat.matches("\"a\""))

  // 2. R7-P1-01A / P1-R7-01: oneOf fanout DAG hits shared compilation step budget cleanly
  let fan_defs = StringBuilder()
  fan_defs.write_string("{\"$defs\":{\"d0\":{\"type\":\"integer\"}")
  for i = 1; i <= 9; i = i + 1 {
    let r = "{\"$ref\":\"#/$defs/d\{i - 1}\"}"
    fan_defs.write_string(
      ",\"d\{i}\":{\"allOf\":[\{r},\{r},\{r},\{r},\{r},\{r}]}",
    )
  }
  fan_defs.write_string(
    "},\"oneOf\":[{\"$ref\":\"#/$defs/d9\"},{\"type\":\"string\"}]}",
  )
  match @moon-gbnf.compile_json_schema(fan_defs.to_string()) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("step budget"))
    _ => fail("expected step budget error on oneOf fanout DAG")
  }

  // 3. R7-P1-01B: Descending integer oneOf branches solved in O(M log M) sweep-line & work-budgeted
  let iv_512 = StringBuilder()
  iv_512.write_string("{\"oneOf\":[")
  for i = 0; i < 512; i = i + 1 {
    if i > 0 {
      iv_512.write_char(',')
    }
    iv_512.write_string("{\"type\":\"integer\",\"minimum\":\{512 - i}}")
  }
  iv_512.write_string("]}")
  let cg_iv = @moon-gbnf.compile_json_schema(iv_512.to_string()).unwrap()
  assert_true(cg_iv.matches("1"))
  assert_false(cg_iv.matches("2"))
  assert_false(cg_iv.matches("0"))

  let iv_2048 = StringBuilder()
  iv_2048.write_string("{\"oneOf\":[")
  for i = 0; i < 2048; i = i + 1 {
    if i > 0 {
      iv_2048.write_char(',')
    }
    iv_2048.write_string("{\"type\":\"integer\",\"minimum\":\{2048 - i}}")
  }
  iv_2048.write_string("]}")
  match @moon-gbnf.compile_json_schema(iv_2048.to_string()) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("step budget"))
    _ => fail("expected step budget bound on 2048-branch oneOf")
  }

  // 4. R7-P2-01: oneOf budget exhaustion reports step budget (not misleading overlap)
  let many_oneof = StringBuilder()
  many_oneof.write_string("{\"oneOf\":[{\"type\":\"string\"}")
  for i = 0; i < 146; i = i + 1 {
    many_oneof.write_string(",{\"const\":\{i}}")
  }
  many_oneof.write_string("]}")
  match @moon-gbnf.compile_json_schema(many_oneof.to_string()) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("step budget"))
    _ => fail("expected step budget diagnostic on 147-branch oneOf")
  }

  // 5. R7-P1-02: O(1) incremental Layer 2 undo trail handles large char-by-char arrays & objects linearly
  let dec_arr = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"array\",\"items\":true}",
    force_layer2=true,
  ).unwrap()
  assert_true(dec_arr.accept_char('['))
  for i = 0; i < 4000; i = i + 1 {
    if i > 0 {
      assert_true(dec_arr.accept_char(','))
    }
    assert_true(dec_arr.accept_char('0'))
  }
  assert_false(dec_arr.accept_char('x'))
  assert_true(dec_arr.accept_char(']'))
  assert_true(dec_arr.is_complete())

  let dec_obj = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"object\",\"maxProperties\":5000}",
    force_layer2=true,
  ).unwrap()
  assert_true(dec_obj.accept_char('{'))
  for i = 0; i < 2000; i = i + 1 {
    if i > 0 {
      assert_true(dec_obj.accept_char(','))
    }
    assert_true(dec_obj.accept_str("\"k\{i}\":1"))
  }
  assert_false(dec_obj.accept_str(",\"k0\":2"))
  assert_true(dec_obj.accept_char('}'))
  assert_true(dec_obj.is_complete())

  // 6. R7-P2-02: maxItems:0 produces zero unreachable item/value rules
  let g_max0 = @moon-gbnf.json_schema_to_gbnf(
    "{\"type\":\"array\",\"items\":{\"type\":\"string\"},\"maxItems\":0}",
  ).unwrap()
  assert_eq(@moon-gbnf.parse(g_max0).unwrap().validate().issues.length(), 0)

  // 7. R7-P2-03: Candidate validation enforces the shared depth-64 limit
  let d100_open = StringBuilder()
  let d100_close = StringBuilder()
  for i = 0; i < 100; i = i + 1 {
    d100_open.write_string("{\"allOf\":[")
    d100_close.write_string("]}")
  }
  let s_cand100 = "{\"const\":1,\"anyOf\":[\{d100_open.to_string()}true\{d100_close.to_string()}]}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_cand100)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
}

///|
test "adversarial R8: iterative regex RAlt/budget, O(N) finite oneOf/enum, O(1) Layer 2 dependentRequired/string/maxContains/uniqueItems, oneOf depth & maxItems:0 diagnostics" {
  // 1. R8-P0-01: 12,000 optional end-anchored groups compile cleanly without JS RangeError
  let rep_opt = StringBuilder()
  rep_opt.write_string("^b")
  for _i = 0; _i < 12000; _i = _i + 1 {
    rep_opt.write_string("(?:a$)?")
  }
  rep_opt.write_char('$')
  let s_opt = "{\"type\":\"string\",\"pattern\":\"\{rep_opt.to_string()}\"}"
  let cg_opt = @moon-gbnf.compile_json_schema(s_opt).unwrap()
  assert_true(cg_opt.matches("\"b\""))
  assert_true(cg_opt.matches("\"ba\""))
  assert_false(cg_opt.matches("\"baa\""))
  assert_false(cg_opt.matches("\"a\""))

  // 1b. R8-P0-01 distinct & growing-prefix anchored alternations hit controlled regex budget (no stack overflow)
  let rep_dag = StringBuilder()
  rep_dag.write_string("^")
  for _i = 0; _i < 12000; _i = _i + 1 {
    rep_dag.write_string("(?:x|a$)")
  }
  rep_dag.write_char('$')
  match
    @moon-gbnf.compile_json_schema(
      "{\"type\":\"string\",\"pattern\":\"\{rep_dag.to_string()}\"}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("budget") || msg.contains("limit"))
    _ => fail("expected controlled regex complexity budget error")
  }

  // 2. R8-P1-01: 2,048-value enum inside oneOf & with type sibling compiles in O(N)
  let enum_buf = StringBuilder()
  enum_buf.write_string("[")
  for i = 0; i < 2048; i = i + 1 {
    if i > 0 {
      enum_buf.write_char(',')
    }
    enum_buf.write_string("\{i}")
  }
  enum_buf.write_string("]")
  let s_oneof_enum = "{\"oneOf\":[{\"enum\":\{enum_buf.to_string()}},{\"type\":\"string\"}]}"
  let cg_oe = @moon-gbnf.compile_json_schema(s_oneof_enum).unwrap()
  assert_true(cg_oe.matches("0"))
  assert_true(cg_oe.matches("2047"))
  assert_true(cg_oe.matches("\"hi\""))
  assert_false(cg_oe.matches("2048"))

  let s_enum_typed = "{\"type\":\"integer\",\"enum\":\{enum_buf.to_string()}}"
  let cg_et = @moon-gbnf.compile_json_schema(s_enum_typed).unwrap()
  assert_true(cg_et.matches("1024"))
  assert_false(cg_et.matches("2048"))

  // 3. R8-P1-02A: Large object with dependentRequired + maxProperties runs linearly without schema.stringify or seen_set rebuild
  let dep_schema = StringBuilder()
  dep_schema.write_string(
    "{\"type\":\"object\",\"maxProperties\":2000,\"dependentRequired\":{",
  )
  let dep_doc = StringBuilder()
  dep_doc.write_char('{')
  for i = 0; i < 2000; i = i + 1 {
    if i > 0 {
      dep_schema.write_char(',')
      dep_doc.write_char(',')
    }
    dep_schema.write_string("\"k\{i}\":[\"k0\"]")
    dep_doc.write_string("\"k\{i}\":0")
  }
  dep_schema.write_string("}}")
  dep_doc.write_char('}')
  let dec_dep = @moon-gbnf.SchemaDecoder::new(
    dep_schema.to_string(),
    force_layer2=true,
  ).unwrap()
  assert_true(dec_dep.accept_str(dep_doc.to_string()))
  assert_true(dec_dep.is_complete())

  // Verify dependentRequired + maxProperties pruning & rollback still enforce violation
  let dec_dep_fail = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"object\",\"maxProperties\":2,\"dependentRequired\":{\"b\":[\"c\",\"d\"]}}",
    force_layer2=true,
  ).unwrap()
  assert_true(dec_dep_fail.accept_str("{\"a\":1,"))
  assert_false(dec_dep_fail.accept_str("\"b\""))
  assert_true(dec_dep_fail.accept_str("\"x\":2}"))
  assert_true(dec_dep_fail.is_complete())

  // 4. R8-P1-02B: Open string codepoint length tracked in O(1) (incl. UTF-16 surrogate pairs)
  let dec_str = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"string\",\"maxLength\":5000}",
    force_layer2=true,
  ).unwrap()
  assert_true(dec_str.accept_char('"'))
  for _i = 0; _i < 4999; _i = _i + 1 {
    assert_true(dec_str.accept_char('a'))
  }
  // Surrogate pair \uD83D\uDE00 counts atomically as 1 codepoint (bringing total to 5000)
  assert_true(dec_str.accept_str("\\uD83D\\uDE00"))
  // One more character exceeds maxLength=5000 and rolls back cleanly
  assert_false(dec_str.accept_char('b'))
  assert_true(dec_str.accept_char('"'))
  assert_true(dec_str.is_complete())

  // 5. R8-P1-02C: Incremental maxContains count + rollback + nested single-char `]` closure
  let dec_mc = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"array\",\"contains\":true,\"maxContains\":2000}",
    force_layer2=true,
  ).unwrap()
  assert_true(dec_mc.accept_char('['))
  for i = 0; i < 2000; i = i + 1 {
    if i > 0 {
      assert_true(dec_mc.accept_char(','))
    }
    assert_true(dec_mc.accept_char('0'))
  }
  assert_false(dec_mc.accept_str(",0,"))
  assert_false(dec_mc.accept_str(",0]"))
  assert_true(dec_mc.accept_char(']'))
  assert_true(dec_mc.is_complete())

  // Nested array `[[1,1]]` where `]` closes number + inner array simultaneously
  let dec_mc_nested = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"array\",\"items\":{\"type\":\"array\",\"contains\":{\"const\":1},\"maxContains\":1}}",
    force_layer2=true,
  ).unwrap()
  assert_true(dec_mc_nested.accept_str("[[1,"))
  assert_false(dec_mc_nested.accept_str("1]"))
  assert_true(dec_mc_nested.accept_str("2]]"))
  assert_true(dec_mc_nested.is_complete())

  // 6. Proactive O(N) uniqueItems + exact decimal equality & rollback
  let dec_uniq = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"array\",\"uniqueItems\":true}",
    force_layer2=true,
  ).unwrap()
  assert_true(dec_uniq.accept_char('['))
  for i = 0; i < 2000; i = i + 1 {
    if i > 0 {
      assert_true(dec_uniq.accept_char(','))
    }
    assert_true(dec_uniq.accept_str("\{i}"))
  }
  assert_false(dec_uniq.accept_str(",1.0,"))
  assert_false(dec_uniq.accept_str(",1.0]"))
  assert_true(dec_uniq.accept_str(",2000]"))
  assert_true(dec_uniq.is_complete())

  // 7. R8-P2-01: Nested oneOf candidate validation propagates enclosing depth-64 limit
  let a45_open = StringBuilder()
  let a45_close = StringBuilder()
  for _i = 0; _i < 45; _i = _i + 1 {
    a45_open.write_string("{\"allOf\":[")
    a45_close.write_string("]}")
  }
  let arr30_open = StringBuilder()
  let arr30_close = StringBuilder()
  for _i = 0; _i < 30; _i = _i + 1 {
    arr30_open.write_string("{\"type\":\"array\",\"items\":")
    arr30_close.write_char('}')
  }
  let s_oneof_depth = "\{arr30_open.to_string()}{\"oneOf\":[{\"const\":1,\"allOf\":[\{a45_open.to_string()}true\{a45_close.to_string()}]},{\"const\":2}]}\{arr30_close.to_string()}"
  match @moon-gbnf.compile_json_schema(s_oneof_depth) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("nesting depth (64)"))
    _ => fail("expected depth-64 error inside nested oneOf candidate")
  }

  // 8. R8-P2-02: maxItems:0 preserves malformed items / unresolved $ref diagnostics while emitting 0 unreachable rules
  assert_true(
    @moon-gbnf.compile_json_schema(
      "{\"type\":\"array\",\"items\":42,\"maxItems\":0}",
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  assert_true(
    @moon-gbnf.compile_json_schema(
      "{\"type\":\"array\",\"items\":{\"$ref\":\"#/$defs/missing\"},\"maxItems\":0}",
    )
    is Err(@moon-gbnf.SchemaError::InvalidRef(_)),
  )
  let g_max0_false = @moon-gbnf.json_schema_to_gbnf(
    "{\"type\":\"array\",\"items\":false,\"maxItems\":0}",
  ).unwrap()
  assert_eq(
    @moon-gbnf.parse(g_max0_false).unwrap().validate().issues.length(),
    0,
  )
  let g_max0_self = @moon-gbnf.json_schema_to_gbnf(
    "{\"type\":\"array\",\"items\":{\"$ref\":\"#\"},\"maxItems\":0}",
  ).unwrap()
  assert_eq(
    @moon-gbnf.parse(g_max0_self).unwrap().validate().issues.length(),
    0,
  )
}

///|
test "adversarial R9: dynamicAnchor uniqueItems closure, 4096-enum stack guard, 4097 non-BMP escapes, cached enum pattern, O(1) contains+enum & prune cap, P2 depth/allOf/noop" {
  // 1. R9-P1-01: Dynamic-anchor nested uniqueItems rejects closing `]` on duplicate prefix `[[1,1`
  let dyn_uniq_schema = "{\"$dynamicAnchor\":\"node\",\"type\":\"array\",\"maxItems\":1,\"items\":{\"type\":\"array\",\"uniqueItems\":true}}"
  let dec_dyn = @moon-gbnf.SchemaDecoder::new(
    dyn_uniq_schema,
    force_layer2=true,
  ).unwrap()
  assert_true(dec_dyn.accept_str("[[1,1"))
  let vocab = ["<eos>", "]", " ", ",", "0]]", "]]"]
  assert_eq(dec_dyn.allowed_token_ids(vocab, eos_token_id=0), [4])
  assert_false(dec_dyn.accept_char(']'))
  assert_true(dec_dyn.accept_str("0]]"))
  assert_true(dec_dyn.is_complete())

  // 2. R9-P1-02: 4,096-value enum rejects unusable 0-stack Layer 1 grammar & falls back cleanly to Layer 2
  let e4096 = StringBuilder()
  e4096.write_string("{\"enum\":[")
  for i = 0; i < 4096; i = i + 1 {
    if i > 0 {
      e4096.write_char(',')
    }
    e4096.write_string("\{i}")
  }
  e4096.write_string("]}")
  let s4096 = e4096.to_string()
  match @moon-gbnf.compile_json_schema(s4096) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(
        msg.contains("branch limit") || msg.contains("active-stack limit"),
      )
    _ => fail("expected branch/active-stack limit error on 4096-value enum")
  }
  let dec_4096 = @moon-gbnf.SchemaDecoder::new(s4096, canonical_layer1=true).unwrap()
  assert_eq(dec_4096.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_4096.accept_str("0"))
  assert_true(dec_4096.is_complete())

  // 3. R9-P1-03: 4,097 disjoint non-BMP codepoints accept both raw and JSON-escaped surrogate pairs
  let pat_nbmp = StringBuilder()
  pat_nbmp.write_string("^[")
  for i = 0; i < 4097; i = i + 1 {
    match (0x10000 + 2 * i).to_char() {
      Some(c) => pat_nbmp.write_char(c)
      None => ()
    }
  }
  pat_nbmp.write_string("]$")
  let cg_nbmp = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"\{pat_nbmp.to_string()}\"}",
  ).unwrap()
  assert_true(cg_nbmp.matches("\"\{(0x10000).unsafe_to_char()}\""))
  assert_true(cg_nbmp.matches("\"\\uD800\\uDC00\""))
  assert_false(cg_nbmp.matches("\"\\uD800\\uDC01\""))

  // 4. R9-P1-04: Enum with sibling pattern caches compiled regex and accounts for work once
  let e_pat = StringBuilder()
  e_pat.write_string("{\"type\":\"string\",\"enum\":[")
  for i = 0; i < 512; i = i + 1 {
    if i > 0 {
      e_pat.write_char(',')
    }
    e_pat.write_string("\"x\{i}\"")
  }
  e_pat.write_string("],\"pattern\":\"^x|^")
  for _i = 0; _i < 512; _i = _i + 1 {
    e_pat.write_char('a')
  }
  e_pat.write_string("$\"}")
  let cg_epat = @moon-gbnf.compile_json_schema(e_pat.to_string()).unwrap()
  assert_true(cg_epat.matches("\"x0\""))
  assert_true(cg_epat.matches("\"x511\""))
  assert_false(cg_epat.matches("\"x512\""))

  // 5. R9-P1-05: 1,024-value enum inside contains runs O(1) via validator enum_cache
  let c_enum = StringBuilder()
  c_enum.write_string("{\"type\":\"array\",\"contains\":{\"enum\":[")
  let c_doc = StringBuilder()
  c_doc.write_char('[')
  for i = 0; i < 1024; i = i + 1 {
    if i > 0 {
      c_enum.write_char(',')
      c_doc.write_char(',')
    }
    c_enum.write_string("\{i}")
    c_doc.write_string("\{i + 1024}")
  }
  c_enum.write_string("]},\"minContains\":0,\"maxContains\":1024}")
  c_doc.write_char(']')
  let dec_ce = @moon-gbnf.SchemaDecoder::new(
    c_enum.to_string(),
    force_layer2=true,
  ).unwrap()
  assert_true(dec_ce.accept_str(c_doc.to_string()))
  assert_true(dec_ce.is_complete())

  // 6. R9-P2-01: 127 empty schemas in allOf do not crowd out downstream maxLength:1 pruning
  let noop_s = StringBuilder()
  noop_s.write_string("{\"allOf\":[")
  for _i = 0; _i < 127; _i = _i + 1 {
    noop_s.write_string("{},")
  }
  noop_s.write_string("{\"maxLength\":1}]}")
  let dec_noop = @moon-gbnf.SchemaDecoder::new(
    noop_s.to_string(),
    force_layer2=true,
  ).unwrap()
  assert_true(dec_noop.accept_str("\"a"))
  assert_false(dec_noop.can_accept_codepoint('b'.to_int()))
  assert_true(dec_noop.accept_char('"'))
  assert_true(dec_noop.is_complete())

  // 7. R9-P2-02: 30 enclosing arrays + 45 local $ref hops inside integer oneOf hit depth-64 limit
  let ref_defs = StringBuilder()
  ref_defs.write_string(
    "{\"r0\":{\"type\":\"integer\",\"minimum\":0,\"maximum\":10}",
  )
  for i = 1; i <= 45; i = i + 1 {
    ref_defs.write_string(",\"r\{i}\":{\"$ref\":\"#/$defs/r\{i - 1}\"}")
  }
  ref_defs.write_char('}')
  let a30_open = StringBuilder()
  let a30_close = StringBuilder()
  for _i = 0; _i < 29; _i = _i + 1 {
    a30_open.write_string("{\"type\":\"array\",\"items\":")
    a30_close.write_char('}')
  }
  let s_int_depth = "{\"$defs\":\{ref_defs.to_string()},\"type\":\"array\",\"items\":\{a30_open.to_string()}{\"oneOf\":[{\"$ref\":\"#/$defs/r45\"},{\"type\":\"integer\",\"minimum\":20,\"maximum\":30}]}\{a30_close.to_string()}}"
  match @moon-gbnf.compile_json_schema(s_int_depth) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("nesting depth (64)"))
    _ => fail("expected depth-64 error on nested integer oneOf $ref chain")
  }

  // 8. R9-P2-03: Compound malformed items under maxItems:0 reject regardless of allOf order
  assert_true(
    @moon-gbnf.compile_json_schema(
      "{\"type\":\"array\",\"maxItems\":0,\"items\":{\"allOf\":[false,42]}}",
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  assert_true(
    @moon-gbnf.compile_json_schema(
      "{\"type\":\"array\",\"maxItems\":0,\"items\":{\"allOf\":[false,{\"$ref\":\"#/$defs/missing\"}]}}",
    )
    is Err(@moon-gbnf.SchemaError::InvalidRef(_)),
  )
}

///|
test "adversarial R10: checked pattern matching (no oneOf inversion), propertyNames enum_cache slot isolation, non-saturated RootClosed enum_cache, nested wide enum/anyOf guard & allOf shape check" {
  // 1. R10-P0-01 (Codex): Candidate pattern matching hitting active-stack limit MUST fail closed (never invert oneOf!)
  let rx_parts = StringBuilder()
  rx_parts.write_string("^(?:(?:")
  for i = 0; i < 100; i = i + 1 {
    if i > 0 {
      rx_parts.write_char('|')
    }
    rx_parts.write_string("a\{i}")
  }
  rx_parts.write_string(")?){21}$")
  let s_oneof_inv = "{\"oneOf\":[{\"const\":\"a0\"},{\"enum\":[\"a0\",\"a1\"],\"pattern\":\"\{rx_parts.to_string()}\"}]}"
  match @moon-gbnf.compile_json_schema(s_oneof_inv) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("active-stack limit"))
    _ =>
      fail("expected active-stack limit fail-closed on ambiguous oneOf pattern")
  }
  let dec_inv = @moon-gbnf.SchemaDecoder::new(
    s_oneof_inv,
    canonical_layer1=true,
  ).unwrap()
  assert_eq(dec_inv.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_false(dec_inv.matches("\"a0\""))
  assert_true(dec_inv.matches("\"a1\""))
  assert_false(dec_inv.matches("\"b\""))

  // 2. R10-P1-01 (Gemini + Codex): propertyNames enum_cache isolated per allOf slot
  let a16 = StringBuilder()
  let b16 = StringBuilder()
  for i = 0; i < 16; i = i + 1 {
    if i > 0 {
      a16.write_char(',')
      b16.write_char(',')
    }
    a16.write_string("\"a\{i}\"")
    b16.write_string("\"b\{i}\"")
  }
  let s_pnames = "{\"allOf\":[{\"propertyNames\":{\"anyOf\":[{\"enum\":[\{a16.to_string()}]},{\"type\":\"string\"}]}},{\"propertyNames\":{\"anyOf\":[{\"enum\":[\{b16.to_string()}]},{\"const\":\"z\"}]}}]}"
  let dec_pn = @moon-gbnf.SchemaDecoder::new(s_pnames, force_layer2=true).unwrap()
  assert_true(dec_pn.accept_str("{\"b0\":1}"))
  assert_true(dec_pn.is_complete())
  let s_pnames_disj = "{\"allOf\":[{\"propertyNames\":{\"enum\":[\{a16.to_string()}]}},{\"propertyNames\":{\"enum\":[\{b16.to_string()}]}}]}"
  let dec_pn2 = @moon-gbnf.SchemaDecoder::new(s_pnames_disj, force_layer2=true).unwrap()
  assert_false(dec_pn2.accept_str("{\"a0\":"))

  // 3. R10-P1-02 (Gemini + Codex): Per-element items/additionalProperties checks must not saturate RootClosed enum_cache
  let e400 = StringBuilder()
  e400.write_string("[")
  for i = 0; i < 400; i = i + 1 {
    if i > 0 {
      e400.write_char(',')
    }
    e400.write_string("\{i}")
  }
  e400.write_char(']')
  let s_arr_e400 = "{\"type\":\"array\",\"items\":{\"enum\":\{e400.to_string()}}}"
  let doc_z130 = StringBuilder()
  doc_z130.write_char('[')
  for i = 0; i < 130; i = i + 1 {
    if i > 0 {
      doc_z130.write_char(',')
    }
    doc_z130.write_char('0')
  }
  doc_z130.write_char(']')
  let dec_e400 = @moon-gbnf.SchemaDecoder::new(s_arr_e400, force_layer2=true).unwrap()
  assert_true(dec_e400.accept_str(doc_z130.to_string()))
  assert_true(dec_e400.is_complete())

  let s_obj_e400 = "{\"type\":\"object\",\"additionalProperties\":{\"enum\":\{e400.to_string()}}}"
  let doc_o200 = StringBuilder()
  doc_o200.write_char('{')
  for i = 0; i < 200; i = i + 1 {
    if i > 0 {
      doc_o200.write_char(',')
    }
    doc_o200.write_string("\"k\{i}\":\{i}")
  }
  doc_o200.write_char('}')
  let dec_oe400 = @moon-gbnf.SchemaDecoder::new(s_obj_e400, force_layer2=true).unwrap()
  assert_true(dec_oe400.accept_str(doc_o200.to_string()))
  assert_true(dec_oe400.is_complete())

  // 4. R10-P1-03 (Gemini): Nested >=4095 enum/anyOf inside array/object rejects Layer 1 cleanly & falls back to Layer 2
  let e4095 = StringBuilder()
  e4095.write_string("[")
  for i = 0; i < 4095; i = i + 1 {
    if i > 0 {
      e4095.write_char(',')
    }
    e4095.write_string("\{i}")
  }
  e4095.write_char(']')
  let s_nested_arr = "{\"type\":\"array\",\"items\":{\"enum\":\{e4095.to_string()}}}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_nested_arr)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let dec_narr = @moon-gbnf.SchemaDecoder::new(
    s_nested_arr,
    canonical_layer1=true,
  ).unwrap()
  assert_eq(dec_narr.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_narr.matches("[]"))
  assert_true(dec_narr.matches("[0]"))
  assert_true(dec_narr.matches("[4094]"))

  // Nested anyOf combining two 2,048-value enums (4,096 total stacks in child rule) caught by has_unexpandable_rule
  let e_lo = StringBuilder()
  let e_hi = StringBuilder()
  e_lo.write_char('[')
  e_hi.write_char('[')
  for i = 0; i < 2048; i = i + 1 {
    if i > 0 {
      e_lo.write_char(',')
      e_hi.write_char(',')
    }
    e_lo.write_string("\{i}")
    e_hi.write_string("\{i + 2048}")
  }
  e_lo.write_char(']')
  e_hi.write_char(']')
  let s_nested_any = "{\"type\":\"array\",\"items\":{\"anyOf\":[{\"enum\":\{e_lo.to_string()}},{\"enum\":\{e_hi.to_string()}}]}}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_nested_any)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let dec_nany = @moon-gbnf.SchemaDecoder::new(
    s_nested_any,
    canonical_layer1=true,
  ).unwrap()
  assert_eq(dec_nany.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_nany.matches("[0,4095]"))

  // 5. R10-P2-01 (Gemini): Malformed keyword value alongside `false` inside allOf under maxItems:0 rejects
  assert_true(
    @moon-gbnf.compile_json_schema(
      "{\"type\":\"array\",\"maxItems\":0,\"items\":{\"allOf\":[false,{\"type\":123}]}}",
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  assert_true(
    @moon-gbnf.compile_json_schema(
      "{\"type\":\"array\",\"maxItems\":0,\"items\":{\"allOf\":[{\"type\":123},false]}}",
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
}

///|
test "adversarial R11: immutable canonical enum_cache isolation, deterministic cache/masking, nested containers, composed stack peak, O(N) BMP trie, strict pruning+regex budget, compound maxItems:0" {
  // 1. R11-P0-01 (Codex & Gemini): Nested enum under `not`/`anyOf`/`properties`/`items` must NEVER collide with root or sibling pointers
  let s_not_collision =
    #|{"type":"object","properties":{"x":{"not":{"enum":[1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16]}}},"not":{"enum":[{"x":0},0,1,2,3,4,5,6,7,8,9,10,11,12,13,14]}}
  let v_not = @moon-gbnf.Draft202012Validator::new(s_not_collision).unwrap()
  assert_false(v_not.is_valid("{\"x\":0}"))
  let dec_not_def = @moon-gbnf.SchemaDecoder::new(s_not_collision).unwrap()
  assert_false(dec_not_def.accept_str("{\"x\":0}"))
  assert_false(dec_not_def.is_complete())
  let dec_not_l2 = @moon-gbnf.SchemaDecoder::new(
    s_not_collision,
    force_layer2=true,
  ).unwrap()
  assert_false(dec_not_l2.accept_str("{\"x\":0}"))
  assert_false(dec_not_l2.is_complete())

  // Speculative rollback & clone isolation: rejected probes/clones/vocab-order must never permit forbidden `{}`
  let s_not_empty =
    #|{"type":"object","properties":{"x":{"not":{"enum":[1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16]}}},"not":{"enum":[{},0,1,2,3,4,5,6,7,8,9,10,11,12,13,14]}}
  let dec_va = @moon-gbnf.SchemaDecoder::new(s_not_empty).unwrap()
  let dec_vb = @moon-gbnf.SchemaDecoder::new(s_not_empty).unwrap()
  assert_eq(
    dec_va.allowed_token_ids(["<eos>", "{\"x\":1}", "{}"], eos_token_id=0),
    [],
  )
  assert_eq(
    dec_vb.allowed_token_ids(["<eos>", "{}", "{\"x\":1}"], eos_token_id=0),
    [],
  )
  assert_false(dec_va.can_accept_str("{\"x\":1}"))
  let dec_va_clone = dec_va.clone()
  assert_false(dec_va_clone.accept_str("{\"x\":1}"))
  assert_false(dec_va.matches("{}"))
  dec_va.reset()
  assert_false(dec_va.accept_str("{}"))

  // Gemini R11-P0-01 cases 1-4 (anyOf, nested object properties, sibling properties/items)
  let s_gem1 =
    #|{"properties":{"x":{"anyOf":[{"enum":[{"x":0},0,1,2,3,4,5,6,7,8,9,10,11,12,13,14]}]}},"anyOf":[{"enum":["s0","s1","s2","s3","s4","s5","s6","s7","s8","s9","s10","s11","s12","s13","s14","s15"]}]}
  let dec_gem1 = @moon-gbnf.SchemaDecoder::new(s_gem1).unwrap()
  assert_false(dec_gem1.matches("{\"x\":0}"))

  let s_gem3 =
    #|{"type":"object","properties":{"sub":{"type":"object","properties":{"x":{"enum":["a0","a1","a2","a3","a4","a5","a6","a7","a8","a9","a10","a11","a12","a13","a14","a15"]}}},"x":{"enum":["b0","b1","b2","b3","b4","b5","b6","b7","b8","b9","b10","b11","b12","b13","b14","b15"]}}}
  let dec_gem3 = @moon-gbnf.SchemaDecoder::new(s_gem3).unwrap()
  assert_true(dec_gem3.matches("{\"sub\":{\"x\":\"a0\"},\"x\":\"b0\"}"))

  let s_sib_items =
    #|{"type":"object","properties":{"a":{"type":"array","items":{"enum":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15]}},"b":{"type":"array","items":{"enum":[16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31]}}}}
  let dec_sib = @moon-gbnf.SchemaDecoder::new(s_sib_items).unwrap()
  assert_true(dec_sib.matches("{\"a\":[0],\"b\":[16]}"))

  // 2. R11-P1-01 (Codex): Pre-indexed immutable enum_cache -> deterministic across calls & byte-identical vocab tokens
  let e400 = StringBuilder()
  e400.write_char('[')
  for i = 0; i < 400; i = i + 1 {
    if i > 0 {
      e400.write_char(',')
    }
    e400.write_string("\{i}")
  }
  e400.write_char(']')
  let e400_str = e400.to_string()
  let pi125 = StringBuilder()
  pi125.write_string("{\"type\":\"array\",\"prefixItems\":[")
  let zeros125 = StringBuilder()
  zeros125.write_char('[')
  for i = 0; i < 125; i = i + 1 {
    if i > 0 {
      pi125.write_char(',')
      zeros125.write_char(',')
    }
    pi125.write_string("{\"enum\":\{e400_str}}")
    zeros125.write_char('0')
  }
  pi125.write_string("]}")
  zeros125.write_char(']')
  let s_pi125 = pi125.to_string()
  let doc_z125 = zeros125.to_string()
  let v_pi125 = @moon-gbnf.Draft202012Validator::new(s_pi125).unwrap()
  assert_true(v_pi125.validate(doc_z125).unwrap().valid)
  assert_true(v_pi125.validate(doc_z125).unwrap().valid)
  let dec_pi125 = @moon-gbnf.SchemaDecoder::new(s_pi125).unwrap()
  assert_eq(
    dec_pi125.allowed_token_ids(
      ["<eos>", doc_z125, doc_z125, doc_z125],
      eos_token_id=0,
    ),
    [1, 2, 3],
  )
  assert_true(dec_pi125.accept_str(doc_z125))
  assert_true(dec_pi125.is_complete())

  // 3. R11-P1-02 (Codex & Gemini): 130 nested contains & propertyNames containers share single canonical cache entry
  let s_nested_cont = "{\"type\":\"array\",\"items\":{\"type\":\"array\",\"contains\":{\"enum\":\{e400_str}},\"minContains\":0,\"maxContains\":1}}"
  let doc_nc130 = StringBuilder()
  doc_nc130.write_char('[')
  for i = 0; i < 130; i = i + 1 {
    if i > 0 {
      doc_nc130.write_char(',')
    }
    doc_nc130.write_string("[399]")
  }
  doc_nc130.write_char(']')
  let dec_nc130 = @moon-gbnf.SchemaDecoder::new(s_nested_cont).unwrap()
  assert_true(dec_nc130.accept_str(doc_nc130.to_string()))
  assert_true(dec_nc130.is_complete())

  let e2000 = StringBuilder()
  e2000.write_char('[')
  for i = 0; i < 2000; i = i + 1 {
    if i > 0 {
      e2000.write_char(',')
    }
    e2000.write_string("\{i}")
  }
  e2000.write_char(']')
  let s_pn_big = "{\"type\":\"object\",\"properties\":{\"objs\":{\"type\":\"array\",\"items\":{\"type\":\"object\",\"propertyNames\":{\"enum\":[\"a0\",\"a1\",\"a2\",\"a3\",\"a4\",\"a5\",\"a6\",\"a7\",\"a8\",\"a9\",\"a10\",\"a11\",\"a12\",\"a13\",\"a14\",\"a15\"]}}},\"big\":{\"type\":\"array\",\"items\":{\"enum\":\{e2000.to_string()}}}}}"
  let doc_pn_big = StringBuilder()
  doc_pn_big.write_string("{\"objs\":[")
  for i = 0; i < 130; i = i + 1 {
    if i > 0 {
      doc_pn_big.write_char(',')
    }
    doc_pn_big.write_string("{\"a0\":1}")
  }
  doc_pn_big.write_string("],\"big\":[")
  for i = 0; i < 50; i = i + 1 {
    if i > 0 {
      doc_pn_big.write_char(',')
    }
    doc_pn_big.write_string("1999")
  }
  doc_pn_big.write_string("]}")
  let dec_pn_big = @moon-gbnf.SchemaDecoder::new(s_pn_big).unwrap()
  assert_true(dec_pn_big.accept_str(doc_pn_big.to_string()))
  assert_true(dec_pn_big.is_complete())

  // 4. R11-P1-03 (Codex): Composed shared-prefix wide anyOf, direct ambiguous string pattern & merged allOf enum cap
  let e_lo = StringBuilder()
  let e_hi = StringBuilder()
  e_lo.write_char('[')
  e_hi.write_char('[')
  for i = 0; i < 2048; i = i + 1 {
    if i > 0 {
      e_lo.write_char(',')
      e_hi.write_char(',')
    }
    e_lo.write_string("\{i}")
    e_hi.write_string("\{i + 2048}")
  }
  e_lo.write_char(']')
  e_hi.write_char(']')
  let s_comp_arr = "{\"anyOf\":[{\"type\":\"array\",\"items\":{\"enum\":\{e_lo.to_string()}}},{\"type\":\"array\",\"items\":{\"enum\":\{e_hi.to_string()}}}]}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_comp_arr)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let dec_ca = @moon-gbnf.SchemaDecoder::new(s_comp_arr, canonical_layer1=true).unwrap()
  assert_eq(dec_ca.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_ca.matches("[0]"))
  assert_true(dec_ca.matches("[4095]"))

  let s_comp_obj = "{\"anyOf\":[{\"type\":\"object\",\"properties\":{\"x\":{\"enum\":\{e_lo.to_string()}}}},{\"type\":\"object\",\"properties\":{\"x\":{\"enum\":\{e_hi.to_string()}}}}]}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_comp_obj)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let dec_co = @moon-gbnf.SchemaDecoder::new(s_comp_obj, canonical_layer1=true).unwrap()
  assert_eq(dec_co.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_co.matches("{\"x\":0}"))

  let s_comp_encl = "{\"type\":\"array\",\"items\":\{s_comp_arr}}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_comp_encl)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  let ambig_alts = StringBuilder()
  for i = 0; i < 100; i = i + 1 {
    if i > 0 {
      ambig_alts.write_char('|')
    }
    ambig_alts.write_string("a\{i}")
  }
  let s_ambig_str = "{\"type\":\"string\",\"pattern\":\"^(?:(?:\{ambig_alts.to_string()})?){21}$\"}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_ambig_str)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let dec_amb = @moon-gbnf.SchemaDecoder::new(
    s_ambig_str,
    canonical_layer1=true,
  ).unwrap()
  assert_eq(dec_amb.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_amb.matches("\"a0\""))
  assert_false(dec_amb.matches("\"b\""))

  let e2049 = StringBuilder()
  e2049.write_char('[')
  for i = 0; i < 2049; i = i + 1 {
    if i > 0 {
      e2049.write_char(',')
    }
    e2049.write_string("\{i}")
  }
  e2049.write_char(']')
  let s_allof_2049 = "{\"allOf\":[{\"enum\":\{e2049.to_string()}}]}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_allof_2049)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let dec_a2049 = @moon-gbnf.SchemaDecoder::new(
    s_allof_2049,
    canonical_layer1=true,
  ).unwrap()
  assert_eq(dec_a2049.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_a2049.matches("2048"))

  // 5. R11-P1-04 (Codex): 16,384 disjoint BMP ranges compile cleanly in O(N) via indexed hex trie
  let bmp_buf = StringBuilder()
  bmp_buf.write_string("^[")
  for i = 0; i < 16384; i = i + 1 {
    bmp_buf.write_char((0x3000 + 2 * i).unsafe_to_char())
  }
  bmp_buf.write_string("]$")
  let cg_bmp = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"\{bmp_buf.to_string()}\"}",
  ).unwrap()
  assert_true(cg_bmp.matches("\"\\u3000\""))
  assert_false(cg_bmp.matches("\"\\u3001\""))
  assert_true(cg_bmp.matches("\"\\uaffe\""))
  assert_false(cg_bmp.matches("\"\\uafff\""))

  // 6. R11-P1-05 (Codex): Strict 100,000-step pruning ceiling & integrated ECMA regex step accounting
  let s_cat_re =
    #|{"type":"array","contains":{"pattern":"^(a+)+b$"},"minContains":0,"maxContains":256}
  let pref_re = StringBuilder()
  pref_re.write_char('[')
  for _i = 0; _i < 256; _i = _i + 1 {
    pref_re.write_string("\"aaaaaaaaaaaaaa\",")
  }
  let dec_re = @moon-gbnf.SchemaDecoder::new(s_cat_re).unwrap()
  assert_true(dec_re.accept_str(pref_re.to_string()))
  // Closing with `""]` invokes RootClosed which fails closed with EvaluationLimit (EOS blocked)
  assert_false(dec_re.accept_str("\"\"]"))
  assert_false(dec_re.is_complete())

  let any_big = StringBuilder()
  any_big.write_string("{\"type\":\"array\",\"contains\":{\"anyOf\":[")
  for i = 0; i < 24999; i = i + 1 {
    if i > 0 {
      any_big.write_char(',')
    }
    any_big.write_string("{\"const\":1}")
  }
  any_big.write_string("]},\"minContains\":0,\"maxContains\":5}")
  let dec_ab = @moon-gbnf.SchemaDecoder::new(any_big.to_string()).unwrap()
  assert_true(dec_ab.accept_str("[0,0,0,0,"))
  assert_false(dec_ab.accept_str("0]"))
  assert_false(dec_ab.is_complete())

  // 7. R11-P2-01 (Codex & Gemini): Compound malformed items alongside `false` under maxItems:0 rejected in both orders
  for
    bad_child in [
      "{\"minimum\":\"x\"}", "{\"items\":42}", "{\"anyOf\":[42]}", "{\"properties\":{\"x\":42}}",
      "{\"type\":\"string\",\"pattern\":\"[\"}",
    ] {
    assert_true(
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"array\",\"maxItems\":0,\"items\":{\"allOf\":[false,\{bad_child}]}}",
      )
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
    assert_true(
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"array\",\"maxItems\":0,\"items\":{\"allOf\":[\{bad_child},false]}}",
      )
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
  }
}

///|
test "adversarial R12: non-schema $ref/$id & duplicate $id isolation, witness-based Layer 1 peak with zero benign false rejections, resolve_must_hold regex budget, budgeted shape check" {
  // 1. R12-P0-01 (Gemini & Codex): Valid Draft 2020-12 non-schema $ref carrying root $id
  let s_nonschema_id =
    #|{"$id":"https://example.com/root","default":{"$id":"https://example.com/root","enum":[100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115]},"enum":[{"x":0},0,1,2,3,4,5,6,7,8,9,10,11,12,13,14],"properties":{"x":{"$ref":"#/default"}}}
  let v_ns1 = @moon-gbnf.Draft202012Validator::new(s_nonschema_id).unwrap()
  assert_false(v_ns1.is_valid("{\"x\":0}"))
  let d_ns1 = @moon-gbnf.SchemaDecoder::new(s_nonschema_id).unwrap()
  assert_false(d_ns1.matches("{\"x\":0}"))
  assert_false(d_ns1.accept_str("{\"x\":0}"))
  assert_false(d_ns1.is_complete())

  // Bidirectional false-accept / false-reject non-schema $ref with `not`
  let s_nonschema_not =
    #|{"$id":"https://example.com/root","default":{"$id":"https://example.com/root","not":{"enum":[100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115]}},"not":{"enum":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15]},"properties":{"x":{"$ref":"#/default"}}}
  let v_ns2 = @moon-gbnf.Draft202012Validator::new(s_nonschema_not).unwrap()
  assert_false(v_ns2.is_valid("{\"x\":100}"))
  assert_true(v_ns2.is_valid("{\"x\":0}"))
  let d_ns2 = @moon-gbnf.SchemaDecoder::new(s_nonschema_not).unwrap()
  assert_false(d_ns2.matches("{\"x\":100}"))
  assert_true(d_ns2.matches("{\"x\":0}"))

  // Duplicate sibling $id, duplicate allOf $id, duplicate $defs / legacy additionalItems / dependencies $id, and nested empty $id:""
  let s_dup_sib =
    #|{"$id":"https://example.com/root","type":"object","properties":{"a":{"$id":"https://example.com/dup","enum":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15]},"b":{"$id":"https://example.com/dup","enum":[100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115]}}}
  let v_ds = @moon-gbnf.Draft202012Validator::new(s_dup_sib).unwrap()
  assert_false(v_ds.is_valid("{\"a\":0,\"b\":0}"))
  assert_true(v_ds.is_valid("{\"a\":0,\"b\":100}"))
  let d_ds = @moon-gbnf.SchemaDecoder::new(s_dup_sib).unwrap()
  assert_false(d_ds.matches("{\"a\":0,\"b\":0}"))
  assert_true(d_ds.matches("{\"a\":0,\"b\":100}"))

  let s_dup_allof =
    #|{"allOf":[{"$id":"https://example.com/s","enum":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15]},{"$id":"https://example.com/s","enum":[16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31]}]}
  let d_da = @moon-gbnf.SchemaDecoder::new(s_dup_allof).unwrap()
  assert_false(d_da.matches("0"))
  assert_false(d_da.matches("16"))

  for
    kw_frag in [
      "\"$defs\":{\"a\":{\"$id\":\"https://example.org/root\",\"enum\":[16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31]}}",
      "\"additionalItems\":{\"$id\":\"https://example.org/root\",\"enum\":[16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31]}",
      "\"dependencies\":{\"x\":{\"$id\":\"https://example.org/root\",\"enum\":[16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31]}}",
    ] {
    let s_rootdup = "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$id\":\"https://example.org/root\",\"enum\":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15],\{kw_frag}}"
    let v_rd = @moon-gbnf.Draft202012Validator::new(s_rootdup).unwrap()
    assert_true(v_rd.is_valid("0"))
    assert_false(v_rd.is_valid("16"))
    let d_rd = @moon-gbnf.SchemaDecoder::new(s_rootdup).unwrap()
    assert_true(d_rd.matches("0"))
    assert_false(d_rd.matches("16"))
  }

  let s_empty_id =
    #|{"type":"object","not":{"enum":[{"x":0},1,2,3,4,5,6,7,8,9,10,11,12,13,14,15]},"properties":{"x":{"$id":"","not":{"enum":[100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115]}}}}
  let d_eid = @moon-gbnf.SchemaDecoder::new(s_empty_id).unwrap()
  assert_false(d_eid.matches("{\"x\":0}"))

  // 2. R12-P1-01 (Gemini & Codex): Zero false rejections on benign Layer 1 schemas
  let opt16 = StringBuilder()
  opt16.write_string("{\"type\":\"object\",\"properties\":{")
  for i = 0; i < 16; i = i + 1 {
    if i > 0 {
      opt16.write_char(',')
    }
    opt16.write_string("\"p\{i}\":{\"type\":\"integer\"}")
  }
  opt16.write_string("},\"additionalProperties\":false}")
  let cg_opt16 = @moon-gbnf.compile_json_schema(opt16.to_string()).unwrap()
  assert_true(cg_opt16.matches("{}"))
  assert_true(cg_opt16.matches("{\"p0\":1,\"p15\":2}"))

  let e2048 = StringBuilder()
  e2048.write_char('[')
  for i = 0; i < 2048; i = i + 1 {
    if i > 0 {
      e2048.write_char(',')
    }
    e2048.write_string("\{i}")
  }
  e2048.write_char(']')
  let s_two_opt_enum = "{\"type\":\"object\",\"properties\":{\"a\":{\"enum\":\{e2048.to_string()}},\"b\":{\"enum\":\{e2048.to_string()}}},\"additionalProperties\":false}"
  let cg_2e = @moon-gbnf.compile_json_schema(s_two_opt_enum).unwrap()
  assert_true(cg_2e.matches("{\"a\":0,\"b\":2047}"))

  let s_rec_union =
    #|{"$defs":{"expr":{"anyOf":[{"type":"object","properties":{"op":{"const":"neg"},"arg":{"$ref":"#/$defs/expr"}},"required":["op","arg"],"additionalProperties":false},{"type":"object","properties":{"op":{"const":"not"},"arg":{"$ref":"#/$defs/expr"}},"required":["op","arg"],"additionalProperties":false},{"type":"integer"}]}},"$ref":"#/$defs/expr"}
  let cg_ru = @moon-gbnf.compile_json_schema(s_rec_union).unwrap()
  assert_true(
    cg_ru.matches("{\"op\":\"neg\",\"arg\":{\"op\":\"not\",\"arg\":7}}"),
  )

  // Adversarial ambiguous string patterns still cleanly route to Layer 2
  assert_true(
    @moon-gbnf.compile_json_schema(
      "{\"type\":\"string\",\"pattern\":\"^(?:a{1,65}?){65}$\"}",
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 3. R12-P1-02 (Gemini): resolve_must_hold charges patternProperties regex against max_layer2_prune_steps
  let s_pp_thrash =
    #|{"type":"object","patternProperties":{"^(a+)+b$":{"type":"array","items":{"type":"integer"}}}}
  let thrash = StringBuilder()
  thrash.write_char('{')
  for i = 0; i < 260; i = i + 1 {
    thrash.write_string("\"k\{i}\":1,")
  }
  for i = 0; i < 4; i = i + 1 {
    thrash.write_string("\"aaaaaaaaaaaaaa\{i}\":1,")
  }
  thrash.write_string("\"aaaaaaaaaaaaaaaaaaaa\":[")
  for _i = 0; _i < 300; _i = _i + 1 {
    thrash.write_string("1,")
  }
  let dec_thrash = @moon-gbnf.SchemaDecoder::new(s_pp_thrash).unwrap()
  assert_true(dec_thrash.accept_str(thrash.to_string()))
  assert_false(dec_thrash.accept_str("1]}"))
  assert_false(dec_thrash.is_complete())

  // 4. R12-P2-01 & R12-P2-02 (Gemini): Unused $defs Layer 2 regex under allOf passes; huge dead pattern hits work_steps cap
  let s_unused_def =
    #|{"$defs":{"unused_l2":{"type":"string","pattern":"(?=a)a"}},"allOf":[{"type":"integer"}]}
  let cg_ud = @moon-gbnf.compile_json_schema(s_unused_def).unwrap()
  assert_true(cg_ud.matches("42"))
  assert_false(cg_ud.matches("\"a\""))

  let big_pat = StringBuilder()
  for _i = 0; _i < 16384; _i = _i + 1 {
    big_pat.write_char('a')
  }
  let big_pat_s = big_pat.to_string()
  let dead_props = StringBuilder()
  dead_props.write_string(
    "{\"type\":\"array\",\"maxItems\":0,\"items\":{\"allOf\":[false,{\"type\":\"object\",\"properties\":{",
  )
  for i = 0; i < 20; i = i + 1 {
    if i > 0 {
      dead_props.write_char(',')
    }
    dead_props.write_string(
      "\"p\{i}\":{\"type\":\"string\",\"pattern\":\"\{big_pat_s}\"}",
    )
  }
  dead_props.write_string("}}]}}")
  assert_true(
    @moon-gbnf.compile_json_schema(dead_props.to_string())
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
}

///|
test "adversarial R13: decoupled embedded $id scope, definitions ignored, deterministic must_hold_cache, Layer 1 probe + runtime fallback, O(N) PtrNode preindex, shared patternProperties chars, shape & ancestor cache" {
  // 1a. R13-P0-01 (Gemini): Non-schema $ref -> schema $ref -> embedded $id preserves base URI, $schema dialect, and $dynamicAnchor
  let s_nonschema_chain =
    #|{"$id":"https://example.com/root","$defs":{"rule":{"const":0},"wrapper":{"$id":"https://example.com/child","$defs":{"rule":{"const":1}},"$ref":"#/$defs/rule"}},"custom":{"$ref":"#/$defs/wrapper"},"$ref":"#/custom"}
  let v_nsc = @moon-gbnf.Draft202012Validator::new(s_nonschema_chain).unwrap()
  assert_true(v_nsc.is_valid("1"))
  assert_false(v_nsc.is_valid("0"))
  let d_nsc = @moon-gbnf.SchemaDecoder::new(s_nonschema_chain).unwrap()
  assert_true(d_nsc.matches("1"))
  assert_false(d_nsc.matches("0"))

  // Embedded $id with custom no-validation dialect reached through non-schema $ref
  let no_val_meta =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","$id":"https://example.com/meta-noval","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true}}
  let s_nsc_dialect =
    #|{"$id":"https://example.com/root","$defs":{"wrapper":{"$id":"https://example.com/child","$schema":"https://example.com/meta-noval","type":"string"}},"custom":{"$ref":"#/$defs/wrapper"},"$ref":"#/custom"}
  let remotes_nv : Map[String, String] = Map([
    ("https://example.com/meta-noval", no_val_meta),
  ])
  let v_nscd = @moon-gbnf.Draft202012Validator::new(
    s_nsc_dialect,
    remotes=remotes_nv,
  ).unwrap()
  assert_true(v_nscd.is_valid("123"))
  let d_nscd = @moon-gbnf.SchemaDecoder::new(s_nsc_dialect, remotes=remotes_nv).unwrap()
  assert_true(d_nscd.matches("123"))

  // Unused empty-string $id sibling never breaks validator/decoder parity
  let s_unused_dup =
    #|{"$id":"https://example.com/root","$defs":{"unused":{"$id":""},"rule":{"const":0},"child":{"$id":"https://example.com/child","$defs":{"rule":{"const":1}},"$ref":"#/$defs/rule"}},"properties":{"x":{"$ref":"#/$defs/child"}}}
  let v_ud = @moon-gbnf.Draft202012Validator::new(s_unused_dup).unwrap()
  let d_ud = @moon-gbnf.SchemaDecoder::new(s_unused_dup).unwrap()
  assert_true(v_ud.is_valid("{\"x\":1}"))
  assert_false(v_ud.is_valid("{\"x\":0}"))
  assert_true(d_ud.matches("{\"x\":1}"))
  assert_false(d_ud.matches("{\"x\":0}"))

  // 1b. R13-P0-01 (Codex): Byte-identical preloaded remote & duplicate sibling embedded $id preserve embedded $id scope
  let child_json =
    #|{"$id":"https://example.com/child","$defs":{"rule":{"const":1}},"$ref":"#/$defs/rule"}
  let s_preloaded =
    #|{"$id":"https://example.com/root","$defs":{"rule":{"const":0},"child":{"$id":"https://example.com/child","$defs":{"rule":{"const":1}},"$ref":"#/$defs/rule"}},"properties":{"x":{"$ref":"#/$defs/child"}}}
  let remotes_pre : Map[String, String] = Map([
    ("https://example.com/child", child_json),
  ])
  let v_pre = @moon-gbnf.Draft202012Validator::new(
    s_preloaded,
    remotes=remotes_pre,
  ).unwrap()
  let d_pre = @moon-gbnf.SchemaDecoder::new(s_preloaded, remotes=remotes_pre).unwrap()
  assert_true(v_pre.is_valid("{\"x\":1}"))
  assert_false(v_pre.is_valid("{\"x\":0}"))
  assert_true(d_pre.matches("{\"x\":1}"))
  assert_false(d_pre.matches("{\"x\":0}"))

  let s_dup_embedded =
    #|{"$id":"https://example.com/root","$defs":{"rule":{"const":0},"c1":{"$id":"https://example.com/child","$defs":{"rule":{"const":1}},"$ref":"#/$defs/rule"},"c2":{"$id":"https://example.com/child","$defs":{"rule":{"const":2}},"$ref":"#/$defs/rule"}},"properties":{"a":{"$ref":"#/$defs/c1"},"b":{"$ref":"#/$defs/c2"}}}
  let v_de = @moon-gbnf.Draft202012Validator::new(s_dup_embedded).unwrap()
  let d_de = @moon-gbnf.SchemaDecoder::new(s_dup_embedded).unwrap()
  assert_true(v_de.is_valid("{\"a\":1,\"b\":2}"))
  assert_false(v_de.is_valid("{\"a\":0,\"b\":2}"))
  assert_false(v_de.is_valid("{\"a\":1,\"b\":0}"))
  assert_true(d_de.matches("{\"a\":1,\"b\":2}"))
  assert_false(d_de.matches("{\"a\":0,\"b\":2}"))
  assert_false(d_de.matches("{\"a\":1,\"b\":0}"))

  // 2. R13-P1-01 (Gemini): Legacy Draft-07 `definitions` is NOT a Draft 2020-12 schema position
  let s_defs_legacy =
    #|{"$id":"https://example.com/root","definitions":{"evil":{"$id":"https://example.com/child","$defs":{"r":{"const":0}},"$ref":"#/$defs/r"}},"$defs":{"good":{"$id":"https://example.com/child","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}},"$ref":"https://example.com/child"}
  let v_dl = @moon-gbnf.Draft202012Validator::new(s_defs_legacy).unwrap()
  assert_true(v_dl.is_valid("1"))
  assert_false(v_dl.is_valid("0"))
  let d_dl = @moon-gbnf.SchemaDecoder::new(s_defs_legacy).unwrap()
  assert_true(d_dl.matches("1"))
  assert_false(d_dl.matches("0"))

  // 3. R13-P1-01 (Codex): Speculative mask_vocab / can_accept_str / clone / reset determinism (no must_hold_cache drift)
  let s_mh_det =
    #|{"type":"object","patternProperties":{"^(a+)+b$":{"type":"integer"},"^a+$":{"type":"array","items":{"type":"integer","maximum":1}}}}
  let d_mh = @moon-gbnf.SchemaDecoder::new(s_mh_det).unwrap()
  assert_true(d_mh.accept_str("{\"aaaaaaaaaaaaaa\":"))
  let tok_bad = "[1,1,1,2]}"
  let vocab_det = ["<eos>", tok_bad, tok_bad, tok_bad]
  let m1 = d_mh.mask_vocab(vocab_det, eos_token_id=0)
  let m2 = d_mh.mask_vocab(vocab_det, eos_token_id=0)
  assert_eq(m1, m2)
  assert_eq(m1[1], m1[2])
  assert_eq(m1[2], m1[3])
  let d_mh_clone = d_mh.clone()
  assert_eq(d_mh_clone.mask_vocab(vocab_det, eos_token_id=0), m1)
  let c1 = d_mh.can_accept_str(tok_bad)
  let c2 = d_mh.can_accept_str(tok_bad)
  assert_eq(c1, c2)
  assert_eq(c1, m1[1])
  d_mh.reset()
  assert_true(d_mh.accept_str("{\"aaaaaaaaaaaaaa\":"))
  assert_eq(d_mh.mask_vocab(vocab_det, eos_token_id=0), m1)

  // 4. R13-P1-02 (Codex & Gemini): Extended witness probe catches deep shared prefixes, 257-way array unions, repeated-ref regexes, 5th key overlap, and non-starved composite rules
  let key69 = StringBuilder()
  for _i = 0; _i < 69; _i = _i + 1 {
    key69.write_char('a')
  }
  let k69 = key69.to_string()
  let s_k69 = "{\"anyOf\":[{\"type\":\"object\",\"properties\":{\"" +
    k69 +
    "\":{\"enum\":[0,1]}},\"required\":[\"" +
    k69 +
    "\"],\"additionalProperties\":false}," +
    "{\"type\":\"object\",\"properties\":{\"" +
    k69 +
    "\":{\"enum\":[2,3]}},\"required\":[\"" +
    k69 +
    "\"],\"additionalProperties\":false}]}"
  // Small 2-branch 69-char key compiles cleanly, while 2048+2048-enum 69-char key routes to Layer 2
  assert_true(@moon-gbnf.compile_json_schema(s_k69) is Ok(_))
  let e2048_a = StringBuilder()
  let e2048_b = StringBuilder()
  e2048_a.write_char('[')
  e2048_b.write_char('[')
  for i = 0; i < 2048; i = i + 1 {
    if i > 0 {
      e2048_a.write_char(',')
      e2048_b.write_char(',')
    }
    e2048_a.write_string("\{i}")
    e2048_b.write_string("\{i + 2048}")
  }
  e2048_a.write_char(']')
  e2048_b.write_char(']')
  let s_k69_big = "{\"anyOf\":[{\"type\":\"object\",\"properties\":{\"" +
    k69 +
    "\":{\"enum\":" +
    e2048_a.to_string() +
    "}},\"required\":[\"" +
    k69 +
    "\"],\"additionalProperties\":false},{\"type\":\"object\",\"properties\":{\"" +
    k69 +
    "\":{\"enum\":" +
    e2048_b.to_string() +
    "}},\"required\":[\"" +
    k69 +
    "\"],\"additionalProperties\":false}]}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_k69_big)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let d_k69 = @moon-gbnf.SchemaDecoder::new(s_k69_big, canonical_layer1=true).unwrap()
  assert_true(d_k69.matches("{\"" + k69 + "\":0}"))

  // 257-way array anyOf
  let s_arr257 = StringBuilder()
  s_arr257.write_string("{\"anyOf\":[")
  for i = 0; i < 257; i = i + 1 {
    if i > 0 {
      s_arr257.write_char(',')
    }
    s_arr257.write_string(
      "{\"type\":\"array\",\"items\":{\"enum\":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19]}}",
    )
  }
  s_arr257.write_string("]}")
  assert_true(
    @moon-gbnf.compile_json_schema(s_arr257.to_string())
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let d_a257 = @moon-gbnf.SchemaDecoder::new(
    s_arr257.to_string(),
    canonical_layer1=true,
  ).unwrap()
  assert_true(d_a257.matches("[0]"))

  // Long fixed prefix + ambiguous regex tail
  let s_x80_re = "{\"type\":\"string\",\"pattern\":\"^x{80}(?:a{1,65}?){65}$\"}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_x80_re)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 5th shared key in 14-branch anyOf
  let s_5th_key = StringBuilder()
  s_5th_key.write_string("{\"anyOf\":[")
  for i = 0; i < 4; i = i + 1 {
    let k = ["a", "b", "c", "d"][i]
    for j = 0; j < 3; j = j + 1 {
      if i > 0 || j > 0 {
        s_5th_key.write_char(',')
      }
      s_5th_key.write_string(
        "{\"type\":\"object\",\"properties\":{\"" +
        k +
        "\":{\"const\":" +
        j.to_string() +
        "}},\"required\":[\"" +
        k +
        "\"],\"additionalProperties\":false}",
      )
    }
  }
  s_5th_key.write_string(
    ",{\"type\":\"object\",\"properties\":{\"e\":{\"enum\":" +
    e2048_a.to_string() +
    "}},\"required\":[\"e\"],\"additionalProperties\":false}",
  )
  s_5th_key.write_string(
    ",{\"type\":\"object\",\"properties\":{\"e\":{\"enum\":" +
    e2048_b.to_string() +
    "}},\"required\":[\"e\"],\"additionalProperties\":false}]}",
  )
  assert_true(
    @moon-gbnf.compile_json_schema(s_5th_key.to_string())
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 40 earlier benign properties cannot starve global probe budget before overflowing `boom`
  let s_starve = StringBuilder()
  s_starve.write_string("{\"type\":\"object\",\"properties\":{")
  for i = 0; i < 40; i = i + 1 {
    s_starve.write_string(
      "\"p\{i}\":{\"anyOf\":[{\"const\":\"k\{i}_a\"},{\"const\":\"k\{i}_b\"}]},",
    )
  }
  s_starve.write_string("\"boom\":")
  s_starve.write_string(s_k69_big)
  s_starve.write_string("},\"additionalProperties\":false}")
  assert_true(
    @moon-gbnf.compile_json_schema(s_starve.to_string())
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 5. R13-P1-03 (Codex): 4,096 nested `items` schema with zero enums initializes cleanly (O(N) PtrNode)
  let deep_open = StringBuilder()
  let deep_close = StringBuilder()
  for _i = 0; _i < 4096; _i = _i + 1 {
    deep_open.write_string("{\"items\":")
    deep_close.write_char('}')
  }
  let deep_schema = "\{deep_open.to_string()}true\{deep_close.to_string()}"
  let v_deep = @moon-gbnf.Draft202012Validator::new(deep_schema).unwrap()
  assert_true(v_deep.is_valid("1"))
  let d_deep = @moon-gbnf.SchemaDecoder::new(deep_schema).unwrap()
  assert_true(d_deep.matches("1"))

  // 6. R13-P1-04 (Codex): 32,768-char object key against 1,536 patternProperties converts key to Array[Char] once
  let pp_many = StringBuilder()
  pp_many.write_string("{\"type\":\"object\",\"patternProperties\":{")
  for i = 0; i < 1536; i = i + 1 {
    if i > 0 {
      pp_many.write_char(',')
    }
    pp_many.write_string("\"^p\{i}_\":{\"type\":\"integer\"}")
  }
  pp_many.write_string("}}")
  let long_k_buf = StringBuilder()
  for _i = 0; _i < 32768; _i = _i + 1 {
    long_k_buf.write_char('z')
  }
  let long_k_doc = "{\"" + long_k_buf.to_string() + "\":1}"
  let v_ppm = @moon-gbnf.Draft202012Validator::new(pp_many.to_string()).unwrap()
  assert_true(v_ppm.is_valid(long_k_doc))
  let d_ppm = @moon-gbnf.SchemaDecoder::new(pp_many.to_string()).unwrap()
  assert_true(d_ppm.matches(long_k_doc))

  // 7. R13-P2-01 (Codex): Complete schema shape validation under maxItems:0 + allOf:[false,...]
  for
    bad_shape in [
      "{\"prefixItems\":[]}", "{\"contentSchema\":42}", "{\"$dynamicRef\":42}", "{\"$id\":42}",
      "{\"$anchor\":42}", "{\"$dynamicAnchor\":42}", "{\"required\":[\"a\",\"a\"]}",
    ] {
    assert_true(
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"array\",\"maxItems\":0,\"items\":{\"allOf\":[false,\{bad_shape}]}}",
      )
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
  }

  // 8. R13-P2-02 (Codex): Ancestor prefix reuse in must_hold_cache after 260 preceding keys + 300 nested array items
  let s_anc =
    #|{"type":"object","patternProperties":{"^a$":{"type":"array","items":{"type":"integer","maximum":10}}}}
  let anc_doc = StringBuilder()
  anc_doc.write_char('{')
  for i = 0; i < 260; i = i + 1 {
    anc_doc.write_string("\"k\{i}\":1,")
  }
  anc_doc.write_string("\"a\":[")
  for i = 0; i < 300; i = i + 1 {
    if i > 0 {
      anc_doc.write_char(',')
    }
    anc_doc.write_string("5")
  }
  anc_doc.write_string("]}")
  let d_anc = @moon-gbnf.SchemaDecoder::new(s_anc).unwrap()
  assert_true(d_anc.matches(anc_doc.to_string()))
}

///|
test "adversarial R14-P0-01: public Layer 1 compiler fails closed on embedded $id resources" {
  let s_emb =
    #|{"$id":"https://x.test/root","$defs":{"r":{"const":0}},"type":"object","properties":{"x":{"$id":"https://x.test/child","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}},"required":["x"],"additionalProperties":false}
  assert_true(
    @moon-gbnf.compile_json_schema(s_emb)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  assert_true(
    @moon-gbnf.json_schema_to_gbnf(s_emb)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let d_emb = @moon-gbnf.SchemaDecoder::new(s_emb, canonical_layer1=true).unwrap()
  assert_eq(d_emb.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(d_emb.matches("{\"x\":1}"))
  assert_false(d_emb.matches("{\"x\":0}"))
}

///|
test "adversarial R14-P0-02 & P1-02: identical remote preloading preserves inherited dialect and immutable enum index" {
  let fmt_meta =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","$id":"http://localhost:1234/draft2020-12/format-assertion-true.json","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true,"https://json-schema.org/draft/2020-12/vocab/validation":true,"https://json-schema.org/draft/2020-12/vocab/format-assertion":true}}
  let child = "{\"$id\":\"https://x.test/child\",\"format\":\"ipv4\"}"
  let root =
    #|{"$schema":"http://localhost:1234/draft2020-12/format-assertion-true.json","$id":"https://x.test/root","$defs":{"c":{"$id":"https://x.test/child","format":"ipv4"}},"$ref":"https://x.test/child"}
  let rem_meta : Map[String, String] = Map([
    ("http://localhost:1234/draft2020-12/format-assertion-true.json", fmt_meta),
  ])
  let rem_both : Map[String, String] = Map([
    ("http://localhost:1234/draft2020-12/format-assertion-true.json", fmt_meta),
    ("https://x.test/child", child),
  ])
  let v1 = @moon-gbnf.Draft202012Validator::new(root, remotes=rem_meta).unwrap()
  let v2 = @moon-gbnf.Draft202012Validator::new(root, remotes=rem_both).unwrap()
  assert_false(v1.is_valid("\"not-an-ipv4\""))
  assert_true(v1.is_valid("\"127.0.0.1\""))
  assert_false(v2.is_valid("\"not-an-ipv4\""))
  assert_true(v2.is_valid("\"127.0.0.1\""))
  let d2 = @moon-gbnf.SchemaDecoder::new(root, remotes=rem_both).unwrap()
  assert_false(d2.matches("\"not-an-ipv4\""))
  assert_true(d2.matches("\"127.0.0.1\""))

  // Identical preloaded child/root preserves enum_cache (no EvaluationLimit on 130 x 400)
  let e400 = StringBuilder()
  e400.write_char('[')
  for i = 0; i < 400; i = i + 1 {
    if i > 0 {
      e400.write_char(',')
    }
    e400.write_string("\{i}")
  }
  e400.write_char(']')
  let child_enum = "{\"$id\":\"https://x.test/child\",\"enum\":\{e400.to_string()}}"
  let root_enum = "{\"$id\":\"https://x.test/root\",\"type\":\"array\",\"items\":\{child_enum}}"
  let doc130 = StringBuilder()
  doc130.write_char('[')
  for i = 0; i < 130; i = i + 1 {
    if i > 0 {
      doc130.write_char(',')
    }
    doc130.write_string("399")
  }
  doc130.write_char(']')
  let d_text = doc130.to_string()
  let rem_ce : Map[String, String] = Map([("https://x.test/child", child_enum)])
  let v_ce = @moon-gbnf.Draft202012Validator::new(root_enum, remotes=rem_ce).unwrap()
  assert_true(v_ce.is_valid(d_text))
  let dec_ce = @moon-gbnf.SchemaDecoder::new(root_enum, remotes=rem_ce).unwrap()
  assert_true(dec_ce.matches(d_text))
}

///|
test "adversarial R14-P0-03 & P1-09: legacy definitions strict format routing and required format-assertion unknown format rejection" {
  let s_def_fmt =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","definitions":{"x":{"type":"string","format":"ipv4"}},"$ref":"#/definitions/x"}
  let d_strict = @moon-gbnf.SchemaDecoder::new(
    s_def_fmt,
    format_assertion=true,
    canonical_layer1=true,
  ).unwrap()
  assert_eq(d_strict.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_false(d_strict.matches("\"bad\""))
  assert_true(d_strict.matches("\"127.0.0.1\""))

  // Required format-assertion vocabulary rejects unknown format names (Draft 2020-12 Validation §7.2.3)
  let fmt_meta =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","$id":"http://localhost:1234/draft2020-12/format-assertion-true.json","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true,"https://json-schema.org/draft/2020-12/vocab/validation":true,"https://json-schema.org/draft/2020-12/vocab/format-assertion":true}}
  let s_unk =
    #|{"$schema":"http://localhost:1234/draft2020-12/format-assertion-true.json","format":"unknown-vendor-123"}
  let rem : Map[String, String] = Map([
    ("http://localhost:1234/draft2020-12/format-assertion-true.json", fmt_meta),
  ])
  let v_unk = @moon-gbnf.Draft202012Validator::new(s_unk, remotes=rem).unwrap()
  assert_false(v_unk.is_valid("\"abc\""))
  let d_unk = @moon-gbnf.SchemaDecoder::new(s_unk, remotes=rem).unwrap()
  assert_false(d_unk.matches("\"abc\""))
}

///|
test "adversarial R14-P0-01-Gemini & R14-P1-01: resource-local embedded_children isolates duplicate/empty $id parents" {
  // Variant A: unused "$id": "" sibling cannot hijack root's embedded $id
  let s_var_a =
    #|{"$id":"https://example.org/root","$defs":{"unused":{"$id":"","properties":{"x":{"$id":"https://example.org/evil","$defs":{"r":{"const":999}},"$ref":"#/$defs/r"}}}},"properties":{"x":{"$id":"https://example.org/good","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}}}
  let v_a = @moon-gbnf.Draft202012Validator::new(s_var_a).unwrap()
  let d_a = @moon-gbnf.SchemaDecoder::new(s_var_a).unwrap()
  assert_true(v_a.is_valid("{\"x\":1}"))
  assert_false(v_a.is_valid("{\"x\":999}"))
  assert_true(d_a.matches("{\"x\":1}"))
  assert_false(d_a.matches("{\"x\":999}"))

  // Variant B: 2-level nested duplicate-parent $id in both insertion orders
  let s_nested_ab =
    #|{"$id":"https://x.test/root","properties":{"a":{"$id":"https://x.test/shared","properties":{"inner":{"$id":"https://x.test/i1","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}}},"b":{"$id":"https://x.test/shared","properties":{"inner":{"$id":"https://x.test/i2","$defs":{"r":{"const":2}},"$ref":"#/$defs/r"}}}}}
  let s_nested_ba =
    #|{"$id":"https://x.test/root","properties":{"b":{"$id":"https://x.test/shared","properties":{"inner":{"$id":"https://x.test/i2","$defs":{"r":{"const":2}},"$ref":"#/$defs/r"}}},"a":{"$id":"https://x.test/shared","properties":{"inner":{"$id":"https://x.test/i1","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}}}}}
  for s in [s_nested_ab, s_nested_ba] {
    let v = @moon-gbnf.Draft202012Validator::new(s).unwrap()
    let d = @moon-gbnf.SchemaDecoder::new(s).unwrap()
    assert_true(v.is_valid("{\"a\":{\"inner\":1},\"b\":{\"inner\":2}}"))
    assert_false(v.is_valid("{\"a\":{\"inner\":1},\"b\":{\"inner\":1}}"))
    assert_false(v.is_valid("{\"a\":{\"inner\":2},\"b\":{\"inner\":2}}"))
    assert_true(d.matches("{\"a\":{\"inner\":1},\"b\":{\"inner\":2}}"))
    assert_false(d.matches("{\"a\":{\"inner\":1},\"b\":{\"inner\":1}}"))
  }

  // Variant D: root unused sibling cannot hijack remote's embedded $id
  let rem_doc =
    #|{"$id":"https://example.org/remote","properties":{"x":{"$id":"https://example.org/good","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}}}
  let root_d =
    #|{"$defs":{"unused":{"$id":"https://example.org/remote","properties":{"x":{"$id":"https://example.org/evil","$defs":{"r":{"const":999}},"$ref":"#/$defs/r"}}}},"$ref":"https://example.org/remote"}
  let rems : Map[String, String] = Map([("https://example.org/remote", rem_doc)])
  let v_d = @moon-gbnf.Draft202012Validator::new(root_d, remotes=rems).unwrap()
  let d_d = @moon-gbnf.SchemaDecoder::new(root_d, remotes=rems).unwrap()
  assert_true(v_d.is_valid("{\"x\":1}"))
  assert_false(v_d.is_valid("{\"x\":999}"))
  assert_true(d_d.matches("{\"x\":1}"))
  assert_false(d_d.matches("{\"x\":999}"))
}

///|
test "adversarial R14-P1-03..05: 253/260-char shared keys caught statically and overflow recovery is transactional & isolated" {
  let e2048_a = StringBuilder()
  let e2048_b = StringBuilder()
  e2048_a.write_char('[')
  e2048_b.write_char('[')
  for i = 0; i < 2048; i = i + 1 {
    if i > 0 {
      e2048_a.write_char(',')
      e2048_b.write_char(',')
    }
    e2048_a.write_string("\{i}")
    e2048_b.write_string("\{i + 2048}")
  }
  e2048_a.write_char(']')
  e2048_b.write_char(']')
  for klen in [253, 260] {
    let kb = StringBuilder()
    for _i = 0; _i < klen; _i = _i + 1 {
      kb.write_char('x')
    }
    let key = kb.to_string()
    let s = "{\"anyOf\":[{\"type\":\"object\",\"properties\":{\"" +
      key +
      "\":{\"enum\":" +
      e2048_a.to_string() +
      "}},\"required\":[\"" +
      key +
      "\"],\"additionalProperties\":false},{\"type\":\"object\",\"properties\":{\"" +
      key +
      "\":{\"enum\":" +
      e2048_b.to_string() +
      "}},\"required\":[\"" +
      key +
      "\"],\"additionalProperties\":false}]}"
    assert_true(
      @moon-gbnf.compile_json_schema(s)
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
    let d = @moon-gbnf.SchemaDecoder::new(s, canonical_layer1=true).unwrap()
    assert_true(d.matches("{\"" + key + "\":0}"))
    assert_false(d.matches("["))
  }

  // GrammarState stale overflowed flag cleared on syntax rejections
  let cg_ov = @moon-gbnf.compile("root ::= \"a\" b\nb ::= \"x\" | \"x\" b").unwrap()
  let gs = @moon-gbnf.GrammarState::new(cg_ov)
  assert_false(gs.can_accept_codepoint(33))
  assert_false(gs.accept_char('!'))
  assert_false(gs.stack_limit_exceeded())
}

///|
test "adversarial R14-P1-06..08 & R14-P2-01..02: O(N) speculative ancestor lookup, lazy anchors, regex capture budget, mask/accept parity, shape checks" {
  // R14-P1-06: Deep nested array speculative token masking stays fast (no O(n^3) prefix keys)
  let s_arr = "{\"type\":\"array\",\"uniqueItems\":true}"
  let d_arr = @moon-gbnf.SchemaDecoder::new(s_arr).unwrap()
  let open64 = StringBuilder()
  let close64 = StringBuilder()
  for _i = 0; _i < 64; _i = _i + 1 {
    open64.write_char('[')
    close64.write_char(']')
  }
  let tok64 = open64.to_string() + close64.to_string()
  assert_eq(d_arr.allowed_token_ids(["<eos>", tok64], eos_token_id=0), [1])

  // R14-P1-07: Anchor-heavy deep schema initializes cleanly with lazy PtrNode
  let anc_open = StringBuilder()
  let anc_close = StringBuilder()
  for i = 0; i < 512; i = i + 1 {
    anc_open.write_string("{\"$anchor\":\"a\{i}\",\"items\":")
    anc_close.write_char('}')
  }
  let s_anc_deep = "\{anc_open.to_string()}true\{anc_close.to_string()}"
  let v_anc = @moon-gbnf.Draft202012Validator::new(s_anc_deep).unwrap()
  assert_true(v_anc.is_valid("[]"))

  // R14-P1-08: Regex with 2048 empty capture groups allocates/charges capture storage once
  let cap_pat = StringBuilder()
  cap_pat.write_char('z')
  for _i = 0; _i < 2048; _i = _i + 1 {
    cap_pat.write_string("()")
  }
  let long_a = StringBuilder()
  for _i = 0; _i < 4096; _i = _i + 1 {
    long_a.write_char('a')
  }
  assert_eq(
    @moon-gbnf.ecma_regex_matches(cap_pat.to_string(), long_a.to_string()),
    Ok(false),
  )

  // R14-P2-01: Layer 2 string-body mask_vocab agrees 1:1 with can_accept_str and accept_str
  let s_str_par =
    #|{"type":"object","patternProperties":{"^(a+)+b$":true,"^a+$":{"maxLength":3}}}
  let d_sp = @moon-gbnf.SchemaDecoder::new(s_str_par).unwrap()
  assert_true(d_sp.accept_str("{\"aaaaaaaaaaaaa\":\""))
  let tok_xxxx = "xxxx"
  let mask_sp = d_sp.mask_vocab(["<eos>", tok_xxxx], eos_token_id=0)
  let can_sp = d_sp.can_accept_str(tok_xxxx)
  assert_eq(mask_sp[1], can_sp)
  let acc_sp = d_sp.accept_str(tok_xxxx)
  assert_eq(acc_sp, can_sp)

  // R14-P2-02: Complete recursive shape diagnostics alongside false under maxItems:0
  for
    bad_shape in [
      "{\"dependentRequired\":{\"x\":[\"a\",\"a\"]}}", "{\"contentMediaType\":42}",
      "{\"contentEncoding\":42}", "{\"$schema\":42}", "{\"$vocabulary\":{\"x\":42}}",
      "{\"type\":[\"string\",\"string\"]}", "{\"$anchor\":\"123bad\"}",
    ] {
    assert_true(
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"array\",\"maxItems\":0,\"items\":{\"allOf\":[false,\{bad_shape}]}}",
      )
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
    assert_true(
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"array\",\"maxItems\":0,\"items\":{\"allOf\":[\{bad_shape},false]}}",
      )
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
  }
}

///|
test "adversarial R15-P0-01: fail-closed 65536-node resource indexing limit and O(N) embedded $id trie" {
  // 1. Exceeding 65,536 indexed nodes fails closed with EvaluationLimit (never silently skips embedded $id)
  let big_pi = StringBuilder()
  big_pi.write_string(
    "{\"$id\":\"https://x.test/root\",\"$defs\":{\"r\":{\"const\":0}},\"properties\":{\"x\":{\"$id\":\"https://x.test/child\",\"$defs\":{\"r\":{\"const\":1}},\"$ref\":\"#/$defs/r\"}},\"prefixItems\":[",
  )
  for i = 0; i < 65536; i = i + 1 {
    if i > 0 {
      big_pi.write_char(',')
    }
    big_pi.write_string("true")
  }
  big_pi.write_string("]}")
  let big_s = big_pi.to_string()
  assert_true(
    @moon-gbnf.Draft202012Validator::new(big_s)
    is Err(@moon-gbnf.Draft202012Error::EvaluationLimit(_)),
  )
  assert_true(
    @moon-gbnf.SchemaDecoder::new(big_s)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 2. Deep embedded $id fanout uses amortized-O(1) segment trie (no quadratic pointer string allocation)
  let emb_open = StringBuilder()
  let emb_close = StringBuilder()
  for _i = 0; _i < 512; _i = _i + 1 {
    emb_open.write_string("{\"items\":")
    emb_close.write_char('}')
  }
  let emb_any = StringBuilder()
  emb_any.write_string("{\"anyOf\":[")
  for i = 0; i < 512; i = i + 1 {
    if i > 0 {
      emb_any.write_char(',')
    }
    emb_any.write_string("{\"$id\":\"https://x.test/id\{i}\"}")
  }
  emb_any.write_string("]}")
  let s_emb_fan = "\{emb_open.to_string()}\{emb_any.to_string()}\{emb_close.to_string()}"
  let v_ef = @moon-gbnf.Draft202012Validator::new(s_emb_fan).unwrap()
  assert_true(v_ef.is_valid("[]"))
}

///|
test "adversarial R15-P0-02 & R16-P0-01: multi-alias dialect consistency, $dynamicRef, and conflicting-dialect remote isolation" {
  let meta =
    #|{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true,"https://json-schema.org/draft/2020-12/vocab/validation":true,"https://json-schema.org/draft/2020-12/vocab/format-assertion":true}}
  let child = "{\"$id\":\"https://x.test/child\",\"$dynamicAnchor\":\"Test\",\"format\":\"ipv4\"}"
  let root =
    #|{"$schema":"https://x.test/meta","$id":"https://x.test/root","$defs":{"c":{"$id":"https://x.test/child","$dynamicAnchor":"Test","format":"ipv4"}},"oneOf":[{"$ref":"https://x.test/child"},{"$ref":"https://x.test/alias1"}]}
  let root_a2 =
    #|{"$schema":"https://x.test/meta","$id":"https://x.test/root","$defs":{"c":{"$id":"https://x.test/child","$dynamicAnchor":"Test","format":"ipv4"}},"oneOf":[{"$ref":"https://x.test/child"},{"$ref":"https://x.test/alias2"}]}
  let root_dyn =
    #|{"$schema":"https://x.test/meta","$id":"https://x.test/root","$defs":{"c":{"$id":"https://x.test/child","$dynamicAnchor":"Test","format":"ipv4"}},"$dynamicRef":"https://x.test/alias1#Test"}
  let rems : Map[String, String] = Map([
    ("https://x.test/meta", meta),
    ("https://x.test/alias1", child),
    ("https://x.test/alias2", child),
  ])
  for r in [root, root_a2] {
    let v = @moon-gbnf.Draft202012Validator::new(r, remotes=rems).unwrap()
    assert_false(v.is_valid("\"bad\""))
    assert_false(v.is_valid("\"127.0.0.1\""))
    let d = @moon-gbnf.SchemaDecoder::new(r, remotes=rems).unwrap()
    assert_false(d.matches("\"bad\""))
    assert_false(d.matches("\"127.0.0.1\""))
  }
  let v_dyn = @moon-gbnf.Draft202012Validator::new(root_dyn, remotes=rems).unwrap()
  assert_false(v_dyn.is_valid("\"bad\""))
  assert_true(v_dyn.is_valid("\"127.0.0.1\""))
  let d_dyn = @moon-gbnf.SchemaDecoder::new(root_dyn, remotes=rems).unwrap()
  assert_false(d_dyn.matches("\"bad\""))
  assert_true(d_dyn.matches("\"127.0.0.1\""))

  // Conflicting explicit dialect in unused root `$defs` must NEVER mutate a used remote's dialect
  let noval =
    #|{"$id":"https://x.test/noval","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true}}
  let rem_def =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","$id":"https://x.test/rem-def","$defs":{"c":{"$id":"https://x.test/child","type":"string"}}}
  let root_noval =
    #|{"$schema":"https://x.test/noval","$id":"https://x.test/root-noval","$defs":{"unused":{"$id":"https://x.test/child","type":"string"}},"$ref":"https://x.test/rem-def#/$defs/c"}
  let rems_iso : Map[String, String] = Map([
    ("https://x.test/noval", noval),
    ("https://x.test/rem-def", rem_def),
  ])
  let v_iso = @moon-gbnf.Draft202012Validator::new(root_noval, remotes=rems_iso).unwrap()
  assert_false(v_iso.is_valid("123"))
  assert_true(v_iso.is_valid("\"ok\""))
  let d_iso = @moon-gbnf.SchemaDecoder::new(root_noval, remotes=rems_iso).unwrap()
  assert_false(d_iso.matches("123"))
  assert_true(d_iso.matches("\"ok\""))
}

///|
test "adversarial R15-P0-01-Gemini & P2-01-Codex: reachable #/components/schemas and #/default strict format routing" {
  for
    s in [
      "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"components\":{\"schemas\":{\"Ip\":{\"type\":\"string\",\"format\":\"ipv4\"}}},\"$ref\":\"#/components/schemas/Ip\"}",
      "{\"default\":{\"type\":\"string\",\"format\":\"ipv4\"},\"$ref\":\"#/default\"}",
    ] {
    let d = @moon-gbnf.SchemaDecoder::new(
      s,
      format_assertion=true,
      canonical_layer1=true,
    ).unwrap()
    assert_eq(d.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
    assert_false(d.matches("\"bad\""))
    assert_true(d.matches("\"127.0.0.1\""))
  }
  let s_date =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","components":{"schemas":{"D":{"type":"string","format":"date"}}},"$ref":"#/components/schemas/D"}
  let d_date = @moon-gbnf.SchemaDecoder::new(
    s_date,
    format_assertion=true,
    canonical_layer1=true,
  ).unwrap()
  assert_eq(d_date.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_false(d_date.matches("\"2023-02-29\""))
  assert_true(d_date.matches("\"2024-02-29\""))
}

///|
test "adversarial R15-P1-01: conservative unresolved high-fanout refusal on 2045-char and 17-branch unions" {
  // 253-char key × 17 branches × 241 enums = 4097 combined fanout > 4032
  let kb253 = StringBuilder()
  for _i = 0; _i < 253; _i = _i + 1 {
    kb253.write_char('x')
  }
  let k253 = kb253.to_string()
  let s17 = StringBuilder()
  s17.write_string("{\"anyOf\":[")
  for b = 0; b < 17; b = b + 1 {
    if b > 0 {
      s17.write_char(',')
    }
    s17.write_string(
      "{\"type\":\"object\",\"properties\":{\"" + k253 + "\":{\"enum\":[",
    )
    for k = 0; k < 241; k = k + 1 {
      if k > 0 {
        s17.write_char(',')
      }
      s17.write_string((b * 241 + k).to_string())
    }
    s17.write_string(
      "]}},\"required\":[\"" + k253 + "\"],\"additionalProperties\":false}",
    )
  }
  s17.write_string("]}")
  assert_true(
    @moon-gbnf.compile_json_schema(s17.to_string())
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let d17 = @moon-gbnf.SchemaDecoder::new(
    s17.to_string(),
    canonical_layer1=true,
  ).unwrap()
  assert_true(d17.matches("{\"" + k253 + "\":0}"))

  // 2045-char key × 2 branches × 2048 enums = 4096 combined fanout > 4032
  let kb2045 = StringBuilder()
  for _i = 0; _i < 2045; _i = _i + 1 {
    kb2045.write_char('x')
  }
  let k2045 = kb2045.to_string()
  let e1 = StringBuilder()
  let e2 = StringBuilder()
  e1.write_char('[')
  e2.write_char('[')
  for i = 0; i < 2048; i = i + 1 {
    if i > 0 {
      e1.write_char(',')
      e2.write_char(',')
    }
    e1.write_string(i.to_string())
    e2.write_string((i + 2048).to_string())
  }
  e1.write_char(']')
  e2.write_char(']')
  let s2045 = "{\"anyOf\":[{\"type\":\"object\",\"properties\":{\"" +
    k2045 +
    "\":{\"enum\":" +
    e1.to_string() +
    "}},\"required\":[\"" +
    k2045 +
    "\"],\"additionalProperties\":false},{\"type\":\"object\",\"properties\":{\"" +
    k2045 +
    "\":{\"enum\":" +
    e2.to_string() +
    "}},\"required\":[\"" +
    k2045 +
    "\"],\"additionalProperties\":false}]}"
  assert_true(
    @moon-gbnf.compile_json_schema(s2045)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let d2045 = @moon-gbnf.SchemaDecoder::new(s2045, canonical_layer1=true).unwrap()
  assert_true(d2045.matches("{\"" + k2045 + "\":0}"))
}

///|
test "adversarial R15-P1-02..03: warm-cache PathTrie O(depth) bounded eviction & capture-free/charged EAlt restore" {
  // 1. Warm-cache sibling array probe stays O(depth) (no cubic hashing)
  let s_u = "{\"type\":\"array\",\"uniqueItems\":true}"
  let d_u = @moon-gbnf.SchemaDecoder::new(s_u).unwrap()
  let o128 = StringBuilder()
  let c128 = StringBuilder()
  for _i = 0; _i < 128; _i = _i + 1 {
    o128.write_char('[')
    c128.write_char(']')
  }
  let first = o128.to_string() + c128.to_string()
  let second = o128.to_string() + "0" + c128.to_string()
  assert_true(d_u.accept_str("[" + first + ","))
  assert_eq(d_u.allowed_token_ids(["<eos>", second + "]"], eos_token_id=0), [1])

  // 2. Capture-free EAlt with 4096 trailing groups runs with zero capture restore cost
  let alt_pat = StringBuilder()
  alt_pat.write_string("^(?:")
  for i = 0; i < 256; i = i + 1 {
    if i > 0 {
      alt_pat.write_char('|')
    }
    alt_pat.write_string("zz")
  }
  alt_pat.write_char(')')
  for _i = 0; _i < 4096; _i = _i + 1 {
    alt_pat.write_string("()")
  }
  assert_eq(@moon-gbnf.ecma_regex_matches(alt_pat.to_string(), "a"), Ok(false))

  // 3. Capturing EAlt charges capture restoration proportionally and hits step budget
  let cap_alt = StringBuilder()
  cap_alt.write_string("^(?:")
  for i = 0; i < 512; i = i + 1 {
    if i > 0 {
      cap_alt.write_char('|')
    }
    cap_alt.write_string("(zz)")
  }
  cap_alt.write_char(')')
  for _i = 0; _i < 4096; _i = _i + 1 {
    cap_alt.write_string("()")
  }
  assert_true(@moon-gbnf.ecma_regex_matches(cap_alt.to_string(), "a") is Err(_))
}

///|
test "adversarial R15-P1-04..05 & P2-02: unknown format-assertion error propagation, default-dialect definitions $id, direct shape diagnostics" {
  // 1. Unknown format under Format-Assertion vocabulary fails schema processing even inside not/anyOf/oneOf
  let meta =
    #|{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true,"https://json-schema.org/draft/2020-12/vocab/validation":true,"https://json-schema.org/draft/2020-12/vocab/format-assertion":true}}
  let rems : Map[String, String] = Map([("https://x.test/meta", meta)])
  for
    s in [
      "{\"$schema\":\"https://x.test/meta\",\"not\":{\"format\":\"unknown-vendor-123\"}}",
      "{\"$schema\":\"https://x.test/meta\",\"anyOf\":[{\"format\":\"unknown-vendor-123\"},true]}",
      "{\"$schema\":\"https://x.test/meta\",\"oneOf\":[{\"format\":\"unknown-vendor-123\"},true]}",
    ] {
    let v = @moon-gbnf.Draft202012Validator::new(s, remotes=rems).unwrap()
    assert_true(
      v.validate("\"abc\"")
      is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
    )
    let d = @moon-gbnf.SchemaDecoder::new(s, remotes=rems).unwrap()
    assert_false(d.matches("\"abc\""))
  }

  // 2. Explicit default Draft 2020-12 metaschema recognizes legacy `definitions` embedded $id (Appendix A)
  let s_def_id =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","$id":"https://x.test/root","$defs":{"r":{"const":0}},"definitions":{"x":{"$id":"https://x.test/child","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}},"$ref":"#/definitions/x"}
  let v_di = @moon-gbnf.Draft202012Validator::new(s_def_id).unwrap()
  assert_true(v_di.is_valid("1"))
  assert_false(v_di.is_valid("0"))
  let d_di = @moon-gbnf.SchemaDecoder::new(s_def_id).unwrap()
  assert_true(d_di.matches("1"))
  assert_false(d_di.matches("0"))

  // 3. Direct Layer 1 compilation enforces full shape diagnostics consistently with nested allOf
  for
    bad_direct in [
      "{\"type\":[\"string\",\"string\"]}", "{\"$schema\":42}", "{\"$anchor\":\"123bad\"}",
      "{\"$id\":\"https://x.test/x#frag\"}", "{\"title\":42}", "{\"examples\":42}",
      "{\"default\":{\"title\":42},\"$ref\":\"#/default\"}", "{\"default\":{\"title\":42},\"$ref\":\"#%2Fdefault\"}",
    ] {
    assert_true(
      @moon-gbnf.compile_json_schema(bad_direct)
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
  }
}

///|
test "adversarial R16: #%2F routing, 70x65x63/64 feasibility, ...schema# & alias definitions, 40-deep allOf, and enum preindex bounds" {
  // 1. Percent-encoded #%2F internal $ref routes strict format to Layer 2 and guards embedded $id in Layer 1
  for
    s_pct in [
      "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"components\":{\"schemas\":{\"Ip\":{\"type\":\"string\",\"format\":\"ipv4\"}}},\"$ref\":\"#%2Fcomponents%2Fschemas%2FIp\"}",
      "{\"default\":{\"type\":\"string\",\"format\":\"ipv4\"},\"$ref\":\"#%2Fdefault\"}",
    ] {
    let d_pct = @moon-gbnf.SchemaDecoder::new(
      s_pct,
      format_assertion=true,
      canonical_layer1=true,
    ).unwrap()
    assert_eq(d_pct.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
    assert_false(d_pct.matches("\"bad\""))
    assert_true(d_pct.matches("\"127.0.0.1\""))
  }
  let s_pct_emb =
    #|{"$id":"https://x.test/root","$defs":{"r":{"const":0}},"components":{"schemas":{"Child":{"$id":"https://x.test/child","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}}},"$ref":"#%2Fcomponents%2Fschemas%2FChild"}
  assert_true(
    @moon-gbnf.compile_json_schema(s_pct_emb)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 2. 70-char key × 65 branches × 63/64 enums (> 4032 safe cap) fail closed in Layer 1,
  //    while 70 × 65 × 60 (3900 <= 4032) still compiles cleanly and accepts without overflow.
  let kb70 = StringBuilder()
  for _i = 0; _i < 70; _i = _i + 1 {
    kb70.write_char('x')
  }
  let k70 = kb70.to_string()
  let build_fam = fn(branches : Int32, width : Int32) -> String {
    let b = StringBuilder()
    b.write_string("{\"anyOf\":[")
    for i = 0; i < branches; i = i + 1 {
      if i > 0 {
        b.write_char(',')
      }
      b.write_string(
        "{\"type\":\"object\",\"properties\":{\"" + k70 + "\":{\"enum\":[",
      )
      for k = 0; k < width; k = k + 1 {
        if k > 0 {
          b.write_char(',')
        }
        b.write_string((i * width + k).to_string())
      }
      b.write_string(
        "]}},\"required\":[\"" + k70 + "\"],\"additionalProperties\":false}",
      )
    }
    b.write_string("]}")
    b.to_string()
  }
  assert_true(
    @moon-gbnf.compile_json_schema(build_fam(65, 64))
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  assert_true(
    @moon-gbnf.compile_json_schema(build_fam(65, 63))
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let cg_ok = @moon-gbnf.compile_json_schema(build_fam(65, 60)).unwrap()
  let st_ok = @moon-gbnf.GrammarState::new(cg_ok)
  assert_true(st_ok.accept_str("{\"" + k70 + "\":0}"))
  assert_true(st_ok.is_complete())
  assert_false(st_ok.stack_limit_exceeded())

  // 3. Default metaschema with empty fragment (`...schema#`) & preloaded alias `definitions` embedded `$id`
  let s_frag_def =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema#","$id":"https://x.test/root","$defs":{"r":{"const":0}},"definitions":{"x":{"$id":"https://x.test/child","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}},"$ref":"#/definitions/x"}
  let v_fd = @moon-gbnf.Draft202012Validator::new(s_frag_def).unwrap()
  assert_true(v_fd.is_valid("1"))
  assert_false(v_fd.is_valid("0"))

  let child_defs =
    #|{"$id":"https://x.test/child","$defs":{"r":{"const":0}},"definitions":{"x":{"$id":"https://x.test/grand","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}},"$ref":"#/definitions/x"}
  let root_alias_defs = "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$id\":\"https://x.test/root\",\"$defs\":{\"c\":" +
    child_defs +
    "},\"oneOf\":[{\"$ref\":\"https://x.test/child\"},{\"$ref\":\"https://x.test/alias1\"}]}"
  let rems_defs : Map[String, String] = Map([
    ("https://x.test/alias1", child_defs),
  ])
  let v_ad = @moon-gbnf.Draft202012Validator::new(
    root_alias_defs,
    remotes=rems_defs,
  ).unwrap()
  assert_false(v_ad.is_valid("0"))
  assert_false(v_ad.is_valid("1"))

  // 4. 40-deep allOf wrapper around 100 $defs compiles in O(N) without step-budget blowup
  let defs100 = StringBuilder()
  defs100.write_string("{\"type\":\"string\",\"$defs\":{")
  for i = 0; i < 100; i = i + 1 {
    if i > 0 {
      defs100.write_char(',')
    }
    defs100.write_string("\"t" + i.to_string() + "\":{}")
  }
  defs100.write_string("}}")
  let mut wrapped = defs100.to_string()
  for _i = 0; _i < 40; _i = _i + 1 {
    wrapped = "{\"allOf\":[" + wrapped + "]}"
  }
  let cg_wrap = @moon-gbnf.compile_json_schema(wrapped).unwrap()
  assert_true(cg_wrap.matches("\"s\""))
  assert_false(cg_wrap.matches("123"))

  // 5. Large embedded fanout (depth 1024 × 512 $id children) initializes cleanly in O(D + K)
  let o1024 = StringBuilder()
  let c1024 = StringBuilder()
  for _i = 0; _i < 1024; _i = _i + 1 {
    o1024.write_string("{\"items\":")
    c1024.write_char('}')
  }
  let fan512 = StringBuilder()
  fan512.write_string("{\"anyOf\":[")
  for i = 0; i < 512; i = i + 1 {
    if i > 0 {
      fan512.write_char(',')
    }
    fan512.write_string(
      "{\"$id\":\"https://x.test/r16_" + i.to_string() + "\"}",
    )
  }
  fan512.write_string("]}")
  let s_fan1024 = o1024.to_string() + fan512.to_string() + c1024.to_string()
  let v_fan1024 = @moon-gbnf.Draft202012Validator::new(s_fan1024).unwrap()
  assert_true(v_fan1024.is_valid("[]"))
}

///|
test "adversarial R17: embedded-slot dialect consistency, conflicting-dialect fail-closed, bare root isolation, secondary 29x2x2048 corridor, linear multi-upgrade & 19 encoded $ref single-pass" {
  // 1. R17-P0-01 (bare root): remote parent with no-validation dialect embeds child $id: U;
  //    bare root embeds identical child at oneOf[0] and $refs U at oneOf[1] -> both agree!
  let meta_noval =
    #|{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true}}
  let child_str = "{\"$id\":\"https://x.test/child\",\"type\":\"string\"}"
  let parent_noval = "{\"$id\":\"https://x.test/parent\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"c\":" +
    child_str +
    "}}"
  let rems_p : Map[String, String] = Map([
    ("https://x.test/meta", meta_noval),
    ("https://x.test/parent", parent_noval),
  ])
  let bare_root = "{\"$id\":\"https://x.test/root\",\"oneOf\":[" +
    child_str +
    ",{\"$ref\":\"https://x.test/child\"}]}"
  let v_bare = @moon-gbnf.Draft202012Validator::new(bare_root, remotes=rems_p).unwrap()
  assert_false(v_bare.is_valid("false"))
  assert_false(v_bare.is_valid("123"))
  assert_false(v_bare.is_valid("\"ok\""))
  let d_bare = @moon-gbnf.SchemaDecoder::new(bare_root, remotes=rems_p).unwrap()
  assert_false(d_bare.matches("false"))
  assert_false(d_bare.matches("123"))
  assert_false(d_bare.matches("\"ok\""))

  // 2. R17-P0-01 (explicit conflicting dialects on canonical URI U):
  //    referencing ambiguous canonical URI U fails closed with InvalidSchema & blocks EOS.
  let expl_root = "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$id\":\"https://x.test/root\",\"oneOf\":[" +
    child_str +
    ",{\"$ref\":\"https://x.test/child\"}]}"
  let v_expl = @moon-gbnf.Draft202012Validator::new(expl_root, remotes=rems_p).unwrap()
  assert_true(
    v_expl.validate("false")
    is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
  )
  let d_expl = @moon-gbnf.SchemaDecoder::new(expl_root, remotes=rems_p).unwrap()
  assert_false(d_expl.matches("false"))
  assert_false(d_expl.matches("123"))

  // 3. R17-P2-01 (Gemini): bare top-level root omitting `$schema` must not inherit
  //    a conflicting non-default dialect from an unrelated remote sharing `$id`.
  let v_top_bare = @moon-gbnf.Draft202012Validator::new(
    child_str,
    remotes=rems_p,
  ).unwrap()
  assert_false(v_top_bare.is_valid("123"))
  assert_true(v_top_bare.is_valid("\"ok\""))

  // 4. R17-P1-01: secondary shared-prefix corridor (29-char key × 2 × 2048 + 3 competing 'a' branches)
  //    rejects statically in Layer 1, while 29 × 2 × 2000 + 3 'a' compiles and accepts.
  let build_sec = fn(len : Int32, width : Int32) -> String {
    let kb = StringBuilder()
    for _i = 0; _i < len; _i = _i + 1 {
      kb.write_char('x')
    }
    let key = kb.to_string()
    let b = StringBuilder()
    b.write_string("{\"anyOf\":[")
    for i = 0; i < 2; i = i + 1 {
      if i > 0 {
        b.write_char(',')
      }
      b.write_string(
        "{\"type\":\"object\",\"properties\":{\"" + key + "\":{\"enum\":[",
      )
      for k = 0; k < width; k = k + 1 {
        if k > 0 {
          b.write_char(',')
        }
        b.write_string((i * width + k).to_string())
      }
      b.write_string(
        "]}},\"required\":[\"" + key + "\"],\"additionalProperties\":false}",
      )
    }
    for i = 0; i < 3; i = i + 1 {
      b.write_string(
        ",{\"type\":\"object\",\"properties\":{\"a\":{\"enum\":[" +
        i.to_string() +
        "]}},\"required\":[\"a\"],\"additionalProperties\":false}",
      )
    }
    b.write_string("]}")
    b.to_string()
  }
  assert_true(
    @moon-gbnf.compile_json_schema(build_sec(29, 2048))
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  assert_true(
    @moon-gbnf.compile_json_schema(build_sec(28, 2048))
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let cg_sec_ok = @moon-gbnf.compile_json_schema(build_sec(29, 2000)).unwrap()
  let st_sec_ok = @moon-gbnf.GrammarState::new(cg_sec_ok)
  let k29 = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
  assert_true(st_sec_ok.accept_str("{\"" + k29 + "\":0}"))
  assert_true(st_sec_ok.is_complete())
  assert_false(st_sec_ok.stack_limit_exceeded())

  // 5. R17-P1-02: 1024 shared bare-to-explicit embedded `$id`s upgrade in O(N) via reverse index
  let defs_1024 = StringBuilder()
  defs_1024.write_char('{')
  for i = 0; i < 1024; i = i + 1 {
    if i > 0 {
      defs_1024.write_char(',')
    }
    defs_1024.write_string(
      "\"c" +
      i.to_string() +
      "\":{\"$id\":\"https://x.test/u" +
      i.to_string() +
      "\"}",
    )
  }
  defs_1024.write_char('}')
  let defs_str = defs_1024.to_string()
  let rem_1024 = "{\"$id\":\"https://x.test/p\",\"$defs\":" + defs_str + "}"
  let root_1024 = "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$id\":\"https://x.test/r\",\"$defs\":" +
    defs_str +
    "}"
  let v_1024 = @moon-gbnf.Draft202012Validator::new(
    root_1024,
    remotes=Map([("https://x.test/p", rem_1024)]),
  ).unwrap()
  assert_true(v_1024.is_valid("1"))

  // 6. R17-P2-01 (Codex): 19 distinct percent-encoded spellings of `#/$defs/target`
  //    (with 250 `$defs`) compile in true single-pass O(N) without step-budget exhaustion.
  let target_defs = StringBuilder()
  target_defs.write_string("{\"type\":\"string\",\"$defs\":{")
  for i = 0; i < 250; i = i + 1 {
    if i > 0 {
      target_defs.write_char(',')
    }
    target_defs.write_string("\"t" + i.to_string() + "\":{}")
  }
  target_defs.write_string("}}")
  let enc_refs = [
    "#/$defs/target", "#/$defs/%74arget", "#/$defs/t%61rget", "#/$defs/ta%72get",
    "#/$defs/tar%67et", "#/$defs/targ%65t", "#/$defs/targe%74", "#/$defs/%74%61rget",
    "#/$defs/%74a%72get", "#/$defs/%74ar%67et", "#/$defs/%74arg%65t", "#/$defs/%74arge%74",
    "#/$defs/t%61%72get", "#/$defs/t%61r%67et", "#/$defs/t%61rg%65t", "#/$defs/t%61rge%74",
    "#/%24defs/target", "#%2F$defs/target", "#%2F%24defs%2Ftarget",
  ]
  let enc_schema = StringBuilder()
  enc_schema.write_string(
    "{\"$defs\":{\"target\":" + target_defs.to_string() + "},\"allOf\":[",
  )
  for i = 0; i < enc_refs.length(); i = i + 1 {
    if i > 0 {
      enc_schema.write_char(',')
    }
    enc_schema.write_string("{\"$ref\":\"" + enc_refs[i] + "\"}")
  }
  enc_schema.write_string("]}")
  let cg_enc = @moon-gbnf.compile_json_schema(enc_schema.to_string()).unwrap()
  assert_true(cg_enc.matches("\"ok\""))
  assert_false(cg_enc.matches("123"))
}

///|
test "adversarial R18: self-contained default-dialect isolation, bare-first conflict detection, divergent 30-char & 257-alt/33-key corridors, nested 512-chain O(N) equality & overlapping #/default single-pass" {
  // 1. R18-P0-01 (self-contained single schema, no remotes): unused custom-dialect `$defs.p`
  //    must NEVER disable `allOf` embedded child's inherited default Draft 2020-12 dialect.
  let s_self =
    #|{"$id":"https://x.test/root","type":"boolean","allOf":[{"$id":"https://x.test/child","type":"string"}],"$defs":{"m":{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true}},"p":{"$id":"https://x.test/parent","$schema":"https://x.test/meta","$defs":{"c":{"$id":"https://x.test/child","type":"string"}}}}}
  let v_self = @moon-gbnf.Draft202012Validator::new(s_self).unwrap()
  assert_false(v_self.is_valid("false"))
  let d_self = @moon-gbnf.SchemaDecoder::new(s_self).unwrap()
  assert_false(d_self.matches("false"))
  assert_false(d_self.accept_str("false"))
  assert_false(d_self.is_complete())
  assert_eq(d_self.allowed_token_ids(["<eos>"], eos_token_id=0), [])
  let d_pos = @moon-gbnf.SchemaDecoder::new("{\"type\":\"boolean\"}").unwrap()
  assert_true(d_pos.accept_str("false"))
  assert_true(d_pos.is_complete())
  assert_eq(d_pos.allowed_token_ids(["<eos>"], eos_token_id=0), [0])

  // 2. R18-P0-01 (earlier different bare resource must NEVER conceal subsequent explicit dialect conflicts)
  let meta_noval =
    #|{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true}}
  let rems_conceal : Map[String, String] = Map([
    ("https://x.test/00-bare", "{\"$id\":\"https://x.test/u\",\"const\":999}"),
    ("https://x.test/meta", meta_noval),
    (
      "https://x.test/p-noval", "{\"$id\":\"https://x.test/p-noval\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"c\":{\"$id\":\"https://x.test/u\",\"type\":\"string\"}}}",
    ),
  ])
  let root_conceal =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","$id":"https://x.test/root","$defs":{"c":{"$id":"https://x.test/u","type":"string"}},"$ref":"https://x.test/u"}
  let v_con = @moon-gbnf.Draft202012Validator::new(
    root_conceal,
    remotes=rems_conceal,
  ).unwrap()
  assert_true(
    v_con.validate("false")
    is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
  )

  // 3. R18-P1-01 (Codex): 30-char shared prefix + divergent 'x'/'a' branches rejects statically
  let p30 = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
  let build_branch = fn(key : String, width : Int32, offset : Int32) -> String {
    let b = StringBuilder()
    b.write_string(
      "{\"type\":\"object\",\"properties\":{\"" + key + "\":{\"enum\":[",
    )
    for k = 0; k < width; k = k + 1 {
      if k > 0 {
        b.write_char(',')
      }
      b.write_string((offset + k).to_string())
    }
    b.write_string(
      "]}},\"required\":[\"" + key + "\"],\"additionalProperties\":false}",
    )
    b.to_string()
  }
  let s_div30 = "{\"anyOf\":[" +
    build_branch(p30 + "x", 2048, 0) +
    "," +
    build_branch(p30 + "x", 2048, 2048) +
    "," +
    build_branch(p30 + "a", 1, 0) +
    "," +
    build_branch(p30 + "a", 1, 1) +
    "," +
    build_branch(p30 + "a", 1, 2) +
    "]}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_div30)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let d_div30 = @moon-gbnf.SchemaDecoder::new(s_div30, canonical_layer1=true).unwrap()
  assert_true(d_div30.matches("{\"" + p30 + "x\":0}"))

  // 4. R18-P1-01 (Gemini): 255 consts + 2 × 2048 (high_arity_start) AND 33 competing keys + 2 × 2048 reject statically
  let s_hi257 = StringBuilder()
  s_hi257.write_string("{\"anyOf\":[")
  for i = 0; i < 255; i = i + 1 {
    s_hi257.write_string("{\"const\":" + i.to_string() + "},")
  }
  s_hi257.write_string(build_branch("x", 2048, 0))
  s_hi257.write_char(',')
  s_hi257.write_string(build_branch("x", 2048, 2048))
  s_hi257.write_string("]}")
  assert_true(
    @moon-gbnf.compile_json_schema(s_hi257.to_string())
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let keys33 = "abcdefghijklmnopqrstuvwxyzABCDEFG"
  let s_33k = StringBuilder()
  s_33k.write_string("{\"anyOf\":[")
  for i = 0; i < keys33.length(); i = i + 1 {
    let ch = keys33.unsafe_substring(start=i, end=i + 1)
    for j = 0; j < 3; j = j + 1 {
      s_33k.write_string(build_branch(ch, 1, j))
      s_33k.write_char(',')
    }
  }
  s_33k.write_string(build_branch("9", 2048, 0))
  s_33k.write_char(',')
  s_33k.write_string(build_branch("9", 2048, 2048))
  s_33k.write_string("]}")
  assert_true(
    @moon-gbnf.compile_json_schema(s_33k.to_string())
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 5. R18-P1-02: nested 512-deep shared bare-to-explicit `$id` chain upgrades in O(N) via peer_trie
  let n_open = StringBuilder()
  let n_close = StringBuilder()
  for i = 0; i < 512; i = i + 1 {
    n_open.write_string(
      "{\"$id\":\"https://x.test/n" + i.to_string() + "\",\"items\":",
    )
    n_close.write_char('}')
  }
  let chain512 = n_open.to_string() +
    "{\"type\":\"integer\"}" +
    n_close.to_string()
  let rem_chain = "{\"$id\":\"https://x.test/p-chain\",\"items\":" +
    chain512 +
    "}"
  let root_chain = "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$id\":\"https://x.test/r-chain\",\"items\":" +
    chain512 +
    "}"
  let v_chain = @moon-gbnf.Draft202012Validator::new(
    root_chain,
    remotes=Map([("https://x.test/p-chain", rem_chain)]),
  ).unwrap()
  assert_true(v_chain.is_valid("[]"))

  // 6. R18-P2-01 (Codex): 20 overlapping `#/default` non-schema-position `$ref`s validate in single-pass O(N)
  let defs250 = StringBuilder()
  defs250.write_string("{\"type\":\"string\",\"$defs\":{")
  for i = 0; i < 250; i = i + 1 {
    if i > 0 {
      defs250.write_char(',')
    }
    defs250.write_string("\"d" + i.to_string() + "\":{}")
  }
  defs250.write_string("}}")
  let mut def_nest = defs250.to_string()
  for _i = 0; _i < 19; _i = _i + 1 {
    def_nest = "{\"$defs\":{\"t\":" + def_nest + "}}"
  }
  let refs_ov = StringBuilder()
  refs_ov.write_string("[")
  let mut ptr_cur = "#/default"
  for i = 0; i < 20; i = i + 1 {
    if i > 0 {
      refs_ov.write_char(',')
      ptr_cur = ptr_cur + "/$defs/t"
    }
    refs_ov.write_string("{\"$ref\":\"" + ptr_cur + "\"}")
  }
  refs_ov.write_string("]")
  let s_ov = "{\"default\":" +
    def_nest +
    ",\"allOf\":" +
    refs_ov.to_string() +
    "}"
  let cg_ov = @moon-gbnf.compile_json_schema(s_ov).unwrap()
  assert_true(cg_ov.matches("\"ok\""))
  assert_false(cg_ov.matches("123"))
}

///|
test "adversarial R19: key-order-independent uniform default dialect, alias/bare-remote collision isolation, 3rd+ range & recursive-SCC Layer 1 overflow guards & conflicting-dialect O(N) chain" {
  let s_def = "https://json-schema.org/draft/2020-12/schema"
  let child_defs =
    #|{"$id":"https://x.test/child","$defs":{"r":{"const":0}},"definitions":{"x":{"$id":"https://x.test/g","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}},"$ref":"#/definitions/x"}
  let parent_def = "{\"$id\":\"https://x.test/par\",\"$schema\":\"" +
    s_def +
    "\",\"$defs\":{\"c\":" +
    child_defs +
    "}}"

  // 1. R19-P0-01: JSON key-order independence & uniform default Draft 2020-12 dialect
  let oneof_ord1 = "{\"$id\":\"https://x.test/root\",\"oneOf\":[" +
    child_defs +
    ",{\"$ref\":\"https://x.test/child\"}],\"$defs\":{\"parent\":" +
    parent_def +
    "}}"
  let oneof_ord2 = "{\"$id\":\"https://x.test/root\",\"$defs\":{\"parent\":" +
    parent_def +
    "},\"oneOf\":[" +
    child_defs +
    ",{\"$ref\":\"https://x.test/child\"}]}"
  for s in [oneof_ord1, oneof_ord2] {
    let v = @moon-gbnf.Draft202012Validator::new(s).unwrap()
    assert_false(v.is_valid("0"))
    assert_false(v.is_valid("1"))
    let d = @moon-gbnf.SchemaDecoder::new(s).unwrap()
    assert_false(d.matches("0"))
    assert_false(d.matches("1"))
  }
  let allof_ord1 = "{\"$id\":\"https://x.test/root\",\"allOf\":[" +
    child_defs +
    "],\"$defs\":{\"parent\":" +
    parent_def +
    "}}"
  let allof_ord2 = "{\"$id\":\"https://x.test/root\",\"$defs\":{\"parent\":" +
    parent_def +
    "},\"allOf\":[" +
    child_defs +
    "]}"
  for s in [allof_ord1, allof_ord2] {
    let v = @moon-gbnf.Draft202012Validator::new(s).unwrap()
    assert_false(v.is_valid("0"))
    assert_true(v.is_valid("1"))
    let d = @moon-gbnf.SchemaDecoder::new(s).unwrap()
    assert_false(d.matches("0"))
    assert_true(d.matches("1"))
  }
  let s_alias_uni = "{\"$id\":\"https://x.test/root\",\"oneOf\":[{\"$ref\":\"https://x.test/alias\"},{\"$ref\":\"https://x.test/child\"}],\"$defs\":{\"parent\":" +
    parent_def +
    "},\"allOf\":[{\"anyOf\":[" +
    child_defs +
    ",true]}]}"
  let v_au = @moon-gbnf.Draft202012Validator::new(
    s_alias_uni,
    remotes=Map([("https://x.test/alias", child_defs)]),
  ).unwrap()
  assert_false(v_au.is_valid("0"))
  assert_false(v_au.is_valid("1"))

  // 2. R19-P0-02 Part 1: retrieval-alias $ref, $dynamicRef, and explicit alias fail closed
  //    with InvalidSchema whenever the target's canonical URI is dialect-collided.
  let meta_noval =
    #|{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true}}
  let u_str =
    #|{"$id":"https://x.test/u","$dynamicAnchor":"meta","type":"string"}
  let p_noval = "{\"$id\":\"https://x.test/p-noval\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"c\":" +
    u_str +
    "}}"
  let u_expl_noval =
    #|{"$id":"https://x.test/u","$schema":"https://x.test/meta","$dynamicAnchor":"meta","type":"string"}
  let rems_alias : Map[String, String] = Map([
    ("https://x.test/00-bare", u_str),
    ("https://x.test/alias-noval", u_expl_noval),
    ("https://x.test/meta", meta_noval),
    ("https://x.test/p-noval", p_noval),
  ])
  for
    ref_kw_val in [
      ("\"$ref\"", "\"https://x.test/00-bare\""),
      ("\"$dynamicRef\"", "\"https://x.test/00-bare#meta\""),
      ("\"$ref\"", "\"https://x.test/alias-noval\""),
    ] {
    let root_a = "{\"$schema\":\"" +
      s_def +
      "\",\"$id\":\"https://x.test/root\",\"oneOf\":[" +
      u_str +
      ",{" +
      ref_kw_val.0 +
      ":" +
      ref_kw_val.1 +
      "}]}"
    let va = @moon-gbnf.Draft202012Validator::new(root_a, remotes=rems_alias).unwrap()
    assert_true(
      va.validate("false") is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
    )
    let da = @moon-gbnf.SchemaDecoder::new(root_a, remotes=rems_alias).unwrap()
    assert_false(da.matches("false"))
  }

  // 3. R19-P0-02 Part 2: bare remote parent (standalone OR aliased, in EITHER URI order)
  //    cannot have its embedded `allOf[0]` hijacked by an unrelated custom-dialect remote.
  let bare_parent = "{\"$id\":\"https://x.test/bp\",\"allOf\":[" + u_str + "]}"
  for
    pair in [
      ("https://x.test/00-bp", "https://x.test/01-p-noval"),
      ("https://x.test/01-bp", "https://x.test/00-p-noval"),
      ("https://x.test/bp", "https://x.test/01-p-noval"),
    ] {
    let rems_bp : Map[String, String] = Map([
      (pair.0, bare_parent),
      (pair.1, p_noval),
      ("https://x.test/meta", meta_noval),
    ])
    let root_bp = "{\"$schema\":\"" +
      s_def +
      "\",\"$id\":\"https://x.test/root\",\"oneOf\":[" +
      u_str +
      ",{\"$ref\":\"" +
      pair.0 +
      "\"}]}"
    let vbp = @moon-gbnf.Draft202012Validator::new(root_bp, remotes=rems_bp).unwrap()
    assert_false(vbp.is_valid("false"))
    assert_false(vbp.is_valid("\"ok\""))
    let dbp = @moon-gbnf.SchemaDecoder::new(root_bp, remotes=rems_bp).unwrap()
    assert_false(dbp.matches("false"))
    assert_false(dbp.matches("\"ok\""))
  }

  // 4. R19-P1-01a: 3rd+ non-literal character range ([1-2], [3-4], [5-6] + 2x2048 on v)
  //    rejects statically in Layer 1 raw-GBNF export.
  let build_range_branch = fn(
    lo : Int32,
    hi : Int32,
    v_width : Int32,
    v_off : Int32,
  ) -> String {
    let b = StringBuilder()
    b.write_string(
      "{\"type\":\"object\",\"properties\":{\"a\":{\"type\":\"integer\",\"minimum\":" +
      lo.to_string() +
      ",\"maximum\":" +
      hi.to_string() +
      "},\"v\":{\"enum\":[",
    )
    for k = 0; k < v_width; k = k + 1 {
      if k > 0 {
        b.write_char(',')
      }
      b.write_string((v_off + k).to_string())
    }
    b.write_string(
      "]}},\"required\":[\"a\",\"v\"],\"additionalProperties\":false}",
    )
    b.to_string()
  }
  let s_3range = "{\"anyOf\":[" +
    build_range_branch(1, 2, 1, 0) +
    "," +
    build_range_branch(1, 2, 1, 1) +
    "," +
    build_range_branch(1, 2, 1, 2) +
    "," +
    build_range_branch(3, 4, 1, 0) +
    "," +
    build_range_branch(3, 4, 1, 1) +
    "," +
    build_range_branch(3, 4, 1, 2) +
    "," +
    build_range_branch(5, 6, 2048, 0) +
    "," +
    build_range_branch(5, 6, 2048, 2048) +
    "]}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_3range)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 5. R19-P1-01b: recursive `$defs.node` wrapping divergent 35-char prefix + 2x2048
  //    rejects statically in Layer 1 raw-GBNF export.
  let e1 = StringBuilder()
  let e2 = StringBuilder()
  e1.write_string("{\"enum\":[")
  e2.write_string("{\"enum\":[")
  for k = 0; k < 2048; k = k + 1 {
    if k > 0 {
      e1.write_char(',')
      e2.write_char(',')
    }
    e1.write_string(k.to_string())
    e2.write_string((2048 + k).to_string())
  }
  e1.write_string("]}")
  e2.write_string("]}")
  let p35 = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
  let s_rec_div35 = "{\"$defs\":{\"e1\":" +
    e1.to_string() +
    ",\"e2\":" +
    e2.to_string() +
    ",\"node\":{\"anyOf\":[{\"type\":\"array\",\"items\":{\"$ref\":\"#/$defs/node\"}},{\"type\":\"object\",\"properties\":{\"" +
    p35 +
    "x\":{\"$ref\":\"#/$defs/e1\"}},\"required\":[\"" +
    p35 +
    "x\"],\"additionalProperties\":false},{\"type\":\"object\",\"properties\":{\"" +
    p35 +
    "x\":{\"$ref\":\"#/$defs/e2\"}},\"required\":[\"" +
    p35 +
    "x\"],\"additionalProperties\":false},{\"type\":\"object\",\"properties\":{\"" +
    p35 +
    "a\":{\"const\":0}},\"required\":[\"" +
    p35 +
    "a\"],\"additionalProperties\":false},{\"type\":\"object\",\"properties\":{\"" +
    p35 +
    "a\":{\"const\":1}},\"required\":[\"" +
    p35 +
    "a\"],\"additionalProperties\":false},{\"type\":\"object\",\"properties\":{\"" +
    p35 +
    "a\":{\"const\":2}},\"required\":[\"" +
    p35 +
    "a\"],\"additionalProperties\":false}]}},\"$ref\":\"#/$defs/node\"}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_rec_div35)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 6. R19-P2-01: 512-deep conflicting-dialect identical `$id` chain stays O(N) via peer_trie
  let co = StringBuilder()
  let cc = StringBuilder()
  for i = 0; i < 512; i = i + 1 {
    co.write_string(
      "{\"$id\":\"https://x.test/c" + i.to_string() + "\",\"items\":",
    )
    cc.write_char('}')
  }
  let conf_chain = co.to_string() + "{\"type\":\"integer\"}" + cc.to_string()
  let s_conf512 = "{\"$schema\":\"" +
    s_def +
    "\",\"$id\":\"https://x.test/r-conf\",\"items\":" +
    conf_chain +
    ",\"$defs\":{\"m\":" +
    meta_noval +
    ",\"p\":{\"$id\":\"https://x.test/p-conf\",\"$schema\":\"https://x.test/meta\",\"items\":" +
    conf_chain +
    "}}}"
  let vc = @moon-gbnf.Draft202012Validator::new(s_conf512).unwrap()
  assert_true(vc.is_valid("[]"))
}

///|
test "adversarial R20: bare-remote canonical collision & definitions parity, alias-rebind dialect tracking, nullable/recursive Layer 1 feasibility, ShapePtrTrie O(N) & char* helper" {
  let s_def = "https://json-schema.org/draft/2020-12/schema"
  let meta_noval =
    #|{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true}}
  let child_u =
    #|{"$id":"https://x.test/u","$dynamicAnchor":"n","type":"string"}
  let custom_p = "{\"$id\":\"https://x.test/p\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"c\":" +
    child_u +
    "}}"

  // 1. Codex R20-P0-01: bare remote local embedded child vs canonical `$ref`/`$dynamicRef`
  //    must fail closed with InvalidSchema & EOS=[] when an unused custom remote collides on U.
  for
    kw_ref in [
      ("\"$ref\"", "\"https://x.test/u\""),
      ("\"$dynamicRef\"", "\"https://x.test/u#n\""),
    ] {
    let bare_b = "{\"$id\":\"https://x.test/b\",\"oneOf\":[" +
      child_u +
      ",{" +
      kw_ref.0 +
      ":" +
      kw_ref.1 +
      "}]}"
    let root_b = "{\"$ref\":\"https://x.test/b\"}"
    // Without custom remote -> valid boolean rejection (false rejected)
    let v_ok = @moon-gbnf.Draft202012Validator::new(
      root_b,
      remotes=Map([("https://x.test/b", bare_b)]),
    ).unwrap()
    assert_false(v_ok.is_valid("false"))
    // With custom remote indexed first OR last -> InvalidSchema & EOS=[]
    for cust_uri in ["https://x.test/0", "https://x.test/z"] {
      let rems_c : Map[String, String] = Map([
        ("https://x.test/b", bare_b),
        ("https://x.test/meta", meta_noval),
        (cust_uri, custom_p),
      ])
      let v_c = @moon-gbnf.Draft202012Validator::new(root_b, remotes=rems_c).unwrap()
      assert_true(
        v_c.validate("false")
        is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
      )
      for fl2 in [false, true] {
        let d_c = @moon-gbnf.SchemaDecoder::new(
          root_b,
          remotes=rems_c,
          force_layer2=fl2,
        ).unwrap()
        assert_true(d_c.accept_str("0"))
        assert_false(d_c.is_complete())
        assert_eq(d_c.allowed_token_ids(["<eos>"], eos_token_id=0), [])
        d_c.reset()
        assert_false(d_c.accept_str("false"))
        assert_false(d_c.is_complete())
        assert_eq(d_c.allowed_token_ids(["<eos>"], eos_token_id=0), [])
      }
    }
  }

  // 2. Codex R20-P0-02: alias rebinding records `seen_dialects_by_uri[alias]` so a later
  //    different-schema registration at `A` under standard dialect fails closed regardless of URI order.
  for
    kw_ref in [
      ("\"$ref\"", "\"https://x.test/a\""),
      ("\"$dynamicRef\"", "\"https://x.test/a#n\""),
    ] {
    let root_a = "{\"$schema\":\"" +
      s_def +
      "\",\"$id\":\"https://x.test/root\",\"$defs\":{\"other\":{\"$id\":\"https://x.test/a\",\"$schema\":\"" +
      s_def +
      "\",\"type\":\"string\",\"$dynamicAnchor\":\"n\"}}," +
      kw_ref.0 +
      ":" +
      kw_ref.1 +
      "}"
    for cust_uri in ["https://x.test/0", "https://x.test/z"] {
      let rems_a : Map[String, String] = Map([
        ("https://x.test/a", child_u),
        ("https://x.test/meta", meta_noval),
        (cust_uri, custom_p),
      ])
      let v_a = @moon-gbnf.Draft202012Validator::new(root_a, remotes=rems_a).unwrap()
      assert_true(
        v_a.validate("false")
        is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
      )
      let d_a = @moon-gbnf.SchemaDecoder::new(root_a, remotes=rems_a).unwrap()
      assert_true(d_a.accept_str("0"))
      assert_false(d_a.is_complete())
      assert_eq(d_a.allowed_token_ids(["<eos>"], eos_token_id=0), [])
      d_a.reset()
      assert_false(d_a.accept_str("false"))
      assert_false(d_a.is_complete())
      assert_eq(d_a.allowed_token_ids(["<eos>"], eos_token_id=0), [])
    }
  }

  // 3. Gemini R20-P0-01: bare remote & bare root uniform Appendix A `definitions` parity
  //    (zero custom dialects, standalone remote, and non-default alias rebinding cleanup).
  let child_defs =
    #|{"$id":"https://x.test/child","$defs":{"r":{"const":0}},"definitions":{"x":{"$id":"https://x.test/g","$defs":{"r":{"const":1}},"$ref":"#/$defs/r"}},"$ref":"#/definitions/x"}
  let bp_defs = "{\"$id\":\"https://x.test/bp\",\"allOf\":[" + child_defs + "]}"
  let root_zero = "{\"$id\":\"https://x.test/root\",\"oneOf\":[" +
    child_defs +
    ",{\"$ref\":\"https://x.test/bp\"}]}"
  let v_z = @moon-gbnf.Draft202012Validator::new(
    root_zero,
    remotes=Map([("https://x.test/bp", bp_defs)]),
  ).unwrap()
  assert_false(v_z.is_valid("0"))
  assert_false(v_z.is_valid("1"))
  let d_z = @moon-gbnf.SchemaDecoder::new(
    root_zero,
    remotes=Map([("https://x.test/bp", bp_defs)]),
  ).unwrap()
  assert_false(d_z.matches("0"))
  assert_false(d_z.matches("1"))
  // Standalone bare remote matches bare root (`0=false, 1=true`)
  let v_sr = @moon-gbnf.Draft202012Validator::new(
    "{\"$ref\":\"https://x.test/only-rem\"}",
    remotes=Map([("https://x.test/only-rem", child_defs)]),
  ).unwrap()
  assert_false(v_sr.is_valid("0"))
  assert_true(v_sr.is_valid("1"))
  // Bare alias rebound to non-default custom dialect prunes stray `definitions` `$id`
  let root_nd = "{\"$schema\":\"https://x.test/meta\",\"$id\":\"https://x.test/root-nd\",\"$defs\":{\"c\":" +
    child_defs +
    "},\"$ref\":\"https://x.test/g\"}"
  let v_nd = @moon-gbnf.Draft202012Validator::new(
    root_nd,
    remotes=Map([
      ("https://x.test/meta", meta_noval),
      ("https://x.test/alias-nd", child_defs),
    ]),
  ).unwrap()
  assert_true(
    v_nd.validate("1") is Err(@moon-gbnf.Draft202012Error::UnresolvedRef(_)),
  )

  // 4. Codex R20-P1-01: 70-char key x 100 branches x 40 enums (4,100 w/ nullable ws)
  //    rejects statically in Layer 1, while 80 x 100 x 39 (4,000) compiles cleanly.
  let build_fam_len = fn(
    klen : Int32,
    branches : Int32,
    width : Int32,
  ) -> String {
    let kb = StringBuilder()
    for _i = 0; _i < klen; _i = _i + 1 {
      kb.write_char('x')
    }
    let key = kb.to_string()
    let b = StringBuilder()
    b.write_string("{\"anyOf\":[")
    for i = 0; i < branches; i = i + 1 {
      if i > 0 {
        b.write_char(',')
      }
      b.write_string(
        "{\"type\":\"object\",\"properties\":{\"" + key + "\":{\"enum\":[",
      )
      for k = 0; k < width; k = k + 1 {
        if k > 0 {
          b.write_char(',')
        }
        b.write_string((i * width + k).to_string())
      }
      b.write_string(
        "]}},\"required\":[\"" + key + "\"],\"additionalProperties\":false}",
      )
    }
    b.write_string("]}")
    b.to_string()
  }
  assert_true(
    @moon-gbnf.compile_json_schema(build_fam_len(70, 100, 40))
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let cg_39 = @moon-gbnf.compile_json_schema(build_fam_len(80, 100, 39)).unwrap()
  let k80 = StringBuilder()
  for _i = 0; _i < 80; _i = _i + 1 {
    k80.write_char('x')
  }
  assert_true(cg_39.matches("{\"" + k80.to_string() + "\":0}"))

  // 5. Gemini R20-P1-01: 820 x k70 x number (sequential nullable optionals = 4,100 stacks)
  //    rejects statically in Layer 1 and decodes cleanly via SchemaDecoder.
  let k70b = StringBuilder()
  for _i = 0; _i < 70; _i = _i + 1 {
    k70b.write_char('x')
  }
  let k70 = k70b.to_string()
  let nb = StringBuilder()
  nb.write_string("{\"$defs\":{\"n\":{\"type\":\"number\"}},\"anyOf\":[")
  for i = 0; i < 819; i = i + 1 {
    if i > 0 {
      nb.write_char(',')
    }
    nb.write_string(
      "{\"type\":\"object\",\"properties\":{\"" +
      k70 +
      "\":{\"$ref\":\"#/$defs/n\"}},\"required\":[\"" +
      k70 +
      "\"],\"additionalProperties\":false}",
    )
  }
  nb.write_string(
    ",{\"type\":\"object\",\"properties\":{\"" +
    k70 +
    "\":{\"$ref\":\"#/$defs/n\"},\"z\":{\"const\":9}},\"required\":[\"" +
    k70 +
    "\",\"z\"],\"additionalProperties\":false}]}",
  )
  let s_num820 = nb.to_string()
  assert_true(
    @moon-gbnf.compile_json_schema(s_num820)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let d_num820 = @moon-gbnf.SchemaDecoder::new(s_num820, canonical_layer1=true).unwrap()
  assert_true(d_num820.matches("{\"" + k70 + "\":1,\"z\":9}"))

  // 6. Codex R20-P1-02: 391-byte recursive branch multiplication rejects statically
  //    while benign tagged recursive binary tree compiles cleanly.
  let e32 = StringBuilder()
  e32.write_string("{\"enum\":[")
  for i = 0; i < 32; i = i + 1 {
    if i > 0 {
      e32.write_char(',')
    }
    e32.write_string(i.to_string())
  }
  e32.write_string("]}")
  let s_recmul = "{\"$defs\":{\"n\":{\"anyOf\":[{\"type\":\"object\",\"properties\":{\"x\":{\"$ref\":\"#/$defs/n\"},\"t\":{\"const\":0}},\"required\":[\"x\",\"t\"],\"additionalProperties\":false},{\"type\":\"object\",\"properties\":{\"x\":{\"$ref\":\"#/$defs/n\"},\"t\":{\"const\":1}},\"required\":[\"x\",\"t\"],\"additionalProperties\":false}," +
    e32.to_string() +
    "]}},\"$ref\":\"#/$defs/n\"}"
  assert_true(
    @moon-gbnf.compile_json_schema(s_recmul)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let s_tree =
    #|{"$defs":{"tree":{"anyOf":[{"type":"object","properties":{"kind":{"const":"leaf"},"v":{"type":"integer"}},"required":["kind","v"],"additionalProperties":false},{"type":"object","properties":{"kind":{"const":"bin"},"l":{"$ref":"#/$defs/tree"},"r":{"$ref":"#/$defs/tree"}},"required":["kind","l","r"],"additionalProperties":false}]}},"$ref":"#/$defs/tree"}
  let cg_tree = @moon-gbnf.compile_json_schema(s_tree).unwrap()
  assert_true(
    cg_tree.matches(
      "{\"kind\":\"bin\",\"l\":{\"kind\":\"leaf\",\"v\":1},\"r\":{\"kind\":\"leaf\",\"v\":2}}",
    ),
  )

  // 7. Codex R20-P2-01 & R20-P2-02: ShapePtrTrie O(N) long-key default & char* helper (2x2014 + string)
  let lk = StringBuilder()
  for _i = 0; _i < 1024; _i = _i + 1 {
    lk.write_char('k')
  }
  let lkey = lk.to_string()
  let d512 = StringBuilder()
  d512.write_string(
    "{\"default\":{\"" + lkey + "\":{\"type\":\"string\",\"$defs\":{",
  )
  for i = 0; i < 512; i = i + 1 {
    if i > 0 {
      d512.write_char(',')
    }
    d512.write_string("\"d" + i.to_string() + "\":{}")
  }
  d512.write_string("}}},\"$ref\":\"#/default/" + lkey + "\"}")
  let cg_lk = @moon-gbnf.compile_json_schema(d512.to_string()).unwrap()
  assert_true(cg_lk.matches("\"ok\""))

  let f2014 = build_fam_len(1, 2, 2014)
  let s_2014_str = f2014.unsafe_substring(start=0, end=f2014.length() - 2) +
    ",{\"type\":\"string\"}]}"
  let cg_2014s = @moon-gbnf.compile_json_schema(s_2014_str).unwrap()
  assert_true(cg_2014s.matches("{\"x\":0}"))
  assert_true(cg_2014s.matches("\"hi\""))
}

///|
test "adversarial R21: 2-phase registry isolation (all 5 P0s), exact string=3 & nested/bounded-regex Layer 1 feasibility, ShapePtrTrie pre-scan & disjoint numeric union controls" {
  let s_def = "https://json-schema.org/draft/2020-12/schema"
  let meta_noval =
    #|{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true}}
  let child_u =
    #|{"$id":"https://x.test/u","$dynamicAnchor":"n","type":"string"}
  let custom_p = "{\"$id\":\"https://x.test/p\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"c\":" +
    child_u +
    "}}"

  // 1. Gemini R21-P0-01 Variant A & B: live bare remote at retrieval alias whose canonical `$id`
  //    is claimed by a different-schema custom-dialect doc still enforces default-dialect collision
  //    and retains its own legitimate `definitions` children.
  for
    kw_ref in [
      ("\"$ref\"", "\"https://x.test/u\""),
      ("\"$dynamicRef\"", "\"https://x.test/u#n\""),
    ] {
    let bare_b = "{\"$id\":\"https://x.test/b\",\"oneOf\":[" +
      child_u +
      ",{" +
      kw_ref.0 +
      ":" +
      kw_ref.1 +
      "}]}"
    let root_r21a = "{\"$id\":\"https://x.test/b\",\"$schema\":\"https://x.test/meta\",\"$ref\":\"https://x.test/bare\"}"
    let rems_r21a : Map[String, String] = Map([
      ("https://x.test/bare", bare_b),
      ("https://x.test/meta", meta_noval),
      ("https://x.test/z", custom_p),
    ])
    let v_a = @moon-gbnf.Draft202012Validator::new(root_r21a, remotes=rems_r21a).unwrap()
    assert_true(
      v_a.validate("false")
      is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
    )
    let d_a = @moon-gbnf.SchemaDecoder::new(root_r21a, remotes=rems_r21a).unwrap()
    assert_true(d_a.accept_str("0"))
    assert_false(d_a.is_complete())
    assert_eq(d_a.allowed_token_ids(["<eos>"], eos_token_id=0), [])
  }
  let bare_b_defs =
    #|{"$id":"https://x.test/b","definitions":{"x":{"$id":"https://x.test/g","const":1}}}
  let root_r21b =
    #|{"$id":"https://x.test/b","$schema":"https://x.test/meta","$ref":"https://x.test/g"}
  let v_b = @moon-gbnf.Draft202012Validator::new(
    root_r21b,
    remotes=Map([
      ("https://x.test/bare", bare_b_defs),
      ("https://x.test/meta", meta_noval),
    ]),
  ).unwrap()
  assert_true(v_b.is_valid("1"))
  assert_false(v_b.is_valid("0"))

  // 2. Gemini R21-P0-02 Variant A & B: top-level live bare remote canonical & alias collisions
  //    are strictly URI-order independent (both `0` and `z` / `c` fail closed with InvalidSchema).
  let bare_u_diff =
    #|{"$id":"https://x.test/u","$comment":"diff","type":"string"}
  for cust_uri in ["https://x.test/0", "https://x.test/z"] {
    let rems_2a : Map[String, String] = Map([
      ("https://x.test/a", bare_u_diff),
      ("https://x.test/meta", meta_noval),
      (cust_uri, custom_p),
    ])
    let v_2a = @moon-gbnf.Draft202012Validator::new(
      "{\"oneOf\":[{\"$ref\":\"https://x.test/a\"},{\"$ref\":\"https://x.test/u\"}]}",
      remotes=rems_2a,
    ).unwrap()
    assert_true(
      v_2a.validate("false")
      is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
    )
  }
  let other_top_a =
    #|{"$id":"https://x.test/a","$comment":"diff","type":"string"}
  for other_uri in ["https://x.test/0", "https://x.test/c"] {
    let rems_2b : Map[String, String] = Map([
      ("https://x.test/a", child_u),
      ("https://x.test/meta", meta_noval),
      ("https://x.test/z", custom_p),
      (other_uri, other_top_a),
    ])
    let v_2b = @moon-gbnf.Draft202012Validator::new(
      "{\"$ref\":\"https://x.test/a\"}",
      remotes=rems_2b,
    ).unwrap()
    assert_true(
      v_2b.validate("false")
      is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
    )
  }

  // 3. Codex R21-P0-01: reused bare subtree `a -> q -> child` preserves descendant collision
  //    in BOTH `0` and `c` retrieval orderings.
  let q_sub = "{\"$id\":\"https://x.test/q\",\"allOf\":[" + child_u + "]}"
  let a_sub = "{\"$id\":\"https://x.test/a\",\"$defs\":{\"q\":" + q_sub + "}}"
  let b_sub = "{\"$id\":\"https://x.test/b\",\"oneOf\":[" +
    q_sub +
    ",{\"$ref\":\"https://x.test/u\"}]}"
  let p_sub = "{\"$id\":\"https://x.test/p\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"a\":" +
    a_sub +
    "}}"
  for a_uri in ["https://x.test/0", "https://x.test/c"] {
    let rems_sub : Map[String, String] = Map([
      (a_uri, a_sub),
      ("https://x.test/b", b_sub),
      ("https://x.test/p", p_sub),
      ("https://x.test/meta", meta_noval),
    ])
    let v_sub = @moon-gbnf.Draft202012Validator::new(
      "{\"$ref\":\"https://x.test/b\"}",
      remotes=rems_sub,
    ).unwrap()
    assert_true(
      v_sub.validate("false")
      is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
    )
    let d_sub = @moon-gbnf.SchemaDecoder::new(
      "{\"$ref\":\"https://x.test/b\"}",
      remotes=rems_sub,
    ).unwrap()
    assert_true(d_sub.accept_str("0"))
    assert_false(d_sub.is_complete())
    assert_eq(d_sub.allowed_token_ids(["<eos>"], eos_token_id=0), [])
  }

  // 4. Codex R21-P0-02 & Gemini R21-P0-03: bare alias of non-default `q` with legacy `definitions`
  //    never pollutes or displaces legitimate `G` (with or without explicit `$schema`).
  for with_s in [true, false] {
    let real_g = if with_s {
      "{\"$id\":\"https://x.test/g\",\"$schema\":\"" +
      s_def +
      "\",\"$dynamicAnchor\":\"n\",\"type\":\"string\"}"
    } else {
      "{\"$id\":\"https://x.test/g\",\"$dynamicAnchor\":\"n\",\"type\":\"string\"}"
    }
    let fake_g = if with_s {
      "{\"$id\":\"https://x.test/g\",\"$schema\":\"" +
      s_def +
      "\",\"$dynamicAnchor\":\"n\",\"type\":\"boolean\"}"
    } else {
      "{\"$id\":\"https://x.test/g\",\"$dynamicAnchor\":\"n\",\"type\":\"boolean\"}"
    }
    let q_def = "{\"$id\":\"https://x.test/u\",\"definitions\":{\"x\":" +
      fake_g +
      "}}"
    let p_def = "{\"$id\":\"https://x.test/p\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"q\":" +
      q_def +
      "}}"
    for q_uri in ["https://x.test/a", "https://x.test/z"] {
      let rems_g : Map[String, String] = Map([
        ("https://x.test/meta", meta_noval),
        ("https://x.test/g", real_g),
        ("https://x.test/p", p_def),
        (q_uri, q_def),
      ])
      let v_g = @moon-gbnf.Draft202012Validator::new(
        "{\"$ref\":\"https://x.test/g\"}",
        remotes=rems_g,
      ).unwrap()
      assert_false(v_g.is_valid("false"))
      assert_true(v_g.is_valid("\"ok\""))
    }
  }
  let child_defs_exp =
    #|{"$id":"https://x.test/child","definitions":{"x":{"$id":"https://x.test/g","$schema":"https://x.test/meta","type":"string"}}}
  let root_exp_nd = "{\"$schema\":\"https://x.test/meta\",\"$id\":\"https://x.test/r\",\"$defs\":{\"c\":" +
    child_defs_exp +
    "},\"$ref\":\"https://x.test/g\"}"
  let v_end = @moon-gbnf.Draft202012Validator::new(
    root_exp_nd,
    remotes=Map([
      ("https://x.test/meta", meta_noval),
      ("https://x.test/0", child_defs_exp),
    ]),
  ).unwrap()
  assert_true(
    v_end.validate("false")
    is Err(@moon-gbnf.Draft202012Error::UnresolvedRef(_)),
  )

  // 5. Gemini R21-P1-01 & Codex R21-P1-01: exact `string = 3` catches both 1,366 x k70 x string
  //    and 2-layer nested `nestStr(37, 37)` while keeping `nestStr(36, 36)` compiling cleanly.
  let k70b = StringBuilder()
  for _i = 0; _i < 70; _i = _i + 1 {
    k70b.write_char('x')
  }
  let k70 = k70b.to_string()
  let sb = StringBuilder()
  sb.write_string("{\"$defs\":{\"s\":{\"type\":\"string\"}},\"anyOf\":[")
  for i = 0; i < 1365; i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(
      "{\"type\":\"object\",\"properties\":{\"" +
      k70 +
      "\":{\"$ref\":\"#/$defs/s\"}},\"required\":[\"" +
      k70 +
      "\"],\"additionalProperties\":false}",
    )
  }
  sb.write_string(
    ",{\"type\":\"object\",\"properties\":{\"" +
    k70 +
    "\":{\"$ref\":\"#/$defs/s\"},\"z\":{\"const\":9}},\"required\":[\"" +
    k70 +
    "\",\"z\"],\"additionalProperties\":false}]}",
  )
  assert_true(
    @moon-gbnf.compile_json_schema(sb.to_string())
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let build_nest_str = fn(n : Int32) -> String {
    let build_layer = fn(val_schema : String) -> String {
      let b = StringBuilder()
      b.write_string("{\"anyOf\":[")
      for i = 0; i < n; i = i + 1 {
        if i > 0 {
          b.write_char(',')
        }
        b.write_string(
          "{\"type\":\"object\",\"properties\":{\"x\":" +
          val_schema +
          ",\"t\":{\"const\":" +
          i.to_string() +
          "}},\"required\":[\"x\",\"t\"],\"additionalProperties\":false}",
        )
      }
      b.write_string("]}")
      b.to_string()
    }
    let inner = build_layer("{\"type\":\"string\"}")
    let outer = build_layer("{\"$ref\":\"#/$defs/n\"}")
    "{\"$defs\":{\"n\":" +
    inner +
    "}," +
    outer.unsafe_substring(start=1, end=outer.length())
  }
  assert_true(
    @moon-gbnf.compile_json_schema(build_nest_str(37))
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let cg_36 = @moon-gbnf.compile_json_schema(build_nest_str(36)).unwrap()
  assert_true(cg_36.matches("{\"x\":{\"x\":\"a\",\"t\":35},\"t\":35}"))

  // 6. Codex R21-P1-02 & Gemini R21-P1-02: bounded regex repetitions (`^(?:a{1,350}){7}$`
  //    and `^(?:a1|a2|a3|a4|b{1,120}?){40}$`) reject statically in Layer 1.
  for
    pat in [
      "^(?:a{1,350}){7}$", "^(?:a{1,350}?){7}$", "^(?:a1|a2|a3|a4|b{1,120}?){40}$",
    ] {
    let s_pat = "{\"type\":\"string\",\"pattern\":\"" + pat + "\"}"
    assert_true(
      @moon-gbnf.compile_json_schema(s_pat)
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
  }

  // 7. Codex R21-P2-01 (percent-encoded `$ref` pre-scan O(N)) & R21-P2-02 (disjoint numeric unions)
  let sp = StringBuilder()
  sp.write_string(
    "{\"type\":\"string\",\"$defs\":{\"abcdefghijk\":{\"type\":\"string\",\"$defs\":{",
  )
  for i = 0; i < 256; i = i + 1 {
    if i > 0 {
      sp.write_char(',')
    }
    sp.write_string("\"d" + i.to_string() + "\":{}")
  }
  sp.write_string("}}")
  for i = 0; i < 64; i = i + 1 {
    let mut enc = ""
    let base = "abcdefghijk"
    for j = 0; j < 6; j = j + 1 {
      let ch = base.unsafe_substring(start=j, end=j + 1)
      if ((i >> j) & 1) == 1 {
        let code = ch.to_array()[0].to_int()
        let hi = "0123456789abcdef".unsafe_substring(
          start=code >> 4,
          end=(code >> 4) + 1,
        )
        let lo = "0123456789abcdef".unsafe_substring(
          start=code & 15,
          end=(code & 15) + 1,
        )
        enc = enc + "%" + hi + lo
      } else {
        enc = enc + ch
      }
    }
    enc = enc + "ghijk"
    sp.write_string(
      ",\"r" + i.to_string() + "\":{\"$ref\":\"#/$defs/" + enc + "\"}",
    )
  }
  sp.write_string("}}")
  let cg_sp = @moon-gbnf.compile_json_schema(sp.to_string()).unwrap()
  assert_true(cg_sp.matches("\"ok\""))

  for extra_t in ["number", "integer", "string", "boolean"] {
    let b = StringBuilder()
    b.write_string("{\"anyOf\":[")
    for i = 0; i < 2; i = i + 1 {
      if i > 0 {
        b.write_char(',')
      }
      b.write_string("{\"type\":\"object\",\"properties\":{\"x\":{\"enum\":[")
      for k = 0; k < 2014; k = k + 1 {
        if k > 0 {
          b.write_char(',')
        }
        b.write_string((i * 2014 + k).to_string())
      }
      b.write_string("]}},\"required\":[\"x\"],\"additionalProperties\":false}")
    }
    b.write_string(",{\"type\":\"" + extra_t + "\"}]}")
    let cg_disj = @moon-gbnf.compile_json_schema(b.to_string()).unwrap()
    assert_true(cg_disj.matches("{\"x\":0}"))
  }
}

///|
test "adversarial R22: frozen Phase-1 snapshot & canonical-base identity (all 4 P0s), overlapping/trailing/variable-length Layer 1 feasibility (all 4 P1s), benign regex controls & zero-alloc dangling pointer" {
  let meta_noval =
    #|{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true}}

  // 1. Gemini R22-P0-01 Variant A (pure $defs): frozen Phase-1 snapshot prevents
  //    earlier Phase-2 bare remote mutations from flipping later Phase-2 alias matching.
  let c_doc = "{\"$id\":\"https://x.test/c\",\"type\":\"string\"}"
  let u_doc = "{\"$id\":\"https://x.test/u\",\"$defs\":{\"c\":" + c_doc + "}}"
  let p_doc = "{\"$id\":\"https://x.test/p\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"u\":" +
    u_doc +
    "}}"
  let b_doc = "{\"$id\":\"https://x.test/b\",\"$defs\":{\"u2\":{\"$id\":\"https://x.test/u\",\"type\":\"number\"}}}"
  let root_1a = "{\"$ref\":\"https://x.test/c\"}"
  for b_uri in ["https://x.test/b", "https://x.test/z"] {
    let rems : Map[String, String] = Map([
      ("https://x.test/meta", meta_noval),
      ("https://x.test/p", p_doc),
      ("https://x.test/u", u_doc),
      (b_uri, b_doc),
    ])
    let v = @moon-gbnf.Draft202012Validator::new(root_1a, remotes=rems).unwrap()
    assert_true(v.is_valid("false"))
    let d = @moon-gbnf.SchemaDecoder::new(root_1a, remotes=rems).unwrap()
    assert_true(d.matches("false"))
  }

  // 1b. Gemini R22-P0-01 Variant B (definitions): alias match never indexes `definitions`
  //     regardless of whether colliding Phase-2 bare remote sorts before or after `a_uri`.
  let u_def = "{\"$id\":\"https://x.test/u\",\"definitions\":{\"x\":{\"$id\":\"https://x.test/g\",\"const\":1}}}"
  let p_def = "{\"$id\":\"https://x.test/p\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"u\":" +
    u_def +
    "}}"
  let root_1b = "{\"$ref\":\"https://x.test/g\"}"
  for a_uri in ["https://x.test/0", "https://x.test/z"] {
    let rems : Map[String, String] = Map([
      ("https://x.test/meta", meta_noval),
      ("https://x.test/p", p_def),
      ("https://x.test/b", b_doc),
      (a_uri, u_def),
    ])
    let v = @moon-gbnf.Draft202012Validator::new(root_1b, remotes=rems).unwrap()
    assert_true(
      v.validate("1") is Err(@moon-gbnf.Draft202012Error::UnresolvedRef(_)),
    )
  }

  // 2. Gemini R22-P0-02: Phase-1 same-dialect `collided_uris` excluded from `phase1_eligible`
  //    so Phase-2 bare remote produces identical InvalidSchema in both P1/P2 orders.
  let u1 = "{\"$id\":\"https://x.test/u\",\"type\":\"string\"}"
  let u2 = "{\"$id\":\"https://x.test/u\",\"type\":\"number\"}"
  let p1 = "{\"$id\":\"https://x.test/p1\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"u\":" +
    u1 +
    "}}"
  let p2 = "{\"$id\":\"https://x.test/p2\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"u\":" +
    u2 +
    "}}"
  let root_2 = "{\"$ref\":\"https://x.test/u\"}"
  for
    pair in [
      ("https://x.test/1", "https://x.test/2"),
      ("https://x.test/2", "https://x.test/1"),
    ] {
    let rems : Map[String, String] = Map([
      ("https://x.test/meta", meta_noval),
      (pair.0, p1),
      (pair.1, p2),
      ("https://x.test/b", u2),
    ])
    let v = @moon-gbnf.Draft202012Validator::new(root_2, remotes=rems).unwrap()
    assert_true(
      v.validate("false") is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
    )
    let d = @moon-gbnf.SchemaDecoder::new(root_2, remotes=rems).unwrap()
    assert_true(d.accept_str("0"))
    assert_false(d.is_complete())
    assert_eq(d.allowed_token_ids(["<eos>"], eos_token_id=0), [])
  }

  // 3. Codex R22-P0-01: Phase-2 bare remote never aliases a resource created in Phase 2.
  let child_3 = "{\"$id\":\"https://x.test/u\",\"type\":\"string\"}"
  let b_3 = "{\"$defs\":{\"p\":{\"$id\":\"https://x.test/p\",\"$schema\":\"https://x.test/meta\",\"$defs\":{\"child\":" +
    child_3 +
    "}}}}"
  let root_3 = "{\"$ref\":\"https://x.test/u\"}"
  for key in ["a", "z"] {
    let rems : Map[String, String] = Map([
      ("https://x.test/meta", meta_noval),
      ("https://x.test/b", b_3),
      ("https://x.test/" + key, child_3),
    ])
    let v = @moon-gbnf.Draft202012Validator::new(root_3, remotes=rems).unwrap()
    assert_true(
      v.validate("false") is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
    )
    for force_l2 in [false, true] {
      let d = @moon-gbnf.SchemaDecoder::new(
        root_3,
        remotes=rems,
        force_layer2=force_l2,
      ).unwrap()
      assert_true(d.accept_str("0"))
      assert_false(d.is_complete())
      assert_eq(d.allowed_token_ids(["<eos>"], eos_token_id=0), [])
    }
  }

  // 4. Codex R22-P0-02: Equal JSON schemas with different canonical bases are never reused.
  let rel_4 = "{\"$id\":\"d/\",\"$ref\":\"v\"}"
  let w_4 = "{\"$id\":\"https://x.test/w\",\"allOf\":[" + rel_4 + "]}"
  let root_4 = "{\"$ref\":\"https://x.test/w\"}"
  for key in ["aa", "zz"] {
    let rems : Map[String, String] = Map([
      ("https://x.test/" + key, w_4),
      ("https://x.test/d/", rel_4),
      ("https://x.test/d/v", "{\"type\":\"string\"}"),
      ("https://x.test/d/d/v", "{\"type\":\"boolean\"}"),
    ])
    let v = @moon-gbnf.Draft202012Validator::new(root_4, remotes=rems).unwrap()
    assert_true(v.is_valid("\"ok\""))
    assert_false(v.is_valid("false"))
    let d = @moon-gbnf.SchemaDecoder::new(root_4, remotes=rems).unwrap()
    assert_true(d.matches("\"ok\""))
    assert_false(d.matches("false"))
    d.reset()
    assert_false(d.accept_str("false"))
    assert_false(d.is_complete())
    assert_eq(d.allowed_token_ids(["<eos>"], eos_token_id=0), [])
  }

  // 5. Gemini R22-P1-01: Overlapping cyclic nullable prefixes (`format:email`,
  //    unanchored `pattern:"a"`) and large trailing-nullable alternations reject in Layer 1.
  let build_k70_union = fn(n : Int32, val_schema : String) -> String {
    let k70 = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
    let b = StringBuilder()
    b.write_string("{\"anyOf\":[")
    for i = 0; i < n; i = i + 1 {
      if i > 0 {
        b.write_char(',')
      }
      b.write_string(
        "{\"type\":\"object\",\"properties\":{\"" +
        k70 +
        "\":" +
        val_schema +
        ",\"z\":{\"const\":" +
        i.to_string() +
        "}},\"required\":[\"" +
        k70 +
        "\",\"z\"],\"additionalProperties\":false}",
      )
    }
    b.write_string("]}")
    b.to_string()
  }
  assert_true(
    @moon-gbnf.compile_json_schema(
      build_k70_union(1050, "{\"type\":\"string\",\"format\":\"email\"}"),
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  let build_nest_email = fn(n : Int32) -> String {
    let build_layer = fn(val_schema : String) -> String {
      let b = StringBuilder()
      b.write_string("{\"anyOf\":[")
      for i = 0; i < n; i = i + 1 {
        if i > 0 {
          b.write_char(',')
        }
        b.write_string(
          "{\"type\":\"object\",\"properties\":{\"x\":" +
          val_schema +
          ",\"t\":{\"const\":" +
          i.to_string() +
          "}},\"required\":[\"x\",\"t\"],\"additionalProperties\":false}",
        )
      }
      b.write_string("]}")
      b.to_string()
    }
    let inner = build_layer("{\"type\":\"string\",\"format\":\"email\"}")
    let outer = build_layer("{\"$ref\":\"#/$defs/n\"}")
    "{\"$defs\":{\"n\":" +
    inner +
    "}," +
    outer.unsafe_substring(start=1, end=outer.length())
  }
  // Verify exact feasibility rejection reason (not compiler step budget) on nestEmail(40) & 600×k70×pattern:"a"
  match @moon-gbnf.compile_json_schema(build_nest_email(40)) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("safe active-stack threshold"))
    _ =>
      abort("expected safe active-stack threshold rejection on nestEmail(40)")
  }
  match
    @moon-gbnf.compile_json_schema(
      build_k70_union(600, "{\"type\":\"string\",\"pattern\":\"a\"}"),
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("safe active-stack threshold"))
    _ =>
      abort(
        "expected safe active-stack threshold rejection on 600×k70×pattern:a",
      )
  }
  let tail_pat = StringBuilder()
  tail_pat.write_string("^(?:x|a(?:")
  for i = 0; i <= 1025; i = i + 1 {
    if i > 0 {
      tail_pat.write_char('|')
    }
    tail_pat.write_string("b" + i.to_string())
  }
  tail_pat.write_string(")?)(?:")
  for i = 0; i <= 1025; i = i + 1 {
    if i > 0 {
      tail_pat.write_char('|')
    }
    tail_pat.write_string("b" + i.to_string())
  }
  tail_pat.write_string(")$")
  assert_true(
    @moon-gbnf.compile_json_schema(
      "{\"type\":\"string\",\"pattern\":\"" + tail_pat.to_string() + "\"}",
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 6. Gemini R22-P1-02, Codex R22-P1-01 & Codex R22-P1-02: unrolled, optional-outer,
  //    2-alt wrapped, cnt=2 inner-fanout, prefix-char, and union-enclosed repetitions.
  for
    pat in [
      "^a{1,350}a{1,350}a{1,350}a{1,350}a{1,350}a{1,350}a{1,350}$", "^(?:a{1,350}){1,7}$",
      "^(?:z|(?:a{1,350}){7})$", "^(?:z|(?:a1|a2|a3|a4|b{1,120}?){40})$", "^(?:(?:a|a1|a2){1,700}){2}$",
      "^\\\\na{1,350}a{1,350}a{1,350}a{1,350}a{1,350}a{1,350}a{1,350}$",
    ] {
    assert_true(
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"string\",\"pattern\":\"" + pat + "\"}",
      )
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
  }
  assert_true(
    @moon-gbnf.compile_json_schema(
      build_k70_union(
        42, "{\"type\":\"string\",\"pattern\":\"^(?:a{1,8}){8}$\"}",
      ),
    )
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 7. Gemini R22-P2-01, Codex R22-P2-01 & Codex R22-P2-02: benign bounded regex
  //    controls compile cleanly & dangling 65,537-slash `$ref` allocates 0 trie nodes.
  let cg_delim = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:(?:foo|bar|baz|qux){1,10}-){3}end$\"}",
  ).unwrap()
  assert_true(cg_delim.matches("\"foo-bar-baz-end\""))
  let cg_9x8 = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:a{1,9}){8}$\"}",
  ).unwrap()
  assert_true(cg_9x8.matches("\"aaaaaaaaaaaa\""))
  let cg_8_72 = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^a{8,72}$\"}",
  ).unwrap()
  assert_true(cg_8_72.matches("\"aaaaaaaa\""))

  let slashes = StringBuilder()
  slashes.write_string("{\"type\":\"string\",\"$defs\":{\"foo\":{\"$ref\":\"#")
  for _i = 0; _i < 65537; _i = _i + 1 {
    slashes.write_char('/')
  }
  slashes.write_string("\"}}}")
  let cg_dangling = @moon-gbnf.compile_json_schema(slashes.to_string()).unwrap()
  assert_true(cg_dangling.matches("\"ok\""))
}

///|
test "adversarial R23: vocab-gated indexing, unified embedded vocab fallback, canonical-only enum_cache, cyclic-prefix & escape-prefix feasibility, and benign (a{1,99}b){22}" {
  // 1. Codex R23-P0-01: Disabled Applicator keyword (`not`) under `meta/core`
  //    must NOT register an embedded `$id` or contaminate Phase-1 alias eligibility.
  let u_core = "https://x.test/u"
  let child_core = "{\"$id\":\"https://x.test/u\",\"type\":\"string\"}"
  let rems_core : Map[String, String] = Map([(u_core, child_core)])
  for
    root_s in [
      "{\"$schema\":\"https://json-schema.org/draft/2020-12/meta/core\",\"$ref\":\"https://x.test/u\",\"not\":" +
      child_core +
      "}",
      "{\"$schema\":\"https://json-schema.org/draft/2020-12/meta/core\",\"$ref\":\"https://x.test/u\"}",
      "{\"$schema\":\"https://json-schema.org/draft/2020-12/meta/core\",\"$ref\":\"https://x.test/u\",\"x\":" +
      child_core +
      "}",
    ] {
    let v = @moon-gbnf.Draft202012Validator::new(root_s, remotes=rems_core).unwrap()
    assert_false(v.is_valid("false"))
    assert_true(v.is_valid("\"ok\""))
    for force_l2 in [false, true] {
      let d = @moon-gbnf.SchemaDecoder::new(
        root_s,
        remotes=rems_core,
        force_layer2=force_l2,
      ).unwrap()
      assert_false(d.matches("false"))
      assert_true(d.matches("\"ok\""))
      d.reset()
      let _ = d.accept_str("false")
      assert_false(d.is_complete())
      assert_eq(d.allowed_token_ids(["<eos>"], eos_token_id=0), [])
    }
  }

  // 2. Codex R23-P0-02: Embedded resource declaring its own `$schema` (without
  //    `$vocabulary`) uses uniform default_vocab_config across allOf/anyOf/$ref
  //    and across Draft202012Validator, default SchemaDecoder, and force_layer2.
  let m_uri = "https://x.test/meta"
  let child_m = "{\"$id\":\"https://x.test/u\",\"$schema\":\"https://x.test/meta\",\"type\":\"string\"}"
  let rems_m : Map[String, String] = Map([
    (
      m_uri, "{\"$id\":\"https://x.test/meta\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\"}",
    ),
  ])
  for
    root_m in [
      "{\"$schema\":\"https://json-schema.org/draft/2020-12/meta/applicator\",\"allOf\":[" +
      child_m +
      "]}",
      "{\"$schema\":\"https://json-schema.org/draft/2020-12/meta/applicator\",\"anyOf\":[" +
      child_m +
      "]}",
      "{\"$schema\":\"https://json-schema.org/draft/2020-12/meta/applicator\",\"$defs\":{\"c\":" +
      child_m +
      "},\"$ref\":\"https://x.test/u\"}",
    ] {
    let v = @moon-gbnf.Draft202012Validator::new(root_m, remotes=rems_m).unwrap()
    assert_false(v.is_valid("false"))
    assert_true(v.is_valid("\"ok\""))
    for force_l2 in [false, true] {
      let d = @moon-gbnf.SchemaDecoder::new(
        root_m,
        remotes=rems_m,
        force_layer2=force_l2,
      ).unwrap()
      assert_false(d.matches("false"))
      assert_true(d.matches("\"ok\""))
      d.reset()
      let _ = d.accept_str("false")
      assert_false(d.is_complete())
      assert_eq(d.allowed_token_ids(["<eos>"], eos_token_id=0), [])
    }
  }

  // 3. Gemini R23-P0-01: Cross-document `enum_cache` poisoning (both embedded `$id`
  //    and empty-fragment retrieval alias variants) prevented by canonical-only preindexing.
  let doc1_enum =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","$id":"https://x.test/a","$defs":{"c":{"$id":"https://x.test/c","properties":{"x":{"enum":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15]}}}}}
  let filler = StringBuilder()
  for i = 0; i < 512; i = i + 1 {
    if i > 0 {
      filler.write_char(',')
    }
    filler.write_string(
      "\"f" +
      i.to_string() +
      "\":{\"enum\":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15]}",
    )
  }
  let doc2_enum = "{\"$id\":\"https://x.test/other\",\"$defs\":{\"c\":{\"$id\":\"https://x.test/any\",\"properties\":{\"x\":{\"enum\":[100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115]}},\"$defs\":{" +
    filler.to_string() +
    "}}}}"
  let rems_enum_a : Map[String, String] = Map([
    ("https://x.test/z", doc1_enum),
    ("https://x.test/a", doc2_enum),
  ])
  let root_enum_a = "{\"$ref\":\"https://x.test/c\"}"
  let v_ea = @moon-gbnf.Draft202012Validator::new(
    root_enum_a,
    remotes=rems_enum_a,
  ).unwrap()
  assert_true(v_ea.is_valid("{\"x\":0}"))
  assert_false(v_ea.is_valid("{\"x\":100}"))
  let d_ea = @moon-gbnf.SchemaDecoder::new(root_enum_a, remotes=rems_enum_a).unwrap()
  assert_true(d_ea.matches("{\"x\":0}"))
  assert_false(d_ea.matches("{\"x\":100}"))

  // Variant B: empty-fragment retrieval alias ("a#" vs "a") without embedded $id
  let doc1_frag =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","$id":"https://x.test/u","properties":{"x":{"enum":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15]}}}
  let doc2_frag = "{\"$id\":\"https://x.test/v\",\"properties\":{\"x\":{\"enum\":[100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115]}},\"$defs\":{" +
    filler.to_string() +
    "}}"
  let rems_enum_b : Map[String, String] = Map([
    ("https://x.test/a#", doc1_frag),
    ("https://x.test/a", doc2_frag),
  ])
  let root_enum_b = "{\"$ref\":\"https://x.test/u\"}"
  let v_eb = @moon-gbnf.Draft202012Validator::new(
    root_enum_b,
    remotes=rems_enum_b,
  ).unwrap()
  assert_true(v_eb.is_valid("{\"x\":0}"))
  assert_false(v_eb.is_valid("{\"x\":100}"))
  let d_eb = @moon-gbnf.SchemaDecoder::new(root_enum_b, remotes=rems_enum_b).unwrap()
  assert_true(d_eb.matches("{\"x\":0}"))
  assert_false(d_eb.matches("{\"x\":100}"))

  // 4. Codex R23-P1-01: Cyclic prefix multiplying fixed-length / union suffixes
  match
    @moon-gbnf.compile_json_schema(
      "{\"type\":\"string\",\"pattern\":\"^a*?(?:a{64}){32}$\"}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("safe active-stack threshold"))
    _ =>
      abort(
        "expected safe active-stack threshold rejection on ^a*?(?:a{64}){32}$",
      )
  }
  match
    @moon-gbnf.compile_json_schema(
      "{\"anyOf\":[{\"type\":\"string\",\"pattern\":\"^a*?a{1,700}$\"},{\"type\":\"string\",\"pattern\":\"^a*?a{1,701}$\"},{\"type\":\"string\",\"pattern\":\"^a*?a{1,702}$\"}]}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("safe active-stack threshold"))
    _ =>
      abort(
        "expected safe active-stack threshold rejection on 3-branch a*?a{1,70x}",
      )
  }

  // 5. Gemini R23-P1-01: Control-escape prefixes (`\n\n\n`, `\t\t\t`, `^(?:z|\n\n...)`)
  for
    pat in [
      "^\\\\n\\\\n\\\\n(?:a{1,350}){7}$", "^\\\\t\\\\t\\\\t(?:a{1,350}){7}$", "^(?:z|\\\\n\\\\n\\\\n(?:a{1,350}){7})$",
    ] {
    match
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"string\",\"pattern\":\"" + pat + "\"}",
      ) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
        assert_true(msg.contains("safe active-stack threshold"))
      _ => abort("expected safe active-stack threshold rejection on " + pat)
    }
  }
  let esc_tail = StringBuilder()
  esc_tail.write_string("^\\\\n\\\\n(?:y|a(?:")
  for i = 0; i <= 1024; i = i + 1 {
    if i > 0 {
      esc_tail.write_char('|')
    }
    esc_tail.write_string("b" + i.to_string())
  }
  esc_tail.write_string(")?)(?:")
  for i = 0; i <= 1024; i = i + 1 {
    if i > 0 {
      esc_tail.write_char('|')
    }
    esc_tail.write_string("b" + i.to_string())
  }
  esc_tail.write_string(")$")
  for
    p in [
      esc_tail.to_string(),
      "^(?:z|" +
      esc_tail
      .to_string()
      .unsafe_substring(start=1, end=esc_tail.to_string().length() - 1) +
      ")$",
    ] {
    match
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"string\",\"pattern\":\"" + p + "\"}",
      ) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
        assert_true(msg.contains("safe active-stack threshold"))
      _ =>
        abort(
          "expected safe active-stack threshold rejection on escape-prefixed tail",
        )
    }
  }

  // 6. Codex R23-P2-01: Benign delimited repetition `^(?:a{1,99}b){22}$` compiles cleanly
  let cg_99b = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:a{1,99}b){22}$\"}",
  ).unwrap()
  assert_true(
    cg_99b.matches("\"abababababababababababababababababababababab\""),
  )
  let cg_99x = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:a{1,99}x){22}$\"}",
  ).unwrap()
  assert_true(
    cg_99x.matches("\"axaxaxaxaxaxaxaxaxaxaxaxaxaxaxaxaxaxaxaxaxax\""),
  )
}

///|
test "adversarial R24: bundled & colliding metaschema vocab parity (R24-P0-01), real-escape & nullable-delimiter feasibility (R24-P1-01/02), direct-export dialect gate & non-ASCII delimiter (R24-P2-01)" {
  // 1. Codex R24-P0-01: Bundled core-only metaschema inside `$defs` prevents
  //    inactive `not` from registering `$dynamicAnchor` across Validator & Decoder.
  let bundled_dyn =
    #|{"$schema":"https://x.test/meta","$dynamicRef":"https://x.test/u#a","$defs":{"meta":{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true}},"u":{"$id":"https://x.test/u","$schema":"https://json-schema.org/draft/2020-12/schema","$dynamicAnchor":"a","type":"string"}},"not":{"$dynamicAnchor":"a"}}
  let v_bd = @moon-gbnf.Draft202012Validator::new(bundled_dyn).unwrap()
  assert_false(v_bd.is_valid("false"))
  assert_true(v_bd.is_valid("\"ok\""))
  for force_l2 in [false, true] {
    let d_bd = @moon-gbnf.SchemaDecoder::new(bundled_dyn, force_layer2=force_l2).unwrap()
    assert_false(d_bd.matches("false"))
    assert_true(d_bd.matches("\"ok\""))
    d_bd.reset()
    let _ = d_bd.accept_str("false")
    assert_false(d_bd.is_complete())
    assert_eq(d_bd.allowed_token_ids(["<eos>"], eos_token_id=0), [])
  }

  // 2. Gemini R24-P0-01 Variants 1 & 2: Self-embedded core-only metaschema in `$defs`
  //    prevents inactive `not` from contaminating `phase1_eligible`.
  let self_core =
    #|{"$schema":"https://x.test/self-core","$defs":{"meta":{"$id":"https://x.test/self-core","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true}}},"not":{"$id":"https://x.test/u","type":"string"},"$ref":"https://x.test/u"}
  let rems_u : Map[String, String] = Map([
    ("https://x.test/u", "{\"$id\":\"https://x.test/u\",\"type\":\"string\"}"),
  ])
  let v_sc = @moon-gbnf.Draft202012Validator::new(self_core, remotes=rems_u).unwrap()
  assert_false(v_sc.is_valid("false"))
  assert_true(v_sc.is_valid("\"ok\""))
  for force_l2 in [false, true] {
    let d_sc = @moon-gbnf.SchemaDecoder::new(
      self_core,
      remotes=rems_u,
      force_layer2=force_l2,
    ).unwrap()
    assert_false(d_sc.matches("false"))
    assert_true(d_sc.matches("\"ok\""))
  }

  let sub_core =
    #|{"$defs":{"meta":{"$id":"https://x.test/my-core-meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true}},"sub":{"$id":"https://x.test/sub","$schema":"https://x.test/my-core-meta","not":{"$id":"https://x.test/u","type":"string"}}},"$ref":"https://x.test/u"}
  let v_sub_no = @moon-gbnf.Draft202012Validator::new(sub_core).unwrap()
  assert_true(
    v_sub_no.validate("false")
    is Err(@moon-gbnf.Draft202012Error::UnresolvedRef(_)),
  )
  let v_sub = @moon-gbnf.Draft202012Validator::new(sub_core, remotes=rems_u).unwrap()
  assert_false(v_sub.is_valid("false"))
  let d_sub = @moon-gbnf.SchemaDecoder::new(sub_core, remotes=rems_u).unwrap()
  assert_false(d_sub.matches("false"))
  d_sub.reset()
  let _ = d_sub.accept_str("false")
  assert_false(d_sub.is_complete())
  assert_eq(d_sub.allowed_token_ids(["<eos>"], eos_token_id=0), [])

  // 3. Gemini R24-P0-01 Variant 3: Colliding/overridden metaschema where winner omits
  //    `$vocabulary` is NOT poisoned by losing doc's `$vocabulary` (including root overriding meta/core).
  let rems_col : Map[String, String] = Map([
    (
      "https://x.test/m1", "{\"$id\":\"https://x.test/meta\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\"}",
    ),
    (
      "https://x.test/m2", "{\"$id\":\"https://x.test/meta\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true}}",
    ),
  ])
  let root_col =
    #|{"$schema":"https://x.test/meta","properties":{"x":{"$id":"https://x.test/child","$defs":{"s":{"type":"string"}},"$ref":"#/$defs/s"}}}
  let v_col = @moon-gbnf.Draft202012Validator::new(root_col, remotes=rems_col).unwrap()
  assert_true(v_col.is_valid("{\"x\":\"ok\"}"))
  assert_false(v_col.is_valid("{\"x\":1}"))
  let root_override_core =
    #|{"$id":"https://json-schema.org/draft/2020-12/meta/core","$schema":"https://json-schema.org/draft/2020-12/meta/core","properties":{"x":{"$id":"https://x.test/child2","$defs":{"s":{"type":"string"}},"$ref":"#/$defs/s"}}}
  let v_oc = @moon-gbnf.Draft202012Validator::new(root_override_core).unwrap()
  assert_true(v_oc.is_valid("{\"x\":\"ok\"}"))
  assert_false(v_oc.is_valid("{\"x\":1}"))

  // 4. Gemini R24-P1-01: Real JSON escapes in char classes (`[a\\]`, `[a\n]`, `[a\t]`, `[a\r]`, `[a"]`, `[a\u0001]`)
  for
    pat in [
      "^(?:[a\\\\\\\\]{1,350}[b\\\\\\\\]){7}$", "^(?:[a\\\\n]{1,350}[b\\\\n]){7}$",
      "^(?:[a\\\\t]{1,350}[b\\\\t]){7}$", "^(?:[a\\\\r]{1,350}[b\\\\r]){7}$", "^(?:[a\\\"]{1,350}[b\\\"]){7}$",
      "^(?:[a\\\\u0001]{1,350}[b\\\\u0001]){7}$",
    ] {
    match
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"string\",\"pattern\":\"" + pat + "\"}",
      ) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
        assert_true(msg.contains("safe active-stack threshold"))
      _ => abort("expected safe active-stack threshold rejection on " + pat)
    }
  }

  // 5. Gemini R24-P1-02 & Codex R24-P1-01: Nullable delimiters never reset variable-length spans
  for
    pat in [
      "^(?:a{1,350}b?){7}$", "^(?:a{1,350}(?:bc)?){7}$", "^(?:a{1,350}b{0,3}){7}$",
      "^(?:(?:c?a{1,350})b?){7}$", "^a{1,350}b?a{1,350}b?a{1,350}b?a{1,350}b?a{1,350}b?a{1,350}b?a{1,350}$",
    ] {
    match
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"string\",\"pattern\":\"" + pat + "\"}",
      ) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
        assert_true(msg.contains("safe active-stack threshold"))
      _ => abort("expected safe active-stack threshold rejection on " + pat)
    }
  }
  match
    @moon-gbnf.compile_json_schema(
      "{\"anyOf\":[{\"type\":\"string\",\"pattern\":\"^(?:a{1,350}b?){7}$\"},{\"type\":\"string\",\"pattern\":\"^z$\"}]}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("safe active-stack threshold"))
    _ =>
      abort(
        "expected safe active-stack threshold rejection on anyOf (a{1,350}b?){7}",
      )
  }

  // 6. Codex R24-P1-02: Direct Layer 1 exports fail closed on restricted/custom `$schema` dialects
  let restricted_schema =
    #|{"$schema":"https://json-schema.org/draft/2020-12/meta/applicator","oneOf":[{"type":"string"},{"type":"boolean"}]}
  assert_true(
    @moon-gbnf.compile_json_schema(restricted_schema)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )
  assert_true(
    @moon-gbnf.json_schema_to_gbnf(restricted_schema)
    is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
  )

  // 7. Codex R24-P2-01: Non-ASCII distinct delimiter `^(?:α{1,99}β){22}$` compiles cleanly
  let cg_greek = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:α{1,99}β){22}$\"}",
  ).unwrap()
  assert_true(
    cg_greek.matches(
      "\"αβαβαβαβαβαβαβαβαβαβαβαβαβαβαβαβαβαβαβαβαβαβ\"",
    ),
  )
}

///|
test "adversarial R25/R26: exact fixed-point vocab discovery, budget fail-closed, multi-char & bucket var_tail, effective-dialect L1 gate, and non-BMP/class delimiters" {
  // 1. Gemini R25-P0-01(a): Non-monotonic phantom embedded metaschema leak
  //    (`holder.not` must be retracted once `meta1` disables applicator, regardless of key order).
  for
    s_phantom in [
      "{\"$schema\":\"https://x.test/meta2\",\"$defs\":{\"holder\":{\"$id\":\"https://x.test/holder\",\"$schema\":\"https://x.test/meta1\",\"not\":{\"$id\":\"https://x.test/meta2\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true}}},\"m1\":{\"$id\":\"https://x.test/meta1\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true}},\"u\":{\"$id\":\"https://x.test/u\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$dynamicAnchor\":\"a\",\"type\":\"string\"}},\"properties\":{\"x\":{\"$dynamicAnchor\":\"a\",\"type\":\"string\"}},\"$dynamicRef\":\"https://x.test/u#a\"}",
      "{\"$schema\":\"https://x.test/meta2\",\"$defs\":{\"m1\":{\"$id\":\"https://x.test/meta1\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true}},\"u\":{\"$id\":\"https://x.test/u\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$dynamicAnchor\":\"a\",\"type\":\"string\"},\"holder\":{\"$id\":\"https://x.test/holder\",\"$schema\":\"https://x.test/meta1\",\"not\":{\"$id\":\"https://x.test/meta2\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true}}}},\"properties\":{\"x\":{\"$dynamicAnchor\":\"a\",\"type\":\"string\"}},\"$dynamicRef\":\"https://x.test/u#a\"}",
    ] {
    let v_ph = @moon-gbnf.Draft202012Validator::new(s_phantom).unwrap()
    assert_true(v_ph.is_valid("\"ok\""))
    assert_false(v_ph.is_valid("false"))
    assert_false(v_ph.is_valid("{\"x\":1}"))
    for force_l2 in [false, true] {
      let d_ph = @moon-gbnf.SchemaDecoder::new(s_phantom, force_layer2=force_l2).unwrap()
      assert_true(d_ph.matches("\"ok\""))
      assert_false(d_ph.matches("false"))
    }
  }

  // 2. Gemini R25-P0-01(b): Colliding embedded `$id` metaschema winner omitting
  //    `$vocabulary` is NOT poisoned by losing embedded `$id`.
  let rems_emb_col : Map[String, String] = Map([
    (
      "https://x.test/r1", "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$defs\":{\"m\":{\"$id\":\"https://x.test/emeta\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\"}}}",
    ),
    (
      "https://x.test/r2", "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$defs\":{\"m\":{\"$id\":\"https://x.test/emeta\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true}}}}",
    ),
  ])
  let root_emb_col =
    #|{"$schema":"https://x.test/emeta","properties":{"x":{"$id":"https://x.test/ec","type":"string"}},"$ref":"https://x.test/ec"}
  let v_ec = @moon-gbnf.Draft202012Validator::new(
    root_emb_col,
    remotes=rems_emb_col,
  ).unwrap()
  assert_true(v_ec.is_valid("\"ok\""))
  assert_false(v_ec.is_valid("false"))
  let d_ec = @moon-gbnf.SchemaDecoder::new(root_emb_col, remotes=rems_emb_col).unwrap()
  assert_true(d_ec.matches("\"ok\""))
  assert_false(d_ec.matches("false"))

  // 3. Gemini R25-P0-01(c): Explicit remote structurally identical to built-in
  //    `meta/core` at a retrieval alias URI preserves `is_builtin` core-only flags.
  let builtin_core_doc =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","$id":"https://json-schema.org/draft/2020-12/meta/core","$dynamicAnchor":"meta","title":"Core vocabulary meta-schema","type":["object","boolean"],"properties":{"$id":{"$ref":"#/$defs/uriReferenceString","$comment":"Non-empty fragments not allowed.","pattern":"^[^#]*#?$"},"$schema":{"$ref":"#/$defs/uriString"},"$ref":{"$ref":"#/$defs/uriReferenceString"},"$anchor":{"$ref":"#/$defs/anchorString"},"$dynamicRef":{"$ref":"#/$defs/uriReferenceString"},"$dynamicAnchor":{"$ref":"#/$defs/anchorString"},"$vocabulary":{"type":"object","propertyNames":{"$ref":"#/$defs/uriString"},"additionalProperties":{"type":"boolean"}},"$comment":{"type":"string"},"$defs":{"type":"object","additionalProperties":{"$dynamicRef":"#meta"}}},"$defs":{"anchorString":{"type":"string","pattern":"^[A-Za-z_][-A-Za-z0-9._]*$"},"uriString":{"type":"string","format":"uri"},"uriReferenceString":{"type":"string","format":"uri-reference"}}}
  let rems_core_alias : Map[String, String] = Map([
    ("https://x.test/core-alias", builtin_core_doc),
  ])
  let root_core_alias =
    #|{"$schema":"https://x.test/core-alias","$dynamicRef":"https://x.test/u#a","$defs":{"u":{"$id":"https://x.test/u","$schema":"https://json-schema.org/draft/2020-12/schema","$dynamicAnchor":"a","type":"string"}},"not":{"$dynamicAnchor":"a"}}
  let v_ca = @moon-gbnf.Draft202012Validator::new(
    root_core_alias,
    remotes=rems_core_alias,
  ).unwrap()
  assert_false(v_ca.is_valid("false"))
  assert_true(v_ca.is_valid("\"ok\""))
  for force_l2 in [false, true] {
    let d_ca = @moon-gbnf.SchemaDecoder::new(
      root_core_alias,
      remotes=rems_core_alias,
      force_layer2=force_l2,
    ).unwrap()
    assert_false(d_ca.matches("false"))
    assert_true(d_ca.matches("\"ok\""))
  }

  // 4. Codex R25-P0-01: Inactive `unevaluatedProperties` cannot poison embedded
  //    vocabulary discovery regardless of JSON key order or vocabulary flags in `X`.
  let base_r_fields =
    #|"$schema":"https://x.test/meta","$dynamicRef":"https://x.test/u#a","$defs":{"meta":{"$id":"https://x.test/meta","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true}},"u":{"$id":"https://x.test/u","$schema":"https://json-schema.org/draft/2020-12/schema","$dynamicAnchor":"a","type":"string"}},"not":{"$dynamicAnchor":"a"}
  let poison_app =
    #|"$id":"https://x.test/meta","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true}
  let poison_all =
    #|"$id":"https://x.test/meta","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true,"https://json-schema.org/draft/2020-12/vocab/unevaluated":true}
  for
    s_order in [
      "{" + base_r_fields + ",\"unevaluatedProperties\":{" + poison_app + "}}",
      "{\"unevaluatedProperties\":{" + poison_app + "}," + base_r_fields + "}",
      "{" + base_r_fields + ",\"unevaluatedProperties\":{" + poison_all + "}}",
      "{\"unevaluatedProperties\":{" + poison_all + "}," + base_r_fields + "}",
    ] {
    let v_ord = @moon-gbnf.Draft202012Validator::new(s_order).unwrap()
    assert_false(v_ord.is_valid("false"))
    assert_true(v_ord.is_valid("\"ok\""))
    for force_l2 in [false, true] {
      let d_ord = @moon-gbnf.SchemaDecoder::new(s_order, force_layer2=force_l2).unwrap()
      assert_false(d_ord.matches("false"))
      assert_true(d_ord.matches("\"ok\""))
      d_ord.reset()
      let _ = d_ord.accept_str("false")
      assert_false(d_ord.is_complete())
      assert_eq(d_ord.allowed_token_ids(["<eos>"], eos_token_id=0), [])
    }
  }

  // Self-contradictory cyclic embedded `$vocabulary` fails closed.
  let cyclic_vocab =
    #|{"$schema":"https://x.test/cycle","not":{"$id":"https://x.test/cycle","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true}}}
  assert_true(
    @moon-gbnf.Draft202012Validator::new(cyclic_vocab)
    is Err(@moon-gbnf.Draft202012Error::EvaluationLimit(_)),
  )

  // 5. Codex R25-P0-02: Large unrelated remote (`allOf` of 65,532 / 65,535 items)
  //    never silently drops embedded vocab discovery, and 65,536 fails closed.
  let build_pad_remote = fn(n : Int32) -> String {
    let b = StringBuilder()
    b.write_string(
      "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"allOf\":[",
    )
    for i = 0; i < n; i = i + 1 {
      if i > 0 {
        b.write_char(',')
      }
      b.write_string("true")
    }
    b.write_string("]}")
    b.to_string()
  }
  let base_r_json = "{" + base_r_fields + "}"
  for n_pad in [65_532, 65_535] {
    let rems_pad : Map[String, String] = Map([
      ("https://x.test/pad", build_pad_remote(n_pad)),
    ])
    let v_pad = @moon-gbnf.Draft202012Validator::new(
      base_r_json,
      remotes=rems_pad,
    ).unwrap()
    assert_false(v_pad.is_valid("false"))
    assert_true(v_pad.is_valid("\"ok\""))
    let d_pad = @moon-gbnf.SchemaDecoder::new(base_r_json, remotes=rems_pad).unwrap()
    assert_false(d_pad.matches("false"))
    assert_true(d_pad.matches("\"ok\""))
  }
  let rems_over : Map[String, String] = Map([
    ("https://x.test/pad", build_pad_remote(65_536)),
  ])
  assert_true(
    @moon-gbnf.Draft202012Validator::new(base_r_json, remotes=rems_over)
    is Err(@moon-gbnf.Draft202012Error::EvaluationLimit(_)),
  )
  assert_true(
    @moon-gbnf.SchemaDecoder::new(base_r_json, remotes=rems_over) is Err(_),
  )

  // 6. Gemini R25-P1-01 & Codex R25-P1-01: Unrelated variable alt never masks
  //    bucket-length span (`dc{1,2}|a|aa|...|a^30`), and multi-char repetition
  //    `^(?:(?:ab){1,350}ab){7}$` preserves overlap across `ab` in both exports.
  let b_alt = StringBuilder()
  b_alt.write_string("^(?:dc{1,2}")
  let mut run_a = ""
  for _i = 0; _i < 30; _i = _i + 1 {
    run_a = run_a + "a"
    b_alt.write_char('|')
    b_alt.write_string(run_a)
  }
  b_alt.write_string("){8}$")
  for
    bad_pat in [
      b_alt.to_string(),
      "^(?:(?:ab){1,350}ab){7}$",
      "^(?:(?:αβ){1,350}αβ){7}$",
      "^(?:😀{1,350}😀){7}$",
    ] {
    let s_bad = "{\"type\":\"string\",\"pattern\":\"" + bad_pat + "\"}"
    match @moon-gbnf.compile_json_schema(s_bad) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
        assert_true(msg.contains("safe active-stack threshold"))
      _ => abort("expected safe active-stack threshold rejection on " + bad_pat)
    }
    match @moon-gbnf.json_schema_to_gbnf(s_bad) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
        assert_true(msg.contains("safe active-stack threshold"))
      _ =>
        abort(
          "expected safe active-stack threshold GBNF rejection on " + bad_pat,
        )
    }
  }
  // Canonical SchemaDecoder still accepts valid `"ab".repeat(346)` cleanly via Layer 2.
  let d_ab = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"string\",\"pattern\":\"^(?:(?:ab){1,350}ab){7}$\"}",
  ).unwrap()
  let ab_buf = StringBuilder()
  ab_buf.write_char('"')
  for _i = 0; _i < 346; _i = _i + 1 {
    ab_buf.write_string("ab")
  }
  ab_buf.write_char('"')
  assert_true(d_ab.matches(ab_buf.to_string()))

  // 7. Codex R25-P1-02 & R25-P2-02: Direct Layer 1 exports enforce effective
  //    dialect eligibility (catching root `$id`+`$vocabulary` overrides of
  //    `2020-12/schema` and rejecting incompatible legacy Draft-04/06/07/2019-09).
  let root_self_override =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema","$id":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://json-schema.org/draft/2020-12/vocab/applicator":true},"type":"array","items":{"oneOf":[{"type":"string"},{"type":"boolean"}]}}
  let draft07_sibling =
    #|{"$schema":"http://json-schema.org/draft-07/schema#","definitions":{"s":{"type":"string"}},"$ref":"#/definitions/s","maxLength":1}
  for s_dial in [root_self_override, draft07_sibling] {
    assert_true(
      @moon-gbnf.compile_json_schema(s_dial)
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
    assert_true(
      @moon-gbnf.json_schema_to_gbnf(s_dial)
      is Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)),
    )
  }

  // 8. Gemini R25-P2-01 & Codex R25-P2-01: Safe non-BMP and char-class disjoint
  //    delimiters (`^(?:😀{1,99}😁){22}$`, `^(?:[ab]{1,350}[cd]){7}$`, `^(?:[a-z]{1,350}[0-9]){7}$`)
  //    compile cleanly in both Layer 1 exports and accept valid inputs.
  let cg_emoji = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:😀{1,99}😁){22}$\"}",
  ).unwrap()
  let em_buf = StringBuilder()
  em_buf.write_char('"')
  for _i = 0; _i < 22; _i = _i + 1 {
    em_buf.write_string("😀😁")
  }
  em_buf.write_char('"')
  assert_true(cg_emoji.matches(em_buf.to_string()))

  let cg_cls = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:[ab]{1,350}[cd]){7}$\"}",
  ).unwrap()
  assert_true(cg_cls.matches("\"acbdacbdacbdac\""))

  let cg_az09 = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:[a-z]{1,350}[0-9]){7}$\"}",
  ).unwrap()
  assert_true(cg_az09.matches("\"a0b1c2d3e4f5g6\""))
}

///|
test "adversarial R26/R27: anchored metaschema URIs, cyclic repeat feasibility, IDNA A-label NFC, arbitrary-size ECMA quantifiers, and multi-scalar/ordered delimiters" {
  // 1. Codex R26-P0-01: Anchored metaschema URIs (`#d`, `#%64`, built-in `#meta`)
  //    enforce required vocabularies and builtin single-vocab semantics across
  //    Validator, default Decoder, forced-L2 Decoder, and `<eos>` gating.
  let anchored_unknown =
    #|{"$schema":"https://x.test/meta#d","$defs":{"m":{"$id":"https://x.test/meta","$anchor":"d","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://x.test/unknown":true}}}}
  let anchored_pct =
    #|{"$schema":"https://x.test/meta#%64","$defs":{"m":{"$id":"https://x.test/meta","$anchor":"d","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://x.test/unknown":true}}}}
  for s_unk in [anchored_unknown, anchored_pct] {
    assert_true(
      @moon-gbnf.Draft202012Validator::new(s_unk)
      is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
    )
    assert_true(@moon-gbnf.SchemaDecoder::new(s_unk) is Err(_))
    assert_true(
      @moon-gbnf.SchemaDecoder::new(s_unk, force_layer2=true) is Err(_),
    )
  }
  let anchored_fmt =
    #|{"$schema":"https://json-schema.org/draft/2020-12/meta/format-assertion#meta","format":"date"}
  let v_af = @moon-gbnf.Draft202012Validator::new(anchored_fmt).unwrap()
  assert_false(v_af.is_valid("\"bad\""))
  assert_true(v_af.is_valid("\"2024-02-29\""))
  for force_l2 in [false, true] {
    let d_af = @moon-gbnf.SchemaDecoder::new(
      anchored_fmt,
      force_layer2=force_l2,
    ).unwrap()
    assert_false(d_af.matches("\"bad\""))
    assert_true(d_af.matches("\"2024-02-29\""))
    d_af.reset()
    let _ = d_af.accept_str("\"bad\"")
    assert_false(d_af.is_complete())
    assert_eq(d_af.allowed_token_ids(["<eos>"], eos_token_id=0), [])
  }

  // Anchored core-only metaschema disables inactive `not` anchor identically to unanchored URI.
  let anchored_core =
    #|{"$schema":"https://x.test/meta#d","$dynamicRef":"https://x.test/u#a","$defs":{"meta":{"$id":"https://x.test/meta","$anchor":"d","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true}},"u":{"$id":"https://x.test/u","$schema":"https://json-schema.org/draft/2020-12/schema","$dynamicAnchor":"a","type":"string"}},"not":{"$dynamicAnchor":"a"}}
  let v_ac = @moon-gbnf.Draft202012Validator::new(anchored_core).unwrap()
  assert_false(v_ac.is_valid("false"))
  assert_true(v_ac.is_valid("\"ok\""))
  for force_l2 in [false, true] {
    let d_ac = @moon-gbnf.SchemaDecoder::new(
      anchored_core,
      force_layer2=force_l2,
    ).unwrap()
    assert_false(d_ac.matches("false"))
    assert_true(d_ac.matches("\"ok\""))
  }

  // 2. Codex R26-P1-01: Cyclic repetition of variable-length body
  //    `^(?:(?:a|b|c){1,690})+$` is rejected statically by both direct Layer 1
  //    exports, while canonical SchemaDecoder accepts `"a".repeat(682)` cleanly.
  let cyc_pat = "{\"type\":\"string\",\"pattern\":\"^(?:(?:a|b|c){1,690})+$\"}"
  match @moon-gbnf.compile_json_schema(cyc_pat) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("safe active-stack threshold"))
    _ =>
      abort("expected safe active-stack threshold rejection on cyclic repeat")
  }
  match @moon-gbnf.json_schema_to_gbnf(cyc_pat) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_true(msg.contains("safe active-stack threshold"))
    _ =>
      abort(
        "expected safe active-stack threshold GBNF rejection on cyclic repeat",
      )
  }
  let a682 = StringBuilder()
  a682.write_char('"')
  for _i = 0; _i < 682; _i = _i + 1 {
    a682.write_char('a')
  }
  a682.write_char('"')
  let d_cyc = @moon-gbnf.SchemaDecoder::new(cyc_pat).unwrap()
  assert_true(d_cyc.matches(a682.to_string()))

  // 3. Codex R26-P1-02: RFC 5891 §5.4 rejects non-NFC IDNA A-labels (`xn--e-xbb.org`)
  //    while accepting NFC A-labels (`xn--9ca.org`) and UTS #46 U-labels (`cafe\u0301.com`).
  let s_idn = "{\"type\":\"string\",\"format\":\"idn-hostname\"}"
  let v_idn = @moon-gbnf.Draft202012Validator::new(s_idn, format_assertion=true).unwrap()
  assert_false(v_idn.is_valid("\"xn--e-xbb.org\""))
  assert_true(v_idn.is_valid("\"xn--9ca.org\""))
  assert_true(v_idn.is_valid("\"cafe\\u0301.com\""))
  for force_l2 in [false, true] {
    let d_idn = @moon-gbnf.SchemaDecoder::new(
      s_idn,
      format_assertion=true,
      force_layer2=force_l2,
    ).unwrap()
    assert_false(d_idn.matches("\"xn--e-xbb.org\""))
    assert_true(d_idn.matches("\"xn--9ca.org\""))
    d_idn.reset()
    let _ = d_idn.accept_str("\"xn--e-xbb.org\"")
    assert_false(d_idn.is_complete())
    assert_eq(d_idn.allowed_token_ids(["<eos>"], eos_token_id=0), [])
  }
  // Hostname format also rejects non-NFC A-labels per RFC 5891 §5.4.
  assert_false(@moon-gbnf.validate_format_value("hostname", "xn--e-xbb.org"))
  assert_true(@moon-gbnf.validate_format_value("hostname", "xn--9ca.org"))

  // 4. Codex R26-P2-01: Arbitrary-size ECMA quantifier bounds compare exact decimal digits.
  let s_fmt_re = "{\"type\":\"string\",\"format\":\"regex\"}"
  let v_re = @moon-gbnf.Draft202012Validator::new(
    s_fmt_re,
    format_assertion=true,
  ).unwrap()
  assert_false(v_re.is_valid("\"a{1000000001,1000000000}\""))
  assert_true(v_re.is_valid("\"a{999999999,1000000000}\""))
  let v_pat_big = @moon-gbnf.Draft202012Validator::new(
    "{\"pattern\":\"^(?:z|a{999999999,1000000000})$\"}",
  ).unwrap()
  assert_true(v_pat_big.is_valid("\"z\""))
  assert_false(v_pat_big.is_valid("\"a\""))

  // 5. Codex R26-P2-02 & Gemini R26-P2-01: Safe disjoint multi-scalar non-ASCII
  //    classes and sequence-ordered delimiters compile cleanly in Layer 1.
  let cg_grk_cls = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:[αβ]{1,350}[γδ]){7}$\"}",
  ).unwrap()
  assert_true(cg_grk_cls.matches("\"αγαγαγαγαγαγαγ\""))

  let cg_emj_cls = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:[😀😁]{1,350}[😂😃]){7}$\"}",
  ).unwrap()
  assert_true(
    cg_emj_cls.matches(
      "\"😀😂😁😃😀😂😁😃😀😂😁😃😀😂\"",
    ),
  )

  let cg_abba = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:(?:ab){1,350}ba){7}$\"}",
  ).unwrap()
  assert_true(cg_abba.matches("\"abbaabbaabbaabbaabbaabbaabba\""))

  // Control: overlapping `^(?:(?:ab){1,350}ab){7}$` & `^(?:(?:ab){1,350}a?b){7}$` remain rejected.
  for bad_ord in ["^(?:(?:ab){1,350}ab){7}$", "^(?:(?:ab){1,350}a?b){7}$"] {
    match
      @moon-gbnf.compile_json_schema(
        "{\"type\":\"string\",\"pattern\":\"" + bad_ord + "\"}",
      ) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
        assert_true(msg.contains("safe active-stack threshold"))
      _ => abort("expected rejection on " + bad_ord)
    }
  }
}

///|
test "adversarial R27/R28: cycle-safe JSON-Pointer $schema, RFC 3986 host case normalization, RFC 5892 IDNA2008 categories, non-prefix-free buckets, ECMA group names, percent-decoded #meta, and safe cyclic a{1,64}+" {
  // 1. Codex & Gemini R27-P0-01: Self-referential, relative, inherited, and
  //    mutually cyclic JSON-Pointer `$schema` URIs never recurse infinitely or crash.
  let self_ptr_ok =
    #|{"$id":"https://x.test/r","$schema":"https://x.test/r#/$defs/m","$defs":{"m":{}}}
  let v_sp = @moon-gbnf.Draft202012Validator::new(self_ptr_ok).unwrap()
  assert_true(v_sp.is_valid("0"))
  for force_l2 in [false, true] {
    let d_sp = @moon-gbnf.SchemaDecoder::new(self_ptr_ok, force_layer2=force_l2).unwrap()
    assert_true(d_sp.matches("0"))
  }

  let self_ptr_core =
    #|{"$id":"https://x.test/s","$schema":"https://x.test/s#/$defs/m","$defs":{"m":{"$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true}}},"type":"string"}
  let v_spc = @moon-gbnf.Draft202012Validator::new(self_ptr_core).unwrap()
  assert_true(v_spc.is_valid("{}"))
  let d_spc = @moon-gbnf.SchemaDecoder::new(self_ptr_core).unwrap()
  assert_true(d_spc.matches("{}"))

  for
    bad_ptr_schema in [
      "{\"$schema\":\"https://x.test/meta#/$defs/m\",\"$defs\":{\"meta\":{\"$id\":\"https://x.test/meta\",\"$defs\":{\"m\":{\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true,\"https://x.test/unknown\":true}}}}}}",
      "{\"$schema\":\"#/$defs/m\",\"$defs\":{\"m\":{\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true,\"https://x.test/unknown\":true}}}}",
    ] {
    assert_true(
      @moon-gbnf.Draft202012Validator::new(bad_ptr_schema)
      is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
    )
    assert_true(@moon-gbnf.SchemaDecoder::new(bad_ptr_schema) is Err(_))
  }

  // Two-document mutual JSON-Pointer `$schema` cycle terminates cleanly.
  let mutual_a =
    #|{"$id":"https://x.test/a","$schema":"https://x.test/b#/$defs/m","$defs":{"m":{"$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true}}}}
  let mutual_b =
    #|{"$id":"https://x.test/b","$schema":"https://x.test/a#/$defs/m","$defs":{"m":{"$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true}}}}
  let v_mut = @moon-gbnf.Draft202012Validator::new(
    mutual_a,
    remotes=Map([("https://x.test/b", mutual_b)]),
  ).unwrap()
  assert_true(v_mut.is_valid("42"))

  // 2. Codex R27-P0-02: RFC 3986 §6.2.2.1 case-insensitive scheme & host
  //    equivalence enforces required vocabularies across `https://X.test/m` & `https://x.test/m`.
  let host_case_vocab =
    #|{"$schema":"https://x.test/m#d","$defs":{"m":{"$id":"https://X.test/m","$anchor":"d","$schema":"https://json-schema.org/draft/2020-12/schema","$vocabulary":{"https://json-schema.org/draft/2020-12/vocab/core":true,"https://x.test/new":true}}}}
  assert_true(
    @moon-gbnf.Draft202012Validator::new(host_case_vocab)
    is Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)),
  )
  assert_true(@moon-gbnf.SchemaDecoder::new(host_case_vocab) is Err(_))
  assert_true(
    @moon-gbnf.SchemaDecoder::new(host_case_vocab, force_layer2=true) is Err(_),
  )

  // 3. Codex R27-P1-01: RFC 5892 §3 IDNA2008 derived categories reject
  //    uppercase / compatibility-prohibited NFC A-labels (`xn--dca.org`, `xn--ph7c.org`).
  for fmt_name in ["idn-hostname", "hostname"] {
    let s_fmt = "{\"format\":\"" + fmt_name + "\"}"
    let v_f = @moon-gbnf.Draft202012Validator::new(s_fmt, format_assertion=true).unwrap()
    assert_false(v_f.is_valid("\"xn--dca.org\""))
    assert_false(v_f.is_valid("\"xn--ph7c.org\""))
    assert_true(v_f.is_valid("\"xn--9ca.org\""))
    let d_f = @moon-gbnf.SchemaDecoder::new(s_fmt, format_assertion=true).unwrap()
    assert_false(d_f.matches("\"xn--dca.org\""))
    assert_false(d_f.matches("\"xn--ph7c.org\""))
    assert_true(d_f.matches("\"xn--9ca.org\""))
  }

  // 4. Gemini R27-P1-01: Non-prefix-free variable-length buckets (`a|ab`, `ab|abc`,
  //    `ab|aba`, `α|αβ`) are rejected statically in both Layer 1 direct exports.
  for
    bad_npf in [
      "^(?:(?:a|ab){1,5}b){185}$", "^(?:(?:a|ab){1,3}b){400}$", "^(?:(?:ab|abc){1,3}c){1,500}$",
      "^(?:(?:ab|aba){1,3}b){500}$", "^(?:(?:α|αβ){1,3}β){500}$",
    ] {
    let s_npf = "{\"type\":\"string\",\"pattern\":\"" + bad_npf + "\"}"
    match @moon-gbnf.compile_json_schema(s_npf) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
        assert_true(msg.contains("safe active-stack threshold"))
      _ => abort("expected safe active-stack threshold rejection on " + bad_npf)
    }
    match @moon-gbnf.json_schema_to_gbnf(s_npf) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
        assert_true(msg.contains("safe active-stack threshold"))
      _ =>
        abort(
          "expected safe active-stack threshold GBNF rejection on " + bad_npf,
        )
    }
  }

  // 5. Codex R27-P2-01: ECMA-262 RegExpIdentifierName rules in `(?<name>...)`
  //    and `\k<name>` (reject emoji, accept `\u0061` & `β` & `\u{1D49C}`).
  let v_re = @moon-gbnf.Draft202012Validator::new(
    "{\"format\":\"regex\"}",
    format_assertion=true,
  ).unwrap()
  assert_false(v_re.is_valid("\"(?<😀>a)\""))
  assert_true(v_re.is_valid("\"(?<\\\\u0061>a)\""))
  assert_true(v_re.is_valid("\"(?<β>a)\""))
  assert_true(v_re.is_valid("\"(?<\\\\u{1D49C}>a)\\\\k<\\\\u{1D49C}>\""))
  assert_false(v_re.is_valid("\"(?<\\\\u0030>a)\""))

  // 6. Codex & Gemini R27-P2-02: Percent-decoded default dialect `#%6Deta`
  //    preserves Draft 2020-12 Appendix A `definitions` resolution.
  let pct_meta =
    #|{"$schema":"https://json-schema.org/draft/2020-12/schema#%6Deta","definitions":{"m":{"$anchor":"a","type":"boolean"}},"$ref":"#a"}
  let v_pm = @moon-gbnf.Draft202012Validator::new(pct_meta).unwrap()
  assert_true(v_pm.is_valid("true"))
  assert_false(v_pm.is_valid("1"))
  let d_pm = @moon-gbnf.SchemaDecoder::new(pct_meta).unwrap()
  assert_true(d_pm.matches("true"))
  assert_false(d_pm.matches("1"))

  // 7. Codex R27-P2-03: Safe cyclic `^(?:a{1,64})+$` (peak 129 stacks << 4,032)
  //    compiles cleanly in both direct Layer 1 exports and matches valid input.
  let cg_a64 = @moon-gbnf.compile_json_schema(
    "{\"type\":\"string\",\"pattern\":\"^(?:a{1,64})+$\"}",
  ).unwrap()
  let a200 = StringBuilder()
  a200.write_char('"')
  for _i = 0; _i < 200; _i = _i + 1 {
    a200.write_char('a')
  }
  a200.write_char('"')
  assert_true(cg_a64.matches(a200.to_string()))
}
