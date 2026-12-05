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
