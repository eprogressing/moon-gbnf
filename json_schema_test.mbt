///|
test "compile json schema for tool call with required and optional fields" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "tool": { "enum": ["search", "calc"] },
    #|    "query": { "type": "string" },
    #|    "limit": { "type": "integer" }
    #|  },
    #|  "required": ["tool", "query"]
    #|}
  let cg = match @moon-gbnf.compile_json_schema(schema) {
    Ok(c) => c
    Err(e) => abort("schema compile failed: \{e}")
  }
  // Valid with all fields
  assert_eq(
    cg.matches("{\"tool\": \"search\", \"query\": \"moonbit\", \"limit\": 10}"),
    true,
  )
  // Valid with optional field omitted
  assert_eq(cg.matches("{\"tool\": \"calc\", \"query\": \"2+2\"}"), true)
  // Invalid enum value
  assert_eq(cg.matches("{\"tool\": \"delete\", \"query\": \"x\"}"), false)
  // Missing required field
  assert_eq(cg.matches("{\"tool\": \"search\"}"), false)
  // Wrong field type (float instead of integer)
  assert_eq(
    cg.matches("{\"tool\": \"search\", \"query\": \"x\", \"limit\": 3.5}"),
    false,
  )
}

///|
test "compile json schema with all-optional object properties" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "a": { "type": "integer" },
    #|    "b": { "type": "boolean" },
    #|    "c": { "type": "null" }
    #|  }
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{}"), true)
  assert_eq(cg.matches("{\"a\": 1}"), true)
  assert_eq(cg.matches("{\"b\": true}"), true)
  assert_eq(cg.matches("{\"c\": null}"), true)
  assert_eq(cg.matches("{\"a\": 1, \"c\": null}"), true)
  assert_eq(cg.matches("{\"a\": 1, \"b\": false, \"c\": null}"), true)
  assert_eq(cg.matches("{\"a\": 1,}"), false)
  assert_eq(cg.matches("{,\"b\": true}"), false)
}

///|
test "compile json schema for typed arrays and const values" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "version": { "const": 2 },
    #|    "tags": { "type": "array", "items": { "type": "string" } }
    #|  },
    #|  "required": ["version", "tags"]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(cg.matches("{\"version\": 2, \"tags\": []}"), true)
  assert_eq(cg.matches("{\"version\": 2, \"tags\": [\"ai\", \"gbnf\"]}"), true)
  assert_eq(cg.matches("{\"version\": 1, \"tags\": []}"), false)
  assert_eq(cg.matches("{\"version\": 2, \"tags\": [123]}"), false)
}

///|
test "compile json schema root primitive types" {
  let str_cg = @moon-gbnf.compile_json_schema("{\"type\": \"string\"}").unwrap()
  assert_eq(str_cg.matches("\"hello\\n\""), true)
  assert_eq(str_cg.matches("123"), false)

  let int_cg = @moon-gbnf.compile_json_schema("{\"type\": \"integer\"}").unwrap()
  assert_eq(int_cg.matches("-42"), true)
  assert_eq(int_cg.matches("0"), true)
  assert_eq(int_cg.matches("3.14"), false)
  assert_eq(int_cg.matches("01"), false)

  let num_cg = @moon-gbnf.compile_json_schema("{\"type\": \"number\"}").unwrap()
  assert_eq(num_cg.matches("-0.5e+2"), true)
  assert_eq(num_cg.matches("\"1\""), false)

  let bool_cg = @moon-gbnf.compile_json_schema("{\"type\": \"boolean\"}").unwrap()
  assert_eq(bool_cg.matches("true"), true)
  assert_eq(bool_cg.matches("false"), true)
  assert_eq(bool_cg.matches("null"), false)

  let null_cg = @moon-gbnf.compile_json_schema("{\"type\": \"null\"}").unwrap()
  assert_eq(null_cg.matches("null"), true)
  assert_eq(null_cg.matches("false"), false)
}

