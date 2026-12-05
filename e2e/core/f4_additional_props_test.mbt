// Copyright 2026 eprogressing
//
// Original MoonBit E2E test code in this file is licensed under the Apache
// License, Version 2.0 (see LICENSE and NOTICE).

///|
fn assert_addprops_unsupported(schema : String) -> Unit raise {
  let err = @harness.assert_schema_error(schema)
  match err {
    UnsupportedSchema(msg) => assert_true(msg.length() > 0)
    _ => fail("expected UnsupportedSchema error, got: \{err}")
  }
}

///|
test "E2-F4-T1-01 additionalProperties false strictly closed object" {
  let schema =
    #|{"type": "object", "properties": {"id": {"type": "integer"}, "name": {"type": "string"}}, "required": ["id"], "additionalProperties": false}
  @harness.assert_schema_accepts(schema, "{\"id\": 1}")
  @harness.assert_schema_accepts(schema, "{\"id\": 1, \"name\": \"alice\"}")
  @harness.assert_schema_rejects(schema, "{\"id\": 1, \"extra\": true}")
  @harness.assert_schema_rejects(
    schema, "{\"id\": 1, \"name\": \"alice\", \"extra\": 2}",
  )
  @harness.assert_schema_rejects(schema, "{\"name\": \"alice\"}")
}

///|
test "E2-F4-T1-02 additionalProperties true allows arbitrary extra json values" {
  let schema =
    #|{"type": "object", "properties": {"id": {"type": "integer"}}, "required": ["id"], "additionalProperties": true}
  @harness.assert_schema_accepts(schema, "{\"id\": 1}")
  @harness.assert_schema_accepts(
    schema, "{\"id\": 1, \"note\": \"hi\", \"count\": 2.5, \"tags\": [\"a\", null], \"meta\": {\"k\": false}}",
  )
  @harness.assert_schema_rejects(schema, "{\"note\": \"hi\"}")
  @harness.assert_schema_rejects(
    schema, "{\"id\": \"not-int\", \"note\": \"hi\"}",
  )
}

///|
test "E2-F4-T1-03 additionalProperties schema object validates extra property values" {
  let schema_a =
    #|{"type": "object", "properties": {"id": {"type": "integer"}}, "required": ["id"], "additionalProperties": {"type": "string"}}
  @harness.assert_schema_accepts(schema_a, "{\"id\": 7}")
  @harness.assert_schema_accepts(
    schema_a, "{\"id\": 7, \"role\": \"admin\", \"dept\": \"eng\"}",
  )
  @harness.assert_schema_rejects(schema_a, "{\"id\": 7, \"role\": 123}")
  @harness.assert_schema_rejects(schema_a, "{\"id\": 7, \"role\": true}")
  let schema_b =
    #|{"type": "object", "properties": {"id": {"type": "integer"}}, "required": ["id"], "additionalProperties": {"type": "integer", "minimum": 1, "maximum": 10}}
  @harness.assert_schema_accepts(schema_b, "{\"id\": 0, \"score\": 10}")
  @harness.assert_schema_rejects(schema_b, "{\"id\": 0, \"score\": 11}")
  @harness.assert_schema_rejects(schema_b, "{\"id\": 0, \"score\": 0}")
}

///|
test "E2-F4-T1-04 additionalProperties without properties keyword" {
  let schema_a =
    #|{"type": "object", "additionalProperties": false}
  @harness.assert_schema_accepts(schema_a, "{}")
  @harness.assert_schema_accepts(schema_a, " { } ")
  @harness.assert_schema_rejects(schema_a, "{\"a\": 1}")
  @harness.assert_schema_rejects(schema_a, "[]")
  let schema_b =
    #|{"type": "object", "additionalProperties": true}
  @harness.assert_schema_accepts(schema_b, "{}")
  @harness.assert_schema_accepts(schema_b, "{\"a\": 1, \"b\": \"two\"}")
  @harness.assert_schema_rejects(schema_b, "[]")
  @harness.assert_schema_rejects(schema_b, "\"str\"")
  let schema_c =
    #|{"type": "object", "additionalProperties": {"type": "boolean"}}
  @harness.assert_schema_accepts(schema_c, "{}")
  @harness.assert_schema_accepts(schema_c, "{\"a\": true, \"b\": false}")
  @harness.assert_schema_rejects(schema_c, "{\"a\": 1}")
  @harness.assert_schema_rejects(schema_c, "{\"a\": \"true\"}")
}

