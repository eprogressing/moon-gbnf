// Copyright 2026 eprogressing (MoonBit test harness glue, Apache-2.0)
// Embedded JSON Schema Test Suite cases:
// Copyright (c) 2012 Julian Berman (MIT License; see
// licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt and THIRD_PARTY_LICENSES.md)
//
// Auto-generated from json-schema-org/JSON-Schema-Test-Suite (Draft 2020-12).
// Category: Required Draft 2020-12 Validation tests

///|
test "suite/type" {
  run_suite_file("type.json", [
    {
      desc: "integer type matches integers",
      schema: "{\"type\":\"integer\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "an integer is an integer", data: "1", valid: true, },
        { desc: "a float is not an integer", data: "1.1", valid: false, },
        { desc: "a string is not an integer", data: "\"foo\"", valid: false, },
        {
          desc: "a string is still not an integer, even if it looks like one",
          data: "\"1\"",
          valid: false,
        },
        { desc: "an object is not an integer", data: "{}", valid: false, },
        { desc: "an array is not an integer", data: "[]", valid: false, },
        { desc: "a boolean is not an integer", data: "true", valid: false, },
        { desc: "null is not an integer", data: "null", valid: false, },
      ],
    },
    {
      desc: "integer type matches integers (6)",
      schema: "{\"type\":\"integer\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a float with zero fractional part is an integer",
          data: "1.0",
          valid: true,
        },
      ],
    },
    {
      desc: "number type matches numbers",
      schema: "{\"type\":\"number\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "an integer is a number", data: "1", valid: true, },
        {
          desc: "a float with zero fractional part is a number",
          data: "1.0",
          valid: true,
        },
        { desc: "a float is a number", data: "1.1", valid: true, },
        { desc: "a string is not a number", data: "\"foo\"", valid: false, },
        {
          desc: "a string is still not a number, even if it looks like one",
          data: "\"1\"",
          valid: false,
        },
        { desc: "an object is not a number", data: "{}", valid: false, },
        { desc: "an array is not a number", data: "[]", valid: false, },
        { desc: "a boolean is not a number", data: "true", valid: false, },
        { desc: "null is not a number", data: "null", valid: false, },
      ],
    },
    {
      desc: "string type matches strings",
      schema: "{\"type\":\"string\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "1 is not a string", data: "1", valid: false, },
        { desc: "a float is not a string", data: "1.1", valid: false, },
        { desc: "a string is a string", data: "\"foo\"", valid: true, },
        {
          desc: "a string is still a string, even if it looks like a number",
          data: "\"1\"",
          valid: true,
        },
        {
          desc: "an empty string is still a string",
          data: "\"\"",
          valid: true,
        },
        { desc: "an object is not a string", data: "{}", valid: false, },
        { desc: "an array is not a string", data: "[]", valid: false, },
        { desc: "a boolean is not a string", data: "true", valid: false, },
        { desc: "null is not a string", data: "null", valid: false, },
      ],
    },
    {
      desc: "object type matches objects",
      schema: "{\"type\":\"object\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "an integer is not an object", data: "1", valid: false, },
        { desc: "a float is not an object", data: "1.1", valid: false, },
        { desc: "a string is not an object", data: "\"foo\"", valid: false, },
        { desc: "an object is an object", data: "{}", valid: true, },
        { desc: "an array is not an object", data: "[]", valid: false, },
        { desc: "a boolean is not an object", data: "true", valid: false, },
        { desc: "null is not an object", data: "null", valid: false, },
      ],
    },
    {
      desc: "array type matches arrays",
      schema: "{\"type\":\"array\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "an integer is not an array", data: "1", valid: false, },
        { desc: "a float is not an array", data: "1.1", valid: false, },
        { desc: "a string is not an array", data: "\"foo\"", valid: false, },
        { desc: "an object is not an array", data: "{}", valid: false, },
        { desc: "an array is an array", data: "[]", valid: true, },
        { desc: "a boolean is not an array", data: "true", valid: false, },
        { desc: "null is not an array", data: "null", valid: false, },
      ],
    },
    {
      desc: "boolean type matches booleans",
      schema: "{\"type\":\"boolean\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "an integer is not a boolean", data: "1", valid: false, },
        { desc: "zero is not a boolean", data: "0", valid: false, },
        { desc: "a float is not a boolean", data: "1.1", valid: false, },
        { desc: "a string is not a boolean", data: "\"foo\"", valid: false, },
        {
          desc: "an empty string is not a boolean",
          data: "\"\"",
          valid: false,
        },
        { desc: "an object is not a boolean", data: "{}", valid: false, },
        { desc: "an array is not a boolean", data: "[]", valid: false, },
        { desc: "true is a boolean", data: "true", valid: true, },
        { desc: "false is a boolean", data: "false", valid: true, },
        { desc: "null is not a boolean", data: "null", valid: false, },
      ],
    },
    {
      desc: "null type matches only the null object",
      schema: "{\"type\":\"null\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "an integer is not null", data: "1", valid: false, },
        { desc: "a float is not null", data: "1.1", valid: false, },
        { desc: "zero is not null", data: "0", valid: false, },
        { desc: "a string is not null", data: "\"foo\"", valid: false, },
        { desc: "an empty string is not null", data: "\"\"", valid: false, },
        { desc: "an object is not null", data: "{}", valid: false, },
        { desc: "an array is not null", data: "[]", valid: false, },
        { desc: "true is not null", data: "true", valid: false, },
        { desc: "false is not null", data: "false", valid: false, },
        { desc: "null is null", data: "null", valid: true, },
      ],
    },
    {
      desc: "type as array with one item",
      schema: "{\"type\":[\"string\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "string is valid", data: "\"foo\"", valid: true, },
        { desc: "number is invalid", data: "123", valid: false, },
      ],
    },
    {
      desc: "multiple types can be specified in an array",
      schema: "{\"type\":[\"integer\",\"string\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "an integer is valid", data: "1", valid: true, },
        { desc: "a string is valid", data: "\"foo\"", valid: true, },
        { desc: "a float is invalid", data: "1.1", valid: false, },
        { desc: "an object is invalid", data: "{}", valid: false, },
        { desc: "an array is invalid", data: "[]", valid: false, },
        { desc: "a boolean is invalid", data: "true", valid: false, },
        { desc: "null is invalid", data: "null", valid: false, },
      ],
    },
    {
      desc: "type: array or object",
      schema: "{\"type\":[\"array\",\"object\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "array is valid", data: "[1,2,3]", valid: true, },
        { desc: "object is valid", data: "{\"foo\":123}", valid: true, },
        { desc: "number is invalid", data: "123", valid: false, },
        { desc: "string is invalid", data: "\"foo\"", valid: false, },
        { desc: "null is invalid", data: "null", valid: false, },
      ],
    },
    {
      desc: "type: array, object or null",
      schema: "{\"type\":[\"array\",\"object\",\"null\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "array is valid", data: "[1,2,3]", valid: true, },
        { desc: "object is valid", data: "{\"foo\":123}", valid: true, },
        { desc: "null is valid", data: "null", valid: true, },
        { desc: "number is invalid", data: "123", valid: false, },
        { desc: "string is invalid", data: "\"foo\"", valid: false, },
      ],
    },
  ])
}

