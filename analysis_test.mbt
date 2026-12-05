///|
test "detect direct left recursion" {
  let src =
    #|root ::= expr
    #|expr ::= expr "+" term | term
    #|term ::= [0-9]+
  let g = @moon-gbnf.parse(src).unwrap()
  let lr = g.find_left_recursion()
  assert_eq(lr, ["expr"])
  let report = g.validate()
  assert_eq(report.is_valid(), false)
  assert_eq(report.errors()[0].code, @moon-gbnf.ValidationCode::LeftRecursion)
}

///|
test "detect indirect left recursion through nullable prefix" {
  let src =
    #|root ::= a
    #|opt  ::= " "?
    #|a    ::= opt b "x"
    #|b    ::= a | "y"
  let g = @moon-gbnf.parse(src).unwrap()
  let nullables = g.nullable_rules()
  assert_eq(nullables.get("opt").unwrap_or(false), true)
  assert_eq(nullables.get("a").unwrap_or(false), false)
  let lr = g.find_left_recursion()
  assert_eq(lr.length(), 2)
  assert_eq(g.validate().is_valid(), false)
}

///|
test "allow valid right recursion" {
  let src =
    #|root ::= list
    #|list ::= item "," list | item
    #|item ::= [a-z]+
  let g = @moon-gbnf.parse(src).unwrap()
  assert_eq(g.find_left_recursion().length(), 0)
  assert_eq(g.find_empty_cycles().length(), 0)
  assert_eq(g.validate().is_valid(), true)
}

///|
test "detect empty cycle" {
  let src =
    #|root ::= a
    #|a    ::= b
    #|b    ::= a | ""
  let g = @moon-gbnf.parse(src).unwrap()
  assert_eq(g.find_empty_cycles().length(), 2)
  assert_eq(g.validate().is_valid(), false)
}
