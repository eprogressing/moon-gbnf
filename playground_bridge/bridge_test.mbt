///|
fn parse_json_obj(raw : String) -> Map[String, Json] {
  let parsed = @json.parse(raw) catch {
    e => abort("invalid JSON: \{e} in \{raw}")
  }
  match parsed {
    Object(m) => m
    _ => abort("expected JSON object, got: \{raw}")
  }
}

///|
fn get_bool(obj : Map[String, Json], key : String) -> Bool {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => abort("expected bool for key '\{key}'")
  }
}

///|
fn get_int(obj : Map[String, Json], key : String) -> Int32 {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => abort("expected number for key '\{key}'")
  }
}

///|
fn get_string(obj : Map[String, Json], key : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => abort("expected string for key '\{key}'")
  }
}

///|
fn get_array(obj : Map[String, Json], key : String) -> Array[Json] {
  match obj.get(key) {
    Some(Array(arr)) => arr
    _ => abort("expected array for key '\{key}'")
  }
}

///|
fn as_obj(v : Json) -> Map[String, Json] {
  match v {
    Object(m) => m
    _ => abort("expected JSON object element")
  }
}

///|
test "compile_gbnf_playground: valid multi-rule grammar" {
  let gbnf =
    #|root ::= expr
    #|expr ::= term ("+" term)*
    #|term ::= [0-9]+
  let res = parse_json_obj(@playground_bridge.compile_gbnf_playground(gbnf))
  assert_eq(get_bool(res, "ok"), true)
  assert_eq(get_array(res, "errors").length(), 0)
  let rules = get_array(res, "rules")
  assert_eq(rules.length(), 3)
  assert_eq(rules[0], Json::string("root"))
  assert_eq(rules[1], Json::string("expr"))
  assert_eq(rules[2], Json::string("term"))
  let formatted = get_string(res, "formatted")
  assert_eq(formatted.contains("root ::="), true)
  let recompiled = parse_json_obj(
    @playground_bridge.compile_gbnf_playground(formatted),
  )
  assert_eq(get_bool(recompiled, "ok"), true)
}

///|
test "compile_gbnf_playground: parse error with line/col/offset" {
  let bad =
    #|root ::= "ok"
    #|broken ::= "unterminated
  let res = parse_json_obj(@playground_bridge.compile_gbnf_playground(bad))
  assert_eq(get_bool(res, "ok"), false)
  let errors = get_array(res, "errors")
  assert_eq(errors.length(), 1)
  let err = as_obj(errors[0])
  assert_eq(get_string(err, "kind"), "parse")
  assert_eq(get_string(err, "code"), "ParseError")
  assert_eq(get_string(err, "severity"), "error")
  assert_eq(get_int(err, "line"), 2)
  assert_eq(get_int(err, "col") >= 1, true)
  assert_eq(get_int(err, "offset") >= 14, true)
  assert_eq(get_string(err, "message").length() > 0, true)
}

///|
test "compile_gbnf_playground: direct and indirect left recursion" {
  let direct =
    #|root ::= expr
    #|expr ::= expr "+" term | term
    #|term ::= [0-9]+
  let res1 = parse_json_obj(@playground_bridge.compile_gbnf_playground(direct))
  assert_eq(get_bool(res1, "ok"), false)
  let errs1 = get_array(res1, "errors")
  let mut found_expr = false
  for e in errs1 {
    let eo = as_obj(e)
    if get_string(eo, "code") == "LeftRecursion" &&
      get_string(eo, "rule") == "expr" {
      found_expr = true
      assert_eq(get_string(eo, "severity"), "error")
      assert_eq(get_int(eo, "line"), 2)
      assert_eq(get_int(eo, "col"), 1)
    }
  }
  assert_eq(found_expr, true)

  let indirect =
    #|root ::= a
    #|a ::= b "x"
    #|b ::= a "y" | "z"
  let res2 = parse_json_obj(
    @playground_bridge.compile_gbnf_playground(indirect),
  )
  assert_eq(get_bool(res2, "ok"), false)
  let errs2 = get_array(res2, "errors")
  let mut has_lr = false
  for e in errs2 {
    let eo = as_obj(e)
    if get_string(eo, "code") == "LeftRecursion" {
      has_lr = true
      assert_eq(get_int(eo, "line") >= 2, true)
    }
  }
  assert_eq(has_lr, true)
}

