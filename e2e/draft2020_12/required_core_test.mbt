// Copyright 2026 eprogressing (MoonBit test harness glue, Apache-2.0)
// Embedded JSON Schema Test Suite cases:
// Copyright (c) 2012 Julian Berman (MIT License; see
// licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt and THIRD_PARTY_LICENSES.md)
//
// Auto-generated from json-schema-org/JSON-Schema-Test-Suite (Draft 2020-12).
// Category: Required Draft 2020-12 Core / Reference / Vocabulary / Annotation tests

///|
test "suite/boolean_schema" {
  run_suite_file("boolean_schema.json", [
    {
      desc: "boolean schema 'true'",
      schema: "true",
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
      desc: "boolean schema 'false'",
      schema: "false",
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
  ])
}

///|
test "suite/id" {
  run_suite_file("id.json", [
    {
      desc: "base URI change",
      schema: "{\"$id\":\"http://localhost:1234/\",\"items\":{\"$id\":\"baseUriChange/\",\"items\":{\"$ref\":\"folderInteger.json\"}}}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/baseUriChange/folderInteger.json", "{\"type\":\"integer\"}",
        ),
      ],
      cases: [
        { desc: "base URI change ref valid", data: "[[1]]", valid: true, },
        {
          desc: "base URI change ref invalid",
          data: "[[\"a\"]]",
          valid: false,
        },
      ],
    },
    {
      desc: "base URI change - change folder",
      schema: "{\"$id\":\"http://localhost:1234/scope_change_defs1.json\",\"type\":\"object\",\"properties\":{\"list\":{\"$ref\":\"baseUriChangeFolder/\"}},\"$defs\":{\"baz\":{\"$id\":\"baseUriChangeFolder/\",\"type\":\"array\",\"items\":{\"$ref\":\"folderInteger.json\"}}}}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/baseUriChangeFolder/folderInteger.json", "{\"type\":\"integer\"}",
        ),
      ],
      cases: [
        { desc: "number is valid", data: "{\"list\":[1]}", valid: true, },
        { desc: "string is invalid", data: "{\"list\":[\"a\"]}", valid: false, },
      ],
    },
    {
      desc: "base URI change - change folder in subschema",
      schema: "{\"$id\":\"http://localhost:1234/scope_change_defs2.json\",\"type\":\"object\",\"properties\":{\"list\":{\"$ref\":\"baseUriChangeFolderInSubschema/#/$defs/bar\"}},\"$defs\":{\"baz\":{\"$id\":\"baseUriChangeFolderInSubschema/\",\"$defs\":{\"bar\":{\"type\":\"array\",\"items\":{\"$ref\":\"folderInteger.json\"}}}}}}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/baseUriChangeFolderInSubschema/folderInteger.json",
          "{\"type\":\"integer\"}",
        ),
      ],
      cases: [
        { desc: "number is valid", data: "{\"list\":[1]}", valid: true, },
        { desc: "string is invalid", data: "{\"list\":[\"a\"]}", valid: false, },
      ],
    },
    {
      desc: "refs with relative uris and defs",
      schema: "{\"$id\":\"http://example.com/schema-relative-uri-defs1.json\",\"properties\":{\"foo\":{\"$id\":\"schema-relative-uri-defs2.json\",\"$defs\":{\"inner\":{\"properties\":{\"bar\":{\"type\":\"string\"}}}},\"$ref\":\"#/$defs/inner\"}},\"$ref\":\"schema-relative-uri-defs2.json\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid on inner field",
          data: "{\"foo\":{\"bar\":1},\"bar\":\"a\"}",
          valid: false,
        },
        {
          desc: "invalid on outer field",
          data: "{\"foo\":{\"bar\":\"a\"},\"bar\":1}",
          valid: false,
        },
        {
          desc: "valid on both fields",
          data: "{\"foo\":{\"bar\":\"a\"},\"bar\":\"a\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "relative refs with absolute uris and defs",
      schema: "{\"$id\":\"http://example.com/schema-refs-absolute-uris-defs1.json\",\"properties\":{\"foo\":{\"$id\":\"http://example.com/schema-refs-absolute-uris-defs2.json\",\"$defs\":{\"inner\":{\"properties\":{\"bar\":{\"type\":\"string\"}}}},\"$ref\":\"#/$defs/inner\"}},\"$ref\":\"schema-refs-absolute-uris-defs2.json\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid on inner field",
          data: "{\"foo\":{\"bar\":1},\"bar\":\"a\"}",
          valid: false,
        },
        {
          desc: "invalid on outer field",
          data: "{\"foo\":{\"bar\":\"a\"},\"bar\":1}",
          valid: false,
        },
        {
          desc: "valid on both fields",
          data: "{\"foo\":{\"bar\":\"a\"},\"bar\":\"a\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "$id must be resolved against nearest parent, not just immediate parent",
      schema: "{\"$id\":\"http://example.com/a.json\",\"$defs\":{\"x\":{\"$id\":\"http://example.com/b/c.json\",\"not\":{\"$defs\":{\"y\":{\"$id\":\"d.json\",\"type\":\"number\"}}}}},\"allOf\":[{\"$ref\":\"http://example.com/b/d.json\"}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "number is valid", data: "1", valid: true, },
        { desc: "non-number is invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "order of evaluation: $id and $ref",
      schema: "{\"$comment\":\"$id must be evaluated before $ref to get the proper $ref destination\",\"$id\":\"https://example.com/ref-and-id1/base.json\",\"$ref\":\"int.json\",\"$defs\":{\"bigint\":{\"$comment\":\"canonical uri: https://example.com/ref-and-id1/int.json\",\"$id\":\"int.json\",\"maximum\":10},\"smallint\":{\"$comment\":\"canonical uri: https://example.com/ref-and-id1-int.json\",\"$id\":\"/ref-and-id1-int.json\",\"maximum\":2}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "data is valid against first definition",
          data: "5",
          valid: true,
        },
        {
          desc: "data is invalid against first definition",
          data: "50",
          valid: false,
        },
      ],
    },
    {
      desc: "order of evaluation: $id and $anchor and $ref",
      schema: "{\"$comment\":\"$id must be evaluated before $ref to get the proper $ref destination\",\"$id\":\"https://example.com/ref-and-id2/base.json\",\"$ref\":\"#bigint\",\"$defs\":{\"bigint\":{\"$comment\":\"canonical uri: https://example.com/ref-and-id2/base.json#/$defs/bigint; another valid uri for this location: https://example.com/ref-and-id2/base.json#bigint\",\"$anchor\":\"bigint\",\"maximum\":10},\"smallint\":{\"$comment\":\"canonical uri: https://example.com/ref-and-id2/#/$defs/smallint; another valid uri for this location: https://example.com/ref-and-id2/#bigint\",\"$id\":\"/ref-and-id2/\",\"$anchor\":\"bigint\",\"maximum\":2}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "data is valid against first definition",
          data: "5",
          valid: true,
        },
        {
          desc: "data is invalid against first definition",
          data: "50",
          valid: false,
        },
      ],
    },
    {
      desc: "order of evaluation: $id and $ref on nested schema",
      schema: "{\"$comment\":\"$id must be evaluated before $ref to get the proper $ref destination\",\"$id\":\"https://example.com/ref-and-id3/base.json\",\"$ref\":\"nested/foo.json\",\"$defs\":{\"foo\":{\"$comment\":\"canonical uri: https://example.com/ref-and-id3/nested/foo.json\",\"$id\":\"nested/foo.json\",\"$ref\":\"./bar.json\"},\"bar\":{\"$comment\":\"canonical uri: https://example.com/ref-and-id3/nested/bar.json\",\"$id\":\"nested/bar.json\",\"type\":\"number\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "data is valid against nested sibling",
          data: "5",
          valid: true,
        },
        {
          desc: "data is invalid against nested sibling",
          data: "\"a\"",
          valid: false,
        },
      ],
    },
    {
      desc: "simple URN base URI with $ref via the URN",
      schema: "{\"$comment\":\"URIs do not have to have HTTP(s) schemes\",\"$id\":\"urn:uuid:deadbeef-1234-ffff-ffff-4321feebdaed\",\"minimum\":30,\"properties\":{\"foo\":{\"$ref\":\"urn:uuid:deadbeef-1234-ffff-ffff-4321feebdaed\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid under the URN IDed schema",
          data: "{\"foo\":37}",
          valid: true,
        },
        {
          desc: "invalid under the URN IDed schema",
          data: "{\"foo\":12}",
          valid: false,
        },
      ],
    },
    {
      desc: "simple tag URI base URI with $ref via the tag URI",
      schema: "{\"$comment\":\"URIs do not have to have HTTP(s) schemes\",\"$id\":\"tag:foo.example,2025:bar/baz\",\"minimum\":30,\"properties\":{\"foo\":{\"$ref\":\"tag:foo.example,2025:bar/baz\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid under the tag URI IDed schema",
          data: "{\"foo\":37}",
          valid: true,
        },
        {
          desc: "invalid under the tag URI IDed schema",
          data: "{\"foo\":12}",
          valid: false,
        },
      ],
    },
    {
      desc: "simple base URI using an arbitrary URI scheme with $ref to that URI",
      schema: "{\"$comment\":\"URIs do not have to have HTTP(s) schemes\",\"$id\":\"foo:bar/baz\",\"minimum\":30,\"properties\":{\"foo\":{\"$ref\":\"foo:bar/baz\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid under the arbitrary scheme IDed schema",
          data: "{\"foo\":37}",
          valid: true,
        },
        {
          desc: "invalid under the arbitrary scheme IDed schema",
          data: "{\"foo\":12}",
          valid: false,
        },
      ],
    },
    {
      desc: "simple URN base URI with JSON pointer",
      schema: "{\"$comment\":\"URIs do not have to have HTTP(s) schemes\",\"$id\":\"urn:uuid:deadbeef-1234-00ff-ff00-4321feebdaed\",\"properties\":{\"foo\":{\"$ref\":\"#/$defs/bar\"}},\"$defs\":{\"bar\":{\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "{\"foo\":\"bar\"}", valid: true, },
        { desc: "a non-string is invalid", data: "{\"foo\":12}", valid: false, },
      ],
    },
    {
      desc: "URN base URI with NSS",
      schema: "{\"$comment\":\"RFC 8141 \u{A7}2.2\",\"$id\":\"urn:example:1/406/47452/2\",\"properties\":{\"foo\":{\"$ref\":\"#/$defs/bar\"}},\"$defs\":{\"bar\":{\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "{\"foo\":\"bar\"}", valid: true, },
        { desc: "a non-string is invalid", data: "{\"foo\":12}", valid: false, },
      ],
    },
    {
      desc: "URN base URI with r-component",
      schema: "{\"$comment\":\"RFC 8141 \u{A7}2.3.1\",\"$id\":\"urn:example:foo-bar-baz-qux?+CCResolve:cc=uk\",\"properties\":{\"foo\":{\"$ref\":\"#/$defs/bar\"}},\"$defs\":{\"bar\":{\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "{\"foo\":\"bar\"}", valid: true, },
        { desc: "a non-string is invalid", data: "{\"foo\":12}", valid: false, },
      ],
    },
    {
      desc: "URN base URI with q-component",
      schema: "{\"$comment\":\"RFC 8141 \u{A7}2.3.2\",\"$id\":\"urn:example:weather?=op=map&lat=39.56&lon=-104.85&datetime=1969-07-21T02:56:15Z\",\"properties\":{\"foo\":{\"$ref\":\"#/$defs/bar\"}},\"$defs\":{\"bar\":{\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "{\"foo\":\"bar\"}", valid: true, },
        { desc: "a non-string is invalid", data: "{\"foo\":12}", valid: false, },
      ],
    },
    {
      desc: "URN base URI with URN and JSON pointer ref",
      schema: "{\"$id\":\"urn:uuid:deadbeef-1234-0000-0000-4321feebdaed\",\"properties\":{\"foo\":{\"$ref\":\"urn:uuid:deadbeef-1234-0000-0000-4321feebdaed#/$defs/bar\"}},\"$defs\":{\"bar\":{\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "{\"foo\":\"bar\"}", valid: true, },
        { desc: "a non-string is invalid", data: "{\"foo\":12}", valid: false, },
      ],
    },
    {
      desc: "ref with absolute-path-reference",
      schema: "{\"$id\":\"http://example.com/ref/absref.json\",\"$defs\":{\"a\":{\"$id\":\"http://example.com/ref/absref/foobar.json\",\"type\":\"number\"},\"b\":{\"$id\":\"http://example.com/absref/foobar.json\",\"type\":\"string\"}},\"$ref\":\"/absref/foobar.json\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "\"foo\"", valid: true, },
        { desc: "an integer is invalid", data: "12", valid: false, },
      ],
    },
    {
      desc: "$id with file URI still resolves pointers - *nix",
      schema: "{\"$id\":\"file:///folder/file.json\",\"$defs\":{\"foo\":{\"type\":\"number\"}},\"$ref\":\"#/$defs/foo\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "number is valid", data: "1", valid: true, },
        { desc: "non-number is invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "$id with file URI still resolves pointers - windows",
      schema: "{\"$id\":\"file:///c:/folder/file.json\",\"$defs\":{\"foo\":{\"type\":\"number\"}},\"$ref\":\"#/$defs/foo\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "number is valid", data: "1", valid: true, },
        { desc: "non-number is invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "URN ref with nested pointer ref",
      schema: "{\"$ref\":\"urn:uuid:deadbeef-4321-ffff-ffff-1234feebdaed\",\"$defs\":{\"foo\":{\"$id\":\"urn:uuid:deadbeef-4321-ffff-ffff-1234feebdaed\",\"$defs\":{\"bar\":{\"type\":\"string\"}},\"$ref\":\"#/$defs/bar\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "\"bar\"", valid: true, },
        { desc: "a non-string is invalid", data: "12", valid: false, },
      ],
    },
    {
      desc: "retrieved nested refs resolve relative to their URI not $id",
      schema: "{\"$id\":\"http://localhost:1234/some-id\",\"properties\":{\"name\":{\"$ref\":\"nested/foo-ref-string.json\"}}}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/nested/foo-ref-string.json", "{\"type\":\"object\",\"properties\":{\"foo\":{\"$ref\":\"string.json\"}}}",
        ),
        ("http://localhost:1234/nested/string.json", "{\"type\":\"string\"}"),
      ],
      cases: [
        {
          desc: "number is invalid",
          data: "{\"name\":{\"foo\":1}}",
          valid: false,
        },
        {
          desc: "string is valid",
          data: "{\"name\":{\"foo\":\"a\"}}",
          valid: true,
        },
      ],
    },
    {
      desc: "remote HTTP ref with different $id",
      schema: "{\"$ref\":\"http://localhost:1234/different-id-ref-string.json\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/different-id-ref-string.json", "{\"$id\":\"http://localhost:1234/real-id-ref-string.json\",\"$defs\":{\"bar\":{\"type\":\"string\"}},\"$ref\":\"#/$defs/bar\"}",
        ),
      ],
      cases: [
        { desc: "number is invalid", data: "1", valid: false, },
        { desc: "string is valid", data: "\"foo\"", valid: true, },
      ],
    },
    {
      desc: "remote HTTP ref with different URN $id",
      schema: "{\"$ref\":\"http://localhost:1234/urn-ref-string.json\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/urn-ref-string.json", "{\"$id\":\"urn:uuid:feebdaed-ffff-0000-2020-1200deadbeef\",\"$defs\":{\"bar\":{\"type\":\"string\"}},\"$ref\":\"#/$defs/bar\"}",
        ),
      ],
      cases: [
        { desc: "number is invalid", data: "1", valid: false, },
        { desc: "string is valid", data: "\"foo\"", valid: true, },
      ],
    },
    {
      desc: "remote HTTP ref with nested absolute ref",
      schema: "{\"$ref\":\"http://localhost:1234/nested-absolute-ref-to-string.json\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/nested-absolute-ref-to-string.json", "{\"$defs\":{\"bar\":{\"$id\":\"http://localhost:1234/the-nested-id.json\",\"type\":\"string\"}},\"$ref\":\"http://localhost:1234/the-nested-id.json\"}",
        ),
      ],
      cases: [
        { desc: "number is invalid", data: "1", valid: false, },
        { desc: "string is valid", data: "\"foo\"", valid: true, },
      ],
    },
    {
      desc: "$ref with a parent directory segment",
      schema: "{\"$id\":\"http://example.com/a/b/c.json\",\"$ref\":\"../d.json\",\"$defs\":{\"target\":{\"$id\":\"http://example.com/a/d.json\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "\"foo\"", valid: true, },
        { desc: "a non-string is invalid", data: "1", valid: false, },
      ],
    },
    {
      desc: "$ref with two parent directory segments",
      schema: "{\"$id\":\"http://example.com/a/b/c.json\",\"$ref\":\"../../d.json\",\"$defs\":{\"target\":{\"$id\":\"http://example.com/d.json\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "\"foo\"", valid: true, },
        { desc: "a non-string is invalid", data: "1", valid: false, },
      ],
    },
    {
      desc: "$ref ending in a parent directory segment",
      schema: "{\"$id\":\"http://example.com/a/b/c.json\",\"$ref\":\"x/..\",\"$defs\":{\"target\":{\"$id\":\"http://example.com/a/b/\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "\"foo\"", valid: true, },
        { desc: "a non-string is invalid", data: "1", valid: false, },
      ],
    },
    {
      desc: "$ref ending in a current directory segment",
      schema: "{\"$id\":\"http://example.com/a.json\",\"$ref\":\"x/.\",\"$defs\":{\"target\":{\"$id\":\"http://example.com/x/\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "\"foo\"", valid: true, },
        { desc: "a non-string is invalid", data: "1", valid: false, },
      ],
    },
    {
      desc: "$ref with only a query",
      schema: "{\"$id\":\"http://example.com/a.json?x\",\"$ref\":\"?y\",\"$defs\":{\"target\":{\"$id\":\"http://example.com/a.json?y\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "\"foo\"", valid: true, },
        { desc: "a non-string is invalid", data: "1", valid: false, },
      ],
    },
    {
      desc: "$ref with a network-path reference",
      schema: "{\"$id\":\"http://example.com/a.json\",\"$ref\":\"//other.example.com/b.json\",\"$defs\":{\"target\":{\"$id\":\"http://other.example.com/b.json\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "\"foo\"", valid: true, },
        { desc: "a non-string is invalid", data: "1", valid: false, },
      ],
    },
    {
      desc: "$ref against a base URI with an authority and an empty path",
      schema: "{\"$id\":\"http://example.com\",\"$ref\":\"foo.json\",\"$defs\":{\"target\":{\"$id\":\"http://example.com/foo.json\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "\"foo\"", valid: true, },
        { desc: "a non-string is invalid", data: "1", valid: false, },
      ],
    },
  ])
}

