///|
test "compile recursive $ref tree schema" {
  let schema =
    #|{
    #|  "$defs": {
    #|    "Node": {
    #|      "type": "object",
    #|      "properties": {
    #|        "val": { "type": "integer" },
    #|        "children": {
    #|          "type": "array",
    #|          "items": { "$ref": "#/$defs/Node" }
    #|        }
    #|      },
    #|      "required": ["val", "children"]
    #|    }
    #|  },
    #|  "$ref": "#/$defs/Node"
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"val\": 1, \"children\": []}"), true)
  assert_eq(
    cg.matches(
      "{\"val\": 1, \"children\": [{\"val\": 2, \"children\": []}, {\"val\": 3, \"children\": []}]}",
    ),
    true,
  )
  assert_eq(
    cg.matches(
      "{\"val\": 1, \"children\": [{\"val\": \"bad\", \"children\": []}]}",
    ),
    false,
  )
}

///|
test "compile anyOf, oneOf, and nullable union types" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "id": { "type": ["string", "null"] },
    #|    "payload": {
    #|      "anyOf": [
    #|        { "type": "integer" },
    #|        { "type": "boolean" }
    #|      ]
    #|    }
    #|  },
    #|  "required": ["id", "payload"]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"id\": \"u1\", \"payload\": 42}"), true)
  assert_eq(cg.matches("{\"id\": null, \"payload\": false}"), true)
  assert_eq(cg.matches("{\"id\": 99, \"payload\": true}"), false)
  assert_eq(cg.matches("{\"id\": null, \"payload\": \"str\"}"), false)
}

///|
test "compile string length, array bounds, and built-in formats" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "code": { "type": "string", "minLength": 2, "maxLength": 4 },
    #|    "date": { "type": "string", "format": "date" },
    #|    "nums": { "type": "array", "items": { "type": "integer" }, "minItems": 1, "maxItems": 3 }
    #|  },
    #|  "required": ["code", "date", "nums"]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(
    cg.matches("{\"code\": \"ab\", \"date\": \"2026-12-05\", \"nums\": [1]}"),
    true,
  )
  assert_eq(
    cg.matches(
      "{\"code\": \"abcd\", \"date\": \"2026-01-31\", \"nums\": [1, 2, 3]}",
    ),
    true,
  )
  // code too short
  assert_eq(
    cg.matches("{\"code\": \"a\", \"date\": \"2026-12-05\", \"nums\": [1]}"),
    false,
  )
  // invalid month 13
  assert_eq(
    cg.matches("{\"code\": \"ab\", \"date\": \"2026-13-05\", \"nums\": [1]}"),
    false,
  )
  // nums empty violates minItems=1
  assert_eq(
    cg.matches("{\"code\": \"ab\", \"date\": \"2026-12-05\", \"nums\": []}"),
    false,
  )
  // nums length 4 violates maxItems=3
  assert_eq(
    cg.matches(
      "{\"code\": \"ab\", \"date\": \"2026-12-05\", \"nums\": [1, 2, 3, 4]}",
    ),
    false,
  )
}

///|
test "json schema pattern: anchored vs unanchored string matching" {
  let anchored = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"pattern\": \"^[A-Z]{2}-[0-9]{3}$\"}",
  ).unwrap()
  assert_eq(anchored.matches("\"AB-123\""), true)
  assert_eq(anchored.matches("\"xAB-123\""), false)
  assert_eq(anchored.matches("\"AB-123y\""), false)
  assert_eq(anchored.matches("\"ab-123\""), false)

  let unanchored = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"pattern\": \"foo\"}",
  ).unwrap()
  assert_eq(unanchored.matches("\"foo\""), true)
  assert_eq(unanchored.matches("\"prefix \\\"foo\\\" suffix\""), true)
  assert_eq(unanchored.matches("\"bar\""), false)
}

///|
test "json schema pattern: top-level alternation precedence and escapes" {
  let alt_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"pattern\": \"^a|b$\"}",
  ).unwrap()
  assert_eq(alt_cg.matches("\"axy\""), true)
  assert_eq(alt_cg.matches("\"xyb\""), true)
  assert_eq(alt_cg.matches("\"xay\""), false)

  let esc_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"pattern\": \"^a\\\"b\\\\\\\\c\\\\nd$\"}",
  ).unwrap()
  assert_eq(esc_cg.matches("\"a\\\"b\\\\c\\nd\""), true)
  assert_eq(esc_cg.matches("\"a\\\"bc\\nd\""), false)
}

///|
test "json schema pattern: empty ^$, typeless inference, and unknown format" {
  let empty_pat = @moon-gbnf.compile_json_schema("{\"pattern\": \"^$\"}").unwrap()
  assert_eq(empty_pat.matches("\"\""), true)
  assert_eq(empty_pat.matches("\"a\""), false)

  // Unknown format 'uri' does not block pattern
  let uri_pat = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"format\": \"uri\", \"pattern\": \"^https://[a-z]+\\\\.org$\"}",
  ).unwrap()
  assert_eq(uri_pat.matches("\"https://moonbit.org\""), true)
  assert_eq(uri_pat.matches("\"http://moonbit.org\""), false)
}

///|
test "json schema pattern: inside object properties and array items" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "tags": {
    #|      "type": "array",
    #|      "items": { "type": "string", "pattern": "^[a-z]+_[0-9]+$" }
    #|    }
    #|  },
    #|  "required": ["tags"]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"tags\": [\"v_1\", \"ok_99\"]}"), true)
  assert_eq(cg.matches("{\"tags\": [\"bad\"]}"), false)
}

