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

///|
test "fail-closed rejects unsupported Draft 2020-12 keywords instead of silently dropping them" {
  let unsupported_schemas = [
    "{\"type\":\"array\",\"items\":{\"type\":\"integer\"},\"uniqueItems\":true}",
    "{\"type\":\"integer\",\"multipleOf\":5}", "{\"not\":{\"const\":\"admin\"}}",
    "{\"if\":{\"type\":\"integer\"},\"then\":{\"minimum\":0}}", "{\"type\":\"number\",\"minimum\":1.5}",
    "{\"type\":\"object\",\"minProperties\":1}", "{\"type\":\"object\",\"patternProperties\":{\"^x-\":{\"type\":\"string\"}}}",
    "{\"type\":\"object\",\"dependentRequired\":{\"a\":[\"b\"]}}", "{\"type\":\"array\",\"prefixItems\":[{\"type\":\"integer\"}]}",
    "{\"type\":\"array\",\"contains\":{\"type\":\"integer\"}}", "{\"type\":\"object\",\"propertyNames\":{\"minLength\":2}}",
    "{\"type\":\"object\",\"unevaluatedProperties\":false}", "{\"minimum\":1}", "{\"type\":\"string\",\"anyOf\":[{\"minLength\":2},{\"maxLength\":5}]}",
    "{\"type\":\"integer\",\"const\":1.5}",
  ]
  for s in unsupported_schemas {
    match @moon-gbnf.compile_json_schema(s) {
      Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
      Ok(_) => abort("Expected fail-closed error for unsupported schema: \{s}")
      Err(e) => abort("Unexpected error for \{s}: \{e}")
    }
  }
}

///|
test "enum with sibling type filters out incompatible values" {
  let schema =
    #|{
    #|  "type": "integer",
    #|  "enum": [1, 2, "three", 4.5]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("1"), true)
  assert_eq(cg.matches("2"), true)
  assert_eq(cg.matches("\"three\""), false)
  assert_eq(cg.matches("4.5"), false)
}

///|
test "$ref with sibling constraints enforces Draft 2020-12 conjunction (numeric & object)" {
  // Case 1: $ref + sibling upper bound
  let num_schema =
    #|{
    #|  "$defs": {
    #|    "PositiveInt": { "type": "integer", "minimum": 1 }
    #|  },
    #|  "$ref": "#/$defs/PositiveInt",
    #|  "maximum": 10
    #|}
  let cg_num = @moon-gbnf.compile_json_schema(num_schema).unwrap()
  assert_eq(cg_num.matches("1"), true)
  assert_eq(cg_num.matches("7"), true)
  assert_eq(cg_num.matches("10"), true)
  assert_eq(cg_num.matches("0"), false)
  assert_eq(cg_num.matches("11"), false)
  assert_eq(cg_num.matches("\"7\""), false)

  // Case 2: $ref + sibling required and additional property
  let obj_schema =
    #|{
    #|  "$defs": {
    #|    "UserBase": {
    #|      "type": "object",
    #|      "properties": {
    #|        "name": { "type": "string", "minLength": 1 }
    #|      }
    #|    }
    #|  },
    #|  "$ref": "#/$defs/UserBase",
    #|  "properties": {
    #|    "role": { "enum": ["admin", "member"] }
    #|  },
    #|  "required": ["name", "role"]
    #|}
  let cg_obj = @moon-gbnf.compile_json_schema(obj_schema).unwrap()
  assert_eq(cg_obj.matches("{\"name\": \"alice\", \"role\": \"admin\"}"), true)
  // Missing sibling-required fields or invalid enum value MUST be rejected
  assert_eq(cg_obj.matches("{}"), false)
  assert_eq(cg_obj.matches("{\"name\": \"alice\"}"), false)
  assert_eq(cg_obj.matches("{\"name\": \"alice\", \"role\": \"guest\"}"), false)
}

///|
test "$ref with recursive definition + sibling required at root" {
  let schema =
    #|{
    #|  "$defs": {
    #|    "Node": {
    #|      "type": "object",
    #|      "properties": {
    #|        "val": { "type": "integer" },
    #|        "label": { "type": "string", "minLength": 1 },
    #|        "children": {
    #|          "type": "array",
    #|          "items": { "$ref": "#/$defs/Node" }
    #|        }
    #|      },
    #|      "required": ["val", "children"]
    #|    }
    #|  },
    #|  "$ref": "#/$defs/Node",
    #|  "required": ["label"]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(
    cg.matches(
      "{\"val\": 1, \"label\": \"root\", \"children\": [{\"val\": 2, \"children\": []}]}",
    ),
    true,
  )
  // Root MUST have sibling-required "label"
  assert_eq(cg.matches("{\"val\": 1, \"children\": []}"), false)
}

///|
test "$ref with sibling constraints inside oneOf preserves exact XOR" {
  let schema =
    #|{
    #|  "$defs": {
    #|    "PositiveInt": { "type": "integer", "minimum": 1 }
    #|  },
    #|  "oneOf": [
    #|    { "$ref": "#/$defs/PositiveInt", "maximum": 10 },
    #|    { "type": "integer", "minimum": 5, "maximum": 15 }
    #|  ]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("3"), true)
  assert_eq(cg.matches("12"), true)
  // Overlapping [5..10] matches BOTH branches -> MUST be rejected!
  assert_eq(cg.matches("7"), false)
  // 16 matches neither branch (would have passed if sibling maximum: 10 was dropped!)
  assert_eq(cg.matches("16"), false)
  assert_eq(cg.matches("0"), false)
}

///|
test "$ref and allOf with conflicting or unsupported sibling constraints fail closed" {
  let conflict_bounds =
    #|{
    #|  "$defs": { "Big": { "type": "integer", "minimum": 10 } },
    #|  "$ref": "#/$defs/Big",
    #|  "maximum": 5
    #|}
  match @moon-gbnf.compile_json_schema(conflict_bounds) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("Expected UnsupportedSchema for conflicting $ref + maximum")
  }

  let unsupported_ref_sibling =
    #|{
    #|  "$defs": { "Pos": { "type": "integer", "minimum": 1 } },
    #|  "$ref": "#/$defs/Pos",
    #|  "multipleOf": 2
    #|}
  match @moon-gbnf.compile_json_schema(unsupported_ref_sibling) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("Expected fail-closed error for $ref + unsupported multipleOf")
  }

  let unsupported_allof_branch =
    #|{
    #|  "allOf": [
    #|    { "type": "integer", "minimum": 1 },
    #|    { "not": { "const": 5 } }
    #|  ]
    #|}
  match @moon-gbnf.compile_json_schema(unsupported_allof_branch) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ =>
      abort("Expected fail-closed error for unsupported keyword inside allOf")
  }
}
