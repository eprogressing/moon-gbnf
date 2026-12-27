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
/// Parsed command-line subcommand for the `moon-gbnf` CLI.
#derive(Eq, Debug)
pub(all) enum CliCommand {
  /// Run the interactive JSON Schema -> GBNF -> constrained decoding demo.
  Demo
  /// Parse, statically validate, and compile a GBNF grammar string.
  Validate(String)
  /// Validate a JSON instance against a JSON Schema Draft 2020-12 schema.
  ValidateJson(String, String, Bool)
  /// Compile a JSON Schema string into GBNF grammar text.
  Schema(String)
  /// Incrementally decode an input string against a GBNF grammar or JSON Schema.
  Decode(String, String, Bool, Bool, Bool)
  /// Compute allowed token IDs and character ranges for a prefix and JSON vocabulary.
  Mask(String, String, String, Int32?, Bool, Bool, Bool)
  /// Run reproducible 32k / 64k / 128k pure-MoonBit benchmarks.
  Bench
  /// Print CLI usage and subcommand documentation.
  Help
}

///|
/// Result of executing a CLI command without performing process I/O or exit.
#derive(Eq, Debug)
pub(all) struct CliResult {
  exit_code : Int32
  stdout : String
  stderr : String
}

///|
fn slice_tail(items : Array[String], start : Int32) -> Array[String] {
  let out : Array[String] = []
  let mut i = start
  while i < items.length() {
    out.push(items[i])
    i += 1
  }
  out
}

///|
/// Extract user CLI arguments across JS and native/WASM targets.
#cfg(target="js")
pub fn cli_args() -> Array[String] {
  slice_tail(@env.args(), 2)
}

///|
/// Extract user CLI arguments across JS and native/WASM targets.
#cfg(not(target="js"))
pub fn cli_args() -> Array[String] {
  slice_tail(@env.args(), 1)
}

///|
fn file_flag_error() -> String {
  "--file is not supported in zero-FFI cross-target CLI; pass inline text or use shell substitution, e.g. moon run cmd -- validate \"$(cat grammar.gbnf)\""
}

///|
fn parse_int32_decimal(s : String) -> Int32? {
  let trimmed = s.trim()
  if trimmed.is_empty() {
    return None
  }
  let mut idx = 0
  let mut neg = false
  if trimmed.has_prefix("-") {
    neg = true
    idx = 1
  } else if trimmed.has_prefix("+") {
    idx = 1
  }
  if idx >= trimmed.length() {
    return None
  }
  let mut acc : Int64 = 0L
  while idx < trimmed.length() {
    let unit = trimmed[idx].to_int()
    if unit < 48 || unit > 57 {
      return None
    }
    acc = acc * 10L + (unit - 48).to_int64()
    if !neg && acc > 2147483647L {
      return None
    }
    if neg && acc > 2147483648L {
      return None
    }
    idx += 1
  }
  let signed = if neg { -acc } else { acc }
  Some(signed.to_int())
}