///|
test "json schema pattern: minLength 0 allowed, positive minLength/maxLength or enforced format rejected" {
  // Vacuous minLength: 0 is allowed with pattern
  let ok_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"pattern\": \"^ok$\", \"minLength\": 0}",
  ).unwrap()
  assert_eq(ok_cg.matches("\"ok\""), true)
  assert_eq(ok_cg.matches("\"\""), false)

  // pattern + minLength > 0 rejected
  match
    @moon-gbnf.compile_json_schema(
      "{\"type\": \"string\", \"pattern\": \"^a+$\", \"minLength\": 2}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for pattern + minLength > 0")
  }
  // pattern + maxLength rejected
  match
    @moon-gbnf.compile_json_schema(
      "{\"type\": \"string\", \"pattern\": \"^a+$\", \"maxLength\": 5}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for pattern + maxLength")
  }
  // pattern + enforced format rejected
  match
    @moon-gbnf.compile_json_schema(
      "{\"type\": \"string\", \"pattern\": \"^2026\", \"format\": \"date\"}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for pattern + format date")
  }
}

///|
test "json schema pattern: unsupported regex and invalid syntax map to UnsupportedSchema" {
  let bad_patterns = [
    "\"(a)\\\\1\"", "\"(?=a)b\"", "\"[z-a]\"", "\"(unclosed\"",
  ]
  for p in bad_patterns {
    match
      @moon-gbnf.compile_json_schema(
        "{\"type\": \"string\", \"pattern\": \{p}}",
      ) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
      _ => abort("expected UnsupportedSchema for pattern \{p}")
    }
  }
}

///|
test "json schema integer bounds: single-digit and zero edge cases" {
  let zero_only = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": 0, \"maximum\": 0}",
  ).unwrap()
  assert_eq(zero_only.matches("0"), true)
  assert_eq(zero_only.matches("-0"), false)
  assert_eq(zero_only.matches("00"), false)
  assert_eq(zero_only.matches("1"), false)

  let neg_seven = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": -7, \"maximum\": -7}",
  ).unwrap()
  assert_eq(neg_seven.matches("-7"), true)
  assert_eq(neg_seven.matches("7"), false)
  assert_eq(neg_seven.matches("-07"), false)
}

///|
test "json schema integer bounds: multi-digit positive range without leading zeros" {
  let cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": 123, \"maximum\": 4567}",
  ).unwrap()
  assert_eq(cg.matches("123"), true)
  assert_eq(cg.matches("999"), true)
  assert_eq(cg.matches("1000"), true)
  assert_eq(cg.matches("4567"), true)
  assert_eq(cg.matches("122"), false)
  assert_eq(cg.matches("4568"), false)
  assert_eq(cg.matches("0123"), false)
  assert_eq(cg.matches("+123"), false)
}

///|
test "json schema integer bounds: zero to 999999 and 32-bit unsigned max" {
  let cg1 = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": 0, \"maximum\": 999999}",
  ).unwrap()
  assert_eq(cg1.matches("0"), true)
  assert_eq(cg1.matches("42"), true)
  assert_eq(cg1.matches("999999"), true)
  assert_eq(cg1.matches("1000000"), false)
  assert_eq(cg1.matches("-1"), false)
  assert_eq(cg1.matches("05"), false)

  let u32_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": 0, \"maximum\": 4294967295}",
  ).unwrap()
  assert_eq(u32_cg.matches("0"), true)
  assert_eq(u32_cg.matches("4294967295"), true)
  assert_eq(u32_cg.matches("4294967296"), false)
  assert_eq(u32_cg.matches("-1"), false)
}

///|
test "json schema integer bounds: negative-only and straddling zero" {
  let neg_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": -100, \"maximum\": -5}",
  ).unwrap()
  assert_eq(neg_cg.matches("-100"), true)
  assert_eq(neg_cg.matches("-50"), true)
  assert_eq(neg_cg.matches("-5"), true)
  assert_eq(neg_cg.matches("-101"), false)
  assert_eq(neg_cg.matches("-4"), false)
  assert_eq(neg_cg.matches("0"), false)
  assert_eq(neg_cg.matches("-0"), false)

  let straddle = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": -50, \"maximum\": 50}",
  ).unwrap()
  assert_eq(straddle.matches("-50"), true)
  assert_eq(straddle.matches("-1"), true)
  assert_eq(straddle.matches("0"), true)
  assert_eq(straddle.matches("50"), true)
  assert_eq(straddle.matches("-51"), false)
  assert_eq(straddle.matches("51"), false)
  assert_eq(straddle.matches("-0"), false)
}

///|
test "json schema integer bounds: one-sided minimum or maximum" {
  let ge100 = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": 100}",
  ).unwrap()
  assert_eq(ge100.matches("99"), false)
  assert_eq(ge100.matches("100"), true)
  assert_eq(ge100.matches("9999999"), true)
  assert_eq(ge100.matches("-100"), false)

  let le_neg5 = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"maximum\": -5}",
  ).unwrap()
  assert_eq(le_neg5.matches("-5"), true)
  assert_eq(le_neg5.matches("-9999"), true)
  assert_eq(le_neg5.matches("-4"), false)
  assert_eq(le_neg5.matches("0"), false)

  let ge_neg10 = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": -10}",
  ).unwrap()
  assert_eq(ge_neg10.matches("-10"), true)
  assert_eq(ge_neg10.matches("0"), true)
  assert_eq(ge_neg10.matches("12345"), true)
  assert_eq(ge_neg10.matches("-11"), false)

  let le42 = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"maximum\": 42}",
  ).unwrap()
  assert_eq(le42.matches("-999"), true)
  assert_eq(le42.matches("0"), true)
  assert_eq(le42.matches("42"), true)
  assert_eq(le42.matches("43"), false)
}