///|
test "suite/enum" {
  run_suite_file("enum.json", [
    {
      desc: "simple enum validation",
      schema: "{\"enum\":[1,2,3]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "one of the enum is valid", data: "1", valid: true, },
        { desc: "something else is invalid", data: "4", valid: false, },
      ],
    },
    {
      desc: "heterogeneous enum validation",
      schema: "{\"enum\":[6,\"foo\",[],true,{\"foo\":12}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "one of the enum is valid", data: "[]", valid: true, },
        { desc: "something else is invalid", data: "null", valid: false, },
        {
          desc: "objects are deep compared",
          data: "{\"foo\":false}",
          valid: false,
        },
        { desc: "valid object matches", data: "{\"foo\":12}", valid: true, },
        {
          desc: "extra properties in object is invalid",
          data: "{\"foo\":12,\"boo\":42}",
          valid: false,
        },
      ],
    },
    {
      desc: "heterogeneous enum-with-null validation",
      schema: "{\"enum\":[6,null]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "null is valid", data: "null", valid: true, },
        { desc: "number is valid", data: "6", valid: true, },
        { desc: "something else is invalid", data: "\"test\"", valid: false, },
      ],
    },
    {
      desc: "enums in properties",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"enum\":[\"foo\"]},\"bar\":{\"enum\":[\"bar\"]}},\"required\":[\"bar\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "both properties are valid",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "wrong foo value",
          data: "{\"foo\":\"foot\",\"bar\":\"bar\"}",
          valid: false,
        },
        {
          desc: "wrong bar value",
          data: "{\"foo\":\"foo\",\"bar\":\"bart\"}",
          valid: false,
        },
        {
          desc: "missing optional property is valid",
          data: "{\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "missing required property is invalid",
          data: "{\"foo\":\"foo\"}",
          valid: false,
        },
        { desc: "missing all properties is invalid", data: "{}", valid: false, },
      ],
    },
    {
      desc: "enum with escaped characters",
      schema: "{\"enum\":[\"foo\\nbar\",\"foo\\rbar\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "member 1 is valid", data: "\"foo\\nbar\"", valid: true, },
        { desc: "member 2 is valid", data: "\"foo\\rbar\"", valid: true, },
        { desc: "another string is invalid", data: "\"abc\"", valid: false, },
      ],
    },
    {
      desc: "enum with false does not match 0",
      schema: "{\"enum\":[false]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "false is valid", data: "false", valid: true, },
        { desc: "integer zero is invalid", data: "0", valid: false, },
        { desc: "float zero is invalid", data: "0.0", valid: false, },
      ],
    },
    {
      desc: "enum with [false] does not match [0]",
      schema: "{\"enum\":[[false]]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "[false] is valid", data: "[false]", valid: true, },
        { desc: "[0] is invalid", data: "[0]", valid: false, },
        { desc: "[0.0] is invalid", data: "[0.0]", valid: false, },
      ],
    },
    {
      desc: "enum with true does not match 1",
      schema: "{\"enum\":[true]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "true is valid", data: "true", valid: true, },
        { desc: "integer one is invalid", data: "1", valid: false, },
        { desc: "float one is invalid", data: "1.0", valid: false, },
      ],
    },
    {
      desc: "enum with [true] does not match [1]",
      schema: "{\"enum\":[[true]]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "[true] is valid", data: "[true]", valid: true, },
        { desc: "[1] is invalid", data: "[1]", valid: false, },
        { desc: "[1.0] is invalid", data: "[1.0]", valid: false, },
      ],
    },
    {
      desc: "enum with 0 does not match false",
      schema: "{\"enum\":[0]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "false is invalid", data: "false", valid: false, },
        { desc: "integer zero is valid", data: "0", valid: true, },
        { desc: "float zero is valid", data: "0.0", valid: true, },
      ],
    },
    {
      desc: "enum with [0] does not match [false]",
      schema: "{\"enum\":[[0]]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "[false] is invalid", data: "[false]", valid: false, },
        { desc: "[0] is valid", data: "[0]", valid: true, },
        { desc: "[0.0] is valid", data: "[0.0]", valid: true, },
      ],
    },
    {
      desc: "enum with 1 does not match true",
      schema: "{\"enum\":[1]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "true is invalid", data: "true", valid: false, },
        { desc: "integer one is valid", data: "1", valid: true, },
        { desc: "float one is valid", data: "1.0", valid: true, },
      ],
    },
    {
      desc: "enum with [1] does not match [true]",
      schema: "{\"enum\":[[1]]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "[true] is invalid", data: "[true]", valid: false, },
        { desc: "[1] is valid", data: "[1]", valid: true, },
        { desc: "[1.0] is valid", data: "[1.0]", valid: true, },
      ],
    },
    {
      desc: "nul characters in strings",
      schema: "{\"enum\":[\"hello\\u0000there\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "match string with nul",
          data: "\"hello\\u0000there\"",
          valid: true,
        },
        {
          desc: "do not match string lacking nul",
          data: "\"hellothere\"",
          valid: false,
        },
      ],
    },
    {
      desc: "empty enum",
      schema: "{\"enum\":[]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "string is invalid", data: "\"foo\"", valid: false, },
        { desc: "number is invalid", data: "42", valid: false, },
        { desc: "null is invalid", data: "null", valid: false, },
        { desc: "object is invalid", data: "{}", valid: false, },
        { desc: "array is invalid", data: "[]", valid: false, },
        { desc: "boolean is invalid", data: "false", valid: false, },
      ],
    },
    {
      desc: "characters with the same visual representation but different codepoint",
      schema: "{\"enum\":[\"\u{3BC}\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "character uses the same codepoint",
          data: "\"\u{3BC}\"",
          valid: true,
        },
        {
          desc: "character looks the same but uses a different codepoint",
          data: "\"\u{B5}\"",
          valid: false,
        },
      ],
    },
    {
      desc: "characters with the same visual representation, but different number of codepoints",
      schema: "{\"enum\":[\"\u{E4}\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "character uses the same codepoint",
          data: "\"\u{E4}\"",
          valid: true,
        },
        {
          desc: "character looks the same but uses combining marks",
          data: "\"a\u{308}\"",
          valid: false,
        },
      ],
    },
    {
      desc: "enum alongside type",
      schema: "{\"type\":\"integer\",\"enum\":[1,2]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a listed integer is valid", data: "1", valid: true, },
        { desc: "an unlisted integer is invalid", data: "3", valid: false, },
      ],
    },
  ])
}