///|
test "suite/anchor" {
  run_suite_file("anchor.json", [
    {
      desc: "Location-independent identifier",
      schema: "{\"$ref\":\"#foo\",\"$defs\":{\"A\":{\"$anchor\":\"foo\",\"type\":\"integer\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "match", data: "1", valid: true, },
        { desc: "mismatch", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "Location-independent identifier with absolute URI",
      schema: "{\"$ref\":\"http://localhost:1234/bar#foo\",\"$defs\":{\"A\":{\"$id\":\"http://localhost:1234/bar\",\"$anchor\":\"foo\",\"type\":\"integer\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "match", data: "1", valid: true, },
        { desc: "mismatch", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "Location-independent identifier with base URI change in subschema",
      schema: "{\"$id\":\"http://localhost:1234/root\",\"$ref\":\"http://localhost:1234/nested.json#foo\",\"$defs\":{\"A\":{\"$id\":\"nested.json\",\"$defs\":{\"B\":{\"$anchor\":\"foo\",\"type\":\"integer\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "match", data: "1", valid: true, },
        { desc: "mismatch", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "same $anchor with different base uri",
      schema: "{\"$id\":\"http://localhost:1234/foobar\",\"$defs\":{\"A\":{\"$id\":\"child1\",\"allOf\":[{\"$id\":\"child2\",\"$anchor\":\"my_anchor\",\"type\":\"number\"},{\"$anchor\":\"my_anchor\",\"type\":\"string\"}]}},\"$ref\":\"child1#my_anchor\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "$ref resolves to /$defs/A/allOf/1",
          data: "\"a\"",
          valid: true,
        },
        {
          desc: "$ref does not resolve to /$defs/A/allOf/0",
          data: "1",
          valid: false,
        },
      ],
    },
    {
      desc: "Reference an anchor with a non-relative URI",
      schema: "{\"$id\":\"https://example.com/schema-with-anchor\",\"allOf\":[{\"$ref\":\"https://example.com/schema-with-anchor#foo\"}],\"$defs\":{\"A\":{\"$anchor\":\"foo\",\"type\":\"integer\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "match", data: "1", valid: true, },
        { desc: "mismatch", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "URN base URI with URN and anchor ref",
      schema: "{\"$id\":\"urn:uuid:deadbeef-1234-ff00-00ff-4321feebdaed\",\"properties\":{\"foo\":{\"$ref\":\"urn:uuid:deadbeef-1234-ff00-00ff-4321feebdaed#something\"}},\"$defs\":{\"bar\":{\"$anchor\":\"something\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a string is valid", data: "{\"foo\":\"bar\"}", valid: true, },
        { desc: "a non-string is invalid", data: "{\"foo\":12}", valid: false, },
      ],
    },
    {
      desc: "anchor within remote ref",
      schema: "{\"$ref\":\"http://localhost:1234/locationIndependentIdentifier.json#foo\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/locationIndependentIdentifier.json", "{\"$defs\":{\"refToInteger\":{\"$ref\":\"#foo\"},\"A\":{\"$anchor\":\"foo\",\"type\":\"integer\"}}}",
        ),
      ],
      cases: [
        { desc: "remote anchor valid", data: "1", valid: true, },
        { desc: "remote anchor invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "Location-independent identifier in remote ref",
      schema: "{\"$ref\":\"http://localhost:1234/locationIndependentIdentifier.json#/$defs/refToInteger\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/locationIndependentIdentifier.json", "{\"$defs\":{\"refToInteger\":{\"$ref\":\"#foo\"},\"A\":{\"$anchor\":\"foo\",\"type\":\"integer\"}}}",
        ),
      ],
      cases: [
        { desc: "integer is valid", data: "1", valid: true, },
        { desc: "string is invalid", data: "\"foo\"", valid: false, },
      ],
    },
    {
      desc: "$ref to $ref finds detached $anchor",
      schema: "{\"$ref\":\"http://localhost:1234/detached-ref.json#/$defs/foo\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/detached-ref.json", "{\"$defs\":{\"foo\":{\"$ref\":\"#detached\"},\"detached\":{\"$anchor\":\"detached\",\"type\":\"integer\"}}}",
        ),
      ],
      cases: [
        { desc: "number is valid", data: "1", valid: true, },
        { desc: "non-number is invalid", data: "\"a\"", valid: false, },
      ],
    },
  ])
}