///|
test "E2-F4-T1-05 additionalProperties combined with required and optional properties" {
  let schema =
    #|{"type": "object", "properties": {"req": {"type": "integer"}, "opt1": {"type": "string"}, "opt2": {"type": "boolean"}}, "required": ["req"], "additionalProperties": {"type": "integer"}}
  @harness.assert_schema_accepts(schema, "{\"req\": 1}")
  @harness.assert_schema_accepts(schema, "{\"req\": 1, \"opt1\": \"a\"}")
  @harness.assert_schema_accepts(schema, "{\"req\": 1, \"opt2\": true}")
  @harness.assert_schema_accepts(
    schema, "{\"req\": 1, \"opt1\": \"a\", \"opt2\": false, \"x\": 9, \"y\": -2}",
  )
  @harness.assert_schema_accepts(schema, "{\"req\": 1, \"x\": 9}")
  @harness.assert_schema_rejects(schema, "{\"req\": 1, \"opt1\": 99}")
  @harness.assert_schema_rejects(schema, "{\"req\": 1, \"x\": \"bad\"}")
  @harness.assert_schema_rejects(schema, "{\"opt1\": \"a\", \"x\": 9}")
}

///|
test "E2-F4-T1-06 additionalProperties applies to required key omitted from properties" {
  let schema =
    #|{"type": "object", "properties": {"a": {"type": "integer"}}, "required": ["a", "b"], "additionalProperties": {"type": "string"}}
  @harness.assert_schema_accepts(schema, "{\"a\": 1, \"b\": \"ok\"}")
  @harness.assert_schema_accepts(
    schema, "{\"a\": 1, \"b\": \"ok\", \"c\": \"extra\"}",
  )
  @harness.assert_schema_rejects(schema, "{\"a\": 1}")
  @harness.assert_schema_rejects(schema, "{\"a\": 1, \"b\": 2}")
}

///|
test "E2-F4-T2-01 additionalProperties key exclusion prevents declared key schema bypass" {
  let schema =
    #|{"type": "object", "properties": {"id": {"type": "integer"}, "item": {"type": "boolean"}}, "required": [], "additionalProperties": {"type": "string"}}
  @harness.assert_schema_accepts(schema, "{\"i\": \"ok\"}")
  @harness.assert_schema_accepts(schema, "{\"id2\": \"ok\"}")
  @harness.assert_schema_accepts(schema, "{\"ite\": \"ok\"}")
  @harness.assert_schema_accepts(schema, "{\"items\": \"ok\"}")
  @harness.assert_schema_accepts(schema, "{\"id\": 42, \"id_str\": \"ok\"}")
  @harness.assert_schema_rejects(schema, "{\"id\": \"wrong_type\"}")
  @harness.assert_schema_rejects(schema, "{\"item\": \"not_bool\"}")
  @harness.assert_schema_rejects(schema, "{\"id\": 1, \"item\": \"not_bool\"}")
}

