///|
test "validate valid json grammar passes with zero issues" {
  let src =
    #|root ::= object
    #|object ::= "{" pair ("," pair)* "}"
    #|pair ::= string ":" number
    #|string ::= "\"" [^"\\]* "\""
    #|number ::= [0-9]+
  let g = @moon-gbnf.parse(src).unwrap()
  let report = g.validate()
  assert_eq(report.is_valid(), true)
  assert_eq(report.issues.length(), 0)
}

///|
test "validate detects missing root and undefined references" {
  let src =
    #|entry ::= missing-rule
  let g = @moon-gbnf.parse(src).unwrap()
  let report = g.validate()
  assert_eq(report.is_valid(), false)
  let errs = report.errors()
  assert_eq(errs.length(), 2)
  assert_eq(errs[0].code, @moon-gbnf.ValidationCode::MissingRoot)
  assert_eq(errs[1].code, @moon-gbnf.ValidationCode::UndefinedRule)
}

///|
test "validate detects duplicate rules and unreachable warnings" {
  let src =
    #|root ::= item
    #|item ::= "a"
    #|item ::= "b"
    #|unused ::= "c"
  let g = @moon-gbnf.parse(src).unwrap()
  let report = g.validate()
  assert_eq(report.is_valid(), false)
  assert_eq(report.errors().length(), 1)
  assert_eq(report.errors()[0].code, @moon-gbnf.ValidationCode::DuplicateRule)
  assert_eq(report.warnings().length(), 1)
  assert_eq(
    report.warnings()[0].code,
    @moon-gbnf.ValidationCode::UnreachableRule,
  )
  assert_eq(report.warnings()[0].rule_name, "unused")
}

///|
test "validate empty grammar reports error" {
  let g = @moon-gbnf.parse("   # only comment\n").unwrap()
  let report = g.validate()
  assert_eq(report.is_valid(), false)
  assert_eq(report.errors()[0].code, @moon-gbnf.ValidationCode::EmptyGrammar)
}