///|
test "suite/ref" {
  run_suite_file("ref.json", [
    {
      desc: "root pointer ref",
      schema: "{\"properties\":{\"foo\":{\"$ref\":\"#\"}},\"additionalProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "match", data: "{\"foo\":false}", valid: true, },
        {
          desc: "recursive match",
          data: "{\"foo\":{\"foo\":false}}",
          valid: true,
        },
        { desc: "mismatch", data: "{\"bar\":false}", valid: false, },
        {
          desc: "recursive mismatch",
          data: "{\"foo\":{\"bar\":false}}",
          valid: false,
        },
      ],
    },
    {
      desc: "relative pointer ref to object",
      schema: "{\"properties\":{\"foo\":{\"type\":\"integer\"},\"bar\":{\"$ref\":\"#/properties/foo\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "match", data: "{\"bar\":3}", valid: true, },
        { desc: "mismatch", data: "{\"bar\":true}", valid: false, },
      ],
    },
    {
      desc: "relative pointer ref to array",
      schema: "{\"prefixItems\":[{\"type\":\"integer\"},{\"$ref\":\"#/prefixItems/0\"}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "match array", data: "[1,2]", valid: true, },
        { desc: "mismatch array", data: "[1,\"foo\"]", valid: false, },
      ],
    },
    {
      desc: "escaped pointer ref",
      schema: "{\"$defs\":{\"tilde~field\":{\"type\":\"integer\"},\"slash/field\":{\"type\":\"integer\"},\"percent%field\":{\"type\":\"integer\"}},\"properties\":{\"tilde\":{\"$ref\":\"#/$defs/tilde~0field\"},\"slash\":{\"$ref\":\"#/$defs/slash~1field\"},\"percent\":{\"$ref\":\"#/$defs/percent%25field\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "slash invalid", data: "{\"slash\":\"aoeu\"}", valid: false, },
        { desc: "tilde invalid", data: "{\"tilde\":\"aoeu\"}", valid: false, },
        {
          desc: "percent invalid",
          data: "{\"percent\":\"aoeu\"}",
          valid: false,
        },
        { desc: "slash valid", data: "{\"slash\":123}", valid: true, },
        { desc: "tilde valid", data: "{\"tilde\":123}", valid: true, },
        { desc: "percent valid", data: "{\"percent\":123}", valid: true, },
      ],
    },
    {
      desc: "nested refs",
      schema: "{\"$defs\":{\"a\":{\"type\":\"integer\"},\"b\":{\"$ref\":\"#/$defs/a\"},\"c\":{\"$ref\":\"#/$defs/b\"}},\"$ref\":\"#/$defs/c\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "nested ref valid", data: "5", valid: true, },
        { desc: "nested ref invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "ref applies alongside sibling keywords",
      schema: "{\"$defs\":{\"reffed\":{\"type\":\"array\"}},\"properties\":{\"foo\":{\"$ref\":\"#/$defs/reffed\",\"maxItems\":2}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "ref valid, maxItems valid",
          data: "{\"foo\":[]}",
          valid: true,
        },
        {
          desc: "ref valid, maxItems invalid",
          data: "{\"foo\":[1,2,3]}",
          valid: false,
        },
        { desc: "ref invalid", data: "{\"foo\":\"string\"}", valid: false, },
      ],
    },
    {
      desc: "property named $ref that is not a reference",
      schema: "{\"properties\":{\"$ref\":{\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "property named $ref valid",
          data: "{\"$ref\":\"a\"}",
          valid: true,
        },
        {
          desc: "property named $ref invalid",
          data: "{\"$ref\":2}",
          valid: false,
        },
      ],
    },
    {
      desc: "property named $ref, containing an actual $ref",
      schema: "{\"properties\":{\"$ref\":{\"$ref\":\"#/$defs/is-string\"}},\"$defs\":{\"is-string\":{\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "property named $ref valid",
          data: "{\"$ref\":\"a\"}",
          valid: true,
        },
        {
          desc: "property named $ref invalid",
          data: "{\"$ref\":2}",
          valid: false,
        },
      ],
    },
    {
      desc: "naive replacement of $ref with its destination is not correct",
      schema: "{\"$defs\":{\"a_string\":{\"type\":\"string\"}},\"enum\":[{\"$ref\":\"#/$defs/a_string\"}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "do not evaluate the $ref inside the enum, matching any string",
          data: "\"this is a string\"",
          valid: false,
        },
        {
          desc: "do not evaluate the $ref inside the enum, definition exact match",
          data: "{\"type\":\"string\"}",
          valid: false,
        },
        {
          desc: "match the enum exactly",
          data: "{\"$ref\":\"#/$defs/a_string\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "$ref to boolean schema true",
      schema: "{\"$ref\":\"#/$defs/bool\",\"$defs\":{\"bool\":true}}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is valid", data: "\"foo\"", valid: true, }],
    },
    {
      desc: "$ref to boolean schema false",
      schema: "{\"$ref\":\"#/$defs/bool\",\"$defs\":{\"bool\":false}}",
      format_assertion: false,
      remotes: [],
      cases: [{ desc: "any value is invalid", data: "\"foo\"", valid: false, }],
    },
    {
      desc: "Recursive references between schemas",
      schema: "{\"$ref\":\"http://localhost:1234/tree\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/tree", "{\"description\":\"tree of nodes\",\"type\":\"object\",\"properties\":{\"meta\":{\"type\":\"string\"},\"nodes\":{\"type\":\"array\",\"items\":{\"$ref\":\"node\"}}}}",
        ),
        (
          "http://localhost:1234/node", "{\"description\":\"node\",\"type\":\"object\",\"properties\":{\"value\":{\"type\":\"number\"},\"subtree\":{\"$ref\":\"tree\"}}}",
        ),
      ],
      cases: [
        {
          desc: "valid tree",
          data: "{\"meta\":\"root\",\"nodes\":[{\"value\":1,\"subtree\":{\"meta\":\"child\",\"nodes\":[{\"value\":1.1},{\"value\":1.2}]}},{\"value\":2,\"subtree\":{\"meta\":\"child\",\"nodes\":[{\"value\":2.1},{\"value\":2.2}]}}]}",
          valid: true,
        },
        {
          desc: "invalid tree",
          data: "{\"meta\":\"root\",\"nodes\":[{\"value\":1,\"subtree\":{\"meta\":\"child\",\"nodes\":[{\"value\":\"string is invalid\"},{\"value\":1.2}]}},{\"value\":2,\"subtree\":{\"meta\":\"child\",\"nodes\":[{\"value\":2.1},{\"value\":2.2}]}}]}",
          valid: false,
        },
      ],
    },
    {
      desc: "refs with quote",
      schema: "{\"properties\":{\"foo\\\"bar\":{\"$ref\":\"#/$defs/foo%22bar\"}},\"$defs\":{\"foo\\\"bar\":{\"type\":\"number\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "object with numbers is valid",
          data: "{\"foo\\\"bar\":1}",
          valid: true,
        },
        {
          desc: "object with strings is invalid",
          data: "{\"foo\\\"bar\":\"1\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "ref creates new scope when adjacent to keywords",
      schema: "{\"$defs\":{\"A\":{\"unevaluatedProperties\":false}},\"properties\":{\"prop1\":{\"type\":\"string\"}},\"$ref\":\"#/$defs/A\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "referenced subschema doesn't see annotations from properties",
          data: "{\"prop1\":\"match\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "ref to if",
      schema: "{\"allOf\":[{\"$ref\":\"#/if\"}],\"if\":{\"type\":\"integer\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a non-integer is invalid due to the $ref",
          data: "\"foo\"",
          valid: false,
        },
        { desc: "an integer is valid", data: "12", valid: true, },
      ],
    },
    {
      desc: "ref to then",
      schema: "{\"allOf\":[{\"$ref\":\"#/then\"}],\"then\":{\"type\":\"integer\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a non-integer is invalid due to the $ref",
          data: "\"foo\"",
          valid: false,
        },
        { desc: "an integer is valid", data: "12", valid: true, },
      ],
    },
    {
      desc: "ref to else",
      schema: "{\"allOf\":[{\"$ref\":\"#/else\"}],\"else\":{\"type\":\"integer\"}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a non-integer is invalid due to the $ref",
          data: "\"foo\"",
          valid: false,
        },
        { desc: "an integer is valid", data: "12", valid: true, },
      ],
    },
    {
      desc: "empty tokens in $ref json-pointer",
      schema: "{\"$defs\":{\"\":{\"$defs\":{\"\":{\"type\":\"number\"}}}},\"allOf\":[{\"$ref\":\"#/$defs//$defs/\"}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "number is valid", data: "1", valid: true, },
        { desc: "non-number is invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "remote ref",
      schema: "{\"$ref\":\"http://localhost:1234/integer.json\"}",
      format_assertion: false,
      remotes: [
        ("http://localhost:1234/integer.json", "{\"type\":\"integer\"}"),
      ],
      cases: [
        { desc: "remote ref valid", data: "1", valid: true, },
        { desc: "remote ref invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "fragment within remote ref",
      schema: "{\"$ref\":\"http://localhost:1234/subSchemas.json#/$defs/integer\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/subSchemas.json", "{\"$defs\":{\"integer\":{\"type\":\"integer\"}}}",
        ),
      ],
      cases: [
        { desc: "remote fragment valid", data: "1", valid: true, },
        { desc: "remote fragment invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "ref within remote ref",
      schema: "{\"$ref\":\"http://localhost:1234/subSchemas.json#/$defs/refToInteger\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/subSchemas.json", "{\"$defs\":{\"integer\":{\"type\":\"integer\"},\"refToInteger\":{\"$ref\":\"#/$defs/integer\"}}}",
        ),
      ],
      cases: [
        { desc: "ref within ref valid", data: "1", valid: true, },
        { desc: "ref within ref invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "root ref in remote ref",
      schema: "{\"type\":\"object\",\"properties\":{\"name\":{\"$ref\":\"http://localhost:1234/name-defs.json#/$defs/orNull\"}}}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/name-defs.json", "{\"$defs\":{\"orNull\":{\"anyOf\":[{\"type\":\"null\"},{\"$ref\":\"#\"}]}},\"type\":\"string\"}",
        ),
      ],
      cases: [
        { desc: "string is valid", data: "{\"name\":\"foo\"}", valid: true, },
        { desc: "null is valid", data: "{\"name\":null}", valid: true, },
        {
          desc: "object is invalid",
          data: "{\"name\":{\"name\":null}}",
          valid: false,
        },
      ],
    },
    {
      desc: "remote ref with ref to defs",
      schema: "{\"$ref\":\"http://localhost:1234/ref-and-defs.json\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/ref-and-defs.json", "{\"$defs\":{\"inner\":{\"properties\":{\"bar\":{\"type\":\"string\"}}}},\"$ref\":\"#/$defs/inner\"}",
        ),
      ],
      cases: [
        { desc: "invalid", data: "{\"bar\":1}", valid: false, },
        { desc: "valid", data: "{\"bar\":\"a\"}", valid: true, },
      ],
    },
  ])
}

