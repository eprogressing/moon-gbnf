// Copyright 2026 eprogressing (MoonBit test harness glue, Apache-2.0)
// Embedded JSON Schema Test Suite cases:
// Copyright (c) 2012 Julian Berman (MIT License; see
// licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt and THIRD_PARTY_LICENSES.md)
//
// Auto-generated from json-schema-org/JSON-Schema-Test-Suite (Draft 2020-12).
// Category: Required Draft 2020-12 Applicator tests

///|
test "suite/allOf" {
  run_suite_file("allOf.json", [
    {
      desc: "allOf",
      schema: "{\"allOf\":[{\"properties\":{\"bar\":{\"type\":\"integer\"}},\"required\":[\"bar\"]},{\"properties\":{\"foo\":{\"type\":\"string\"}},\"required\":[\"foo\"]}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "allOf", data: "{\"foo\":\"baz\",\"bar\":2}", valid: true, },
        { desc: "mismatch second", data: "{\"foo\":\"baz\"}", valid: false, },
        { desc: "mismatch first", data: "{\"bar\":2}", valid: false, },
        {
          desc: "wrong type",
          data: "{\"foo\":\"baz\",\"bar\":\"quux\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "allOf with base schema",
      schema: "{\"properties\":{\"bar\":{\"type\":\"integer\"}},\"required\":[\"bar\"],\"allOf\":[{\"properties\":{\"foo\":{\"type\":\"string\"}},\"required\":[\"foo\"]},{\"properties\":{\"baz\":{\"type\":\"null\"}},\"required\":[\"baz\"]}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid",
          data: "{\"foo\":\"quux\",\"bar\":2,\"baz\":null}",
          valid: true,
        },
        {
          desc: "mismatch base schema",
          data: "{\"foo\":\"quux\",\"baz\":null}",
          valid: false,
        },
        {
          desc: "mismatch first allOf",
          data: "{\"bar\":2,\"baz\":null}",
          valid: false,
        },
        {
          desc: "mismatch second allOf",
          data: "{\"foo\":\"quux\",\"bar\":2}",
          valid: false,
        },
        { desc: "mismatch both", data: "{\"bar\":2}", valid: false, },
      ],
    },
    {
      desc: "allOf simple types",
      schema: "{\"allOf\":[{\"maximum\":30},{\"minimum\":20}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid", data: "25", valid: true, },
        { desc: "mismatch one", data: "35", valid: false, },
      ],
    },
    {
      desc: "allOf with boolean schemas, all true",
      schema: "{\"allOf\":[true,true]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is valid", data: "\"foo\"", valid: true, }],
    },
    {
      desc: "allOf with boolean schemas, some false",
      schema: "{\"allOf\":[true,false]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is invalid", data: "\"foo\"", valid: false, }],
    },
    {
      desc: "allOf with boolean schemas, all false",
      schema: "{\"allOf\":[false,false]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is invalid", data: "\"foo\"", valid: false, }],
    },
    {
      desc: "allOf with one empty schema",
      schema: "{\"allOf\":[{}]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any data is valid", data: "1", valid: true, }],
    },
    {
      desc: "allOf with two empty schemas",
      schema: "{\"allOf\":[{},{}]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any data is valid", data: "1", valid: true, }],
    },
    {
      desc: "allOf with the first empty schema",
      schema: "{\"allOf\":[{},{\"type\":\"number\"}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "number is valid", data: "1", valid: true, },
        { desc: "string is invalid", data: "\"foo\"", valid: false, },
      ],
    },
    {
      desc: "allOf with the last empty schema",
      schema: "{\"allOf\":[{\"type\":\"number\"},{}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "number is valid", data: "1", valid: true, },
        { desc: "string is invalid", data: "\"foo\"", valid: false, },
      ],
    },
    {
      desc: "nested allOf, to check validation semantics",
      schema: "{\"allOf\":[{\"allOf\":[{\"type\":\"null\"}]}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "null is valid", data: "null", valid: true, },
        { desc: "anything non-null is invalid", data: "123", valid: false, },
      ],
    },
    {
      desc: "allOf combined with anyOf, oneOf",
      schema: "{\"allOf\":[{\"multipleOf\":2}],\"anyOf\":[{\"multipleOf\":3}],\"oneOf\":[{\"multipleOf\":5}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "allOf: false, anyOf: false, oneOf: false",
          data: "1",
          valid: false,
        },
        {
          desc: "allOf: false, anyOf: false, oneOf: true",
          data: "5",
          valid: false,
        },
        {
          desc: "allOf: false, anyOf: true, oneOf: false",
          data: "3",
          valid: false,
        },
        {
          desc: "allOf: false, anyOf: true, oneOf: true",
          data: "15",
          valid: false,
        },
        {
          desc: "allOf: true, anyOf: false, oneOf: false",
          data: "2",
          valid: false,
        },
        {
          desc: "allOf: true, anyOf: false, oneOf: true",
          data: "10",
          valid: false,
        },
        {
          desc: "allOf: true, anyOf: true, oneOf: false",
          data: "6",
          valid: false,
        },
        {
          desc: "allOf: true, anyOf: true, oneOf: true",
          data: "30",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/anyOf" {
  run_suite_file("anyOf.json", [
    {
      desc: "anyOf",
      schema: "{\"anyOf\":[{\"type\":\"integer\"},{\"minimum\":2}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "first anyOf valid", data: "1", valid: true, },
        { desc: "second anyOf valid", data: "2.5", valid: true, },
        { desc: "both anyOf valid", data: "3", valid: true, },
        { desc: "neither anyOf valid", data: "1.5", valid: false, },
      ],
    },
    {
      desc: "anyOf with base schema",
      schema: "{\"type\":\"string\",\"anyOf\":[{\"maxLength\":2},{\"minLength\":4}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "mismatch base schema", data: "3", valid: false, },
        { desc: "one anyOf valid", data: "\"foobar\"", valid: true, },
        { desc: "both anyOf invalid", data: "\"foo\"", valid: false, },
      ],
    },
    {
      desc: "anyOf with boolean schemas, all true",
      schema: "{\"anyOf\":[true,true]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is valid", data: "\"foo\"", valid: true, }],
    },
    {
      desc: "anyOf with boolean schemas, some true",
      schema: "{\"anyOf\":[true,false]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is valid", data: "\"foo\"", valid: true, }],
    },
    {
      desc: "anyOf with boolean schemas, all false",
      schema: "{\"anyOf\":[false,false]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is invalid", data: "\"foo\"", valid: false, }],
    },
    {
      desc: "anyOf complex types",
      schema: "{\"anyOf\":[{\"properties\":{\"bar\":{\"type\":\"integer\"}},\"required\":[\"bar\"]},{\"properties\":{\"foo\":{\"type\":\"string\"}},\"required\":[\"foo\"]}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "first anyOf valid (complex)",
          data: "{\"bar\":2}",
          valid: true,
        },
        {
          desc: "second anyOf valid (complex)",
          data: "{\"foo\":\"baz\"}",
          valid: true,
        },
        {
          desc: "both anyOf valid (complex)",
          data: "{\"foo\":\"baz\",\"bar\":2}",
          valid: true,
        },
        {
          desc: "neither anyOf valid (complex)",
          data: "{\"foo\":2,\"bar\":\"quux\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "anyOf with one empty schema",
      schema: "{\"anyOf\":[{\"type\":\"number\"},{}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "string is valid", data: "\"foo\"", valid: true, },
        { desc: "number is valid", data: "123", valid: true, },
      ],
    },
    {
      desc: "nested anyOf, to check validation semantics",
      schema: "{\"anyOf\":[{\"anyOf\":[{\"type\":\"null\"}]}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "null is valid", data: "null", valid: true, },
        { desc: "anything non-null is invalid", data: "123", valid: false, },
      ],
    },
  ])
}

