///|
test "draft2020_validator: boolean schemas and basic API" {
  let v_true = @moon-gbnf.Draft202012Validator::new("true").unwrap()
  assert_eq(v_true.is_valid("123"), true)
  assert_eq(v_true.is_valid("{\"a\":1}"), true)
  assert_eq(v_true.is_valid("not json"), false)

  let v_false = @moon-gbnf.Draft202012Validator::new("false").unwrap()
  assert_eq(v_false.is_valid("null"), false)
  let res_false = v_false.validate("1").unwrap()
  assert_eq(res_false.valid, false)
  assert_eq(res_false.errors.length(), 1)
  assert_eq(res_false.errors[0].keyword, "false")
  assert_true(Show::to_string(res_false).contains("valid=false"))
  assert_true(Show::to_string(res_false.errors[0]).contains("keyword=false"))

  // One-shot convenience function & validate_json
  let one_shot = @moon-gbnf.validate_draft2020_12(
    "{\"type\":\"integer\"}", "42.0",
  ).unwrap()
  assert_eq(one_shot.valid, true)
  let one_shot_fail = @moon-gbnf.validate_draft2020_12(
    "{\"type\":\"integer\"}", "42.5",
  ).unwrap()
  assert_eq(one_shot_fail.valid, false)

  let v_int = @moon-gbnf.Draft202012Validator::new("{\"type\":\"integer\"}").unwrap()
  let exact_val = @json.parse("1e3", preserve_number_repr=true)
  assert_eq(v_int.validate_json(exact_val).unwrap().valid, true)
}

///|
test "draft2020_validator: error variants and diagnostics" {
  match @moon-gbnf.Draft202012Validator::new("{bad") {
    Err(@moon-gbnf.Draft202012Error::InvalidJson(_)) => ()
    _ => fail("expected InvalidJson")
  }
  match @moon-gbnf.Draft202012Validator::new("123") {
    Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)) => ()
    _ => fail("expected InvalidSchema")
  }
  let v_ref = @moon-gbnf.Draft202012Validator::new(
    "{\"$ref\":\"#/$defs/missing\"}",
  ).unwrap()
  match v_ref.validate("1") {
    Err(@moon-gbnf.Draft202012Error::UnresolvedRef(msg)) =>
      assert_true(msg.contains("missing"))
    _ => fail("expected UnresolvedRef")
  }
  let v_regex = @moon-gbnf.Draft202012Validator::new(
    "{\"pattern\":\"[unterminated\"}",
  ).unwrap()
  match v_regex.validate("\"abc\"") {
    Err(@moon-gbnf.Draft202012Error::InvalidRegex(_)) => ()
    _ => fail("expected InvalidRegex")
  }
  let v_cycle = @moon-gbnf.Draft202012Validator::new("{\"$ref\":\"#\"}").unwrap()
  match v_cycle.validate("1") {
    Err(@moon-gbnf.Draft202012Error::EvaluationLimit(msg)) =>
      assert_true(msg.contains("depth"))
    _ => fail("expected depth EvaluationLimit")
  }
  assert_true(
    Show::to_string(@moon-gbnf.Draft202012Error::InvalidJson("x")).contains(
      "InvalidJson",
    ),
  )
  assert_true(
    Show::to_string(@moon-gbnf.Draft202012Error::InvalidSchema("x")).contains(
      "InvalidSchema",
    ),
  )
  assert_true(
    Show::to_string(@moon-gbnf.Draft202012Error::UnresolvedRef("x")).contains(
      "UnresolvedRef",
    ),
  )
  assert_true(
    Show::to_string(@moon-gbnf.Draft202012Error::InvalidRegex("x")).contains(
      "InvalidRegex",
    ),
  )
}

///|
test "draft2020_validator: unevaluatedProperties and unevaluatedItems annotations" {
  // contains annotates matched items for unevaluatedItems
  let s_contains =
    #|{
    #|  "prefixItems": [{ "type": "string" }],
    #|  "contains": { "type": "number" },
    #|  "minContains": 0,
    #|  "unevaluatedItems": false
    #|}
  let v_c = @moon-gbnf.Draft202012Validator::new(s_contains).unwrap()
  assert_eq(v_c.is_valid("[\"a\", 1, 2]"), true)
  assert_eq(v_c.is_valid("[\"a\", 1, true]"), false)
  assert_eq(v_c.is_valid("[\"a\"]"), true)

  // not must NOT leak annotations
  let s_not =
    #|{
    #|  "properties": { "a": true },
    #|  "not": { "not": { "properties": { "b": true } } },
    #|  "unevaluatedProperties": false
    #|}
  let v_n = @moon-gbnf.Draft202012Validator::new(s_not).unwrap()
  assert_eq(v_n.is_valid("{\"a\":1}"), true)
  assert_eq(v_n.is_valid("{\"a\":1,\"b\":2}"), false)

  // if/then/else annotations: passing if merges if + then; failing if discards if and merges else
  let s_ite =
    #|{
    #|  "if": { "properties": { "kind": { "const": "a" } }, "required": ["kind"] },
    #|  "then": { "properties": { "x": { "type": "integer" } } },
    #|  "else": { "properties": { "y": { "type": "string" } } },
    #|  "unevaluatedProperties": false
    #|}
  let v_ite = @moon-gbnf.Draft202012Validator::new(s_ite).unwrap()
  assert_eq(v_ite.is_valid("{\"kind\":\"a\",\"x\":1}"), true)
  assert_eq(v_ite.is_valid("{\"kind\":\"a\",\"y\":\"hi\"}"), false)
  assert_eq(v_ite.is_valid("{\"y\":\"hi\"}"), true)
  assert_eq(v_ite.is_valid("{\"kind\":\"b\",\"y\":\"hi\"}"), false)
}

