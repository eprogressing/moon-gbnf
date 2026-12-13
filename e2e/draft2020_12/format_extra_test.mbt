// Copyright 2026 eprogressing (MoonBit test harness glue, Apache-2.0)
// Embedded JSON Schema Test Suite cases:
// Copyright (c) 2012 Julian Berman (MIT License; see
// licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt and THIRD_PARTY_LICENSES.md)
//
// Auto-generated from json-schema-org/JSON-Schema-Test-Suite (Draft 2020-12).
// Category: Draft 2020-12 Extra (IDN / IRI / URI-Template) Format Annotation & Assertion tests

///|
test "suite/format-idn-email" {
  run_suite_file("format-idn-email.json", [
    {
      desc: "validation of non-string idn-email values",
      schema: "{\"format\":\"idn-email\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "idn-email format",
      schema: "{\"format\":\"idn-email\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid idn-email string is only an annotation by default",
          data: "\"2962\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of an internationalized e-mail addresses",
      schema: "{\"format\":\"idn-email\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid idn e-mail (example@example.test in Hangul)",
          data: "\"\u{C2E4}\u{B840}@\u{C2E4}\u{B840}.\u{D14C}\u{C2A4}\u{D2B8}\"",
          valid: true,
        },
        {
          desc: "an invalid e-mail/idn e-mail address",
          data: "\"2962\"",
          valid: false,
        },
        {
          desc: "a valid e-mail address",
          data: "\"joe.bloggs@example.com\"",
          valid: true,
        },
        {
          desc: "a non-ASCII local part with an ASCII domain is valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: true,
        },
        {
          desc: "a non-ASCII quoted local part is valid",
          data: "\"\\\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}\\\"@example.com\"",
          valid: true,
        },
        {
          desc: "a domain label that is not in Unicode NFC is valid",
          data: "\"user@cafe\\u0301.com\"",
          valid: true,
        },
        {
          desc: "a local part that is not in Unicode NFC is valid",
          data: "\"cafe\\u0301@example.com\"",
          valid: true,
        },
        {
          desc: "a C1 control in the local part is valid",
          data: "\"\\u0085@example.com\"",
          valid: true,
        },
        {
          desc: "a noncharacter in the local part is valid",
          data: "\"\\uffff@example.com\"",
          valid: true,
        },
        {
          desc: "a local part at the 64-octet limit is valid",
          data: "\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa@example.com\"",
          valid: true,
        },
        {
          desc: "a fullwidth commercial at is not a local-part separator",
          data: "\"user\\uff20example.com\"",
          valid: false,
        },
        {
          desc: "a local part with a supplementary-plane character is valid",
          data: "\"\\ud835\\udd4f@example.com\"",
          valid: true,
        },
        {
          desc: "a dot before the local part is not valid",
          data: "\".\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: false,
        },
        {
          desc: "a dot after the local part is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}.@example.com\"",
          valid: false,
        },
        {
          desc: "two subsequent dots inside the local part are not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}..\u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: false,
        },
        {
          desc: "two non-ASCII atoms separated by a dot are valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}.\u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: true,
        },
        {
          desc: "an unquoted space in the local part is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA} \u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: false,
        },
        {
          desc: "a quoted non-ASCII local part with a space is valid",
          data: "\"\\\"\u{3B4}\u{3BF}\u{3BA} \u{3B9}\u{3BC}\u{3AE}\\\"@example.com\"",
          valid: true,
        },
        {
          desc: "a quoted non-ASCII local part with an @ is valid",
          data: "\"\\\"\u{3B4}\u{3BF}\u{3BA}@\u{3B9}\u{3BC}\u{3AE}\\\"@example.com\"",
          valid: true,
        },
        {
          desc: "two unquoted @ signs are not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: false,
        },
        {
          desc: "a comma in an unquoted local part is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA},\u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: false,
        },
        {
          desc: "a comment in the local part is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}(\u{3C3}\u{3C7}\u{3CC}\u{3BB}\u{3B9}\u{3BF})@example.com\"",
          valid: false,
        },
        {
          desc: "an unclosed double quote in the local part is not valid",
          data: "\"\\\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: false,
        },
        {
          desc: "text after the closing double quote is not valid",
          data: "\"\\\"\u{3B4}\u{3BF}\u{3BA}\\\"\u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: false,
        },
        {
          desc: "an unescaped double quote in an unquoted local part is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\\\"\u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: false,
        },
        {
          desc: "a tab in the local part is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\\t\u{3B9}\u{3BC}\u{3AE}@example.com\"",
          valid: false,
        },
        {
          desc: "local part is required",
          data: "\"@example.com\"",
          valid: false,
        },
        { desc: "an empty string is not valid", data: "\"\"", valid: false, },
        {
          desc: "a domain label starting with a hyphen is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@-example.com\"",
          valid: false,
        },
        {
          desc: "a domain label ending with a hyphen is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@example-.com\"",
          valid: false,
        },
        {
          desc: "a domain starting with a dot is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@.example.com\"",
          valid: false,
        },
        {
          desc: "a domain ending with a dot is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@example.com.\"",
          valid: false,
        },
        {
          desc: "two subsequent dots inside the domain are not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@example..com\"",
          valid: false,
        },
        {
          desc: "a single-label non-ASCII domain is valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@\u{D14C}\u{C2A4}\u{D2B8}\"",
          valid: true,
        },
        {
          desc: "a space in the domain is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@exa mple.com\"",
          valid: false,
        },
        {
          desc: "a domain label starting with a combining mark is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@\\u0300\u{B840}.\u{D14C}\u{C2A4}\u{D2B8}\"",
          valid: false,
        },
        {
          desc: "domain is required",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@\"",
          valid: false,
        },
        {
          desc: "a trailing line feed is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@example.com\\n\"",
          valid: false,
        },
        {
          desc: "a trailing carriage return is not valid",
          data: "\"\u{3B4}\u{3BF}\u{3BA}\u{3B9}\u{3BC}\u{3AE}@example.com\\r\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/format-idn-hostname" {
  run_suite_file("format-idn-hostname.json", [
    {
      desc: "validation of non-string idn-hostname values",
      schema: "{\"format\":\"idn-hostname\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "idn-hostname format annotation",
      schema: "{\"format\":\"idn-hostname\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid idn-hostname string is only an annotation by default",
          data: "\"\u{302E}\u{C2E4}\u{B840}.\u{D14C}\u{C2A4}\u{D2B8}\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of internationalized host names",
      schema: "{\"format\":\"idn-hostname\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid host name (example.test in Hangul)",
          data: "\"\u{C2E4}\u{B840}.\u{D14C}\u{C2A4}\u{D2B8}\"",
          valid: true,
        },
        {
          desc: "illegal first char U+302E Hangul single dot tone mark",
          data: "\"\u{302E}\u{C2E4}\u{B840}.\u{D14C}\u{C2A4}\u{D2B8}\"",
          valid: false,
        },
        {
          desc: "contains illegal char U+302E Hangul single dot tone mark",
          data: "\"\u{C2E4}\u{302E}\u{B840}.\u{D14C}\u{C2A4}\u{D2B8}\"",
          valid: false,
        },
        {
          desc: "a single label of 63 characters is valid",
          data: "\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"",
          valid: true,
        },
        {
          desc: "a single label of 64 characters is too long",
          data: "\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"",
          valid: false,
        },
        {
          desc: "invalid label, correct Punycode",
          data: "\"-> $1.00 <--\"",
          valid: false,
        },
        {
          desc: "valid Chinese Punycode",
          data: "\"xn--ihqwcrb4cv8a8dqg056pqjye\"",
          valid: true,
        },
        { desc: "invalid Punycode", data: "\"xn--X\"", valid: false, },
        {
          desc: "U-label contains \"--\" in the 3rd and 4th position",
          data: "\"XN--aa---o47jg78q\"",
          valid: false,
        },
        {
          desc: "U-label starts with a dash",
          data: "\"-hello\"",
          valid: false,
        },
        { desc: "U-label ends with a dash", data: "\"hello-\"", valid: false, },
        {
          desc: "U-label starts and ends with a dash",
          data: "\"-hello-\"",
          valid: false,
        },
        {
          desc: "Begins with a Spacing Combining Mark",
          data: "\"\\u0903hello\"",
          valid: false,
        },
        {
          desc: "Begins with a Nonspacing Mark",
          data: "\"\\u0300hello\"",
          valid: false,
        },
        {
          desc: "Begins with an Enclosing Mark",
          data: "\"\\u0488hello\"",
          valid: false,
        },
        {
          desc: "Exceptions that are PVALID, left-to-right chars",
          data: "\"\\u00df\\u03c2\\u0f0b\\u3007\"",
          valid: true,
        },
        {
          desc: "Exceptions that are PVALID, right-to-left chars",
          data: "\"\\u06fd\\u06fe\"",
          valid: true,
        },
        {
          desc: "Exceptions that are DISALLOWED, right-to-left chars",
          data: "\"\\u0640\\u07fa\"",
          valid: false,
        },
        {
          desc: "Exceptions that are DISALLOWED, left-to-right chars",
          data: "\"\\u3031\\u3032\\u3033\\u3034\\u3035\\u302e\\u302f\\u303b\"",
          valid: false,
        },
        {
          desc: "MIDDLE DOT with no preceding 'l'",
          data: "\"a\\u00b7l\"",
          valid: false,
        },
        {
          desc: "MIDDLE DOT with nothing preceding",
          data: "\"\\u00b7l\"",
          valid: false,
        },
        {
          desc: "MIDDLE DOT with no following 'l'",
          data: "\"l\\u00b7a\"",
          valid: false,
        },
        {
          desc: "MIDDLE DOT with nothing following",
          data: "\"l\\u00b7\"",
          valid: false,
        },
        {
          desc: "MIDDLE DOT with surrounding 'l's",
          data: "\"l\\u00b7l\"",
          valid: true,
        },
        {
          desc: "Greek KERAIA not followed by Greek",
          data: "\"\\u03b1\\u0375S\"",
          valid: false,
        },
        {
          desc: "Greek KERAIA not followed by anything",
          data: "\"\\u03b1\\u0375\"",
          valid: false,
        },
        {
          desc: "Greek KERAIA followed by Greek",
          data: "\"\\u03b1\\u0375\\u03b2\"",
          valid: true,
        },
        {
          desc: "Hebrew GERESH not preceded by Hebrew",
          data: "\"A\\u05f3\\u05d1\"",
          valid: false,
        },
        {
          desc: "Hebrew GERESH not preceded by anything",
          data: "\"\\u05f3\\u05d1\"",
          valid: false,
        },
        {
          desc: "Hebrew GERESH preceded by Hebrew",
          data: "\"\\u05d0\\u05f3\\u05d1\"",
          valid: true,
        },
        {
          desc: "Hebrew GERSHAYIM not preceded by Hebrew",
          data: "\"A\\u05f4\\u05d1\"",
          valid: false,
        },
        {
          desc: "Hebrew GERSHAYIM not preceded by anything",
          data: "\"\\u05f4\\u05d1\"",
          valid: false,
        },
        {
          desc: "Hebrew GERSHAYIM preceded by Hebrew",
          data: "\"\\u05d0\\u05f4\\u05d1\"",
          valid: true,
        },
        {
          desc: "KATAKANA MIDDLE DOT with no Hiragana, Katakana, or Han",
          data: "\"def\\u30fbabc\"",
          valid: false,
        },
        {
          desc: "KATAKANA MIDDLE DOT with no other characters",
          data: "\"\\u30fb\"",
          valid: false,
        },
        {
          desc: "KATAKANA MIDDLE DOT with Hiragana",
          data: "\"\\u30fb\\u3041\"",
          valid: true,
        },
        {
          desc: "KATAKANA MIDDLE DOT with Katakana",
          data: "\"\\u30fb\\u30a1\"",
          valid: true,
        },
        {
          desc: "KATAKANA MIDDLE DOT with Han",
          data: "\"\\u30fb\\u4e08\"",
          valid: true,
        },
        {
          desc: "Arabic-Indic digits mixed with Extended Arabic-Indic digits",
          data: "\"\\u0628\\u0660\\u06f0\"",
          valid: false,
        },
        {
          desc: "Arabic-Indic digits not mixed with Extended Arabic-Indic digits",
          data: "\"\\u0628\\u0660\\u0628\"",
          valid: true,
        },
        {
          desc: "Extended Arabic-Indic digits not mixed with Arabic-Indic digits",
          data: "\"\\u06f00\"",
          valid: true,
        },
        {
          desc: "ZERO WIDTH JOINER not preceded by Virama",
          data: "\"\\u0915\\u200d\\u0937\"",
          valid: false,
        },
        {
          desc: "ZERO WIDTH JOINER not preceded by anything",
          data: "\"\\u200d\\u0937\"",
          valid: false,
        },
        {
          desc: "ZERO WIDTH JOINER preceded by Virama",
          data: "\"\\u0915\\u094d\\u200d\\u0937\"",
          valid: true,
        },
        {
          desc: "ZERO WIDTH NON-JOINER preceded by Virama",
          data: "\"\\u0915\\u094d\\u200c\\u0937\"",
          valid: true,
        },
        {
          desc: "ZERO WIDTH NON-JOINER not preceded by Virama but matches regexp",
          data: "\"\\u0628\\u064a\\u200c\\u0628\\u064a\"",
          valid: true,
        },
        { desc: "single label", data: "\"hostname\"", valid: true, },
        {
          desc: "single label with hyphen",
          data: "\"host-name\"",
          valid: true,
        },
        { desc: "single label with digits", data: "\"h0stn4me\"", valid: true, },
        {
          desc: "single label starting with digit",
          data: "\"1host\"",
          valid: true,
        },
        {
          desc: "single label ending with digit",
          data: "\"hostnam3\"",
          valid: true,
        },
        { desc: "empty string", data: "\"\"", valid: false, },
        {
          desc: "trailing newline is invalid",
          data: "\"example.com\\n\"",
          valid: false,
        },
        {
          desc: "leading space is invalid",
          data: "\" example.com\"",
          valid: false,
        },
        {
          desc: "space inside a label is invalid",
          data: "\"ex ample.com\"",
          valid: false,
        },
        {
          desc: "fullwidth digits are mapped to ASCII digits",
          data: "\"\\uff11\\uff12\\uff13\"",
          valid: true,
        },
        {
          desc: "a zero width space is ignored by the mapping",
          data: "\"a\\u200bb\"",
          valid: true,
        },
        {
          desc: "an A-label with an uppercase Punycode body is valid",
          data: "\"xn--NXASMQ6B\"",
          valid: true,
        },
        {
          desc: "the two Arabic-Indic digit blocks may appear in different labels",
          data: "\"\\u0628\\u0660.\\u0628\\u06f0\"",
          valid: true,
        },
        {
          desc: "a label of only Arabic-Indic digits is invalid",
          data: "\"\\u0660\\u0661\"",
          valid: false,
        },
        {
          desc: "a non-NFC U-label is valid after UTS 46 normalisation",
          data: "\"cafe\\u0301.com\"",
          valid: true,
        },
        {
          desc: "a label of 63 fullwidth characters is valid after mapping",
          data: "\"\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\\uff41\"",
          valid: true,
        },
        {
          desc: "an ACE prefix produced by the mapping step is decoded as an A-label",
          data: "\"\\uff58\\uff4e--nxasmq6b\"",
          valid: true,
        },
        {
          desc: "zero width non-joiner must pass at every occurrence",
          data: "\"\\u0915\\u094d\\u200c\\u0937x\\u200cy\"",
          valid: false,
        },
        {
          desc: "Bidi domain name with a digit-first label is invalid",
          data: "\"0a.\\u05d0\"",
          valid: false,
        },
        {
          desc: "label starting with a digit before a right-to-left letter is invalid",
          data: "\"0\\u0627\"",
          valid: false,
        },
        {
          desc: "left-to-right label containing a right-to-left letter is invalid",
          data: "\"a\\u05d0\"",
          valid: false,
        },
        {
          desc: "right-to-left label mixing both digit types is invalid",
          data: "\"\\u05d00\\u0660\"",
          valid: false,
        },
        {
          desc: "A-label that decodes to a disallowed code point is invalid",
          data: "\"xn--7a\"",
          valid: false,
        },
        {
          desc: "A-label that decodes to a Bidi rule violation is invalid",
          data: "\"xn--0ca24w\"",
          valid: false,
        },
        {
          desc: "a U-label whose A-label form is longer than 63 octets is invalid",
          data: "\"\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\\u00fc\"",
          valid: false,
        },
        {
          desc: "empty label between two dots is invalid",
          data: "\"a..b\"",
          valid: false,
        },
        {
          desc: "a name longer than 253 characters is invalid",
          data: "\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"",
          valid: false,
        },
        {
          desc: "A-label that decodes to only ASCII is invalid",
          data: "\"xn--example-\"",
          valid: false,
        },
        {
          desc: "non-canonical Punycode that does not re-encode to itself is invalid",
          data: "\"xn---9uc\"",
          valid: false,
        },
      ],
    },
    {
      desc: "validation of separators in internationalized host names",
      schema: "{\"format\":\"idn-hostname\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        { desc: "single dot", data: "\".\"", valid: false, },
        {
          desc: "single ideographic full stop",
          data: "\"\\u3002\"",
          valid: false,
        },
        {
          desc: "single fullwidth full stop",
          data: "\"\\uff0e\"",
          valid: false,
        },
        {
          desc: "single halfwidth ideographic full stop",
          data: "\"\\uff61\"",
          valid: false,
        },
        { desc: "dot as label separator", data: "\"a.b\"", valid: true, },
        {
          desc: "ideographic full stop as label separator",
          data: "\"a\\u3002b\"",
          valid: true,
        },
        {
          desc: "fullwidth full stop as label separator",
          data: "\"a\\uff0eb\"",
          valid: true,
        },
        {
          desc: "halfwidth ideographic full stop as label separator",
          data: "\"a\\uff61b\"",
          valid: true,
        },
        { desc: "leading dot", data: "\".example\"", valid: false, },
        {
          desc: "leading ideographic full stop",
          data: "\"\\u3002example\"",
          valid: false,
        },
        {
          desc: "leading fullwidth full stop",
          data: "\"\\uff0eexample\"",
          valid: false,
        },
        {
          desc: "leading halfwidth ideographic full stop",
          data: "\"\\uff61example\"",
          valid: false,
        },
        { desc: "trailing dot", data: "\"example.\"", valid: false, },
        {
          desc: "trailing ideographic full stop",
          data: "\"example\\u3002\"",
          valid: false,
        },
        {
          desc: "trailing fullwidth full stop",
          data: "\"example\\uff0e\"",
          valid: false,
        },
        {
          desc: "trailing halfwidth ideographic full stop",
          data: "\"example\\uff61\"",
          valid: false,
        },
        {
          desc: "label too long if separator ignored (full stop)",
          data: "\"\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}.com\"",
          valid: true,
        },
        {
          desc: "label too long if separator ignored (ideographic full stop)",
          data: "\"\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\\u3002com\"",
          valid: true,
        },
        {
          desc: "label too long if separator ignored (fullwidth full stop)",
          data: "\"\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\\uff0ecom\"",
          valid: true,
        },
        {
          desc: "label too long if separator ignored (halfwidth ideographic full stop)",
          data: "\"\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\u{3C1}\u{3AC}\u{3B4}\u{3B5}\u{3B9}\u{3B3}\u{3BC}\u{3B1}\u{3C0}\u{3B1}\\uff61com\"",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/format-iri" {
  run_suite_file("format-iri.json", [
    {
      desc: "validation of non-string iri values",
      schema: "{\"format\":\"iri\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "iri format",
      schema: "{\"format\":\"iri\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid iri string is only an annotation by default",
          data: "\"http://2001:0db8:85a3:0000:0000:8a2e:0370:7334\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of IRIs",
      schema: "{\"format\":\"iri\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid IRI with anchor tag",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/?\u{2202}\u{E9}\u{153}=\u{3C0}\u{EE}x#\u{3C0}\u{EE}\u{FC}x\"",
          valid: true,
        },
        {
          desc: "a valid IRI with anchor tag and parentheses",
          data: "\"http://\u{192}\u{F8}\u{F8}.com/blah_(w\u{EE}k\u{EF}p\u{E9}di\u{E5})_blah#\u{DF}it\u{E9}-1\"",
          valid: true,
        },
        {
          desc: "a valid IRI with URL-encoded stuff",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/?q=Test%20URL-encoded%20stuff\"",
          valid: true,
        },
        {
          desc: "invalid percent-encoding with non-hex digits",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/%6G\"",
          valid: false,
        },
        {
          desc: "incomplete percent-encoding triplet",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/%A\"",
          valid: false,
        },
        {
          desc: "lone percent sign is invalid",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/%\"",
          valid: false,
        },
        {
          desc: "a valid IRI with many special characters",
          data: "\"http://-.~_!$&'()*+,;=:%40:80%2f::::::@example.com\"",
          valid: true,
        },
        {
          desc: "a valid IRI based on IPv6",
          data: "\"http://[2001:0db8:85a3:0000:0000:8a2e:0370:7334]\"",
          valid: true,
        },
        {
          desc: "an invalid IRI based on IPv6",
          data: "\"http://2001:0db8:85a3:0000:0000:8a2e:0370:7334\"",
          valid: false,
        },
        {
          desc: "an invalid relative IRI Reference",
          data: "\"/abc\"",
          valid: false,
        },
        {
          desc: "an invalid IRI",
          data: "\"\\\\\\\\WINDOWS\\\\fil\u{EB}\u{DF}\u{E5}r\u{E9}\"",
          valid: false,
        },
        {
          desc: "an invalid IRI though valid IRI reference",
          data: "\"\u{E2}\u{3C0}\u{3C0}\"",
          valid: false,
        },
        {
          desc: "an IPv6 host whose embedded IPv4 has a leading zero is invalid",
          data: "\"http://[::ffff:192.168.0.01]\"",
          valid: false,
        },
        {
          desc: "a valid IRI with a compressed IPv6 host",
          data: "\"http://[2001:db8::1]\"",
          valid: true,
        },
        {
          desc: "a trailing newline after a valid IRI is invalid",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/\\n\"",
          valid: false,
        },
        {
          desc: "a valid IRI with an IPv4 host",
          data: "\"http://192.168.0.1/p\"",
          valid: true,
        },
        {
          desc: "a valid IRI with no authority and a rootless path",
          data: "\"urn:example:resource\"",
          valid: true,
        },
        {
          desc: "a valid IRI with no authority and an absolute path",
          data: "\"file:/etc/hosts\"",
          valid: true,
        },
        {
          desc: "a valid IRI with a supplementary-plane character in the path",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/\u{10300}\"",
          valid: true,
        },
        {
          desc: "a valid IRI with a supplementary-plane private-use char in query",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/?q=\u{F0000}\"",
          valid: true,
        },
        {
          desc: "non-ASCII character in scheme is invalid",
          data: "\"ht\u{3C4}p://example.com\"",
          valid: false,
        },
        {
          desc: "scheme starting with a digit is invalid",
          data: "\"1http://example.com\"",
          valid: false,
        },
        {
          desc: "invalid character in scheme",
          data: "\"ht_tp://example.com\"",
          valid: false,
        },
        {
          desc: "non-numeric port is invalid",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r:abc/path\"",
          valid: false,
        },
        {
          desc: "more than one at-sign in the authority is invalid",
          data: "\"http://\u{E2}@b@\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/\"",
          valid: false,
        },
        {
          desc: "square brackets are not allowed in a path segment",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/[::1]\"",
          valid: false,
        },
        {
          desc: "a valid IRI with a port",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r:8080/\"",
          valid: true,
        },
        {
          desc: "an empty port is valid",
          data: "\"http://example.com:/\"",
          valid: true,
        },
        {
          desc: "a valid IRI with an IPv6 literal and port",
          data: "\"http://[::1]:8080/\"",
          valid: true,
        },
        {
          desc: "an at-sign in a rootless path is valid",
          data: "\"mailto:user@example.com\"",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/format-iri-reference" {
  run_suite_file("format-iri-reference.json", [
    {
      desc: "validation of non-string iri-reference values",
      schema: "{\"format\":\"iri-reference\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "iri-reference format annotation",
      schema: "{\"format\":\"iri-reference\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid iri-reference string is only an annotation by default",
          data: "\"\\\\\\\\WINDOWS\\\\fil\u{EB}\u{DF}\u{E5}r\u{E9}\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of IRI References",
      schema: "{\"format\":\"iri-reference\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid IRI",
          data: "\"http://\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/?\u{2202}\u{E9}\u{153}=\u{3C0}\u{EE}x#\u{3C0}\u{EE}\u{FC}x\"",
          valid: true,
        },
        {
          desc: "a valid protocol-relative IRI Reference",
          data: "\"//\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/?\u{2202}\u{E9}\u{153}=\u{3C0}\u{EE}x#\u{3C0}\u{EE}\u{FC}x\"",
          valid: true,
        },
        {
          desc: "a valid relative IRI Reference",
          data: "\"/\u{E2}\u{3C0}\u{3C0}\"",
          valid: true,
        },
        {
          desc: "an invalid IRI Reference",
          data: "\"\\\\\\\\WINDOWS\\\\fil\u{EB}\u{DF}\u{E5}r\u{E9}\"",
          valid: false,
        },
        {
          desc: "a valid IRI Reference",
          data: "\"\u{E2}\u{3C0}\u{3C0}\"",
          valid: true,
        },
        {
          desc: "a valid IRI fragment",
          data: "\"#\u{192}r\u{E4}gm\u{EA}nt\"",
          valid: true,
        },
        {
          desc: "an invalid IRI fragment",
          data: "\"#\u{192}r\u{E4}g\\\\m\u{EA}nt\"",
          valid: false,
        },
        {
          desc: "an embedded IPv4 with a leading zero is invalid",
          data: "\"//[::ffff:192.168.0.01]/p\"",
          valid: false,
        },
        {
          desc: "a valid protocol-relative IRI Reference with a compressed IPv6 host",
          data: "\"//[2001:db8::1]/p\"",
          valid: true,
        },
        {
          desc: "a valid relative IRI Reference with a supplementary-plane character",
          data: "\"/\u{E2}\u{3C0}\u{3C0}/\u{10300}\"",
          valid: true,
        },
        {
          desc: "a query-only IRI Reference with a supplementary private-use char",
          data: "\"?q=\u{F0000}\"",
          valid: true,
        },
        {
          desc: "a trailing newline after a valid IRI Reference is invalid",
          data: "\"/\u{E2}\u{3C0}\u{3C0}\\n\"",
          valid: false,
        },
        {
          desc: "invalid percent-encoding with non-hex digits",
          data: "\"/%6G\"",
          valid: false,
        },
        {
          desc: "incomplete percent-encoding triplet",
          data: "\"/%A\"",
          valid: false,
        },
        { desc: "lone percent sign is invalid", data: "\"/%\"", valid: false, },
        {
          desc: "a non-numeric port in a network-path reference is invalid",
          data: "\"//\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r:abc/p\"",
          valid: false,
        },
        {
          desc: "more than one at-sign in the authority is invalid",
          data: "\"//\u{E2}@b@\u{192}\u{F8}\u{F8}.\u{DF}\u{E5}r/\"",
          valid: false,
        },
        {
          desc: "a colon in the first segment of a relative-path reference",
          data: "\"\u{E2}:b\"",
          valid: false,
        },
        {
          desc: "a colon in the first segment preceded by a dot-segment",
          data: "\"./\u{E2}:b\"",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/format-uri-template" {
  run_suite_file("format-uri-template.json", [
    {
      desc: "validation of non-string uri-template values",
      schema: "{\"format\":\"uri-template\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "uri-template format annotation",
      schema: "{\"format\":\"uri-template\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid uri-template string is only an annotation by default",
          data: "\"http://example.com/dictionary/{term:1}/{term\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of URI-Templates",
      schema: "{\"format\":\"uri-template\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid uri-template",
          data: "\"http://example.com/dictionary/{term:1}/{term}\"",
          valid: true,
        },
        {
          desc: "an invalid uri-template",
          data: "\"http://example.com/dictionary/{term:1}/{term\"",
          valid: false,
        },
        {
          desc: "a valid uri-template without variables",
          data: "\"http://example.com/dictionary\"",
          valid: true,
        },
        {
          desc: "a valid relative uri-template",
          data: "\"dictionary/{term:1}/{term}\"",
          valid: true,
        },
        {
          desc: "an empty expression is invalid",
          data: "\"{}\"",
          valid: false,
        },
        {
          desc: "an empty varspec inside the variable list is invalid",
          data: "\"{a,,b}\"",
          valid: false,
        },
        {
          desc: "a zero prefix max-length is invalid",
          data: "\"{v:0}\"",
          valid: false,
        },
        {
          desc: "a five-digit prefix max-length is invalid",
          data: "\"{v:10000}\"",
          valid: false,
        },
        {
          desc: "an empty string is a valid uri-template",
          data: "\"\"",
          valid: true,
        },
        {
          desc: "an unmatched closing brace is invalid",
          data: "\"foo}bar\"",
          valid: false,
        },
        {
          desc: "a percent-encoded triplet in a literal is valid",
          data: "\"a%41b\"",
          valid: true,
        },
        {
          desc: "a literal with a lone percent sign is invalid",
          data: "\"a%\"",
          valid: false,
        },
        {
          desc: "a literal with an incomplete percent-encoded triplet is invalid",
          data: "\"a%4\"",
          valid: false,
        },
        {
          desc: "a literal with non-hex percent encoding is invalid",
          data: "\"a%GG\"",
          valid: false,
        },
        {
          desc: "a supplementary plane character in a literal is valid",
          data: "\"a\\ud83d\\ude00b\"",
          valid: true,
        },
        {
          desc: "a private-use character in a literal is valid",
          data: "\"a\\ue000b\"",
          valid: true,
        },
        {
          desc: "a supplementary private-use character in a literal is valid",
          data: "\"a\\udb80\\udc00b\"",
          valid: true,
        },
        {
          desc: "reserved expansion operator",
          data: "\"{+var}\"",
          valid: true,
        },
        {
          desc: "fragment expansion operator",
          data: "\"{#var}\"",
          valid: true,
        },
        { desc: "label expansion operator", data: "\"{.var}\"", valid: true, },
        {
          desc: "path segment expansion operator",
          data: "\"{/var}\"",
          valid: true,
        },
        {
          desc: "path style parameter expansion operator",
          data: "\"{;var}\"",
          valid: true,
        },
        {
          desc: "form style query expansion operator",
          data: "\"{?var}\"",
          valid: true,
        },
        {
          desc: "form style query continuation operator",
          data: "\"{&var}\"",
          valid: true,
        },
        {
          desc: "the explode modifier is valid",
          data: "\"{var*}\"",
          valid: true,
        },
        {
          desc: "combined prefix and explode modifiers are invalid",
          data: "\"{var:1*}\"",
          valid: false,
        },
        {
          desc: "a variable list with more than one varspec is valid",
          data: "\"{x,y}\"",
          valid: true,
        },
        {
          desc: "a dotted variable name is valid",
          data: "\"{a.b}\"",
          valid: true,
        },
        {
          desc: "a trailing dot in a variable name is invalid",
          data: "\"{a.}\"",
          valid: false,
        },
        {
          desc: "a double dot in a variable name is invalid",
          data: "\"{a..b}\"",
          valid: false,
        },
        {
          desc: "a variable name may start with a percent-encoded triplet",
          data: "\"{%41}\"",
          valid: true,
        },
        {
          desc: "a variable name with a lone percent sign is invalid",
          data: "\"{%}\"",
          valid: false,
        },
        {
          desc: "a variable name with an incomplete percent-encoded triplet is invalid",
          data: "\"{%4}\"",
          valid: false,
        },
        {
          desc: "a variable name with non-hex percent encoding is invalid",
          data: "\"{%GG}\"",
          valid: false,
        },
        {
          desc: "a four-digit prefix max-length is valid",
          data: "\"{v:1000}\"",
          valid: true,
        },
        {
          desc: "a leading zero in the prefix max-length is invalid",
          data: "\"{v:01}\"",
          valid: false,
        },
        {
          desc: "a space in a literal is invalid",
          data: "\"a b\"",
          valid: false,
        },
        {
          desc: "a double quote in a literal is invalid",
          data: "\"a\\\"b\"",
          valid: false,
        },
        {
          desc: "a less-than sign in a literal is invalid",
          data: "\"a<b\"",
          valid: false,
        },
        {
          desc: "a greater-than sign in a literal is invalid",
          data: "\"a>b\"",
          valid: false,
        },
        {
          desc: "a backslash in a literal is invalid",
          data: "\"a\\\\b\"",
          valid: false,
        },
        {
          desc: "a caret in a literal is invalid",
          data: "\"a^b\"",
          valid: false,
        },
        {
          desc: "a backtick in a literal is invalid",
          data: "\"a`b\"",
          valid: false,
        },
        {
          desc: "a vertical bar in a literal is invalid",
          data: "\"a|b\"",
          valid: false,
        },
        {
          desc: "a delete character in a literal is invalid",
          data: "\"a\\u007fb\"",
          valid: false,
        },
        {
          desc: "a tab in a literal is invalid",
          data: "\"a\\tb\"",
          valid: false,
        },
        {
          desc: "a trailing line feed is invalid",
          data: "\"http://example.com/\\n\"",
          valid: false,
        },
        {
          desc: "a trailing comma in the variable list is invalid",
          data: "\"{a,}\"",
          valid: false,
        },
        {
          desc: "a default value in a varspec is invalid",
          data: "\"{var=def}\"",
          valid: false,
        },
        {
          desc: "an operator in place of the first varspec is invalid",
          data: "\"{,+var}\"",
          valid: false,
        },
        {
          desc: "an apostrophe in a literal is valid",
          data: "\"a'b\"",
          valid: true,
        },
      ],
    },
  ])
}