///|
test "suite/oneOf" {
  run_suite_file("oneOf.json", [
    {
      desc: "oneOf",
      schema: "{\"oneOf\":[{\"type\":\"integer\"},{\"minimum\":2}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "first oneOf valid", data: "1", valid: true, },
        { desc: "second oneOf valid", data: "2.5", valid: true, },
        { desc: "both oneOf valid", data: "3", valid: false, },
        { desc: "neither oneOf valid", data: "1.5", valid: false, },
      ],
    },
    {
      desc: "oneOf with base schema",
      schema: "{\"type\":\"string\",\"oneOf\":[{\"minLength\":2},{\"maxLength\":4}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "mismatch base schema", data: "3", valid: false, },
        { desc: "one oneOf valid", data: "\"foobar\"", valid: true, },
        { desc: "both oneOf valid", data: "\"foo\"", valid: false, },
      ],
    },
    {
      desc: "oneOf with boolean schemas, all true",
      schema: "{\"oneOf\":[true,true,true]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is invalid", data: "\"foo\"", valid: false, }],
    },
    {
      desc: "oneOf with boolean schemas, one true",
      schema: "{\"oneOf\":[true,false,false]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is valid", data: "\"foo\"", valid: true, }],
    },
    {
      desc: "oneOf with boolean schemas, more than one true",
      schema: "{\"oneOf\":[true,true,false]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is invalid", data: "\"foo\"", valid: false, }],
    },
    {
      desc: "oneOf with boolean schemas, all false",
      schema: "{\"oneOf\":[false,false,false]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is invalid", data: "\"foo\"", valid: false, }],
    },
    {
      desc: "oneOf complex types",
      schema: "{\"oneOf\":[{\"properties\":{\"bar\":{\"type\":\"integer\"}},\"required\":[\"bar\"]},{\"properties\":{\"foo\":{\"type\":\"string\"}},\"required\":[\"foo\"]}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "first oneOf valid (complex)",
          data: "{\"bar\":2}",
          valid: true,
        },
        {
          desc: "second oneOf valid (complex)",
          data: "{\"foo\":\"baz\"}",
          valid: true,
        },
        {
          desc: "both oneOf valid (complex)",
          data: "{\"foo\":\"baz\",\"bar\":2}",
          valid: false,
        },
        {
          desc: "neither oneOf valid (complex)",
          data: "{\"foo\":2,\"bar\":\"quux\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "oneOf with empty schema",
      schema: "{\"oneOf\":[{\"type\":\"number\"},{}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "one valid - valid", data: "\"foo\"", valid: true, },
        { desc: "both valid - invalid", data: "123", valid: false, },
      ],
    },
    {
      desc: "oneOf with required",
      schema: "{\"type\":\"object\",\"oneOf\":[{\"required\":[\"foo\",\"bar\"]},{\"required\":[\"foo\",\"baz\"]}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "both invalid - invalid", data: "{\"bar\":2}", valid: false, },
        {
          desc: "first valid - valid",
          data: "{\"foo\":1,\"bar\":2}",
          valid: true,
        },
        {
          desc: "second valid - valid",
          data: "{\"foo\":1,\"baz\":3}",
          valid: true,
        },
        {
          desc: "both valid - invalid",
          data: "{\"foo\":1,\"bar\":2,\"baz\":3}",
          valid: false,
        },
      ],
    },
    {
      desc: "oneOf with missing optional property",
      schema: "{\"oneOf\":[{\"properties\":{\"bar\":{},\"baz\":{}},\"required\":[\"bar\"]},{\"properties\":{\"foo\":{}},\"required\":[\"foo\"]}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "first oneOf valid", data: "{\"bar\":8}", valid: true, },
        { desc: "second oneOf valid", data: "{\"foo\":\"foo\"}", valid: true, },
        {
          desc: "both oneOf valid",
          data: "{\"foo\":\"foo\",\"bar\":8}",
          valid: false,
        },
        {
          desc: "neither oneOf valid",
          data: "{\"baz\":\"quux\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "nested oneOf, to check validation semantics",
      schema: "{\"oneOf\":[{\"oneOf\":[{\"type\":\"null\"}]}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "null is valid", data: "null", valid: true, },
        { desc: "anything non-null is invalid", data: "123", valid: false, },
      ],
    },
  ])
}

