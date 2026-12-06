///|
test "oneOf exact XOR rejects overlapping enum values" {
  let schema =
    #|{
    #|  "oneOf": [
    #|    { "enum": ["a", "b"] },
    #|    { "enum": ["b", "c"] }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("\"a\""), true)
  assert_eq(cg.matches("\"c\""), true)
  // "b" matches BOTH branches -> MUST be rejected under Draft 2020-12 oneOf!
  assert_eq(cg.matches("\"b\""), false)
  assert_eq(cg.matches("\"d\""), false)
}

///|
test "oneOf exact XOR subtracts const from boolean" {
  let schema =
    #|{
    #|  "oneOf": [
    #|    { "type": "boolean" },
    #|    { "const": true }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("false"), true)
  // true matches BOTH branches -> MUST be rejected!
  assert_eq(cg.matches("true"), false)
}

///|
test "oneOf exact XOR on overlapping integer intervals" {
  let schema =
    #|{
    #|  "oneOf": [
    #|    { "type": "integer", "minimum": 1, "maximum": 10 },
    #|    { "type": "integer", "minimum": 5, "maximum": 15 }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("1"), true)
  assert_eq(cg.matches("4"), true)
  assert_eq(cg.matches("11"), true)
  assert_eq(cg.matches("15"), true)
  // Overlapping [5..10] matches BOTH branches -> MUST be rejected!
  assert_eq(cg.matches("5"), false)
  assert_eq(cg.matches("7"), false)
  assert_eq(cg.matches("10"), false)
  // Out of range
  assert_eq(cg.matches("0"), false)
  assert_eq(cg.matches("16"), false)
}

///|
test "oneOf exact 3-way integer XOR rejects triple-overlap region" {
  // [1..10], [4..12], [8..15]:
  // [1..3] -> 1 branch (ACCEPT)
  // [4..7] -> 2 branches (REJECT)
  // [8..10] -> 3 branches (REJECT — oneOf requires EXACTLY 1, not odd parity!)
  // [11..12] -> 2 branches (REJECT)
  // [13..15] -> 1 branch (ACCEPT)
  let schema =
    #|{
    #|  "oneOf": [
    #|    { "type": "integer", "minimum": 1, "maximum": 10 },
    #|    { "type": "integer", "minimum": 4, "maximum": 12 },
    #|    { "type": "integer", "minimum": 8, "maximum": 15 }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("1"), true)
  assert_eq(cg.matches("3"), true)
  assert_eq(cg.matches("4"), false)
  assert_eq(cg.matches("7"), false)
  assert_eq(cg.matches("8"), false)
  assert_eq(cg.matches("9"), false)
  assert_eq(cg.matches("10"), false)
  assert_eq(cg.matches("12"), false)
  assert_eq(cg.matches("13"), true)
  assert_eq(cg.matches("15"), true)
}

///|
test "oneOf exact XOR on unbounded integer intervals" {
  let schema =
    #|{
    #|  "oneOf": [
    #|    { "type": "integer", "minimum": 0 },
    #|    { "type": "integer", "maximum": 10 }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("-5"), true)
  assert_eq(cg.matches("-1"), true)
  assert_eq(cg.matches("11"), true)
  assert_eq(cg.matches("999"), true)
  // [0..10] matches both -> REJECT
  assert_eq(cg.matches("0"), false)
  assert_eq(cg.matches("5"), false)
  assert_eq(cg.matches("10"), false)
}

///|
test "oneOf compiles provably disjoint discriminated objects" {
  let schema =
    #|{
    #|  "oneOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "kind": { "const": "text" },
    #|        "body": { "type": "string" }
    #|      },
    #|      "required": ["kind", "body"]
    #|    },
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "kind": { "const": "number" },
    #|        "value": { "type": "integer" }
    #|      },
    #|      "required": ["kind", "value"]
    #|    }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"kind\": \"text\", \"body\": \"hi\"}"), true)
  assert_eq(cg.matches("{\"kind\": \"number\", \"value\": 42}"), true)
  assert_eq(cg.matches("{\"kind\": \"text\", \"value\": 42}"), false)
}

