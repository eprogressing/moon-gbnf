///|
fn compile_regex_raw(pat : String) -> @moon-gbnf.CompiledGrammar {
  let gbnf = @moon-gbnf.regex_to_gbnf(pat).unwrap()
  @moon-gbnf.compile(gbnf).unwrap()
}

///|
fn compile_regex_json(pat : String) -> @moon-gbnf.CompiledGrammar {
  let expr = @moon-gbnf.regex_to_expr(pat, json_string=true).unwrap()
  let gbnf = match expr {
    Literal(codes) if codes.length() == 0 => "root ::= \"\\\"\\\"\""
    _ => "root ::= \"\\\"\" (\{expr.to_gbnf()}) \"\\\"\""
  }
  @moon-gbnf.compile(gbnf).unwrap()
}

///|
test "regex raw: empty pattern matches empty and non-empty strings" {
  let cg = compile_regex_raw("")
  assert_eq(cg.matches(""), true)
  assert_eq(cg.matches("abc"), true)
  assert_eq(cg.matches("a\nb"), true)
}

///|
test "regex raw: exact anchors ^$ and bare ^ and $" {
  let exact_empty = compile_regex_raw("^$")
  assert_eq(exact_empty.matches(""), true)
  assert_eq(exact_empty.matches("a"), false)

  let start_only = compile_regex_raw("^")
  assert_eq(start_only.matches(""), true)
  assert_eq(start_only.matches("abc"), true)

  let end_only = compile_regex_raw("$")
  assert_eq(end_only.matches(""), true)
  assert_eq(end_only.matches("abc"), true)
}

///|
test "regex raw: unanchored vs anchored literals" {
  let unanchored = compile_regex_raw("foo")
  assert_eq(unanchored.matches("foo"), true)
  assert_eq(unanchored.matches("xxfooyy"), true)
  assert_eq(unanchored.matches("fob"), false)

  let anchored_prefix = compile_regex_raw("^foo")
  assert_eq(anchored_prefix.matches("foobar"), true)
  assert_eq(anchored_prefix.matches("xfoo"), false)

  let anchored_suffix = compile_regex_raw("foo$")
  assert_eq(anchored_suffix.matches("barfoo"), true)
  assert_eq(anchored_suffix.matches("foox"), false)

  let exact = compile_regex_raw("^foo$")
  assert_eq(exact.matches("foo"), true)
  assert_eq(exact.matches("foobar"), false)
  assert_eq(exact.matches("xfoo"), false)
}

///|
test "regex raw: alternation and precedence with anchors" {
  let cg = compile_regex_raw("^a|b$")
  assert_eq(cg.matches("axyz"), true)
  assert_eq(cg.matches("xyzb"), true)
  assert_eq(cg.matches("xay"), false)
  assert_eq(cg.matches("xbz"), false)

  let grouped = compile_regex_raw("^(cat|dog)$")
  assert_eq(grouped.matches("cat"), true)
  assert_eq(grouped.matches("dog"), true)
  assert_eq(grouped.matches("cats"), false)
  assert_eq(grouped.matches("adog"), false)

  let multi = compile_regex_raw("^a$|^b$")
  assert_eq(multi.matches("a"), true)
  assert_eq(multi.matches("b"), true)
  assert_eq(multi.matches("ab"), false)
}

///|
test "regex raw: partial anchors in sequence and repetition" {
  let cg1 = compile_regex_raw("(^a|b)c")
  assert_eq(cg1.matches("ac"), true)
  assert_eq(cg1.matches("xbc"), true)
  assert_eq(cg1.matches("xac"), false)

  let cg2 = compile_regex_raw("a(^b|c)")
  assert_eq(cg2.matches("ac"), true)
  assert_eq(cg2.matches("ab"), false)

  let cg3 = compile_regex_raw("a?^b")
  assert_eq(cg3.matches("b"), true)
  assert_eq(cg3.matches("ab"), false)

  let cg4 = compile_regex_raw("(^a)+")
  assert_eq(cg4.matches("a"), true)
  assert_eq(cg4.matches("axyz"), true)
  assert_eq(cg4.matches("xa"), false)

  let cg5 = compile_regex_raw("(^a)*")
  assert_eq(cg5.matches(""), true)
  assert_eq(cg5.matches("a"), true)
  assert_eq(cg5.matches("b"), true)

  let cg6 = compile_regex_raw("(^a|b$){2}")
  assert_eq(cg6.matches("ab"), true)
  assert_eq(cg6.matches("xab"), false)
  assert_eq(cg6.matches("abx"), false)
}

