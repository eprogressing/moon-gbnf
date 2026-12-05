// Copyright 2026 eprogressing
//
// Original MoonBit E2E test code in this file is licensed under the Apache
// License, Version 2.0 (see LICENSE and NOTICE).
//
// Third-party attribution:
// This test file exercises GBNF grammar fixtures (`arithmetic.gbnf`,
// `c.gbnf`, `chess.gbnf`, `english.gbnf`, `japanese.gbnf`, `json.gbnf`,
// `json_arr.gbnf`, `list.gbnf`) derived verbatim from `ggml-org/llama.cpp`
// (`https://github.com/ggml-org/llama.cpp`, `grammars/*.gbnf`) under the MIT
// License:
//   Copyright (c) 2023-2026 The ggml authors
// The full verbatim MIT License text is distributed in
// `licenses/LICENSE-llama.cpp-MIT.txt`, `THIRD_PARTY_LICENSES.md`, and
// `e2e/fixtures/LICENSE_ATTRIBUTIONS.md`.

///|
fn parse_and_validate_ok(gbnf : String) -> @gbnf.Grammar raise {
  let g = match @gbnf.parse(gbnf) {
    Ok(parsed) => parsed
    Err(e) => fail("expected parse to succeed, got: \{e}")
  }
  let report = g.validate()
  assert_eq(report.is_valid(), true)
  assert_eq(report.errors().length(), 0)
  g
}

///|
test "E2-F5-T1-01 verbatim c.gbnf parse validate compile and decode" {
  let gbnf = @harness.fixture_c()
  let _ = parse_and_validate_ok(gbnf)
  let _ = @harness.compile_gbnf_ok(gbnf)
  let valid_inputs = [
    "", "int add(int a){return a+1;}", "float calc(int n){float s = 0;for(int i = 0; i<n; i = i+1){if(i!=0){s = s+( i*2 );}else{s = -1;}}return s;}",
    "char helper(char c){/* note */while(c>0){log (c, 1);c = c-1;}// done\nreturn c;}",
    "int f(int x){return x;}int main(){int y = f(1, 2);return y;}",
  ]
  for s in valid_inputs {
    @harness.assert_gbnf_accepts(gbnf, s)
  }
  let traj = @harness.decode_trajectory(gbnf, [
    "int main(", "){", "int x = ", "42;", "return x;", "}",
  ])
  assert_eq(traj.all_accepted, true)
  assert_eq(traj.is_complete, true)
  assert_eq(traj.step_complete, [false, false, false, false, false, true])
}

///|
test "E2-F5-T1-02 verbatim chess.gbnf PGN moves and masked EOS gating" {
  let gbnf = @harness.fixture_chess()
  let _ = parse_and_validate_ok(gbnf)
  let valid_inputs = [
    "1. e4 e5\n2. Nf3 Nc6\n", "1. d4 d5\n2. c4 e6\n3. Nc3 Nf6\n4. Bg5 Be7\n5. O-O O-O\n",
    "1. e4 c5\n2. exd5 Qxd5\n3. Nbd2 O-O-O+\n4. e8=Q# Rae8\n", "1. R1a3+ h8=N\n10. Qh4xe1# O-O\n",
  ]
  for s in valid_inputs {
    @harness.assert_gbnf_accepts(gbnf, s)
  }
  let vocab = ["<eos>", "1. ", "e4 ", "e5\n", "2. ", "Nf3 ", "Nc6\n", "Ze4 "]
  let prefix = @harness.decode_masked_trajectory(
    gbnf,
    vocab,
    [1, 2, 3],
    eos_token_id=0,
  )
  assert_eq(prefix.all_allowed_and_accepted, true)
  assert_eq(prefix.is_complete, false)
  assert_eq(prefix.eos_allowed_at_end, false)
  let full = @harness.decode_masked_trajectory(
    gbnf,
    vocab,
    [1, 2, 3, 4, 5, 6, 0],
    eos_token_id=0,
  )
  assert_eq(full.all_allowed_and_accepted, true)
  assert_eq(full.is_complete, true)
  assert_eq(full.eos_allowed_at_end, true)
  assert_eq(full.consumed, "1. e4 e5\n2. Nf3 Nc6\n")
}