///|
test "json schema integer bounds: exclusiveMinimum, exclusiveMaximum, and fractional bounds" {
  let excl = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"exclusiveMinimum\": 0, \"exclusiveMaximum\": 5}",
  ).unwrap()
  assert_eq(excl.matches("0"), false)
  assert_eq(excl.matches("1"), true)
  assert_eq(excl.matches("4"), true)
  assert_eq(excl.matches("5"), false)

  let frac = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": 1.5, \"maximum\": 2.5}",
  ).unwrap()
  assert_eq(frac.matches("1"), false)
  assert_eq(frac.matches("2"), true)
  assert_eq(frac.matches("3"), false)

  let neg_frac = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"exclusiveMinimum\": -2.5, \"exclusiveMaximum\": -0.5}",
  ).unwrap()
  assert_eq(neg_frac.matches("-3"), false)
  assert_eq(neg_frac.matches("-2"), true)
  assert_eq(neg_frac.matches("-1"), true)
  assert_eq(neg_frac.matches("0"), false)
}

///|
test "json schema integer bounds: Draft-04 boolean exclusiveMinimum and exclusiveMaximum" {
  let d4 = @moon-gbnf.compile_json_schema(
    "{\"type\": \"integer\", \"minimum\": 10, \"exclusiveMinimum\": true, \"maximum\": 13, \"exclusiveMaximum\": true}",
  ).unwrap()
  assert_eq(d4.matches("10"), false)
  assert_eq(d4.matches("11"), true)
  assert_eq(d4.matches("12"), true)
  assert_eq(d4.matches("13"), false)
}

///|
test "json schema integer bounds: unsatisfiable min > max returns error" {
  match
    @moon-gbnf.compile_json_schema(
      "{\"type\": \"integer\", \"minimum\": 10, \"maximum\": 5}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for min > max")
  }
  match
    @moon-gbnf.compile_json_schema(
      "{\"type\": \"integer\", \"minimum\": 5, \"exclusiveMaximum\": 5}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for minimum == exclusiveMaximum")
  }
  match
    @moon-gbnf.compile_json_schema(
      "{\"type\": \"integer\", \"minimum\": 1.2, \"maximum\": 1.8}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ =>
      abort("expected UnsupportedSchema for empty integer interval (1.2..1.8)")
  }
}

///|
test "json schema allOf: merging properties and required across branches" {
  let schema =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": { "id": { "type": "integer", "minimum": 1 } },
    #|      "required": ["id"]
    #|    },
    #|    {
    #|      "properties": { "name": { "type": "string", "minLength": 1 } },
    #|      "required": ["name"]
    #|    }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"id\": 1, \"name\": \"alice\"}"), true)
  assert_eq(cg.matches("{\"id\": 0, \"name\": \"alice\"}"), false)
  assert_eq(cg.matches("{\"id\": 1}"), false)
}

///|
test "json schema allOf: $ref + sibling keywords and diamond DAG" {
  let schema =
    #|{
    #|  "$defs": {
    #|    "Entity": {
    #|      "type": "object",
    #|      "properties": { "id": { "type": "string", "pattern": "^[a-z]+$" } },
    #|      "required": ["id"]
    #|    },
    #|    "Timestamped": {
    #|      "allOf": [
    #|        { "$ref": "#/$defs/Entity" },
    #|        { "properties": { "ts": { "type": "integer", "minimum": 0 } }, "required": ["ts"] }
    #|      ]
    #|    }
    #|  },
    #|  "allOf": [
    #|    { "$ref": "#/$defs/Entity" },
    #|    { "$ref": "#/$defs/Timestamped" },
    #|    { "properties": { "active": { "type": "boolean" } }, "required": ["active"] }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(
    cg.matches("{\"id\": \"abc\", \"ts\": 100, \"active\": true}"),
    true,
  )
  assert_eq(
    cg.matches("{\"id\": \"123\", \"ts\": 100, \"active\": true}"),
    false,
  )
  assert_eq(
    cg.matches("{\"id\": \"abc\", \"ts\": -1, \"active\": true}"),
    false,
  )
}

///|
test "json schema allOf: direct cyclic $ref fails cleanly with InvalidRef" {
  let schema =
    #|{
    #|  "$defs": {
    #|    "A": { "allOf": [{ "$ref": "#/$defs/B" }] },
    #|    "B": { "allOf": [{ "$ref": "#/$defs/A" }] }
    #|  },
    #|  "$ref": "#/$defs/A"
    #|}
  match @moon-gbnf.compile_json_schema(schema) {
    Err(@moon-gbnf.SchemaError::InvalidRef(_)) => ()
    _ => abort("expected InvalidRef for cyclic $ref inside allOf")
  }
}

///|
test "json schema allOf: tightening integer bounds and type intersections" {
  let schema =
    #|{
    #|  "allOf": [
    #|    { "type": "number", "minimum": 1, "maximum": 20 },
    #|    { "type": "integer", "minimum": 5, "exclusiveMaximum": 10 }
    #|  ]
    #|}
  let narrowed = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(narrowed.matches("5"), true)
  assert_eq(narrowed.matches("9"), true)
  assert_eq(narrowed.matches("4"), false)
  assert_eq(narrowed.matches("10"), false)
  assert_eq(narrowed.matches("6.5"), false)

  // Incompatible types
  match
    @moon-gbnf.compile_json_schema(
      "{\"allOf\": [{\"type\": \"string\"}, {\"type\": \"integer\"}]}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for incompatible types in allOf")
  }
  // Unsatisfiable tightened bounds
  match
    @moon-gbnf.compile_json_schema(
      "{\"allOf\": [{\"type\": \"integer\", \"minimum\": 10}, {\"maximum\": 5}]}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for unsatisfiable bounds in allOf")
  }
}