///|
test "suite/not" {
  run_suite_file("not.json", [
    {
      desc: "not",
      schema: "{\"not\":{\"type\":\"integer\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "allowed", data: "\"foo\"", valid: true, },
        { desc: "disallowed", data: "1", valid: false, },
      ],
    },
    {
      desc: "not multiple types",
      schema: "{\"not\":{\"type\":[\"integer\",\"boolean\"]}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid", data: "\"foo\"", valid: true, },
        { desc: "mismatch", data: "1", valid: false, },
        { desc: "other mismatch", data: "true", valid: false, },
      ],
    },
    {
      desc: "not more complex schema",
      schema: "{\"not\":{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "match", data: "1", valid: true, },
        { desc: "other match", data: "{\"foo\":1}", valid: true, },
        { desc: "mismatch", data: "{\"foo\":\"bar\"}", valid: false, },
      ],
    },
    {
      desc: "forbidden property",
      schema: "{\"properties\":{\"foo\":{\"not\":{}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "property present",
          data: "{\"foo\":1,\"bar\":2}",
          valid: false,
        },
        { desc: "property absent", data: "{\"bar\":1,\"baz\":2}", valid: true, },
      ],
    },
    {
      desc: "forbid everything with empty schema",
      schema: "{\"not\":{}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "number is invalid", data: "1", valid: false, },
        { desc: "string is invalid", data: "\"foo\"", valid: false, },
        { desc: "boolean true is invalid", data: "true", valid: false, },
        { desc: "boolean false is invalid", data: "false", valid: false, },
        { desc: "null is invalid", data: "null", valid: false, },
        { desc: "object is invalid", data: "{\"foo\":\"bar\"}", valid: false, },
        { desc: "empty object is invalid", data: "{}", valid: false, },
        { desc: "array is invalid", data: "[\"foo\"]", valid: false, },
        { desc: "empty array is invalid", data: "[]", valid: false, },
      ],
    },
    {
      desc: "forbid everything with boolean schema true",
      schema: "{\"not\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "number is invalid", data: "1", valid: false, },
        { desc: "string is invalid", data: "\"foo\"", valid: false, },
        { desc: "boolean true is invalid", data: "true", valid: false, },
        { desc: "boolean false is invalid", data: "false", valid: false, },
        { desc: "null is invalid", data: "null", valid: false, },
        { desc: "object is invalid", data: "{\"foo\":\"bar\"}", valid: false, },
        { desc: "empty object is invalid", data: "{}", valid: false, },
        { desc: "array is invalid", data: "[\"foo\"]", valid: false, },
        { desc: "empty array is invalid", data: "[]", valid: false, },
      ],
    },
    {
      desc: "allow everything with boolean schema false",
      schema: "{\"not\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "number is valid", data: "1", valid: true, },
        { desc: "string is valid", data: "\"foo\"", valid: true, },
        { desc: "boolean true is valid", data: "true", valid: true, },
        { desc: "boolean false is valid", data: "false", valid: true, },
        { desc: "null is valid", data: "null", valid: true, },
        { desc: "object is valid", data: "{\"foo\":\"bar\"}", valid: true, },
        { desc: "empty object is valid", data: "{}", valid: true, },
        { desc: "array is valid", data: "[\"foo\"]", valid: true, },
        { desc: "empty array is valid", data: "[]", valid: true, },
      ],
    },
    {
      desc: "double negation",
      schema: "{\"not\":{\"not\":{}}}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is valid", data: "\"foo\"", valid: true, }],
    },
    {
      desc: "collect annotations inside a 'not', even if collection is disabled",
      schema: "{\"not\":{\"$comment\":\"this subschema must still produce annotations internally, even though the 'not' will ultimately discard them\",\"anyOf\":[true,{\"properties\":{\"foo\":true}}],\"unevaluatedProperties\":false}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "unevaluated property", data: "{\"bar\":1}", valid: true, },
        {
          desc: "annotations are still collected inside a 'not'",
          data: "{\"foo\":1}",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/if-then-else" {
  run_suite_file("if-then-else.json", [
    {
      desc: "ignore if without then or else",
      schema: "{\"if\":{\"const\":0}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid when valid against lone if", data: "0", valid: true, },
        {
          desc: "valid when invalid against lone if",
          data: "\"hello\"",
          valid: true,
        },
      ],
    },
    {
      desc: "ignore then without if",
      schema: "{\"then\":{\"const\":0}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid when valid against lone then", data: "0", valid: true, },
        {
          desc: "valid when invalid against lone then",
          data: "\"hello\"",
          valid: true,
        },
      ],
    },
    {
      desc: "ignore else without if",
      schema: "{\"else\":{\"const\":0}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid when valid against lone else", data: "0", valid: true, },
        {
          desc: "valid when invalid against lone else",
          data: "\"hello\"",
          valid: true,
        },
      ],
    },
    {
      desc: "if and then without else",
      schema: "{\"if\":{\"exclusiveMaximum\":0},\"then\":{\"minimum\":-10}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid through then", data: "-1", valid: true, },
        { desc: "invalid through then", data: "-100", valid: false, },
        { desc: "valid when if test fails", data: "3", valid: true, },
      ],
    },
    {
      desc: "if and else without then",
      schema: "{\"if\":{\"exclusiveMaximum\":0},\"else\":{\"multipleOf\":2}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid when if test passes", data: "-1", valid: true, },
        { desc: "valid through else", data: "4", valid: true, },
        { desc: "invalid through else", data: "3", valid: false, },
      ],
    },
    {
      desc: "validate against correct branch, then vs else",
      schema: "{\"if\":{\"exclusiveMaximum\":0},\"then\":{\"minimum\":-10},\"else\":{\"multipleOf\":2}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid through then", data: "-1", valid: true, },
        { desc: "invalid through then", data: "-100", valid: false, },
        { desc: "valid through else", data: "4", valid: true, },
        { desc: "invalid through else", data: "3", valid: false, },
      ],
    },
    {
      desc: "non-interference across combined schemas",
      schema: "{\"allOf\":[{\"if\":{\"exclusiveMaximum\":0}},{\"then\":{\"minimum\":-10}},{\"else\":{\"multipleOf\":2}}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid, but would have been invalid through then",
          data: "-100",
          valid: true,
        },
        {
          desc: "valid, but would have been invalid through else",
          data: "3",
          valid: true,
        },
      ],
    },
    {
      desc: "if with boolean schema true",
      schema: "{\"if\":true,\"then\":{\"const\":\"then\"},\"else\":{\"const\":\"else\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "boolean schema true in if always chooses the then path (valid)",
          data: "\"then\"",
          valid: true,
        },
        {
          desc: "boolean schema true in if always chooses the then path (invalid)",
          data: "\"else\"",
          valid: false,
        },
      ],
    },
    {
      desc: "if with boolean schema false",
      schema: "{\"if\":false,\"then\":{\"const\":\"then\"},\"else\":{\"const\":\"else\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "boolean schema false in if always chooses the else path (invalid)",
          data: "\"then\"",
          valid: false,
        },
        {
          desc: "boolean schema false in if always chooses the else path (valid)",
          data: "\"else\"",
          valid: true,
        },
      ],
    },
    {
      desc: "if appears at the end when serialized (keyword processing sequence)",
      schema: "{\"then\":{\"const\":\"yes\"},\"else\":{\"const\":\"other\"},\"if\":{\"maxLength\":4}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "yes redirects to then and passes",
          data: "\"yes\"",
          valid: true,
        },
        {
          desc: "other redirects to else and passes",
          data: "\"other\"",
          valid: true,
        },
        {
          desc: "no redirects to then and fails",
          data: "\"no\"",
          valid: false,
        },
        {
          desc: "invalid redirects to else and fails",
          data: "\"invalid\"",
          valid: false,
        },
      ],
    },
    {
      desc: "then: false fails when condition matches",
      schema: "{\"if\":{\"const\":1},\"then\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "matches if \u{2192} then=false \u{2192} invalid",
          data: "1",
          valid: false,
        },
        {
          desc: "does not match if \u{2192} then ignored \u{2192} valid",
          data: "2",
          valid: true,
        },
      ],
    },
    {
      desc: "else: false fails when condition does not match",
      schema: "{\"if\":{\"const\":1},\"else\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "matches if \u{2192} else ignored \u{2192} valid",
          data: "1",
          valid: true,
        },
        {
          desc: "does not match if \u{2192} else executes \u{2192} invalid",
          data: "2",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/dependentSchemas" {
  run_suite_file("dependentSchemas.json", [
    {
      desc: "single dependency",
      schema: "{\"dependentSchemas\":{\"bar\":{\"properties\":{\"foo\":{\"type\":\"integer\"},\"bar\":{\"type\":\"integer\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid", data: "{\"foo\":1,\"bar\":2}", valid: true, },
        { desc: "no dependency", data: "{\"foo\":\"quux\"}", valid: true, },
        {
          desc: "wrong type",
          data: "{\"foo\":\"quux\",\"bar\":2}",
          valid: false,
        },
        {
          desc: "wrong type other",
          data: "{\"foo\":2,\"bar\":\"quux\"}",
          valid: false,
        },
        {
          desc: "wrong type both",
          data: "{\"foo\":\"quux\",\"bar\":\"quux\"}",
          valid: false,
        },
        { desc: "ignores arrays", data: "[\"bar\"]", valid: true, },
        { desc: "ignores strings", data: "\"foobar\"", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
      ],
    },
    {
      desc: "boolean subschemas",
      schema: "{\"dependentSchemas\":{\"foo\":true,\"bar\":false}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "object with property having schema true is valid",
          data: "{\"foo\":1}",
          valid: true,
        },
        {
          desc: "object with property having schema false is invalid",
          data: "{\"bar\":2}",
          valid: false,
        },
        {
          desc: "object with both properties is invalid",
          data: "{\"foo\":1,\"bar\":2}",
          valid: false,
        },
        { desc: "empty object is valid", data: "{}", valid: true, },
      ],
    },
    {
      desc: "dependents with escaped characters",
      schema: "{\"dependentSchemas\":{\"foo\\tbar\":{\"minProperties\":4},\"foo'bar\":{\"required\":[\"foo\\\"bar\"]}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "quoted tab",
          data: "{\"foo\\tbar\":1,\"a\":2,\"b\":3,\"c\":4}",
          valid: true,
        },
        {
          desc: "quoted quote",
          data: "{\"foo'bar\":{\"foo\\\"bar\":1}}",
          valid: false,
        },
        {
          desc: "quoted tab invalid under dependent schema",
          data: "{\"foo\\tbar\":1,\"a\":2}",
          valid: false,
        },
        {
          desc: "quoted quote invalid under dependent schema",
          data: "{\"foo'bar\":1}",
          valid: false,
        },
      ],
    },
    {
      desc: "dependent subschema incompatible with root",
      schema: "{\"properties\":{\"foo\":{}},\"dependentSchemas\":{\"foo\":{\"properties\":{\"bar\":{}},\"additionalProperties\":false}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "matches root", data: "{\"foo\":1}", valid: false, },
        { desc: "matches dependency", data: "{\"bar\":1}", valid: true, },
        { desc: "matches both", data: "{\"foo\":1,\"bar\":2}", valid: false, },
        { desc: "no dependency", data: "{\"baz\":1}", valid: true, },
      ],
    },
  ])
}