///|
test "regex raw: empty branches in alternation" {
  let cg1 = compile_regex_raw("^(a|)$")
  assert_eq(cg1.matches("a"), true)
  assert_eq(cg1.matches(""), true)
  assert_eq(cg1.matches("b"), false)

  let cg2 = compile_regex_raw("^(|a||b)$")
  assert_eq(cg2.matches(""), true)
  assert_eq(cg2.matches("a"), true)
  assert_eq(cg2.matches("b"), true)
  assert_eq(cg2.matches("ab"), false)
}

///|
test "regex raw: basic quantifiers star plus question" {
  let cg = compile_regex_raw("^ab*c+d?$")
  assert_eq(cg.matches("ac"), true)
  assert_eq(cg.matches("abbbcccd"), true)
  assert_eq(cg.matches("ab"), false)
  assert_eq(cg.matches("acdd"), false)
}

///|
test "regex raw: bounded quantifiers {m}, {m,}, {m,n}, {0}, {0,0}" {
  let exact3 = compile_regex_raw("^a{3}$")
  assert_eq(exact3.matches("aaa"), true)
  assert_eq(exact3.matches("aa"), false)
  assert_eq(exact3.matches("aaaa"), false)

  let at_least2 = compile_regex_raw("^a{2,}$")
  assert_eq(at_least2.matches("a"), false)
  assert_eq(at_least2.matches("aa"), true)
  assert_eq(at_least2.matches("aaaaa"), true)

  let range2_4 = compile_regex_raw("^a{2,4}$")
  assert_eq(range2_4.matches("a"), false)
  assert_eq(range2_4.matches("aa"), true)
  assert_eq(range2_4.matches("aaaa"), true)
  assert_eq(range2_4.matches("aaaaa"), false)

  let zero_exact = compile_regex_raw("^ab{0}c{0,0}d$")
  assert_eq(zero_exact.matches("ad"), true)
  assert_eq(zero_exact.matches("abd"), false)
}

///|
test "regex raw: lazy quantifiers *? +? ?? {m,n}?" {
  let cg = compile_regex_raw("^a+?b*?c??d{1,2}?$")
  assert_eq(cg.matches("ad"), true)
  assert_eq(cg.matches("aaabbcdd"), true)
  assert_eq(cg.matches("d"), false)
  assert_eq(cg.matches("addd"), false)
}

///|
test "regex raw: non-capturing groups and nested groups" {
  let cg = compile_regex_raw("^(?:(?:ab)+|(?:cd){2})$")
  assert_eq(cg.matches("ab"), true)
  assert_eq(cg.matches("ababab"), true)
  assert_eq(cg.matches("cdcd"), true)
  assert_eq(cg.matches("cd"), false)
  assert_eq(cg.matches("abcd"), false)
}

///|
test "regex raw: escaped metacharacters and literal right brace" {
  let cg = compile_regex_raw("^\\.\\*\\+\\?\\(\\)\\[\\]\\{\\}\\|\\\\\\/\\^\\$$")
  assert_eq(cg.matches(".*+?()[]{}|\\/^$"), true)
  assert_eq(cg.matches("a*+?()[]{}|\\/^$"), false)
}

///|
test "regex raw: control, hex, unicode, and surrogate pair escapes" {
  let cg = compile_regex_raw(
    "^\\n\\r\\t\\f\\v\\0\\cA\\x41\\u0042\\u{1F600}\\uD83D\\uDE03$",
  )
  assert_eq(cg.matches("\n\r\t\u{0C}\u{0B}\u{00}\u{01}AB😀😃"), true)
  assert_eq(cg.matches("\n\r\t\u{0C}\u{0B}\u{00}\u{01}AB😀"), false)
}

///|
test "regex raw: dot excludes LF, CR, U+2028, U+2029" {
  let cg = compile_regex_raw("^.$")
  assert_eq(cg.matches("a"), true)
  assert_eq(cg.matches("中"), true)
  assert_eq(cg.matches("😀"), true)
  assert_eq(cg.matches("\n"), false)
  assert_eq(cg.matches("\r"), false)
  assert_eq(cg.matches("\u{2028}"), false)
  assert_eq(cg.matches("\u{2029}"), false)
}

