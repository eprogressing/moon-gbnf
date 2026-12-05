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
