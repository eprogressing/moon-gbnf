// Copyright 2026 eprogressing
//
// Original MoonBit E2E test code in this file is licensed under the
// Apache License, Version 2.0 (see LICENSE and NOTICE).

///|
test "E3-F6-T2-01 mask_vocab empty single-token and empty-string vocab boundaries" {
  let gbnf =
    #|root ::= "ok"
  let cg = @harness.compile_gbnf_ok(gbnf)
  let st_incomplete = @gbnf.GrammarState::new(cg)
  let st_complete = @gbnf.GrammarState::new(cg)
  assert_true(st_complete.accept_str("ok"))
  assert_true(st_complete.is_complete())

  // Empty vocab []
  let empty_vocab : Array[String] = []
  assert_eq(st_incomplete.mask_vocab(empty_vocab, eos_token_id=-1), [])
  assert_eq(st_complete.mask_vocab(empty_vocab, eos_token_id=0), [])

  // Empty-string token [""]
  assert_true(st_incomplete.can_accept_str(""))
  assert_eq(st_incomplete.mask_vocab([""], eos_token_id=-1), [false])
  assert_eq(st_incomplete.mask_vocab([""], eos_token_id=0), [false])
  assert_eq(st_complete.mask_vocab([""], eos_token_id=-1), [false])
  assert_eq(st_complete.mask_vocab([""], eos_token_id=0), [true])

  // Single-token ["<eos>"]
  assert_eq(st_incomplete.mask_vocab(["<eos>"], eos_token_id=0), [false])
  assert_eq(st_complete.mask_vocab(["<eos>"], eos_token_id=0), [true])

  // Terminal dead/zero-allowed-tokens state without EOS
  assert_eq(st_complete.allowed_ranges(), [])
  assert_eq(st_complete.mask_vocab(["ok", "a", "<eos>"], eos_token_id=-1), [
    false, false, false,
  ])
  assert_eq(
    st_complete.allowed_token_ids(["ok", "a", "<eos>"], eos_token_id=-1),
    [],
  )
  assert_eq(st_complete.mask_vocab(["ok", "a", "<eos>"], eos_token_id=2), [
    false, false, true,
  ])
}

///|
test "E3-F6-T2-02 mask_vocab ASCII bitmap 127 vs 128 and surrogate plane boundaries" {
  // Grammar A: ASCII 0x20..0x7E
  let gbnf_a =
    #|root ::= [\x20-\x7e]+
  let cg_a = @harness.compile_gbnf_ok(gbnf_a)
  let st_a = @gbnf.GrammarState::new(cg_a)
  let vocab_a = [
    "\u{1f}", // 0x1F (disallowed)
     " ", // 0x20 (allowed)
     "~", // 0x7E (allowed)
     "\u{7f}", // 0x7F (disallowed)
     "\u{80}", // 0x80 (disallowed)
     "🚀", // 0x1F680 (disallowed)
     " ~", // 2-char allowed
     "~\u{7f}", // 2-char fails on 2nd char
     "\u{7f}a", // 2-char fails on 1st char
     "\u{80}a", // 2-char fails on 1st char
  ]
  assert_eq(st_a.mask_vocab(vocab_a, eos_token_id=-1), [
    false, true, true, false, false, false, true, false, false, false,
  ])

  // Grammar B: boundary at 127 (0x7F) vs 128 (0x80) and emoji 0x1F680
  let gbnf_b =
    #|root ::= [\x7f-\u0081🚀]+
  let cg_b = @harness.compile_gbnf_ok(gbnf_b)
  let st_b = @gbnf.GrammarState::new(cg_b)
  let vocab_b = [
    "~", // 0x7E (disallowed)
     "\u{7f}", // 0x7F (allowed)
     "\u{80}", // 0x80 (allowed)
     "\u{82}", // 0x82 (disallowed)
     "🚀", // 0x1F680 (allowed)
     "\u{7f}\u{80}", // 2-char allowed
     "\u{80}🚀", // 2-char allowed
     "🚀\u{82}", // 2-char fails on 2nd char
  ]
  assert_eq(st_b.mask_vocab(vocab_b, eos_token_id=-1), [
    false, true, true, false, true, true, true, false,
  ])

  // 32k vocab UTF-8 & escaped/quote token checks ("日本語", "🚀", "\\n", "\"")
  let v32 = @harness.build_vocab(32768)
  let gbnf_u =
    #|root ::= ("日本語" | "🚀" | "\\n" | "\"")+
  let cg_u = @harness.compile_gbnf_ok(gbnf_u)
  let st_u = @gbnf.GrammarState::new(cg_u)
  assert_mask_equiv(st_u, v32, 0, "utf8_escape_32k")
  let mu = st_u.mask_vocab(v32, eos_token_id=0)
  assert_token_mask_is(v32, mu, "日本語", true, "utf8_escape_32k")
  assert_token_mask_is(v32, mu, "🚀", true, "utf8_escape_32k")
  assert_token_mask_is(v32, mu, "\\n", true, "utf8_escape_32k")
  assert_token_mask_is(v32, mu, "\"", true, "utf8_escape_32k")
  assert_token_mask_is(v32, mu, "true", false, "utf8_escape_32k")
}