///|
test "suite/items" {
  run_suite_file("items.json", [
    {
      desc: "a schema given for items",
      schema: "{\"items\":{\"type\":\"integer\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid items", data: "[1,2,3]", valid: true, },
        { desc: "wrong type of items", data: "[1,\"x\"]", valid: false, },
        { desc: "ignores non-arrays", data: "{\"foo\":\"bar\"}", valid: true, },
        {
          desc: "JavaScript pseudo-array is valid",
          data: "{\"0\":\"invalid\",\"length\":1}",
          valid: true,
        },
      ],
    },
    {
      desc: "a schema given for prefixItems",
      schema: "{\"prefixItems\":[{\"type\":\"integer\"},{\"type\":\"string\"}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "correct types", data: "[1,\"foo\"]", valid: true, },
        { desc: "wrong types", data: "[\"foo\",1]", valid: false, },
        { desc: "incomplete array of items", data: "[1]", valid: true, },
        {
          desc: "array with additional items",
          data: "[1,\"foo\",true]",
          valid: true,
        },
        { desc: "empty array", data: "[]", valid: true, },
        {
          desc: "JavaScript pseudo-array is valid",
          data: "{\"0\":\"invalid\",\"1\":\"valid\",\"length\":2}",
          valid: true,
        },
      ],
    },
    {
      desc: "items with boolean schema (true)",
      schema: "{\"items\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "any array is valid", data: "[1,\"foo\",true]", valid: true, },
        { desc: "empty array is valid", data: "[]", valid: true, },
      ],
    },
    {
      desc: "items with boolean schema (false)",
      schema: "{\"items\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "any non-empty array is invalid",
          data: "[1,\"foo\",true]",
          valid: false,
        },
        { desc: "empty array is valid", data: "[]", valid: true, },
      ],
    },
    {
      desc: "prefixItems with boolean schemas",
      schema: "{\"prefixItems\":[true,false]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "array with one item is valid", data: "[1]", valid: true, },
        {
          desc: "array with two items is invalid",
          data: "[1,\"foo\"]",
          valid: false,
        },
        { desc: "empty array is valid", data: "[]", valid: true, },
      ],
    },
    {
      desc: "items and subitems",
      schema: "{\"$defs\":{\"item\":{\"type\":\"array\",\"items\":false,\"prefixItems\":[{\"$ref\":\"#/$defs/sub-item\"},{\"$ref\":\"#/$defs/sub-item\"}]},\"sub-item\":{\"type\":\"object\",\"required\":[\"foo\"]}},\"type\":\"array\",\"items\":false,\"prefixItems\":[{\"$ref\":\"#/$defs/item\"},{\"$ref\":\"#/$defs/item\"},{\"$ref\":\"#/$defs/item\"}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid items",
          data: "[[{\"foo\":null},{\"foo\":null}],[{\"foo\":null},{\"foo\":null}],[{\"foo\":null},{\"foo\":null}]]",
          valid: true,
        },
        {
          desc: "too many items",
          data: "[[{\"foo\":null},{\"foo\":null}],[{\"foo\":null},{\"foo\":null}],[{\"foo\":null},{\"foo\":null}],[{\"foo\":null},{\"foo\":null}]]",
          valid: false,
        },
        {
          desc: "too many sub-items",
          data: "[[{\"foo\":null},{\"foo\":null},{\"foo\":null}],[{\"foo\":null},{\"foo\":null}],[{\"foo\":null},{\"foo\":null}]]",
          valid: false,
        },
        {
          desc: "wrong item",
          data: "[{\"foo\":null},[{\"foo\":null},{\"foo\":null}],[{\"foo\":null},{\"foo\":null}]]",
          valid: false,
        },
        {
          desc: "wrong sub-item",
          data: "[[{},{\"foo\":null}],[{\"foo\":null},{\"foo\":null}],[{\"foo\":null},{\"foo\":null}]]",
          valid: false,
        },
        {
          desc: "fewer items is valid",
          data: "[[{\"foo\":null}],[{\"foo\":null}]]",
          valid: true,
        },
      ],
    },
    {
      desc: "nested items",
      schema: "{\"type\":\"array\",\"items\":{\"type\":\"array\",\"items\":{\"type\":\"array\",\"items\":{\"type\":\"array\",\"items\":{\"type\":\"number\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid nested array",
          data: "[[[[1]],[[2],[3]]],[[[4],[5],[6]]]]",
          valid: true,
        },
        {
          desc: "nested array with invalid type",
          data: "[[[[\"1\"]],[[2],[3]]],[[[4],[5],[6]]]]",
          valid: false,
        },
        {
          desc: "not deep enough",
          data: "[[[1],[2],[3]],[[4],[5],[6]]]",
          valid: false,
        },
      ],
    },
    {
      desc: "items with null instance elements",
      schema: "{\"items\":{\"type\":\"null\"}}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "allows null elements", data: "[null]", valid: true, }],
    },
    {
      desc: "prefixItems with null instance elements",
      schema: "{\"prefixItems\":[{\"type\":\"null\"}]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "allows null elements", data: "[null]", valid: true, }],
    },
    {
      desc: "prefixItems with no additional items permitted",
      schema: "{\"prefixItems\":[{},{},{}],\"items\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty array", data: "[]", valid: true, },
        { desc: "fewer number of items present (1)", data: "[1]", valid: true, },
        {
          desc: "fewer number of items present (2)",
          data: "[1,2]",
          valid: true,
        },
        { desc: "equal number of items present", data: "[1,2,3]", valid: true, },
        {
          desc: "additional items are not permitted",
          data: "[1,2,3,4]",
          valid: false,
        },
      ],
    },
    {
      desc: "additional items are allowed by default",
      schema: "{\"prefixItems\":[{\"type\":\"integer\"}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "only the first item is validated",
          data: "[1,\"foo\",false]",
          valid: true,
        },
      ],
    },
    {
      desc: "items does not look in applicators, valid case",
      schema: "{\"allOf\":[{\"prefixItems\":[{\"minimum\":3}]}],\"items\":{\"minimum\":5}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "prefixItems in allOf does not constrain items, invalid case",
          data: "[3,5]",
          valid: false,
        },
        {
          desc: "prefixItems in allOf does not constrain items, valid case",
          data: "[5,5]",
          valid: true,
        },
      ],
    },
    {
      desc: "prefixItems validation adjusts the starting index for items",
      schema: "{\"prefixItems\":[{\"type\":\"string\"}],\"items\":{\"type\":\"integer\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid items", data: "[\"x\",2,3]", valid: true, },
        {
          desc: "wrong type of second item",
          data: "[\"x\",\"y\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "prefixItems with heterogeneous array",
      schema: "{\"prefixItems\":[{}],\"items\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "heterogeneous invalid instance",
          data: "[\"foo\",\"bar\",37]",
          valid: false,
        },
        { desc: "valid instance", data: "[null]", valid: true, },
      ],
    },
  ])
}

