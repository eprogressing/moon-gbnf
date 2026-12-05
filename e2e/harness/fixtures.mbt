// Copyright 2026 eprogressing
//
// Original MoonBit harness code in this file is licensed under the Apache
// License, Version 2.0 (see LICENSE and NOTICE).
//
// Third-party attribution:
// The embedded GBNF grammar fixtures in this file (`arithmetic.gbnf`, `c.gbnf`,
// `chess.gbnf`, `english.gbnf`, `japanese.gbnf`, `json.gbnf`, `json_arr.gbnf`,
// `list.gbnf`) are derived verbatim from `ggml-org/llama.cpp`
// (`https://github.com/ggml-org/llama.cpp`, `grammars/*.gbnf`) under the MIT
// License:
//   Copyright (c) 2023-2026 The ggml authors
// The full verbatim MIT License text is distributed in
// `licenses/LICENSE-llama.cpp-MIT.txt`, `THIRD_PARTY_LICENSES.md`, and
// `e2e/fixtures/LICENSE_ATTRIBUTIONS.md`.

///|
/// Verbatim `ggml-org/llama.cpp` `grammars/arithmetic.gbnf` fixture.
pub fn fixture_arithmetic() -> String {
  let body =
    #|root  ::= (expr "=" ws term "\n")+
    #|expr  ::= term ([-+*/] term)*
    #|term  ::= ident | num | "(" ws expr ")" ws
    #|ident ::= [a-z] [a-z0-9_]* ws
    #|num   ::= [0-9]+ ws
    #|ws    ::= [ \t\n]*
  body + "\n"
}

///|
/// Verbatim `ggml-org/llama.cpp` `grammars/c.gbnf` fixture.
pub fn fixture_c() -> String {
  let body =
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
  body + "\n"
}

///|
/// Verbatim `ggml-org/llama.cpp` `grammars/chess.gbnf` fixture.
pub fn fixture_chess() -> String {
  let body =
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
  body + "\n"
}

///|
/// Verbatim `ggml-org/llama.cpp` `grammars/english.gbnf` fixture.
pub fn fixture_english() -> String {
  let body =
    #|# note: this might be incomplete, mostly an example
    #|root        ::= en-char+ ([ \t\n] en-char+)*
    #|en-char     ::= letter | digit | punctuation
    #|letter      ::= [a-zA-Z]
    #|digit       ::= [0-9]
    #|punctuation ::= [!"#$%&'()*+,-./:;<=>?@[\\\]^_`{|}~]
  body + "\n"
}

///|
/// Verbatim `ggml-org/llama.cpp` `grammars/japanese.gbnf` fixture.
pub fn fixture_japanese() -> String {
  let body =
    #|# A probably incorrect grammar for Japanese
    #|root        ::= jp-char+ ([ \t\n] jp-char+)*
    #|jp-char     ::= hiragana | katakana | punctuation | cjk
    #|hiragana    ::= [ぁ-ゟ]
    #|katakana    ::= [ァ-ヿ]
    #|punctuation ::= [、-〾]
    #|cjk         ::= [一-鿿]
  body + "\n"
}

///|
/// Verbatim `ggml-org/llama.cpp` `grammars/json.gbnf` fixture.
pub fn fixture_json() -> String {
  let body =
    #|root   ::= object
    #|value  ::= object | array | string | number | ("true" | "false" | "null") ws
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
    #|number ::= ("-"? ([0-9] | [1-9] [0-9]{0,15})) ("." [0-9]+)? ([eE] [-+]? [0-9] [1-9]{0,15})? ws
    #|
    #|# Optional space: by convention, applied in this grammar after literal chars when allowed
    #|ws ::= | " " | "\n" [ \t]{0,20}
  body + "\n"
}

///|
/// Verbatim `ggml-org/llama.cpp` `grammars/json_arr.gbnf` fixture.
pub fn fixture_json_arr() -> String {
  let body =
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
  body + "\n"
}

///|
/// Verbatim `ggml-org/llama.cpp` `grammars/list.gbnf` fixture.
pub fn fixture_list() -> String {
  let body =
    #|root ::= item+
    #|
    #|# Excludes various line break characters
    #|item ::= "- " [^\r\n\x0b\x0c\x85\u2028\u2029]+ "\n"
  body + "\n"
}

///|
/// Return the list of all 8 `llama.cpp` fixture names (without `.gbnf` extension).
pub fn all_fixture_names() -> Array[String] {
  [
    "arithmetic", "c", "chess", "english", "japanese", "json", "json_arr", "list",
  ]
}

///|
/// Look up one of the 8 verbatim `llama.cpp` fixture grammars by name (with or without `.gbnf`).
pub fn get_fixture_gbnf(name : String) -> String? {
  match name {
    "arithmetic" | "arithmetic.gbnf" => Some(fixture_arithmetic())
    "c" | "c.gbnf" => Some(fixture_c())
    "chess" | "chess.gbnf" => Some(fixture_chess())
    "english" | "english.gbnf" => Some(fixture_english())
    "japanese" | "japanese.gbnf" => Some(fixture_japanese())
    "json" | "json.gbnf" => Some(fixture_json())
    "json_arr" | "json_arr.gbnf" => Some(fixture_json_arr())
    "list" | "list.gbnf" => Some(fixture_list())
    _ => None
  }
}