///|
test "regex raw: shorthand \\d \\D \\w \\W \\s \\S" {
  let d = compile_regex_raw("^\\d+$")
  assert_eq(d.matches("0129"), true)
  assert_eq(d.matches("a"), false)

  let big_d = compile_regex_raw("^\\D$")
  assert_eq(big_d.matches("a"), true)
  assert_eq(big_d.matches("5"), false)

  let w = compile_regex_raw("^\\w+$")
  assert_eq(w.matches("abc_XYZ_09"), true)
  assert_eq(w.matches("a-b"), false)

  let big_w = compile_regex_raw("^\\W$")
  assert_eq(big_w.matches("-"), true)
  assert_eq(big_w.matches("_"), false)

  let s = compile_regex_raw("^\\s+$")
  assert_eq(s.matches(" \t\n\r\u{00A0}\u{2028}\u{3000}\u{FEFF}"), true)
  assert_eq(s.matches("\u{180E}"), false)
  assert_eq(s.matches("a"), false)

  let big_s = compile_regex_raw("^\\S$")
  assert_eq(big_s.matches("x"), true)
  assert_eq(big_s.matches(" "), false)
}

///|
test "regex raw: character classes, negation, dashes, brackets, and unicode" {
  let cg1 = compile_regex_raw("^[a-z0-9_-]+$")
  assert_eq(cg1.matches("abc_09-z"), true)
  assert_eq(cg1.matches("A"), false)

  let cg2 = compile_regex_raw("^[^0-9]+$")
  assert_eq(cg2.matches("hello\n"), true)
  assert_eq(cg2.matches("a1"), false)

  let cg3 = compile_regex_raw("^[^]$")
  assert_eq(cg3.matches("\n"), true)
  assert_eq(cg3.matches("z"), true)

  let cg4 = compile_regex_raw("^[\\]a-]$")
  assert_eq(cg4.matches("]"), true)
  assert_eq(cg4.matches("a"), true)
  assert_eq(cg4.matches("-"), true)
  assert_eq(cg4.matches("b"), false)

  let cg5 = compile_regex_raw("^[--0]+$")
  assert_eq(cg5.matches("-./0"), true)
  assert_eq(cg5.matches("1"), false)

  let cg6 = compile_regex_raw("^[\\b\\d]+$")
  assert_eq(cg6.matches("\u{08}7"), true)
  assert_eq(cg6.matches("b"), false)

  let cg7 = compile_regex_raw("^[ぁ-ゟ]+$")
  assert_eq(cg7.matches("あいう"), true)
  assert_eq(cg7.matches("ア"), false)
}

///|
test "regex json_string: literals, quotes, backslashes, and escapes" {
  let cg = compile_regex_json("^a\"b\\\\c\\nd\\te\\/f$")
  assert_eq(cg.matches("\"a\\\"b\\\\c\\nd\\te/f\""), true)
  assert_eq(cg.matches("\"a\\\"b\\\\c\\nd\\te\\/f\""), true)
  assert_eq(cg.matches("\"a\\\"bc\\nd\\te/f\""), false)
}

///|
test "regex json_string: control chars [\\b], \\f, \\v, \\0 encoded safely" {
  let cg = compile_regex_json("^[\\b]\\f\\v\\0$")
  assert_eq(cg.matches("\"\\b\\f\\u000b\\u0000\""), true)
  assert_eq(cg.matches("\"\\b\\f\\u000B\\u0000\""), true)
  assert_eq(cg.matches("\"bfv0\""), false)
}

///|
test "regex json_string: [^\\\"]+ rejects escaped quote and \\u0022" {
  let cg = compile_regex_json("^[^\"]+$")
  assert_eq(cg.matches("\"hello\\nworld\""), true)
  assert_eq(cg.matches("\"hello\\\\world\""), true)
  assert_eq(cg.matches("\"bad\\\"quote\""), false)
  assert_eq(cg.matches("\"bad\\u0022quote\""), false)
}

