///|
test "clone produces independent snapshots for beam search" {
  let src =
    #|root ::= "yes" | "no"
  let cg = @moon-gbnf.compile(src).unwrap()
  let base = @moon-gbnf.GrammarState::new(cg)
  let branch_a = base.clone()
  let branch_b = base.clone()
  assert_eq(branch_a.accept_str("yes"), true)
  assert_eq(branch_a.is_complete(), true)
  // Base and branch_b remain unaffected
  assert_eq(base.is_complete(), false)
  assert_eq(branch_b.accept_str("no"), true)
  assert_eq(branch_b.is_complete(), true)
}

///|
test "allowed_ranges and vocab masking gate tokens and EOS accurately" {
  let src =
    #|root ::= "{\"ok\":" ("true" | "false") "}"
  let cg = @moon-gbnf.compile(src).unwrap()
  let vocab = [
    "<eos>", // 0
     "{\"ok\":", // 1
     "true", // 2
     "false", // 3
     "null", // 4
     "}", // 5
     "true}", // 6
     "tr", // 7
     "ue}", // 8
  ]
  let st = @moon-gbnf.GrammarState::new(cg)
  // Step 0: only '{' is allowed first -> token 1 only; EOS forbidden
  assert_eq(st.allowed_ranges(), [{ start: '{'.to_int(), end: '{'.to_int(), }])
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [1])

  // Step 1: feed "{\"ok\":"
  assert_eq(st.accept_str(vocab[1]), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [2, 3, 6, 7])

  // Step 2: feed partial token "tr"
  assert_eq(st.accept_str(vocab[7]), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [8])

  // Step 3: finish with "ue}" -> now EOS (0) becomes allowed!
  assert_eq(st.accept_str(vocab[8]), true)
  assert_eq(st.is_complete(), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [0])
}

///|
fn naive_mask_vocab(
  state : @moon-gbnf.GrammarState,
  vocab : Array[String],
  eos_token_id~ : Int32 = -1,
) -> Array[Bool] {
  let out : Array[Bool] = []
  let complete = state.is_complete()
  for id = 0; id < vocab.length(); id = id + 1 {
    if id == eos_token_id {
      out.push(complete)
    } else if vocab[id].length() == 0 {
      out.push(false)
    } else {
      out.push(state.can_accept_str(vocab[id]))
    }
  }
  out
}

///|
fn naive_allowed_ids(mask : Array[Bool]) -> Array[Int32] {
  let ids : Array[Int32] = []
  for i = 0; i < mask.length(); i = i + 1 {
    if mask[i] {
      ids.push(i)
    }
  }
  ids
}

///|
fn assert_mask_equiv(
  state : @moon-gbnf.GrammarState,
  vocab : Array[String],
  eos_token_id~ : Int32 = -1,
) -> Unit raise {
  let expected_mask = naive_mask_vocab(state, vocab, eos_token_id~)
  let expected_ids = naive_allowed_ids(expected_mask)
  assert_eq(state.mask_vocab(vocab, eos_token_id~), expected_mask)
  assert_eq(state.allowed_token_ids(vocab, eos_token_id~), expected_ids)
}

///|
test "mask_vocab differential check on empty tokens, empty vocab, and EOS" {
  let cg = @moon-gbnf.compile("root ::= \"a\"? \"b\"").unwrap()
  let vocab = ["", "a", "", "b", "ab", "c"]
  let incomplete = @moon-gbnf.GrammarState::new(cg)
  assert_eq(incomplete.can_accept_str(""), true)
  assert_mask_equiv(incomplete, [], eos_token_id=0)
  for eos in [-1, 0, 2, 99] {
    assert_mask_equiv(incomplete, vocab, eos_token_id=eos)
  }

  let complete = incomplete.clone()
  assert_eq(complete.accept_char('b'), true)
  assert_eq(complete.is_complete(), true)
  assert_eq(complete.can_accept_str(""), true)
  for eos in [-1, 0, 2, 99] {
    assert_mask_equiv(complete, vocab, eos_token_id=eos)
  }
}

///|
test "mask_vocab ASCII bitmap boundaries and negated classes" {
  let cg_neg = @moon-gbnf.compile("root ::= [^\"\\\\]").unwrap()
  let st_neg = @moon-gbnf.GrammarState::new(cg_neg)
  let vocab = [
    "<eos>", "\u0000", ">", "?", "@", "A", "_", "`", "\u007f", "\u0080", "\"", "\\",
    "?", "?x", "@@", "\"a", "\\n", "\u007fa", "\u0080b",
  ]
  assert_mask_equiv(st_neg, vocab, eos_token_id=0)
  assert_eq(st_neg.can_accept_codepoint(0), true)
  assert_eq(st_neg.can_accept_codepoint(63), true)
  assert_eq(st_neg.can_accept_codepoint(64), true)
  assert_eq(st_neg.can_accept_codepoint(65), true)
  assert_eq(st_neg.can_accept_codepoint(95), true)
  assert_eq(st_neg.can_accept_codepoint(96), true)
  assert_eq(st_neg.can_accept_codepoint(127), true)
  assert_eq(st_neg.can_accept_codepoint(128), true)
  assert_eq(st_neg.can_accept_codepoint('"'.to_int()), false)
  assert_eq(st_neg.can_accept_codepoint('\\'.to_int()), false)

  let cg_rng = @moon-gbnf.compile("root ::= [@-`\\x7F]").unwrap()
  let st_rng = @moon-gbnf.GrammarState::new(cg_rng)
  assert_mask_equiv(st_rng, vocab, eos_token_id=0)
  assert_eq(st_rng.can_accept_codepoint(63), false)
  assert_eq(st_rng.can_accept_codepoint(64), true)
  assert_eq(st_rng.can_accept_codepoint(96), true)
  assert_eq(st_rng.can_accept_codepoint(97), false)
  assert_eq(st_rng.can_accept_codepoint(127), true)
  assert_eq(st_rng.can_accept_codepoint(128), false)
}