///|
test "suite/dynamicRef" {
  run_suite_file("dynamicRef.json", [
    {
      desc: "A $dynamicRef to a $dynamicAnchor in the same schema resource behaves like a normal $ref to an $anchor (2020)",
      schema: "{\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#items\"},\"$defs\":{\"foo\":{\"$dynamicAnchor\":\"items\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "An array of strings is valid",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "An array containing non-strings is invalid",
          data: "[\"foo\",42]",
          valid: false,
        },
      ],
    },
    {
      desc: "A $dynamicRef resolves to the first $dynamicAnchor still in scope that is encountered when the schema is evaluated (2020)",
      schema: "{\"$id\":\"https://test.json-schema.org/typical-dynamic-resolution/root\",\"$ref\":\"list\",\"$defs\":{\"foo\":{\"$dynamicAnchor\":\"items\",\"type\":\"string\"},\"list\":{\"$id\":\"list\",\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#items\"},\"$defs\":{\"items\":{\"$comment\":\"This is only needed to satisfy the bookending requirement\",\"$dynamicAnchor\":\"items\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "An array of strings is valid",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "An array containing non-strings is invalid",
          data: "[\"foo\",42]",
          valid: false,
        },
      ],
    },
    {
      desc: "A $dynamicRef with intermediate scopes that don't include a matching $dynamicAnchor does not affect dynamic scope resolution (2020)",
      schema: "{\"$id\":\"https://test.json-schema.org/dynamic-resolution-with-intermediate-scopes/root\",\"$ref\":\"intermediate-scope\",\"$defs\":{\"foo\":{\"$dynamicAnchor\":\"items\",\"type\":\"string\"},\"intermediate-scope\":{\"$id\":\"intermediate-scope\",\"$ref\":\"list\"},\"list\":{\"$id\":\"list\",\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#items\"},\"$defs\":{\"items\":{\"$comment\":\"This is only needed to satisfy the bookending requirement\",\"$dynamicAnchor\":\"items\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "An array of strings is valid",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "An array containing non-strings is invalid",
          data: "[\"foo\",42]",
          valid: false,
        },
      ],
    },
    {
      desc: "An $anchor with the same name as a $dynamicAnchor is not used for dynamic scope resolution (2020)",
      schema: "{\"$id\":\"https://test.json-schema.org/dynamic-resolution-ignores-anchors/root\",\"$ref\":\"list\",\"$defs\":{\"foo\":{\"$anchor\":\"items\",\"type\":\"string\"},\"list\":{\"$id\":\"list\",\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#items\"},\"$defs\":{\"items\":{\"$comment\":\"This is only needed to satisfy the bookending requirement\",\"$dynamicAnchor\":\"items\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "Any array is valid", data: "[\"foo\",42]", valid: true, },
      ],
    },
    {
      desc: "after leaving a dynamic scope, it is not used by a $dynamicRef (2020)",
      schema: "{\"$id\":\"https://test.json-schema.org/dynamic-ref-leaving-dynamic-scope/main\",\"if\":{\"$id\":\"first_scope\",\"$defs\":{\"thingy\":{\"$comment\":\"this is first_scope#thingy\",\"$dynamicAnchor\":\"thingy\",\"type\":\"number\"}}},\"then\":{\"$id\":\"second_scope\",\"$ref\":\"start\",\"$defs\":{\"thingy\":{\"$comment\":\"this is second_scope#thingy, the final destination of the $dynamicRef\",\"$dynamicAnchor\":\"thingy\",\"type\":\"null\"}}},\"$defs\":{\"start\":{\"$comment\":\"this is the landing spot from $ref\",\"$id\":\"start\",\"$dynamicRef\":\"inner_scope#thingy\"},\"thingy\":{\"$comment\":\"this is the first stop for the $dynamicRef\",\"$id\":\"inner_scope\",\"$dynamicAnchor\":\"thingy\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "string matches /$defs/thingy, but the $dynamicRef does not stop here",
          data: "\"a string\"",
          valid: false,
        },
        {
          desc: "first_scope is not in dynamic scope for the $dynamicRef",
          data: "42",
          valid: false,
        },
        {
          desc: "/then/$defs/thingy is the final stop for the $dynamicRef",
          data: "null",
          valid: true,
        },
      ],
    },
    {
      desc: "strict-tree schema, guards against misspelled properties (2020)",
      schema: "{\"$id\":\"http://localhost:1234/strict-tree.json\",\"$dynamicAnchor\":\"node\",\"$ref\":\"tree.json\",\"unevaluatedProperties\":false}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/tree.json", "{\"description\":\"tree schema, extensible\",\"$dynamicAnchor\":\"node\",\"type\":\"object\",\"properties\":{\"data\":true,\"children\":{\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#node\"}}}}",
        ),
      ],
      cases: [
        {
          desc: "instance with misspelled field",
          data: "{\"children\":[{\"daat\":1}]}",
          valid: false,
        },
        {
          desc: "instance with correct field",
          data: "{\"children\":[{\"data\":1}]}",
          valid: true,
        },
      ],
    },
    {
      desc: "tests for implementation dynamic anchor and reference link (2020)",
      schema: "{\"$id\":\"http://localhost:1234/strict-extendible.json\",\"$ref\":\"extendible-dynamic-ref.json\",\"$defs\":{\"elements\":{\"$dynamicAnchor\":\"elements\",\"properties\":{\"a\":true},\"required\":[\"a\"],\"additionalProperties\":false}}}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/extendible-dynamic-ref.json", "{\"description\":\"extendible array\",\"type\":\"object\",\"properties\":{\"elements\":{\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#elements\"}}},\"required\":[\"elements\"],\"additionalProperties\":false,\"$defs\":{\"elements\":{\"$dynamicAnchor\":\"elements\"}}}",
        ),
      ],
      cases: [
        { desc: "incorrect parent schema", data: "{\"a\":true}", valid: false, },
        {
          desc: "incorrect extended schema",
          data: "{\"elements\":[{\"b\":1}]}",
          valid: false,
        },
        {
          desc: "correct extended schema",
          data: "{\"elements\":[{\"a\":1}]}",
          valid: true,
        },
      ],
    },
    {
      desc: "$ref and $dynamicAnchor are independent of order - $defs first (2020)",
      schema: "{\"$id\":\"http://localhost:1234/strict-extendible-allof-defs-first.json\",\"allOf\":[{\"$ref\":\"extendible-dynamic-ref.json\"},{\"$defs\":{\"elements\":{\"$dynamicAnchor\":\"elements\",\"properties\":{\"a\":true},\"required\":[\"a\"],\"additionalProperties\":false}}}]}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/extendible-dynamic-ref.json", "{\"description\":\"extendible array\",\"type\":\"object\",\"properties\":{\"elements\":{\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#elements\"}}},\"required\":[\"elements\"],\"additionalProperties\":false,\"$defs\":{\"elements\":{\"$dynamicAnchor\":\"elements\"}}}",
        ),
      ],
      cases: [
        { desc: "incorrect parent schema", data: "{\"a\":true}", valid: false, },
        {
          desc: "incorrect extended schema",
          data: "{\"elements\":[{\"b\":1}]}",
          valid: false,
        },
        {
          desc: "correct extended schema",
          data: "{\"elements\":[{\"a\":1}]}",
          valid: true,
        },
      ],
    },
    {
      desc: "$ref and $dynamicAnchor are independent of order - $ref first (2020)",
      schema: "{\"$id\":\"http://localhost:1234/strict-extendible-allof-ref-first.json\",\"allOf\":[{\"$defs\":{\"elements\":{\"$dynamicAnchor\":\"elements\",\"properties\":{\"a\":true},\"required\":[\"a\"],\"additionalProperties\":false}}},{\"$ref\":\"extendible-dynamic-ref.json\"}]}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/extendible-dynamic-ref.json", "{\"description\":\"extendible array\",\"type\":\"object\",\"properties\":{\"elements\":{\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#elements\"}}},\"required\":[\"elements\"],\"additionalProperties\":false,\"$defs\":{\"elements\":{\"$dynamicAnchor\":\"elements\"}}}",
        ),
      ],
      cases: [
        { desc: "incorrect parent schema", data: "{\"a\":true}", valid: false, },
        {
          desc: "incorrect extended schema",
          data: "{\"elements\":[{\"b\":1}]}",
          valid: false,
        },
        {
          desc: "correct extended schema",
          data: "{\"elements\":[{\"a\":1}]}",
          valid: true,
        },
      ],
    },
    {
      desc: "$ref to $dynamicRef finds detached $dynamicAnchor (2020)",
      schema: "{\"$ref\":\"http://localhost:1234/detached-dynamicref.json#/$defs/foo\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/detached-dynamicref.json", "{\"$defs\":{\"foo\":{\"$dynamicRef\":\"#detached\"},\"detached\":{\"$dynamicAnchor\":\"detached\",\"type\":\"integer\"}}}",
        ),
      ],
      cases: [
        { desc: "number is valid", data: "1", valid: true, },
        { desc: "non-number is invalid", data: "\"a\"", valid: false, },
      ],
    },
    {
      desc: "$dynamicRef skips over intermediate resources - direct reference (2020)",
      schema: "{\"$id\":\"https://test.json-schema.org/dynamic-ref-skips-intermediate-resource/main\",\"type\":\"object\",\"properties\":{\"bar-item\":{\"$ref\":\"item\"}},\"$defs\":{\"bar\":{\"$id\":\"bar\",\"type\":\"array\",\"items\":{\"$ref\":\"item\"},\"$defs\":{\"item\":{\"$id\":\"item\",\"type\":\"object\",\"properties\":{\"content\":{\"$dynamicRef\":\"#content\"}},\"$defs\":{\"defaultContent\":{\"$dynamicAnchor\":\"content\",\"type\":\"integer\"}}},\"content\":{\"$dynamicAnchor\":\"content\",\"type\":\"string\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "integer property passes",
          data: "{\"bar-item\":{\"content\":42}}",
          valid: true,
        },
        {
          desc: "string property fails",
          data: "{\"bar-item\":{\"content\":\"value\"}}",
          valid: false,
        },
      ],
    },
    {
      desc: "$dynamicRef avoids the root of each schema, but scopes are still registered (2020)",
      schema: "{\"$id\":\"https://test.json-schema.org/dynamic-ref-avoids-root-of-each-schema/base\",\"$ref\":\"first#/$defs/stuff\",\"$defs\":{\"first\":{\"$id\":\"first\",\"$defs\":{\"stuff\":{\"$ref\":\"second#/$defs/stuff\"},\"length\":{\"$comment\":\"unused, because there is no $dynamicAnchor here\",\"maxLength\":1}}},\"second\":{\"$id\":\"second\",\"$defs\":{\"stuff\":{\"$ref\":\"third#/$defs/stuff\"},\"length\":{\"$dynamicAnchor\":\"length\",\"maxLength\":2}}},\"third\":{\"$id\":\"third\",\"$defs\":{\"stuff\":{\"$dynamicRef\":\"#length\"},\"length\":{\"$dynamicAnchor\":\"length\",\"maxLength\":3}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "data is sufficient for schema at second#/$defs/length",
          data: "\"hi\"",
          valid: true,
        },
        {
          desc: "data is not sufficient for schema at second#/$defs/length",
          data: "\"hey\"",
          valid: false,
        },
      ],
    },
    {
      desc: "A $dynamicRef to an $anchor in the same schema resource behaves like a normal $ref to an $anchor",
      schema: "{\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#items\"},\"$defs\":{\"foo\":{\"$anchor\":\"items\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "An array of strings is valid",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "An array containing non-strings is invalid",
          data: "[\"foo\",42]",
          valid: false,
        },
      ],
    },
    {
      desc: "A $ref to a $dynamicAnchor in the same schema resource behaves like a normal $ref to an $anchor",
      schema: "{\"type\":\"array\",\"items\":{\"$ref\":\"#items\"},\"$defs\":{\"foo\":{\"$dynamicAnchor\":\"items\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "An array of strings is valid",
          data: "[\"foo\",\"bar\"]",
          valid: true,
        },
        {
          desc: "An array containing non-strings is invalid",
          data: "[\"foo\",42]",
          valid: false,
        },
      ],
    },
    {
      desc: "A $ref to a $dynamicAnchor ignores a $dynamicAnchor of the same name in the dynamic scope",
      schema: "{\"$id\":\"https://test.json-schema.org/ref-to-dynamic-anchor-is-static/root\",\"$ref\":\"inner#item\",\"$defs\":{\"outer\":{\"$dynamicAnchor\":\"item\",\"type\":\"null\"},\"inner\":{\"$id\":\"inner\",\"$dynamicAnchor\":\"item\",\"type\":\"string\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "A string is valid", data: "\"a string\"", valid: true, },
        { desc: "Null is invalid", data: "null", valid: false, },
      ],
    },
    {
      desc: "A $dynamicRef without anchor in fragment behaves identical to $ref",
      schema: "{\"$id\":\"https://test.json-schema.org/dynamicRef-without-anchor/root\",\"$ref\":\"list\",\"$defs\":{\"foo\":{\"$dynamicAnchor\":\"items\",\"type\":\"string\"},\"list\":{\"$id\":\"list\",\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#/$defs/items\"},\"$defs\":{\"items\":{\"$comment\":\"This is only needed to satisfy the bookending requirement\",\"$dynamicAnchor\":\"items\",\"type\":\"number\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "An array of strings is invalid",
          data: "[\"foo\",\"bar\"]",
          valid: false,
        },
        { desc: "An array of numbers is valid", data: "[24,42]", valid: true, },
      ],
    },
    {
      desc: "A $dynamicRef without a matching $dynamicAnchor in the same schema resource behaves like a normal $ref to $anchor",
      schema: "{\"$id\":\"https://test.json-schema.org/dynamic-resolution-without-bookend/root\",\"$ref\":\"list\",\"$defs\":{\"foo\":{\"$dynamicAnchor\":\"items\",\"type\":\"string\"},\"list\":{\"$id\":\"list\",\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#items\"},\"$defs\":{\"items\":{\"$comment\":\"This is only needed to give the reference somewhere to resolve to when it behaves like $ref\",\"$anchor\":\"items\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "Any array is valid", data: "[\"foo\",42]", valid: true, },
      ],
    },
    {
      desc: "A $dynamicRef with a non-matching $dynamicAnchor in the same schema resource behaves like a normal $ref to $anchor",
      schema: "{\"$id\":\"https://test.json-schema.org/unmatched-dynamic-anchor/root\",\"$ref\":\"list\",\"$defs\":{\"foo\":{\"$dynamicAnchor\":\"items\",\"type\":\"string\"},\"list\":{\"$id\":\"list\",\"type\":\"array\",\"items\":{\"$dynamicRef\":\"#items\"},\"$defs\":{\"items\":{\"$comment\":\"This is only needed to give the reference somewhere to resolve to when it behaves like $ref\",\"$anchor\":\"items\",\"$dynamicAnchor\":\"foo\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "Any array is valid", data: "[\"foo\",42]", valid: true, },
      ],
    },
    {
      desc: "A $dynamicRef that initially resolves to a schema with a matching $dynamicAnchor resolves to the first $dynamicAnchor in the dynamic scope",
      schema: "{\"$id\":\"https://test.json-schema.org/relative-dynamic-reference/root\",\"$dynamicAnchor\":\"meta\",\"type\":\"object\",\"properties\":{\"foo\":{\"const\":\"pass\"}},\"$ref\":\"extended\",\"$defs\":{\"extended\":{\"$id\":\"extended\",\"$dynamicAnchor\":\"meta\",\"type\":\"object\",\"properties\":{\"bar\":{\"$ref\":\"bar\"}}},\"bar\":{\"$id\":\"bar\",\"type\":\"object\",\"properties\":{\"baz\":{\"$dynamicRef\":\"extended#meta\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "The recursive part is valid against the root",
          data: "{\"foo\":\"pass\",\"bar\":{\"baz\":{\"foo\":\"pass\"}}}",
          valid: true,
        },
        {
          desc: "The recursive part is not valid against the root",
          data: "{\"foo\":\"pass\",\"bar\":{\"baz\":{\"foo\":\"fail\"}}}",
          valid: false,
        },
      ],
    },
    {
      desc: "A $dynamicRef that initially resolves to a schema without a matching $dynamicAnchor behaves like a normal $ref to $anchor",
      schema: "{\"$id\":\"https://test.json-schema.org/relative-dynamic-reference-without-bookend/root\",\"$dynamicAnchor\":\"meta\",\"type\":\"object\",\"properties\":{\"foo\":{\"const\":\"pass\"}},\"$ref\":\"extended\",\"$defs\":{\"extended\":{\"$id\":\"extended\",\"$anchor\":\"meta\",\"type\":\"object\",\"properties\":{\"bar\":{\"$ref\":\"bar\"}}},\"bar\":{\"$id\":\"bar\",\"type\":\"object\",\"properties\":{\"baz\":{\"$dynamicRef\":\"extended#meta\"}}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "The recursive part doesn't need to validate against the root",
          data: "{\"foo\":\"pass\",\"bar\":{\"baz\":{\"foo\":\"fail\"}}}",
          valid: true,
        },
      ],
    },
    {
      desc: "multiple dynamic paths to the $dynamicRef keyword (2020)",
      schema: "{\"$id\":\"https://test.json-schema.org/dynamic-ref-with-multiple-paths/main\",\"if\":{\"properties\":{\"kindOfList\":{\"const\":\"numbers\"}},\"required\":[\"kindOfList\"]},\"then\":{\"$ref\":\"numberList\"},\"else\":{\"$ref\":\"stringList\"},\"$defs\":{\"genericList\":{\"$id\":\"genericList\",\"properties\":{\"list\":{\"items\":{\"$dynamicRef\":\"#itemType\"}}},\"$defs\":{\"defaultItemType\":{\"$comment\":\"Only needed to satisfy bookending requirement\",\"$dynamicAnchor\":\"itemType\"}}},\"numberList\":{\"$id\":\"numberList\",\"$defs\":{\"itemType\":{\"$dynamicAnchor\":\"itemType\",\"type\":\"number\"}},\"$ref\":\"genericList\"},\"stringList\":{\"$id\":\"stringList\",\"$defs\":{\"itemType\":{\"$dynamicAnchor\":\"itemType\",\"type\":\"string\"}},\"$ref\":\"genericList\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "number list with number values",
          data: "{\"kindOfList\":\"numbers\",\"list\":[1.1]}",
          valid: true,
        },
        {
          desc: "number list with string values",
          data: "{\"kindOfList\":\"numbers\",\"list\":[\"foo\"]}",
          valid: false,
        },
        {
          desc: "string list with number values",
          data: "{\"kindOfList\":\"strings\",\"list\":[1.1]}",
          valid: false,
        },
        {
          desc: "string list with string values",
          data: "{\"kindOfList\":\"strings\",\"list\":[\"foo\"]}",
          valid: true,
        },
      ],
    },
    {
      desc: "$dynamicRef points to a boolean schema",
      schema: "{\"$defs\":{\"true\":true,\"false\":false},\"properties\":{\"true\":{\"$dynamicRef\":\"#/$defs/true\"},\"false\":{\"$dynamicRef\":\"#/$defs/false\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "follow $dynamicRef to a true schema",
          data: "{\"true\":1}",
          valid: true,
        },
        {
          desc: "follow $dynamicRef to a false schema",
          data: "{\"false\":1}",
          valid: false,
        },
      ],
    },
    {
      desc: "$dynamicRef alongside $ref (2020)",
      schema: "{\"$ref\":\"#/$defs/integer\",\"$dynamicRef\":\"#atLeastFive\",\"$defs\":{\"integer\":{\"type\":\"integer\"},\"atLeastFive\":{\"$dynamicAnchor\":\"atLeastFive\",\"minimum\":5}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "a value valid against both is valid", data: "6", valid: true, },
        {
          desc: "a value valid only against $ref is invalid",
          data: "1",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/infinite-loop-detection" {
  run_suite_file("infinite-loop-detection.json", [
    {
      desc: "evaluating the same schema location against the same data location twice is not a sign of an infinite loop",
      schema: "{\"$defs\":{\"int\":{\"type\":\"integer\"}},\"allOf\":[{\"properties\":{\"foo\":{\"$ref\":\"#/$defs/int\"}}},{\"additionalProperties\":{\"$ref\":\"#/$defs/int\"}}]}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "passing case", data: "{\"foo\":1}", valid: true, },
        { desc: "failing case", data: "{\"foo\":\"a string\"}", valid: false, },
      ],
    },
  ])
}

