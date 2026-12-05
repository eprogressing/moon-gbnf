///|
test "compile simple grammar to flat IR" {
  let src =
    #|root ::= "hi" " " [a-z]+
  let cg = match @moon-gbnf.compile(src) {
    Ok(c) => c
    Err(e) => abort("compile failed: \{e}")
  }
  assert_eq(cg.root_id, 0)
  // root + 1 synthetic repetition rule for [a-z]+
  assert_eq(cg.rules.length(), 2)
  assert_eq(cg.rules[0].name, "root")
  // 'h', 'i', ' ', [a-z], RuleRef(rep)
  assert_eq(cg.rules[0].alts.length(), 1)
  assert_eq(cg.rules[0].alts[0].length(), 5)
}

///|
test "compile bounded quantifier creates linear optional chain" {
  let src =
    #|root ::= [0-9]{2,5}
  let cg = @moon-gbnf.compile(src).unwrap()
  // root + 3 optional helper rules (for extra 3 digits)
  assert_eq(cg.rules.length(), 4)
  // root sequence has 2 mandatory digits + 1 ref to opt chain
  assert_eq(cg.rules[0].alts[0].length(), 3)
}

///|
test "compile rejects invalid grammar with validation errors" {
  let src =
    #|root ::= missing
  match @moon-gbnf.compile(src) {
    Ok(_) => abort("Expected validation failure")
    Err(@moon-gbnf.CompileError::ValidationFailed(errs)) => {
      assert_eq(errs.length(), 1)
      assert_eq(errs[0].code, @moon-gbnf.ValidationCode::UndefinedRule)
    }
    Err(e) => abort("Unexpected error variant: \{e}")
  }
}