///|
test "regex json_string: dot rejects \\n, \\r, \\u000a, \\u000d, \\u2028" {
  let cg = compile_regex_json("^.$")
  assert_eq(cg.matches("\"a\""), true)
  assert_eq(cg.matches("\"\\\"\""), true)
  assert_eq(cg.matches("\"\\\\\""), true)
  assert_eq(cg.matches("\"\\t\""), true)
  assert_eq(cg.matches("\"\\u0041\""), true)
  assert_eq(cg.matches("\"\\n\""), false)
  assert_eq(cg.matches("\"\\r\""), false)
  assert_eq(cg.matches("\"\\u000a\""), false)
  assert_eq(cg.matches("\"\\u000D\""), false)
  assert_eq(cg.matches("\"\\u2028\""), false)
}

///|
test "regex json_string: [\\s\\S] matches escaped newline, quote, and unicode" {
  let cg = compile_regex_json("^[\\s\\S]+$")
  assert_eq(cg.matches("\"line1\\n\\\"quoted\\\"\\u4E2D\""), true)
  assert_eq(cg.matches("\"\""), false)
}

///|
test "regex json_string: unanchored pattern matches anywhere inside json string" {
  let cg = compile_regex_json("ok-[0-9]{2}")
  assert_eq(cg.matches("\"prefix \\\"ok-42\\\" suffix\""), true)
  assert_eq(cg.matches("\"ok-4\""), false)
}

///|
test "regex errors: backreferences \\1..\\9 and \\k<name>" {
  assert_eq(
    @moon-gbnf.regex_to_expr("(a)\\1"),
    Err(
      @moon-gbnf.RegexError::UnsupportedFeature(
        "Backreferences (\\1..\\9) are not supported",
      ),
    ),
  )
  assert_eq(
    @moon-gbnf.regex_to_expr("a\\k<foo>"),
    Err(
      @moon-gbnf.RegexError::UnsupportedFeature(
        "Named backreferences (\\k<...>) are not supported",
      ),
    ),
  )
}

///|
fn expect_unsupported_regex(pat : String) -> Unit {
  match @moon-gbnf.regex_to_expr(pat) {
    Err(@moon-gbnf.RegexError::UnsupportedFeature(_)) => ()
    Err(@moon-gbnf.RegexError::InvalidSyntax(msg)) =>
      abort("expected UnsupportedFeature for \{pat}, got InvalidSyntax: \{msg}")
    Ok(_) => abort("expected UnsupportedFeature for \{pat}, got Ok")
  }
}

///|
fn expect_invalid_regex(pat : String) -> Unit {
  match @moon-gbnf.regex_to_expr(pat) {
    Err(@moon-gbnf.RegexError::InvalidSyntax(_)) => ()
    Err(@moon-gbnf.RegexError::UnsupportedFeature(msg)) =>
      abort("expected InvalidSyntax for \{pat}, got UnsupportedFeature: \{msg}")
    Ok(_) => abort("expected InvalidSyntax for \{pat}, got Ok")
  }
}

///|
test "regex errors: lookaheads and lookbehinds" {
  expect_unsupported_regex("(?=a)b")
  expect_unsupported_regex("(?!a)b")
  expect_unsupported_regex("(?<=a)b")
  expect_unsupported_regex("(?<!a)b")
}

///|
test "regex errors: word boundaries, unicode properties, flags, atomic, named groups" {
  let cases = [
    "\\bword\\b", "\\B", "\\p{Letter}", "\\P{Nd}", "(?i:abc)", "(?>a+)", "(?<id>a+)",
    "\\Afoo", "\\Z", "\\01",
  ]
  for pat in cases {
    expect_unsupported_regex(pat)
  }
}

///|
test "regex errors: possessive quantifiers and quantifier limit" {
  let cases = ["a*+", "a++", "a?+", "a{1,2}+", "a{1001}", "a{0,1001}"]
  for pat in cases {
    expect_unsupported_regex(pat)
  }
  // Exact boundary 1000 succeeds
  match @moon-gbnf.regex_to_expr("^a{1000}$") {
    Ok(_) => ()
    Err(e) => abort("expected 1000 bound to succeed, got \{e}")
  }
}

///|
test "regex errors: impossible or mid-pattern anchors" {
  let cases = ["a^b", "a$b", "(a^)+", "(^a$){2}", "$a", "b^"]
  for pat in cases {
    expect_unsupported_regex(pat)
  }
}

