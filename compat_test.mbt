// Copyright 2026 eprogressing
//
// Original MoonBit test code in this file and all moon-gbnf library source
// code are original works licensed under the Apache License, Version 2.0
// (see LICENSE and NOTICE).
//
// Third-party attribution:
// The embedded/adapted GBNF grammar test fixtures in this file (`json.gbnf`,
// `arithmetic.gbnf`, `list.gbnf`, `c.gbnf`, `chess.gbnf`, `english.gbnf`,
// `japanese.gbnf`, `json_arr.gbnf`) are derived from `ggml-org/llama.cpp`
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

///|
fn raw_c_gbnf() -> String {
  let s =
    #|root ::= (declaration)*
    #|
    #|declaration ::= dataType identifier "(" parameter? ")" "{" statement* "}"
    #|
    #|dataType  ::= "int" ws | "float" ws | "char" ws
    #|identifier ::= [a-zA-Z_] [a-zA-Z_0-9]*
    #|
    #|parameter ::= dataType identifier
    #|
    #|statement ::=
    #|    ( dataType identifier ws "=" ws expression ";" ) |
    #|    ( identifier ws "=" ws expression ";" ) |
    #|    ( identifier ws "(" argList? ")" ";" ) |
    #|    ( "return" ws expression ";" ) |
    #|    ( "while" "(" condition ")" "{" statement* "}" ) |
    #|    ( "for" "(" forInit ";" ws condition ";" ws forUpdate ")" "{" statement* "}" ) |
    #|    ( "if" "(" condition ")" "{" statement* "}" ("else" "{" statement* "}")? ) |
    #|    ( singleLineComment ) |
    #|    ( multiLineComment )
    #|
    #|forInit ::= dataType identifier ws "=" ws expression | identifier ws "=" ws expression
    #|forUpdate ::= identifier ws "=" ws expression
    #|
    #|condition ::= expression relationOperator expression
    #|relationOperator ::= ("<=" | "<" | "==" | "!=" | ">=" | ">")
    #|
    #|expression ::= term (("+" | "-") term)*
    #|term ::= factor(("*" | "/") factor)*
    #|
    #|factor ::= identifier | number | unaryTerm | funcCall | parenExpression
    #|unaryTerm ::= "-" factor
    #|funcCall ::= identifier "(" argList? ")"
    #|parenExpression ::= "(" ws expression ws ")"
    #|
    #|argList ::= expression ("," ws expression)*
    #|
    #|number ::= [0-9]+
    #|
    #|singleLineComment ::= "//" [^\n]* "\n"
    #|multiLineComment ::= "/*" ( [^*] | ("*" [^/]) )* "*/"
    #|
    #|ws ::= ([ \t\n]+)
  s
}

///|
fn raw_chess_gbnf() -> String {
  let s =
    #|# Specifies chess moves as a list in algebraic notation, using PGN conventions
    #|
    #|# Force first move to "1. ", then any 1-2 digit number after, relying on model to follow the pattern
    #|root    ::= "1. " move " " move "\n" ([1-9] [0-9]? ". " move " " move "\n")+
    #|move    ::= (pawn | nonpawn | castle) [+#]?
    #|
    #|# piece type, optional file/rank, optional capture, dest file & rank
    #|nonpawn ::= [NBKQR] [a-h]? [1-8]? "x"? [a-h] [1-8]
    #|
    #|# optional file & capture, dest file & rank, optional promotion
    #|pawn    ::= ([a-h] "x")? [a-h] [1-8] ("=" [NBKQR])?
    #|
    #|castle  ::= "O-O" "-O"?
  s
}

///|
fn raw_english_gbnf() -> String {
  let s =
    #|# note: this might be incomplete, mostly an example
    #|root        ::= en-char+ ([ \t\n] en-char+)*
    #|en-char     ::= letter | digit | punctuation
    #|letter      ::= [a-zA-Z]
    #|digit       ::= [0-9]
    #|punctuation ::= [!"#$%&'()*+,-./:;<=>?@[\\\]^_`{|}~]
  s
}

///|
fn raw_japanese_gbnf() -> String {
  let s =
    #|# A probably incorrect grammar for Japanese
    #|root        ::= jp-char+ ([ \t\n] jp-char+)*
    #|jp-char     ::= hiragana | katakana | punctuation | cjk
    #|hiragana    ::= [ぁ-ゟ]
    #|katakana    ::= [ァ-ヿ]
    #|punctuation ::= [、-〾]
    #|cjk         ::= [一-鿿]
  s
}

