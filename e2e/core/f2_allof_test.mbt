// Copyright 2026 eprogressing
//
// Original MoonBit E2E test code in this file is licensed under the Apache
// License, Version 2.0 (see LICENSE and NOTICE).

///|
fn assert_allof_unsupported(schema : String) -> Unit raise {
  let err = @harness.assert_schema_error(schema)
  match err {
    UnsupportedSchema(msg) => assert_true(msg.length() > 0)
    _ => fail("expected UnsupportedSchema error, got: \{err}")
  }
}

///|
test "E2-F2-T1-01 allOf merges disjoint properties and required" {
  let schema =
    #|{"allOf": [{"type": "object", "properties": {"id": {"type": "integer"}}, "required": ["id"]}, {"properties": {"name": {"type": "string"}}, "required": ["name"]}]}
  @harness.assert_schema_accepts(schema, "{\"id\": 1, \"name\": \"alice\"}")
  @harness.assert_schema_rejects(schema, "{\"id\": 1}")
  @harness.assert_schema_rejects(schema, "{\"name\": \"alice\"}")
  @harness.assert_schema_rejects(
    schema, "{\"id\": \"bad\", \"name\": \"alice\"}",
  )
}

///|
test "E2-F2-T1-02 allOf merges sibling keywords with branches" {
  let schema_a =
    #|{"type": "integer", "minimum": 10, "allOf": [{"maximum": 20}]}
  @harness.assert_schema_accepts(schema_a, "10")
  @harness.assert_schema_accepts(schema_a, "15")
  @harness.assert_schema_accepts(schema_a, "20")
  @harness.assert_schema_rejects(schema_a, "9")
  @harness.assert_schema_rejects(schema_a, "21")
  @harness.assert_schema_rejects(schema_a, "15.5")
  let schema_b =
    #|{"type": "object", "properties": {"version": {"type": "integer"}}, "required": ["version"], "allOf": [{"properties": {"flag": {"type": "boolean"}}, "required": ["flag"]}]}
  @harness.assert_schema_accepts(schema_b, "{\"flag\": true, \"version\": 2}")
  @harness.assert_schema_rejects(schema_b, "{\"flag\": true}")
  @harness.assert_schema_rejects(schema_b, "{\"version\": 2}")
  @harness.assert_schema_rejects(
    schema_b, "{\"flag\": \"yes\", \"version\": 2}",
  )
}

///|
test "E2-F2-T1-03 allOf flattens nested allOf branches" {
  let schema =
    #|{"allOf": [{"type": "object", "properties": {"a": {"type": "integer"}}, "required": ["a"]}, {"allOf": [{"properties": {"b": {"type": "string"}}, "required": ["b"]}, {"properties": {"c": {"type": "boolean"}}}]}]}
  @harness.assert_schema_accepts(schema, "{\"a\": 1, \"b\": \"ok\"}")
  @harness.assert_schema_accepts(
    schema, "{\"a\": 1, \"b\": \"ok\", \"c\": false}",
  )
  @harness.assert_schema_rejects(schema, "{\"a\": 1}")
  @harness.assert_schema_rejects(
    schema, "{\"a\": 1, \"b\": \"ok\", \"c\": 123}",
  )
}

///|
test "E2-F2-T1-04 allOf resolves internal ref inside branches" {
  let schema =
    #|{"$defs": {"Named": {"type": "object", "properties": {"name": {"type": "string"}}, "required": ["name"]}, "Aged": {"properties": {"age": {"type": "integer", "minimum": 0}}, "required": ["age"]}}, "allOf": [{"$ref": "#/$defs/Named"}, {"$ref": "#/$defs/Aged"}]}
  @harness.assert_schema_accepts(schema, "{\"name\": \"bob\", \"age\": 30}")
  @harness.assert_schema_accepts(schema, "{\"name\": \"eve\", \"age\": 0}")
  @harness.assert_schema_rejects(schema, "{\"name\": \"bob\", \"age\": -1}")
  @harness.assert_schema_rejects(schema, "{\"name\": \"bob\"}")
}