///|
test "regex errors: invalid syntax cases" {
  let cases = [
    "[z-a]", "[]", "a{5,2}", "(abc", "abc)", "[abc", "abc\\", "a{2", "a{abc}", "a{}",
    "*a", "+a", "?a", "{2}a", "^*", "$+", "a**", "a{2}{3}", "a*?+", "\\x1", "\\u12",
    "\\u{}", "\\u{110000}", "\\uD800", "\\c1", "\\q", "[\\d-a]", "[a-\\d]",
  ]
  for pat in cases {
    expect_invalid_regex(pat)
  }
}

///|
test "regex errors: invalid rule_name and nesting depth limit" {
  match @moon-gbnf.regex_to_gbnf("abc", rule_name="1bad") {
    Err(@moon-gbnf.RegexError::InvalidSyntax(_)) => ()
    Err(e) => abort("expected InvalidSyntax for bad rule_name, got \{e}")
    Ok(_) => abort("expected InvalidSyntax for bad rule_name, got Ok")
  }
  match @moon-gbnf.regex_to_gbnf("abc", rule_name="") {
    Err(@moon-gbnf.RegexError::InvalidSyntax(_)) => ()
    Err(e) => abort("expected InvalidSyntax for empty rule_name, got \{e}")
    Ok(_) => abort("expected InvalidSyntax for empty rule_name, got Ok")
  }
  let deep = StringBuilder()
  for i = 0; i < 135; i = i + 1 {
    deep.write_char('(')
  }
  deep.write_char('a')
  for i = 0; i < 135; i = i + 1 {
    deep.write_char(')')
  }
  expect_unsupported_regex(deep.to_string())
}

///|
test "regex gbnf round-trip passes parse and static validate cleanly" {
  let patterns = [
    "^[a-z0-9._%+-]+@[a-z0-9.-]+\\.[a-z]{2,}$", "^(?:foo|bar)?\\d{1,4}$", "^[^\"\\\\\\x00-\\x1f]+$",
    "ab|cd", "", "^$",
  ]
  for pat in patterns {
    let gbnf = @moon-gbnf.regex_to_gbnf(pat).unwrap()
    let parsed = @moon-gbnf.parse(gbnf).unwrap()
    let report = parsed.validate()
    assert_eq(report.issues.length(), 0)
    let gbnf_json = @moon-gbnf.regex_to_gbnf(pat, json_string=true).unwrap()
    let parsed_json = @moon-gbnf.parse(gbnf_json).unwrap()
    let report_json = parsed_json.validate()
    assert_eq(report_json.issues.length(), 0)
  }
}

///|
test "regex custom rule_name and Show formatting" {
  let gbnf = @moon-gbnf.regex_to_gbnf("^id-[0-9]{2}$", rule_name="my-id_1").unwrap()
  assert_eq(gbnf.has_prefix("my-id_1 ::= "), true)
  let err1 = "\{@moon-gbnf.RegexError::UnsupportedFeature("x")}"
  let err2 = "\{@moon-gbnf.RegexError::InvalidSyntax("y")}"
  assert_eq(err1.contains("unsupported regex feature"), true)
  assert_eq(err2.contains("invalid regex syntax"), true)
}

///|
test "regex incremental GrammarState stepping and allowed_ranges" {
  let cg = compile_regex_raw("^ab[0-9]$")
  let st = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st.can_accept_str("a"), true)
  assert_eq(st.can_accept_str("b"), false)
  assert_eq(st.accept_char('a'), true)
  assert_eq(st.accept_char('b'), true)
  assert_eq(st.is_complete(), false)
  assert_eq(st.allowed_ranges(), [{ start: 48, end: 57, }])
  assert_eq(st.accept_char('7'), true)
  assert_eq(st.is_complete(), true)
}

///|
test "regex json_string literal / matches both slash and escaped slash" {
  let cg = compile_regex_json("^a/b$")
  assert_eq(cg.matches("\"a/b\""), true)
  assert_eq(cg.matches("\"a\\/b\""), true)
  assert_eq(cg.matches("\"a\\b\""), false)
}

///|
test "regex raw: unicode ranges and literal high codepoints" {
  let cg = compile_regex_raw("^[一-鿿]+$")
  assert_eq(cg.matches("汉字"), true)
  assert_eq(cg.matches("abc"), false)
}

///|
test "regex raw: empty pattern with json_string=true matches valid json strings" {
  let cg = compile_regex_json("")
  assert_eq(cg.matches("\"\""), true)
  assert_eq(cg.matches("\"hello\\n\\u4E2D\""), true)
  assert_eq(cg.matches("\"bad\\uZZZZ\""), false)
}