///|
test "E2-F5-T1-03 verbatim japanese.gbnf multibyte UTF-8 ranges and masking" {
  let gbnf = @harness.fixture_japanese()
  let _ = parse_and_validate_ok(gbnf)
  let valid_inputs = [
    "日本語テスト。", "こんにちは 世界\tカタカナ\n「例文」",
    "コーヒー", "ぁゟァヿ、〾一鿿",
  ]
  for s in valid_inputs {
    @harness.assert_gbnf_accepts(gbnf, s)
  }
  let cg = @harness.compile_gbnf_ok(gbnf)
  let st0 = @gbnf.GrammarState::new(cg)
  let vocab = ["<eos>", "あ", "カタ", "漢字", " ", "abc"]
  let m0 = st0.mask_vocab(vocab, eos_token_id=0)
  assert_eq(m0[0], false)
  assert_eq(m0[4], false)
  assert_eq(m0[5], false)
  assert_eq(m0[1], true)
  let masked = @harness.decode_masked_trajectory(
    gbnf,
    vocab,
    [1, 4, 2, 3, 0],
    eos_token_id=0,
  )
  assert_eq(masked.all_allowed_and_accepted, true)
  assert_eq(masked.is_complete, true)
  assert_eq(masked.eos_allowed_at_end, true)
  assert_eq(masked.consumed, "あ カタ漢字")
}

///|
test "E2-F5-T1-04 verbatim json_arr.gbnf nested arrays objects numbers and escapes" {
  let gbnf = @harness.fixture_json_arr()
  let _ = parse_and_validate_ok(gbnf)
  let valid_inputs = [
    "[\n]", "[\n\"only\"\n]", "[\n \"a\",\n {\"id\": [1, -2.5, 3e+12, true, false, null], \"esc\": \"line\\n\\u4E2D\"},\n []\n]",
    "[\n\n\t0,\n 1E-9\n]",
  ]
  for s in valid_inputs {
    @harness.assert_gbnf_accepts(gbnf, s)
  }
  let traj = @harness.decode_trajectory(gbnf, [
    "[\n ", "{\"ok\": ", "true", "}", ",\n ", "42", "\n]",
  ])
  assert_eq(traj.all_accepted, true)
  assert_eq(traj.is_complete, true)
  assert_eq(traj.step_complete, [false, false, false, false, false, false, true])
}

///|
test "E2-F5-T1-05 verbatim english.gbnf ASCII letters digits punctuation and whitespace" {
  let gbnf = @harness.fixture_english()
  let _ = parse_and_validate_ok(gbnf)
  let valid_inputs = [
    "A", "Hello, world! 2026", "Path: C:\\dir\\file_[0]{1}(a+b)*=ok?\nDone\t#9~",
  ]
  for s in valid_inputs {
    @harness.assert_gbnf_accepts(gbnf, s)
  }
  let traj = @harness.decode_trajectory(gbnf, [
    "Hello,", " ", "world!", "\n", "2026",
  ])
  assert_eq(traj.all_accepted, true)
  assert_eq(traj.is_complete, true)
  assert_eq(traj.step_complete, [true, false, true, false, true])
}

///|
test "E2-F5-T1-06 verbatim arithmetic.gbnf multi-equation parse compile and decode" {
  let gbnf = @harness.fixture_arithmetic()
  let _ = parse_and_validate_ok(gbnf)
  let valid_inputs = [
    "x+2*(y-3)=10\n", "x_1 +2*( y_2 -3 ) = 10\nfoo /bar = 42\n", "a = 1\nb = 2\n",
  ]
  for s in valid_inputs {
    @harness.assert_gbnf_accepts(gbnf, s)
  }
  let traj = @harness.decode_trajectory(gbnf, ["x ", "+2", "=", " ", "3", "\n"])
  assert_eq(traj.all_accepted, true)
  assert_eq(traj.is_complete, true)
  assert_eq(traj.step_complete, [false, false, false, false, false, true])
}