///|
test "E2-F2-T1-05 allOf narrows types numeric bounds and string length" {
  let schema_a =
    #|{"allOf": [{"type": "number", "minimum": 0, "maximum": 100}, {"type": "integer", "minimum": 10, "exclusiveMaximum": 20}]}
  @harness.assert_schema_accepts(schema_a, "10")
  @harness.assert_schema_accepts(schema_a, "15")
  @harness.assert_schema_accepts(schema_a, "19")
  @harness.assert_schema_rejects(schema_a, "9")
  @harness.assert_schema_rejects(schema_a, "20")
  @harness.assert_schema_rejects(schema_a, "15.5")
  @harness.assert_schema_rejects(schema_a, "\"15\"")
  let schema_b =
    #|{"allOf": [{"type": "string", "minLength": 2, "maxLength": 10}, {"minLength": 4, "maxLength": 6}]}
  @harness.assert_schema_accepts(schema_b, "\"abcd\"")
  @harness.assert_schema_accepts(schema_b, "\"abcdef\"")
  @harness.assert_schema_rejects(schema_b, "\"abc\"")
  @harness.assert_schema_rejects(schema_b, "\"abcdefg\"")
}

///|
test "E2-F2-T1-06 allOf recursively merges shared properties and enum narrowing" {
  let schema_a =
    #|{"allOf": [{"type": "object", "properties": {"cfg": {"type": "object", "properties": {"host": {"type": "string"}}, "required": ["host"]}}, "required": ["cfg"]}, {"properties": {"cfg": {"properties": {"port": {"type": "integer", "minimum": 1, "maximum": 65535}}, "required": ["port"]}}}]}
  @harness.assert_schema_accepts(
    schema_a, "{\"cfg\": {\"host\": \"localhost\", \"port\": 8080}}",
  )
  @harness.assert_schema_rejects(
    schema_a, "{\"cfg\": {\"host\": \"localhost\"}}",
  )
  @harness.assert_schema_rejects(
    schema_a, "{\"cfg\": {\"host\": \"localhost\", \"port\": 70000}}",
  )
  let schema_b =
    #|{"allOf": [{"enum": ["x", 3, 7, 12]}, {"type": "integer", "minimum": 5}]}
  @harness.assert_schema_accepts(schema_b, "7")
  @harness.assert_schema_accepts(schema_b, "12")
  @harness.assert_schema_rejects(schema_b, "\"x\"")
  @harness.assert_schema_rejects(schema_b, "3")
  @harness.assert_schema_rejects(schema_b, "8")
}

///|
test "E2-F2-T2-01 allOf rejects conflicting types" {
  assert_allof_unsupported(
    (
      #|{"allOf": [{"type": "string"}, {"type": "integer"}]}
    ),
  )
  assert_allof_unsupported(
    (
      #|{"allOf": [{"type": "object"}, {"type": "array"}]}
    ),
  )
}

///|
test "E2-F2-T2-02 allOf rejects conflicting numeric and length bounds" {
  assert_allof_unsupported(
    (
      #|{"allOf": [{"type": "integer", "minimum": 10}, {"maximum": 5}]}
    ),
  )
  assert_allof_unsupported(
    (
      #|{"allOf": [{"type": "integer", "minimum": 5}, {"exclusiveMaximum": 5}]}
    ),
  )
  assert_allof_unsupported(
    (
      #|{"allOf": [{"type": "string", "minLength": 8}, {"maxLength": 4}]}
    ),
  )
}

///|
test "E2-F2-T2-03 allOf rejects incompatible const and enum intersections" {
  assert_allof_unsupported(
    (
      #|{"allOf": [{"const": "alpha"}, {"const": "beta"}]}
    ),
  )
  assert_allof_unsupported(
    (
      #|{"allOf": [{"enum": [1, 2]}, {"enum": [3, 4]}]}
    ),
  )
  assert_allof_unsupported(
    (
      #|{"allOf": [{"enum": ["a", "b"]}, {"type": "integer"}]}
    ),
  )
  assert_allof_unsupported(
    (
      #|{"allOf": [{"const": 2}, {"type": "integer", "minimum": 5}]}
    ),
  )
}