///|
test "regex raw: caret inside char class at non-first position is literal" {
  let cg = compile_regex_raw("^[a^b]+$")
  assert_eq(cg.matches("a^b"), true)
  assert_eq(cg.matches("c"), false)
}

///|
test "regex json_string: semver and exact empty ^$ patterns" {
  let empty = compile_regex_json("^$")
  assert_eq(empty.matches("\"\""), true)
  assert_eq(empty.matches("\"a\""), false)

  let semver = compile_regex_json("^\\d+\\.\\d+\\.\\d+(?:-[a-z0-9]+)?$")
  assert_eq(semver.matches("\"1.2.3\""), true)
  assert_eq(semver.matches("\"0.10.2-beta1\""), true)
  assert_eq(semver.matches("\"1.2\""), false)
}

///|
test "regex raw: repeat_buckets nullable anchor edge cases match ECMA-262" {
  // both repeated >= 2 without nullable other bucket -> only empty allowed
  let both_anchored = compile_regex_raw("^(^a?$){2}$")
  assert_eq(both_anchored.matches(""), true)
  assert_eq(both_anchored.matches("a"), false)

  let both_unanchored = compile_regex_raw("(^a?$){2}")
  assert_eq(both_unanchored.matches(""), true)
  assert_eq(both_unanchored.matches("a"), false)

  // both paired with nullable free / s_only / e_only
  let both_free_q = compile_regex_raw("^(^a$|b?){2}$")
  assert_eq(both_free_q.matches(""), true)
  assert_eq(both_free_q.matches("a"), true)
  assert_eq(both_free_q.matches("b"), true)
  assert_eq(both_free_q.matches("bb"), true)
  assert_eq(both_free_q.matches("ab"), false)

  let both_free_empty = compile_regex_raw("^(^a$|(?:)){2}$")
  assert_eq(both_free_empty.matches(""), true)
  assert_eq(both_free_empty.matches("a"), true)
  assert_eq(both_free_empty.matches("aa"), false)

  let both_s_nullable = compile_regex_raw("^(^a?|^b$){2}$")
  assert_eq(both_s_nullable.matches(""), true)
  assert_eq(both_s_nullable.matches("a"), true)
  assert_eq(both_s_nullable.matches("b"), true)
  assert_eq(both_s_nullable.matches("aa"), false)
  assert_eq(both_s_nullable.matches("bb"), false)

  let both_e_nullable = compile_regex_raw("^(^a$|b?$){2}$")
  assert_eq(both_e_nullable.matches(""), true)
  assert_eq(both_e_nullable.matches("a"), true)
  assert_eq(both_e_nullable.matches("b"), true)
  assert_eq(both_e_nullable.matches("ab"), false)

  // nullable s_only / e_only with free
  let s_free = compile_regex_raw("^(^a?|b){3}$")
  assert_eq(s_free.matches(""), true)
  assert_eq(s_free.matches("a"), true)
  assert_eq(s_free.matches("b"), true)
  assert_eq(s_free.matches("abb"), true)
  assert_eq(s_free.matches("bbb"), true)
  assert_eq(s_free.matches("aa"), false)
  assert_eq(s_free.matches("abbb"), false)

  let e_free = compile_regex_raw("^(a?$|b){3}$")
  assert_eq(e_free.matches(""), true)
  assert_eq(e_free.matches("a"), true)
  assert_eq(e_free.matches("b"), true)
  assert_eq(e_free.matches("bba"), true)
  assert_eq(e_free.matches("bbb"), true)
  assert_eq(e_free.matches("aa"), false)
  assert_eq(e_free.matches("bbba"), false)

  let bare_start_free = compile_regex_raw("^(?:^|b){2}$")
  assert_eq(bare_start_free.matches(""), true)
  assert_eq(bare_start_free.matches("b"), true)
  assert_eq(bare_start_free.matches("bb"), true)
  assert_eq(bare_start_free.matches("bbb"), false)

  // (^a?){2} cannot match "aa" because ^ can only match once at index 0
  let s_only_2 = compile_regex_raw("^(^a?){2}$")
  assert_eq(s_only_2.matches(""), true)
  assert_eq(s_only_2.matches("a"), true)
  assert_eq(s_only_2.matches("aa"), false)

  let s_only_2_tail = compile_regex_raw("^(^a?){2}x$")
  assert_eq(s_only_2_tail.matches("x"), true)
  assert_eq(s_only_2_tail.matches("ax"), true)
  assert_eq(s_only_2_tail.matches("aax"), false)

  // s_only + e_only + free with nullable s_only
  let s_e_free = compile_regex_raw("^(^a?|c|b$){3}$")
  assert_eq(s_e_free.matches("b"), true)
  assert_eq(s_e_free.matches("cb"), true)
  assert_eq(s_e_free.matches("ab"), true)
  assert_eq(s_e_free.matches("acb"), true)
  assert_eq(s_e_free.matches("ccb"), true)
  assert_eq(s_e_free.matches("cccb"), false)
  assert_eq(s_e_free.matches("aab"), false)

  // non-nullable s_only + e_only + free requires 3 total iterations
  let s_e_free_strict = compile_regex_raw("^(^a|c|b$){3}$")
  assert_eq(s_e_free_strict.matches("acb"), true)
  assert_eq(s_e_free_strict.matches("ccb"), true)
  assert_eq(s_e_free_strict.matches("ab"), false)
  assert_eq(s_e_free_strict.matches("bbb"), false)
}

