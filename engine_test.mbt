///|
test "engine matches valid and rejects invalid JSON incrementally" {
  let src =
    #|root   ::= object
    #|object ::= "{" ws (pair ("," ws pair)*)? "}" ws
    #|pair   ::= string ":" ws value
    #|array  ::= "[" ws (value ("," ws value)*)? "]" ws
    #|value  ::= object | array | string | number | "true" ws | "false" ws | "null" ws
    #|string ::= "\"" ([^"\\] | "\\" ["\\/bfnrt])* "\"" ws
    #|number ::= "-"? ("0" | [1-9] [0-9]*) ("." [0-9]+)? ws
    #|ws     ::= [ \t\n\r]*
  let cg = @moon-gbnf.compile(src).unwrap()
  assert_eq(cg.matches("{}"), true)
  assert_eq(cg.matches("{\"a\": 1, \"b\": [true, false, null, \"ok\"]}"), true)
  assert_eq(cg.matches("{\"nested\": {\"x\": -3.14}}"), true)
  assert_eq(cg.matches("{\"bad\": }"), false)
  assert_eq(cg.matches("{\"unclosed\": 1"), false)
  assert_eq(cg.matches("[]"), false)
  // Incremental token-by-token stepping with rollback on invalid token
  let st = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st.is_complete(), false)
  assert_eq(st.accept_str("{\"k\":"), true)
  assert_eq(st.accept_str("invalid"), false) // rejected, state preserved
  assert_eq(st.accept_str(" 42}"), true)
  assert_eq(st.is_complete(), true)
}

///|
test "engine handles ambiguous branching and bounded quantifiers" {
  let src =
    #|root ::= "ab" "c" | "a" "bd" | [0-9]{2,4}
  let cg = @moon-gbnf.compile(src).unwrap()
  assert_eq(cg.matches("abc"), true)
  assert_eq(cg.matches("abd"), true)
  assert_eq(cg.matches("abe"), false)
  assert_eq(cg.matches("1"), false)
  assert_eq(cg.matches("12"), true)
  assert_eq(cg.matches("1234"), true)
  assert_eq(cg.matches("12345"), false)
}

///|
test "engine TCO handles long repetitions in constant stack depth" {
  let src =
    #|root ::= [a-z]+
  let cg = @moon-gbnf.compile(src).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  for i = 0; i < 1000; i = i + 1 {
    assert_eq(st.accept_char('a'), true)
  }
  assert_eq(st.is_complete(), true)
  assert_eq(st.active_stack_count() <= 4, true)
}