///|
test "suite/const" {
  run_suite_file("const.json", [
    {
      desc: "const validation",
      schema: "{\"const\":2}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "same value is valid", data: "2", valid: true, },
        { desc: "another value is invalid", data: "5", valid: false, },
        { desc: "another type is invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "const with object",
      schema: "{\"const\":{\"foo\":\"bar\",\"baz\":\"bax\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "same object is valid",
          data: "{\"foo\":\"bar\",\"baz\":\"bax\"}",
          valid: true,
        },
        {
          desc: "same object with different property order is valid",
          data: "{\"baz\":\"bax\",\"foo\":\"bar\"}",
          valid: true,
        },
        {
          desc: "another object is invalid",
          data: "{\"foo\":\"bar\"}",
          valid: false,
        },
        { desc: "another type is invalid", data: "[1,2]", valid: false, },
      ],
    },
    {
      desc: "const with array",
      schema: "{\"const\":[{\"foo\":\"bar\"}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "same array is valid",
          data: "[{\"foo\":\"bar\"}]",
          valid: true,
        },
        { desc: "another array item is invalid", data: "[2]", valid: false, },
        {
          desc: "array with additional items is invalid",
          data: "[1,2,3]",
          valid: false,
        },
      ],
    },
    {
      desc: "const with null",
      schema: "{\"const\":null}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "null is valid", data: "null", valid: true, },
        { desc: "not null is invalid", data: "0", valid: false, },
      ],
    },
    {
      desc: "const with false does not match 0",
      schema: "{\"const\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "false is valid", data: "false", valid: true, },
        { desc: "integer zero is invalid", data: "0", valid: false, },
        { desc: "float zero is invalid", data: "0.0", valid: false, },
      ],
    },
    {
      desc: "const with true does not match 1",
      schema: "{\"const\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "true is valid", data: "true", valid: true, },
        { desc: "integer one is invalid", data: "1", valid: false, },
        { desc: "float one is invalid", data: "1.0", valid: false, },
      ],
    },
    {
      desc: "const with [false] does not match [0]",
      schema: "{\"const\":[false]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "[false] is valid", data: "[false]", valid: true, },
        { desc: "[0] is invalid", data: "[0]", valid: false, },
        { desc: "[0.0] is invalid", data: "[0.0]", valid: false, },
      ],
    },
    {
      desc: "const with [true] does not match [1]",
      schema: "{\"const\":[true]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "[true] is valid", data: "[true]", valid: true, },
        { desc: "[1] is invalid", data: "[1]", valid: false, },
        { desc: "[1.0] is invalid", data: "[1.0]", valid: false, },
      ],
    },
    {
      desc: "const with {\"a\": false} does not match {\"a\": 0}",
      schema: "{\"const\":{\"a\":false}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "{\"a\": false} is valid", data: "{\"a\":false}", valid: true, },
        { desc: "{\"a\": 0} is invalid", data: "{\"a\":0}", valid: false, },
        { desc: "{\"a\": 0.0} is invalid", data: "{\"a\":0.0}", valid: false, },
      ],
    },
    {
      desc: "const with {\"a\": true} does not match {\"a\": 1}",
      schema: "{\"const\":{\"a\":true}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "{\"a\": true} is valid", data: "{\"a\":true}", valid: true, },
        { desc: "{\"a\": 1} is invalid", data: "{\"a\":1}", valid: false, },
        { desc: "{\"a\": 1.0} is invalid", data: "{\"a\":1.0}", valid: false, },
      ],
    },
    {
      desc: "const with 0 does not match other zero-like types",
      schema: "{\"const\":0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "false is invalid", data: "false", valid: false, },
        { desc: "integer zero is valid", data: "0", valid: true, },
        { desc: "float zero is valid", data: "0.0", valid: true, },
        { desc: "empty object is invalid", data: "{}", valid: false, },
        { desc: "empty array is invalid", data: "[]", valid: false, },
        { desc: "empty string is invalid", data: "\"\"", valid: false, },
      ],
    },
    {
      desc: "const with 1 does not match true",
      schema: "{\"const\":1}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "true is invalid", data: "true", valid: false, },
        { desc: "integer one is valid", data: "1", valid: true, },
        { desc: "float one is valid", data: "1.0", valid: true, },
      ],
    },
    {
      desc: "const with -2.0 matches integer and float types",
      schema: "{\"const\":-2.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "integer -2 is valid", data: "-2", valid: true, },
        { desc: "integer 2 is invalid", data: "2", valid: false, },
        { desc: "float -2.0 is valid", data: "-2.0", valid: true, },
        { desc: "float 2.0 is invalid", data: "2.0", valid: false, },
        { desc: "float -2.00001 is invalid", data: "-2.00001", valid: false, },
      ],
    },
    {
      desc: "float and integers are equal up to 64-bit representation limits",
      schema: "{\"const\":9007199254740992}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "integer is valid", data: "9007199254740992", valid: true, },
        {
          desc: "integer minus one is invalid",
          data: "9007199254740991",
          valid: false,
        },
        { desc: "float is valid", data: "9007199254740992.0", valid: true, },
        {
          desc: "float minus one is invalid",
          data: "9007199254740991.0",
          valid: false,
        },
      ],
    },
    {
      desc: "nul characters in strings",
      schema: "{\"const\":\"hello\\u0000there\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "match string with nul",
          data: "\"hello\\u0000there\"",
          valid: true,
        },
        {
          desc: "do not match string lacking nul",
          data: "\"hellothere\"",
          valid: false,
        },
      ],
    },
    {
      desc: "characters with the same visual representation but different codepoint",
      schema: "{\"const\":\"\u{3BC}\",\"$comment\":\"U+03BC\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "character uses the same codepoint",
          data: "\"\u{3BC}\"",
          valid: true,
        },
        {
          desc: "character looks the same but uses a different codepoint",
          data: "\"\u{B5}\"",
          valid: false,
        },
      ],
    },
    {
      desc: "characters with the same visual representation, but different number of codepoints",
      schema: "{\"const\":\"\u{E4}\",\"$comment\":\"U+00E4\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "character uses the same codepoint",
          data: "\"\u{E4}\"",
          valid: true,
        },
        {
          desc: "character looks the same but uses combining marks",
          data: "\"a\u{308}\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/multipleOf" {
  run_suite_file("multipleOf.json", [
    {
      desc: "multipleOf int",
      schema: "{\"multipleOf\":2}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "int by int", data: "10", valid: true, },
        { desc: "int by int fail", data: "7", valid: false, },
        { desc: "ignores non-numbers", data: "\"foo\"", valid: true, },
      ],
    },
    {
      desc: "multipleOf number",
      schema: "{\"multipleOf\":1.5}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "zero is multiple of anything", data: "0", valid: true, },
        { desc: "4.5 is multiple of 1.5", data: "4.5", valid: true, },
        { desc: "-4.5 is multiple of 1.5", data: "-4.5", valid: true, },
        { desc: "35 is not multiple of 1.5", data: "35", valid: false, },
      ],
    },
    {
      desc: "multipleOf small number",
      schema: "{\"multipleOf\":0.0001}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "0.0075 is multiple of 0.0001", data: "0.0075", valid: true, },
        {
          desc: "0.00751 is not multiple of 0.0001",
          data: "0.00751",
          valid: false,
        },
      ],
    },
    {
      desc: "multipleOf very small number",
      schema: "{\"multipleOf\":1e-8}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "4e-8 is multiple of 1e-8", data: "4e-8", valid: true, },
        {
          desc: "1.5e-8 is not multiple of 1e-8",
          data: "1.5e-8",
          valid: false,
        },
      ],
    },
    {
      desc: "multipleOf instance very close to a multiple",
      schema: "{\"multipleOf\":0.25}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "8.75 is multiple of 0.25", data: "8.75", valid: true, },
        {
          desc: "8.75000000000001 is not multiple of 0.25",
          data: "8.75000000000001",
          valid: false,
        },
      ],
    },
    {
      desc: "multipleOf when float division = inf",
      schema: "{\"type\":\"integer\",\"multipleOf\":0.123456789}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid, but naive implementations may raise an overflow error",
          data: "1e308",
          valid: false,
        },
      ],
    },
    {
      desc: "small multiple of large integer",
      schema: "{\"type\":\"integer\",\"multipleOf\":1e-8}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "any integer is a multiple of 1e-8",
          data: "12391239123",
          valid: true,
        },
      ],
    },
    {
      desc: "multipleOf instance much smaller than the divisor",
      schema: "{\"multipleOf\":1}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "1e-20 is not a multiple of 1", data: "1e-20", valid: false, },
      ],
    },
  ])
}