///|
test "compile_gbnf_playground: undefined rule, unreachable warning, missing root" {
  let gbnf =
    #|root ::= greeting " " missing_rule
    #|greeting ::= "hi"
    #|unused ::= "dead"
  let res = parse_json_obj(@playground_bridge.compile_gbnf_playground(gbnf))
  assert_eq(get_bool(res, "ok"), false)
  let errs = get_array(res, "errors")
  let mut saw_undef = false
  let mut saw_unreach = false
  for e in errs {
    let eo = as_obj(e)
    if get_string(eo, "code") == "UndefinedRule" {
      saw_undef = true
      assert_eq(get_string(eo, "severity"), "error")
      assert_eq(get_string(eo, "rule"), "root")
      assert_eq(get_int(eo, "line"), 1)
    } else if get_string(eo, "code") == "UnreachableRule" {
      saw_unreach = true
      assert_eq(get_string(eo, "severity"), "warning")
      assert_eq(get_string(eo, "rule"), "unused")
      assert_eq(get_int(eo, "line"), 3)
    }
  }
  assert_eq(saw_undef, true)
  assert_eq(saw_unreach, true)

  let warn_only =
    #|root ::= "ok"
    #|dead ::= "never"
  let res_warn = parse_json_obj(
    @playground_bridge.compile_gbnf_playground(warn_only),
  )
  assert_eq(get_bool(res_warn, "ok"), true)
  let warn_errs = get_array(res_warn, "errors")
  assert_eq(warn_errs.length(), 1)
  assert_eq(get_string(as_obj(warn_errs[0]), "code"), "UnreachableRule")
  assert_eq(get_string(as_obj(warn_errs[0]), "severity"), "warning")

  let no_root = "item ::= \"x\""
  let res_no_root = parse_json_obj(
    @playground_bridge.compile_gbnf_playground(no_root),
  )
  assert_eq(get_bool(res_no_root, "ok"), false)
  let nr_errs = get_array(res_no_root, "errors")
  let mut saw_missing_root = false
  for e in nr_errs {
    let eo = as_obj(e)
    if get_string(eo, "code") == "MissingRoot" {
      saw_missing_root = true
      assert_eq(get_int(eo, "line"), 0)
    }
  }
  assert_eq(saw_missing_root, true)
}

///|
test "compile_schema_playground: pattern, allOf, min/max, additionalProperties" {
  let schema =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "code": { "type": "string", "pattern": "^[A-Z]{2}-[0-9]{2}$" }
    #|      },
    #|      "required": ["code"]
    #|    },
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "count": { "type": "integer", "minimum": 1, "maximum": 50 }
    #|      },
    #|      "required": ["count"]
    #|    }
    #|  ],
    #|  "properties": {
    #|    "code": true,
    #|    "count": true
    #|  },
    #|  "additionalProperties": false
    #|}
  let res = parse_json_obj(@playground_bridge.compile_schema_playground(schema))
  assert_eq(get_bool(res, "ok"), true)
  assert_eq(get_array(res, "errors").length(), 0)
  let gbnf = get_string(res, "gbnf")
  assert_eq(gbnf.contains("root ::="), true)
  assert_eq(get_array(res, "rules").length() >= 1, true)
}

///|
test "compile_schema_playground: error mapping for invalid JSON and unsupported constructs" {
  let bad_json = parse_json_obj(
    @playground_bridge.compile_schema_playground("{bad"),
  )
  assert_eq(get_bool(bad_json, "ok"), false)
  let e1 = as_obj(get_array(bad_json, "errors")[0])
  assert_eq(get_string(e1, "kind"), "schema")
  assert_eq(get_string(e1, "code"), "InvalidJson")

  let backref =
    #|{
    #|  "type": "string",
    #|  "pattern": "(a)\\1"
    #|}
  let bad_regex = parse_json_obj(
    @playground_bridge.compile_schema_playground(backref),
  )
  assert_eq(get_bool(bad_regex, "ok"), false)
  let e2 = as_obj(get_array(bad_regex, "errors")[0])
  assert_eq(get_string(e2, "kind"), "schema")
  assert_eq(get_string(e2, "code"), "UnsupportedSchema")

  let unsat =
    #|{
    #|  "type": "integer",
    #|  "minimum": 10,
    #|  "maximum": 5
    #|}
  let bad_bounds = parse_json_obj(
    @playground_bridge.compile_schema_playground(unsat),
  )
  assert_eq(get_bool(bad_bounds, "ok"), false)
  let e3 = as_obj(get_array(bad_bounds, "errors")[0])
  assert_eq(get_string(e3, "code"), "UnsupportedSchema")
}