///|
test "suite/contains" {
  run_suite_file("contains.json", [
    {
      desc: "contains keyword validation",
      schema: "{\"contains\":{\"minimum\":5}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "array with item matching schema (5) is valid",
          data: "[3,4,5]",
          valid: true,
        },
        {
          desc: "array with item matching schema (6) is valid",
          data: "[3,4,6]",
          valid: true,
        },
        {
          desc: "array with two items matching schema (5, 6) is valid",
          data: "[3,4,5,6]",
          valid: true,
        },
        {
          desc: "array without items matching schema is invalid",
          data: "[2,3,4]",
          valid: false,
        },
        { desc: "empty array is invalid", data: "[]", valid: false, },
        { desc: "not array is valid", data: "{}", valid: true, },
        { desc: "not array or object is valid", data: "42", valid: true, },
      ],
    },
    {
      desc: "contains keyword with const keyword",
      schema: "{\"contains\":{\"const\":5}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "array with item 5 is valid", data: "[3,4,5]", valid: true, },
        {
          desc: "array with two items 5 is valid",
          data: "[3,4,5,5]",
          valid: true,
        },
        {
          desc: "array without item 5 is invalid",
          data: "[1,2,3,4]",
          valid: false,
        },
      ],
    },
    {
      desc: "contains keyword with boolean schema true",
      schema: "{\"contains\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "any non-empty array is valid",
          data: "[\"foo\"]",
          valid: true,
        },
        { desc: "empty array is invalid", data: "[]", valid: false, },
      ],
    },
    {
      desc: "contains keyword with boolean schema false",
      schema: "{\"contains\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "any non-empty array is invalid",
          data: "[\"foo\"]",
          valid: false,
        },
        { desc: "empty array is invalid", data: "[]", valid: false, },
        {
          desc: "non-arrays are valid - string",
          data: "\"contains does not apply to strings\"",
          valid: true,
        },
        { desc: "non-arrays are valid - object", data: "{}", valid: true, },
        { desc: "non-arrays are valid - number", data: "42", valid: true, },
        { desc: "non-arrays are valid - boolean", data: "false", valid: true, },
        { desc: "non-arrays are valid - null", data: "null", valid: true, },
      ],
    },
    {
      desc: "items + contains",
      schema: "{\"items\":{\"multipleOf\":2},\"contains\":{\"multipleOf\":3}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "matches items, does not match contains",
          data: "[2,4,8]",
          valid: false,
        },
        {
          desc: "does not match items, matches contains",
          data: "[3,6,9]",
          valid: false,
        },
        {
          desc: "matches both items and contains",
          data: "[6,12]",
          valid: true,
        },
        {
          desc: "matches neither items nor contains",
          data: "[1,5]",
          valid: false,
        },
      ],
    },
    {
      desc: "contains with false if subschema",
      schema: "{\"contains\":{\"if\":false,\"else\":true}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "any non-empty array is valid",
          data: "[\"foo\"]",
          valid: true,
        },
        { desc: "empty array is invalid", data: "[]", valid: false, },
      ],
    },
    {
      desc: "contains with null instance elements",
      schema: "{\"contains\":{\"type\":\"null\"}}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "allows null items", data: "[null]", valid: true, }],
    },
    {
      desc: "minContains without contains is ignored",
      schema: "{\"minContains\":1}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "one item valid against lone minContains",
          data: "[1]",
          valid: true,
        },
        {
          desc: "zero items still valid against lone minContains",
          data: "[]",
          valid: true,
        },
      ],
    },
    {
      desc: "minContains=1 with contains",
      schema: "{\"contains\":{\"const\":1},\"minContains\":1}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty data", data: "[]", valid: false, },
        { desc: "no elements match", data: "[2]", valid: false, },
        {
          desc: "single element matches, valid minContains",
          data: "[1]",
          valid: true,
        },
        {
          desc: "some elements match, valid minContains",
          data: "[1,2]",
          valid: true,
        },
        {
          desc: "all elements match, valid minContains",
          data: "[1,1]",
          valid: true,
        },
      ],
    },
    {
      desc: "minContains=2 with contains",
      schema: "{\"contains\":{\"const\":1},\"minContains\":2}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty data", data: "[]", valid: false, },
        {
          desc: "all elements match, invalid minContains",
          data: "[1]",
          valid: false,
        },
        {
          desc: "some elements match, invalid minContains",
          data: "[1,2]",
          valid: false,
        },
        {
          desc: "all elements match, valid minContains (exactly as needed)",
          data: "[1,1]",
          valid: true,
        },
        {
          desc: "all elements match, valid minContains (more than needed)",
          data: "[1,1,1]",
          valid: true,
        },
        {
          desc: "some elements match, valid minContains",
          data: "[1,2,1]",
          valid: true,
        },
      ],
    },
    {
      desc: "minContains=2 with contains with a decimal value",
      schema: "{\"contains\":{\"const\":1},\"minContains\":2.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "one element matches, invalid minContains",
          data: "[1]",
          valid: false,
        },
        {
          desc: "both elements match, valid minContains",
          data: "[1,1]",
          valid: true,
        },
      ],
    },
    {
      desc: "maxContains = minContains",
      schema: "{\"contains\":{\"const\":1},\"maxContains\":2,\"minContains\":2}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty data", data: "[]", valid: false, },
        {
          desc: "all elements match, invalid minContains",
          data: "[1]",
          valid: false,
        },
        {
          desc: "all elements match, invalid maxContains",
          data: "[1,1,1]",
          valid: false,
        },
        {
          desc: "all elements match, valid maxContains and minContains",
          data: "[1,1]",
          valid: true,
        },
      ],
    },
    {
      desc: "maxContains < minContains",
      schema: "{\"contains\":{\"const\":1},\"maxContains\":1,\"minContains\":3}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty data", data: "[]", valid: false, },
        { desc: "invalid minContains", data: "[1]", valid: false, },
        { desc: "invalid maxContains", data: "[1,1,1]", valid: false, },
        {
          desc: "invalid maxContains and minContains",
          data: "[1,1]",
          valid: false,
        },
      ],
    },
    {
      desc: "minContains = 0",
      schema: "{\"contains\":{\"const\":1},\"minContains\":0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty data", data: "[]", valid: true, },
        {
          desc: "minContains = 0 makes contains always pass",
          data: "[2]",
          valid: true,
        },
      ],
    },
    {
      desc: "minContains = 0 with maxContains",
      schema: "{\"contains\":{\"const\":1},\"minContains\":0,\"maxContains\":1}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty data", data: "[]", valid: true, },
        { desc: "not more than maxContains", data: "[1]", valid: true, },
        { desc: "too many", data: "[1,1]", valid: false, },
      ],
    },
    {
      desc: "maxContains without contains is ignored",
      schema: "{\"maxContains\":1}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "one item valid against lone maxContains",
          data: "[1]",
          valid: true,
        },
        {
          desc: "two items still valid against lone maxContains",
          data: "[1,2]",
          valid: true,
        },
      ],
    },
    {
      desc: "maxContains with contains",
      schema: "{\"contains\":{\"const\":1},\"maxContains\":1}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty data", data: "[]", valid: false, },
        {
          desc: "all elements match, valid maxContains",
          data: "[1]",
          valid: true,
        },
        {
          desc: "all elements match, invalid maxContains",
          data: "[1,1]",
          valid: false,
        },
        {
          desc: "some elements match, valid maxContains",
          data: "[1,2]",
          valid: true,
        },
        {
          desc: "some elements match, invalid maxContains",
          data: "[1,2,1]",
          valid: false,
        },
      ],
    },
    {
      desc: "maxContains with contains, value with a decimal",
      schema: "{\"contains\":{\"const\":1},\"maxContains\":1.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "one element matches, valid maxContains",
          data: "[1]",
          valid: true,
        },
        {
          desc: "too many elements match, invalid maxContains",
          data: "[1,1]",
          valid: false,
        },
      ],
    },
    {
      desc: "minContains < maxContains",
      schema: "{\"contains\":{\"const\":1},\"minContains\":1,\"maxContains\":3}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "actual < minContains < maxContains",
          data: "[]",
          valid: false,
        },
        {
          desc: "minContains < actual < maxContains",
          data: "[1,1]",
          valid: true,
        },
        {
          desc: "minContains < maxContains < actual",
          data: "[1,1,1,1]",
          valid: false,
        },
      ],
    },
    {
      desc: "maxContains = 0 with minContains = 0",
      schema: "{\"contains\":{\"const\":1},\"minContains\":0,\"maxContains\":0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty array", data: "[]", valid: true, },
        { desc: "one matching item", data: "[1]", valid: false, },
      ],
    },
  ])
}