///|
test "E2-F5-T1-07 verbatim json.gbnf and list.gbnf parse compile and decode" {
  let json_gbnf = @harness.fixture_json()
  let _ = parse_and_validate_ok(json_gbnf)
  @harness.assert_gbnf_accepts(json_gbnf, "{}")
  @harness.assert_gbnf_accepts(
    json_gbnf, "{\"hello\": \"world\", \"pi\": 3.14159, \"exp\": 1e5, \"arr\": [true, false, null, -0, {\"nested\": \"a\\nb\\u4E2D\"}]}\n",
  )
  @harness.assert_gbnf_accepts(json_gbnf, "{\n\t\"a\": 1e0\n}")
  let list_gbnf = @harness.fixture_list()
  let _ = parse_and_validate_ok(list_gbnf)
  @harness.assert_gbnf_accepts(list_gbnf, "- x\n")
  @harness.assert_gbnf_accepts(
    list_gbnf, "- First item\n- Second 中文 🚀 item\n",
  )
  let traj = @harness.decode_trajectory(list_gbnf, [
    "- alpha", "\n", "- beta", "\n",
  ])
  assert_eq(traj.all_accepted, true)
  assert_eq(traj.is_complete, true)
  assert_eq(traj.step_complete, [false, true, false, true])
}

///|
test "E2-F5-T1-08 all 8 llama.cpp fixtures AST to_gbnf round-trip and compilation equivalence" {
  let names = @harness.all_fixture_names()
  assert_eq(names.length(), 8)
  for name in names {
    let gbnf = match @harness.get_fixture_gbnf(name) {
      Some(s) => s
      None => fail("missing fixture \{name}")
    }
    let g1 = parse_and_validate_ok(gbnf)
    let formatted = g1.to_gbnf()
    let g2 = parse_and_validate_ok(formatted)
    assert_eq(g2.to_gbnf(), formatted)
    assert_eq(g2.rules.length(), g1.rules.length())
    for i = 0; i < g1.rules.length(); i = i + 1 {
      assert_eq(g2.rules[i].name, g1.rules[i].name)
    }
    let cg1 = match g1.compile() {
      Ok(cg) => cg
      Err(e) => fail("expected g1.compile() to succeed for \{name}, got: \{e}")
    }
    let cg2 = match g2.compile() {
      Ok(cg) => cg
      Err(e) => fail("expected g2.compile() to succeed for \{name}, got: \{e}")
    }
    assert_eq(cg2, cg1)
    let deps = g1.rule_dependencies()
    assert_true(deps.contains("root"))
  }
  let g_json = parse_and_validate_ok(@harness.fixture_json())
  assert_eq(g_json.nullable_rules().get("ws"), Some(true))
  let g_json_arr = parse_and_validate_ok(@harness.fixture_json_arr())
  assert_eq(g_json_arr.nullable_rules().get("ws"), Some(true))
  let g_arith = parse_and_validate_ok(@harness.fixture_arithmetic())
  assert_eq(g_arith.nullable_rules().get("ws"), Some(true))
  let g_c = parse_and_validate_ok(@harness.fixture_c())
  assert_eq(g_c.nullable_rules().get("ws").unwrap_or(false), false)
  assert_eq(g_c.nullable_rules().get("root"), Some(true))
}

///|
test "E2-F5-T2-01 c.gbnf rejects syntax whitespace and unclosed comment errors" {
  let gbnf = @harness.fixture_c()
  let bad_inputs = [
    "int main(){returnx;}", "int main(){int x=1;return x;}", "int main() { return 0; }",
    "int main(){/* unclosed", "int main(){// comment without newline}", "int main(){int x = 1 + 2;return x;}",
    "int main(){return 1}",
  ]
  for bad in bad_inputs {
    @harness.assert_gbnf_rejects(gbnf, bad)
  }
  let traj = @harness.decode_trajectory(gbnf, ["int main(){", "returnx;", "}"])
  assert_eq(traj.all_accepted, false)
  assert_eq(traj.rejected_at, Some(1))
  assert_eq(traj.rejected_token, Some("returnx;"))
}