///|
test "E3-F6-T2-03 mask_vocab multi-char prefix trap and UTF-8 partial failure rollback" {
  let gbnf =
    #|root ::= ("abc" | "ab1" | "中文ok")
  let cg = @harness.compile_gbnf_ok(gbnf)
  let st = @gbnf.GrammarState::new(cg)
  let vocab = [
    "a", "ab", "abc", "ab1", "abd", "abcd", "ab12", "ac", "中", "中文", "中文ok",
    "中文no", "a中", "中a",
  ]
  let expected = [
    true, true, true, true, false, false, false, false, true, true, true, false,
    false, false,
  ]
  assert_eq(st.mask_vocab(vocab, eos_token_id=-1), expected)
  assert_false(st.accept_str("abd"))
  assert_eq(st.mask_vocab(vocab, eos_token_id=-1), expected)
  assert_false(st.accept_str("中文no"))
  assert_eq(st.mask_vocab(vocab, eos_token_id=-1), expected)
}

///|
test "E3-F6-T2-04 mask_vocab EOS index boundaries and text-colliding EOS token" {
  let gbnf =
    #|root ::= "ok"
  let cg = @harness.compile_gbnf_ok(gbnf)
  let vocab = ["ok", "no", "<eos>", "ok"]
  let st = @gbnf.GrammarState::new(cg)

  // Out-of-bounds / disabled EOS
  for bad_eos in [-1, -100, 4, 999] {
    assert_eq(st.mask_vocab(vocab, eos_token_id=bad_eos), [
      true, false, false, true,
    ])
  }

  // eos_token_id=0 collides with literal "ok" at index 0
  assert_eq(st.mask_vocab(vocab, eos_token_id=0), [false, false, false, true])
  // eos_token_id=3 at last index (len - 1)
  assert_eq(st.mask_vocab(vocab, eos_token_id=3), [true, false, false, false])

  assert_true(st.accept_str("ok"))
  assert_true(st.is_complete())
  assert_eq(st.mask_vocab(vocab, eos_token_id=0), [true, false, false, false])
  assert_eq(st.mask_vocab(vocab, eos_token_id=3), [false, false, false, true])
}

///|
test "E3-F6-T2-05 decode_masked_trajectory over 32768 vocab and invalid step rejection" {
  let vocab = @harness.build_vocab(32768)
  let gbnf =
    #|root ::= "{\"id\":" " "? [0-9]+ "}"
  let id_open = find_token_id(vocab, "{").unwrap()
  let id_key = find_token_id(vocab, "\"id\": ").unwrap()
  let id_num = find_token_id(vocab, "42").unwrap()
  let id_close = find_token_id(vocab, "}").unwrap()
  let id_true = find_token_id(vocab, "true").unwrap()

  let ok_res = @harness.decode_masked_trajectory(
    gbnf,
    vocab,
    [id_open, id_key, id_num, id_close, 0],
    eos_token_id=0,
  )
  assert_eq(ok_res.all_allowed_and_accepted, true)
  assert_eq(ok_res.accepted_count, 5)
  assert_eq(ok_res.eos_allowed_at_end, true)
  assert_eq(ok_res.is_complete, true)
  assert_eq(ok_res.consumed, "{\"id\": 42}")

  let premature_eos = @harness.decode_masked_trajectory(
    gbnf,
    vocab,
    [id_open, id_key, 0],
    eos_token_id=0,
  )
  assert_eq(premature_eos.all_allowed_and_accepted, false)
  assert_eq(premature_eos.failed_step, Some(2))
  assert_eq(premature_eos.failed_token_id, Some(0))

  let invalid_tok = @harness.decode_masked_trajectory(
    gbnf,
    vocab,
    [id_open, id_key, id_true],
    eos_token_id=0,
  )
  assert_eq(invalid_tok.all_allowed_and_accepted, false)
  assert_eq(invalid_tok.failed_step, Some(2))
  assert_eq(invalid_tok.failed_token_id, Some(id_true))
}

///|
test "E3-F6-T2-06 mask_vocab duplicate vocab slots bounded quantifiers and repeated cache isolation" {
  let gbnf =
    #|root ::= "true"{1,2}
  let cg = @harness.compile_gbnf_ok(gbnf)
  let vocab = ["true", "true", "false", "true", "tru", "trux"]
  let st = @gbnf.GrammarState::new(cg)
  let snap = st.clone()

  let m0 = st.mask_vocab(vocab, eos_token_id=-1)
  assert_eq(m0, [true, true, false, true, true, false])
  assert_eq(st.mask_vocab(vocab, eos_token_id=-1), m0)

  assert_true(st.accept_str("true"))
  let m1 = st.mask_vocab(vocab, eos_token_id=-1)
  assert_eq(m1, [true, true, false, true, true, false])
  assert_false(st.accept_str("trux"))
  assert_eq(st.mask_vocab(vocab, eos_token_id=-1), m1)
  // Clone stays isolated at initial state
  assert_false(snap.is_complete())
  assert_eq(snap.mask_vocab(vocab, eos_token_id=-1), m0)
  assert_eq(snap.mask_vocab(vocab, eos_token_id=0), [
    false, true, false, true, true, false,
  ])

  assert_true(st.accept_str("true"))
  assert_true(st.is_complete())
  assert_eq(st.mask_vocab(vocab, eos_token_id=-1), [
    false, false, false, false, false, false,
  ])
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=-1), [])
  assert_eq(st.mask_vocab(vocab, eos_token_id=0), [
    true, false, false, false, false, false,
  ])
}

