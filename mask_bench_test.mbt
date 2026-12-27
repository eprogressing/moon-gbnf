// Copyright 2026 eprogressing
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
fn bench_push_tok(
  vocab : Array[String],
  seen : Map[String, Bool],
  tok : String,
  target : Int32,
) -> Unit {
  if vocab.length() >= target {
    return
  }
  if !seen.contains(tok) {
    seen[tok] = true
    vocab.push(tok)
  }
}

///|
fn bench_cp_str(cp : Int32) -> String {
  match cp.to_char() {
    Some(c) => c.to_string()
    None => ""
  }
}

///|
fn bench_repeat_str(unit : String, count : Int32) -> String {
  let buf = StringBuilder()
  for i = 0; i < count; i = i + 1 {
    buf.write_string(unit)
  }
  buf.to_string()
}

///|
fn bench_pascal_prefix(s : String) -> String {
  let buf = StringBuilder()
  let mut cap = true
  for c in s {
    if c == '_' {
      cap = true
    } else if cap && c >= 'a' && c <= 'z' {
      let up = (c.to_int() - 32).to_char().unwrap_or(c)
      buf.write_char(up)
      cap = false
    } else {
      buf.write_char(c)
      cap = false
    }
  }
  buf.to_string()
}

///|
fn gen_bpe_vocab(target_size : Int32) -> Array[String] {
  let vocab : Array[String] = Array(capacity=target_size)
  let seen : Map[String, Bool] = Map([])
  // 1. Special tokens (eos_token_id = 0)
  for tok in ["<eos>", "<bos>", "<pad>", "<unk>"] {
    bench_push_tok(vocab, seen, tok, target_size)
  }
  // 2. Single-char ASCII coverage
  for tok in ["\n", "\r", "\t"] {
    bench_push_tok(vocab, seen, tok, target_size)
  }
  for cp = 0x20; cp <= 0x7E; cp = cp + 1 {
    bench_push_tok(vocab, seen, bench_cp_str(cp), target_size)
  }
  // 3. JSON punctuation, escapes, and code/expression operators
  let structural = [
    "{\"", "\": \"", "\":\" ", "\", \"", "\",\" ", "\":", "\"},", "}],", "}]", "\"]",
    "[{", ": \"", "\": ", "\n  \"", "\n    \"", "},", "],", "true,", "false,", "null,",
    "\"}\n", "\\n", "\\t", "\\r", "\\\"", "\\\\", "\\/", "\\b", "\\f", "\\u0020",
    "\\u000a", "\\u4E2D", "\\u6587", "==", "!=", "<=", ">=", "&&", "||", "->", "::",
    "//", "/*", "*/", ");", "();", ") {", ") {\n", " = ", " + ", " - ", " * ", " / ",
    ";\n",
  ]
  for tok in structural {
    bench_push_tok(vocab, seen, tok, target_size)
  }
  // 4. Whitespace runs
  for n = 1; n <= 16; n = n + 1 {
    bench_push_tok(vocab, seen, bench_repeat_str(" ", n), target_size)
    bench_push_tok(vocab, seen, "\n" + bench_repeat_str(" ", n), target_size)
  }
  for n = 1; n <= 8; n = n + 1 {
    bench_push_tok(vocab, seen, bench_repeat_str("\t", n), target_size)
    bench_push_tok(vocab, seen, "\r\n" + bench_repeat_str(" ", n), target_size)
  }
  // 5. Keywords, JSON types, and schema/code literals
  let keywords = [
    "true", "false", "null", "int", "float", "bool", "void", "return", "while", "for",
    "if", "else", "struct", "enum", "fn", "pub", "let", "mut", "string", "number",
    "integer", "boolean", "object", "array", "id", "name", "env", "count", "status",
    "action", "query", "items", "tags", "price", "date", "email", "uuid", "PROD-",
    "DEV-", "STG-", "https://", "http://", "www.", ".com", ".org", ".json", "label",
    "weight", "score", "compute",
  ]
  for tok in keywords {
    bench_push_tok(vocab, seen, tok, target_size)
  }
  // 6. Numeric fragments
  for n = 0; n < 1000; n = n + 1 {
    if n < 10 {
      bench_push_tok(vocab, seen, "0\{n}", target_size)
    } else if n < 100 {
      bench_push_tok(vocab, seen, "\{n}", target_size)
      bench_push_tok(vocab, seen, "0\{n}", target_size)
    } else {
      bench_push_tok(vocab, seen, "\{n}", target_size)
    }
  }
  for n = 1; n <= 99; n = n + 1 {
    bench_push_tok(vocab, seen, "-\{n}", target_size)
  }
  for
    tok in [
      "0.", "1.", "3.14", "1e", "e-", "2024", "2025", "2026", "0000", "1000",
    ] {
    bench_push_tok(vocab, seen, tok, target_size)
  }
  // 7. Shared-prefix BPE subword clusters (~35% of target_size)
  let prefixes = [
    "get_", "set_", "is_", "has_", "on_", "to_", "from_", "parse_", "compile_", "check_",
    "http", "https", "json", "schema", "user", "item", "data", "meta", "err", "res",
    "req", "cfg", "ctx", "buf", "arr", "str", "num", "val", "key", "tag", "log",
    "sys", "app", "api", "db", "io", "net", "fs", "os", "ui",
  ]
  let stems = [
    "id", "name", "type", "list", "map", "count", "index", "state", "value", "error",
    "result", "config", "header", "body", "token", "stream", "buffer", "node", "edge",
    "path", "size", "len", "max", "min", "init", "next", "prev", "mode", "code",
    "flag", "meta", "info",
  ]
  let subword_cap = vocab.length() + target_size * 35 / 100
  let subword_limit = if subword_cap < target_size {
    subword_cap
  } else {
    target_size
  }
  let mut key_wraps = 0
  for p in prefixes {
    if vocab.length() >= subword_limit {
      break
    }
    let pp = bench_pascal_prefix(p)
    for s in stems {
      if vocab.length() >= subword_limit {
        break
      }
      let base = p + s
      bench_push_tok(vocab, seen, base, subword_limit)
      bench_push_tok(vocab, seen, " " + base, subword_limit)
      bench_push_tok(vocab, seen, pp + bench_pascal_prefix(s), subword_limit)
      if key_wraps < 2000 {
        bench_push_tok(vocab, seen, "\"" + base + "\": ", subword_limit)
        key_wraps += 1
      }
    }
  }
  // 8. Multi-byte UTF-8 tokens (~12% of target_size)
  let utf8_cap = vocab.length() + target_size * 12 / 100
  let utf8_limit = if utf8_cap < target_size { utf8_cap } else { target_size }
  let accented = [
    "café", "naïve", "résumé", "über", "español", "français", "piñata", "éclair",
    "crème", "façade", "jalapeño", "Ångström",
  ]
  for tok in accented {
    bench_push_tok(vocab, seen, tok, utf8_limit)
  }
  // Supplementary emoji (U+1F600..U+1F64F, U+1F680..U+1F69F)
  for cp = 0x1F600; cp <= 0x1F64F && vocab.length() < utf8_limit; cp = cp + 1 {
    let e = bench_cp_str(cp)
    bench_push_tok(vocab, seen, e, utf8_limit)
    bench_push_tok(vocab, seen, e + "🚀", utf8_limit)
  }
  for cp = 0x1F680; cp <= 0x1F69F && vocab.length() < utf8_limit; cp = cp + 1 {
    let e = bench_cp_str(cp)
    bench_push_tok(vocab, seen, e, utf8_limit)
    bench_push_tok(vocab, seen, " " + e, utf8_limit)
  }
  // Japanese Hiragana & Katakana
  for cp = 0x3042; cp <= 0x3093 && vocab.length() < utf8_limit; cp = cp + 1 {
    let k = bench_cp_str(cp)
    bench_push_tok(vocab, seen, k, utf8_limit)
    bench_push_tok(vocab, seen, k + bench_cp_str(cp + 1), utf8_limit)
  }
  for cp = 0x30A2; cp <= 0x30F3 && vocab.length() < utf8_limit; cp = cp + 1 {
    let k = bench_cp_str(cp)
    bench_push_tok(vocab, seen, k, utf8_limit)
    bench_push_tok(vocab, seen, k + bench_cp_str(cp + 1), utf8_limit)
  }
  // CJK (U+4E00..U+9FA5)
  for cp = 0x4E00; cp <= 0x9FA5 && vocab.length() < utf8_limit; cp = cp + 3 {
    let c1 = bench_cp_str(cp)
    let c2 = bench_cp_str(cp + 1)
    bench_push_tok(vocab, seen, c1, utf8_limit)
    bench_push_tok(vocab, seen, " " + c1, utf8_limit)
    bench_push_tok(vocab, seen, c1 + c2, utf8_limit)
  }
  // 9. Deterministic LCG BPE syllable fill to exact target_size
  let onsets = [
    "", "b", "c", "d", "f", "g", "h", "j", "k", "l", "m", "n", "p", "r", "s", "t",
    "v", "w", "z", "br", "ch", "cl", "cr", "dr", "fl", "fr", "gl", "gr", "pl", "pr",
    "sh", "sk", "sl", "sm", "sn", "sp", "st", "sw", "th", "tr",
  ]
  let nuclei = [
    "a", "e", "i", "o", "u", "ae", "ai", "au", "ea", "ee", "ei", "ie", "oa", "oo",
    "ou", "ui",
  ]
  let codas = [
    "", "d", "f", "g", "k", "l", "m", "n", "p", "r", "s", "t", "x", "z", "nd", "ng",
    "nt", "rd", "rk", "st",
  ]
  let suffixes = [
    "", "ing", "ed", "er", "ly", "tion", "ment", "able", "ness", "ize", "ify", "s",
    "es", "al", "ic", "or",
  ]
  let lead_styles = ["", " ", "_", "-", "\""]
  let mut seed : UInt32 = 0x9E3779B9U
  let mut iter : Int32 = 0
  while vocab.length() < target_size {
    seed = seed * 1664525U + 1013904223U
    let o1 = onsets[((seed >> 16) & 0x7FFFU).reinterpret_as_int() %
      onsets.length()]
    let n1 = nuclei[((seed >> 8) & 0x7FFFU).reinterpret_as_int() %
      nuclei.length()]
    let c1 = codas[(seed & 0x7FFFU).reinterpret_as_int() % codas.length()]
    seed = seed * 1664525U + 1013904223U
    let o2 = onsets[((seed >> 16) & 0x7FFFU).reinterpret_as_int() %
      onsets.length()]
    let n2 = nuclei[((seed >> 8) & 0x7FFFU).reinterpret_as_int() %
      nuclei.length()]
    let suf = suffixes[(seed & 0x7FFFU).reinterpret_as_int() % suffixes.length()]
    let style = lead_styles[iter % lead_styles.length()]
    let tok = if iter > 90000 {
      "\{style}\{o1}\{n1}\{c1}\{o2}\{n2}\{suf}_\{iter}"
    } else {
      "\{style}\{o1}\{n1}\{c1}\{o2}\{n2}\{suf}"
    }
    bench_push_tok(vocab, seen, tok, target_size)
    iter += 1
  }
  vocab
}

