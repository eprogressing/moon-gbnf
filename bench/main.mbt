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
fn push_tok(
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
fn cp_str(cp : Int32) -> String {
  match cp.to_char() {
    Some(c) => c.to_string()
    None => ""
  }
}

///|
fn repeat_str(unit : String, count : Int32) -> String {
  let buf = StringBuilder()
  for i = 0; i < count; i = i + 1 {
    buf.write_string(unit)
  }
  buf.to_string()
}

///|
fn pascal_prefix(s : String) -> String {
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
/// Generate a deterministic pure-MoonBit BPE-style token vocabulary of `target_size`.
fn gen_bpe_vocab(target_size : Int32) -> Array[String] {
  let vocab : Array[String] = Array(capacity=target_size)
  let seen : Map[String, Bool] = Map([])
  for tok in ["<eos>", "<bos>", "<pad>", "<unk>"] {
    push_tok(vocab, seen, tok, target_size)
  }
  for tok in ["\n", "\r", "\t"] {
    push_tok(vocab, seen, tok, target_size)
  }
  for cp = 0x20; cp <= 0x7E; cp = cp + 1 {
    push_tok(vocab, seen, cp_str(cp), target_size)
  }
  let structural = [
    "{\"", "\": \"", "\":\" ", "\", \"", "\",\" ", "\":", "\"},", "}],", "}]", "\"]",
    "[{", ": \"", "\": ", "\n  \"", "\n    \"", "},", "],", "true,", "false,", "null,",
    "\"}\n", "\\n", "\\t", "\\r", "\\\"", "\\\\", "\\/", "\\b", "\\f", "\\u0020",
    "\\u000a", "\\u4E2D", "\\u6587", "==", "!=", "<=", ">=", "&&", "||", "->", "::",
    "//", "/*", "*/", ");", "();", ") {", ") {\n", " = ", " + ", " - ", " * ", " / ",
    ";\n",
  ]
  for tok in structural {
    push_tok(vocab, seen, tok, target_size)
  }
  for n = 1; n <= 16; n = n + 1 {
    push_tok(vocab, seen, repeat_str(" ", n), target_size)
    push_tok(vocab, seen, "\n" + repeat_str(" ", n), target_size)
  }
  for n = 1; n <= 8; n = n + 1 {
    push_tok(vocab, seen, repeat_str("\t", n), target_size)
    push_tok(vocab, seen, "\r\n" + repeat_str(" ", n), target_size)
  }
  let keywords = [
    "true", "false", "null", "int", "float", "bool", "void", "return", "while", "for",
    "if", "else", "struct", "enum", "fn", "pub", "let", "mut", "string", "number",
    "integer", "boolean", "object", "array", "id", "name", "env", "count", "status",
    "action", "query", "items", "tags", "price", "date", "email", "uuid", "PROD-",
    "DEV-", "STG-", "https://", "http://", "www.", ".com", ".org", ".json", "label",
    "weight", "score", "compute",
  ]
  for tok in keywords {
    push_tok(vocab, seen, tok, target_size)
  }
  for n = 0; n < 1000; n = n + 1 {
    if n < 10 {
      push_tok(vocab, seen, "0\{n}", target_size)
    } else if n < 100 {
      push_tok(vocab, seen, "\{n}", target_size)
      push_tok(vocab, seen, "0\{n}", target_size)
    } else {
      push_tok(vocab, seen, "\{n}", target_size)
    }
  }
  for n = 1; n <= 99; n = n + 1 {
    push_tok(vocab, seen, "-\{n}", target_size)
  }
  for
    tok in [
      "0.", "1.", "3.14", "1e", "e-", "2024", "2025", "2026", "0000", "1000",
    ] {
    push_tok(vocab, seen, tok, target_size)
  }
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
    let pp = pascal_prefix(p)
    for s in stems {
      if vocab.length() >= subword_limit {
        break
      }
      let base = p + s
      push_tok(vocab, seen, base, subword_limit)
      push_tok(vocab, seen, " " + base, subword_limit)
      push_tok(vocab, seen, pp + pascal_prefix(s), subword_limit)
      if key_wraps < 2000 {
        push_tok(vocab, seen, "\"" + base + "\": ", subword_limit)
        key_wraps += 1
      }
    }
  }
  let utf8_cap = vocab.length() + target_size * 12 / 100
  let utf8_limit = if utf8_cap < target_size { utf8_cap } else { target_size }
  let accented = [
    "café", "naïve", "résumé", "über", "español", "français", "piñata", "éclair",
    "crème", "façade", "jalapeño", "Ångström",
  ]
  for tok in accented {
    push_tok(vocab, seen, tok, utf8_limit)
  }
  for cp = 0x1F600; cp <= 0x1F64F && vocab.length() < utf8_limit; cp = cp + 1 {
    let e = cp_str(cp)
    push_tok(vocab, seen, e, utf8_limit)
    push_tok(vocab, seen, e + "🚀", utf8_limit)
  }
  for cp = 0x1F680; cp <= 0x1F69F && vocab.length() < utf8_limit; cp = cp + 1 {
    let e = cp_str(cp)
    push_tok(vocab, seen, e, utf8_limit)
    push_tok(vocab, seen, " " + e, utf8_limit)
  }
  for cp = 0x3042; cp <= 0x3093 && vocab.length() < utf8_limit; cp = cp + 1 {
    let k = cp_str(cp)
    push_tok(vocab, seen, k, utf8_limit)
    push_tok(vocab, seen, k + cp_str(cp + 1), utf8_limit)
  }
  for cp = 0x30A2; cp <= 0x30F3 && vocab.length() < utf8_limit; cp = cp + 1 {
    let k = cp_str(cp)
    push_tok(vocab, seen, k, utf8_limit)
    push_tok(vocab, seen, k + cp_str(cp + 1), utf8_limit)
  }
  for cp = 0x4E00; cp <= 0x9FA5 && vocab.length() < utf8_limit; cp = cp + 3 {
    let c1 = cp_str(cp)
    let c2 = cp_str(cp + 1)
    push_tok(vocab, seen, c1, utf8_limit)
    push_tok(vocab, seen, " " + c1, utf8_limit)
    push_tok(vocab, seen, c1 + c2, utf8_limit)
  }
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
    push_tok(vocab, seen, tok, target_size)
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
fn summary_mean_us(summary : @mbench.Summary) -> Double {
  match @json.to_json(summary) {
    Object(map) =>
      match map.get("mean") {
        Some(Number(v, ..)) => v
        _ => 0.0
      }
    _ => 0.0
  }
}

///|
fn format_fixed2(val : Double) -> String {
  let scaled = (val * 100.0 + 0.5).to_int64()
  let whole = scaled / 100L
  let frac = (scaled % 100L).to_int()
  let frac_str = if frac < 10 { "0\{frac}" } else { "\{frac}" }
  "\{whole}.\{frac_str}"
}

///|
fn format_commas(n : Int64) -> String {
  let s = n.to_string()
  let len = s.length()
  if len <= 3 {
    return s
  }
  let buf = StringBuilder()
  let rem = len % 3
  for i = 0; i < len; i = i + 1 {
    if i > 0 && (i - rem) % 3 == 0 {
      buf.write_char(',')
    }
    match s[i].to_char() {
      Some(c) => buf.write_char(c)
      None => ()
    }
  }
  buf.to_string()
}

///|
fn measure_mask_cell(
  label : String,
  state : @gbnf.GrammarState,
  vocab : Array[String],
  sink : Ref[Int32],
) -> String {
  let summary = @mbench.single_bench(
    name=label,
    fn() {
      let mask = state.mask_vocab(vocab, eos_token_id=0)
      let mut cnt = 0
      if mask.length() > 0 && mask[0] {
        cnt += 1
      }
      if mask.length() > 1 && mask[mask.length() - 1] {
        cnt += 1
      }
      sink.val = sink.val ^ mask.length() ^ cnt
    },
    count=5U,
  )
  let mean_us = summary_mean_us(summary)
  let mean_ms = mean_us / 1000.0
  let tok_s = if mean_us > 0.0 {
    (vocab.length().to_double() * 1_000_000.0 / mean_us + 0.5).to_int64()
  } else {
    0L
  }
  "\{format_fixed2(mean_ms)} ms \\| \{format_commas(tok_s)} tok/s"
}

///|
/// Entry point for the reproducible 32k-128k moon-gbnf benchmark suite.
fn main {
  let sink : Ref[Int32] = { val: 0, }
  let arith_src = bench_arith_gbnf()
  let json_src = bench_json_gbnf()
  let clike_src = bench_clike_gbnf()
  let schema_src = bench_schema_json()

  let arith_cg = @gbnf.compile(arith_src).unwrap()
  let json_cg = @gbnf.compile(json_src).unwrap()
  let clike_cg = @gbnf.compile(clike_src).unwrap()
  let schema_cg = @gbnf.compile_json_schema(schema_src).unwrap()

  let c_arith_us = summary_mean_us(
    @mbench.single_bench(
      name="compile_arith",
      fn() {
        let cg = @gbnf.compile(arith_src).unwrap()
        sink.val = sink.val ^ cg.rules.length()
      },
      count=5U,
    ),
  )
  let c_json_us = summary_mean_us(
    @mbench.single_bench(
      name="compile_json",
      fn() {
        let cg = @gbnf.compile(json_src).unwrap()
        sink.val = sink.val ^ cg.rules.length()
      },
      count=5U,
    ),
  )
  let c_clike_us = summary_mean_us(
    @mbench.single_bench(
      name="compile_clike",
      fn() {
        let cg = @gbnf.compile(clike_src).unwrap()
        sink.val = sink.val ^ cg.rules.length()
      },
      count=5U,
    ),
  )
  let c_schema_us = summary_mean_us(
    @mbench.single_bench(
      name="compile_schema",
      fn() {
        let cg = @gbnf.compile_json_schema(schema_src).unwrap()
        sink.val = sink.val ^ cg.rules.length()
      },
      count=5U,
    ),
  )

  let json_payload = "{\"id\": 1024, \"name\": \"moon-gbnf\", \"tags\": [\"cfg\", \"llm\"], \"ok\": true}"
  let json_char_count = json_payload.length().to_double()
  let step_json_char_us = summary_mean_us(
      @mbench.single_bench(
        name="step_json_char",
        fn() {
          let st = @gbnf.GrammarState::new(json_cg)
          let mut ok = true
          for c in json_payload {
            ok = ok && st.accept_char(c)
          }
          sink.val = sink.val ^ (if ok && st.is_complete() { 1 } else { 0 })
        },
        count=5U,
      ),
    ) /
    json_char_count

  let schema_payload = "{\"id\":42,\"env\":\"PROD-007\",\"tags\":[{\"label\":\"core\",\"weight\":10}],\"score\":99}"
  // Assert Draft 2020-12 semantic validity of the benchmark schema & payload before timing!
  let schema_val = @gbnf.Draft202012Validator::new(schema_src).unwrap()
  if !schema_val.is_valid(schema_payload) {
    abort("benchmark schema_payload must be valid under Draft 2020-12")
  }
  if !schema_cg.matches(schema_payload) {
    abort("benchmark schema_payload must match Layer 1 GBNF")
  }
  let schema_char_count = schema_payload.length().to_double()
  let step_schema_char_us = summary_mean_us(
      @mbench.single_bench(
        name="step_schema_char",
        fn() {
          let st = @gbnf.GrammarState::new(schema_cg)
          let mut ok = true
          for c in schema_payload {
            ok = ok && st.accept_char(c)
          }
          sink.val = sink.val ^ (if ok && st.is_complete() { 1 } else { 0 })
        },
        count=5U,
      ),
    ) /
    schema_char_count

  let schema_toks = [
    "{\"id\":", "42,", "\"env\":\"", "PROD-", "007\",", "\"tags\":[{", "\"label\":\"",
    "core\",", "\"weight\":", "10}],", "\"score\":", "99}",
  ]
  let step_schema_tok_us = summary_mean_us(
      @mbench.single_bench(
        name="step_schema_tok",
        fn() {
          let st = @gbnf.GrammarState::new(schema_cg)
          let mut ok = true
          for tok in schema_toks {
            ok = ok && st.accept_str(tok)
          }
          sink.val = sink.val ^ (if ok && st.is_complete() { 1 } else { 0 })
        },
        count=5U,
      ),
    ) /
    schema_toks.length().to_double()

  println("### Compilation & Incremental Stepping")
  println("")
  println("| Operation | Workload | Mean Latency |")
  println("|---|---|---:|")
  println(
    "| `compile` | Arithmetic GBNF | \{format_fixed2(c_arith_us / 1000.0)} ms |",
  )
  println("| `compile` | JSON GBNF | \{format_fixed2(c_json_us / 1000.0)} ms |")
  println(
    "| `compile` | C-like GBNF | \{format_fixed2(c_clike_us / 1000.0)} ms |",
  )
  println(
    "| `compile_json_schema` | Nested Schema (`$ref` + `allOf` + `pattern` + bounds + `additionalProperties`) | \{format_fixed2(c_schema_us / 1000.0)} ms |",
  )
  println(
    "| `accept_char` (per char) | JSON GBNF (\{json_payload.length()} chars) | \{format_fixed2(step_json_char_us)} µs/step |",
  )
  println(
    "| `accept_char` (per char) | Nested JSON Schema (\{schema_payload.length()} chars) | \{format_fixed2(step_schema_char_us)} µs/step |",
  )
  println(
    "| `accept_str` (per token) | Nested JSON Schema (\{schema_toks.length()} tokens) | \{format_fixed2(step_schema_tok_us)} µs/step |",
  )
  println("")

  let v32 = gen_bpe_vocab(32768)
  let v64 = gen_bpe_vocab(65536)
  let v128 = gen_bpe_vocab(128000)

  let st_schema_init = @gbnf.GrammarState::new(schema_cg)
  let st_schema_mid = @gbnf.GrammarState::new(schema_cg)
  if !st_schema_mid.accept_str("{\"id\":42,\"env\":\"") {
    abort("failed to advance st_schema_mid prefix")
  }
  let st_json_init = @gbnf.GrammarState::new(json_cg)
  let st_json_mid = @gbnf.GrammarState::new(json_cg)
  if !st_json_mid.accept_str("{\"key\": ") {
    abort("failed to advance st_json_mid prefix")
  }
  let st_clike_mid = @gbnf.GrammarState::new(clike_cg)
  if !st_clike_mid.accept_str("int compute(int n) { ") {
    abort("failed to advance st_clike_mid prefix")
  }
  ignore(arith_cg)

  let rows : Array[(String, @gbnf.GrammarState)] = [
    ("Layer 1 JSON Schema (initial unstepped)", st_schema_init),
    ("Layer 1 JSON Schema (mid-value `pattern`)", st_schema_mid),
    ("Layer 1 JSON GBNF (initial unstepped)", st_json_init),
    ("Layer 1 JSON GBNF (mid-value `{\"key\": `)", st_json_mid),
    ("Layer 1 C-like GBNF (mid-body `{ `)", st_clike_mid),
  ]

  println("### Large-Vocabulary `mask_vocab` (32k / 64k / 128k)")
  println("")
  println(
    "| Grammar & Decoder State | 32,768 tokens (ms/step \\| tok/s) | 65,536 tokens (ms/step \\| tok/s) | 128,000 tokens (ms/step \\| tok/s) |",
  )
  println("|---|---:|---:|---:|")
  for row in rows {
    let (label, st) = row
    let c32 = measure_mask_cell("\{label} 32k", st, v32, sink)
    let c64 = measure_mask_cell("\{label} 64k", st, v64, sink)
    let c128 = measure_mask_cell("\{label} 128k", st, v128, sink)
    println("| \{label} | \{c32} | \{c64} | \{c128} |")
  }

  // Layer 2 stateful SchemaDecoder benchmarks (explicitly validated & measured alongside Layer 1)
  let l2_str_schema = "{\"type\":\"string\",\"not\":{\"const\":\"!\"}}"
  let l2_str_validator = @gbnf.Draft202012Validator::new(l2_str_schema).unwrap()
  let mut long_prefix = "\""
  for i = 0; i < 128; i = i + 1 {
    long_prefix = long_prefix + "a"
  }
  if !l2_str_validator.is_valid("\{long_prefix}\"") {
    abort(
      "Layer 2 mid-string benchmark instance failed Draft 2020-12 validation",
    )
  }
  let l2_str_dec = @gbnf.SchemaDecoder::new(l2_str_schema, force_layer2=true).unwrap()
  if !l2_str_dec.accept_str(long_prefix) {
    abort("failed to advance Layer 2 mid-string decoder prefix")
  }
  let l2_arr_schema = "{\"type\":\"array\",\"items\":{\"type\":\"integer\"},\"uniqueItems\":true,\"maxItems\":4}"
  let l2_arr_validator = @gbnf.Draft202012Validator::new(l2_arr_schema).unwrap()
  if !l2_arr_validator.is_valid("[1,2]") || l2_arr_validator.is_valid("[1,1]") {
    abort(
      "Layer 2 uniqueItems benchmark schema failed Draft 2020-12 validation",
    )
  }
  let l2_arr_dec = @gbnf.SchemaDecoder::new(l2_arr_schema).unwrap()
  if !l2_arr_dec.accept_str("[1,") {
    abort("failed to advance Layer 2 uniqueItems decoder prefix")
  }
  let measure_l2_cell = fn(
    label : String,
    dec : @gbnf.SchemaDecoder,
    vocab : Array[String],
  ) -> String {
    let summary = @mbench.single_bench(
      name=label,
      fn() {
        let mask = dec.mask_vocab(vocab, eos_token_id=0)
        let mut cnt = 0
        if mask.length() > 0 && mask[0] {
          cnt += 1
        }
        if mask.length() > 1 && mask[mask.length() - 1] {
          cnt += 1
        }
        sink.val = (sink.val + mask.length() + cnt) & 0x3FFFFFFF
      },
      count=3U,
    )
    let mean_us = summary_mean_us(summary)
    let mean_ms = mean_us / 1000.0
    let raw_tps = (vocab.length().to_double() * 1_000_000.0 / mean_us + 0.5).to_int64()
    let tok_s = if raw_tps < 1L { 1L } else { raw_tps }
    "\{format_fixed2(mean_ms)} ms \\| \{format_commas(tok_s)} tok/s"
  }
  let l2_rows : Array[(String, @gbnf.SchemaDecoder)] = [
    ("Layer 2 `SchemaDecoder` (mid-string 128B `not`)", l2_str_dec),
    ("Layer 2 `SchemaDecoder` (mid-array `uniqueItems` `[1,`)", l2_arr_dec),
  ]
  for row in l2_rows {
    let (label, dec) = row
    let c32 = measure_l2_cell("\{label} 32k", dec, v32)
    let c64 = measure_l2_cell("\{label} 64k", dec, v64)
    let c128 = measure_l2_cell("\{label} 128k", dec, v128)
    println("| \{label} | \{c32} | \{c64} | \{c128} |")
  }
  // Matched escaped-string vocabulary benchmark (verifies zero-clone escape fast path)
  let gen_escaped_vocab = fn(size : Int32) -> Array[String] {
    let out : Array[String] = Array(capacity=size)
    out.push("<eos>")
    for i = 1; i < size; i = i + 1 {
      out.push("\\u0071\{i}")
    }
    out
  }
  let esc32 = gen_escaped_vocab(32768)
  let esc64 = gen_escaped_vocab(65536)
  let esc128 = gen_escaped_vocab(128000)
  let ec32 = measure_l2_cell("Layer 2 escaped 32k", l2_str_dec, esc32)
  let ec64 = measure_l2_cell("Layer 2 escaped 64k", l2_str_dec, esc64)
  let ec128 = measure_l2_cell("Layer 2 escaped 128k", l2_str_dec, esc128)
  println(
    "| Layer 2 `SchemaDecoder` (mid-string 128B `not`, escaped `\\u0071` vocab) | \{ec32} | \{ec64} | \{ec128} |",
  )
  println("")
  println("<!-- checksum=\{sink.val} -->")
}