///|
test "regex cross-surrogate user character class excludes surrogates" {
  let raw_cg = compile_regex_raw("^[\\uD7FF-\\uE000]$")
  assert_eq(raw_cg.matches("\u{D7FF}"), true)
  assert_eq(raw_cg.matches("\u{E000}"), true)
  assert_eq(raw_cg.matches("\u{D7FE}"), false)
  assert_eq(raw_cg.matches("\u{E001}"), false)

  let json_cg = compile_regex_json("^[\\uD7FF-\\uE000]$")
  assert_eq(json_cg.matches("\"\\ud7ff\""), true)
  assert_eq(json_cg.matches("\"\\uE000\""), true)
  assert_eq(json_cg.matches("\"\\uD800\""), false)
  assert_eq(json_cg.matches("\"\\uDFFF\""), false)
}

///|
test "regex json_string: RFC 8259 \\uXXXX escapes for classes, shorthands, and literals" {
  let ctrl = compile_regex_json("^[\\x00-\\x1f]+$")
  assert_eq(ctrl.matches("\"\\u0000\\u001f\""), true)
  assert_eq(ctrl.matches("\"\\u000a\\u000d\\u0009\\u0008\\u000c\""), true)
  assert_eq(ctrl.matches("\"\\n\\r\\t\\b\\f\""), true)
  assert_eq(ctrl.matches("\"a\""), false)

  let ws = compile_regex_json("^\\s$")
  assert_eq(ws.matches("\"\\u00a0\""), true)
  assert_eq(ws.matches("\"\\u2028\""), true)
  assert_eq(ws.matches("\"\\u3000\""), true)
  assert_eq(ws.matches("\"\\u0020\""), true)
  assert_eq(ws.matches("\"\\u000a\""), true)
  assert_eq(ws.matches("\"\\u0009\""), true)

  let non_ws = compile_regex_json("^\\S$")
  assert_eq(non_ws.matches("\"\\u00a0\""), false)
  assert_eq(non_ws.matches("\"\\u2028\""), false)
  assert_eq(non_ws.matches("\"\\u3000\""), false)
  assert_eq(non_ws.matches("\"\\u0061\""), true)

  let small_cls = compile_regex_json("^[a-z]$")
  assert_eq(small_cls.matches("\"\\u0061\""), true)
  assert_eq(small_cls.matches("\"\\u007A\""), true)
  assert_eq(small_cls.matches("\"\\u0041\""), false)

  let lit_a = compile_regex_json("^a$")
  assert_eq(lit_a.matches("\"a\""), true)
  assert_eq(lit_a.matches("\"\\u0061\""), true)
  assert_eq(lit_a.matches("\"\\u0062\""), false)

  let lit_slash = compile_regex_json("^[/]$")
  assert_eq(lit_slash.matches("\"/\""), true)
  assert_eq(lit_slash.matches("\"\\/\""), true)
  assert_eq(lit_slash.matches("\"\\u002f\""), true)

  let lit_nl = compile_regex_json("^\\n$")
  assert_eq(lit_nl.matches("\"\\n\""), true)
  assert_eq(lit_nl.matches("\"\\u000a\""), true)
  assert_eq(lit_nl.matches("\"\\u000A\""), true)
}
