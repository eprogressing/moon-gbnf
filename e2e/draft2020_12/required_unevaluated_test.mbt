// Copyright 2026 eprogressing (MoonBit test harness glue, Apache-2.0)
// Embedded JSON Schema Test Suite cases:
// Copyright (c) 2012 Julian Berman (MIT License; see
// licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt and THIRD_PARTY_LICENSES.md)
//
// Auto-generated from json-schema-org/JSON-Schema-Test-Suite (Draft 2020-12).
// Category: Required Draft 2020-12 Unevaluated tests

///|
test "suite/unevaluatedItems" {
  run_suite_file("unevaluatedItems.json", [
    {
      desc: "unevaluatedItems true",
      schema: "{\"unevaluatedItems\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "with no unevaluated items", data: "[]", valid: true, },
        { desc: "with unevaluated items", data: "[\"foo\"]", valid: true, },
      ],
    },
    {
      desc: "unevaluatedItems false",
      schema: "{\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "with no unevaluated items", data: "[]", valid: true, },
        { desc: "with unevaluated items", data: "[\"foo\"]", valid: false, },
      ],
    },
    {
      desc: "unevaluatedItems as schema",
      schema: "{\"unevaluatedItems\":{\"type\":\"string\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "with no unevaluated items", data: "[]", valid: true, },
        {
          desc: "with valid unevaluated items",
          data: "[\"foo\"]",
          valid: true,
        },
        { desc: "with invalid unevaluated items", data: "[42]", valid: false, },
      ],
    },
    {
      desc: "unevaluatedItems with uniform items",
      schema: "{\"items\":{\"type\":\"string\"},\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "unevaluatedItems doesn't apply",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedItems with tuple (prefixItems)",
      schema: "{\"prefixItems\":[{\"type\":\"string\"}],\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "with no unevaluated items", data: "[\"foo\"]", valid: true, },
        {
          desc: "with unevaluated items",
          data: "[\"foo\",\"bar\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems with items and prefixItems",
      schema: "{\"prefixItems\":[{\"type\":\"string\"}],\"items\":true,\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "unevaluatedItems doesn't apply",
          data: "[\"foo\",42]",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedItems with items",
      schema: "{\"items\":{\"type\":\"number\"},\"unevaluatedItems\":{\"type\":\"string\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid under items", data: "[5,6,7,8]", valid: true, },
        {
          desc: "invalid under items",
          data: "[\"foo\",\"bar\",\"baz\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems with nested tuple (prefixItems)",
      schema: "{\"prefixItems\":[{\"type\":\"string\"}],\"allOf\":[{\"prefixItems\":[true,{\"type\":\"number\"}]}],\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated items",
          data: "[\"foo\",42]",
          valid: true,
        },
        {
          desc: "with unevaluated items",
          data: "[\"foo\",42,true]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems with nested items",
      schema: "{\"unevaluatedItems\":{\"type\":\"boolean\"},\"anyOf\":[{\"items\":{\"type\":\"string\"}},true]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with only (valid) additional items",
          data: "[true,false]",
          valid: true,
        },
        {
          desc: "with no additional items",
          data: "[\"yes\",\"no\"]",
          valid: true,
        },
        {
          desc: "with invalid additional item",
          data: "[\"yes\",false]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems with nested prefixItems and items",
      schema: "{\"allOf\":[{\"prefixItems\":[{\"type\":\"string\"}],\"items\":true}],\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "with no additional items", data: "[\"foo\"]", valid: true, },
        {
          desc: "with additional items",
          data: "[\"foo\",42,true]",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedItems with nested unevaluatedItems (prefixItems)",
      schema: "{\"allOf\":[{\"prefixItems\":[{\"type\":\"string\"}]},{\"unevaluatedItems\":true}],\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "with no additional items", data: "[\"foo\"]", valid: true, },
        {
          desc: "with additional items",
          data: "[\"foo\",42,true]",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedItems with anyOf (prefixItems)",
      schema: "{\"prefixItems\":[{\"const\":\"foo\"}],\"anyOf\":[{\"prefixItems\":[true,{\"const\":\"bar\"}]},{\"prefixItems\":[true,true,{\"const\":\"baz\"}]}],\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "when one schema matches and has no unevaluated items",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "when one schema matches and has unevaluated items",
          data: "[\"foo\",\"bar\",42]",
          valid: false,
        },
        {
          desc: "when two schemas match and has no unevaluated items",
          data: "[\"foo\",\"bar\",\"baz\"]",
          valid: true,
        },
        {
          desc: "when two schemas match and has unevaluated items",
          data: "[\"foo\",\"bar\",\"baz\",42]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems with oneOf (prefixItems)",
      schema: "{\"prefixItems\":[{\"const\":\"foo\"}],\"oneOf\":[{\"prefixItems\":[true,{\"const\":\"bar\"}]},{\"prefixItems\":[true,{\"const\":\"baz\"}]}],\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated items",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "with unevaluated items",
          data: "[\"foo\",\"bar\",42]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems with not (prefixItems)",
      schema: "{\"prefixItems\":[{\"const\":\"foo\"}],\"not\":{\"not\":{\"prefixItems\":[true,{\"const\":\"bar\"}]}},\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with unevaluated items",
          data: "[\"foo\",\"bar\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems with if/then/else (prefixItems)",
      schema: "{\"prefixItems\":[{\"const\":\"foo\"}],\"if\":{\"prefixItems\":[true,{\"const\":\"bar\"}]},\"then\":{\"prefixItems\":[true,true,{\"const\":\"then\"}]},\"else\":{\"prefixItems\":[true,true,true,{\"const\":\"else\"}]},\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "when if matches and it has no unevaluated items",
          data: "[\"foo\",\"bar\",\"then\"]",
          valid: true,
        },
        {
          desc: "when if matches and it has unevaluated items",
          data: "[\"foo\",\"bar\",\"then\",\"else\"]",
          valid: false,
        },
        {
          desc: "when if doesn't match and it has no unevaluated items",
          data: "[\"foo\",42,42,\"else\"]",
          valid: true,
        },
        {
          desc: "when if doesn't match and it has unevaluated items",
          data: "[\"foo\",42,42,\"else\",42]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems with boolean schemas",
      schema: "{\"allOf\":[true],\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "with no unevaluated items", data: "[]", valid: true, },
        { desc: "with unevaluated items", data: "[\"foo\"]", valid: false, },
      ],
    },
    {
      desc: "unevaluatedItems with $ref (prefixItems)",
      schema: "{\"$ref\":\"#/$defs/bar\",\"prefixItems\":[{\"type\":\"string\"}],\"unevaluatedItems\":false,\"$defs\":{\"bar\":{\"prefixItems\":[true,{\"type\":\"string\"}]}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated items",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "with unevaluated items",
          data: "[\"foo\",\"bar\",\"baz\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems before $ref (prefixItems)",
      schema: "{\"unevaluatedItems\":false,\"prefixItems\":[{\"type\":\"string\"}],\"$ref\":\"#/$defs/bar\",\"$defs\":{\"bar\":{\"prefixItems\":[true,{\"type\":\"string\"}]}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated items",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "with unevaluated items",
          data: "[\"foo\",\"bar\",\"baz\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems with $dynamicRef (2020-12)",
      schema: "{\"$id\":\"https://example.com/unevaluated-items-with-dynamic-ref/derived\",\"$ref\":\"./baseSchema\",\"$defs\":{\"derived\":{\"$dynamicAnchor\":\"addons\",\"prefixItems\":[true,{\"type\":\"string\"}]},\"baseSchema\":{\"$id\":\"./baseSchema\",\"$comment\":\"unevaluatedItems comes first so it's more likely to catch bugs with implementations that are sensitive to keyword ordering\",\"unevaluatedItems\":false,\"type\":\"array\",\"prefixItems\":[{\"type\":\"string\"}],\"$dynamicRef\":\"#addons\",\"$defs\":{\"defaultAddons\":{\"$comment\":\"Needed to satisfy the bookending requirement\",\"$dynamicAnchor\":\"addons\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated items",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "with unevaluated items",
          data: "[\"foo\",\"bar\",\"baz\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems can't see inside cousins (prefixItems)",
      schema: "{\"allOf\":[{\"prefixItems\":[true]},{\"unevaluatedItems\":false}]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "always fails", data: "[1]", valid: false, }],
    },
    {
      desc: "item is evaluated in an uncle schema to unevaluatedItems (prefixItems)",
      schema: "{\"properties\":{\"foo\":{\"prefixItems\":[{\"type\":\"string\"}],\"unevaluatedItems\":false}},\"anyOf\":[{\"properties\":{\"foo\":{\"prefixItems\":[true,{\"type\":\"string\"}]}}}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "no extra items", data: "{\"foo\":[\"test\"]}", valid: true, },
        {
          desc: "uncle keyword evaluation is not significant",
          data: "{\"foo\":[\"test\",\"test\"]}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems depends on adjacent contains",
      schema: "{\"prefixItems\":[true],\"contains\":{\"type\":\"string\"},\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "second item is evaluated by contains",
          data: "[1,\"foo\"]",
          valid: true,
        },
        {
          desc: "contains fails, second item is not evaluated",
          data: "[1,2]",
          valid: false,
        },
        {
          desc: "contains passes, second item is not evaluated",
          data: "[1,2,\"foo\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems depends on multiple nested contains",
      schema: "{\"allOf\":[{\"contains\":{\"multipleOf\":2}},{\"contains\":{\"multipleOf\":3}}],\"unevaluatedItems\":{\"multipleOf\":5}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "5 not evaluated, passes unevaluatedItems",
          data: "[2,3,4,5,6]",
          valid: true,
        },
        {
          desc: "7 not evaluated, fails unevaluatedItems",
          data: "[2,3,4,7,8]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems and contains interact to control item dependency relationship",
      schema: "{\"if\":{\"contains\":{\"const\":\"a\"}},\"then\":{\"if\":{\"contains\":{\"const\":\"b\"}},\"then\":{\"if\":{\"contains\":{\"const\":\"c\"}}}},\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty array is valid", data: "[]", valid: true, },
        { desc: "only a's are valid", data: "[\"a\",\"a\"]", valid: true, },
        {
          desc: "a's and b's are valid",
          data: "[\"a\",\"b\",\"a\",\"b\",\"a\"]",
          valid: true,
        },
        {
          desc: "a's, b's and c's are valid",
          data: "[\"c\",\"a\",\"c\",\"c\",\"b\",\"a\"]",
          valid: true,
        },
        { desc: "only b's are invalid", data: "[\"b\",\"b\"]", valid: false, },
        { desc: "only c's are invalid", data: "[\"c\",\"c\"]", valid: false, },
        {
          desc: "only b's and c's are invalid",
          data: "[\"c\",\"b\",\"c\",\"b\",\"c\"]",
          valid: false,
        },
        {
          desc: "only a's and c's are invalid",
          data: "[\"c\",\"a\",\"c\",\"a\",\"c\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedItems with minContains = 0",
      schema: "{\"contains\":{\"type\":\"string\"},\"minContains\":0,\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "empty array is valid", data: "[]", valid: true, },
        { desc: "no items evaluated by contains", data: "[0]", valid: false, },
        {
          desc: "some but not all items evaluated by contains",
          data: "[\"foo\",0]",
          valid: false,
        },
        {
          desc: "all items evaluated by contains",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
      ],
    },
    {
      desc: "non-array instances are valid",
      schema: "{\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ignores booleans", data: "true", valid: true, },
        { desc: "ignores integers", data: "123", valid: true, },
        { desc: "ignores floats", data: "1.0", valid: true, },
        { desc: "ignores objects", data: "{}", valid: true, },
        { desc: "ignores strings", data: "\"foo\"", valid: true, },
        { desc: "ignores null", data: "null", valid: true, },
      ],
    },
    {
      desc: "unevaluatedItems with null instance elements",
      schema: "{\"unevaluatedItems\":{\"type\":\"null\"}}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "allows null elements", data: "[null]", valid: true, }],
    },
    {
      desc: "unevaluatedItems can see annotations from if without then and else (prefixItems)",
      schema: "{\"if\":{\"prefixItems\":[{\"const\":\"a\"}]},\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "valid in case if is evaluated", data: "[\"a\"]", valid: true, },
        {
          desc: "invalid in case if is evaluated",
          data: "[\"b\"]",
          valid: false,
        },
      ],
    },
    {
      desc: "Evaluated items collection needs to consider instance location (prefixItems)",
      schema: "{\"prefixItems\":[{\"prefixItems\":[true,{\"type\":\"string\"}]}],\"unevaluatedItems\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with an unevaluated item that exists at another location",
          data: "[[\"foo\",\"bar\"],\"bar\"]",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/unevaluatedProperties" {
  run_suite_file("unevaluatedProperties.json", [
    {
      desc: "unevaluatedProperties true",
      schema: "{\"type\":\"object\",\"unevaluatedProperties\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "with no unevaluated properties", data: "{}", valid: true, },
        {
          desc: "with unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedProperties schema",
      schema: "{\"type\":\"object\",\"unevaluatedProperties\":{\"type\":\"string\",\"minLength\":3}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "with no unevaluated properties", data: "{}", valid: true, },
        {
          desc: "with valid unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with invalid unevaluated properties",
          data: "{\"foo\":\"fo\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties false",
      schema: "{\"type\":\"object\",\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "with no unevaluated properties", data: "{}", valid: true, },
        {
          desc: "with unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with adjacent properties",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with adjacent patternProperties",
      schema: "{\"type\":\"object\",\"patternProperties\":{\"^foo\":{\"type\":\"string\"}},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with adjacent bool additionalProperties",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"additionalProperties\":true,\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no additional properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with additional properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with adjacent non-bool additionalProperties",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"additionalProperties\":{\"type\":\"string\"},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no additional properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with additional properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with nested properties",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"allOf\":[{\"properties\":{\"bar\":{\"type\":\"string\"}}}],\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no additional properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "with additional properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\",\"baz\":\"baz\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with nested patternProperties",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"allOf\":[{\"patternProperties\":{\"^bar\":{\"type\":\"string\"}}}],\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no additional properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "with additional properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\",\"baz\":\"baz\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with nested additionalProperties",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"allOf\":[{\"additionalProperties\":true}],\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no additional properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with additional properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with nested unevaluatedProperties",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"allOf\":[{\"unevaluatedProperties\":true}],\"unevaluatedProperties\":{\"type\":\"string\",\"maxLength\":2}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no nested unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with nested unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with anyOf",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"anyOf\":[{\"properties\":{\"bar\":{\"const\":\"bar\"}},\"required\":[\"bar\"]},{\"properties\":{\"baz\":{\"const\":\"baz\"}},\"required\":[\"baz\"]},{\"properties\":{\"quux\":{\"const\":\"quux\"}},\"required\":[\"quux\"]}],\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "when one matches and has no unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "when one matches and has unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\",\"baz\":\"not-baz\"}",
          valid: false,
        },
        {
          desc: "when two match and has no unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\",\"baz\":\"baz\"}",
          valid: true,
        },
        {
          desc: "when two match and has unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\",\"baz\":\"baz\",\"quux\":\"not-quux\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with oneOf",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"oneOf\":[{\"properties\":{\"bar\":{\"const\":\"bar\"}},\"required\":[\"bar\"]},{\"properties\":{\"baz\":{\"const\":\"baz\"}},\"required\":[\"baz\"]}],\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "with unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\",\"quux\":\"quux\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with not",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"not\":{\"not\":{\"properties\":{\"bar\":{\"const\":\"bar\"}},\"required\":[\"bar\"]}},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with if/then/else",
      schema: "{\"type\":\"object\",\"if\":{\"properties\":{\"foo\":{\"const\":\"then\"}},\"required\":[\"foo\"]},\"then\":{\"properties\":{\"bar\":{\"type\":\"string\"}},\"required\":[\"bar\"]},\"else\":{\"properties\":{\"baz\":{\"type\":\"string\"}},\"required\":[\"baz\"]},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "when if is true and has no unevaluated properties",
          data: "{\"foo\":\"then\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "when if is true and has unevaluated properties",
          data: "{\"foo\":\"then\",\"bar\":\"bar\",\"baz\":\"baz\"}",
          valid: false,
        },
        {
          desc: "when if is false and has no unevaluated properties",
          data: "{\"baz\":\"baz\"}",
          valid: true,
        },
        {
          desc: "when if is false and has unevaluated properties",
          data: "{\"foo\":\"else\",\"baz\":\"baz\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with if/then/else, then not defined",
      schema: "{\"type\":\"object\",\"if\":{\"properties\":{\"foo\":{\"const\":\"then\"}},\"required\":[\"foo\"]},\"else\":{\"properties\":{\"baz\":{\"type\":\"string\"}},\"required\":[\"baz\"]},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "when if is true and has no unevaluated properties",
          data: "{\"foo\":\"then\"}",
          valid: true,
        },
        {
          desc: "when if is true and has unevaluated properties",
          data: "{\"foo\":\"then\",\"bar\":\"bar\"}",
          valid: false,
        },
        {
          desc: "when if is false and has no unevaluated properties",
          data: "{\"baz\":\"baz\"}",
          valid: true,
        },
        {
          desc: "when if is false and has unevaluated properties",
          data: "{\"foo\":\"else\",\"baz\":\"baz\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with if/then/else, else not defined",
      schema: "{\"type\":\"object\",\"if\":{\"properties\":{\"foo\":{\"const\":\"then\"}},\"required\":[\"foo\"]},\"then\":{\"properties\":{\"bar\":{\"type\":\"string\"}},\"required\":[\"bar\"]},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "when if is true and has no unevaluated properties",
          data: "{\"foo\":\"then\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "when if is true and has unevaluated properties",
          data: "{\"foo\":\"then\",\"bar\":\"bar\",\"baz\":\"baz\"}",
          valid: false,
        },
        {
          desc: "when if is false and has no unevaluated properties",
          data: "{\"baz\":\"baz\"}",
          valid: false,
        },
        {
          desc: "when if is false and has unevaluated properties",
          data: "{\"foo\":\"else\",\"baz\":\"baz\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with dependentSchemas",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"dependentSchemas\":{\"foo\":{\"properties\":{\"bar\":{\"const\":\"bar\"}},\"required\":[\"bar\"]}},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "with unevaluated properties",
          data: "{\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with boolean schemas",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"allOf\":[true],\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with unevaluated properties",
          data: "{\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with $ref",
      schema: "{\"type\":\"object\",\"$ref\":\"#/$defs/bar\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"unevaluatedProperties\":false,\"$defs\":{\"bar\":{\"properties\":{\"bar\":{\"type\":\"string\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "with unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\",\"baz\":\"baz\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties before $ref",
      schema: "{\"type\":\"object\",\"unevaluatedProperties\":false,\"properties\":{\"foo\":{\"type\":\"string\"}},\"$ref\":\"#/$defs/bar\",\"$defs\":{\"bar\":{\"properties\":{\"bar\":{\"type\":\"string\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "with unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\",\"baz\":\"baz\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties with $dynamicRef (2020)",
      schema: "{\"$id\":\"https://example.com/unevaluated-properties-with-dynamic-ref/derived\",\"$ref\":\"./baseSchema\",\"$defs\":{\"derived\":{\"$dynamicAnchor\":\"addons\",\"properties\":{\"bar\":{\"type\":\"string\"}}},\"baseSchema\":{\"$id\":\"./baseSchema\",\"$comment\":\"unevaluatedProperties comes first so it's more likely to catch bugs with implementations that are sensitive to keyword ordering\",\"unevaluatedProperties\":false,\"properties\":{\"foo\":{\"type\":\"string\"}},\"$dynamicRef\":\"#addons\",\"$defs\":{\"defaultAddons\":{\"$comment\":\"Needed to satisfy the bookending requirement\",\"$dynamicAnchor\":\"addons\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
        {
          desc: "with unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\",\"baz\":\"baz\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties can't see inside cousins",
      schema: "{\"allOf\":[{\"properties\":{\"foo\":true}},{\"unevaluatedProperties\":false}]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "always fails", data: "{\"foo\":1}", valid: false, }],
    },
    {
      desc: "unevaluatedProperties can't see inside cousins (reverse order)",
      schema: "{\"allOf\":[{\"unevaluatedProperties\":false},{\"properties\":{\"foo\":true}}]}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "always fails", data: "{\"foo\":1}", valid: false, }],
    },
    {
      desc: "nested unevaluatedProperties, outer false, inner true, properties outside",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"allOf\":[{\"unevaluatedProperties\":true}],\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no nested unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with nested unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "nested unevaluatedProperties, outer false, inner true, properties inside",
      schema: "{\"type\":\"object\",\"allOf\":[{\"properties\":{\"foo\":{\"type\":\"string\"}},\"unevaluatedProperties\":true}],\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no nested unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with nested unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "nested unevaluatedProperties, outer true, inner false, properties outside",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"string\"}},\"allOf\":[{\"unevaluatedProperties\":false}],\"unevaluatedProperties\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no nested unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: false,
        },
        {
          desc: "with nested unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "nested unevaluatedProperties, outer true, inner false, properties inside",
      schema: "{\"type\":\"object\",\"allOf\":[{\"properties\":{\"foo\":{\"type\":\"string\"}},\"unevaluatedProperties\":false}],\"unevaluatedProperties\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no nested unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with nested unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "cousin unevaluatedProperties, true and false, true with properties",
      schema: "{\"type\":\"object\",\"allOf\":[{\"properties\":{\"foo\":{\"type\":\"string\"}},\"unevaluatedProperties\":true},{\"unevaluatedProperties\":false}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no nested unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: false,
        },
        {
          desc: "with nested unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "cousin unevaluatedProperties, true and false, false with properties",
      schema: "{\"type\":\"object\",\"allOf\":[{\"unevaluatedProperties\":true},{\"properties\":{\"foo\":{\"type\":\"string\"}},\"unevaluatedProperties\":false}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with no nested unevaluated properties",
          data: "{\"foo\":\"foo\"}",
          valid: true,
        },
        {
          desc: "with nested unevaluated properties",
          data: "{\"foo\":\"foo\",\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "property is evaluated in an uncle schema to unevaluatedProperties",
      schema: "{\"type\":\"object\",\"properties\":{\"foo\":{\"type\":\"object\",\"properties\":{\"bar\":{\"type\":\"string\"}},\"unevaluatedProperties\":false}},\"anyOf\":[{\"properties\":{\"foo\":{\"properties\":{\"faz\":{\"type\":\"string\"}}}}}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "no extra properties",
          data: "{\"foo\":{\"bar\":\"test\"}}",
          valid: true,
        },
        {
          desc: "uncle keyword evaluation is not significant",
          data: "{\"foo\":{\"bar\":\"test\",\"faz\":\"test\"}}",
          valid: false,
        },
      ],
    },
    {
      desc: "in-place applicator siblings, allOf has unevaluated",
      schema: "{\"type\":\"object\",\"allOf\":[{\"properties\":{\"foo\":true},\"unevaluatedProperties\":false}],\"anyOf\":[{\"properties\":{\"bar\":true}}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "base case: both properties present",
          data: "{\"foo\":1,\"bar\":1}",
          valid: false,
        },
        {
          desc: "in place applicator siblings, bar is missing",
          data: "{\"foo\":1}",
          valid: true,
        },
        {
          desc: "in place applicator siblings, foo is missing",
          data: "{\"bar\":1}",
          valid: false,
        },
      ],
    },
    {
      desc: "in-place applicator siblings, anyOf has unevaluated",
      schema: "{\"type\":\"object\",\"allOf\":[{\"properties\":{\"foo\":true}}],\"anyOf\":[{\"properties\":{\"bar\":true},\"unevaluatedProperties\":false}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "base case: both properties present",
          data: "{\"foo\":1,\"bar\":1}",
          valid: false,
        },
        {
          desc: "in place applicator siblings, bar is missing",
          data: "{\"foo\":1}",
          valid: false,
        },
        {
          desc: "in place applicator siblings, foo is missing",
          data: "{\"bar\":1}",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedProperties + single cyclic ref",
      schema: "{\"type\":\"object\",\"properties\":{\"x\":{\"$ref\":\"#\"}},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "Empty is valid", data: "{}", valid: true, },
        { desc: "Single is valid", data: "{\"x\":{}}", valid: true, },
        {
          desc: "Unevaluated on 1st level is invalid",
          data: "{\"x\":{},\"y\":{}}",
          valid: false,
        },
        { desc: "Nested is valid", data: "{\"x\":{\"x\":{}}}", valid: true, },
        {
          desc: "Unevaluated on 2nd level is invalid",
          data: "{\"x\":{\"x\":{},\"y\":{}}}",
          valid: false,
        },
        {
          desc: "Deep nested is valid",
          data: "{\"x\":{\"x\":{\"x\":{}}}}",
          valid: true,
        },
        {
          desc: "Unevaluated on 3rd level is invalid",
          data: "{\"x\":{\"x\":{\"x\":{},\"y\":{}}}}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties + ref inside allOf / oneOf",
      schema: "{\"$defs\":{\"one\":{\"properties\":{\"a\":true}},\"two\":{\"required\":[\"x\"],\"properties\":{\"x\":true}}},\"allOf\":[{\"$ref\":\"#/$defs/one\"},{\"properties\":{\"b\":true}},{\"oneOf\":[{\"$ref\":\"#/$defs/two\"},{\"required\":[\"y\"],\"properties\":{\"y\":true}}]}],\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "Empty is invalid (no x or y)", data: "{}", valid: false, },
        {
          desc: "a and b are invalid (no x or y)",
          data: "{\"a\":1,\"b\":1}",
          valid: false,
        },
        {
          desc: "x and y are invalid",
          data: "{\"x\":1,\"y\":1}",
          valid: false,
        },
        { desc: "a and x are valid", data: "{\"a\":1,\"x\":1}", valid: true, },
        { desc: "a and y are valid", data: "{\"a\":1,\"y\":1}", valid: true, },
        {
          desc: "a and b and x are valid",
          data: "{\"a\":1,\"b\":1,\"x\":1}",
          valid: true,
        },
        {
          desc: "a and b and y are valid",
          data: "{\"a\":1,\"b\":1,\"y\":1}",
          valid: true,
        },
        {
          desc: "a and b and x and y are invalid",
          data: "{\"a\":1,\"b\":1,\"x\":1,\"y\":1}",
          valid: false,
        },
      ],
    },
    {
      desc: "dynamic evaluation inside nested refs",
      schema: "{\"$defs\":{\"one\":{\"oneOf\":[{\"$ref\":\"#/$defs/two\"},{\"required\":[\"b\"],\"properties\":{\"b\":true}},{\"required\":[\"xx\"],\"patternProperties\":{\"x\":true}},{\"required\":[\"all\"],\"unevaluatedProperties\":true}]},\"two\":{\"oneOf\":[{\"required\":[\"c\"],\"properties\":{\"c\":true}},{\"required\":[\"d\"],\"properties\":{\"d\":true}}]}},\"oneOf\":[{\"$ref\":\"#/$defs/one\"},{\"required\":[\"a\"],\"properties\":{\"a\":true}}],\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "Empty is invalid", data: "{}", valid: false, },
        { desc: "a is valid", data: "{\"a\":1}", valid: true, },
        { desc: "b is valid", data: "{\"b\":1}", valid: true, },
        { desc: "c is valid", data: "{\"c\":1}", valid: true, },
        { desc: "d is valid", data: "{\"d\":1}", valid: true, },
        { desc: "a + b is invalid", data: "{\"a\":1,\"b\":1}", valid: false, },
        { desc: "a + c is invalid", data: "{\"a\":1,\"c\":1}", valid: false, },
        { desc: "a + d is invalid", data: "{\"a\":1,\"d\":1}", valid: false, },
        { desc: "b + c is invalid", data: "{\"b\":1,\"c\":1}", valid: false, },
        { desc: "b + d is invalid", data: "{\"b\":1,\"d\":1}", valid: false, },
        { desc: "c + d is invalid", data: "{\"c\":1,\"d\":1}", valid: false, },
        { desc: "xx is valid", data: "{\"xx\":1}", valid: true, },
        {
          desc: "xx + foox is valid",
          data: "{\"xx\":1,\"foox\":1}",
          valid: true,
        },
        {
          desc: "xx + foo is invalid",
          data: "{\"xx\":1,\"foo\":1}",
          valid: false,
        },
        { desc: "xx + a is invalid", data: "{\"xx\":1,\"a\":1}", valid: false, },
        { desc: "xx + b is invalid", data: "{\"xx\":1,\"b\":1}", valid: false, },
        { desc: "xx + c is invalid", data: "{\"xx\":1,\"c\":1}", valid: false, },
        { desc: "xx + d is invalid", data: "{\"xx\":1,\"d\":1}", valid: false, },
        { desc: "all is valid", data: "{\"all\":1}", valid: true, },
        {
          desc: "all + foo is valid",
          data: "{\"all\":1,\"foo\":1}",
          valid: true,
        },
        {
          desc: "all + a is invalid",
          data: "{\"all\":1,\"a\":1}",
          valid: false,
        },
      ],
    },
    {
      desc: "non-object instances are valid",
      schema: "{\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ignores booleans", data: "true", valid: true, },
        { desc: "ignores integers", data: "123", valid: true, },
        { desc: "ignores floats", data: "1.0", valid: true, },
        { desc: "ignores arrays", data: "[]", valid: true, },
        { desc: "ignores strings", data: "\"foo\"", valid: true, },
        { desc: "ignores null", data: "null", valid: true, },
      ],
    },
    {
      desc: "unevaluatedProperties with null valued instance properties",
      schema: "{\"unevaluatedProperties\":{\"type\":\"null\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "allows null valued properties",
          data: "{\"foo\":null}",
          valid: true,
        },
      ],
    },
    {
      desc: "unevaluatedProperties not affected by propertyNames",
      schema: "{\"propertyNames\":{\"maxLength\":1},\"unevaluatedProperties\":{\"type\":\"number\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "allows only number properties",
          data: "{\"a\":1}",
          valid: true,
        },
        {
          desc: "string property is invalid",
          data: "{\"a\":\"b\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties can see annotations from if without then and else",
      schema: "{\"if\":{\"patternProperties\":{\"foo\":{\"type\":\"string\"}}},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid in case if is evaluated",
          data: "{\"foo\":\"a\"}",
          valid: true,
        },
        {
          desc: "invalid in case if is evaluated",
          data: "{\"bar\":\"a\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "dependentSchemas with unevaluatedProperties",
      schema: "{\"properties\":{\"foo2\":{}},\"dependentSchemas\":{\"foo\":{},\"foo2\":{\"properties\":{\"bar\":{}}}},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "unevaluatedProperties doesn't consider dependentSchemas",
          data: "{\"foo\":\"\"}",
          valid: false,
        },
        {
          desc: "unevaluatedProperties doesn't see bar when foo2 is absent",
          data: "{\"bar\":\"\"}",
          valid: false,
        },
        {
          desc: "unevaluatedProperties sees bar when foo2 is present",
          data: "{\"foo2\":\"\",\"bar\":\"\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "Evaluated properties collection needs to consider instance location",
      schema: "{\"properties\":{\"foo\":{\"properties\":{\"bar\":{\"type\":\"string\"}}}},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with an unevaluated property that exists at another location",
          data: "{\"foo\":{\"bar\":\"foo\"},\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "Evaluated properties collection needs to consider instance location with patternProperties",
      schema: "{\"properties\":{\"foo\":{\"patternProperties\":{\"^bar$\":{\"type\":\"string\"}}}},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with only the nested evaluated property",
          data: "{\"foo\":{\"bar\":\"foo\"}}",
          valid: true,
        },
        {
          desc: "with an unevaluated property that exists at another location",
          data: "{\"foo\":{\"bar\":\"foo\"},\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "Evaluated properties collection needs to consider instance location with additionalProperties",
      schema: "{\"properties\":{\"foo\":{\"additionalProperties\":{\"type\":\"string\"}}},\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "with only the nested evaluated property",
          data: "{\"foo\":{\"bar\":\"foo\"}}",
          valid: true,
        },
        {
          desc: "with an unevaluated property that exists at another location",
          data: "{\"foo\":{\"bar\":\"foo\"},\"bar\":\"bar\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "unevaluatedProperties alongside unevaluatedItems",
      schema: "{\"unevaluatedItems\":false,\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "an empty object is valid", data: "{}", valid: true, },
        {
          desc: "an object with a property is invalid",
          data: "{\"foo\":1}",
          valid: false,
        },
      ],
    },
  ])
}