///|
test "step_decode_playground: GBNF incremental stepping, rejection, and masking" {
  let gbnf = "root ::= \"{\\\"ok\\\":\" (\"true\" | \"false\") \"}\""
  let vocab = "[\"<eos>\", \"{\\\"ok\\\":\", \"true\", \"false\", \"null\", \"}\"]"

  // Step 1: empty input with bare JSON array containing "<eos>" at index 0
  let s0 = parse_json_obj(
    @playground_bridge.step_decode_playground(gbnf, "gbnf", "", vocab),
  )
  assert_eq(get_bool(s0, "ok"), true)
  assert_eq(get_bool(s0, "accepted"), true)
  assert_eq(get_int(s0, "valid_prefix_len"), 0)
  assert_eq(get_int(s0, "rejection_index"), -1)
  assert_eq(get_bool(s0, "is_complete"), false)
  assert_eq(get_int(s0, "eos_token_id"), 0)
  assert_eq(get_int(s0, "active_stacks") >= 1, true)
  let ids0 = get_array(s0, "allowed_token_ids")
  assert_eq(ids0, [Json::number(1.0)])
  assert_eq(ids0.contains(Json::number(0.0)), false)

  // Step 2: after "{\"ok\":" with bare JSON array (<eos> still disallowed)
  let s1 = parse_json_obj(
    @playground_bridge.step_decode_playground(gbnf, "gbnf", "{\"ok\":", vocab),
  )
  assert_eq(get_bool(s1, "accepted"), true)
  assert_eq(get_int(s1, "valid_prefix_len"), 6)
  assert_eq(get_bool(s1, "is_complete"), false)
  assert_eq(get_int(s1, "eos_token_id"), 0)
  let preview1 = get_string(s1, "next_chars_preview")
  assert_eq(preview1.contains("f") && preview1.contains("t"), true)
  let ids1 = get_array(s1, "allowed_token_ids")
  assert_eq(ids1, [Json::number(2.0), Json::number(3.0)])
  assert_eq(ids1.contains(Json::number(0.0)), false)

  // Step 3: complete "{\"ok\":true}" with bare JSON array (<eos> now allowed)
  let s2 = parse_json_obj(
    @playground_bridge.step_decode_playground(
      gbnf, "gbnf", "{\"ok\":true}", vocab,
    ),
  )
  assert_eq(get_bool(s2, "accepted"), true)
  assert_eq(get_int(s2, "valid_prefix_len"), 11)
  assert_eq(get_bool(s2, "is_complete"), true)
  assert_eq(get_int(s2, "eos_token_id"), 0)
  assert_eq(get_array(s2, "allowed_token_ids"), [Json::number(0.0)])

  // Bare array without "<eos>" -> eos_token_id == -1
  let no_eos_arr = parse_json_obj(
    @playground_bridge.step_decode_playground(
      "root ::= \"a\"", "gbnf", "a", "[\"a\", \"b\"]",
    ),
  )
  assert_eq(get_bool(no_eos_arr, "ok"), true)
  assert_eq(get_bool(no_eos_arr, "is_complete"), true)
  assert_eq(get_int(no_eos_arr, "eos_token_id"), -1)
  assert_eq(get_array(no_eos_arr, "allowed_token_ids"), [])

  // Object with omitted eos_token_id auto-detects "<eos>"
  let omitted_eos_obj = parse_json_obj(
    @playground_bridge.step_decode_playground(
      "root ::= \"a\"", "gbnf", "a", "{\"tokens\": [\"a\", \"<eos>\"]}",
    ),
  )
  assert_eq(get_bool(omitted_eos_obj, "ok"), true)
  assert_eq(get_bool(omitted_eos_obj, "is_complete"), true)
  assert_eq(get_int(omitted_eos_obj, "eos_token_id"), 1)
  assert_eq(get_array(omitted_eos_obj, "allowed_token_ids"), [Json::number(1.0)])

  // Object with explicit "eos_token_id": null disables EOS (-1)
  let null_eos_obj = parse_json_obj(
    @playground_bridge.step_decode_playground(
      "root ::= \"a\"", "gbnf", "a", "{\"tokens\": [\"<eos>\", \"a\"], \"eos_token_id\": null}",
    ),
  )
  assert_eq(get_bool(null_eos_obj, "ok"), true)
  assert_eq(get_bool(null_eos_obj, "is_complete"), true)
  assert_eq(get_int(null_eos_obj, "eos_token_id"), -1)
  assert_eq(get_array(null_eos_obj, "allowed_token_ids"), [])

  // Custom non-zero EOS token ("</s>" at index 1)
  let custom_eos = parse_json_obj(
    @playground_bridge.step_decode_playground(
      "root ::= \"hello\"", "gbnf", "hello", "{\"tokens\": [\"hello\", \"</s>\"], \"eos_token_id\": 1}",
    ),
  )
  assert_eq(get_bool(custom_eos, "ok"), true)
  assert_eq(get_bool(custom_eos, "is_complete"), true)
  assert_eq(get_int(custom_eos, "eos_token_id"), 1)
  assert_eq(get_array(custom_eos, "allowed_token_ids"), [Json::number(1.0)])

  // Step 4: rejected mid-string "{\"ok\":nul"
  let s3 = parse_json_obj(
    @playground_bridge.step_decode_playground(
      gbnf, "gbnf", "{\"ok\":nul", vocab,
    ),
  )
  assert_eq(get_bool(s3, "ok"), true)
  assert_eq(get_bool(s3, "accepted"), false)
  assert_eq(get_int(s3, "valid_prefix_len"), 6)
  assert_eq(get_int(s3, "rejection_index"), 6)
  assert_eq(get_bool(s3, "is_complete"), false)
  assert_eq(get_string(s3, "error").contains("6"), true)
  assert_eq(get_array(s3, "allowed_token_ids"), [
    Json::number(2.0),
    Json::number(3.0),
  ])

  // Step 5: over-long after complete prefix "{\"ok\":true}x"
  let s4 = parse_json_obj(
    @playground_bridge.step_decode_playground(
      gbnf, "gbnf", "{\"ok\":true}x", vocab,
    ),
  )
  assert_eq(get_bool(s4, "accepted"), false)
  assert_eq(get_int(s4, "valid_prefix_len"), 11)
  assert_eq(get_int(s4, "rejection_index"), 11)
  assert_eq(get_bool(s4, "is_complete"), false)
}

