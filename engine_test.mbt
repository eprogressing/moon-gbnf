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

///|
test "engine deduplicates diamond ambiguity and equivalent continuations" {
  let src =
    #|root ::= ("a" | "a") "b" | (p | q) "z"
    #|p ::= "x"
    #|q ::= "x"
  let cg = @moon-gbnf.compile(src).unwrap()
  assert_eq(cg.matches("ab"), true)
  assert_eq(cg.matches("xz"), true)
  assert_eq(cg.matches("az"), false)
  assert_eq(cg.matches("xb"), false)
  let st_a = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st_a.accept_char('a'), true)
  assert_eq(st_a.active_stack_count(), 1)
  assert_eq(st_a.accept_char('b'), true)
  assert_eq(st_a.is_complete(), true)
  let st_x = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st_x.accept_char('x'), true)
  assert_eq(st_x.active_stack_count(), 1)
  assert_eq(st_x.accept_char('z'), true)
  assert_eq(st_x.is_complete(), true)
}

///|
test "engine handles wide ambiguity across 45 branches and StackSet growth" {
  let buf = StringBuilder()
  buf.write_string("root ::= ")
  for i = 0; i < 45; i = i + 1 {
    if i > 0 {
      buf.write_string(" | ")
    }
    let d1 = i / 10
    let d2 = i % 10
    buf.write_string("\"p\" \"\{d1}\{d2}\"")
  }
  let cg = @moon-gbnf.compile(buf.to_string()).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st.accept_char('p'), true)
  assert_eq(st.active_stack_count(), 45)
  assert_eq(cg.matches("p00"), true)
  assert_eq(cg.matches("p44"), true)
  assert_eq(cg.matches("p45"), false)
  assert_eq(st.accept_str("44"), true)
  assert_eq(st.is_complete(), true)
}

///|
test "engine handles deep non-terminal call chains and long right-recursion" {
  let buf = StringBuilder()
  for i = 0; i < 30; i = i + 1 {
    let name = if i == 0 { "root" } else { "r\{i}" }
    let next = "r\{i + 1}"
    buf.write_string("\{name} ::= \{next}\n")
  }
  buf.write_string("r30 ::= \"ok\"\n")
  let deep_cg = @moon-gbnf.compile(buf.to_string()).unwrap()
  assert_eq(deep_cg.matches("ok"), true)
  assert_eq(deep_cg.matches("no"), false)

  let rr =
    #|root ::= "a" root | "b"
  let rr_cg = @moon-gbnf.compile(rr).unwrap()
  let st = @moon-gbnf.GrammarState::new(rr_cg)
  for i = 0; i < 1200; i = i + 1 {
    assert_eq(st.accept_char('a'), true)
  }
  assert_eq(st.active_stack_count() <= 4, true)
  assert_eq(st.is_complete(), false)
  assert_eq(st.accept_char('b'), true)
  assert_eq(st.is_complete(), true)
}

///|
test "engine handles empty and nullable rule combinations accurately" {
  let empty_cg = @moon-gbnf.compile("root ::= \"\"").unwrap()
  let empty_st = @moon-gbnf.GrammarState::new(empty_cg)
  assert_eq(empty_st.is_complete(), true)
  assert_eq(empty_st.accept_str(""), true)
  assert_eq(empty_st.can_accept_str(""), true)
  assert_eq(empty_st.allowed_ranges(), [])
  assert_eq(empty_st.accept_char('a'), false)
  assert_eq(empty_cg.matches(""), true)

  let nullable_src =
    #|root ::= a b c
    #|a ::= "x"?
    #|b ::= "y"*
    #|c ::= "z"?
  let nullable_cg = @moon-gbnf.compile(nullable_src).unwrap()
  let st = @moon-gbnf.GrammarState::new(nullable_cg)
  assert_eq(st.is_complete(), true)
  assert_eq(st.accept_str(""), true)
  assert_eq(st.can_accept_str(""), true)
  assert_eq(st.can_accept_codepoint('x'.to_int()), true)
  assert_eq(st.can_accept_codepoint('y'.to_int()), true)
  assert_eq(st.can_accept_codepoint('z'.to_int()), true)
  assert_eq(st.can_accept_codepoint('w'.to_int()), false)
  assert_eq(nullable_cg.matches(""), true)
  assert_eq(nullable_cg.matches("xyyyz"), true)
  assert_eq(nullable_cg.matches("z"), true)
  assert_eq(nullable_cg.matches("zx"), false)

  let alt_eps = @moon-gbnf.compile("root ::= (\"\" | \"a\") \"b\"").unwrap()
  let alt_st = @moon-gbnf.GrammarState::new(alt_eps)
  assert_eq(alt_st.is_complete(), false)
  assert_eq(alt_eps.matches("b"), true)
  assert_eq(alt_eps.matches("ab"), true)
  assert_eq(alt_eps.matches("a"), false)
}