///|
test "compile json schema empty object and generic value schema" {
  let any_cg = @moon-gbnf.compile_json_schema("{}").unwrap()
  assert_eq(any_cg.matches("42"), true)
  assert_eq(any_cg.matches("[1, \"a\", null]"), true)
  assert_eq(any_cg.matches("{\"k\": true}"), true)
  assert_eq(any_cg.matches("invalid"), false)

  let obj_cg = @moon-gbnf.compile_json_schema("{\"type\": \"object\"}").unwrap()
  assert_eq(obj_cg.matches("{\"a\": [1, 2]}"), true)
  assert_eq(obj_cg.matches("[1, 2]"), false)
}

///|
test "compile json schema uuid, date-time, email, and unknown format" {
  let uuid_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"format\": \"uuid\"}",
  ).unwrap()
  assert_eq(uuid_cg.matches("\"550e8400-e29b-41d4-a716-446655440000\""), true)
  assert_eq(uuid_cg.matches("\"not-a-uuid\""), false)

  let dt_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"format\": \"date-time\"}",
  ).unwrap()
  assert_eq(dt_cg.matches("\"2026-12-05T14:30:00Z\""), true)
  assert_eq(dt_cg.matches("\"2026-12-05T14:30:00.123+08:00\""), true)
  assert_eq(dt_cg.matches("\"2026-12-05\""), false)

  let email_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"format\": \"email\"}",
  ).unwrap()
  assert_eq(email_cg.matches("\"user.name+1@example.com\""), true)
  assert_eq(email_cg.matches("\"bad-email\""), false)

  // Unknown format falls back cleanly to string
  let uri_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"format\": \"uri\"}",
  ).unwrap()
  assert_eq(uri_cg.matches("\"https://example.com\""), true)
}

///|
test "compile json schema minLength and maxLength edge cases and errors" {
  let exact0 = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"minLength\": 0, \"maxLength\": 0}",
  ).unwrap()
  assert_eq(exact0.matches("\"\""), true)
  assert_eq(exact0.matches("\"a\""), false)

  let min_only = @moon-gbnf.compile_json_schema(
    "{\"type\": \"string\", \"minLength\": 3}",
  ).unwrap()
  assert_eq(min_only.matches("\"abc\""), true)
  assert_eq(min_only.matches("\"ab\""), false)

  match
    @moon-gbnf.compile_json_schema("{\"type\": \"string\", \"minLength\": -1}") {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for negative minLength")
  }
  match
    @moon-gbnf.compile_json_schema(
      "{\"type\": \"string\", \"minLength\": 5, \"maxLength\": 2}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for maxLength < minLength")
  }
}

///|
test "compile json schema minItems and maxItems edge cases and errors" {
  let empty_arr = @moon-gbnf.compile_json_schema(
    "{\"type\": \"array\", \"items\": {\"type\": \"integer\"}, \"minItems\": 0, \"maxItems\": 0}",
  ).unwrap()
  assert_eq(empty_arr.matches("[]"), true)
  assert_eq(empty_arr.matches("[1]"), false)

  let one_item = @moon-gbnf.compile_json_schema(
    "{\"type\": \"array\", \"items\": {\"type\": \"integer\"}, \"minItems\": 1, \"maxItems\": 1}",
  ).unwrap()
  assert_eq(one_item.matches("[7]"), true)
  assert_eq(one_item.matches("[]"), false)
  assert_eq(one_item.matches("[7, 8]"), false)

  let two_plus = @moon-gbnf.compile_json_schema(
    "{\"type\": \"array\", \"minItems\": 2}",
  ).unwrap()
  assert_eq(two_plus.matches("[1, \"x\"]"), true)
  assert_eq(two_plus.matches("[1]"), false)

  match
    @moon-gbnf.compile_json_schema(
      "{\"type\": \"array\", \"minItems\": 3, \"maxItems\": 1}",
    ) {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for maxItems < minItems")
  }
}

