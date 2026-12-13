// Copyright 2026 eprogressing (MoonBit test harness glue, Apache-2.0)
// Embedded JSON Schema Test Suite cases:
// Copyright (c) 2012 Julian Berman (MIT License; see
// licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt and THIRD_PARTY_LICENSES.md)
//
// Auto-generated from json-schema-org/JSON-Schema-Test-Suite (Draft 2020-12).
// Category: Draft 2020-12 Core Optional tests

///|
test "suite/optional/bignum" {
  run_suite_file("optional/bignum.json", [
    {
      desc: "integer",
      schema: "{\"type\":\"integer\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a bignum is an integer",
          data: "12345678910111213141516171819202122232425262728293031",
          valid: true,
        },
        {
          desc: "a negative bignum is an integer",
          data: "-12345678910111213141516171819202122232425262728293031",
          valid: true,
        },
      ],
    },
    {
      desc: "number",
      schema: "{\"type\":\"number\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a bignum is a number",
          data: "98249283749234923498293171823948729348710298301928331",
          valid: true,
        },
        {
          desc: "a negative bignum is a number",
          data: "-98249283749234923498293171823948729348710298301928331",
          valid: true,
        },
      ],
    },
    {
      desc: "string",
      schema: "{\"type\":\"string\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "a bignum is not a string",
          data: "98249283749234923498293171823948729348710298301928331",
          valid: false,
        },
      ],
    },
    {
      desc: "maximum integer comparison",
      schema: "{\"maximum\":18446744073709551615}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "comparison works for high numbers",
          data: "18446744073709551600",
          valid: true,
        },
        {
          desc: "just above the maximum is invalid",
          data: "18446744073709551616",
          valid: false,
        },
      ],
    },
    {
      desc: "float comparison with high precision",
      schema: "{\"exclusiveMaximum\":972783798187987123879878123.18878137}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "below the exclusive maximum is valid",
          data: "972783798187987123879878123.188781369",
          valid: true,
        },
        {
          desc: "comparison works for high numbers",
          data: "972783798187987123879878123.188781371",
          valid: false,
        },
      ],
    },
    {
      desc: "minimum integer comparison",
      schema: "{\"minimum\":-18446744073709551615}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "comparison works for very negative numbers",
          data: "-18446744073709551600",
          valid: true,
        },
        {
          desc: "just below the minimum is invalid",
          data: "-18446744073709551616",
          valid: false,
        },
      ],
    },
    {
      desc: "float comparison with high precision on negative numbers",
      schema: "{\"exclusiveMinimum\":-972783798187987123879878123.18878137}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "above the exclusive minimum is valid",
          data: "-972783798187987123879878123.188781369",
          valid: true,
        },
        {
          desc: "comparison works for very negative numbers",
          data: "-972783798187987123879878123.188781371",
          valid: false,
        },
      ],
    },
    {
      desc: "enum comparison with high precision",
      schema: "{\"enum\":[0.123456789123456789]}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "the exact decimal is valid",
          data: "0.123456789123456789",
          valid: true,
        },
        {
          desc: "a slightly smaller decimal is invalid",
          data: "0.123456789123456788",
          valid: false,
        },
        {
          desc: "a slightly larger decimal is invalid",
          data: "0.123456789123456790",
          valid: false,
        },
      ],
    },
    {
      desc: "const comparison with high precision",
      schema: "{\"const\":0.123456789123456789}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "the exact decimal is valid",
          data: "0.123456789123456789",
          valid: true,
        },
        {
          desc: "a slightly smaller decimal is invalid",
          data: "0.123456789123456788",
          valid: false,
        },
        {
          desc: "a slightly larger decimal is invalid",
          data: "0.123456789123456790",
          valid: false,
        },
      ],
    },
    {
      desc: "all integers are multiples of 0.5, if overflow is handled",
      schema: "{\"type\":\"number\",\"multipleOf\":0.5}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid if optional overflow handling is implemented",
          data: "1e308",
          valid: true,
        },
      ],
    },
    {
      desc: "uniqueItems comparison with high precision",
      schema: "{\"uniqueItems\":true}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "distinct high-precision decimals are unique",
          data: "[0.123456789123456789,0.123456789123456790]",
          valid: true,
        },
        {
          desc: "the same high-precision decimal is not unique",
          data: "[0.123456789123456789,0.123456789123456789]",
          valid: false,
        },
        {
          desc: "trailing zeroes do not make decimals unique",
          data: "[0.123456789123456789,0.1234567891234567890]",
          valid: false,
        },
        {
          desc: "arrays containing distinct decimals are unique",
          data: "[[0.123456789123456789],[0.123456789123456790]]",
          valid: true,
        },
        {
          desc: "arrays containing the same decimal are not unique",
          data: "[[0.123456789123456789],[0.123456789123456789]]",
          valid: false,
        },
        {
          desc: "objects containing distinct decimals are unique",
          data: "[{\"value\":0.123456789123456789},{\"value\":0.123456789123456790}]",
          valid: true,
        },
        {
          desc: "objects containing the same decimal are not unique",
          data: "[{\"value\":0.123456789123456789},{\"value\":0.123456789123456789}]",
          valid: false,
        },
      ],
    },
    {
      desc: "multipleOf with integers above 2^53",
      schema: "{\"multipleOf\":3}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "3e20 is multiple of 3",
          data: "300000000000000000000",
          valid: true,
        },
        {
          desc: "1e20 is not multiple of 3",
          data: "100000000000000000000",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/optional/float-overflow" {
  run_suite_file("optional/float-overflow.json", [
    {
      desc: "all integers are multiples of 0.5, if overflow is handled",
      schema: "{\"type\":\"number\",\"multipleOf\":0.5}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "valid if optional overflow handling is implemented",
          data: "1e308",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/optional/non-bmp-regex" {
  run_suite_file("optional/non-bmp-regex.json", [
    {
      desc: "Proper UTF-16 surrogate pair handling: pattern",
      schema: "{\"pattern\":\"^\u{1F432}*$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "matches empty", data: "\"\"", valid: true, },
        { desc: "matches single", data: "\"\u{1F432}\"", valid: true, },
        { desc: "matches two", data: "\"\u{1F432}\u{1F432}\"", valid: true, },
        { desc: "doesn't match one", data: "\"\u{1F409}\"", valid: false, },
        {
          desc: "doesn't match two",
          data: "\"\u{1F409}\u{1F409}\"",
          valid: false,
        },
        { desc: "doesn't match one ASCII", data: "\"D\"", valid: false, },
        { desc: "doesn't match two ASCII", data: "\"DD\"", valid: false, },
      ],
    },
    {
      desc: "Proper UTF-16 surrogate pair handling: patternProperties",
      schema: "{\"patternProperties\":{\"^\u{1F432}*$\":{\"type\":\"integer\"}}}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "matches empty", data: "{\"\":1}", valid: true, },
        { desc: "matches single", data: "{\"\u{1F432}\":1}", valid: true, },
        {
          desc: "matches two",
          data: "{\"\u{1F432}\u{1F432}\":1}",
          valid: true,
        },
        {
          desc: "doesn't match one",
          data: "{\"\u{1F432}\":\"hello\"}",
          valid: false,
        },
        {
          desc: "doesn't match two",
          data: "{\"\u{1F432}\u{1F432}\":\"hello\"}",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/optional/format-assertion" {
  run_suite_file("optional/format-assertion.json", [
    {
      desc: "schema that uses custom metaschema with format-assertion: false",
      schema: "{\"$id\":\"https://schema/using/format-assertion/false\",\"$schema\":\"http://localhost:1234/draft2020-12/format-assertion-false.json\",\"format\":\"ipv4\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/draft2020-12/format-assertion-false.json", "{\"$id\":\"http://localhost:1234/draft2020-12/format-assertion-false.json\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true,\"https://json-schema.org/draft/2020-12/vocab/format-assertion\":false},\"$dynamicAnchor\":\"meta\",\"allOf\":[{\"$ref\":\"https://json-schema.org/draft/2020-12/meta/core\"},{\"$ref\":\"https://json-schema.org/draft/2020-12/meta/format-assertion\"}]}",
        ),
      ],
      cases: [
        {
          desc: "format-assertion: false: valid string",
          data: "\"127.0.0.1\"",
          valid: true,
        },
        {
          desc: "format-assertion: false: invalid string",
          data: "\"not-an-ipv4\"",
          valid: false,
        },
      ],
    },
    {
      desc: "schema that uses custom metaschema with format-assertion: true",
      schema: "{\"$id\":\"https://schema/using/format-assertion/true\",\"$schema\":\"http://localhost:1234/draft2020-12/format-assertion-true.json\",\"format\":\"ipv4\"}",
      format_assertion: false,
      remotes: [
        (
          "http://localhost:1234/draft2020-12/format-assertion-true.json", "{\"$id\":\"http://localhost:1234/draft2020-12/format-assertion-true.json\",\"$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"$vocabulary\":{\"https://json-schema.org/draft/2020-12/vocab/core\":true,\"https://json-schema.org/draft/2020-12/vocab/format-assertion\":true},\"$dynamicAnchor\":\"meta\",\"allOf\":[{\"$ref\":\"https://json-schema.org/draft/2020-12/meta/core\"},{\"$ref\":\"https://json-schema.org/draft/2020-12/meta/format-assertion\"}]}",
        ),
      ],
      cases: [
        {
          desc: "format-assertion: true: valid string",
          data: "\"127.0.0.1\"",
          valid: true,
        },
        {
          desc: "format-assertion: true: invalid string",
          data: "\"not-an-ipv4\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/optional/ecmascript-regex" {
  run_suite_file("optional/ecmascript-regex.json", [
    {
      desc: "ECMA 262 regex $ does not match trailing newline",
      schema: "{\"type\":\"string\",\"pattern\":\"^abc$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "matches in Python, but not in ECMA 262",
          data: "\"abc\\n\"",
          valid: false,
        },
        { desc: "matches", data: "\"abc\"", valid: true, },
      ],
    },
    {
      desc: "ECMA 262 regex . does not match line terminators",
      schema: "{\"type\":\"string\",\"pattern\":\"^.$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "any other character matches", data: "\"a\"", valid: true, },
        { desc: "line feed does not match", data: "\"\\n\"", valid: false, },
        {
          desc: "carriage return does not match",
          data: "\"\\r\"",
          valid: false,
        },
        {
          desc: "line separator does not match",
          data: "\"\\u2028\"",
          valid: false,
        },
        {
          desc: "paragraph separator does not match",
          data: "\"\\u2029\"",
          valid: false,
        },
      ],
    },
    {
      desc: "ECMA 262 regex converts \\t to horizontal tab",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\t$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "does not match", data: "\"\\\\t\"", valid: false, },
        { desc: "matches", data: "\"\\u0009\"", valid: true, },
      ],
    },
    {
      desc: "ECMA 262 regex escapes control codes with \\c and upper letter",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\cC$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "does not match", data: "\"\\\\cC\"", valid: false, },
        { desc: "matches", data: "\"\\u0003\"", valid: true, },
      ],
    },
    {
      desc: "ECMA 262 regex escapes control codes with \\c and lower letter",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\cc$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "does not match", data: "\"\\\\cc\"", valid: false, },
        { desc: "matches", data: "\"\\u0003\"", valid: true, },
      ],
    },
    {
      desc: "ECMA 262 \\d matches ascii digits only",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\d$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ASCII zero matches", data: "\"0\"", valid: true, },
        {
          desc: "NKO DIGIT ZERO does not match (unlike e.g. Python)",
          data: "\"\u{7C0}\"",
          valid: false,
        },
        {
          desc: "NKO DIGIT ZERO (as \\u escape) does not match",
          data: "\"\\u07c0\"",
          valid: false,
        },
      ],
    },
    {
      desc: "ECMA 262 \\D matches everything but ascii digits",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\D$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ASCII zero does not match", data: "\"0\"", valid: false, },
        {
          desc: "NKO DIGIT ZERO matches (unlike e.g. Python)",
          data: "\"\u{7C0}\"",
          valid: true,
        },
        {
          desc: "NKO DIGIT ZERO (as \\u escape) matches",
          data: "\"\\u07c0\"",
          valid: true,
        },
      ],
    },
    {
      desc: "ECMA 262 \\w matches ascii letters only",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\w$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ASCII 'a' matches", data: "\"a\"", valid: true, },
        {
          desc: "latin-1 e-acute does not match (unlike e.g. Python)",
          data: "\"\u{E9}\"",
          valid: false,
        },
      ],
    },
    {
      desc: "ECMA 262 \\W matches everything but ascii letters",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\W$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ASCII 'a' does not match", data: "\"a\"", valid: false, },
        {
          desc: "latin-1 e-acute matches (unlike e.g. Python)",
          data: "\"\u{E9}\"",
          valid: true,
        },
      ],
    },
    {
      desc: "ECMA 262 \\s matches whitespace",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\s$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ASCII space matches", data: "\" \"", valid: true, },
        { desc: "Character tabulation matches", data: "\"\\t\"", valid: true, },
        { desc: "Line tabulation matches", data: "\"\\u000b\"", valid: true, },
        { desc: "Form feed matches", data: "\"\\u000c\"", valid: true, },
        {
          desc: "latin-1 non-breaking-space matches",
          data: "\"\\u00a0\"",
          valid: true,
        },
        {
          desc: "zero-width whitespace matches",
          data: "\"\\ufeff\"",
          valid: true,
        },
        {
          desc: "line feed matches (line terminator)",
          data: "\"\\u000a\"",
          valid: true,
        },
        {
          desc: "paragraph separator matches (line terminator)",
          data: "\"\\u2029\"",
          valid: true,
        },
        {
          desc: "EM SPACE matches (Space_Separator)",
          data: "\"\\u2003\"",
          valid: true,
        },
        {
          desc: "Non-whitespace control does not match",
          data: "\"\\u0001\"",
          valid: false,
        },
        {
          desc: "Non-whitespace does not match",
          data: "\"\\u2013\"",
          valid: false,
        },
      ],
    },
    {
      desc: "ECMA 262 \\S matches everything but whitespace",
      schema: "{\"type\":\"string\",\"pattern\":\"^\\\\S$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ASCII space does not match", data: "\" \"", valid: false, },
        {
          desc: "Character tabulation does not match",
          data: "\"\\t\"",
          valid: false,
        },
        {
          desc: "Line tabulation does not match",
          data: "\"\\u000b\"",
          valid: false,
        },
        { desc: "Form feed does not match", data: "\"\\u000c\"", valid: false, },
        {
          desc: "latin-1 non-breaking-space does not match",
          data: "\"\\u00a0\"",
          valid: false,
        },
        {
          desc: "zero-width whitespace does not match",
          data: "\"\\ufeff\"",
          valid: false,
        },
        {
          desc: "line feed does not match (line terminator)",
          data: "\"\\u000a\"",
          valid: false,
        },
        {
          desc: "paragraph separator does not match (line terminator)",
          data: "\"\\u2029\"",
          valid: false,
        },
        {
          desc: "EM SPACE does not match (Space_Separator)",
          data: "\"\\u2003\"",
          valid: false,
        },
        {
          desc: "Non-whitespace control matches",
          data: "\"\\u0001\"",
          valid: true,
        },
        { desc: "Non-whitespace matches", data: "\"\\u2013\"", valid: true, },
      ],
    },
    {
      desc: "patterns always use unicode semantics with pattern",
      schema: "{\"pattern\":\"\\\\p{Letter}cole\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "ascii character in json string",
          data: "\"Les hivers de mon enfance etaient des saisons longues, longues. Nous vivions en trois lieux: l'ecole, l'eglise et la patinoire; mais la vraie vie etait sur la patinoire.\"",
          valid: true,
        },
        {
          desc: "literal unicode character in json string",
          data: "\"Les hivers de mon enfance \u{E9}taient des saisons longues, longues. Nous vivions en trois lieux: l'\u{E9}cole, l'\u{E9}glise et la patinoire; mais la vraie vie \u{E9}tait sur la patinoire.\"",
          valid: true,
        },
        {
          desc: "unicode character in hex format in string",
          data: "\"Les hivers de mon enfance \u{E9}taient des saisons longues, longues. Nous vivions en trois lieux: l'\\u00e9cole, l'\u{E9}glise et la patinoire; mais la vraie vie \u{E9}tait sur la patinoire.\"",
          valid: true,
        },
        {
          desc: "unicode matching is case-sensitive",
          data: "\"LES HIVERS DE MON ENFANCE \u{C9}TAIENT DES SAISONS LONGUES, LONGUES. NOUS VIVIONS EN TROIS LIEUX: L'\u{C9}COLE, L'\u{C9}GLISE ET LA PATINOIRE; MAIS LA VRAIE VIE \u{C9}TAIT SUR LA PATINOIRE.\"",
          valid: false,
        },
      ],
    },
    {
      desc: "\\w in patterns matches [A-Za-z0-9_], not unicode letters",
      schema: "{\"pattern\":\"\\\\wcole\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "ascii character in json string",
          data: "\"Les hivers de mon enfance etaient des saisons longues, longues. Nous vivions en trois lieux: l'ecole, l'eglise et la patinoire; mais la vraie vie etait sur la patinoire.\"",
          valid: true,
        },
        {
          desc: "literal unicode character in json string",
          data: "\"Les hivers de mon enfance \u{E9}taient des saisons longues, longues. Nous vivions en trois lieux: l'\u{E9}cole, l'\u{E9}glise et la patinoire; mais la vraie vie \u{E9}tait sur la patinoire.\"",
          valid: false,
        },
        {
          desc: "unicode character in hex format in string",
          data: "\"Les hivers de mon enfance \u{E9}taient des saisons longues, longues. Nous vivions en trois lieux: l'\\u00e9cole, l'\u{E9}glise et la patinoire; mais la vraie vie \u{E9}tait sur la patinoire.\"",
          valid: false,
        },
        {
          desc: "unicode matching is case-sensitive",
          data: "\"LES HIVERS DE MON ENFANCE \u{C9}TAIENT DES SAISONS LONGUES, LONGUES. NOUS VIVIONS EN TROIS LIEUX: L'\u{C9}COLE, L'\u{C9}GLISE ET LA PATINOIRE; MAIS LA VRAIE VIE \u{C9}TAIT SUR LA PATINOIRE.\"",
          valid: false,
        },
      ],
    },
    {
      desc: "pattern with ASCII ranges",
      schema: "{\"pattern\":\"[a-z]cole\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "literal unicode character in json string",
          data: "\"Les hivers de mon enfance \u{E9}taient des saisons longues, longues. Nous vivions en trois lieux: l'\u{E9}cole, l'\u{E9}glise et la patinoire; mais la vraie vie \u{E9}tait sur la patinoire.\"",
          valid: false,
        },
        {
          desc: "unicode character in hex format in string",
          data: "\"Les hivers de mon enfance \u{E9}taient des saisons longues, longues. Nous vivions en trois lieux: l'\\u00e9cole, l'\u{E9}glise et la patinoire; mais la vraie vie \u{E9}tait sur la patinoire.\"",
          valid: false,
        },
        {
          desc: "ascii characters match",
          data: "\"Les hivers de mon enfance etaient des saisons longues, longues. Nous vivions en trois lieux: l'ecole, l'eglise et la patinoire; mais la vraie vie etait sur la patinoire.\"",
          valid: true,
        },
      ],
    },
    {
      desc: "\\d in pattern matches [0-9], not unicode digits",
      schema: "{\"pattern\":\"^\\\\d+$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ascii digits", data: "\"42\"", valid: true, },
        { desc: "ascii non-digits", data: "\"-%#\"", valid: false, },
        {
          desc: "non-ascii digits (BENGALI DIGIT FOUR, BENGALI DIGIT TWO)",
          data: "\"\u{9EA}\u{9E8}\"",
          valid: false,
        },
      ],
    },
    {
      desc: "pattern with non-ASCII digits",
      schema: "{\"pattern\":\"^\\\\p{digit}+$\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "ascii digits", data: "\"42\"", valid: true, },
        { desc: "ascii non-digits", data: "\"-%#\"", valid: false, },
        {
          desc: "non-ascii digits (BENGALI DIGIT FOUR, BENGALI DIGIT TWO)",
          data: "\"\u{9EA}\u{9E8}\"",
          valid: true,
        },
      ],
    },
    {
      desc: "patterns always use unicode semantics with patternProperties",
      schema: "{\"type\":\"object\",\"patternProperties\":{\"\\\\p{Letter}cole\":{}},\"additionalProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "ascii character in json string",
          data: "{\"l'ecole\":\"pas de vraie vie\"}",
          valid: true,
        },
        {
          desc: "literal unicode character in json string",
          data: "{\"l'\u{E9}cole\":\"pas de vraie vie\"}",
          valid: true,
        },
        {
          desc: "unicode character in hex format in string",
          data: "{\"l'\\u00e9cole\":\"pas de vraie vie\"}",
          valid: true,
        },
        {
          desc: "unicode matching is case-sensitive",
          data: "{\"L'\u{C9}COLE\":\"PAS DE VRAIE VIE\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "\\w in patternProperties matches [A-Za-z0-9_], not unicode letters",
      schema: "{\"type\":\"object\",\"patternProperties\":{\"\\\\wcole\":{}},\"additionalProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "ascii character in json string",
          data: "{\"l'ecole\":\"pas de vraie vie\"}",
          valid: true,
        },
        {
          desc: "literal unicode character in json string",
          data: "{\"l'\u{E9}cole\":\"pas de vraie vie\"}",
          valid: false,
        },
        {
          desc: "unicode character in hex format in string",
          data: "{\"l'\\u00e9cole\":\"pas de vraie vie\"}",
          valid: false,
        },
        {
          desc: "unicode matching is case-sensitive",
          data: "{\"L'\u{C9}COLE\":\"PAS DE VRAIE VIE\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "patternProperties with ASCII ranges",
      schema: "{\"type\":\"object\",\"patternProperties\":{\"[a-z]cole\":{}},\"additionalProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "literal unicode character in json string",
          data: "{\"l'\u{E9}cole\":\"pas de vraie vie\"}",
          valid: false,
        },
        {
          desc: "unicode character in hex format in string",
          data: "{\"l'\\u00e9cole\":\"pas de vraie vie\"}",
          valid: false,
        },
        {
          desc: "ascii characters match",
          data: "{\"l'ecole\":\"pas de vraie vie\"}",
          valid: true,
        },
      ],
    },
    {
      desc: "\\d in patternProperties matches [0-9], not unicode digits",
      schema: "{\"type\":\"object\",\"patternProperties\":{\"^\\\\d+$\":{}},\"additionalProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "ascii digits",
          data: "{\"42\":\"life, the universe, and everything\"}",
          valid: true,
        },
        {
          desc: "ascii non-digits",
          data: "{\"-%#\":\"spending the year dead for tax reasons\"}",
          valid: false,
        },
        {
          desc: "non-ascii digits (BENGALI DIGIT FOUR, BENGALI DIGIT TWO)",
          data: "{\"\u{9EA}\u{9E8}\":\"khajit has wares if you have coin\"}",
          valid: false,
        },
      ],
    },
    {
      desc: "patternProperties with non-ASCII digits",
      schema: "{\"type\":\"object\",\"patternProperties\":{\"^\\\\p{digit}+$\":{}},\"additionalProperties\":false}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "ascii digits",
          data: "{\"42\":\"life, the universe, and everything\"}",
          valid: true,
        },
        {
          desc: "ascii non-digits",
          data: "{\"-%#\":\"spending the year dead for tax reasons\"}",
          valid: false,
        },
        {
          desc: "non-ascii digits (BENGALI DIGIT FOUR, BENGALI DIGIT TWO)",
          data: "{\"\u{9EA}\u{9E8}\":\"khajit has wares if you have coin\"}",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/optional/dynamicRef" {
  run_suite_file("optional/dynamicRef.json", [
    {
      desc: "$dynamicRef skips over intermediate resources - pointer reference across resource boundary (2020)",
      schema: "{\"$id\":\"https://test.json-schema.org/dynamic-ref-skips-intermediate-resource/optional/main\",\"type\":\"object\",\"properties\":{\"bar-item\":{\"$ref\":\"bar#/$defs/item\"}},\"$defs\":{\"bar\":{\"$id\":\"bar\",\"type\":\"array\",\"items\":{\"$ref\":\"item\"},\"$defs\":{\"item\":{\"$id\":\"item\",\"type\":\"object\",\"properties\":{\"content\":{\"$dynamicRef\":\"#content\"}},\"$defs\":{\"defaultContent\":{\"$dynamicAnchor\":\"content\",\"type\":\"integer\"}}},\"content\":{\"$dynamicAnchor\":\"content\",\"type\":\"string\"}}}}}",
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
  ])
}

///|
test "suite/optional/format-time" {
  run_suite_file("optional/format-time.json", [
    {
      desc: "validation of time strings",
      schema: "{\"format\":\"time\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid time string with leap second, Zulu",
          data: "\"23:59:60Z\"",
          valid: true,
        },
        {
          desc: "invalid leap second, Zulu (wrong hour)",
          data: "\"22:59:60Z\"",
          valid: false,
        },
        {
          desc: "invalid leap second, Zulu (wrong minute)",
          data: "\"23:58:60Z\"",
          valid: false,
        },
        {
          desc: "valid leap second, zero time-offset",
          data: "\"23:59:60+00:00\"",
          valid: true,
        },
        {
          desc: "invalid leap second, zero time-offset (wrong hour)",
          data: "\"22:59:60+00:00\"",
          valid: false,
        },
        {
          desc: "invalid leap second, zero time-offset (wrong minute)",
          data: "\"23:58:60+00:00\"",
          valid: false,
        },
        {
          desc: "valid leap second, positive time-offset",
          data: "\"01:29:60+01:30\"",
          valid: true,
        },
        {
          desc: "valid leap second, large positive time-offset",
          data: "\"23:29:60+23:30\"",
          valid: true,
        },
        {
          desc: "invalid leap second, positive time-offset (wrong hour)",
          data: "\"23:59:60+01:00\"",
          valid: false,
        },
        {
          desc: "invalid leap second, positive time-offset (wrong minute)",
          data: "\"23:59:60+00:30\"",
          valid: false,
        },
        {
          desc: "valid leap second, negative time-offset",
          data: "\"15:59:60-08:00\"",
          valid: true,
        },
        {
          desc: "valid leap second, large negative time-offset",
          data: "\"00:29:60-23:30\"",
          valid: true,
        },
        {
          desc: "invalid leap second, negative time-offset (wrong hour)",
          data: "\"23:59:60-01:00\"",
          valid: false,
        },
        {
          desc: "invalid leap second, negative time-offset (wrong minute)",
          data: "\"23:59:60-00:30\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/optional/format-regex" {
  run_suite_file("optional/format-regex.json", [
    {
      desc: "\\a is not an ECMA 262 control escape",
      schema: "{\"format\":\"regex\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        { desc: "when used as a pattern", data: "\"\\\\a\"", valid: false, },
      ],
    },
    {
      desc: "Python-specific regular expression syntax is not valid ECMA 262",
      schema: "{\"format\":\"regex\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "Python named group (?P<name>...) is not ECMA 262",
          data: "\"(?P<name>x)\"",
          valid: false,
        },
        {
          desc: "Python named backreference (?P=name) is not ECMA 262",
          data: "\"(?P<n>a)(?P=n)\"",
          valid: false,
        },
        {
          desc: "inline comment group (?#...) is not ECMA 262",
          data: "\"(?#comment)a\"",
          valid: false,
        },
      ],
    },
    {
      desc: "global inline flag groups are not valid ECMA 262",
      schema: "{\"format\":\"regex\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a single global inline flag (?i)",
          data: "\"(?i)abc\"",
          valid: false,
        },
        {
          desc: "multiple global inline flags (?ims)",
          data: "\"(?ims)abc\"",
          valid: false,
        },
      ],
    },
    {
      desc: "ECMA 262 named groups and backreferences are valid",
      schema: "{\"format\":\"regex\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "an ECMA 262 named group (?<name>...)",
          data: "\"(?<name>x)\"",
          valid: true,
        },
        {
          desc: "an ECMA 262 named backreference \\k<name>",
          data: "\"(?<n>a)\\\\k<n>\"",
          valid: true,
        },
      ],
    },
    {
      desc: "ECMA 262 lookbehind is valid, including variable width",
      schema: "{\"format\":\"regex\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a variable-width lookbehind (ES2018)",
          data: "\"(?<=a+)b\"",
          valid: true,
        },
      ],
    },
    {
      desc: "ECMA 262 character classes and escapes",
      schema: "{\"format\":\"regex\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "an empty character class is valid ECMA 262",
          data: "\"[]\"",
          valid: true,
        },
        {
          desc: "a negated empty character class is valid ECMA 262",
          data: "\"[^]\"",
          valid: true,
        },
        {
          desc: "a control escape \\cA is valid ECMA 262",
          data: "\"\\\\cA\"",
          valid: true,
        },
      ],
    },
  ])
}