///|
test "suite/vocabulary" {
  run_suite_file("vocabulary.json", [
    {
      desc: "schema that uses custom metaschema with no validation vocabulary",
      schema: "{\"$schema\":\"http://localhost:1234/draft2020-12/metaschema-no-validation.json\",\"properties\":{\"badProperty\":false,\"numberProperty\":{\"minimum\":10}}}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/draft2020-12/metaschema-no-validation.json", "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$id\":\"http://localhost:1234/draft2020-12/metaschema-no-validation.json\",\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true,\"https://json-schema.org/draft/2020-12/vocab/applicator\":true},\"$dynamicAnchor\":\"meta\",\"allOf\":[{\"$ref\":\"https://json-schema.org/draft/2020-12/meta/applicator\"},{\"$ref\":\"https://json-schema.org/draft/2020-12/meta/core\"}]}",
        ),
      ],
      cases: [
        {
          desc: "applicator vocabulary still works",
          data: "{\"badProperty\":\"this property should not exist\"}",
          valid: false,
        },
        {
          desc: "no validation: valid number",
          data: "{\"numberProperty\":20}",
          valid: true,
        },
        {
          desc: "no validation: invalid number, but it still validates",
          data: "{\"numberProperty\":1}",
          valid: true,
        },
      ],
    },
    {
      desc: "ignore unrecognized optional vocabulary (dynamic anchor)",
      schema: "{\"$schema\":\"http://localhost:1234/draft2020-12/metaschema-optional-vocabulary.json\",\"type\":\"number\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/draft2020-12/metaschema-optional-vocabulary.json",
          "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$id\":\"http://localhost:1234/draft2020-12/metaschema-optional-vocabulary.json\",\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true,\"https://json-schema.org/draft/2020-12/vocab/validation\":true,\"http://localhost:1234/draft/2020-12/vocab/custom\":false},\"$dynamicAnchor\":\"meta\",\"allOf\":[{\"$ref\":\"https://json-schema.org/draft/2020-12/meta/validation\"},{\"$ref\":\"https://json-schema.org/draft/2020-12/meta/core\"}]}",
        ),
      ],
      cases: [
        { desc: "string value", data: "\"foobar\"", valid: false, },
        { desc: "number value", data: "20", valid: true, },
      ],
    },
  ])
}