///|
test "json schema allOf: const and enum intersection with constraint filtering" {
  let schema =
    #|{
    #|  "allOf": [
    #|    { "type": "integer", "minimum": 5, "maximum": 15 },
    #|    { "enum": [2, 5, 10, 20, "bad"] },
    #|    { "enum": [5, 10, 12] }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("5"), true)
  assert_eq(cg.matches("10"), true)
  assert_eq(cg.matches("2"), false)
  assert_eq(cg.matches("12"), false)
  assert_eq(cg.matches("20"), false)

  match
    @moon-gbnf.compile_json_schema(
      "{\"allOf\": [{\"type\": \"string\"}, {\"const\": 42}]}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for const incompatible with type")
  }
}

///|
test "json schema allOf: distributing single anyOf and merging shared property" {
  let schema =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": { "kind": { "type": "string" } },
    #|      "required": ["kind"]
    #|    },
    #|    {
    #|      "anyOf": [
    #|        { "properties": { "kind": { "const": "a" }, "x": { "type": "integer" } }, "required": ["x"] },
    #|        { "properties": { "kind": { "const": "b" }, "y": { "type": "boolean" } }, "required": ["y"] }
    #|      ]
    #|    }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"kind\": \"a\", \"x\": 3}"), true)
  assert_eq(cg.matches("{\"kind\": \"b\", \"y\": false}"), true)
  assert_eq(cg.matches("{\"kind\": \"a\", \"y\": false}"), false)
}

///|
test "json schema allOf: additionalProperties conflict detection and propagation" {
  // Branch additionalProperties: false omits optional sibling property `b` (so `{}` and `{"a":1}` remain valid, `{"b":"x"}` is rejected)
  let opt_schema =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer" } }, "additionalProperties": false },
    #|    { "properties": { "b": { "type": "string" } } }
    #|  ]
    #|}
  let cg_opt = @moon-gbnf.compile_json_schema(opt_schema).unwrap()
  assert_true(cg_opt.matches("{}"))
  assert_true(cg_opt.matches("{\"a\":1}"))
  assert_false(cg_opt.matches("{\"b\":\"x\"}"))

  // Branch additionalProperties: false forbids required sibling property `b` (provably unsatisfiable)
  let bad_schema =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer" } }, "additionalProperties": false },
    #|    { "properties": { "b": { "type": "string" } }, "required": ["b"] }
    #|  ]
    #|}
  match @moon-gbnf.compile_json_schema(bad_schema) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ =>
      abort(
        "expected UnsupportedSchema for additionalProperties: false conflict with required key",
      )
  }

  // Draft 2020-12 §10.3.2.3: outer `additionalProperties: false` sees ONLY its own sibling
  // `properties` (never properties inside nested `allOf`), so omitting outer `properties` is unsatisfiable.
  let bad_outer_schema =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer" } }, "required": ["a"] },
    #|    { "properties": { "b": { "type": "string" } }, "required": ["b"] }
    #|  ],
    #|  "additionalProperties": false
    #|}
  match @moon-gbnf.compile_json_schema(bad_outer_schema) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ =>
      abort(
        "expected UnsupportedSchema for outer additionalProperties: false without sibling properties",
      )
  }

  // Valid Draft 2020-12 closed `allOf`: declare allowed keys in sibling `properties` alongside `additionalProperties: false`
  let outer_schema =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer" } }, "required": ["a"] },
    #|    { "properties": { "b": { "type": "string" } }, "required": ["b"] }
    #|  ],
    #|  "properties": { "a": true, "b": true },
    #|  "additionalProperties": false
    #|}
  let outer_ap = @moon-gbnf.compile_json_schema(outer_schema).unwrap()
  assert_eq(outer_ap.matches("{\"a\": 1, \"b\": \"ok\"}"), true)
  assert_eq(outer_ap.matches("{\"a\": 1, \"b\": \"ok\", \"c\": 2}"), false)

  // Branch additionalProperties: {schema} constrains sibling branch's undeclared properties
  let prop_schema =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer" } }, "additionalProperties": { "minimum": 10 } },
    #|    { "properties": { "b": { "type": "integer" } }, "required": ["a", "b"] }
    #|  ],
    #|  "properties": { "a": true, "b": true },
    #|  "additionalProperties": false
    #|}
  let prop_ap = @moon-gbnf.compile_json_schema(prop_schema).unwrap()
  assert_eq(prop_ap.matches("{\"a\": 1, \"b\": 12}"), true)
  assert_eq(prop_ap.matches("{\"a\": 1, \"b\": 5}"), false)

  let typed_prop_schema =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer" } }, "additionalProperties": { "type": "integer", "minimum": 10 } },
    #|    { "properties": { "b": { "type": "integer" } }, "required": ["a", "b"] }
    #|  ]
    #|}
  let typed_prop_ap = @moon-gbnf.compile_json_schema(typed_prop_schema).unwrap()
  assert_eq(typed_prop_ap.matches("{\"a\": 1, \"b\": 12, \"extra\": 20}"), true)
  assert_eq(typed_prop_ap.matches("{\"a\": 1, \"b\": 12, \"extra\": 3}"), false)
  assert_eq(typed_prop_ap.matches("{\"a\": 1, \"b\": 5}"), false)
}

///|
test "json schema additionalProperties: false rejects extra keys and allows empty object" {
  let strict_schema =
    #|{
    #|  "type": "object",
    #|  "properties": { "id": { "type": "integer" } },
    #|  "required": ["id"],
    #|  "additionalProperties": false
    #|}
  let strict = @moon-gbnf.compile_json_schema(strict_schema).unwrap()
  assert_eq(strict.matches("{\"id\": 1}"), true)
  assert_eq(strict.matches("{\"id\": 1, \"extra\": 2}"), false)

  let empty_strict = @moon-gbnf.compile_json_schema(
    "{\"type\": \"object\", \"properties\": {}, \"additionalProperties\": false}",
  ).unwrap()
  assert_eq(empty_strict.matches("{}"), true)
  assert_eq(empty_strict.matches("{\"a\": 1}"), false)
}