///|
test "step_decode_playground: schema mode, Unicode scalar indexing, and error paths" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "tag": { "type": "string", "pattern": "^[A-Z]{2}$" },
    #|    "n": { "type": "integer", "minimum": 1, "maximum": 9 }
    #|  },
    #|  "required": ["tag", "n"],
    #|  "additionalProperties": false
    #|}
  let vocab = "{\"tokens\": [\"<eos>\", \"{\", \"\\\"tag\\\":\", \"\\\"AB\\\"\", \"1\", \"99\"], \"eos_token_id\": 0}"
  let valid_done = parse_json_obj(
    @playground_bridge.step_decode_playground(
      schema, "schema", "{\"tag\":\"AB\",\"n\":5}", vocab,
    ),
  )
  assert_eq(get_bool(valid_done, "ok"), true)
  assert_eq(get_bool(valid_done, "accepted"), true)
  assert_eq(get_bool(valid_done, "is_complete"), true)
  assert_eq(get_array(valid_done, "allowed_token_ids"), [Json::number(0.0)])

  // Unicode scalar counting: "😀!" -> codepoint index 1 rejected for "😀" followed by "!"
  let uni = parse_json_obj(
    @playground_bridge.step_decode_playground(
      "root ::= \"😀\" \"a\"", "gbnf", "😀!", "",
    ),
  )
  assert_eq(get_bool(uni, "ok"), true)
  assert_eq(get_bool(uni, "accepted"), false)
  assert_eq(get_int(uni, "valid_prefix_len"), 1)
  assert_eq(get_int(uni, "rejection_index"), 1)

  // Invalid mode & invalid vocab_json & invalid grammar
  let bad_mode = parse_json_obj(
    @playground_bridge.step_decode_playground("root ::= \"a\"", "xml", "a", ""),
  )
  assert_eq(get_bool(bad_mode, "ok"), false)
  assert_eq(get_string(bad_mode, "error").contains("Unsupported mode"), true)

  let bad_vocab = parse_json_obj(
    @playground_bridge.step_decode_playground(
      "root ::= \"a\"", "gbnf", "", "{bad",
    ),
  )
  assert_eq(get_bool(bad_vocab, "ok"), false)
  assert_eq(get_int(bad_vocab, "eos_token_id"), -1)

  let bad_eos = parse_json_obj(
    @playground_bridge.step_decode_playground(
      "root ::= \"a\"", "gbnf", "", "{\"tokens\":[\"a\"],\"eos_token_id\":1.5}",
    ),
  )
  assert_eq(get_bool(bad_eos, "ok"), false)

  let overflow_eos_hi = parse_json_obj(
    @playground_bridge.step_decode_playground(
      "root ::= \"a\"", "gbnf", "", "{\"tokens\":[\"a\"],\"eos_token_id\":2147483648}",
    ),
  )
  assert_eq(get_bool(overflow_eos_hi, "ok"), false)
  assert_eq(get_string(overflow_eos_hi, "error").contains("Int32"), true)

  let overflow_eos_lo = parse_json_obj(
    @playground_bridge.step_decode_playground(
      "root ::= \"a\"", "gbnf", "", "{\"tokens\":[\"a\"],\"eos_token_id\":-2147483649}",
    ),
  )
  assert_eq(get_bool(overflow_eos_lo, "ok"), false)
  assert_eq(get_string(overflow_eos_lo, "error").contains("Int32"), true)
}