///|
test "suite/properties" {
  run_suite_file("properties.json", [
    {
      desc: "object properties validation",
      schema: "{\"properties\":{\"foo\":{\"type\":\"integer\"},\"bar\":{\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "both properties present and valid is valid",
          data: "{\"foo\":1,\"bar\":\"baz\"}",
          valid: true,
        },
        {
          desc: "one property invalid is invalid",
          data: "{\"foo\":1,\"bar\":{}}",
          valid: false,
        },
        {
          desc: "both properties invalid is invalid",
          data: "{\"foo\":[],\"bar\":{}}",
          valid: false,
        },
        {
          desc: "doesn't invalidate other properties",
          data: "{\"quux\":[]}",
          valid: true,
        },
        { desc: "ignores arrays", data: "[]", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
      ],
    },
    {
      desc: "properties, patternProperties, additionalProperties interaction",
      schema: "{\"properties\":{\"foo\":{\"type\":\"array\",\"maxItems\":3},\"bar\":{\"type\":\"array\"}},\"patternProperties\":{\"f.o\":{\"minItems\":2}},\"additionalProperties\":{\"type\":\"integer\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "property validates property",
          data: "{\"foo\":[1,2]}",
          valid: true,
        },
        {
          desc: "property invalidates property",
          data: "{\"foo\":[1,2,3,4]}",
          valid: false,
        },
        {
          desc: "patternProperty invalidates property",
          data: "{\"foo\":[]}",
          valid: false,
        },
        {
          desc: "patternProperty validates nonproperty",
          data: "{\"fxo\":[1,2]}",
          valid: true,
        },
        {
          desc: "patternProperty invalidates nonproperty",
          data: "{\"fxo\":[]}",
          valid: false,
        },
        {
          desc: "additionalProperty ignores property",
          data: "{\"bar\":[]}",
          valid: true,
        },
        {
          desc: "additionalProperty validates others",
          data: "{\"quux\":3}",
          valid: true,
        },
        {
          desc: "additionalProperty invalidates others",
          data: "{\"quux\":\"foo\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "properties with boolean schema",
      schema: "{\"properties\":{\"foo\":true,\"bar\":false}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "no property present is valid", data: "{}", valid: true, },
        {
          desc: "only 'true' property present is valid",
          data: "{\"foo\":1}",
          valid: true,
        },
        {
          desc: "only 'false' property present is invalid",
          data: "{\"bar\":2}",
          valid: false,
        },
        {
          desc: "both properties present is invalid",
          data: "{\"foo\":1,\"bar\":2}",
          valid: false,
        },
      ],
    },
    {
      desc: "properties with escaped characters",
      schema: "{\"properties\":{\"foo\\nbar\":{\"type\":\"number\"},\"foo\\\"bar\":{\"type\":\"number\"},\"foo\\\\bar\":{\"type\":\"number\"},\"foo\\rbar\":{\"type\":\"number\"},\"foo\\tbar\":{\"type\":\"number\"},\"foo\\fbar\":{\"type\":\"number\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "object with all numbers is valid",
          data: "{\"foo\\nbar\":1,\"foo\\\"bar\":1,\"foo\\\\bar\":1,\"foo\\rbar\":1,\"foo\\tbar\":1,\"foo\\fbar\":1}",
          valid: true,
        },
        {
          desc: "object with strings is invalid",
          data: "{\"foo\\nbar\":\"1\",\"foo\\\"bar\":\"1\",\"foo\\\\bar\":\"1\",\"foo\\rbar\":\"1\",\"foo\\tbar\":\"1\",\"foo\\fbar\":\"1\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "properties with null valued instance properties",
      schema: "{\"properties\":{\"foo\":{\"type\":\"null\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "allows null values", data: "{\"foo\":null}", valid: true, },
      ],
    },
    {
      desc: "properties whose names are Javascript object property names",
      schema: "{\"properties\":{\"__proto__\":{\"type\":\"number\"},\"toString\":{\"properties\":{\"length\":{\"type\":\"string\"}}},\"constructor\":{\"type\":\"number\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ignores arrays", data: "[]", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
        { desc: "none of the properties mentioned", data: "{}", valid: true, },
        {
          desc: "__proto__ not valid",
          data: "{\"__proto__\":\"foo\"}",
          valid: false,
        },
        {
          desc: "toString not valid",
          data: "{\"toString\":{\"length\":37}}",
          valid: false,
        },
        {
          desc: "constructor not valid",
          data: "{\"constructor\":{\"length\":37}}",
          valid: false,
        },
        {
          desc: "all present and valid",
          data: "{\"__proto__\":12,\"toString\":{\"length\":\"foo\"},\"constructor\":37}",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/patternProperties" {
  run_suite_file("patternProperties.json", [
    {
      desc: "patternProperties validates properties matching a regex",
      schema: "{\"patternProperties\":{\"f.*o\":{\"type\":\"integer\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a single valid match is valid",
          data: "{\"foo\":1}",
          valid: true,
        },
        {
          desc: "multiple valid matches is valid",
          data: "{\"foo\":1,\"foooooo\":2}",
          valid: true,
        },
        {
          desc: "a single invalid match is invalid",
          data: "{\"foo\":\"bar\",\"fooooo\":2}",
          valid: false,
        },
        {
          desc: "multiple invalid matches is invalid",
          data: "{\"foo\":\"bar\",\"foooooo\":\"baz\"}",
          valid: false,
        },
        { desc: "ignores arrays", data: "[\"foo\"]", valid: true, },
        { desc: "ignores strings", data: "\"foo\"", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
      ],
    },
    {
      desc: "multiple simultaneous patternProperties are validated",
      schema: "{\"patternProperties\":{\"a*\":{\"type\":\"integer\"},\"aaa*\":{\"maximum\":20}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a single valid match is valid",
          data: "{\"a\":21}",
          valid: true,
        },
        {
          desc: "a simultaneous match is valid",
          data: "{\"aaaa\":18}",
          valid: true,
        },
        {
          desc: "multiple matches is valid",
          data: "{\"a\":21,\"aaaa\":18}",
          valid: true,
        },
        {
          desc: "an invalid due to one is invalid",
          data: "{\"a\":\"bar\"}",
          valid: false,
        },
        {
          desc: "an invalid due to the other is invalid",
          data: "{\"aaaa\":31}",
          valid: false,
        },
        {
          desc: "an invalid due to both is invalid",
          data: "{\"aaa\":\"foo\",\"aaaa\":31}",
          valid: false,
        },
      ],
    },
    {
      desc: "regexes are not anchored by default and are case sensitive",
      schema: "{\"patternProperties\":{\"[0-9]{2,}\":{\"type\":\"boolean\"},\"X_\":{\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "non recognized members are ignored",
          data: "{\"answer 1\":\"42\"}",
          valid: true,
        },
        {
          desc: "recognized members are accounted for",
          data: "{\"a31b\":null}",
          valid: false,
        },
        {
          desc: "regexes are case sensitive",
          data: "{\"a_x_3\":3}",
          valid: true,
        },
        {
          desc: "regexes are case sensitive, 2",
          data: "{\"a_X_3\":3}",
          valid: false,
        },
      ],
    },
    {
      desc: "patternProperties with boolean schemas",
      schema: "{\"patternProperties\":{\"f.*\":true,\"b.*\":false}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "object with property matching schema true is valid",
          data: "{\"foo\":1}",
          valid: true,
        },
        {
          desc: "object with property matching schema false is invalid",
          data: "{\"bar\":2}",
          valid: false,
        },
        {
          desc: "object with both properties is invalid",
          data: "{\"foo\":1,\"bar\":2}",
          valid: false,
        },
        {
          desc: "object with a property matching both true and false is invalid",
          data: "{\"foobar\":1}",
          valid: false,
        },
        { desc: "empty object is valid", data: "{}", valid: true, },
      ],
    },
    {
      desc: "patternProperties with null valued instance properties",
      schema: "{\"patternProperties\":{\"^.*bar$\":{\"type\":\"null\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "allows null values", data: "{\"foobar\":null}", valid: true, },
      ],
    },
    {
      desc: "patternProperties with Unicode property escape",
      schema: "{\"type\":\"object\",\"patternProperties\":{\"^\\\\p{Letter}+$\":{\"type\":\"number\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "Unicode letter property name matches",
          data: "{\"\u{3C0}\":1}",
          valid: true,
        },
        {
          desc: "Unicode letter property name matches but value type is incorrect",
          data: "{\"\u{3C0}\":\"1\"}",
          valid: false,
        },
        {
          desc: "Non-letter property name does not match pattern",
          data: "{\"123\":1}",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/additionalProperties" {
  run_suite_file("additionalProperties.json", [
    {
      desc: "additionalProperties being false does not allow other properties",
      schema: "{\"properties\":{\"foo\":{},\"bar\":{}},\"patternProperties\":{\"^v\":{}},\"additionalProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "no additional properties is valid",
          data: "{\"foo\":1}",
          valid: true,
        },
        {
          desc: "an additional property is invalid",
          data: "{\"foo\":1,\"bar\":2,\"quux\":\"boom\"}",
          valid: false,
        },
        { desc: "ignores arrays", data: "[1,2,3]", valid: true, },
        { desc: "ignores strings", data: "\"foobarbaz\"", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
        {
          desc: "patternProperties are not additional properties",
          data: "{\"foo\":1,\"vroom\":2}",
          valid: true,
        },
      ],
    },
    {
      desc: "non-ASCII pattern with additionalProperties",
      schema: "{\"patternProperties\":{\"^\u{E1}\":{}},\"additionalProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "matching the pattern is valid",
          data: "{\"\u{E1}rm\u{E1}nyos\":2}",
          valid: true,
        },
        {
          desc: "not matching the pattern is invalid",
          data: "{\"\u{E9}lm\u{E9}ny\":2}",
          valid: false,
        },
      ],
    },
    {
      desc: "additionalProperties with schema",
      schema: "{\"properties\":{\"foo\":{},\"bar\":{}},\"additionalProperties\":{\"type\":\"boolean\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "no additional properties is valid",
          data: "{\"foo\":1}",
          valid: true,
        },
        {
          desc: "an additional valid property is valid",
          data: "{\"foo\":1,\"bar\":2,\"quux\":true}",
          valid: true,
        },
        {
          desc: "an additional invalid property is invalid",
          data: "{\"foo\":1,\"bar\":2,\"quux\":12}",
          valid: false,
        },
      ],
    },
    {
      desc: "additionalProperties can exist by itself",
      schema: "{\"additionalProperties\":{\"type\":\"boolean\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "an additional valid property is valid",
          data: "{\"foo\":true}",
          valid: true,
        },
        {
          desc: "an additional invalid property is invalid",
          data: "{\"foo\":1}",
          valid: false,
        },
      ],
    },
    {
      desc: "additionalProperties are allowed by default",
      schema: "{\"properties\":{\"foo\":{},\"bar\":{}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "additional properties are allowed",
          data: "{\"foo\":1,\"bar\":2,\"quux\":true}",
          valid: true,
        },
      ],
    },
    {
      desc: "additionalProperties does not look in applicators",
      schema: "{\"allOf\":[{\"properties\":{\"foo\":{}}}],\"additionalProperties\":{\"type\":\"boolean\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "properties defined in allOf are not examined",
          data: "{\"foo\":1,\"bar\":true}",
          valid: false,
        },
      ],
    },
    {
      desc: "additionalProperties with null valued instance properties",
      schema: "{\"additionalProperties\":{\"type\":\"null\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "allows null values", data: "{\"foo\":null}", valid: true, },
      ],
    },
    {
      desc: "additionalProperties with propertyNames",
      schema: "{\"propertyNames\":{\"maxLength\":5},\"additionalProperties\":{\"type\":\"number\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "Valid against both keywords",
          data: "{\"apple\":4}",
          valid: true,
        },
        {
          desc: "Valid against propertyNames, but not additionalProperties",
          data: "{\"fig\":2,\"pear\":\"available\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "dependentSchemas with additionalProperties",
      schema: "{\"properties\":{\"foo2\":{}},\"dependentSchemas\":{\"foo\":{},\"foo2\":{\"properties\":{\"bar\":{}}}},\"additionalProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "additionalProperties doesn't consider dependentSchemas",
          data: "{\"foo\":\"\"}",
          valid: false,
        },
        {
          desc: "additionalProperties can't see bar",
          data: "{\"bar\":\"\"}",
          valid: false,
        },
        {
          desc: "additionalProperties can't see bar even when foo2 is present",
          data: "{\"foo2\":\"\",\"bar\":\"\"}",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/propertyNames" {
  run_suite_file("propertyNames.json", [
    {
      desc: "propertyNames validation",
      schema: "{\"propertyNames\":{\"maxLength\":3}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "all property names valid",
          data: "{\"f\":{},\"foo\":{}}",
          valid: true,
        },
        {
          desc: "some property names invalid",
          data: "{\"foo\":{},\"foobar\":{}}",
          valid: false,
        },
        { desc: "object without properties is valid", data: "{}", valid: true, },
        { desc: "ignores arrays", data: "[1,2,3,4]", valid: true, },
        { desc: "ignores strings", data: "\"foobar\"", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
        { desc: "ignores null", data: "null", valid: true, },
        { desc: "ignores booleans", data: "true", valid: true, },
      ],
    },
    {
      desc: "propertyNames validation with pattern",
      schema: "{\"propertyNames\":{\"pattern\":\"^a+$\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "matching property names valid",
          data: "{\"a\":{},\"aa\":{},\"aaa\":{}}",
          valid: true,
        },
        {
          desc: "non-matching property name is invalid",
          data: "{\"aaA\":{}}",
          valid: false,
        },
        { desc: "object without properties is valid", data: "{}", valid: true, },
      ],
    },
    {
      desc: "propertyNames with boolean schema true",
      schema: "{\"propertyNames\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "object with any properties is valid",
          data: "{\"foo\":1}",
          valid: true,
        },
        { desc: "empty object is valid", data: "{}", valid: true, },
      ],
    },
    {
      desc: "propertyNames with boolean schema false",
      schema: "{\"propertyNames\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "object with any properties is invalid",
          data: "{\"foo\":1}",
          valid: false,
        },
        { desc: "empty object is valid", data: "{}", valid: true, },
      ],
    },
    {
      desc: "propertyNames with const",
      schema: "{\"propertyNames\":{\"const\":\"foo\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "object with property foo is valid",
          data: "{\"foo\":1}",
          valid: true,
        },
        {
          desc: "object with any other property is invalid",
          data: "{\"bar\":1}",
          valid: false,
        },
        { desc: "empty object is valid", data: "{}", valid: true, },
      ],
    },
    {
      desc: "propertyNames with enum",
      schema: "{\"propertyNames\":{\"enum\":[\"foo\",\"bar\"]}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "object with property foo is valid",
          data: "{\"foo\":1}",
          valid: true,
        },
        {
          desc: "object with property foo and bar is valid",
          data: "{\"foo\":1,\"bar\":1}",
          valid: true,
        },
        {
          desc: "object with any other property is invalid",
          data: "{\"baz\":1}",
          valid: false,
        },
        { desc: "empty object is valid", data: "{}", valid: true, },
      ],
    },
  ])
}