///|
test "json schema additionalProperties: true and omitted allow extra keys while enforcing declared key types" {
  let schema_true =
    #|{
    #|  "type": "object",
    #|  "properties": { "id": { "type": "integer" } },
    #|  "required": ["id"],
    #|  "additionalProperties": true
    #|}
  let cg_true = @moon-gbnf.compile_json_schema(schema_true).unwrap()
  assert_eq(cg_true.matches("{\"id\": 1}"), true)
  assert_eq(
    cg_true.matches("{\"id\": 1, \"note\": \"hi\", \"flag\": true}"),
    true,
  )
  assert_eq(cg_true.matches("{\"id\": \"wrong\"}"), false)

  // Omitted additionalProperties defaults to true per JSON Schema 2020-12
  let schema_omitted =
    #|{
    #|  "type": "object",
    #|  "properties": { "id": { "type": "integer" } },
    #|  "required": ["id"]
    #|}
  let cg_omit = @moon-gbnf.compile_json_schema(schema_omitted).unwrap()
  assert_eq(cg_omit.matches("{\"id\": 1, \"extra\": \"ok\"}"), true)
}

///|
test "json schema additionalProperties: schema object enforces extra types and blocks declared-key bypass" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "id": { "type": "integer" },
    #|    "ida": { "type": "boolean" }
    #|  },
    #|  "required": ["id"],
    #|  "additionalProperties": { "type": "string" }
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"id\": 42}"), true)
  assert_eq(cg.matches("{\"id\": 42, \"ida\": true, \"tag\": \"v1\"}"), true)
  assert_eq(
    cg.matches("{\"id\": 42, \"i\": \"prefix\", \"idb\": \"sibling\"}"),
    true,
  )
  // Extra value of wrong type fails
  assert_eq(cg.matches("{\"id\": 42, \"tag\": 99}"), false)
  // Declared key 'id' cannot bypass integer schema via additionalProperties: string
  assert_eq(cg.matches("{\"id\": \"not-int\"}"), false)
  assert_eq(cg.matches("{\"id\": 42, \"ida\": \"not-bool\"}"), false)
  // Duplicate/bypass attempt for 'id' after 'id' is also rejected by trie exclusion
  assert_eq(cg.matches("{\"id\": 42, \"id\": \"bypass\"}"), false)
}

///|
test "json schema additionalProperties: all-optional properties with schema additionalProperties" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "a": { "type": "integer" },
    #|    "b": { "type": "boolean" }
    #|  },
    #|  "additionalProperties": { "type": "string" }
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{}"), true)
  assert_eq(cg.matches("{\"a\": 1}"), true)
  assert_eq(cg.matches("{\"b\": true}"), true)
  assert_eq(cg.matches("{\"x\": \"ok\"}"), true)
  assert_eq(cg.matches("{\"a\": 1, \"x\": \"ok\", \"y\": \"ok2\"}"), true)
  assert_eq(cg.matches("{\"a\": 1, \"b\": false, \"x\": \"ok\"}"), true)
  assert_eq(cg.matches("{\"x\": 123}"), false)
  assert_eq(cg.matches("{,\"x\": \"ok\"}"), false)
  assert_eq(cg.matches("{\"a\": 1,}"), false)
}

///|
test "json schema additionalProperties: object without properties and required-without-properties" {
  let map_obj = @moon-gbnf.compile_json_schema(
    "{\"type\": \"object\", \"additionalProperties\": {\"type\": \"integer\", \"minimum\": 1}}",
  ).unwrap()
  assert_eq(map_obj.matches("{}"), true)
  assert_eq(map_obj.matches("{\"k1\": 5, \"k2\": 10}"), true)
  assert_eq(map_obj.matches("{\"k1\": 0}"), false)

  // required key missing from properties with additionalProperties: false must fail
  match
    @moon-gbnf.compile_json_schema(
      "{\"type\": \"object\", \"required\": [\"x\"], \"additionalProperties\": false}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ =>
      abort(
        "expected UnsupportedSchema for required key with additionalProperties: false",
      )
  }
}

///|
test "json schema combined M1 features with GrammarState token masking" {
  let schema =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "code": { "type": "string", "pattern": "^[A-Z]{2}[0-9]$" },
    #|        "count": { "type": "integer", "minimum": 1, "maximum": 12 }
    #|      },
    #|      "required": ["code", "count"]
    #|    }
    #|  ],
    #|  "properties": { "code": true, "count": true },
    #|  "additionalProperties": false
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"code\": \"AZ9\", \"count\": 12}"), true)
  assert_eq(cg.matches("{\"code\": \"az9\", \"count\": 12}"), false)
  assert_eq(cg.matches("{\"code\": \"AZ9\", \"count\": 13}"), false)
  assert_eq(cg.matches("{\"code\": \"AZ9\", \"count\": 5, \"x\": 1}"), false)

  let vocab = [
    "<eos>", // 0
     "{\"code\": \"", // 1
     "AZ9", // 2
     "az9", // 3
     "\", \"count\": ", // 4
     "12", // 5
     "13", // 6
     "}", // 7
  ]
  let st = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [1])
  assert_eq(st.accept_str(vocab[1]), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [2])
  assert_eq(st.accept_str(vocab[2]), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [4])
  assert_eq(st.accept_str(vocab[4]), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [5])
  assert_eq(st.accept_str(vocab[5]), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [7])
  assert_eq(st.accept_str(vocab[7]), true)
  assert_eq(st.is_complete(), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [0])
}

