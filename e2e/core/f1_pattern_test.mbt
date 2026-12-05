// Copyright 2026 eprogressing
//
// Original MoonBit E2E test code in this file is licensed under the Apache
// License, Version 2.0 (see LICENSE and NOTICE).

///|
fn assert_schema_unsupported(schema : String) -> Unit raise {
  let err = @harness.assert_schema_error(schema)
  match err {
    UnsupportedSchema(msg) => assert_true(msg.length() > 0)
    _ => fail("expected UnsupportedSchema error, got: \{err}")
  }
  match @gbnf.json_schema_to_gbnf(schema) {
    Err(UnsupportedSchema(msg)) => assert_true(msg.length() > 0)
    Err(other) =>
      fail("expected json_schema_to_gbnf UnsupportedSchema, got: \{other}")
    Ok(g) =>
      fail("expected json_schema_to_gbnf to fail, but succeeded with: \{g}")
  }
}

///|
test "E2-F1-T1-01 pattern literals concatenation and json_schema_to_gbnf parity" {
  let schema =
    #|{"type": "string", "pattern": "^hello-world_1$"}
  let gbnf = match @gbnf.json_schema_to_gbnf(schema) {
    Ok(g) => g
    Err(e) => fail("expected json_schema_to_gbnf to succeed, got: \{e}")
  }
  let cg_from_gbnf = @harness.compile_gbnf_ok(gbnf)
  let cg_direct = @harness.compile_schema_ok(schema)
  let positives = ["\"hello-world_1\"", "  \"hello-world_1\"  "]
  let negatives = [
    "\"hello-world_2\"", "\"hello-world_1x\"", "\"xhello-world_1\"", "\"\"", "hello-world_1",
  ]
  for p in positives {
    @harness.assert_schema_accepts(schema, p)
    assert_true(cg_direct.matches(p))
    assert_true(cg_from_gbnf.matches(p))
  }
  for n in negatives {
    @harness.assert_schema_rejects(schema, n)
    assert_false(cg_direct.matches(n))
    assert_false(cg_from_gbnf.matches(n))
  }
}

///|
test "E2-F1-T1-02 pattern character classes and shorthands d w s" {
  let schema_a =
    #|{"type": "string", "pattern": "^[a-z]{2}\\d+[^0-9]$"}
  @harness.assert_schema_accepts(schema_a, "\"ab12z\"")
  @harness.assert_schema_accepts(schema_a, "\"xy0!\"")
  @harness.assert_schema_rejects(schema_a, "\"AB12z\"")
  @harness.assert_schema_rejects(schema_a, "\"a12z\"")
  @harness.assert_schema_rejects(schema_a, "\"ab129\"")
  let schema_b =
    #|{"type": "string", "pattern": "^\\w+\\s\\d+$"}
  @harness.assert_schema_accepts(schema_b, "\"user_01 42\"")
  @harness.assert_schema_accepts(schema_b, "\"A\\t7\"")
  @harness.assert_schema_rejects(schema_b, "\"user-01 42\"")
  @harness.assert_schema_rejects(schema_b, "\"user_0142\"")
  @harness.assert_schema_rejects(schema_b, "\"user_01  42\"")
}

///|
test "E2-F1-T1-03 pattern quantifiers star plus question and brace bounds" {
  let schema =
    #|{"type": "string", "pattern": "^a*b+c?d{2}e{1,3}f{2,}$"}
  @harness.assert_schema_accepts(schema, "\"bddeefff\"")
  @harness.assert_schema_accepts(schema, "\"aaabbbcddeeeff\"")
  @harness.assert_schema_accepts(schema, "\"bddeff\"")
  @harness.assert_schema_rejects(schema, "\"ddeefff\"")
  @harness.assert_schema_rejects(schema, "\"bddfff\"")
  @harness.assert_schema_rejects(schema, "\"bddeeeeff\"")
  @harness.assert_schema_rejects(schema, "\"bddeef\"")
  @harness.assert_schema_rejects(schema, "\"bccddeff\"")
  @harness.assert_schema_rejects(schema, "\"bdfff\"")
}

///|
test "E2-F1-T1-04 pattern grouping alternation and non-capturing groups" {
  let schema =
    #|{"type": "string", "pattern": "^(ab|cd)+(?:ef|gh)?$"}
  @harness.assert_schema_accepts(schema, "\"ab\"")
  @harness.assert_schema_accepts(schema, "\"cdabef\"")
  @harness.assert_schema_accepts(schema, "\"abcdcdgh\"")
  @harness.assert_schema_rejects(schema, "\"\"")
  @harness.assert_schema_rejects(schema, "\"ef\"")
  @harness.assert_schema_rejects(schema, "\"abefgh\"")
  @harness.assert_schema_rejects(schema, "\"ac\"")
}

