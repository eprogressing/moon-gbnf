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