///|
test "E2-F5-T2-02 chess.gbnf rejects malformed moves missing turn 2 and bad pieces" {
  let gbnf = @harness.fixture_chess()
  let bad_inputs = [
    "1. e4 e5\n", "2. e4 e5\n3. Nf3 Nc6\n", "1. e4 e5\n2. Nf3 Nc6", "1. Ze4 e5\n2. Nf3 Nc6\n",
    "1. e9 e5\n2. Nf3 Nc6\n", "1. e4 e5\n2. O-O-O-O Nc6\n", "1. e4 e5\n02. Nf3 Nc6\n",
  ]
  for bad in bad_inputs {
    @harness.assert_gbnf_rejects(gbnf, bad)
  }
  let traj = @harness.decode_trajectory(gbnf, [
    "1. ", "e4 ", "e5\n", "2. ", "Ze4 ",
  ])
  assert_eq(traj.all_accepted, false)
  assert_eq(traj.rejected_at, Some(4))
  assert_eq(traj.rejected_token, Some("Ze4 "))
}

///|
test "E2-F5-T2-03 json_arr.gbnf and json.gbnf reject trailing comma wrong root and disallowed escapes" {
  let json_arr_gbnf = @harness.fixture_json_arr()
  let bad_arr = [
    "[1, 2]", "[\n1,\n]", "[\n1\n] ", "{\"a\": 1}", "[\n1e0\n]", "[\n\"\\/\"\n]",
    "[\n  1\n]",
  ]
  for bad in bad_arr {
    @harness.assert_gbnf_rejects(json_arr_gbnf, bad)
  }
  let json_gbnf = @harness.fixture_json()
  let bad_json = [
    "[1, 2, 3]", "{\"trailing\": [1, 2,]}", "{\"bad_esc\": \"a\\/b\"}", "{\"bad_num\": 01}",
    "{\"bad_unicode\": \"\\u123G\"}", "{\"bad_exp\": 1e10}",
  ]
  for bad in bad_json {
    @harness.assert_gbnf_rejects(json_gbnf, bad)
  }
}

///|
test "E2-F5-T2-04 japanese english arithmetic and list reject out-of-grammar inputs" {
  let jp = @harness.fixture_japanese()
  for
    bad in [
      "", "hello", "日本語 123", " こんにちは", "こんにちは ", "こんにちは  世界",
      "こんにちは\u3000世界",
    ] {
    @harness.assert_gbnf_rejects(jp, bad)
  }
  let en = @harness.fixture_english()
  for bad in ["", "日本語", "café", " hello", "hello ", "hello  world"] {
    @harness.assert_gbnf_rejects(en, bad)
  }
  let arith = @harness.fixture_arithmetic()
  for bad in ["1+2=3", "1+2", "1 + 2 = 3\n", "1+=2\n", "X=1\n", "(a+b=3\n"] {
    @harness.assert_gbnf_rejects(arith, bad)
  }
  let list_gbnf = @harness.fixture_list()
  for bad in ["", "- alpha", "- \n", "* alpha\n", "- a\r\n", "- a\u2028b\n"] {
    @harness.assert_gbnf_rejects(list_gbnf, bad)
  }
}

