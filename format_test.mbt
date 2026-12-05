///|
test "format round-trip for json grammar" {
  let src =
    #|root ::= object
    #|object ::= "{" ws pair ("," ws pair)* "}" ws
    #|pair ::= string ":" ws value
    #|string ::= "\"" [^"\\]* "\"" ws
    #|value ::= string | number | "true" | "false" | "null"
    #|number ::= "-"? [0-9]+ ("." [0-9]+)? ws
    #|ws ::= [ \t\n]*
  let g1 = match @moon-gbnf.parse(src) {
    Ok(g) => g
    Err(e) => abort("parse failed: \{e}")
  }
  let formatted = g1.to_gbnf()
  let g2 = match @moon-gbnf.parse(formatted) {
    Ok(g) => g
    Err(e) => abort("re-parse failed: \{e}\nformatted:\n\{formatted}")
  }
  assert_eq(g1.rules.length(), g2.rules.length())
  for i = 0; i < g1.rules.length(); i = i + 1 {
    assert_eq(g1.rules[i].name, g2.rules[i].name)
    assert_eq(g1.rules[i].expr, g2.rules[i].expr)
  }
}

///|
test "format preserves precedence and quantifiers" {
  let src =
    #|root ::= ("a" | "b")+ ("c" "d"){2,4} [a-z]{3} "x"{2,} "y"{1,}
  let g1 = match @moon-gbnf.parse(src) {
    Ok(g) => g
    Err(e) => abort("parse failed: \{e}")
  }
  let out = g1.to_gbnf()
  assert_eq(
    out, "root ::= (\"a\" | \"b\")+ (\"c\" \"d\"){2,4} [a-z]{3} \"x\"{2,} \"y\"+",
  )
  let g2 = match @moon-gbnf.parse(out) {
    Ok(g) => g
    Err(e) => abort("re-parse failed: \{e}")
  }
  assert_eq(g1.rules[0].expr, g2.rules[0].expr)
}

///|
test "format escapes unicode and special characters cleanly" {
  let src =
    #|root ::= "\n\t\r\"\\\x01\u4E2D" [^\]\-\\]
  let g1 = match @moon-gbnf.parse(src) {
    Ok(g) => g
    Err(e) => abort("parse failed: \{e}")
  }
  let out = g1.to_gbnf()
  let g2 = match @moon-gbnf.parse(out) {
    Ok(g) => g
    Err(e) => abort("re-parse failed: \{e}\nout: \{out}")
  }
  assert_eq(g1.rules[0].expr, g2.rules[0].expr)
}