///|
test "format_allowed_ranges: formatting single chars, ranges, escapes, and truncation" {
  assert_eq(@playground_bridge.format_allowed_ranges([]), "")
  let s = @playground_bridge.format_allowed_ranges([
    { start: 10, end: 10, },
    { start: 48, end: 57, },
    { start: 97, end: 122, },
  ])
  assert_eq(s, "'\\n', 0-9, a-z")

  let many : Array[@gbnf.CharRange] = []
  for i = 0; i < 18; i = i + 1 {
    let cp = 0x4E00 + i * 2
    many.push({ start: cp, end: cp, })
  }
  let truncated = @playground_bridge.format_allowed_ranges(many)
  assert_eq(truncated.contains("U+4E00"), true)
  assert_eq(truncated.contains("(+2 more)"), true)
}

///|
test "validate_draft2020_playground: valid, invalid details, format_assertion, and errors" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "email": { "type": "string", "format": "email" },
    #|    "nums": { "type": "array", "items": { "type": "number", "multipleOf": 0.25 }, "uniqueItems": true }
    #|  },
    #|  "required": ["email", "nums"]
    #|}

  // Valid with format_assertion = true
  let ok_res = parse_json_obj(
    @playground_bridge.validate_draft2020_playground(
      schema, "{\"email\":\"dev@moonbit.org\",\"nums\":[0.25,0.5]}", true,
    ),
  )
  assert_eq(get_bool(ok_res, "ok"), true)
  assert_eq(get_bool(ok_res, "valid"), true)
  assert_eq(get_array(ok_res, "errors").length(), 0)
  assert_eq(ok_res.get("error"), Some(Json::null()))

  // Invalid email: annotation-only (format_assertion = false) passes; strict (true) fails
  let loose_res = parse_json_obj(
    @playground_bridge.validate_draft2020_playground(
      schema, "{\"email\":\"not-an-email\",\"nums\":[0.25]}", false,
    ),
  )
  assert_eq(get_bool(loose_res, "ok"), true)
  assert_eq(get_bool(loose_res, "valid"), true)

  let strict_res = parse_json_obj(
    @playground_bridge.validate_draft2020_playground(
      schema, "{\"email\":\"not-an-email\",\"nums\":[0.25]}", true,
    ),
  )
  assert_eq(get_bool(strict_res, "ok"), true)
  assert_eq(get_bool(strict_res, "valid"), false)
  let strict_errs = get_array(strict_res, "errors")
  assert_eq(strict_errs.length() >= 1, true)
  let first_err = as_obj(strict_errs[0])
  assert_eq(get_string(first_err, "keyword"), "format")
  assert_eq(get_string(first_err, "instance_path").contains("email"), true)
  assert_eq(get_string(first_err, "schema_path").length() > 0, true)
  assert_eq(get_string(first_err, "message").length() > 0, true)

  // Invalid uniqueItems + multipleOf
  let dup_res = parse_json_obj(
    @playground_bridge.validate_draft2020_playground(
      schema, "{\"email\":\"a@b.co\",\"nums\":[0.25,0.25]}", false,
    ),
  )
  assert_eq(get_bool(dup_res, "ok"), true)
  assert_eq(get_bool(dup_res, "valid"), false)
  let dup_errs = get_array(dup_res, "errors")
  assert_eq(dup_errs.length() >= 1, true)
  assert_eq(get_string(as_obj(dup_errs[0]), "keyword"), "uniqueItems")

  // Malformed JSON instance -> ok: false
  let bad_inst = parse_json_obj(
    @playground_bridge.validate_draft2020_playground(schema, "{bad", false),
  )
  assert_eq(get_bool(bad_inst, "ok"), false)
  assert_eq(get_bool(bad_inst, "valid"), false)
  assert_eq(get_string(bad_inst, "error").length() > 0, true)
}