///|
test "suite/maximum" {
  run_suite_file("maximum.json", [
    {
      desc: "maximum validation",
      schema: "{\"maximum\":3.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "below the maximum is valid", data: "2.6", valid: true, },
        { desc: "boundary point is valid", data: "3.0", valid: true, },
        { desc: "above the maximum is invalid", data: "3.5", valid: false, },
        { desc: "ignores non-numbers", data: "\"x\"", valid: true, },
      ],
    },
    {
      desc: "maximum validation with unsigned integer",
      schema: "{\"maximum\":300}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "below the maximum is valid", data: "299.97", valid: true, },
        { desc: "boundary point integer is valid", data: "300", valid: true, },
        { desc: "boundary point float is valid", data: "300.00", valid: true, },
        { desc: "above the maximum is invalid", data: "300.5", valid: false, },
      ],
    },
    {
      desc: "exclusiveMaximum validation",
      schema: "{\"exclusiveMaximum\":3.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "below the exclusiveMaximum is valid",
          data: "2.2",
          valid: true,
        },
        { desc: "boundary point is invalid", data: "3.0", valid: false, },
        {
          desc: "above the exclusiveMaximum is invalid",
          data: "3.5",
          valid: false,
        },
        { desc: "ignores non-numbers", data: "\"x\"", valid: true, },
      ],
    },
    {
      desc: "exclusiveMaximum alongside a larger maximum",
      schema: "{\"maximum\":10,\"exclusiveMaximum\":5}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "below both is valid", data: "4", valid: true, },
        {
          desc: "below maximum but not below exclusiveMaximum is invalid",
          data: "7",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/minimum" {
  run_suite_file("minimum.json", [
    {
      desc: "minimum validation",
      schema: "{\"minimum\":1.1}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "above the minimum is valid", data: "2.6", valid: true, },
        { desc: "boundary point is valid", data: "1.1", valid: true, },
        { desc: "below the minimum is invalid", data: "0.6", valid: false, },
        { desc: "ignores non-numbers", data: "\"x\"", valid: true, },
      ],
    },
    {
      desc: "minimum validation with signed integer",
      schema: "{\"minimum\":-2}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "negative above the minimum is valid",
          data: "-1",
          valid: true,
        },
        { desc: "positive above the minimum is valid", data: "0", valid: true, },
        { desc: "boundary point is valid", data: "-2", valid: true, },
        {
          desc: "boundary point with float is valid",
          data: "-2.0",
          valid: true,
        },
        {
          desc: "float below the minimum is invalid",
          data: "-2.0001",
          valid: false,
        },
        { desc: "int below the minimum is invalid", data: "-3", valid: false, },
        { desc: "ignores non-numbers", data: "\"x\"", valid: true, },
      ],
    },
    {
      desc: "exclusiveMinimum validation",
      schema: "{\"exclusiveMinimum\":1.1}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "above the exclusiveMinimum is valid",
          data: "1.2",
          valid: true,
        },
        { desc: "boundary point is invalid", data: "1.1", valid: false, },
        {
          desc: "below the exclusiveMinimum is invalid",
          data: "0.6",
          valid: false,
        },
        { desc: "ignores non-numbers", data: "\"x\"", valid: true, },
      ],
    },
  ])
}