///|
fn raw_json_arr_gbnf() -> String {
  let s =
    #|# This is the same as json.gbnf but we restrict whitespaces at the end of the root array
    #|# Useful for generating JSON arrays
    #|
    #|root   ::= arr
    #|value  ::= object | array | string | number | ("true" | "false" | "null") ws
    #|
    #|arr  ::=
    #|  "[\n" ws (
    #|            value
    #|    (",\n" ws value)*
    #|  )? "]"
    #|
    #|object ::=
    #|  "{" ws (
    #|            string ":" ws value
    #|    ("," ws string ":" ws value)*
    #|  )? "}" ws
    #|
    #|array  ::=
    #|  "[" ws (
    #|            value
    #|    ("," ws value)*
    #|  )? "]" ws
    #|
    #|string ::=
    #|  "\"" (
    #|    [^"\\\x7F\x00-\x1F] |
    #|    "\\" (["\\bfnrt] | "u" [0-9a-fA-F]{4}) # escapes
    #|  )* "\"" ws
    #|
    #|number ::= ("-"? ([0-9] | [1-9] [0-9]{0,15})) ("." [0-9]+)? ([eE] [-+]? [1-9] [0-9]{0,15})? ws
    #|
    #|# Optional space: by convention, applied in this grammar after literal chars when allowed
    #|ws ::= | " " | "\n" [ \t]{0,20}
  s
}

///|
fn raw_upstream_arithmetic_gbnf() -> String {
  let s =
    #|root  ::= (expr "=" ws term "\n")+
    #|expr  ::= term ([-+*/] term)*
    #|term  ::= ident | num | "(" ws expr ")" ws
    #|ident ::= [a-z] [a-z0-9_]* ws
    #|num   ::= [0-9]+ ws
    #|ws    ::= [ \t\n]*
  s
}

///|
test "llama.cpp compatibility: official c.gbnf" {
  // Mirrors ggml-org/llama.cpp grammars/c.gbnf
  let cg = @moon-gbnf.compile(raw_c_gbnf()).unwrap()
  assert_eq(cg.matches("int main(){int x = 1;return x;}"), true)
  assert_eq(cg.matches("float f(int a){if(a>0){a = a+1;}return a;}"), true)
  assert_eq(cg.matches("int main(){// ok\nreturn 0;}"), true)
  assert_eq(cg.matches("int main(){/* ok */return 0;}"), true)
  assert_eq(cg.matches("int main(){returnx;}"), false)
  assert_eq(cg.matches("int main(){/* unclosed"), false)
}

///|
test "llama.cpp compatibility: official chess.gbnf" {
  // Mirrors ggml-org/llama.cpp grammars/chess.gbnf
  let cg = @moon-gbnf.compile(raw_chess_gbnf()).unwrap()
  assert_eq(cg.matches("1. e4 e5\n2. Nf3 Nc6\n"), true)
  assert_eq(cg.matches("1. e4 e5\n2. O-O Bxf7+\n"), true)
  assert_eq(cg.matches("1. e8=Q# O-O-O\n2. axb8=N Kf7\n"), true)
  // Missing second move (grammar requires + after move 1)
  assert_eq(cg.matches("1. e4 e5\n"), false)
  // Illegal piece letter Z
  assert_eq(cg.matches("1. Ze4 e5\n2. Nf3 Nc6\n"), false)
}

///|
test "llama.cpp compatibility: official english.gbnf" {
  // Mirrors ggml-org/llama.cpp grammars/english.gbnf
  let cg = @moon-gbnf.compile(raw_english_gbnf()).unwrap()
  assert_eq(cg.matches("Hello, world! [2026]#1"), true)
  assert_eq(cg.matches("a\\b]c^d~e"), true)
  assert_eq(cg.matches("日本語"), false)
  assert_eq(cg.matches(""), false)
}

///|
test "llama.cpp compatibility: official japanese.gbnf" {
  // Mirrors ggml-org/llama.cpp grammars/japanese.gbnf
  let cg = @moon-gbnf.compile(raw_japanese_gbnf()).unwrap()
  assert_eq(cg.matches("日本語テスト。"), true)
  assert_eq(cg.matches("こんにちは 世界"), true)
  assert_eq(cg.matches("hello"), false)
  assert_eq(cg.matches(""), false)
}

///|
test "llama.cpp compatibility: official json_arr.gbnf" {
  // Mirrors ggml-org/llama.cpp grammars/json_arr.gbnf
  let cg = @moon-gbnf.compile(raw_json_arr_gbnf()).unwrap()
  assert_eq(cg.matches("[\n]"), true)
  assert_eq(cg.matches("[\n\"a\",\n 123,\n true]"), true)
  // Trailing whitespace after closing ']' is disallowed
  assert_eq(cg.matches("[\n] "), false)
  assert_eq(cg.matches("{\"a\": 1}"), false)
}