///|
test "compile_schema_playground: reports Layer 1 vs Layer 2 routing and invalid schemas" {
  // Provably exact Draft 2020-12 CFG schema -> ok: true, layer2_supported: true, decoder_mode: "layer1_pure_gbnf"
  let l1_schema = "{\"type\":\"string\",\"minLength\":1,\"maxLength\":16}"
  let l1 = parse_json_obj(
    @playground_bridge.compile_schema_playground(l1_schema),
  )
  assert_eq(get_bool(l1, "ok"), true)
  assert_eq(get_bool(l1, "layer2_supported"), true)
  assert_eq(get_string(l1, "decoder_mode"), "layer1_pure_gbnf")

  // Layer 2-only schema -> ok: false (Layer 1 fail-closed), layer2_supported: true, decoder_mode: "layer2_stateful"
  let l2_schema =
    #|{
    #|  "type": "array",
    #|  "items": { "type": "number", "multipleOf": 0.25 },
    #|  "uniqueItems": true
    #|}
  let l2 = parse_json_obj(
    @playground_bridge.compile_schema_playground(l2_schema),
  )
  assert_eq(get_bool(l2, "ok"), false)
  assert_eq(get_bool(l2, "layer2_supported"), true)
  assert_eq(get_string(l2, "decoder_mode"), "layer2_stateful")
  assert_eq(get_string(l2, "domain_gbnf").contains("root ::="), true)

  // Invalid JSON -> ok: false, layer2_supported: false, decoder_mode: "invalid"
  let bad = parse_json_obj(@playground_bridge.compile_schema_playground("{bad"))
  assert_eq(get_bool(bad, "ok"), false)
  assert_eq(get_bool(bad, "layer2_supported"), false)
  assert_eq(get_string(bad, "decoder_mode"), "invalid")
}