///|
/// Parse command-line arguments into a `CliCommand` or user-facing usage error.
pub fn parse_cli_args(args : Array[String]) -> Result[CliCommand, String] {
  if args.length() == 0 {
    return Ok(Demo)
  }
  let sub = args[0]
  if sub == "demo" {
    if args.length() == 1 {
      return Ok(Demo)
    }
    if args.length() == 2 && (args[1] == "--help" || args[1] == "-h") {
      return Ok(Help)
    }
    return Err("demo accepts no positional arguments (got '\{args[1]}')")
  }
  if sub == "help" || sub == "--help" || sub == "-h" {
    return Ok(Help)
  }
  if sub == "bench" {
    if args.length() == 1 {
      return Ok(Bench)
    }
    if args.length() == 2 && (args[1] == "--help" || args[1] == "-h") {
      return Ok(Help)
    }
    return Err("bench accepts no positional arguments (got '\{args[1]}')")
  }
  if sub == "--file" || sub == "-f" {
    return Err(file_flag_error())
  }
  if sub == "validate" {
    let mut i = 1
    let mut gbnf : String? = None
    let mut after_sep = false
    while i < args.length() {
      let arg = args[i]
      if !after_sep && arg == "--" {
        after_sep = true
        i += 1
        continue
      }
      if !after_sep && (arg == "--help" || arg == "-h") {
        return Ok(Help)
      }
      if !after_sep && (arg == "--file" || arg == "-f") {
        return Err(file_flag_error())
      }
      if !after_sep && arg == "--gbnf" {
        if i + 1 >= args.length() {
          return Err("--gbnf requires a GBNF grammar string")
        }
        gbnf = Some(args[i + 1])
        i += 2
        continue
      }
      match gbnf {
        None => {
          gbnf = Some(arg)
          i += 1
        }
        Some(_) =>
          return Err(
            "unexpected extra argument for validate: '\{arg}'. Usage: moon run cmd -- validate <gbnf>",
          )
      }
    }
    match gbnf {
      Some(src) => return Ok(Validate(src))
      None =>
        return Err(
          "validate requires a GBNF grammar string.\nUsage: moon run cmd -- validate <gbnf>",
        )
    }
  }
  if sub == "validate-json" {
    let mut i = 1
    let mut schema_src : String? = None
    let mut instance_src : String? = None
    let mut format_assertion = false
    let mut after_sep = false
    while i < args.length() {
      let arg = args[i]
      if !after_sep &&
        (schema_src is None || instance_src is None) &&
        arg == "--" {
        after_sep = true
        i += 1
        continue
      }
      if !after_sep && schema_src is None && (arg == "--help" || arg == "-h") {
        return Ok(Help)
      }
      if !after_sep && schema_src is None && (arg == "--file" || arg == "-f") {
        return Err(file_flag_error())
      }
      if !after_sep && schema_src is None && arg == "--schema" {
        if i + 1 >= args.length() {
          return Err("--schema requires a JSON Schema string")
        }
        schema_src = Some(args[i + 1])
        i += 2
        continue
      }
      if (!after_sep || instance_src is Some(_)) && arg == "--format-assertion" {
        format_assertion = true
        i += 1
        continue
      }
      match schema_src {
        None => {
          schema_src = Some(arg)
          i += 1
        }
        Some(_) =>
          match instance_src {
            None => {
              instance_src = Some(arg)
              i += 1
            }
            Some(_) =>
              return Err(
                "unexpected extra argument for validate-json: '\{arg}'. Usage: moon run cmd -- validate-json <schema> <instance> [--format-assertion]",
              )
          }
      }
    }
    match (schema_src, instance_src) {
      (Some(schema), Some(instance)) =>
        return Ok(ValidateJson(schema, instance, format_assertion))
      _ =>
        return Err(
          "validate-json requires <schema> and <instance>.\nUsage: moon run cmd -- validate-json <schema> <instance> [--format-assertion]",
        )
    }
  }
  if sub == "schema" {
    let mut i = 1
    let mut schema_src : String? = None
    let mut after_sep = false
    while i < args.length() {
      let arg = args[i]
      if !after_sep && arg == "--" {
        after_sep = true
        i += 1
        continue
      }
      if !after_sep && (arg == "--help" || arg == "-h") {
        return Ok(Help)
      }
      if !after_sep && (arg == "--file" || arg == "-f") {
        return Err(file_flag_error())
      }
      if !after_sep && arg == "--schema" {
        if i + 1 >= args.length() {
          return Err("--schema requires a JSON Schema string")
        }
        schema_src = Some(args[i + 1])
        i += 2
        continue
      }
      match schema_src {
        None => {
          schema_src = Some(arg)
          i += 1
        }
        Some(_) =>
          return Err(
            "unexpected extra argument for schema: '\{arg}'. Usage: moon run cmd -- schema <json_schema>",
          )
      }
    }
    match schema_src {
      Some(src) => return Ok(Schema(src))
      None =>
        return Err(
          "schema requires a JSON Schema string.\nUsage: moon run cmd -- schema <json_schema>",
        )
    }
  }
  if sub == "decode" {
    let mut i = 1
    let mut is_schema = false
    let mut mode_set = false
    let mut force_layer2 = false
    let mut format_assertion = false
    let mut source : String? = None
    let mut text : String? = None
    let mut after_sep = false
    while i < args.length() {
      let arg = args[i]
      if !after_sep &&
        (source is None || (mode_set && text is None)) &&
        arg == "--" {
        after_sep = true
        i += 1
        continue
      }
      if !after_sep && source is None && (arg == "--help" || arg == "-h") {
        return Ok(Help)
      }
      if !after_sep && source is None && (arg == "--file" || arg == "-f") {
        return Err(file_flag_error())
      }
      if !after_sep && source is None && (arg == "--gbnf" || arg == "--schema") {
        if i + 1 >= args.length() {
          return Err("\{arg} requires a grammar/schema argument")
        }
        is_schema = arg == "--schema"
        mode_set = true
        source = Some(args[i + 1])
        i += 2
        continue
      }
      if (
          (!after_sep && (source is None || (mode_set && text is None))) ||
          text is Some(_)
        ) &&
        arg == "--layer2" {
        force_layer2 = true
        i += 1
        continue
      }
      if (
          (!after_sep && (source is None || (mode_set && text is None))) ||
          text is Some(_)
        ) &&
        arg == "--format-assertion" {
        format_assertion = true
        i += 1
        continue
      }
      match source {
        None => {
          source = Some(arg)
          i += 1
        }
        Some(_) =>
          match text {
            None => {
              text = Some(arg)
              i += 1
            }
            Some(_) =>
              return Err(
                "unexpected extra argument for decode: '\{arg}'. Usage: moon run cmd -- decode [--gbnf <gbnf> | --schema <json>] <text> [--layer2] [--format-assertion]",
              )
          }
      }
    }
    match (source, text) {
      (Some(src), Some(txt)) => {
        if !is_schema && (force_layer2 || format_assertion) {
          return Err(
            "--layer2 and --format-assertion require --schema in decode",
          )
        }
        return Ok(Decode(src, txt, is_schema, force_layer2, format_assertion))
      }
      _ =>
        return Err(
          "decode requires <grammar> and <text>.\nUsage: moon run cmd -- decode [--gbnf <gbnf> | --schema <json>] <text> [--layer2] [--format-assertion]",
        )
    }
  }
  if sub == "mask" {
    let mut i = 1
    let mut is_schema = false
    let mut mode_set = false
    let mut force_layer2 = false
    let mut format_assertion = false
    let mut source : String? = None
    let mut prefix : String? = None
    let mut vocab_json : String? = None
    let mut eos_override : Int32? = None
    let mut after_sep = false
    while i < args.length() {
      let arg = args[i]
      if !after_sep &&
        (source is None || (mode_set && prefix is None)) &&
        arg == "--" {
        after_sep = true
        i += 1
        continue
      }
      if !after_sep && source is None && (arg == "--help" || arg == "-h") {
        return Ok(Help)
      }
      if !after_sep && source is None && (arg == "--file" || arg == "-f") {
        return Err(file_flag_error())
      }
      if !after_sep && source is None && (arg == "--gbnf" || arg == "--schema") {
        if i + 1 >= args.length() {
          return Err("\{arg} requires a grammar/schema argument")
        }
        is_schema = arg == "--schema"
        mode_set = true
        source = Some(args[i + 1])
        i += 2
        continue
      }
      if (
          (!after_sep && (source is None || (mode_set && prefix is None))) ||
          vocab_json is Some(_)
        ) &&
        arg == "--layer2" {
        force_layer2 = true
        i += 1
        continue
      }
      if (
          (!after_sep && (source is None || (mode_set && prefix is None))) ||
          vocab_json is Some(_)
        ) &&
        arg == "--format-assertion" {
        format_assertion = true
        i += 1
        continue
      }
      if ((!after_sep && source is None) || vocab_json is Some(_)) &&
        arg == "--eos" {
        if i + 1 >= args.length() {
          return Err("--eos requires an integer token ID")
        }
        match parse_int32_decimal(args[i + 1]) {
          Some(id) => eos_override = Some(id)
          None => return Err("invalid --eos token ID: '\{args[i + 1]}'")
        }
        i += 2
        continue
      }
      match source {
        None => {
          source = Some(arg)
          i += 1
        }
        Some(_) =>
          match prefix {
            None => {
              prefix = Some(arg)
              i += 1
            }
            Some(_) =>
              match vocab_json {
                None => {
                  vocab_json = Some(arg)
                  i += 1
                }
                Some(_) =>
                  return Err(
                    "unexpected extra argument for mask: '\{arg}'. Usage: moon run cmd -- mask [--gbnf <gbnf> | --schema <json>] <prefix> <vocab_json> [--eos <id>] [--layer2] [--format-assertion]",
                  )
              }
          }
      }
    }
    match (source, prefix, vocab_json) {
      (Some(src), Some(pfx), Some(vj)) => {
        if !is_schema && (force_layer2 || format_assertion) {
          return Err("--layer2 and --format-assertion require --schema in mask")
        }
        return Ok(
          Mask(
            src, pfx, vj, eos_override, is_schema, force_layer2, format_assertion,
          ),
        )
      }
      _ =>
        return Err(
          "mask requires <grammar>, <prefix>, and <vocab_json>.\nUsage: moon run cmd -- mask [--gbnf <gbnf> | --schema <json>] <prefix> <vocab_json> [--eos <id>] [--layer2] [--format-assertion]",
        )
    }
  }
  Err("Unknown subcommand '\{sub}'. Run 'moon run cmd -- --help' for usage.")
}