///|
test "E2-F4-T2-02 additionalProperties empty object when all properties optional" {
  let schema_a =
    #|{"type": "object", "properties": {"a": {"type": "integer"}, "b": {"type": "string"}}, "additionalProperties": false}
  @harness.assert_schema_accepts(schema_a, "{}")
  @harness.assert_schema_accepts(schema_a, "{\"a\": 1}")
  @harness.assert_schema_accepts(schema_a, "{\"b\": \"x\"}")
  @harness.assert_schema_accepts(schema_a, "{\"a\": 1, \"b\": \"x\"}")
  @harness.assert_schema_rejects(schema_a, "{\"c\": 1}")
  @harness.assert_schema_rejects(schema_a, "{\"a\": 1, }")
  let schema_b =
    #|{"type": "object", "properties": {"a": {"type": "integer"}}, "additionalProperties": true}
  @harness.assert_schema_accepts(schema_b, "{}")
  @harness.assert_schema_accepts(schema_b, "{\"a\": 1}")
  @harness.assert_schema_accepts(schema_b, "{\"extra\": [1, 2]}")
  @harness.assert_schema_accepts(schema_b, "{\"a\": 1, \"extra\": [1, 2]}")
  @harness.assert_schema_rejects(schema_b, "{\"a\": \"wrong\"}")
}

///|
test "E2-F4-T2-03 additionalProperties false with empty properties object allows only empty object" {
  let schema =
    #|{"type": "object", "properties": {}, "additionalProperties": false}
  @harness.assert_schema_accepts(schema, "{}")
  @harness.assert_schema_accepts(schema, " {\n\t} ")
  @harness.assert_schema_rejects(schema, "{\"k\": 1}")
  @harness.assert_schema_rejects(schema, "{\"\": null}")
  @harness.assert_schema_rejects(schema, "null")
}

///|
test "E2-F4-T2-04 additionalProperties rejects invalid types and missing required when false" {
  let schemas = [
    (
      #|{"type": "object", "properties": {"a": {"type": "integer"}}, "additionalProperties": "false"}
    ),
    (
      #|{"type": "object", "properties": {"a": {"type": "integer"}}, "additionalProperties": 123}
    ),
    (
      #|{"type": "object", "properties": {"a": {"type": "integer"}}, "additionalProperties": []}
    ),
    (
      #|{"type": "object", "properties": {"a": {"type": "integer"}}, "required": ["a", "missing_key"], "additionalProperties": false}
    ),
  ]
  for s in schemas {
    assert_addprops_unsupported(s)
  }
}

///|
test "E2-F4-T2-05 additionalProperties special chars escaped keys unicode and empty key" {
  let schema =
    #|{"type": "object", "properties": {"k\"1": {"type": "integer"}}, "additionalProperties": {"type": "string"}}
  let valid_input =
    #|{"k\"1": 5, "extra-key": "ok", "a\"b": "q", "line\\n": "nl", "中文": "zh", "": "empty"}
  let bad_declared_bypass =
    #|{"k\"1": "wrong"}
  let bad_extra_type =
    #|{"extra": 123}
  let bad_unescaped_key =
    #|{"bad"key": "v"}
  @harness.assert_schema_accepts(schema, valid_input)
  @harness.assert_schema_rejects(schema, bad_declared_bypass)
  @harness.assert_schema_rejects(schema, bad_extra_type)
  @harness.assert_schema_rejects(schema, bad_unescaped_key)
}

///|
test "E2-F4-T2-06 additionalProperties multi-key prefix overlap trie exclusion" {
  let schema =
    #|{"type": "object", "properties": {"a": {"type": "integer"}, "ab": {"type": "integer"}, "abc": {"type": "boolean"}, "ac": {"type": "string"}}, "additionalProperties": {"type": "null"}}
  @harness.assert_schema_accepts(
    schema, "{\"a\": 1, \"ab\": 2, \"abc\": true, \"ac\": \"s\", \"\": null, \"ad\": null, \"abcd\": null, \"b\": null}",
  )
  @harness.assert_schema_rejects(schema, "{\"a\": null}")
  @harness.assert_schema_rejects(schema, "{\"ab\": null}")
  @harness.assert_schema_rejects(schema, "{\"abc\": null}")
  @harness.assert_schema_rejects(schema, "{\"ac\": null}")
}