///|
test "suite/maxLength" {
  run_suite_file("maxLength.json", [
    {
      desc: "maxLength validation",
      schema: "{\"maxLength\":2}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "shorter is valid", data: "\"f\"", valid: true, },
        { desc: "exact length is valid", data: "\"fo\"", valid: true, },
        { desc: "too long is invalid", data: "\"foo\"", valid: false, },
        { desc: "ignores non-strings", data: "100", valid: true, },
        {
          desc: "two graphemes is long enough",
          data: "\"\\uD83D\\uDCA9\\uD83D\\uDCA9\"",
          valid: true,
        },
      ],
    },
    {
      desc: "maxLength validation with a decimal",
      schema: "{\"maxLength\":2.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "shorter is valid", data: "\"f\"", valid: true, },
        { desc: "too long is invalid", data: "\"foo\"", valid: false, },
      ],
    },
  ])
}

///|
test "suite/minLength" {
  run_suite_file("minLength.json", [
    {
      desc: "minLength validation",
      schema: "{\"minLength\":2}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "longer is valid", data: "\"foo\"", valid: true, },
        { desc: "exact length is valid", data: "\"fo\"", valid: true, },
        { desc: "too short is invalid", data: "\"f\"", valid: false, },
        { desc: "ignores non-strings", data: "1", valid: true, },
        {
          desc: "one grapheme is not long enough",
          data: "\"\\uD83D\\uDCA9\"",
          valid: false,
        },
      ],
    },
    {
      desc: "minLength validation with a decimal",
      schema: "{\"minLength\":2.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "longer is valid", data: "\"foo\"", valid: true, },
        { desc: "too short is invalid", data: "\"f\"", valid: false, },
      ],
    },
  ])
}

///|
test "suite/pattern" {
  run_suite_file("pattern.json", [
    {
      desc: "pattern validation",
      schema: "{\"pattern\":\"^a*$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a matching pattern is valid", data: "\"aaa\"", valid: true, },
        {
          desc: "a non-matching pattern is invalid",
          data: "\"abc\"",
          valid: false,
        },
        { desc: "ignores booleans", data: "true", valid: true, },
        { desc: "ignores integers", data: "123", valid: true, },
        { desc: "ignores floats", data: "1.0", valid: true, },
        { desc: "ignores objects", data: "{}", valid: true, },
        { desc: "ignores arrays", data: "[]", valid: true, },
        { desc: "ignores null", data: "null", valid: true, },
      ],
    },
    {
      desc: "pattern is not anchored",
      schema: "{\"pattern\":\"a+\"}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "matches a substring", data: "\"xxaayy\"", valid: true, }],
    },
    {
      desc: "pattern with Unicode property escape requires unicode mode",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\p{Letter}+$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ASCII letters match", data: "\"Hello\"", valid: true, },
        { desc: "Non-ASCII letters match", data: "\"\u{3C0}\"", valid: true, },
        { desc: "Digits do not match", data: "\"123\"", valid: false, },
      ],
    },
    {
      desc: "pattern with Unicode property escape",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\p{Letter}+$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a valid case with a Unicode letter",
          data: "\"\u{3C0}\"",
          valid: true,
        },
        {
          desc: "another valid case with multiple Unicode letters",
          data: "\"\u{3C0}\u{3BB}\"",
          valid: true,
        },
        {
          desc: "an invalid case where the string contains digits",
          data: "\"123\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/maxItems" {
  run_suite_file("maxItems.json", [
    {
      desc: "maxItems validation",
      schema: "{\"maxItems\":2}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "shorter is valid", data: "[1]", valid: true, },
        { desc: "exact length is valid", data: "[1,2]", valid: true, },
        { desc: "too long is invalid", data: "[1,2,3]", valid: false, },
        { desc: "ignores non-arrays", data: "\"foobar\"", valid: true, },
      ],
    },
    {
      desc: "maxItems validation with a decimal",
      schema: "{\"maxItems\":2.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "shorter is valid", data: "[1]", valid: true, },
        { desc: "too long is invalid", data: "[1,2,3]", valid: false, },
      ],
    },
  ])
}

