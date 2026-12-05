// Copyright 2026 eprogressing
//
// Original MoonBit test code in this file and all moon-gbnf library source
// code are original works licensed under the Apache License, Version 2.0
// (see LICENSE and NOTICE).
//
// Third-party attribution:
// The embedded/adapted GBNF grammar test fixtures in this file (`json.gbnf`,
// `arithmetic.gbnf`, `list.gbnf`) are derived from `ggml-org/llama.cpp`
// (`https://github.com/ggml-org/llama.cpp`, `grammars/*.gbnf`) under the MIT
// License:
//   Copyright (c) 2023-2026 The ggml authors
// The full verbatim MIT License text is distributed in
// `licenses/LICENSE-llama.cpp-MIT.txt` and `THIRD_PARTY_LICENSES.md`.

///|
test "llama.cpp compatibility: full RFC 8259 JSON grammar" {
  // Mirrors ggml-org/llama.cpp grammars/json.gbnf
  let json_gbnf =
    #|root   ::= object
    #|value  ::= object | array | string | number | ("true" | "false" | "null") ws
    #|object ::= "{" ws ( string ":" ws value ("," ws string ":" ws value)* )? "}" ws
    #|array  ::= "[" ws ( value ("," ws value)* )? "]" ws
    #|string ::= "\"" ( [^"\\\x7F\x00-\x1F] | "\\" (["\\bfnrt/] | "u" [0-9a-fA-F]{4}) )* "\"" ws
    #|number ::= ("-"? ([0-9] | [1-9] [0-9]{0,15})) ("." [0-9]+)? ([eE] [-+]? [0-9] [1-9]{0,15})? ws
    #|ws     ::= | " " | "\n" [ \t]{0,20}
  let cg = @moon-gbnf.compile(json_gbnf).unwrap()
  assert_eq(cg.matches("{\"hello\": \"world\", \"pi\": 3.14159}"), true)
  assert_eq(cg.matches("{\"escaped\": \"line1\\n\\u4E2D\\u6587\"}"), true)
  assert_eq(cg.matches("{\"arr\": [1, -2, 1e5, true, false, null, {}]}"), true)
  assert_eq(cg.matches("{\"bad_unicode\": \"\\u123G\"}"), false)
  assert_eq(cg.matches("{\"trailing_comma\": [1, 2,]}"), false)
}

///|
test "llama.cpp compatibility: arithmetic expression grammar" {
  // Mirrors ggml-org/llama.cpp grammars/arithmetic.gbnf
  let arith_gbnf =
    #|root  ::= (expr "=" ws term "\n")+
    #|expr  ::= term ([-+*/] ws term)*
    #|term  ::= ident | num | "(" ws expr ")" ws
    #|ident ::= [a-z] [a-z0-9_]* ws
    #|num   ::= [0-9]+ ws
    #|ws    ::= [ \t]*
  let cg = @moon-gbnf.compile(arith_gbnf).unwrap()
  assert_eq(cg.matches("x + 2 * (y - 3) = 10\n"), true)
  assert_eq(cg.matches("a = 1\nb = 2\n"), true)
  assert_eq(cg.matches("1 + = 2\n"), false)
  assert_eq(cg.matches("(a + b = 3\n"), false)
}

///|
test "llama.cpp compatibility: markdown bullet list grammar" {
  // Mirrors ggml-org/llama.cpp grammars/list.gbnf
  let list_gbnf =
    #|root ::= item+
    #|item ::= "- " [^\r\n\x0b\x0c\x85\u2028\u2029]+ "\n"
  let cg = @moon-gbnf.compile(list_gbnf).unwrap()
  assert_eq(cg.matches("- First item\n- Second 中文 item\n"), true)
  assert_eq(cg.matches("Not a bullet\n"), false)
  assert_eq(cg.matches("- \n"), false)
}

///|
test "end-to-end constrained decoding simulation over json schema" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "action": { "enum": ["reply", "search"] },
    #|    "confidence": { "type": "number" }
    #|  },
    #|  "required": ["action", "confidence"]
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  let vocab = [
    "<eos>", // 0
     "{\"action\": \"", // 1
     "search", // 2
     "hack", // 3 (illegal enum)
     "\", \"confidence\": ", // 4
     "0.95", // 5
     "\"high\"", // 6 (illegal string for number)
     "}", // 7
  ]
  let st = @moon-gbnf.GrammarState::new(cg)
  // Step through a simulated LLM token stream, checking mask at each step
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [1])
  assert_eq(st.accept_str(vocab[1]), true)

  // Only "search" is allowed from vocab (not "hack")
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [2])
  assert_eq(st.accept_str(vocab[2]), true)

  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [4])
  assert_eq(st.accept_str(vocab[4]), true)

  // Only numeric "0.95" is allowed (not "\"high\"")
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [5])
  assert_eq(st.accept_str(vocab[5]), true)

  // Closing brace allowed, EOS still blocked
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [7])
  assert_eq(st.accept_str(vocab[7]), true)

  // Now complete -> EOS (0) is unlocked
  assert_eq(st.is_complete(), true)
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [0])
}