///|
test "E2-F5-T2-05 diagnostics detect LeftRecursion direct indirect nullable and EmptyCycle" {
  // Direct left recursion
  let direct = "root ::= root \"a\" | \"a\""
  let g_dir = match @gbnf.parse(direct) {
    Ok(g) => g
    Err(e) => fail("unexpected parse failure: \{e}")
  }
  assert_true(g_dir.find_left_recursion().contains("root"))
  let rep_dir = g_dir.validate()
  assert_eq(rep_dir.is_valid(), false)
  assert_true(rep_dir.errors().any(fn(i) { i.code == LeftRecursion }))
  match @harness.assert_gbnf_compile_error(direct) {
    ValidationFailed(issues) =>
      assert_true(issues.any(fn(i) { i.code == LeftRecursion }))
    ParseFailed(e) => fail("expected ValidationFailed, got ParseFailed: \{e}")
  }
  // Indirect left recursion
  let indirect = "root ::= a\na ::= b \"x\"\nb ::= a \"y\" | \"z\""
  let g_ind = match @gbnf.parse(indirect) {
    Ok(g) => g
    Err(e) => fail("unexpected parse failure: \{e}")
  }
  let lr_ind = g_ind.find_left_recursion()
  assert_true(lr_ind.contains("a"))
  assert_true(lr_ind.contains("b"))
  match @harness.assert_gbnf_compile_error(indirect) {
    ValidationFailed(issues) =>
      assert_true(issues.any(fn(i) { i.code == LeftRecursion }))
    ParseFailed(e) => fail("expected ValidationFailed, got ParseFailed: \{e}")
  }
  // Nullable prefix left recursion
  let nullable_lr = "root ::= a\nopt ::= \"p\"?\na ::= opt a \"x\" | \"y\""
  let g_null = match @gbnf.parse(nullable_lr) {
    Ok(g) => g
    Err(e) => fail("unexpected parse failure: \{e}")
  }
  assert_true(g_null.find_left_recursion().contains("a"))
  match @harness.assert_gbnf_compile_error(nullable_lr) {
    ValidationFailed(issues) =>
      assert_true(issues.any(fn(i) { i.code == LeftRecursion }))
    ParseFailed(e) => fail("expected ValidationFailed, got ParseFailed: \{e}")
  }
  // Empty cycle
  let empty_cyc = "root ::= a\na ::= b\nb ::= a"
  let g_emp = match @gbnf.parse(empty_cyc) {
    Ok(g) => g
    Err(e) => fail("unexpected parse failure: \{e}")
  }
  assert_true(g_emp.find_empty_cycles().length() > 0)
  let rep_emp = g_emp.validate()
  assert_true(rep_emp.errors().any(fn(i) { i.code == EmptyCycle }))
  assert_true(rep_emp.errors().any(fn(i) { i.code == LeftRecursion }))
  match @harness.assert_gbnf_compile_error(empty_cyc) {
    ValidationFailed(issues) => {
      assert_true(issues.any(fn(i) { i.code == EmptyCycle }))
      assert_true(issues.any(fn(i) { i.code == LeftRecursion }))
    }
    ParseFailed(e) => fail("expected ValidationFailed, got ParseFailed: \{e}")
  }
}