///|
test "suite/minItems" {
  run_suite_file("minItems.json", [
    {
      desc: "minItems validation",
      schema: "{\"minItems\":1}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "longer is valid", data: "[1,2]", valid: true, },
        { desc: "exact length is valid", data: "[1]", valid: true, },
        { desc: "too short is invalid", data: "[]", valid: false, },
        { desc: "ignores non-arrays", data: "\"\"", valid: true, },
      ],
    },
    {
      desc: "minItems validation with a decimal",
      schema: "{\"minItems\":1.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "longer is valid", data: "[1,2]", valid: true, },
        { desc: "too short is invalid", data: "[]", valid: false, },
      ],
    },
  ])
}

///|
test "suite/uniqueItems" {
  run_suite_file("uniqueItems.json", [
    {
      desc: "uniqueItems validation",
      schema: "{\"uniqueItems\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "unique array of integers is valid",
          data: "[1,2]",
          valid: true,
        },
        {
          desc: "non-unique array of integers is invalid",
          data: "[1,1]",
          valid: false,
        },
        {
          desc: "non-unique array of more than two integers is invalid",
          data: "[1,2,1]",
          valid: false,
        },
        {
          desc: "numbers are unique if mathematically unequal",
          data: "[1.0,1.00,1]",
          valid: false,
        },
        { desc: "false is not equal to zero", data: "[0,false]", valid: true, },
        { desc: "true is not equal to one", data: "[1,true]", valid: true, },
        {
          desc: "unique array of strings is valid",
          data: "[\"foo\",\"bar\",\"baz\"]",
          valid: true,
        },
        {
          desc: "non-unique array of strings is invalid",
          data: "[\"foo\",\"bar\",\"foo\"]",
          valid: false,
        },
        {
          desc: "unique array of objects is valid",
          data: "[{\"foo\":\"bar\"},{\"foo\":\"baz\"}]",
          valid: true,
        },
        {
          desc: "non-unique array of objects is invalid",
          data: "[{\"foo\":\"bar\"},{\"foo\":\"bar\"}]",
          valid: false,
        },
        {
          desc: "property order of array of objects is ignored",
          data: "[{\"foo\":\"bar\",\"bar\":\"foo\"},{\"bar\":\"foo\",\"foo\":\"bar\"}]",
          valid: false,
        },
        {
          desc: "unique array of nested objects is valid",
          data: "[{\"foo\":{\"bar\":{\"baz\":true}}},{\"foo\":{\"bar\":{\"baz\":false}}}]",
          valid: true,
        },
        {
          desc: "non-unique array of nested objects is invalid",
          data: "[{\"foo\":{\"bar\":{\"baz\":true}}},{\"foo\":{\"bar\":{\"baz\":true}}}]",
          valid: false,
        },
        {
          desc: "unique array of arrays is valid",
          data: "[[\"foo\"],[\"bar\"]]",
          valid: true,
        },
        {
          desc: "non-unique array of arrays is invalid",
          data: "[[\"foo\"],[\"foo\"]]",
          valid: false,
        },
        {
          desc: "non-unique array of more than two arrays is invalid",
          data: "[[\"foo\"],[\"bar\"],[\"foo\"]]",
          valid: false,
        },
        {
          desc: "[1] and [true] are unique",
          data: "[[1],[true]]",
          valid: true,
        },
        {
          desc: "[0] and [false] are unique",
          data: "[[0],[false]]",
          valid: true,
        },
        {
          desc: "nested [1] and [true] are unique",
          data: "[[[1],\"foo\"],[[true],\"foo\"]]",
          valid: true,
        },
        {
          desc: "nested [0] and [false] are unique",
          data: "[[[0],\"foo\"],[[false],\"foo\"]]",
          valid: true,
        },
        {
          desc: "unique heterogeneous types are valid",
          data: "[{},[1],true,null,1,\"{}\"]",
          valid: true,
        },
        {
          desc: "non-unique heterogeneous types are invalid",
          data: "[{},[1],true,null,{},1]",
          valid: false,
        },
        {
          desc: "different objects are unique",
          data: "[{\"a\":1,\"b\":2},{\"a\":2,\"b\":1}]",
          valid: true,
        },
        {
          desc: "objects are non-unique despite key order",
          data: "[{\"a\":1,\"b\":2},{\"b\":2,\"a\":1}]",
          valid: false,
        },
        {
          desc: "{\"a\": false} and {\"a\": 0} are unique",
          data: "[{\"a\":false},{\"a\":0}]",
          valid: true,
        },
        {
          desc: "{\"a\": true} and {\"a\": 1} are unique",
          data: "[{\"a\":true},{\"a\":1}]",
          valid: true,
        },
      ],
    },
    {
      desc: "uniqueItems=false validation",
      schema: "{\"uniqueItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "unique array of integers is valid",
          data: "[1,2]",
          valid: true,
        },
        {
          desc: "non-unique array of integers is valid",
          data: "[1,1]",
          valid: true,
        },
        {
          desc: "numbers are unique if mathematically unequal",
          data: "[1.0,1.00,1]",
          valid: true,
        },
        { desc: "false is not equal to zero", data: "[0,false]", valid: true, },
        { desc: "true is not equal to one", data: "[1,true]", valid: true, },
        {
          desc: "unique array of objects is valid",
          data: "[{\"foo\":\"bar\"},{\"foo\":\"baz\"}]",
          valid: true,
        },
        {
          desc: "non-unique array of objects is valid",
          data: "[{\"foo\":\"bar\"},{\"foo\":\"bar\"}]",
          valid: true,
        },
        {
          desc: "unique array of nested objects is valid",
          data: "[{\"foo\":{\"bar\":{\"baz\":true}}},{\"foo\":{\"bar\":{\"baz\":false}}}]",
          valid: true,
        },
        {
          desc: "non-unique array of nested objects is valid",
          data: "[{\"foo\":{\"bar\":{\"baz\":true}}},{\"foo\":{\"bar\":{\"baz\":true}}}]",
          valid: true,
        },
        {
          desc: "unique array of arrays is valid",
          data: "[[\"foo\"],[\"bar\"]]",
          valid: true,
        },
        {
          desc: "non-unique array of arrays is valid",
          data: "[[\"foo\"],[\"foo\"]]",
          valid: true,
        },
        {
          desc: "unique heterogeneous types are valid",
          data: "[{},[1],true,null,1]",
          valid: true,
        },
        {
          desc: "non-unique heterogeneous types are valid",
          data: "[{},[1],true,null,{},1]",
          valid: true,
        },
      ],
    },
    {
      desc: "uniqueItems with an array of items (prefixItems)",
      schema: "{\"prefixItems\":[{\"type\":\"boolean\"},{\"type\":\"boolean\"}],\"uniqueItems\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "[false, true] from items array is valid",
          data: "[false,true]",
          valid: true,
        },
        {
          desc: "[true, false] from items array is valid",
          data: "[true,false]",
          valid: true,
        },
        {
          desc: "[false, false] from items array is not valid",
          data: "[false,false]",
          valid: false,
        },
        {
          desc: "[true, true] from items array is not valid",
          data: "[true,true]",
          valid: false,
        },
        {
          desc: "unique array extended from [false, true] is valid",
          data: "[false,true,\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "unique array extended from [true, false] is valid",
          data: "[true,false,\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "non-unique array extended from [false, true] is not valid",
          data: "[false,true,\"foo\",\"foo\"]",
          valid: false,
        },
        {
          desc: "non-unique array extended from [true, false] is not valid",
          data: "[true,false,\"foo\",\"foo\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "uniqueItems with prefixItems and items=false",
      schema: "{\"prefixItems\":[{\"type\":\"boolean\"},{\"type\":\"boolean\"}],\"uniqueItems\":true,\"items\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "[false, true] from items array is valid",
          data: "[false,true]",
          valid: true,
        },
        {
          desc: "[true, false] from items array is valid",
          data: "[true,false]",
          valid: true,
        },
        {
          desc: "[false, false] from items array is not valid",
          data: "[false,false]",
          valid: false,
        },
        {
          desc: "[true, true] from items array is not valid",
          data: "[true,true]",
          valid: false,
        },
        {
          desc: "extra items are invalid even if unique",
          data: "[false,true,null]",
          valid: false,
        },
      ],
    },
    {
      desc: "uniqueItems=false with prefixItems",
      schema: "{\"prefixItems\":[{\"type\":\"boolean\"},{\"type\":\"boolean\"}],\"uniqueItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "[false, true] from items array is valid",
          data: "[false,true]",
          valid: true,
        },
        {
          desc: "[true, false] from items array is valid",
          data: "[true,false]",
          valid: true,
        },
        {
          desc: "[false, false] from items array is valid",
          data: "[false,false]",
          valid: true,
        },
        {
          desc: "[true, true] from items array is valid",
          data: "[true,true]",
          valid: true,
        },
        {
          desc: "unique array extended from [false, true] is valid",
          data: "[false,true,\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "unique array extended from [true, false] is valid",
          data: "[true,false,\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "non-unique array extended from [false, true] is valid",
          data: "[false,true,\"foo\",\"foo\"]",
          valid: true,
        },
        {
          desc: "non-unique array extended from [true, false] is valid",
          data: "[true,false,\"foo\",\"foo\"]",
          valid: true,
        },
      ],
    },
    {
      desc: "uniqueItems=false with prefixItems and items=false",
      schema: "{\"prefixItems\":[{\"type\":\"boolean\"},{\"type\":\"boolean\"}],\"uniqueItems\":false,\"items\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "[false, true] from items array is valid",
          data: "[false,true]",
          valid: true,
        },
        {
          desc: "[true, false] from items array is valid",
          data: "[true,false]",
          valid: true,
        },
        {
          desc: "[false, false] from items array is valid",
          data: "[false,false]",
          valid: true,
        },
        {
          desc: "[true, true] from items array is valid",
          data: "[true,true]",
          valid: true,
        },
        {
          desc: "extra items are invalid even if unique",
          data: "[false,true,null]",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/maxProperties" {
  run_suite_file("maxProperties.json", [
    {
      desc: "maxProperties validation",
      schema: "{\"maxProperties\":2}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "shorter is valid", data: "{\"foo\":1}", valid: true, },
        {
          desc: "exact length is valid",
          data: "{\"foo\":1,\"bar\":2}",
          valid: true,
        },
        {
          desc: "too long is invalid",
          data: "{\"foo\":1,\"bar\":2,\"baz\":3}",
          valid: false,
        },
        { desc: "ignores arrays", data: "[1,2,3]", valid: true, },
        { desc: "ignores strings", data: "\"foobar\"", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
      ],
    },
    {
      desc: "maxProperties validation with a decimal",
      schema: "{\"maxProperties\":2.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "shorter is valid", data: "{\"foo\":1}", valid: true, },
        {
          desc: "too long is invalid",
          data: "{\"foo\":1,\"bar\":2,\"baz\":3}",
          valid: false,
        },
      ],
    },
    {
      desc: "maxProperties = 0 means the object is empty",
      schema: "{\"maxProperties\":0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "no properties is valid", data: "{}", valid: true, },
        { desc: "one property is invalid", data: "{\"foo\":1}", valid: false, },
      ],
    },
  ])
}