///|
test "json schema allOf: outer additionalProperties false and schema with anyOf" {
  // Draft 2020-12 §10.3.2.3: outer `additionalProperties: false` without sibling `properties`
  // forbids all properties declared only inside `allOf` -> unsatisfiable (fail-closed).
  let bad_outer =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer" } }, "required": ["a"] },
    #|    {
    #|      "anyOf": [
    #|        { "properties": { "b": { "type": "string" } }, "required": ["b"] },
    #|        { "properties": { "c": { "type": "boolean" } }, "required": ["c"] }
    #|      ]
    #|    }
    #|  ],
    #|  "additionalProperties": false
    #|}
  match @moon-gbnf.compile_json_schema(bad_outer) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ =>
      fail(
        "expected UnsupportedSchema for Draft-invalid outer additionalProperties: false",
      )
  }

  // Valid Draft 2020-12 closed union: each branch closes its own properties, OR outer declares allowed keys.
  let schema_false =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer" } }, "required": ["a"] },
    #|    {
    #|      "anyOf": [
    #|        { "properties": { "a": true, "b": { "type": "string" } }, "required": ["b"], "additionalProperties": false },
    #|        { "properties": { "a": true, "c": { "type": "boolean" } }, "required": ["c"], "additionalProperties": false }
    #|      ]
    #|    }
    #|  ]
    #|}
  let cg_false = @moon-gbnf.compile_json_schema(schema_false).unwrap()
  assert_eq(cg_false.matches("{\"a\": 1, \"b\": \"ok\"}"), true)
  assert_eq(cg_false.matches("{\"a\": 1, \"c\": true}"), true)
  assert_eq(cg_false.matches("{\"a\": 1, \"b\": \"ok\", \"extra\": 2}"), false)
  assert_eq(cg_false.matches("{\"a\": 1, \"b\": \"ok\", \"c\": true}"), false)

  let schema_typed =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "a": { "type": "integer" } }, "required": ["a"] },
    #|    {
    #|      "anyOf": [
    #|        { "properties": { "b": { "type": "boolean" } }, "required": ["b"] },
    #|        { "properties": { "c": { "type": "integer" } }, "required": ["c"] }
    #|      ]
    #|    }
    #|  ],
    #|  "properties": { "a": true, "b": true, "c": true },
    #|  "additionalProperties": { "type": "string" }
    #|}
  let cg_typed = @moon-gbnf.compile_json_schema(schema_typed).unwrap()
  assert_eq(
    cg_typed.matches("{\"a\": 1, \"b\": true, \"extra\": \"hi\"}"),
    true,
  )
  assert_eq(cg_typed.matches("{\"a\": 1, \"c\": 7, \"extra\": \"hi\"}"), true)
  assert_eq(cg_typed.matches("{\"a\": 1, \"b\": true, \"extra\": 99}"), false)
}

///|
test "json schema allOf: Int64 bound tightening precision above 2^53" {
  let lo_schema =
    #|{
    #|  "allOf": [
    #|    { "type": "integer", "minimum": 9223372036854775805 },
    #|    { "minimum": 9223372036854775807 }
    #|  ]
    #|}
  let cg_lo = @moon-gbnf.compile_json_schema(lo_schema).unwrap()
  assert_eq(cg_lo.matches("9223372036854775806"), false)
  assert_eq(cg_lo.matches("9223372036854775807"), true)

  let hi_schema =
    #|{
    #|  "allOf": [
    #|    { "type": "integer", "maximum": 9223372036854775807 },
    #|    { "maximum": 9223372036854775805 }
    #|  ]
    #|}
  let cg_hi = @moon-gbnf.compile_json_schema(hi_schema).unwrap()
  assert_eq(cg_hi.matches("9223372036854775806"), false)
  assert_eq(cg_hi.matches("9223372036854775805"), true)

  let neg_schema =
    #|{
    #|  "allOf": [
    #|    { "type": "integer", "minimum": -9223372036854775808, "maximum": -9223372036854775805 },
    #|    { "minimum": -9223372036854775806 }
    #|  ]
    #|}
  let cg_neg = @moon-gbnf.compile_json_schema(neg_schema).unwrap()
  assert_eq(cg_neg.matches("-9223372036854775807"), false)
  assert_eq(cg_neg.matches("-9223372036854775806"), true)
  assert_eq(cg_neg.matches("-9223372036854775805"), true)

  // Unsatisfiable 64-bit bounds above 2^53
  let unsat_schema =
    #|{
    #|  "allOf": [
    #|    { "type": "integer", "minimum": 9223372036854775807 },
    #|    { "maximum": 9223372036854775806 }
    #|  ]
    #|}
  match @moon-gbnf.compile_json_schema(unsat_schema) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for unsatisfiable Int64 bounds")
  }
}