///|
test "E2-F2-T2-04 allOf rejects additionalProperties false branch conflict and cyclic ref" {
  assert_allof_unsupported(
    (
      #|{"allOf": [{"type": "object", "properties": {"a": {"type": "integer"}}, "additionalProperties": false}, {"properties": {"b": {"type": "string"}}, "required": ["b"]}]}
    ),
  )
  let cyclic_schema =
    #|{"$defs": {"A": {"allOf": [{"$ref": "#/$defs/A"}]}}, "$ref": "#/$defs/A"}
  let err = @harness.assert_schema_error(cyclic_schema)
  match err {
    InvalidRef(msg) => assert_true(msg.length() > 0)
    _ => fail("expected InvalidRef for cyclic allOf $ref, got: \{err}")
  }
}

///|
test "E2-F2-T2-05 allOf empty array single branch and boolean schemas" {
  let schema_a =
    #|{"allOf": []}
  @harness.assert_schema_accepts(schema_a, "42")
  @harness.assert_schema_accepts(schema_a, "\"hi\"")
  @harness.assert_schema_accepts(schema_a, "{}")
  @harness.assert_schema_accepts(schema_a, "[1, true]")
  @harness.assert_schema_accepts(schema_a, "null")
  @harness.assert_schema_rejects(schema_a, "{bad")
  @harness.assert_schema_rejects(schema_a, "")
  let schema_b =
    #|{"allOf": [{"type": "integer", "minimum": 1, "maximum": 3}]}
  @harness.assert_schema_accepts(schema_b, "1")
  @harness.assert_schema_accepts(schema_b, "3")
  @harness.assert_schema_rejects(schema_b, "0")
  @harness.assert_schema_rejects(schema_b, "4")
  let schema_c =
    #|{"allOf": [true, {"type": "boolean"}]}
  @harness.assert_schema_accepts(schema_c, "true")
  @harness.assert_schema_accepts(schema_c, "false")
  @harness.assert_schema_rejects(schema_c, "1")
  assert_allof_unsupported(
    (
      #|{"allOf": [false, {"type": "string"}]}
    ),
  )
}

///|
test "E2-F2-T2-06 allOf shared property conflict and outer typed additionalProperties" {
  // Draft 2020-12: optional property `"x"` with unsatisfiable intersection (integer & string)
  // forbids `"x"` while preserving satisfiable objects that omit `"x"` (e.g. `{}`, `{"y": 1}`).
  let schema_opt_conflict =
    #|{"allOf": [{"type": "object", "properties": {"x": {"type": "integer"}}}, {"properties": {"x": {"type": "string"}}}]}
  @harness.assert_schema_accepts(schema_opt_conflict, "{}")
  @harness.assert_schema_accepts(schema_opt_conflict, "{\"y\": 1}")
  @harness.assert_schema_rejects(schema_opt_conflict, "{\"x\": 1}")
  @harness.assert_schema_rejects(schema_opt_conflict, "{\"x\": \"s\"}")
  // When `"x"` is required, the shared property conflict is genuinely unsatisfiable.
  assert_allof_unsupported(
    (
      #|{"allOf": [{"type": "object", "properties": {"x": {"type": "integer"}}, "required": ["x"]}, {"properties": {"x": {"type": "string"}}}]}
    ),
  )
  // Draft 2020-12 §10.3.2.3: outer `additionalProperties: {"type": "string"}` without outer
  // `properties` also applies to `"a"`, conflicting with inner `a: integer` -> unsatisfiable.
  assert_allof_unsupported(
    (
      #|{"allOf": [{"type": "object", "properties": {"a": {"type": "integer"}}, "required": ["a"]}], "additionalProperties": {"type": "string"}}
    ),
  )
  // Valid Draft 2020-12: declare `"a"` in sibling `properties` alongside outer `additionalProperties`.
  let schema_b =
    #|{"allOf": [{"type": "object", "properties": {"a": {"type": "integer"}}, "required": ["a"]}], "properties": {"a": true}, "additionalProperties": {"type": "string"}}
  @harness.assert_schema_accepts(schema_b, "{\"a\": 1}")
  @harness.assert_schema_accepts(schema_b, "{\"a\": 1, \"extra\": \"ok\"}")
  @harness.assert_schema_rejects(schema_b, "{\"a\": 1, \"extra\": 99}")
  @harness.assert_schema_rejects(schema_b, "{\"a\": \"bad\"}")
}