///|
test "E2-F1-T1-05 pattern anchored vs unanchored substring semantics" {
  let schema_a =
    #|{"type": "string", "pattern": "foo"}
  @harness.assert_schema_accepts(schema_a, "\"foo\"")
  @harness.assert_schema_accepts(schema_a, "\"xxfooyy\"")
  @harness.assert_schema_accepts(schema_a, "\"\\nfoo\\n\"")
  @harness.assert_schema_accepts(schema_a, "\"\\\"foo\\\"\"")
  @harness.assert_schema_rejects(schema_a, "\"fo\"")
  @harness.assert_schema_rejects(schema_a, "\"f o o\"")
  @harness.assert_schema_rejects(schema_a, "\"bar\"")
  let schema_b =
    #|{"type": "string", "pattern": "^foo"}
  @harness.assert_schema_accepts(schema_b, "\"foobar\"")
  @harness.assert_schema_rejects(schema_b, "\"xfoo\"")
  let schema_c =
    #|{"type": "string", "pattern": "foo$"}
  @harness.assert_schema_accepts(schema_c, "\"xfoo\"")
  @harness.assert_schema_rejects(schema_c, "\"foox\"")
  let schema_d =
    #|{"type": "string", "pattern": "^a|b$"}
  @harness.assert_schema_accepts(schema_d, "\"axy\"")
  @harness.assert_schema_accepts(schema_d, "\"xyb\"")
  @harness.assert_schema_rejects(schema_d, "\"xay\"")
  @harness.assert_schema_rejects(schema_d, "\"xby\"")
}

///|
test "E2-F1-T1-06 pattern json string escaping and trajectory stepping" {
  let schema_a =
    #|{"type": "string", "pattern": "^a\"b\\\\c\\nd$"}
  let valid_a =
    #|"a\"b\\c\nd"
  let neg_literal_backslash_n =
    #|"a\"b\\c\\nd"
  let neg_unescaped_quote =
    #|"a"b\\c\nd"
  let neg_invalid_escape =
    #|"a\"b\c\nd"
  @harness.assert_schema_accepts(schema_a, valid_a)
  @harness.assert_schema_rejects(schema_a, neg_literal_backslash_n)
  @harness.assert_schema_rejects(schema_a, neg_unescaped_quote)
  @harness.assert_schema_rejects(schema_a, neg_invalid_escape)
  let schema_b =
    #|{"type": "string", "pattern": "^[A-Z]{3}$"}
  let traj = @harness.decode_schema_trajectory(schema_b, ["\"", "AB", "C", "\""])
  assert_eq(traj.all_accepted, true)
  assert_eq(traj.accepted_count, 4)
  assert_eq(traj.is_complete, true)
  assert_eq(traj.consumed, "\"ABC\"")
  assert_eq(traj.step_complete, [false, false, false, true])
}

///|
test "E2-F1-T2-01 pattern rejects backreferences and lookarounds" {
  let schemas = [
    (
      #|{"type": "string", "pattern": "(a)\\1"}
    ),
    (
      #|{"type": "string", "pattern": "(?<x>a)\\k<x>"}
    ),
    (
      #|{"type": "string", "pattern": "(?=a)b"}
    ),
    (
      #|{"type": "string", "pattern": "(?!a)b"}
    ),
    (
      #|{"type": "string", "pattern": "(?<=a)b"}
    ),
    (
      #|{"type": "string", "pattern": "(?<!a)b"}
    ),
  ]
  for s in schemas {
    assert_schema_unsupported(s)
  }
}

///|
test "E2-F1-T2-02 pattern rejects word boundaries unicode props inline flags and invalid syntax" {
  let schemas = [
    (
      #|{"type": "string", "pattern": "\\bword\\b"}
    ),
    (
      #|{"type": "string", "pattern": "\\Bword"}
    ),
    (
      #|{"type": "string", "pattern": "\\p{Letter}"}
    ),
    (
      #|{"type": "string", "pattern": "(?i:abc)"}
    ),
    (
      #|{"type": "string", "pattern": "a++"}
    ),
    (
      #|{"type": "string", "pattern": "[z-a]"}
    ),
    (
      #|{"type": "string", "pattern": "a{5,2}"}
    ),
    (
      #|{"type": "string", "pattern": "(unclosed"}
    ),
    (
      #|{"type": "string", "pattern": "[unclosed"}
    ),
    (
      #|{"type": "string", "pattern": "*abc"}
    ),
    (
      #|{"type": "string", "pattern": "abc\\"}
    ),
  ]
  for s in schemas {
    assert_schema_unsupported(s)
  }
}