///|
test "E2-F5-T2-06 diagnostics detect UndefinedRule DuplicateRule MissingRoot and EmptyGrammar" {
  // 1. UndefinedRule + Rule.span
  let undef_src = "root ::= missing_helper"
  let g_undef = match @gbnf.parse(undef_src) {
    Ok(g) => g
    Err(e) => fail("unexpected parse failure: \{e}")
  }
  let rep_undef = g_undef.validate()
  assert_eq(rep_undef.is_valid(), false)
  let undef_errs = rep_undef.errors()
  assert_eq(undef_errs.length(), 1)
  assert_eq(undef_errs[0].code, @gbnf.ValidationCode::UndefinedRule)
  assert_eq(undef_errs[0].severity, @gbnf.ValidationSeverity::Error)
  assert_eq(undef_errs[0].rule_name, "root")
  assert_true(undef_errs[0].message.length() > 0)
  match g_undef.get_rule(undef_errs[0].rule_name) {
    Some(r) => assert_eq(r.span, { line: 1, col: 1, offset: 0, })
    None => fail("expected get_rule(\"root\") to return rule span")
  }
  match @harness.assert_gbnf_compile_error(undef_src) {
    ValidationFailed(issues) =>
      assert_true(issues.any(fn(i) { i.code == UndefinedRule }))
    ParseFailed(e) => fail("expected ValidationFailed, got ParseFailed: \{e}")
  }
  // 2. DuplicateRule + Rule.span
  let dup_src = "root ::= item\nitem ::= \"a\"\nitem ::= \"b\""
  let g_dup = match @gbnf.parse(dup_src) {
    Ok(g) => g
    Err(e) => fail("unexpected parse failure: \{e}")
  }
  let dup_errs = g_dup.validate().errors()
  assert_eq(dup_errs.length(), 1)
  assert_eq(dup_errs[0].code, @gbnf.ValidationCode::DuplicateRule)
  assert_eq(dup_errs[0].severity, @gbnf.ValidationSeverity::Error)
  assert_eq(dup_errs[0].rule_name, "item")
  assert_true(dup_errs[0].message.length() > 0)
  match g_dup.get_rule(dup_errs[0].rule_name) {
    Some(r) => assert_eq(r.span, { line: 2, col: 1, offset: 14, })
    None => fail("expected get_rule(\"item\") to return rule span")
  }
  match @harness.assert_gbnf_compile_error(dup_src) {
    ValidationFailed(issues) =>
      assert_true(issues.any(fn(i) { i.code == DuplicateRule }))
    ParseFailed(e) => fail("expected ValidationFailed, got ParseFailed: \{e}")
  }
  // 3. MissingRoot
  let no_root_src = "entry ::= \"ok\""
  let g_no_root = match @gbnf.parse(no_root_src) {
    Ok(g) => g
    Err(e) => fail("unexpected parse failure: \{e}")
  }
  let no_root_errs = g_no_root.validate().errors()
  assert_eq(no_root_errs.length(), 1)
  assert_eq(no_root_errs[0].code, @gbnf.ValidationCode::MissingRoot)
  assert_eq(no_root_errs[0].severity, @gbnf.ValidationSeverity::Error)
  assert_eq(no_root_errs[0].rule_name, "root")
  assert_eq(g_no_root.get_rule("root"), None)
  match @harness.assert_gbnf_compile_error(no_root_src) {
    ValidationFailed(issues) =>
      assert_true(issues.any(fn(i) { i.code == MissingRoot }))
    ParseFailed(e) => fail("expected ValidationFailed, got ParseFailed: \{e}")
  }
  // 4. EmptyGrammar
  for empty_src in ["", "   # only comment\n"] {
    let g_empty = match @gbnf.parse(empty_src) {
      Ok(g) => g
      Err(e) => fail("unexpected parse failure: \{e}")
    }
    let empty_errs = g_empty.validate().errors()
    assert_eq(empty_errs.length(), 1)
    assert_eq(empty_errs[0].code, @gbnf.ValidationCode::EmptyGrammar)
    assert_eq(empty_errs[0].severity, @gbnf.ValidationSeverity::Error)
    assert_eq(g_empty.rules.length(), 0)
    match @harness.assert_gbnf_compile_error(empty_src) {
      ValidationFailed(issues) =>
        assert_true(issues.any(fn(i) { i.code == EmptyGrammar }))
      ParseFailed(e) => fail("expected ValidationFailed, got ParseFailed: \{e}")
    }
  }
}