///|
test "suite/default" {
  run_suite_file("default.json", [
    {
      desc: "invalid type for default",
      schema: "{\"properties\":{\"foo\":{\"type\":\"integer\",\"default\":[]}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid when property is specified",
          data: "{\"foo\":13}",
          valid: true,
        },
        {
          desc: "still valid when the invalid default is used",
          data: "{}",
          valid: true,
        },
      ],
    },
    {
      desc: "invalid string value for default",
      schema: "{\"properties\":{\"bar\":{\"type\":\"string\",\"minLength\":4,\"default\":\"bad\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid when property is specified",
          data: "{\"bar\":\"good\"}",
          valid: true,
        },
        {
          desc: "still valid when the invalid default is used",
          data: "{}",
          valid: true,
        },
      ],
    },
    {
      desc: "the default keyword does not do anything if the property is missing",
      schema: "{\"type\":\"object\",\"properties\":{\"alpha\":{\"type\":\"number\",\"maximum\":3,\"default\":5}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "an explicit property value is checked against maximum (passing)",
          data: "{\"alpha\":1}",
          valid: true,
        },
        {
          desc: "an explicit property value is checked against maximum (failing)",
          data: "{\"alpha\":5}",
          valid: false,
        },
        {
          desc: "missing properties are not filled in with the default",
          data: "{}",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/content" {
  run_suite_file("content.json", [
    {
      desc: "validation of string-encoded content based on media type",
      schema: "{\"contentMediaType\":\"application/json\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a valid JSON document",
          data: "\"{\\\"foo\\\": \\\"bar\\\"}\"",
          valid: true,
        },
        {
          desc: "an invalid JSON document; validates true",
          data: "\"{:}\"",
          valid: true,
        },
        { desc: "ignores non-strings", data: "100", valid: true, },
      ],
    },
    {
      desc: "validation of binary string-encoding",
      schema: "{\"contentEncoding\":\"base64\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a valid base64 string",
          data: "\"eyJmb28iOiAiYmFyIn0K\"",
          valid: true,
        },
        {
          desc: "an invalid base64 string (% is not a valid character); validates true",
          data: "\"eyJmb28iOi%iYmFyIn0K\"",
          valid: true,
        },
        { desc: "ignores non-strings", data: "100", valid: true, },
      ],
    },
    {
      desc: "validation of binary-encoded media type documents",
      schema: "{\"contentMediaType\":\"application/json\",\"contentEncoding\":\"base64\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a valid base64-encoded JSON document",
          data: "\"eyJmb28iOiAiYmFyIn0K\"",
          valid: true,
        },
        {
          desc: "a validly-encoded invalid JSON document; validates true",
          data: "\"ezp9Cg==\"",
          valid: true,
        },
        {
          desc: "an invalid base64 string that is valid JSON; validates true",
          data: "\"{}\"",
          valid: true,
        },
        { desc: "ignores non-strings", data: "100", valid: true, },
      ],
    },
    {
      desc: "validation of binary-encoded media type documents with schema",
      schema: "{\"contentMediaType\":\"application/json\",\"contentEncoding\":\"base64\",\"contentSchema\":{\"type\":\"object\",\"required\":[\"foo\"],\"properties\":{\"foo\":{\"type\":\"string\"}}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a valid base64-encoded JSON document",
          data: "\"eyJmb28iOiAiYmFyIn0K\"",
          valid: true,
        },
        {
          desc: "another valid base64-encoded JSON document",
          data: "\"eyJib28iOiAyMCwgImZvbyI6ICJiYXoifQ==\"",
          valid: true,
        },
        {
          desc: "an invalid base64-encoded JSON document; validates true",
          data: "\"eyJib28iOiAyMH0=\"",
          valid: true,
        },
        {
          desc: "an empty object as a base64-encoded JSON document; validates true",
          data: "\"e30=\"",
          valid: true,
        },
        {
          desc: "an empty array as a base64-encoded JSON document",
          data: "\"W10=\"",
          valid: true,
        },
        {
          desc: "a validly-encoded invalid JSON document; validates true",
          data: "\"ezp9Cg==\"",
          valid: true,
        },
        {
          desc: "an invalid base64 string that is valid JSON; validates true",
          data: "\"{}\"",
          valid: true,
        },
        { desc: "ignores non-strings", data: "100", valid: true, },
      ],
    },
  ])
}