///|
fn format_ids(ids : Array[Int32]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < ids.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(", ")
    }
    buf.write_string("\{ids[i]}")
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn format_cp_escape(cp : Int32) -> String {
  if cp == 10 {
    "\\n"
  } else if cp == 13 {
    "\\r"
  } else if cp == 9 {
    "\\t"
  } else if cp >= 32 && cp <= 126 {
    match cp.to_char() {
      Some(c) => "'\{c}'"
      None => "U+\{cp}"
    }
  } else {
    "U+\{cp}"
  }
}

///|
fn format_ranges_preview(ranges : Array[@gbnf.CharRange]) -> String {
  if ranges.length() == 0 {
    return "[]"
  }
  let buf = StringBuilder()
  buf.write_char('[')
  let limit = if ranges.length() > 8 { 8 } else { ranges.length() }
  for i = 0; i < limit; i = i + 1 {
    if i > 0 {
      buf.write_string(", ")
    }
    let r = ranges[i]
    if r.start == r.end {
      buf.write_string(format_cp_escape(r.start))
    } else {
      buf.write_string(
        "\{format_cp_escape(r.start)}..\{format_cp_escape(r.end)}",
      )
    }
  }
  if ranges.length() > limit {
    buf.write_string(", ... (+\{ranges.length() - limit} more)")
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn validation_code_name(code : @gbnf.ValidationCode) -> String {
  match code {
    EmptyGrammar => "EmptyGrammar"
    MissingRoot => "MissingRoot"
    DuplicateRule => "DuplicateRule"
    UndefinedRule => "UndefinedRule"
    EmptyCharClass => "EmptyCharClass"
    InvalidCharRange => "InvalidCharRange"
    UnreachableRule => "UnreachableRule"
    LeftRecursion => "LeftRecursion"
    EmptyCycle => "EmptyCycle"
  }
}

///|
fn format_validation_errors(
  grammar : @gbnf.Grammar,
  issues : Array[@gbnf.ValidationIssue],
) -> String {
  let buf = StringBuilder()
  let mut shown = 0
  for issue in issues {
    if issue.severity == Error {
      if shown > 0 {
        buf.write_char('\n')
      }
      let code_name = validation_code_name(issue.code)
      let loc = match grammar.issue_span(issue) {
        Some(sp) => "line \{sp.line}, col \{sp.col}"
        None => "grammar"
      }
      buf.write_string(
        "ValidationError [\{code_name}] (\{loc}, rule '\{issue.rule_name}'): \{issue.message}",
      )
      shown += 1
    }
  }
  buf.to_string()
}

///|
fn decoder_mode_line(mode : @gbnf.DecoderMode) -> String {
  match mode {
    PureGbnf => "MODE: Layer 1 (Pure GBNF)"
    StatefulLayer2 => "MODE: Layer 2 (Stateful Draft 2020-12)"
  }
}

///|
fn compile_source(
  source : String,
  is_schema : Bool,
) -> Result[@gbnf.CompiledGrammar, String] {
  if is_schema {
    match @gbnf.compile_json_schema(source) {
      Ok(cg) => Ok(cg)
      Err(e) => Err("SchemaError: \{e}")
    }
  } else {
    match @gbnf.parse(source) {
      Err(pe) =>
        Err(
          "ParseError (line \{pe.span.line}, col \{pe.span.col}): \{pe.message}",
        )
      Ok(grammar) => {
        let report = grammar.validate()
        if !report.is_valid() {
          return Err(format_validation_errors(grammar, report.errors()))
        }
        match grammar.compile() {
          Ok(cg) => Ok(cg)
          Err(@gbnf.CompileError::ParseFailed(pe)) =>
            Err(
              "ParseError (line \{pe.span.line}, col \{pe.span.col}): \{pe.message}",
            )
          Err(@gbnf.CompileError::ValidationFailed(issues)) =>
            Err(format_validation_errors(grammar, issues))
        }
      }
    }
  }
}

///|
fn parse_string_array(items : Array[Json]) -> Result[Array[String], String] {
  let tokens : Array[String] = []
  for item in items {
    match item {
      String(s) => tokens.push(s)
      _ => return Err("vocab_json array elements must all be strings")
    }
  }
  Ok(tokens)
}

///|
fn detect_eos_token_id(tokens : Array[String]) -> Int32 {
  for i = 0; i < tokens.length(); i = i + 1 {
    let t = tokens[i]
    if t == "<eos>" ||
      t == "</s>" ||
      t == "<|endoftext|>" ||
      t == "<|eot_id|>" ||
      t == "[EOS]" {
      return i
    }
  }
  -1
}

///|

///|
fn parse_exact_eos_int32(n : Double, repr : String?) -> Int32? {
  match repr {
    Some(r) => {
      let chars = r.to_array()
      if chars.length() == 0 {
        return None
      }
      let mut i = 0
      let mut neg = false
      if chars[0] == '-' {
        neg = true
        i = 1
        if i >= chars.length() {
          return None
        }
      }
      let mut acc : Int64 = 0L
      while i < chars.length() {
        let c = chars[i]
        if c < '0' || c > '9' {
          return None
        }
        acc = acc * 10L + (c.to_int() - 48).to_int64()
        if acc > 2147483648L {
          return None
        }
        i += 1
      }
      let signed = if neg { -acc } else { acc }
      if signed < -2147483648L || signed > 2147483647L {
        None
      } else {
        Some(signed.to_int())
      }
    }
    None =>
      if n.is_nan() ||
        n.is_inf() ||
        n.floor() != n ||
        n < -2147483648.0 ||
        n > 2147483647.0 {
        None
      } else {
        Some(n.to_int())
      }
  }
}

///|
fn parse_vocab_json(
  vocab_json : String,
) -> Result[(Array[String], Int32), String] {
  let trimmed = vocab_json.trim()
  if trimmed.is_empty() {
    return Err("vocab_json must not be empty")
  }
  let parsed = @json.parse(trimmed, preserve_number_repr=true) catch {
    e => return Err("Invalid vocab_json: \{e}")
  }
  match parsed {
    Array(items) =>
      match parse_string_array(items) {
        Ok(tokens) => Ok((tokens, detect_eos_token_id(tokens)))
        Err(msg) => Err(msg)
      }
    Object(obj) => {
      let tokens = match obj.get("tokens") {
        Some(Array(items)) =>
          match parse_string_array(items) {
            Ok(ts) => ts
            Err(msg) => return Err(msg)
          }
        Some(_) => return Err("vocab_json 'tokens' field must be an array")
        None => return Err("vocab_json object must include a 'tokens' array")
      }
      let eos_id : Int32 = match obj.get("eos_token_id") {
        None => detect_eos_token_id(tokens)
        Some(Null) => -1
        Some(Number(n, repr=r)) =>
          match parse_exact_eos_int32(n, r) {
            Some(v) =>
              if v < -1 || v >= tokens.length() {
                return Err(
                  "vocab_json 'eos_token_id' (\{v}) out of range: expected -1 or 0..(\{tokens.length() - 1})",
                )
              } else {
                v
              }
            None =>
              return Err(
                "vocab_json 'eos_token_id' field must be an exact Int32 integer",
              )
          }
        Some(_) =>
          return Err("vocab_json 'eos_token_id' field must be an integer")
      }
      Ok((tokens, eos_id))
    }
    _ =>
      Err(
        "vocab_json must be a JSON array of strings or {\"tokens\": [...], \"eos_token_id\": <int>}",
      )
  }
}

///|
fn run_demo_output() -> String {
  let buf = StringBuilder()
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "tool": { "enum": ["weather", "search"] },
    #|    "city": { "type": "string", "minLength": 2, "maxLength": 20 },
    #|    "date": { "type": "string", "format": "date" }
    #|  },
    #|  "required": ["tool", "city", "date"]
    #|}
  buf.write_string(
    "=== moon-gbnf Demo: JSON Schema -> GBNF -> Constrained Decoding ===\n",
  )
  let gbnf_text = match @gbnf.json_schema_to_gbnf(schema) {
    Ok(text) => text
    Err(e) => {
      buf.write_string("Schema compilation error: \{e}\n")
      return buf.to_string()
    }
  }
  buf.write_string("\n[1] Generated GBNF Grammar:\n")
  buf.write_string(gbnf_text)
  buf.write_char('\n')

  let cg = match @gbnf.compile(gbnf_text) {
    Ok(c) => c
    Err(e) => {
      buf.write_string("GBNF compile error: \{e}\n")
      return buf.to_string()
    }
  }
  let samples = [
    "{\"tool\": \"weather\", \"city\": \"Shenzhen\", \"date\": \"2026-12-05\"}",
    "{\"tool\": \"delete\", \"city\": \"Shenzhen\", \"date\": \"2026-12-05\"}", "{\"tool\": \"search\", \"city\": \"X\", \"date\": \"2026-12-05\"}",
    "{\"tool\": \"weather\", \"city\": \"Beijing\", \"date\": \"2026-13-99\"}",
  ]
  buf.write_string("\n[2] Structured Output Validation:\n")
  for s in samples {
    let ok = cg.matches(s)
    let tag = if ok { "ACCEPT" } else { "REJECT" }
    buf.write_string("  [\{tag}] \{s}\n")
  }

  buf.write_string("\n[3] Token-Level Vocab Masking Demo:\n")
  let vocab = [
    "<eos>", "{\"tool\": \"", "weather", "invalid_tool", "\", \"city\": \"Shenzhen\", \"date\": \"2026-12-05\"}",
  ]
  let st = @gbnf.GrammarState::new(cg)
  buf.write_string(
    "  Step 0 allowed token IDs: \{format_ids(st.allowed_token_ids(vocab, eos_token_id=0))}\n",
  )
  let _ = st.accept_str(vocab[1])
  buf.write_string(
    "  Step 1 allowed token IDs: \{format_ids(st.allowed_token_ids(vocab, eos_token_id=0))}\n",
  )
  let _ = st.accept_str(vocab[2])
  buf.write_string(
    "  Step 2 allowed token IDs: \{format_ids(st.allowed_token_ids(vocab, eos_token_id=0))}\n",
  )
  let _ = st.accept_str(vocab[4])
  buf.write_string(
    "  Step 3 complete=\{st.is_complete()}, allowed token IDs: \{format_ids(st.allowed_token_ids(vocab, eos_token_id=0))}",
  )
  buf.to_string()
}

///|
fn run_help_output() -> String {
  let msg =
    #|moon-gbnf CLI — Pure MoonBit GBNF Compiler, JSON Schema Compiler & Constrained Decoder
    #|
    #|Usage:
    #|  moon run cmd
    #|  moon run cmd -- <subcommand> [options] [args...]
    #|
    #|Subcommands:
    #|  demo                                      Run the interactive structured-output & masking demo (default)
    #|  validate [--gbnf] <gbnf>                  Parse, statically validate, and compile inline GBNF grammar text
    #|  validate-json <schema> <instance> [--format-assertion]
    #|                                            Validate a JSON instance against a JSON Schema Draft 2020-12 schema
    #|  schema [--schema] <json_schema>           Compile a JSON Schema string into raw GBNF rules
    #|  decode [--gbnf | --schema] <src> <text> [--layer2] [--format-assertion]
    #|                                            Incrementally decode <text> and verify completion
    #|  mask [--gbnf | --schema] <src> <prefix> <vocab_json> [--eos <id>] [--layer2] [--format-assertion]
    #|                                            Compute allowed token IDs and char ranges after <prefix>
    #|  bench                                     Run 32k / 64k / 128k pure-MoonBit benchmark suite
    #|  help | --help | -h                        Show this help message
    #|
    #|Schema Decoder Options (for --schema):
    #|  --layer2                                  Force Layer 2 (Stateful Draft 2020-12) decoder mode
    #|  --format-assertion                        Enforce Draft 2020-12 format assertions (e.g. leap-year dates)
    #|
    #|Notes:
    #|  Because moon-gbnf uses zero FFI across wasm-gc, native, and js targets, pass inline
    #|  grammar/schema strings or use shell substitution:
    #|    moon run cmd -- validate "$(cat grammar.gbnf)"
    #|    moon run cmd -- validate-json "$(cat schema.json)" "$(cat instance.json)"
    #|    moon run cmd -- schema "$(cat schema.json)"
  msg
}

///|
fn cli_push_tok(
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
fn cli_cp_str(cp : Int32) -> String {
  match cp.to_char() {
    Some(c) => c.to_string()
    None => ""
  }
}

///|
fn cli_gen_bpe_vocab(target_size : Int32) -> Array[String] {
  let vocab : Array[String] = Array(capacity=target_size)
  let seen : Map[String, Bool] = Map([])
  for tok in ["<eos>", "<bos>", "<pad>", "<unk>", "\n", "\r", "\t"] {
    cli_push_tok(vocab, seen, tok, target_size)
  }
  for cp = 0x20; cp <= 0x7E; cp = cp + 1 {
    cli_push_tok(vocab, seen, cli_cp_str(cp), target_size)
  }
  let structural = [
    "{\"", "\": \"", "\", \"", "\":", "\"},", "}],", "}]", "\"]", "[{", "\": ", "},",
    "],", "true,", "false,", "null,", "\\n", "\\t", "\\\"", "\\\\", "==", "!=", "<=",
    ">=", "->", ");", ") {", " = ", ";\n",
  ]
  for tok in structural {
    cli_push_tok(vocab, seen, tok, target_size)
  }
  for n = 0; n < 500 && vocab.length() < target_size; n = n + 1 {
    cli_push_tok(vocab, seen, "\{n}", target_size)
    cli_push_tok(vocab, seen, "0\{n}", target_size)
  }
  let prefixes = [
    "get_", "set_", "is_", "has_", "json", "schema", "user", "item", "data", "meta",
    "cfg", "ctx", "buf", "arr", "str", "num", "val", "key", "tag", "api",
  ]
  let stems = [
    "id", "name", "type", "list", "map", "count", "state", "value", "token", "mode",
    "code", "info", "size", "len", "max", "min",
  ]
  for p in prefixes {
    if vocab.length() >= target_size {
      break
    }
    for s in stems {
      if vocab.length() >= target_size {
        break
      }
      let base = p + s
      cli_push_tok(vocab, seen, base, target_size)
      cli_push_tok(vocab, seen, " " + base, target_size)
      cli_push_tok(vocab, seen, "\"" + base + "\": ", target_size)
    }
  }
  for cp = 0x4E00; cp <= 0x9FA5 && vocab.length() < target_size; cp = cp + 13 {
    cli_push_tok(vocab, seen, cli_cp_str(cp), target_size)
  }
  let onsets = [
    "", "b", "c", "d", "f", "g", "h", "k", "l", "m", "n", "p", "r", "s", "t", "v",
    "w", "ch", "st", "tr",
  ]
  let nuclei = ["a", "e", "i", "o", "u", "ai", "ea", "oo", "ou"]
  let codas = ["", "d", "k", "l", "m", "n", "r", "s", "t", "x", "nd", "st"]
  let lead_styles = ["", " ", "_", "-", "\""]
  let mut seed : UInt32 = 0x9E3779B9U
  let mut iter = 0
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
    let style = lead_styles[iter % lead_styles.length()]
    let tok = if iter > 20000 {
      "\{style}\{o1}\{n1}\{c1}\{o2}\{n2}_\{iter}"
    } else {
      "\{style}\{o1}\{n1}\{c1}\{o2}\{n2}"
    }
    cli_push_tok(vocab, seen, tok, target_size)
    iter += 1
  }
  vocab
}

///|
fn bench_summary_mean_us(summary : @mbench.Summary) -> Double {
  match @json.to_json(summary) {
    Object(map) =>
      match map.get("mean") {
        Some(Number(v, ..)) =>
          if v.is_nan() || v.is_inf() || v < 1.0 {
            1.0
          } else {
            v
          }
        _ => 1.0
      }
    _ => 1.0
  }
}

///|
fn format_pos_fixed2(val : Double) -> String {
  let safe = if val.is_nan() || val.is_inf() || val < 0.01 { 0.01 } else { val }
  let scaled = (safe * 100.0 + 0.5).to_int64()
  let clamped = if scaled < 1L { 1L } else { scaled }
  let whole = clamped / 100L
  let frac = (clamped % 100L).to_int()
  let frac_str = if frac < 10 { "0\{frac}" } else { "\{frac}" }
  "\{whole}.\{frac_str}"
}

///|
fn cli_format_commas(n : Int64) -> String {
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
fn measure_cli_mask_cell(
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
      sink.val = (sink.val + mask.length() + cnt) & 0x3FFFFFFF
    },
    count=2U,
  )
  let mean_us = bench_summary_mean_us(summary)
  let mean_ms = mean_us / 1000.0
  let raw_tps = (vocab.length().to_double() * 1_000_000.0 / mean_us + 0.5).to_int64()
  let tok_s = if raw_tps < 1L { 1L } else { raw_tps }
  "\{format_pos_fixed2(mean_ms)} ms | \{cli_format_commas(tok_s)} tok/s"
}

///|
fn run_bench_output() -> String {
  let sink : Ref[Int32] = { val: 0, }
  let json_src =
    #|root ::= object
    #|object ::= "{" ws (pair ("," ws pair)*)? "}" ws
    #|pair ::= string ":" ws value
    #|array ::= "[" ws (value ("," ws value)*)? "]" ws
    #|value ::= object | array | string | number | "true" ws | "false" ws | "null" ws
    #|string ::= "\"" ([^"\\] | "\\" ["\\/bfnrt])* "\"" ws
    #|number ::= "-"? ("0" | [1-9] [0-9]*) ("." [0-9]+)? ([eE] [+\-]? [0-9]+)? ws
    #|ws ::= [ \t\n\r]*
  let schema_src =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "id": { "type": "integer", "minimum": 1, "maximum": 9999 },
    #|    "env": { "type": "string", "pattern": "^(PROD|STG|DEV)-[0-9]{3}$" },
    #|    "score": { "type": "integer", "minimum": 0, "maximum": 100 }
    #|  },
    #|  "required": ["id", "env", "score"],
    #|  "additionalProperties": false
    #|}
  let json_cg = @gbnf.compile(json_src).unwrap()
  let schema_cg = @gbnf.compile_json_schema(schema_src).unwrap()

  let c_json_us = bench_summary_mean_us(
    @mbench.single_bench(
      name="cli_compile_json",
      fn() {
        let cg = @gbnf.compile(json_src).unwrap()
        sink.val = (sink.val + cg.rules.length()) & 0x3FFFFFFF
      },
      count=2U,
    ),
  )
  let c_schema_us = bench_summary_mean_us(
    @mbench.single_bench(
      name="cli_compile_schema",
      fn() {
        let cg = @gbnf.compile_json_schema(schema_src).unwrap()
        sink.val = (sink.val + cg.rules.length()) & 0x3FFFFFFF
      },
      count=2U,
    ),
  )

  let json_payload = "{\"id\":42,\"env\":\"PROD-007\",\"score\":99}"
  let step_char_us = bench_summary_mean_us(
      @mbench.single_bench(
        name="cli_accept_char",
        fn() {
          let st = @gbnf.GrammarState::new(schema_cg)
          let mut ok = true
          for c in json_payload {
            ok = ok && st.accept_char(c)
          }
          sink.val = (sink.val + (if ok && st.is_complete() { 1 } else { 0 })) &
            0x3FFFFFFF
        },
        count=2U,
      ),
    ) /
    json_payload.length().to_double()

  let step_toks = [
    "{\"id\":", "42,", "\"env\":\"", "PROD-", "007\",", "\"score\":", "99}",
  ]
  let step_str_us = bench_summary_mean_us(
      @mbench.single_bench(
        name="cli_accept_str",
        fn() {
          let st = @gbnf.GrammarState::new(schema_cg)
          let mut ok = true
          for tok in step_toks {
            ok = ok && st.accept_str(tok)
          }
          sink.val = (sink.val + (if ok && st.is_complete() { 1 } else { 0 })) &
            0x3FFFFFFF
        },
        count=2U,
      ),
    ) /
    step_toks.length().to_double()

  let v32 = cli_gen_bpe_vocab(32768)
  let v64 = cli_gen_bpe_vocab(65536)
  let v128 = cli_gen_bpe_vocab(128000)

  let st_schema_init = @gbnf.GrammarState::new(schema_cg)
  let st_json_mid = @gbnf.GrammarState::new(json_cg)
  ignore(st_json_mid.accept_str("{\"key\": "))

  let buf = StringBuilder()
  buf.write_string("=== moon-gbnf Benchmark (32k / 64k / 128k) ===\n")
  buf.write_string("Compile & Incremental Stepping:\n")
  buf.write_string(
    "  compile (JSON GBNF):         \{format_pos_fixed2(c_json_us)} µs\n",
  )
  buf.write_string(
    "  compile_json_schema:         \{format_pos_fixed2(c_schema_us)} µs\n",
  )
  buf.write_string(
    "  accept_char (per char):      \{format_pos_fixed2(step_char_us)} µs/step\n",
  )
  buf.write_string(
    "  accept_str (per token):      \{format_pos_fixed2(step_str_us)} µs/step\n",
  )
  buf.write_string("\nLarge-Vocabulary mask_vocab Throughput:\n")
  buf.write_string(
    "  32,768 (32k)   | schema `{`: \{measure_cli_mask_cell("32k_schema", st_schema_init, v32, sink)} | json `{\"key\": `: \{measure_cli_mask_cell("32k_json", st_json_mid, v32, sink)}\n",
  )
  buf.write_string(
    "  65,536 (64k)   | schema `{`: \{measure_cli_mask_cell("64k_schema", st_schema_init, v64, sink)} | json `{\"key\": `: \{measure_cli_mask_cell("64k_json", st_json_mid, v64, sink)}\n",
  )
  buf.write_string(
    "  128,000 (128k) | schema `{`: \{measure_cli_mask_cell("128k_schema", st_schema_init, v128, sink)} | json `{\"key\": `: \{measure_cli_mask_cell("128k_json", st_json_mid, v128, sink)}\n",
  )
  buf.write_string("checksum=\{sink.val}")
  buf.to_string()
}

///|
/// Execute a parsed `CliCommand` and return a structured `CliResult`.
pub fn execute_cli(cmd : CliCommand) -> CliResult {
  match cmd {
    Demo => { exit_code: 0, stdout: run_demo_output(), stderr: "", }
    Help => { exit_code: 0, stdout: run_help_output(), stderr: "", }
    Validate(gbnf_text) =>
      match @gbnf.parse(gbnf_text) {
        Err(pe) =>
          {
            exit_code: 1,
            stdout: "",
            stderr: "ParseError (line \{pe.span.line}, col \{pe.span.col}): \{pe.message}",
          }
        Ok(grammar) => {
          let report = grammar.validate()
          if !report.is_valid() {
            return {
              exit_code: 1,
              stdout: "",
              stderr: format_validation_errors(grammar, report.errors()),
            }
          }
          match grammar.compile() {
            Ok(cg) =>
              {
                exit_code: 0,
                stdout: "VALID: grammar compiled successfully (\{cg.rules.length()} rules)",
                stderr: "",
              }
            Err(@gbnf.CompileError::ParseFailed(pe)) =>
              {
                exit_code: 1,
                stdout: "",
                stderr: "ParseError (line \{pe.span.line}, col \{pe.span.col}): \{pe.message}",
              }
            Err(@gbnf.CompileError::ValidationFailed(issues)) =>
              {
                exit_code: 1,
                stdout: "",
                stderr: format_validation_errors(grammar, issues),
              }
          }
        }
      }
    ValidateJson(schema_text, instance_text, format_assertion) =>
      match
        @gbnf.validate_draft2020_12(
          schema_text,
          instance_text,
          format_assertion~,
        ) {
        Err(e) =>
          { exit_code: 1, stdout: "", stderr: "Draft202012Error: \{e}", }
        Ok(res) =>
          if res.valid {
            {
              exit_code: 0,
              stdout: "VALID (Draft 2020-12, format_assertion=\{format_assertion})",
              stderr: "",
            }
          } else {
            let buf = StringBuilder()
            buf.write_string(
              "INVALID (Draft 2020-12, format_assertion=\{format_assertion}): \{res.errors.length()} error(s)",
            )
            for detail in res.errors {
              buf.write_string(
                "\n  - [\{detail.keyword}] instance_path=\"\{detail.instance_path}\" schema_path=\"\{detail.schema_path}\": \{detail.message}",
              )
            }
            { exit_code: 1, stdout: "", stderr: buf.to_string(), }
          }
      }
    Schema(schema_text) =>
      match @gbnf.json_schema_to_gbnf(schema_text) {
        Ok(gbnf_text) => { exit_code: 0, stdout: gbnf_text, stderr: "", }
        Err(e) => { exit_code: 1, stdout: "", stderr: "SchemaError: \{e}", }
      }
    Decode(source, text, is_schema, force_layer2, format_assertion) =>
      if is_schema {
        match
          @gbnf.SchemaDecoder::new(source, format_assertion~, force_layer2~) {
          Err(e) => { exit_code: 1, stdout: "", stderr: "SchemaError: \{e}", }
          Ok(dec) => {
            let mode_line = decoder_mode_line(dec.mode())
            let mut steps = 0
            let mut accepted = true
            for c in text {
              if dec.accept_char(c) {
                steps += 1
              } else {
                accepted = false
                break
              }
            }
            if accepted && dec.is_complete() {
              {
                exit_code: 0,
                stdout: "\{mode_line}\nACCEPT: matched input (complete=true, steps=\{steps})",
                stderr: "",
              }
            } else if accepted {
              let preview = format_ranges_preview(dec.allowed_ranges())
              match dec.validate_current() {
                Some(Err(e)) =>
                  {
                    exit_code: 1,
                    stdout: mode_line,
                    stderr: "REJECT: Draft202012Error: \{e}",
                  }
                Some(Ok(res)) if !res.valid && res.errors.length() > 0 =>
                  {
                    exit_code: 1,
                    stdout: mode_line,
                    stderr: "REJECT (incomplete): matched prefix of \{steps} char(s) (\{res.errors[0].keyword}: \{res.errors[0].message}), expected next \{preview}",
                  }
                _ =>
                  {
                    exit_code: 1,
                    stdout: mode_line,
                    stderr: "REJECT (incomplete): matched prefix of \{steps} char(s), expected next \{preview}",
                  }
              }
            } else {
              let preview = format_ranges_preview(dec.allowed_ranges())
              let reason = match dec.last_error() {
                Some(msg) => " (\{msg})"
                None => ""
              }
              {
                exit_code: 1,
                stdout: mode_line,
                stderr: "REJECT: rejected at char index \{steps}\{reason}, expected next \{preview}",
              }
            }
          }
        }
      } else {
        match compile_source(source, false) {
          Err(err_msg) => { exit_code: 1, stdout: "", stderr: err_msg, }
          Ok(cg) => {
            let st = @gbnf.GrammarState::new(cg)
            let mut steps = 0
            let mut accepted = true
            for c in text {
              if st.accept_char(c) {
                steps += 1
              } else {
                accepted = false
                break
              }
            }
            if accepted && st.is_complete() {
              {
                exit_code: 0,
                stdout: "ACCEPT: matched input (complete=true, steps=\{steps})",
                stderr: "",
              }
            } else if accepted {
              let preview = format_ranges_preview(st.allowed_ranges())
              {
                exit_code: 1,
                stdout: "",
                stderr: "REJECT (incomplete): matched prefix of \{steps} char(s), expected next \{preview}",
              }
            } else {
              let preview = format_ranges_preview(st.allowed_ranges())
              {
                exit_code: 1,
                stdout: "",
                stderr: "REJECT: rejected at char index \{steps}, expected next \{preview}",
              }
            }
          }
        }
      }
    Mask(
      source,
      prefix,
      vocab_json,
      eos_override,
      is_schema,
      force_layer2,
      format_assertion,
    ) =>
      if is_schema {
        match
          @gbnf.SchemaDecoder::new(source, format_assertion~, force_layer2~) {
          Err(e) => { exit_code: 1, stdout: "", stderr: "SchemaError: \{e}", }
          Ok(dec) =>
            match parse_vocab_json(vocab_json) {
              Err(err_msg) => { exit_code: 1, stdout: "", stderr: err_msg, }
              Ok((vocab, detected_eos)) => {
                let eos_id = match eos_override {
                  Some(id) => id
                  None => detected_eos
                }
                if eos_id < -1 || eos_id >= vocab.length() {
                  return {
                    exit_code: 1,
                    stdout: "",
                    stderr: "Invalid --eos token ID \{eos_id}: must be -1 or in [0, \{vocab.length() - 1}]",
                  }
                }
                let mode_line = decoder_mode_line(dec.mode())
                let mut steps = 0
                for c in prefix {
                  if dec.accept_char(c) {
                    steps += 1
                  } else {
                    let preview = format_ranges_preview(dec.allowed_ranges())
                    let reason = match dec.last_error() {
                      Some(msg) => " (\{msg})"
                      None => ""
                    }
                    return {
                      exit_code: 1,
                      stdout: mode_line,
                      stderr: "REJECT: prefix rejected at char index \{steps}\{reason}, expected next \{preview}",
                    }
                  }
                }
                let allowed_ids = dec.allowed_token_ids(
                  vocab,
                  eos_token_id=eos_id,
                )
                let ranges_preview = format_ranges_preview(dec.allowed_ranges())
                let out = "\{mode_line}\nMASK: complete=\{dec.is_complete()} eos_token_id=\{eos_id} allowed_count=\{allowed_ids.length()}/\{vocab.length()}\nallowed_token_ids: \{format_ids(allowed_ids)}\nallowed_ranges: \{ranges_preview}"
                { exit_code: 0, stdout: out, stderr: "", }
              }
            }
        }
      } else {
        match compile_source(source, false) {
          Err(err_msg) => { exit_code: 1, stdout: "", stderr: err_msg, }
          Ok(cg) =>
            match parse_vocab_json(vocab_json) {
              Err(err_msg) => { exit_code: 1, stdout: "", stderr: err_msg, }
              Ok((vocab, detected_eos)) => {
                let eos_id = match eos_override {
                  Some(id) => id
                  None => detected_eos
                }
                if eos_id < -1 || eos_id >= vocab.length() {
                  return {
                    exit_code: 1,
                    stdout: "",
                    stderr: "Invalid --eos token ID \{eos_id}: must be -1 or in [0, \{vocab.length() - 1}]",
                  }
                }
                let st = @gbnf.GrammarState::new(cg)
                let mut steps = 0
                for c in prefix {
                  if st.accept_char(c) {
                    steps += 1
                  } else {
                    let preview = format_ranges_preview(st.allowed_ranges())
                    return {
                      exit_code: 1,
                      stdout: "",
                      stderr: "REJECT: prefix rejected at char index \{steps}, expected next \{preview}",
                    }
                  }
                }
                let allowed_ids = st.allowed_token_ids(
                  vocab,
                  eos_token_id=eos_id,
                )
                let ranges_preview = format_ranges_preview(st.allowed_ranges())
                let out = "MASK: complete=\{st.is_complete()} eos_token_id=\{eos_id} allowed_count=\{allowed_ids.length()}/\{vocab.length()}\nallowed_token_ids: \{format_ids(allowed_ids)}\nallowed_ranges: \{ranges_preview}"
                { exit_code: 0, stdout: out, stderr: "", }
              }
            }
        }
      }
    Bench => { exit_code: 0, stdout: run_bench_output(), stderr: "", }
  }
}

///|
/// Main entry point for the `moon-gbnf` CLI executable.
fn main {
  let res = match parse_cli_args(cli_args()) {
    Ok(cmd) => execute_cli(cmd)
    Err(msg) => { exit_code: 1, stdout: "", stderr: msg, }
  }
  if res.stdout != "" {
    println(res.stdout)
  }
  if res.stderr != "" {
    eprintln(res.stderr)
  }
  if res.exit_code != 0 {
    @env.exit(res.exit_code)
  }
}