///|
test "json schema allOf: const and enum with reordered and nested object keys" {
  let reordered_const =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": { "a": { "type": "integer" }, "b": { "type": "string" } },
    #|      "required": ["a", "b"]
    #|    },
    #|    { "const": { "b": "hi", "a": 1 } }
    #|  ]
    #|}
  let cg_const = @moon-gbnf.compile_json_schema(reordered_const).unwrap()
  assert_eq(cg_const.matches("{\"b\": \"hi\", \"a\": 1}"), true)
  assert_eq(cg_const.matches("{\"b\": \"no\", \"a\": 1}"), false)

  let nested_enum =
    #|{
    #|  "$defs": {
    #|    "Pair": {
    #|      "type": "object",
    #|      "properties": { "x": { "type": "integer", "minimum": 1 }, "y": { "type": "string", "pattern": "^[a-z]+$" } },
    #|      "required": ["x", "y"],
    #|      "additionalProperties": false
    #|    }
    #|  },
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "pair": { "$ref": "#/$defs/Pair" },
    #|        "items": {
    #|          "type": "array",
    #|          "items": {
    #|            "anyOf": [
    #|              { "type": "object", "properties": { "k": { "type": "string" }, "v": { "type": "boolean" } }, "required": ["k", "v"], "additionalProperties": false }
    #|            ]
    #|          }
    #|        }
    #|      },
    #|      "required": ["pair", "items"],
    #|      "additionalProperties": false
    #|    },
    #|    {
    #|      "enum": [
    #|        { "items": [{ "v": true, "k": "ok" }], "pair": { "y": "abc", "x": 5 } },
    #|        { "items": [{ "v": true, "k": "bad" }], "pair": { "y": "BAD", "x": 5 } },
    #|        { "items": [{ "v": true, "k": "extra", "z": 1 }], "pair": { "y": "abc", "x": 5 } }
    #|      ]
    #|    }
    #|  ]
    #|}
  let cg_nested = @moon-gbnf.compile_json_schema(nested_enum).unwrap()
  assert_eq(
    cg_nested.matches(
      "{\"items\": [{\"v\": true, \"k\": \"ok\"}], \"pair\": {\"y\": \"abc\", \"x\": 5}}",
    ),
    true,
  )
  assert_eq(
    cg_nested.matches(
      "{\"items\": [{\"v\": true, \"k\": \"bad\"}], \"pair\": {\"y\": \"BAD\", \"x\": 5}}",
    ),
    false,
  )
}

///|
test "json schema pattern: RFC 8259 \\uXXXX escapes for \\s and control ranges" {
  let ws_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"pattern\": \"^\\\\s+$\"}",
  ).unwrap()
  assert_eq(ws_cg.matches("\"\\u00a0\\u2028\\u3000\\u0020\\u000a\""), true)
  assert_eq(ws_cg.matches("\"x\""), false)

  let ctrl_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"pattern\": \"^[\\\\x00-\\\\x1f]+$\"}",
  ).unwrap()
  assert_eq(ctrl_cg.matches("\"\\u000a\\u000d\\u0009\\u0008\\u000c\""), true)
  assert_eq(ctrl_cg.matches("\"\\u0000\\u001f\""), true)
  assert_eq(ctrl_cg.matches("\"a\""), false)
}

