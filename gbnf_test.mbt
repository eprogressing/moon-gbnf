///|
test "parse simple json grammar" {
  let src =
    #|# Minimal JSON grammar
    #|root   ::= object
    #|object ::= "{" ws pair ("," ws pair)* "}" ws
    #|pair   ::= string ":" ws value
    #|string ::= "\"" [^"\\]* "\"" ws
    #|value  ::= string | number | "true" | "false" | "null"
    #|number ::= "-"? [0-9]+ ("." [0-9]+)? ws
    #|ws     ::= [ \t\n]*
  let grammar = match @moon-gbnf.parse(src) {
    Ok(g) => g
    Err(e) => abort("Unexpected parse error: \{e}")
  }
  assert_eq(grammar.rules.length(), 7)
  assert_eq(grammar.rules[0].name, "root")
  assert_eq(grammar.get_rule("number") is Some(_), true)
  assert_eq(grammar.get_rule("missing") is None, true)
}

///|
test "parse quantifiers and multiline alternation" {
  let src =
    #|root ::=
    #|  [a-z]{2,4}
    #|  | [0-9]{3}
    #|  | "ok"{1,}
  let grammar = match @moon-gbnf.parse(src) {
    Ok(g) => g
    Err(e) => abort("Unexpected parse error: \{e}")
  }
  assert_eq(grammar.rules.length(), 1)
  match grammar.rules[0].expr {
    Alt(branches) => {
      assert_eq(branches.length(), 3)
      match branches[0] {
        Repeat(_, min_v, max_v) => {
          assert_eq(min_v, 2)
          assert_eq(max_v, Some(4))
        }
        _ => abort("Expected Repeat for branch 0")
      }
      match branches[1] {
        Repeat(_, min_v, max_v) => {
          assert_eq(min_v, 3)
          assert_eq(max_v, Some(3))
        }
        _ => abort("Expected Repeat for branch 1")
      }
      match branches[2] {
        Repeat(_, min_v, max_v) => {
          assert_eq(min_v, 1)
          assert_eq(max_v, None)
        }
        _ => abort("Expected Repeat for branch 2")
      }
    }
    _ => abort("Expected Alt expression")
  }
}

///|
test "parse unicode and hex escapes" {
  let src =
    #|root ::= "\x41\u0042\U00000043\n"
  let grammar = match @moon-gbnf.parse(src) {
    Ok(g) => g
    Err(e) => abort("Unexpected parse error: \{e}")
  }
  match grammar.rules[0].expr {
    Literal(codes) => assert_eq(codes, [65, 66, 67, 10])
    _ => abort("Expected Literal")
  }
}

///|
test "report diagnostic error with line and col" {
  let src =
    #|root ::= "ok"
    #|bad ::= ("unclosed"
  match @moon-gbnf.parse(src) {
    Ok(_) => abort("Expected parse error")
    Err(err) => assert_eq(err.span.line, 2)
  }
}