///|
fn bench_arith_gbnf() -> String {
  let src =
    #|root ::= stmt+
    #|stmt ::= expr ws "=" ws term ws "\n"
    #|expr ::= term (ws [+\-*/] ws term)*
    #|term ::= num | ident | "(" ws expr ws ")"
    #|ident ::= [a-zA-Z_] [a-zA-Z0-9_]*
    #|num ::= "-"? ("0" | [1-9] [0-9]*) ("." [0-9]+)?
    #|ws ::= [ \t]*
  src
}

///|
fn bench_json_gbnf() -> String {
  let src =
    #|root ::= object
    #|object ::= "{" ws (pair ("," ws pair)*)? "}" ws
    #|pair ::= string ":" ws value
    #|array ::= "[" ws (value ("," ws value)*)? "]" ws
    #|value ::= object | array | string | number | "true" ws | "false" ws | "null" ws
    #|string ::= "\"" ([^"\\] | "\\" ["\\/bfnrt])* "\"" ws
    #|number ::= "-"? ("0" | [1-9] [0-9]*) ("." [0-9]+)? ([eE] [+\-]? [0-9]+)? ws
    #|ws ::= [ \t\n\r]*
  src
}

///|
fn bench_clike_gbnf() -> String {
  let src =
    #|root ::= decl+
    #|decl ::= type ws ident ws "(" ws params? ")" ws block
    #|params ::= param ("," ws param)*
    #|param ::= type ws ident ws
    #|type ::= "int" | "float" | "bool" | "void"
    #|block ::= "{" ws stmt* "}" ws
    #|stmt ::= type ws ident ws "=" ws expr ";" ws | ident ws "=" ws expr ";" ws | "if" ws "(" ws expr ")" ws block ("else" ws block)? | "while" ws "(" ws expr ")" ws block | "return" ws expr? ";" ws
    #|expr ::= atom (ws op ws atom)*
    #|atom ::= ident | num | "(" ws expr ")"
    #|op ::= "+" | "-" | "*" | "/" | "==" | "!=" | "<" | ">"
    #|ident ::= [a-zA-Z_] [a-zA-Z0-9_]*
    #|num ::= [0-9]+ ("." [0-9]+)?
    #|ws ::= [ \t\n\r]*
  src
}