///|
test "engine handles astral U+10000+ surrogate pairs and rejects surrogates" {
  let src =
    #|root ::= "🚀" | "𐍈" | [\U0001F600-\U0001F64F] | .
  let cg = @moon-gbnf.compile(src).unwrap()
  assert_eq(cg.matches("🚀"), true)
  assert_eq(cg.matches("𐍈"), true)
  assert_eq(cg.matches("😀"), true)
  let st = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st.can_accept_str("🚀"), true)
  assert_eq(st.can_accept_codepoint(0x1F680), true)
  assert_eq(st.can_accept_codepoint(0xD800), false)
  assert_eq(st.can_accept_codepoint(0xDFFF), false)
  assert_eq(st.can_accept_codepoint(-1), false)
  assert_eq(st.can_accept_codepoint(0x110000), false)
  assert_eq(st.accept_str("🚀x"), false)
  assert_eq(st.is_complete(), false)
  assert_eq(st.accept_codepoint(0x1F680), true)
  assert_eq(st.is_complete(), true)

  let st2 = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st2.accept_char('🚀'), true)
  assert_eq(st2.is_complete(), true)
}

///|
test "engine preserves cache, rollback, allowed_ranges copy, and clone isolation" {
  let src =
    #|root ::= "ab" | "🚀c"
  let cg = @moon-gbnf.compile(src).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  let samples = ["", "a", "ab", "abc", "🚀", "🚀c", "🚀d", "x"]
  for s in samples {
    assert_eq(st.can_accept_str(s), st.clone().accept_str(s))
  }
  let before_ranges = st.allowed_ranges()
  assert_eq(st.accept_codepoint('z'.to_int()), false)
  assert_eq(st.accept_str("🚀d"), false)
  assert_eq(st.allowed_ranges(), before_ranges)
  assert_eq(st.can_accept_codepoint('a'.to_int()), true)
  assert_eq(st.can_accept_codepoint('z'.to_int()), false)

  // Mutating the array returned by allowed_ranges() must not corrupt cached state.
  let leaked = st.allowed_ranges()
  leaked.push({ start: 'z'.to_int(), end: 'z'.to_int(), })
  leaked[0] = { start: 'z'.to_int(), end: 'z'.to_int(), }
  assert_eq(st.allowed_ranges(), before_ranges)
  assert_eq(st.can_accept_codepoint('a'.to_int()), true)
  assert_eq(st.can_accept_codepoint('z'.to_int()), false)

  // Cloning and advancing clone must not affect original state's cached ranges/bitmap.
  let cloned = st.clone()
  assert_eq(cloned.accept_char('a'), true)
  assert_eq(cloned.can_accept_codepoint('b'.to_int()), true)
  assert_eq(cloned.can_accept_codepoint('a'.to_int()), false)
  assert_eq(st.can_accept_codepoint('a'.to_int()), true)
  assert_eq(st.can_accept_codepoint('b'.to_int()), false)
  assert_eq(st.allowed_ranges(), before_ranges)
}

///|
test "grammar rule_names returns ordered rule identifiers" {
  let src =
    #|root ::= greeting " " target
    #|greeting ::= "hi" | "hello"
    #|target ::= [a-z]+
  let g = @moon-gbnf.parse(src).unwrap()
  assert_eq(g.rule_names(), ["root", "greeting", "target"])
}

///|
test "grammar state reset restores initial state and invalidates cached masks" {
  let src =
    #|root ::= "ok" [0-9]
  let cg = @moon-gbnf.compile(src).unwrap()
  let vocab = ["<eos>", "ok", "5", "bad"]
  let st = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [1])
  assert_eq(st.accept_str("ok5"), true)
  assert_eq(st.is_complete(), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [0])

  st.reset()
  assert_eq(st.is_complete(), false)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [1])
  assert_eq(st.accept_str("ok"), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [2])
}