///|
test "draft2020_validator: vocabulary and format assertion" {
  let meta_no_val =
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "$id": "https://example.com/meta-no-val",
    #|  "$vocabulary": {
    #|    "https://json-schema.org/draft/2020-12/vocab/core": true,
    #|    "https://json-schema.org/draft/2020-12/vocab/applicator": true
    #|  }
    #|}
  let schema =
    #|{
    #|  "$schema": "https://example.com/meta-no-val",
    #|  "properties": { "n": { "minimum": 100 } }
    #|}
  let remotes : Map[String, String] = Map([
    ("https://example.com/meta-no-val", meta_no_val),
  ])
  let v = @moon-gbnf.Draft202012Validator::new(schema, remotes~).unwrap()
  assert_eq(v.is_valid("{\"n\": 1}"), true)

  // Format assertion via flag vs annotation default
  let fmt_schema = "{\"type\":\"string\",\"format\":\"email\"}"
  assert_eq(
    @moon-gbnf.validate_draft2020_12(fmt_schema, "\"not-an-email\"").unwrap().valid,
    true,
  )
  assert_eq(
    @moon-gbnf.validate_draft2020_12(
      fmt_schema,
      "\"not-an-email\"",
      format_assertion=true,
    ).unwrap().valid,
    false,
  )
  assert_eq(
    @moon-gbnf.validate_draft2020_12(
      fmt_schema,
      "\"alice@example.com\"",
      format_assertion=true,
    ).unwrap().valid,
    true,
  )

  // Unknown required vocabulary should fail initialization
  let meta_unknown_req =
    #|{
    #|  "$id": "https://example.com/meta-unknown-req",
    #|  "$vocabulary": {
    #|    "https://json-schema.org/draft/2020-12/vocab/core": true,
    #|    "https://example.com/vocab/unknown": true
    #|  }
    #|}
  let remotes2 : Map[String, String] = Map([
    ("https://example.com/meta-unknown-req", meta_unknown_req),
  ])
  match
    @moon-gbnf.Draft202012Validator::new(
      "{\"$schema\":\"https://example.com/meta-unknown-req\"}",
      remotes=remotes2,
    ) {
    Err(@moon-gbnf.Draft202012Error::InvalidSchema(_)) => ()
    _ => fail("expected InvalidSchema for unknown required vocab")
  }
}

///|
test "draft2020_validator: dynamicRef bookend, unicode length, and exact decimals" {
  let schema =
    #|{
    #|  "$id": "https://example.com/strict-tree",
    #|  "$dynamicAnchor": "node",
    #|  "$ref": "https://example.com/tree",
    #|  "unevaluatedProperties": false
    #|}
  let tree =
    #|{
    #|  "$id": "https://example.com/tree",
    #|  "$dynamicAnchor": "node",
    #|  "type": "object",
    #|  "properties": {
    #|    "data": { "type": "number", "multipleOf": 0.5 },
    #|    "tag": { "type": "string", "minLength": 2, "maxLength": 2 },
    #|    "children": { "type": "array", "items": { "$dynamicRef": "#node" } }
    #|  }
    #|}
  let remotes : Map[String, String] = Map([("https://example.com/tree", tree)])
  let v = @moon-gbnf.Draft202012Validator::new(schema, remotes~).unwrap()
  assert_eq(
    v.is_valid(
      "{\"data\":1e308,\"tag\":\"\u{1F432}\u{1F432}\",\"children\":[{\"data\":2.5}]}",
    ),
    true,
  )
  assert_eq(v.is_valid("{\"children\":[{\"typo\":1}]}"), false)
  assert_eq(v.is_valid("{\"data\":1.25}"), false)
  assert_eq(v.is_valid("{\"tag\":\"\u{1F432}\"}"), false)
}