///|
test "json schema allOf: nested allOf with outer additionalProperties false and typed inside const/enum" {
  // Bug 1A: outer allOf + const containing nested allOf + additionalProperties: false
  let bug1a =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "inner": {
    #|          "allOf": [
    #|            { "type": "object", "properties": { "x": { "type": "integer" } }, "required": ["x"] },
    #|            { "properties": { "y": { "type": "string" } }, "required": ["y"] }
    #|          ],
    #|          "properties": { "x": true, "y": true },
    #|          "additionalProperties": false
    #|        }
    #|      },
    #|      "required": ["inner"]
    #|    },
    #|    { "const": { "inner": { "y": "hi", "x": 1 } } }
    #|  ]
    #|}
  let cg_1a = @moon-gbnf.compile_json_schema(bug1a).unwrap()
  assert_eq(cg_1a.matches("{\"inner\": {\"y\": \"hi\", \"x\": 1}}"), true)
  assert_eq(
    cg_1a.matches("{\"inner\": {\"y\": \"hi\", \"x\": 1, \"z\": 2}}"),
    false,
  )

  // Reject genuinely unknown extra property when additionalProperties: false
  let bug1a_reject =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "inner": {
    #|          "allOf": [
    #|            { "type": "object", "properties": { "x": { "type": "integer" } }, "required": ["x"] },
    #|            { "properties": { "y": { "type": "string" } }, "required": ["y"] }
    #|          ],
    #|          "properties": { "x": true, "y": true },
    #|          "additionalProperties": false
    #|        }
    #|      },
    #|      "required": ["inner"]
    #|    },
    #|    { "const": { "inner": { "y": "hi", "x": 1, "extra": 2 } } }
    #|  ]
    #|}
  match @moon-gbnf.compile_json_schema(bug1a_reject) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ =>
      abort(
        "expected UnsupportedSchema when extra property violates additionalProperties: false",
      )
  }

  // Bug 1B: nested allOf + additionalProperties: {"type": "integer"} inside allOf + const/enum
  let bug1b_const =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "inner": {
    #|          "allOf": [
    #|            { "type": "object", "properties": { "x": { "type": "integer" } }, "required": ["x"] },
    #|            { "properties": { "y": { "type": "string" } }, "required": ["y"] }
    #|          ],
    #|          "properties": { "x": true, "y": true },
    #|          "additionalProperties": { "type": "integer" }
    #|        }
    #|      },
    #|      "required": ["inner"]
    #|    },
    #|    { "const": { "inner": { "y": "hi", "x": 1 } } }
    #|  ]
    #|}
  let cg_1b = @moon-gbnf.compile_json_schema(bug1b_const).unwrap()
  assert_eq(cg_1b.matches("{\"inner\": {\"y\": \"hi\", \"x\": 1}}"), true)

  let bug1b_enum =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "inner": {
    #|          "allOf": [
    #|            { "type": "object", "properties": { "x": { "type": "integer" } }, "required": ["x"] },
    #|            { "properties": { "y": { "type": "string" } }, "required": ["y"] }
    #|          ],
    #|          "properties": { "x": true, "y": true },
    #|          "additionalProperties": { "type": "integer" }
    #|        }
    #|      },
    #|      "required": ["inner"]
    #|    },
    #|    {
    #|      "enum": [
    #|        { "inner": { "y": "hi", "x": 1, "extra": 7 } },
    #|        { "inner": { "y": "hi", "x": 1, "extra": "bad" } }
    #|      ]
    #|    }
    #|  ]
    #|}
  let cg_1b_enum = @moon-gbnf.compile_json_schema(bug1b_enum).unwrap()
  assert_eq(
    cg_1b_enum.matches("{\"inner\": {\"y\": \"hi\", \"x\": 1, \"extra\": 7}}"),
    true,
  )
  assert_eq(
    cg_1b_enum.matches(
      "{\"inner\": {\"y\": \"hi\", \"x\": 1, \"extra\": \"bad\"}}",
    ),
    false,
  )

  // Nested allOf + anyOf + additionalProperties: false inside enum
  let bug1b_anyof =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "inner": {
    #|          "allOf": [
    #|            { "type": "object", "properties": { "a": { "type": "integer" } }, "required": ["a"] },
    #|            {
    #|              "anyOf": [
    #|                { "properties": { "a": true, "b": { "type": "string" } }, "required": ["b"], "additionalProperties": false },
    #|                { "properties": { "a": true, "c": { "type": "boolean" } }, "required": ["c"], "additionalProperties": false }
    #|              ]
    #|            }
    #|          ]
    #|        }
    #|      },
    #|      "required": ["inner"]
    #|    },
    #|    {
    #|      "enum": [
    #|        { "inner": { "a": 1, "b": "ok" } },
    #|        { "inner": { "a": 1, "b": "ok", "c": true } }
    #|      ]
    #|    }
    #|  ]
    #|}
  let cg_anyof = @moon-gbnf.compile_json_schema(bug1b_anyof).unwrap()
  assert_eq(cg_anyof.matches("{\"inner\": {\"a\": 1, \"b\": \"ok\"}}"), true)
  assert_eq(
    cg_anyof.matches("{\"inner\": {\"a\": 1, \"b\": \"ok\", \"c\": true}}"),
    false,
  )
}

///|
test "json schema allOf: $defs target using allOf + additionalProperties false inside outer allOf + enum" {
  // Bug 1C
  let schema =
    #|{
    #|  "$defs": {
    #|    "Pair": {
    #|      "allOf": [
    #|        { "type": "object", "properties": { "x": { "type": "integer" } }, "required": ["x"] },
    #|        { "properties": { "y": { "type": "string" } }, "required": ["y"] }
    #|      ],
    #|      "properties": { "x": true, "y": true },
    #|      "additionalProperties": false
    #|    }
    #|  },
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "pair": { "$ref": "#/$defs/Pair" }
    #|      },
    #|      "required": ["pair"]
    #|    },
    #|    {
    #|      "enum": [
    #|        { "pair": { "y": "ok", "x": 10 } },
    #|        { "pair": { "y": "bad", "x": 10, "extra": 99 } }
    #|      ]
    #|    }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"pair\": {\"y\": \"ok\", \"x\": 10}}"), true)
  assert_eq(
    cg.matches("{\"pair\": {\"y\": \"bad\", \"x\": 10, \"extra\": 99}}"),
    false,
  )
}

///|
test "json schema allOf: non-$defs internal $ref pointers inside allOf + const/enum" {
  // Bug 2A: #/properties/leaf
  let prop_ref_schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "child": {
    #|      "allOf": [
    #|        { "type": "object", "properties": { "self": { "$ref": "#/properties/leaf" } }, "required": ["self"] },
    #|        { "const": { "self": 42 } }
    #|      ]
    #|    },
    #|    "leaf": { "type": "integer" }
    #|  },
    #|  "required": ["child", "leaf"]
    #|}
  let cg_prop = @moon-gbnf.compile_json_schema(prop_ref_schema).unwrap()
  assert_eq(cg_prop.matches("{\"child\": {\"self\": 42}, \"leaf\": 7}"), true)
  assert_eq(cg_prop.matches("{\"child\": {\"self\": 99}, \"leaf\": 7}"), false)

  // Bug 2B: #/components/schemas/Item with enum
  let comp_ref_schema =
    #|{
    #|  "components": {
    #|    "schemas": {
    #|      "Item": { "type": "integer", "minimum": 1, "maximum": 10 }
    #|    }
    #|  },
    #|  "type": "object",
    #|  "properties": {
    #|    "entry": {
    #|      "allOf": [
    #|        { "type": "object", "properties": { "item": { "$ref": "#/components/schemas/Item" } }, "required": ["item"], "additionalProperties": false },
    #|        { "enum": [{ "item": 5 }, { "item": 99 }, { "item": 5, "extra": 1 }] }
    #|      ]
    #|    }
    #|  },
    #|  "required": ["entry"]
    #|}
  let cg_comp = @moon-gbnf.compile_json_schema(comp_ref_schema).unwrap()
  assert_eq(cg_comp.matches("{\"entry\": {\"item\": 5}}"), true)
  assert_eq(cg_comp.matches("{\"entry\": {\"item\": 99}}"), false)
  assert_eq(cg_comp.matches("{\"entry\": {\"item\": 5, \"extra\": 1}}"), false)

  // Bug 2C: self-referential # inside allOf + const terminates cleanly
  let self_ref_schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "next": {
    #|      "anyOf": [{ "$ref": "#" }, { "type": "null" }]
    #|    }
    #|  },
    #|  "allOf": [
    #|    { "required": ["next"] },
    #|    { "const": { "next": null } }
    #|  ]
    #|}
  let cg_self = @moon-gbnf.compile_json_schema(self_ref_schema).unwrap()
  assert_eq(cg_self.matches("{\"next\": null}"), true)
  assert_eq(cg_self.matches("{\"next\": {}}"), false)
}