///|
test "oneOf compiles disjoint objects via required vs additionalProperties false" {
  let schema =
    #|{
    #|  "oneOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": { "a": { "type": "integer" } },
    #|      "required": ["a"],
    #|      "additionalProperties": false
    #|    },
    #|    {
    #|      "type": "object",
    #|      "properties": { "b": { "type": "integer" } },
    #|      "required": ["b"],
    #|      "additionalProperties": false
    #|    }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"a\": 1}"), true)
  assert_eq(cg.matches("{\"b\": 2}"), true)
  assert_eq(cg.matches("{\"a\": 1, \"b\": 2}"), false)
}

///|
test "oneOf compiles disjoint string lengths and finite-vs-general branches" {
  let schema1 =
    #|{
    #|  "oneOf": [
    #|    { "type": "string", "minLength": 1, "maxLength": 2 },
    #|    { "type": "string", "minLength": 4, "maxLength": 5 }
    #|  ]
    #|}
  let cg1 = @moon-gbnf.compile_json_schema(schema1).unwrap()
  assert_eq(cg1.matches("\"ab\""), true)
  assert_eq(cg1.matches("\"abcd\""), true)
  assert_eq(cg1.matches("\"abc\""), false)

  let schema2 =
    #|{
    #|  "oneOf": [
    #|    { "const": "auto" },
    #|    { "type": "string", "minLength": 6 }
    #|  ]
    #|}
  let cg2 = @moon-gbnf.compile_json_schema(schema2).unwrap()
  assert_eq(cg2.matches("\"auto\""), true)
  assert_eq(cg2.matches("\"custom-val\""), true)
  assert_eq(cg2.matches("\"short\""), false)
}

///|
test "oneOf fails closed on overlapping open objects instead of downgrading to union" {
  let schema =
    #|{
    #|  "oneOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": { "a": { "type": "integer" } },
    #|      "required": ["a"]
    #|    },
    #|    {
    #|      "type": "object",
    #|      "properties": { "b": { "type": "integer" } },
    #|      "required": ["b"]
    #|    }
    #|  ]
    #|}
  match @moon-gbnf.compile_json_schema(schema) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_eq(msg.contains("overlap"), true)
    Ok(_) =>
      abort("Expected fail-closed error for overlapping open-object oneOf")
    Err(e) => abort("Unexpected error variant: \{e}")
  }
}

///|
test "oneOf fails closed on overlapping integer vs number and overlapping regex patterns" {
  let int_vs_num =
    #|{
    #|  "oneOf": [
    #|    { "type": "integer" },
    #|    { "type": "number" }
    #|  ]
    #|}
  match @moon-gbnf.compile_json_schema(int_vs_num) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_eq(msg.contains("overlap"), true)
    _ => abort("Expected fail-closed error for overlapping integer vs number")
  }

  let overlap_regex =
    #|{
    #|  "oneOf": [
    #|    { "type": "string", "pattern": "^[a-z]+$" },
    #|    { "type": "string", "pattern": "^[a-z]{3}$" }
    #|  ]
    #|}
  match @moon-gbnf.compile_json_schema(overlap_regex) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(msg)) =>
      assert_eq(msg.contains("overlap"), true)
    _ => abort("Expected fail-closed error for overlapping regex oneOf")
  }
}

///|
test "oneOf rejects unsatisfiable identical branches and sibling constraints" {
  let dup =
    #|{
    #|  "oneOf": [
    #|    { "const": 42 },
    #|    { "const": 42 }
    #|  ]
    #|}
  match @moon-gbnf.compile_json_schema(dup) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("Expected unsatisfiable error for duplicate const oneOf")
  }

  let sibling =
    #|{
    #|  "type": "string",
    #|  "minLength": 2,
    #|  "oneOf": [
    #|    { "const": "a" },
    #|    { "const": "ab" }
    #|  ]
    #|}
  match @moon-gbnf.compile_json_schema(sibling) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("Expected fail-closed error for oneOf with sibling constraints")
  }
}