///|
test "llama.cpp compatibility: upstream verbatim arithmetic.gbnf" {
  // Mirrors ggml-org/llama.cpp grammars/arithmetic.gbnf
  let cg = @moon-gbnf.compile(raw_upstream_arithmetic_gbnf()).unwrap()
  assert_eq(cg.matches("x +2*(y -3) = 10\n"), true)
  assert_eq(cg.matches("1 + = 2\n"), false)
}

///|
test "llama.cpp compatibility: all official grammars survive to_gbnf AST round-trip" {
  let grammars = [
    raw_c_gbnf(),
    raw_chess_gbnf(),
    raw_english_gbnf(),
    raw_japanese_gbnf(),
    raw_json_arr_gbnf(),
    raw_upstream_arithmetic_gbnf(),
  ]
  for src in grammars {
    let g1 = @moon-gbnf.parse(src).unwrap()
    assert_eq(g1.validate().is_valid(), true)
    let formatted = g1.to_gbnf()
    let g2 = @moon-gbnf.parse(formatted).unwrap()
    assert_eq(g2.to_gbnf(), formatted)
    assert_eq(g2.rules.length(), g1.rules.length())
    for i = 0; i < g1.rules.length(); i = i + 1 {
      assert_eq(g2.rules[i].name, g1.rules[i].name)
    }
    assert_eq(g2.compile().unwrap(), g1.compile().unwrap())
  }
}

///|
test "incremental decoding: chess.gbnf EOS gating and allowed_token_ids" {
  let cg = @moon-gbnf.compile(raw_chess_gbnf()).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  let vocab = ["<eos>", "1. ", "e4 ", "e5\n", "2. ", "Nf3 ", "Nc6\n", "Z9 "]
  assert_eq(st.allowed_token_ids(vocab, eos_token_id=0), [1])
  assert_eq(st.accept_str("1. e4 e5\n"), true)
  // After move 1, EOS is still blocked because move 2+ is required
  assert_eq(st.is_complete(), false)
  assert_eq(st.mask_vocab(vocab, eos_token_id=0)[0], false)
  assert_eq(st.accept_str("2. Nf3 Nc6\n"), true)
  assert_eq(st.is_complete(), true)
  assert_eq(st.mask_vocab(vocab, eos_token_id=0)[0], true)
}

///|
test "incremental decoding: japanese.gbnf multi-byte UTF-8 vocab masking" {
  let cg = @moon-gbnf.compile(raw_japanese_gbnf()).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  let vocab = ["<eos>", "あ", "カタ", "漢字", "abc", " "]
  // Initially space and ASCII are blocked, Japanese tokens allowed
  let mask0 = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(mask0, [false, true, true, true, false, false])
  assert_eq(st.accept_str("あ"), true)
  // Now complete and space is also allowed
  let mask1 = st.mask_vocab(vocab, eos_token_id=0)
  assert_eq(mask1, [true, true, true, true, false, true])
}

///|
test "parser regression: leading pipe empty alternative" {
  let cg = @moon-gbnf.compile("root ::= | \"a\"").unwrap()
  assert_eq(cg.matches(""), true)
  assert_eq(cg.matches("a"), true)
  assert_eq(cg.matches("b"), false)
}

///|
test "parser regression: GBNF character class edge cases []a], [^]a], [-a], [a-]" {
  let cg1 = @moon-gbnf.compile("root ::= []a]").unwrap()
  assert_eq(cg1.matches("]"), true)
  assert_eq(cg1.matches("a"), true)
  assert_eq(cg1.matches("b"), false)

  let cg2 = @moon-gbnf.compile("root ::= [^]a]").unwrap()
  assert_eq(cg2.matches("b"), true)
  assert_eq(cg2.matches("]"), false)
  assert_eq(cg2.matches("a"), false)

  let cg3 = @moon-gbnf.compile("root ::= [-a] [a-]").unwrap()
  assert_eq(cg3.matches("-a"), true)
  assert_eq(cg3.matches("a-"), true)
  assert_eq(cg3.matches("ba"), false)
}

///|
test "parser and lowerer regression: quantifiers {0}, {2}, {2,}, {0,3}" {
  let cg = @moon-gbnf.compile(
    "root ::= \"x\" \"y\"{0} \"a\"{2} \"b\"{2,} \"c\"{0,3}",
  ).unwrap()
  assert_eq(cg.matches("xaabb"), true)
  assert_eq(cg.matches("xaabbbccc"), true)
  assert_eq(cg.matches("xyab"), false)
  assert_eq(cg.matches("xaabccc" + "c"), false)
}