///|
test "E3-F7-T2-01 complex nested schema compile step and mask on 128000 vocab" {
  let vocab = @harness.build_vocab(128000)
  let schema =
    #|{
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "meta": {
    #|          "type": "object",
    #|          "properties": {
    #|            "tag": { "type": "string", "pattern": "^[a-z]{2,4}$" },
    #|            "rank": { "type": "integer", "minimum": 1, "maximum": 99 }
    #|          },
    #|          "required": ["tag", "rank"],
    #|          "additionalProperties": false
    #|        }
    #|      },
    #|      "required": ["meta"]
    #|    }
    #|  ],
    #|  "properties": { "meta": true },
    #|  "additionalProperties": false
    #|}
  let cg = @harness.compile_schema_ok(schema)
  assert_true(cg.matches("{\"meta\": {\"tag\": \"ok\", \"rank\": 42}}"))
  assert_false(cg.matches("{\"meta\": {\"tag\": \"NO\", \"rank\": 42}}"))
  assert_false(cg.matches("{\"meta\": {\"tag\": \"ok\", \"rank\": 100}}"))
  assert_false(
    cg.matches("{\"meta\": {\"tag\": \"ok\", \"rank\": 42}, \"extra\": 1}"),
  )

  let st = @gbnf.GrammarState::new(cg)
  assert_true(st.accept_str("{\"meta\": {\"tag\": \"ok\", \"rank\": "))
  let mask = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(mask.length(), 128000)
  assert_eq(mask[0], false)
  assert_token_mask_is(vocab, mask, "42", true, "128k_nested_schema")
  assert_token_mask_is(vocab, mask, "99", true, "128k_nested_schema")
  assert_token_mask_is(vocab, mask, "100", false, "128k_nested_schema")
  assert_token_mask_is(vocab, mask, "0", false, "128k_nested_schema")
  assert_token_mask_is(vocab, mask, "true", false, "128k_nested_schema")
}

///|
test "E3-F7-T2-02 repeated minimal grammar mask_vocab state and cache determinism across 5 rounds" {
  let vocab = @harness.build_vocab(32768)
  let gbnf =
    #|root ::= "ok"
  let cg = @harness.compile_gbnf_ok(gbnf)

  let mut baseline_stacks_init : Int32 = -1
  let mut baseline_ranges_init : Array[@gbnf.CharRange] = []
  let mut baseline_ids_init : Array[Int32] = []
  let mut baseline_stacks_done : Int32 = -1
  let mut baseline_ranges_done : Array[@gbnf.CharRange] = []
  let mut baseline_ids_done : Array[Int32] = []

  for round = 0; round < 5; round = round + 1 {
    let st = @gbnf.GrammarState::new(cg)
    let stacks_init = st.active_stack_count()
    let ranges_init = st.allowed_ranges()
    let mask_init = st.mask_vocab(vocab, eos_token_id=0)
    let ids_init = st.allowed_token_ids(vocab, eos_token_id=0)
    assert_eq(mask_init.length(), 32768)
    assert_eq(mask_init[0], false)
    assert_token_mask_is(vocab, mask_init, "ok", true, "round_\{round}_init")

    assert_true(st.accept_str("ok"))
    assert_true(st.is_complete())
    let stacks_done = st.active_stack_count()
    let ranges_done = st.allowed_ranges()
    let mask_done = st.mask_vocab(vocab, eos_token_id=0)
    let ids_done = st.allowed_token_ids(vocab, eos_token_id=0)
    assert_eq(ids_done, [0])
    assert_eq(mask_done[0], true)

    if round == 0 {
      baseline_stacks_init = stacks_init
      baseline_ranges_init = ranges_init
      baseline_ids_init = ids_init
      baseline_stacks_done = stacks_done
      baseline_ranges_done = ranges_done
      baseline_ids_done = ids_done
    } else {
      assert_eq(stacks_init, baseline_stacks_init)
      assert_eq(ranges_init, baseline_ranges_init)
      assert_eq(ids_init, baseline_ids_init)
      assert_eq(stacks_done, baseline_stacks_done)
      assert_eq(ranges_done, baseline_ranges_done)
      assert_eq(ids_done, baseline_ids_done)
    }
  }
}