///|
test "suite/minProperties" {
  run_suite_file("minProperties.json", [
    {
      desc: "minProperties validation",
      schema: "{\"minProperties\":1}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "longer is valid", data: "{\"foo\":1,\"bar\":2}", valid: true, },
        { desc: "exact length is valid", data: "{\"foo\":1}", valid: true, },
        { desc: "too short is invalid", data: "{}", valid: false, },
        { desc: "ignores arrays", data: "[]", valid: true, },
        { desc: "ignores strings", data: "\"\"", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
        { desc: "ignores null", data: "null", valid: true, },
        { desc: "ignores booleans", data: "true", valid: true, },
      ],
    },
    {
      desc: "minProperties validation with a decimal",
      schema: "{\"minProperties\":1.0}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "longer is valid", data: "{\"foo\":1,\"bar\":2}", valid: true, },
        { desc: "too short is invalid", data: "{}", valid: false, },
      ],
    },
  ])
}

///|
test "suite/required" {
  run_suite_file("required.json", [
    {
      desc: "required validation",
      schema: "{\"properties\":{\"foo\":{},\"bar\":{}},\"required\":[\"foo\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "present required property is valid",
          data: "{\"foo\":1}",
          valid: true,
        },
        {
          desc: "non-present required property is invalid",
          data: "{\"bar\":1}",
          valid: false,
        },
        { desc: "ignores arrays", data: "[]", valid: true, },
        { desc: "ignores strings", data: "\"\"", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
        { desc: "ignores null", data: "null", valid: true, },
        { desc: "ignores boolean", data: "true", valid: true, },
      ],
    },
    {
      desc: "required default validation",
      schema: "{\"properties\":{\"foo\":{}}}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "not required by default", data: "{}", valid: true, }],
    },
    {
      desc: "required with empty array",
      schema: "{\"properties\":{\"foo\":{}},\"required\":[]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "property not required", data: "{}", valid: true, }],
    },
    {
      desc: "required with escaped characters",
      schema: "{\"required\":[\"foo\\nbar\",\"foo\\\"bar\",\"foo\\\\bar\",\"foo\\rbar\",\"foo\\tbar\",\"foo\\fbar\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "object with all properties present is valid",
          data: "{\"foo\\nbar\":1,\"foo\\\"bar\":1,\"foo\\\\bar\":1,\"foo\\rbar\":1,\"foo\\tbar\":1,\"foo\\fbar\":1}",
          valid: true,
        },
        {
          desc: "object with some properties missing is invalid",
          data: "{\"foo\\nbar\":\"1\",\"foo\\\"bar\":\"1\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "required properties whose names are Javascript object property names",
      schema: "{\"required\":[\"__proto__\",\"toString\",\"constructor\"]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ignores arrays", data: "[]", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
        { desc: "none of the properties mentioned", data: "{}", valid: false, },
        {
          desc: "__proto__ present",
          data: "{\"__proto__\":\"foo\"}",
          valid: false,
        },
        {
          desc: "toString present",
          data: "{\"toString\":{\"length\":37}}",
          valid: false,
        },
        {
          desc: "constructor present",
          data: "{\"constructor\":{\"length\":37}}",
          valid: false,
        },
        {
          desc: "all present",
          data: "{\"__proto__\":12,\"toString\":{\"length\":\"foo\"},\"constructor\":37}",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/dependentRequired" {
  run_suite_file("dependentRequired.json", [
    {
      desc: "single dependency",
      schema: "{\"dependentRequired\":{\"bar\":[\"foo\"]}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "neither", data: "{}", valid: true, },
        { desc: "nondependant", data: "{\"foo\":1}", valid: true, },
        { desc: "with dependency", data: "{\"foo\":1,\"bar\":2}", valid: true, },
        { desc: "missing dependency", data: "{\"bar\":2}", valid: false, },
        { desc: "ignores arrays", data: "[\"bar\"]", valid: true, },
        { desc: "ignores strings", data: "\"foobar\"", valid: true, },
        { desc: "ignores other non-objects", data: "12", valid: true, },
      ],
    },
    {
      desc: "empty dependents",
      schema: "{\"dependentRequired\":{\"bar\":[]}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty object", data: "{}", valid: true, },
        { desc: "object with one property", data: "{\"bar\":2}", valid: true, },
        { desc: "non-object is valid", data: "1", valid: true, },
      ],
    },
    {
      desc: "multiple dependents required",
      schema: "{\"dependentRequired\":{\"quux\":[\"foo\",\"bar\"]}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "neither", data: "{}", valid: true, },
        { desc: "nondependants", data: "{\"foo\":1,\"bar\":2}", valid: true, },
        {
          desc: "with dependencies",
          data: "{\"foo\":1,\"bar\":2,\"quux\":3}",
          valid: true,
        },
        {
          desc: "missing dependency",
          data: "{\"foo\":1,\"quux\":2}",
          valid: false,
        },
        {
          desc: "missing other dependency",
          data: "{\"bar\":1,\"quux\":2}",
          valid: false,
        },
        {
          desc: "missing both dependencies",
          data: "{\"quux\":1}",
          valid: false,
        },
      ],
    },
    {
      desc: "dependencies with escaped characters",
      schema: "{\"dependentRequired\":{\"foo\\nbar\":[\"foo\\rbar\"],\"foo\\\"bar\":[\"foo'bar\"]}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "CRLF",
          data: "{\"foo\\nbar\":1,\"foo\\rbar\":2}",
          valid: true,
        },
        {
          desc: "quoted quotes",
          data: "{\"foo'bar\":1,\"foo\\\"bar\":2}",
          valid: true,
        },
        {
          desc: "CRLF missing dependent",
          data: "{\"foo\\nbar\":1,\"foo\":2}",
          valid: false,
        },
        {
          desc: "quoted quotes missing dependent",
          data: "{\"foo\\\"bar\":2}",
          valid: false,
        },
      ],
    },
    {
      desc: "dependentRequired alongside required",
      schema: "{\"required\":[\"foo\"],\"dependentRequired\":{\"foo\":[\"bar\"]}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "both present is valid",
          data: "{\"foo\":1,\"bar\":2}",
          valid: true,
        },
        {
          desc: "the dependency missing is invalid",
          data: "{\"foo\":1}",
          valid: false,
        },
      ],
    },
    {
      desc: "every member of dependentRequired is checked",
      schema: "{\"dependentRequired\":{\"foo\":[\"bar\"],\"baz\":[\"qux\"]}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "both dependencies satisfied is valid",
          data: "{\"foo\":1,\"bar\":2,\"baz\":3,\"qux\":4}",
          valid: true,
        },
        {
          desc: "only the first dependency satisfied is invalid",
          data: "{\"foo\":1,\"bar\":2,\"baz\":3}",
          valid: false,
        },
      ],
    },
  ])
}