///|
test "E2-F1-T2-03 pattern empty string vs anchored empty" {
  let schema_a =
    #|{"type": "string", "pattern": ""}
  @harness.assert_schema_accepts(schema_a, "\"\"")
  @harness.assert_schema_accepts(schema_a, "\"abc\"")
  @harness.assert_schema_accepts(schema_a, "\"123\\n\"")
  @harness.assert_schema_rejects(schema_a, "123")
  @harness.assert_schema_rejects(schema_a, "")
  let schema_b =
    #|{"type": "string", "pattern": "^$"}
  @harness.assert_schema_accepts(schema_b, "\"\"")
  @harness.assert_schema_accepts(schema_b, " \"\" ")
  @harness.assert_schema_rejects(schema_b, "\"a\"")
  @harness.assert_schema_rejects(schema_b, "\" \"")
  @harness.assert_schema_rejects(schema_b, "\"\\n\"")
}

///|
test "E2-F1-T2-04 pattern dot excludes newline and raw unescaped json quotes or backslashes" {
  let schema =
    #|{"type": "string", "pattern": "^.$"}
  @harness.assert_schema_accepts(schema, "\"a\"")
  @harness.assert_schema_accepts(schema, "\" \"")
  @harness.assert_schema_accepts(schema, "\"\\\"\"")
  @harness.assert_schema_accepts(schema, "\"\\\\\"")
  @harness.assert_schema_accepts(schema, "\"\\t\"")
  @harness.assert_schema_accepts(schema, "\"中\"")
  @harness.assert_schema_rejects(schema, "\"\"")
  @harness.assert_schema_rejects(schema, "\"ab\"")
  @harness.assert_schema_rejects(schema, "\"\\n\"")
  @harness.assert_schema_rejects(schema, "\"\\r\"")
  @harness.assert_schema_rejects(schema, "\"\\u000a\"")
  @harness.assert_schema_rejects(schema, "\"\\u2028\"")
  @harness.assert_schema_rejects(schema, "\"\\u2029\"")
  let raw_quote =
    #|"""
  let raw_backslash =
    #|"\"
  @harness.assert_schema_rejects(schema, raw_quote)
  @harness.assert_schema_rejects(schema, raw_backslash)
  @harness.assert_schema_rejects(schema, "\"\n\"")
}

///|
test "E2-F1-T2-05 pattern rejects mid-pattern impossible anchors" {
  let schemas = [
    (
      #|{"type": "string", "pattern": "a^b"}
    ),
    (
      #|{"type": "string", "pattern": "a$b"}
    ),
    (
      #|{"type": "string", "pattern": "^a^b$"}
    ),
    (
      #|{"type": "string", "pattern": "a$b$"}
    ),
  ]
  for s in schemas {
    assert_schema_unsupported(s)
  }
}

///|
test "E2-F1-T2-06 pattern negated char class enforces json string safety" {
  let schema_a =
    #|{"type": "string", "pattern": "^[^a]+$"}
  @harness.assert_schema_accepts(schema_a, "\"bcd\"")
  @harness.assert_schema_accepts(schema_a, "\"\\\"\"")
  @harness.assert_schema_accepts(schema_a, "\"\\n\"")
  @harness.assert_schema_accepts(schema_a, "\"\\\\\"")
  @harness.assert_schema_rejects(schema_a, "\"a\"")
  @harness.assert_schema_rejects(schema_a, "\"bac\"")
  @harness.assert_schema_rejects(schema_a, "\"\"")
  let raw_quote =
    #|"""
  let raw_backslash =
    #|"\"
  @harness.assert_schema_rejects(schema_a, raw_quote)
  @harness.assert_schema_rejects(schema_a, raw_backslash)
  @harness.assert_schema_rejects(schema_a, "\"\n\"")
  let schema_b =
    #|{"type": "string", "pattern": "^[^\"\\\\]+$"}
  @harness.assert_schema_accepts(schema_b, "\"hello\\nworld\"")
  @harness.assert_schema_accepts(schema_b, "\"abc\"")
  @harness.assert_schema_rejects(schema_b, "\"a\\\"b\"")
  @harness.assert_schema_rejects(schema_b, "\"a\\\\b\"")
}