///|
fn bench_schema_json() -> String {
  let src =
    #|{
    #|  "$defs": {
    #|    "Tag": {
    #|      "type": "object",
    #|      "properties": {
    #|        "label": { "type": "string", "minLength": 1, "maxLength": 16 },
    #|        "weight": { "type": "integer", "minimum": 1, "maximum": 100 }
    #|      },
    #|      "required": ["label", "weight"],
    #|      "additionalProperties": false
    #|    }
    #|  },
    #|  "allOf": [
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "id": { "type": "integer", "minimum": 1, "maximum": 10000 },
    #|        "env": { "type": "string", "pattern": "^(PROD|STG|DEV)-[0-9]{3}$" }
    #|      },
    #|      "required": ["id", "env"]
    #|    },
    #|    {
    #|      "type": "object",
    #|      "properties": {
    #|        "tags": {
    #|          "type": "array",
    #|          "items": { "$ref": "#/$defs/Tag" },
    #|          "minItems": 1,
    #|          "maxItems": 3
    #|        },
    #|        "score": { "type": "integer", "minimum": 0, "maximum": 100 }
    #|      },
    #|      "required": ["tags", "score"]
    #|    }
    #|  ],
    #|  "properties": {
    #|    "id": true,
    #|    "env": true,
    #|    "tags": true,
    #|    "score": true
    #|  },
    #|  "additionalProperties": false
    #|}
  src
}