///|
test "E2-F5-T2-07 diagnostics detect EmptyCharClass InvalidCharRange and UnreachableRule warning" {
  let g_empty_cc : @gbnf.Grammar = {
    rules: [
      {
        name: "root",
        expr: @gbnf.Expr::CharClass([], false),
        span: { line: 1, col: 1, offset: 0, },
      },
    ],
  }
  let rep_empty_cc = g_empty_cc.validate()
  assert_eq(rep_empty_cc.is_valid(), false)
  assert_eq(rep_empty_cc.errors()[0].code, @gbnf.ValidationCode::EmptyCharClass)
  match g_empty_cc.compile() {
    Err(ValidationFailed(issues)) =>
      assert_true(issues.any(fn(i) { i.code == EmptyCharClass }))
    Err(e) => fail("expected ValidationFailed(EmptyCharClass), got: \{e}")
    Ok(_) => fail("expected ValidationFailed(EmptyCharClass), got Ok")
  }
  let g_bad_range : @gbnf.Grammar = {
    rules: [
      {
        name: "root",
        expr: @gbnf.Expr::CharClass([{ start: 122, end: 97, }], false),
        span: { line: 1, col: 1, offset: 0, },
      },
    ],
  }
  let rep_bad_range = g_bad_range.validate()
  assert_eq(rep_bad_range.is_valid(), false)
  assert_eq(
    rep_bad_range.errors()[0].code,
    @gbnf.ValidationCode::InvalidCharRange,
  )
  match g_bad_range.compile() {
    Err(ValidationFailed(issues)) =>
      assert_true(issues.any(fn(i) { i.code == InvalidCharRange }))
    Err(e) => fail("expected ValidationFailed(InvalidCharRange), got: \{e}")
    Ok(_) => fail("expected ValidationFailed(InvalidCharRange), got Ok")
  }
  let warn_src = "root ::= \"ok\"\ndead ::= \"never\"\n"
  let g_warn = match @gbnf.parse(warn_src) {
    Ok(g) => g
    Err(e) => fail("unexpected parse failure: \{e}")
  }
  let rep_warn = g_warn.validate()
  assert_eq(rep_warn.is_valid(), true)
  assert_eq(rep_warn.errors().length(), 0)
  let warnings = rep_warn.warnings()
  assert_eq(warnings.length(), 1)
  assert_eq(warnings[0].code, @gbnf.ValidationCode::UnreachableRule)
  assert_eq(warnings[0].severity, @gbnf.ValidationSeverity::Warning)
  assert_eq(warnings[0].rule_name, "dead")
  let cg = @harness.compile_gbnf_ok(warn_src)
  assert_true(cg.matches("ok"))
  assert_false(cg.matches("never"))
}

///|
test "E2-F5-T2-08 parse errors report accurate span line and col including reversed range z-a" {
  // 1. Reversed char range [z-a]
  let rev_src = "root ::= \"ok\"\nbad ::= [z-a]"
  match @gbnf.parse(rev_src) {
    Ok(_) => fail("expected parse failure for [z-a]")
    Err(err) => {
      assert_eq(err.span.line, 2)
      assert_eq(err.span.col, 9)
    }
  }
  match @harness.assert_gbnf_compile_error(rev_src) {
    ParseFailed(err) => {
      assert_eq(err.span.line, 2)
      assert_eq(err.span.col, 9)
    }
    ValidationFailed(issues) =>
      fail("expected ParseFailed, got ValidationFailed: \{repr(issues)}")
  }
  // 2. Unterminated string
  let unterm_str = "root ::= \"ok\"\nbad ::= \"unterminated"
  match @gbnf.parse(unterm_str) {
    Ok(_) => fail("expected parse failure for unterminated string")
    Err(err) => {
      assert_eq(err.span.line, 2)
      assert_eq(err.span.col, 9)
    }
  }
  // 3. Unclosed group
  let unclosed_grp = "root ::= \"ok\"\nbad ::= (\"a\""
  match @gbnf.parse(unclosed_grp) {
    Ok(_) => fail("expected parse failure for unclosed group")
    Err(err) => {
      assert_eq(err.span.line, 2)
      assert_eq(err.span.col, 13)
    }
  }
  // 4. Invalid quantifier {5,2}
  let bad_quant = "root ::= \"a\"{5,2}"
  match @gbnf.parse(bad_quant) {
    Ok(_) => fail("expected parse failure for {5,2}")
    Err(err) => {
      assert_eq(err.span.line, 1)
      assert_eq(err.span.col, 13)
    }
  }
  // 5. Invalid hex escape
  let bad_hex = "root ::= \"\\u12GZ\""
  match @gbnf.parse(bad_hex) {
    Ok(_) => fail("expected parse failure for invalid hex escape")
    Err(err) => {
      assert_eq(err.span.line, 1)
      assert_true(err.span.col > 1)
    }
  }
  // 6. Missing ::=
  let bad_assign = "root = \"a\""
  match @gbnf.parse(bad_assign) {
    Ok(_) => fail("expected parse failure for missing ::=")
    Err(err) => {
      assert_eq(err.span.line, 1)
      assert_eq(err.span.col, 6)
    }
  }
}