///|
test "step_decode_playground: Layer 1/2 auto-routing, uniqueItems, multipleOf, oneOf, if/then/else, strict format" {
  // GBNF reports decoder_mode == "gbnf"
  let gbnf_step = parse_json_obj(
    @playground_bridge.step_decode_playground(
      "root ::= \"ok\"", "gbnf", "ok", "[\"<eos>\",\"ok\"]",
    ),
  )
  assert_eq(get_bool(gbnf_step, "ok"), true)
  assert_eq(get_string(gbnf_step, "decoder_mode"), "gbnf")
  assert_eq(gbnf_step.get("layer2_error"), Some(Json::null()))

  // Exact Draft 2020-12 CFG schema auto-routes to layer1_pure_gbnf; schema_layer2 forces layer2_stateful
  let l1_exact = "{\"type\":\"string\",\"minLength\":1,\"maxLength\":9}"
  let l1_auto = parse_json_obj(
    @playground_bridge.step_decode_playground(
      l1_exact, "schema", "\"hi\"", "[\"<eos>\",\"a\"]",
    ),
  )
  assert_eq(get_bool(l1_auto, "ok"), true)
  assert_eq(get_bool(l1_auto, "is_complete"), true)
  assert_eq(get_string(l1_auto, "decoder_mode"), "layer1_pure_gbnf")

  let l1_schema = "{\"type\":\"integer\",\"minimum\":1,\"maximum\":9}"
  let l1_forced = parse_json_obj(
    @playground_bridge.step_decode_playground(
      l1_schema, "schema_layer2", "5", "[\"<eos>\",\"5\"]",
    ),
  )
  assert_eq(get_bool(l1_forced, "ok"), true)
  assert_eq(get_bool(l1_forced, "is_complete"), true)
  assert_eq(get_string(l1_forced, "decoder_mode"), "layer2_stateful")
  assert_eq(
    get_array(l1_forced, "allowed_token_ids").contains(Json::number(0.0)),
    true,
  )

  let l1_forced_oob = parse_json_obj(
    @playground_bridge.step_decode_playground(
      l1_schema, "schema_layer2", "55", "[\"<eos>\",\"5\"]",
    ),
  )
  assert_eq(get_bool(l1_forced_oob, "ok"), true)
  assert_eq(get_bool(l1_forced_oob, "is_complete"), false)
  assert_eq(
    get_array(l1_forced_oob, "allowed_token_ids").contains(Json::number(0.0)),
    false,
  )

  // schema_strict_format enforces format_assertion=true
  let email_schema = "{\"type\":\"string\",\"format\":\"email\"}"
  let strict_bad = parse_json_obj(
    @playground_bridge.step_decode_playground(
      email_schema, "schema_strict_format", "\"not-an-email\"", "[\"<eos>\"]",
    ),
  )
  assert_eq(get_bool(strict_bad, "ok"), true)
  assert_eq(get_string(strict_bad, "decoder_mode"), "layer2_stateful")
  assert_eq(get_bool(strict_bad, "is_complete"), false)
  assert_eq(get_array(strict_bad, "allowed_token_ids"), [])

  let strict_ok = parse_json_obj(
    @playground_bridge.step_decode_playground(
      email_schema, "schema_strict_format", "\"user@example.com\"", "[\"<eos>\"]",
    ),
  )
  assert_eq(get_bool(strict_ok, "ok"), true)
  assert_eq(get_bool(strict_ok, "accepted"), true)
  assert_eq(get_bool(strict_ok, "is_complete"), true)
  assert_eq(get_array(strict_ok, "allowed_token_ids"), [Json::number(0.0)])

  // Layer 2: uniqueItems + multipleOf mid-stream pruning & vocab masking
  let unique_schema =
    #|{
    #|  "type": "array",
    #|  "items": { "type": "number", "multipleOf": 0.25 },
    #|  "uniqueItems": true,
    #|  "minItems": 2
    #|}
  let unique_vocab = "[\"<eos>\",\"0.25]\",\"0.3]\",\"0.5]\",\"1.25]\"]"
  let mid_unique = parse_json_obj(
    @playground_bridge.step_decode_playground(
      unique_schema, "schema", "[0.25,", unique_vocab,
    ),
  )
  assert_eq(get_bool(mid_unique, "ok"), true)
  assert_eq(get_bool(mid_unique, "accepted"), true)
  assert_eq(get_bool(mid_unique, "is_complete"), false)
  assert_eq(get_string(mid_unique, "decoder_mode"), "layer2_stateful")
  // "0.25]" (duplicate) and "0.3]" (not multipleOf 0.25) and "<eos>" are pruned; "0.5]" (#3) and "1.25]" (#4) allowed
  assert_eq(get_array(mid_unique, "allowed_token_ids"), [
    Json::number(3.0),
    Json::number(4.0),
  ])

  let dup_rejected = parse_json_obj(
    @playground_bridge.step_decode_playground(
      unique_schema, "schema", "[0.25,0.25]", unique_vocab,
    ),
  )
  assert_eq(get_bool(dup_rejected, "ok"), true)
  assert_eq(get_bool(dup_rejected, "accepted"), false)
  assert_eq(get_string(dup_rejected, "decoder_mode"), "layer2_stateful")
  assert_eq(get_string(dup_rejected, "layer2_error").length() > 0, true)

  let valid_unique = parse_json_obj(
    @playground_bridge.step_decode_playground(
      unique_schema, "schema", "[0.25,0.5]", unique_vocab,
    ),
  )
  assert_eq(get_bool(valid_unique, "ok"), true)
  assert_eq(get_bool(valid_unique, "accepted"), true)
  assert_eq(get_bool(valid_unique, "is_complete"), true)
  assert_eq(get_array(valid_unique, "allowed_token_ids"), [Json::number(0.0)])

  // Layer 2: Overlapping oneOf (multipleOf 3 XOR multipleOf 5) blocks <eos> on 15
  let oneof_schema =
    #|{
    #|  "type": "integer",
    #|  "oneOf": [
    #|    { "multipleOf": 3 },
    #|    { "multipleOf": 5 }
    #|  ]
    #|}
  let oneof_vocab = "[\"<eos>\",\"3\",\"5\"]"
  let oneof_9 = parse_json_obj(
    @playground_bridge.step_decode_playground(
      oneof_schema, "schema", "9", oneof_vocab,
    ),
  )
  assert_eq(get_bool(oneof_9, "ok"), true)
  assert_eq(get_bool(oneof_9, "accepted"), true)
  assert_eq(get_bool(oneof_9, "is_complete"), true)
  assert_eq(get_string(oneof_9, "decoder_mode"), "layer2_stateful")
  assert_eq(
    get_array(oneof_9, "allowed_token_ids").contains(Json::number(0.0)),
    true,
  )

  let oneof_15 = parse_json_obj(
    @playground_bridge.step_decode_playground(
      oneof_schema, "schema", "15", oneof_vocab,
    ),
  )
  assert_eq(get_bool(oneof_15, "ok"), true)
  assert_eq(get_bool(oneof_15, "accepted"), true)
  assert_eq(get_bool(oneof_15, "is_complete"), false)
  assert_eq(
    get_array(oneof_15, "allowed_token_ids").contains(Json::number(0.0)),
    false,
  )
  assert_eq(get_string(oneof_15, "eos_block_reason").contains("oneOf"), true)

  // Layer 2: if/then/else + unevaluatedProperties
  let cond_schema =
    #|{
    #|  "type": "object",
    #|  "properties": { "kind": { "enum": ["card", "cash"] } },
    #|  "required": ["kind"],
    #|  "if": { "properties": { "kind": { "const": "card" } }, "required": ["kind"] },
    #|  "then": { "properties": { "last4": { "type": "string", "pattern": "^[0-9]{4}$" } }, "required": ["last4"] },
    #|  "else": { "properties": { "currency": { "enum": ["USD", "EUR"] } }, "required": ["currency"] },
    #|  "unevaluatedProperties": false
    #|}
  let cond_ok = parse_json_obj(
    @playground_bridge.step_decode_playground(
      cond_schema, "schema", "{\"kind\":\"card\",\"last4\":\"4242\"}", "[\"<eos>\"]",
    ),
  )
  assert_eq(get_bool(cond_ok, "ok"), true)
  assert_eq(get_bool(cond_ok, "accepted"), true)
  assert_eq(get_bool(cond_ok, "is_complete"), true)
  assert_eq(get_string(cond_ok, "decoder_mode"), "layer2_stateful")
  assert_eq(get_array(cond_ok, "allowed_token_ids"), [Json::number(0.0)])

  let cond_extra = parse_json_obj(
    @playground_bridge.step_decode_playground(
      cond_schema, "schema", "{\"kind\":\"card\",\"last4\":\"4242\",\"extra\":1}",
      "[\"<eos>\"]",
    ),
  )
  assert_eq(get_bool(cond_extra, "ok"), true)
  assert_eq(get_bool(cond_extra, "is_complete"), false)
  assert_eq(get_array(cond_extra, "allowed_token_ids"), [])
}