///|
test "parser regression: Unicode supplementary escape \\U0001F600" {
  let cg = @moon-gbnf.compile(
    "root ::= \"\\U0001F600\" [\\U0001F601-\\U0001F603]",
  ).unwrap()
  assert_eq(cg.matches("😀😁"), true)
  assert_eq(cg.matches("😀😃"), true)
  assert_eq(cg.matches("😀😄"), false)
}

///|
test "validator regression: EmptyCharClass, InvalidCharRange, LeftRecursion, EmptyCycle" {
  let g_empty_cls = @moon-gbnf.Grammar::{
    rules: [
      {
        name: "root",
        expr: @moon-gbnf.Expr::CharClass([], false),
        span: { line: 1, col: 1, offset: 0, },
      },
    ],
  }
  assert_eq(
    g_empty_cls.validate().errors()[0].code,
    @moon-gbnf.ValidationCode::EmptyCharClass,
  )

  let g_bad_range = @moon-gbnf.Grammar::{
    rules: [
      {
        name: "root",
        expr: @moon-gbnf.Expr::CharClass([{ start: 122, end: 97, }], false),
        span: { line: 1, col: 1, offset: 0, },
      },
    ],
  }
  assert_eq(
    g_bad_range.validate().errors()[0].code,
    @moon-gbnf.ValidationCode::InvalidCharRange,
  )

  let g_left_rec = @moon-gbnf.parse("root ::= root \"a\" | \"a\"").unwrap()
  assert_eq(
    g_left_rec.validate().errors()[0].code,
    @moon-gbnf.ValidationCode::LeftRecursion,
  )

  let g_empty_cycle = @moon-gbnf.parse("root ::= a\na ::= b\nb ::= a").unwrap()
  let mut has_empty_cycle = false
  for issue in g_empty_cycle.validate().errors() {
    if issue.code == @moon-gbnf.ValidationCode::EmptyCycle {
      has_empty_cycle = true
    }
  }
  assert_eq(has_empty_cycle, true)
}

///|
test "Grammar::issue_span resolves spans accurately for all issue kinds" {
  // DuplicateRule points to 2nd rule definition; UndefinedRule points to referencing rule
  let src =
    #|root ::= helper
    #|helper ::= "a"
    #|helper ::= missing
  let g = @moon-gbnf.parse(src).unwrap()
  let errs = g.validate().errors()
  let mut dup_span : @moon-gbnf.Span? = None
  let mut undef_span : @moon-gbnf.Span? = None
  for err in errs {
    if err.code == @moon-gbnf.ValidationCode::DuplicateRule {
      dup_span = g.issue_span(err)
    } else if err.code == @moon-gbnf.ValidationCode::UndefinedRule {
      undef_span = g.issue_span(err)
    }
  }
  assert_eq(dup_span, Some({ line: 3, col: 1, offset: 31, }))
  assert_eq(undef_span, Some({ line: 2, col: 1, offset: 16, }))

  // EmptyGrammar & MissingRoot return None
  let empty_g = @moon-gbnf.parse("").unwrap()
  assert_eq(empty_g.issue_span(empty_g.validate().errors()[0]), None)
  let no_root_g = @moon-gbnf.parse("a ::= \"x\"").unwrap()
  assert_eq(no_root_g.issue_span(no_root_g.validate().errors()[0]), None)
}

///|
test "parser regression: ParseError reports accurate line and col" {
  match @moon-gbnf.parse("root ::= \"ok\"\nbad ::= \"unterminated") {
    Err(err) => {
      assert_eq(err.span.line, 2)
      assert_eq(err.span.col, 9)
    }
    Ok(_) => abort("expected ParseError")
  }
}

///|
test "engine regression: can_accept_codepoint and can_accept_str do not mutate state" {
  let cg = @moon-gbnf.compile("root ::= \"abc\" | \"abd\"").unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  assert_eq(st.can_accept_codepoint('a'.to_int()), true)
  assert_eq(st.can_accept_codepoint('z'.to_int()), false)
  assert_eq(st.can_accept_str("abc"), true)
  assert_eq(st.can_accept_str("abz"), false)
  // State remains at initial position
  assert_eq(st.accept_str("abd"), true)
  assert_eq(st.is_complete(), true)
}

///|
test "engine regression: GrammarState::clone forks independent decoding branches" {
  let cg = @moon-gbnf.compile("root ::= \"ab\" | \"ac\"").unwrap()
  let s1 = @moon-gbnf.GrammarState::new(cg)
  assert_eq(s1.accept_char('a'), true)
  let s2 = s1.clone()
  assert_eq(s1.accept_char('b'), true)
  assert_eq(s1.is_complete(), true)
  // Cloned branch s2 is still at 'a' and accepts 'c'
  assert_eq(s2.is_complete(), false)
  assert_eq(s2.accept_char('c'), true)
  assert_eq(s2.is_complete(), true)
}