///|
test "bench vocab generator produces exact 32k/64k/128k sizes and matches oracle on slice" {
  let v32 = gen_bpe_vocab(32768)
  let v64 = gen_bpe_vocab(65536)
  let v128 = gen_bpe_vocab(128000)
  assert_eq(v32.length(), 32768)
  assert_eq(v64.length(), 65536)
  assert_eq(v128.length(), 128000)
  assert_eq(v32[0], "<eos>")

  let arith_cg = @moon-gbnf.compile(bench_arith_gbnf()).unwrap()
  let json_cg = @moon-gbnf.compile(bench_json_gbnf()).unwrap()
  let clike_cg = @moon-gbnf.compile(bench_clike_gbnf()).unwrap()
  let schema_cg = @moon-gbnf.compile_json_schema(bench_schema_json()).unwrap()
  assert_eq(arith_cg.matches("x = 1\n"), true)
  assert_eq(json_cg.matches("{\"key\": \"ok\"}"), true)
  assert_eq(clike_cg.matches("int compute(int n) { return n; }"), true)
  assert_eq(
    schema_cg.matches(
      "{\"id\":42,\"env\":\"PROD-007\",\"tags\":[{\"label\":\"core\",\"weight\":10}],\"score\":99}",
    ),
    true,
  )

  let slice : Array[String] = []
  for i = 0; i < 2048; i = i + 1 {
    slice.push(v32[i])
  }
  let st = @moon-gbnf.GrammarState::new(json_cg)
  assert_eq(st.accept_str("{\"key\": "), true)
  let got = st.mask_vocab(slice, eos_token_id=0)
  for i = 0; i < slice.length(); i = i + 1 {
    let exp = if i == 0 {
      st.is_complete()
    } else if slice[i].length() == 0 {
      false
    } else {
      st.can_accept_str(slice[i])
    }
    assert_eq(got[i], exp)
  }

  let st_schema = @moon-gbnf.GrammarState::new(schema_cg)
  assert_eq(st_schema.accept_str("{\"id\":42,\"env\":\""), true)
  let st_clike = @moon-gbnf.GrammarState::new(clike_cg)
  assert_eq(st_clike.accept_str("int compute(int n) { "), true)
}

///|
test "bench compile arith gbnf" (b : @bench.T) {
  let src = bench_arith_gbnf()
  b.bench(
    name="compile arith gbnf",
    fn() { b.keep(@moon-gbnf.compile(src)) },
    count=5U,
  )
}

///|
test "bench compile json gbnf" (b : @bench.T) {
  let src = bench_json_gbnf()
  b.bench(
    name="compile json gbnf",
    fn() { b.keep(@moon-gbnf.compile(src)) },
    count=5U,
  )
}

///|
test "bench compile clike gbnf" (b : @bench.T) {
  let src = bench_clike_gbnf()
  b.bench(
    name="compile clike gbnf",
    fn() { b.keep(@moon-gbnf.compile(src)) },
    count=5U,
  )
}