///|
test "mask_vocab handles BMP and supplementary UTF-16 surrogate pairs step-by-step" {
  let src =
    #|root ::= "{\"emoji\":\"" ([^"\\] | "\\" ["\\/bfnrt])* "\",\"cjk\":\"" [^"\\]* "\"}"
  let cg = @moon-gbnf.compile(src).unwrap()
  let vocab = [
    "<eos>", "{", "{\"emoji\":\"", "😀", "😀🚀", "a😀b", "中文", "中",
    "文", "\",\"cjk\":\"", "\"", "\"}", "x", "\\\"", "\\n", "😀\"", "中文\"}",
  ]
  let st = @moon-gbnf.GrammarState::new(cg)
  let text = "{\"emoji\":\"😀\",\"cjk\":\"中文\"}"
  assert_mask_equiv(st, vocab, eos_token_id=0)
  for c in text {
    assert_eq(st.accept_char(c), true)
    assert_mask_equiv(st, vocab, eos_token_id=0)
  }
  assert_eq(st.is_complete(), true)
}

///|
test "mask_vocab handles unpaired UTF-16 surrogates identically to can_accept_str" {
  let cg_dot = @moon-gbnf.compile("root ::= .*").unwrap()
  let cg_neg = @moon-gbnf.compile("root ::= [^\"\\\\]+").unwrap()
  let lone_lead = Bytes::from_array([b'\x00', b'\xD8']).to_unchecked_string()
  let lead_a = Bytes::from_array([b'\x00', b'\xD8', b'a', b'\x00']).to_unchecked_string()
  let lone_trail = Bytes::from_array([b'\x00', b'\xDC']).to_unchecked_string()
  let a_lead = Bytes::from_array([b'a', b'\x00', b'\xD8', b'\x00']).to_unchecked_string()
  let vocab = ["<eos>", lone_lead, lead_a, lone_trail, a_lead, "a", "😀"]
  assert_mask_equiv(@moon-gbnf.GrammarState::new(cg_dot), vocab, eos_token_id=0)
  assert_mask_equiv(@moon-gbnf.GrammarState::new(cg_neg), vocab, eos_token_id=0)
}

///|
test "mask_vocab shared prefixes, duplicates, partial failures, and convergent loops" {
  let src =
    #|root ::= "{" ws "\"k\":" ws (string | "true" | "false") ws "}"
    #|string ::= "\"" ([^"\\] | "\\" ["\\/bfnrt])* "\""
    #|ws ::= [ \t\n\r]*
  let cg = @moon-gbnf.compile(src).unwrap()
  let vocab = [
    "<eos>", " ", "  ", "   ", "{\"k\":", "{\"k\": ", "{\"k\": true", "{\"k\": tru",
    "true", "true", "tru", "false", "\"ab", "\"ab\n", "\"中文", "中文", "日本語",
    "🚀", "\"", "}", "true}", " true}", " \"ok\"}",
  ]
  let st = @moon-gbnf.GrammarState::new(cg)
  assert_mask_equiv(st, vocab, eos_token_id=0)
  assert_eq(st.accept_str("{\"k\":"), true)
  assert_mask_equiv(st, vocab, eos_token_id=0)
  assert_eq(st.accept_str(" \"ok"), true)
  assert_mask_equiv(st, vocab, eos_token_id=0)
}

///|
test "mask_vocab >32 active stacks fallback matches naive oracle" {
  let buf = StringBuilder()
  buf.write_string("root ::= ")
  for i = 1; i <= 40; i = i + 1 {
    if i > 1 {
      buf.write_string(" | ")
    }
    let d1 = i / 10
    let d2 = i % 10
    buf.write_string("\"a\" \"\{d1}\{d2}\"")
  }
  let cg = @moon-gbnf.compile(buf.to_string()).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st.accept_char('a'), true)
  assert_eq(st.active_stack_count(), 40)
  let vocab = [
    "<eos>", "", "0", "01", "40", "41", "99", "01x", "1", "20", "39", "🚀",
  ]
  assert_mask_equiv(st, vocab, eos_token_id=0)
}