///|
test "compile json schema escaped keys and const compound values" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "a\"b": { "const": { "k": [1, true] } },
    #|    "line\n": { "const": "hello\n\"world\"" }
    #|  },
    #|  "required": ["a\"b", "line\n"]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(
    cg.matches(
      "{\"a\\\"b\": {\"k\": [1, true]}, \"line\\n\": \"hello\\n\\\"world\\\"\"}",
    ),
    true,
  )
  assert_eq(
    cg.matches(
      "{\"a\\\"b\": {\"k\": [2, true]}, \"line\\n\": \"hello\\n\\\"world\\\"\"}",
    ),
    false,
  )
}

///|
test "compile json schema error variants InvalidJson, InvalidRef, UnsupportedSchema" {
  match @moon-gbnf.compile_json_schema("{bad json") {
    Err(@moon-gbnf.SchemaError::InvalidJson(_)) => ()
    _ => abort("expected InvalidJson")
  }
  match
    @moon-gbnf.compile_json_schema("{\"$ref\": \"https://example.com/a\"}") {
    Err(@moon-gbnf.SchemaError::InvalidRef(_)) => ()
    _ => abort("expected InvalidRef for external ref")
  }
  match @moon-gbnf.compile_json_schema("{\"$ref\": \"#/$defs/Missing\"}") {
    Err(@moon-gbnf.SchemaError::InvalidRef(_)) => ()
    _ => abort("expected InvalidRef for missing pointer")
  }
  match @moon-gbnf.compile_json_schema("{\"type\": \"tuple\"}") {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for unknown type")
  }
  match @moon-gbnf.compile_json_schema("{\"enum\": []}") {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for empty enum")
  }
  match @moon-gbnf.compile_json_schema("42") {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => abort("expected UnsupportedSchema for non-object schema")
  }
}

///|
test "compile json schema type array union and typeless inference" {
  let union_cg = @moon-gbnf.compile_json_schema(
    "{\"type\": [\"integer\", \"boolean\", \"null\"]}",
  ).unwrap()
  assert_eq(union_cg.matches("10"), true)
  assert_eq(union_cg.matches("false"), true)
  assert_eq(union_cg.matches("null"), true)
  assert_eq(union_cg.matches("\"str\""), false)

  // Draft 2020-12 §7.6.1: untyped schemas constrain only the applicable primitive type
  // while preserving all other 5 JSON primitive types.
  let typeless_obj = @moon-gbnf.compile_json_schema(
    "{\"properties\": {\"x\": {\"type\": \"integer\"}}, \"required\": [\"x\"]}",
  ).unwrap()
  assert_eq(typeless_obj.matches("{\"x\": 5}"), true)
  assert_eq(typeless_obj.matches("{}"), false)
  assert_eq(typeless_obj.matches("{\"x\": \"bad\"}"), false)
  assert_eq(typeless_obj.matches("5"), true)

  let typeless_arr = @moon-gbnf.compile_json_schema(
    "{\"items\": {\"type\": \"boolean\"}, \"minItems\": 1}",
  ).unwrap()
  assert_eq(typeless_arr.matches("[true, false]"), true)
  assert_eq(typeless_arr.matches("[]"), false)
  assert_eq(typeless_arr.matches("[1]"), false)
  assert_eq(typeless_arr.matches("5"), true)
}

///|
test "compile json schema nested array of objects of arrays" {
  let schema =
    #|{
    #|  "type": "array",
    #|  "items": {
    #|    "type": "object",
    #|    "properties": {
    #|      "name": { "type": "string" },
    #|      "scores": { "type": "array", "items": { "type": "integer" } }
    #|    },
    #|    "required": ["name", "scores"]
    #|  }
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_eq(
    cg.matches(
      "[{\"name\": \"alice\", \"scores\": [10, 20]}, {\"name\": \"bob\", \"scores\": []}]",
    ),
    true,
  )
  assert_eq(cg.matches("[{\"name\": \"alice\", \"scores\": [\"bad\"]}]"), false)
}