///|
test "bench compile json schema" (b : @bench.T) {
  let src = bench_schema_json()
  b.bench(
    name="compile json schema",
    fn() { b.keep(@moon-gbnf.compile_json_schema(src)) },
    count=5U,
  )
}

///|
test "bench accept_char json gbnf 64 chars" (b : @bench.T) {
  let cg = @moon-gbnf.compile(bench_json_gbnf()).unwrap()
  let payload = "{\"id\": 1024, \"name\": \"moon-gbnf\", \"tags\": [\"cfg\", \"llm\"], \"ok\": true}"
  b.bench(
    name="accept_char json gbnf",
    fn() {
      let st = @moon-gbnf.GrammarState::new(cg)
      let mut ok = true
      for c in payload {
        ok = ok && st.accept_char(c)
      }
      b.keep(ok && st.is_complete())
    },
    count=5U,
  )
}

///|
test "bench accept_char json schema" (b : @bench.T) {
  let cg = @moon-gbnf.compile_json_schema(bench_schema_json()).unwrap()
  let payload = "{\"id\":42,\"env\":\"PROD-007\",\"tags\":[{\"label\":\"core\",\"weight\":10}],\"score\":99}"
  b.bench(
    name="accept_char json schema",
    fn() {
      let st = @moon-gbnf.GrammarState::new(cg)
      let mut ok = true
      for c in payload {
        ok = ok && st.accept_char(c)
      }
      b.keep(ok && st.is_complete())
    },
    count=5U,
  )
}

///|
test "bench accept_str tokens json schema" (b : @bench.T) {
  let cg = @moon-gbnf.compile_json_schema(bench_schema_json()).unwrap()
  let toks = [
    "{\"id\":", "42,", "\"env\":\"", "PROD-", "007\",", "\"tags\":[{", "\"label\":\"",
    "core\",", "\"weight\":", "10}],", "\"score\":", "99}",
  ]
  b.bench(
    name="accept_str 12 tokens json schema",
    fn() {
      let st = @moon-gbnf.GrammarState::new(cg)
      let mut ok = true
      for tok in toks {
        ok = ok && st.accept_str(tok)
      }
      b.keep(ok && st.is_complete())
    },
    count=5U,
  )
}

///|
test "bench mask_vocab 32k json gbnf mid-value" (b : @bench.T) {
  let vocab = gen_bpe_vocab(32768)
  let cg = @moon-gbnf.compile(bench_json_gbnf()).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  ignore(st.accept_str("{\"key\": "))
  b.bench(
    name="mask_vocab 32k json mid-value",
    fn() { b.keep(st.mask_vocab(vocab, eos_token_id=0)) },
    count=5U,
  )
}

///|
test "bench mask_vocab 64k json gbnf mid-value" (b : @bench.T) {
  let vocab = gen_bpe_vocab(65536)
  let cg = @moon-gbnf.compile(bench_json_gbnf()).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  ignore(st.accept_str("{\"key\": "))
  b.bench(
    name="mask_vocab 64k json mid-value",
    fn() { b.keep(st.mask_vocab(vocab, eos_token_id=0)) },
    count=5U,
  )
}

///|
test "bench mask_vocab 128k json gbnf mid-value" (b : @bench.T) {
  let vocab = gen_bpe_vocab(128000)
  let cg = @moon-gbnf.compile(bench_json_gbnf()).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  ignore(st.accept_str("{\"key\": "))
  b.bench(
    name="mask_vocab 128k json mid-value",
    fn() { b.keep(st.mask_vocab(vocab, eos_token_id=0)) },
    count=5U,
  )
}

///|
test "bench mask_vocab 128k schema mid-value" (b : @bench.T) {
  let vocab = gen_bpe_vocab(128000)
  let cg = @moon-gbnf.compile_json_schema(bench_schema_json()).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  ignore(st.accept_str("{\"id\":42,\"env\":\""))
  b.bench(
    name="mask_vocab 128k schema mid-value",
    fn() { b.keep(st.mask_vocab(vocab, eos_token_id=0)) },
    count=5U,
  )
}

///|
test "bench mask_vocab 128k clike mid-body" (b : @bench.T) {
  let vocab = gen_bpe_vocab(128000)
  let cg = @moon-gbnf.compile(bench_clike_gbnf()).unwrap()
  let st = @moon-gbnf.GrammarState::new(cg)
  ignore(st.accept_str("int compute(int n) { "))
  b.bench(
    name="mask_vocab 128k clike mid-body",
    fn() { b.keep(st.mask_vocab(vocab, eos_token_id=0)) },
    count=5U,
  )
}
