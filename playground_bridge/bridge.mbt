///|
fn hex_digit(n : Int32) -> Char {
  match n {
    0 => '0'
    1 => '1'
    2 => '2'
    3 => '3'
    4 => '4'
    5 => '5'
    6 => '6'
    7 => '7'
    8 => '8'
    9 => '9'
    10 => 'A'
    11 => 'B'
    12 => 'C'
    13 => 'D'
    14 => 'E'
    _ => 'F'
  }
}

///|
fn format_unicode_cp(cp : Int32) -> String {
  let mut v = cp.to_int()
  if v < 0 {
    v = 0
  }
  let digits : Array[Char] = []
  while v > 0 || digits.length() < 4 {
    digits.push(hex_digit(v % 16))
    v = v / 16
  }
  let buf = StringBuilder()
  buf.write_string("U+")
  for i = digits.length() - 1; i >= 0; i = i - 1 {
    buf.write_char(digits[i])
  }
  buf.to_string()
}

///|
fn format_single_codepoint(cp : Int32) -> String {
  match cp {
    9 => "'\\t'"
    10 => "'\\n'"
    13 => "'\\r'"
    39 => "'\\''"
    92 => "'\\\\'"
    _ if cp >= 32 && cp <= 126 =>
      match cp.to_char() {
        Some(ch) => "'\{ch}'"
        None => format_unicode_cp(cp)
      }
    _ => format_unicode_cp(cp)
  }
}

///|
fn is_ascii_alnum(cp : Int32) -> Bool {
  (cp >= 48 && cp <= 57) || (cp >= 65 && cp <= 90) || (cp >= 97 && cp <= 122)
}

///|
fn format_range_item(r : @gbnf.CharRange) -> String {
  if r.start == r.end {
    return format_single_codepoint(r.start)
  }
  if r.start >= 32 && r.end <= 126 {
    if is_ascii_alnum(r.start) && is_ascii_alnum(r.end) {
      match (r.start.to_char(), r.end.to_char()) {
        (Some(a), Some(b)) => return "\{a}-\{b}"
        _ => ()
      }
    }
    let left = format_single_codepoint(r.start)
    let right = format_single_codepoint(r.end)
    return "\{left}-\{right}"
  }
  let left = format_unicode_cp(r.start)
  let right = format_unicode_cp(r.end)
  "\{left}..\{right}"
}

///|
/// Format normalized `CharRange` values into a concise, human-readable preview
/// string for the Playground UI (capping output at 16 ranges).
pub fn format_allowed_ranges(ranges : Array[@gbnf.CharRange]) -> String {
  if ranges.is_empty() {
    return ""
  }
  let buf = StringBuilder()
  let limit = if ranges.length() > 16 { 16 } else { ranges.length() }
  for i = 0; i < limit; i = i + 1 {
    if i > 0 {
      buf.write_string(", ")
    }
    buf.write_string(format_range_item(ranges[i]))
  }
  if ranges.length() > 16 {
    let extra = ranges.length() - 16
    buf.write_string(", ... (+\{extra} more)")
  }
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
fn validation_severity_name(sev : @gbnf.ValidationSeverity) -> String {
  match sev {
    Error => "error"
    Warning => "warning"
  }
}

///|
fn error_json(
  kind : String,
  code : String,
  severity : String,
  rule : String,
  message : String,
  line : Int32,
  col : Int32,
  offset : Int32,
) -> Json {
  let m : Map[String, Json] = Map([])
  m["kind"] = Json::string(kind)
  m["code"] = Json::string(code)
  m["severity"] = Json::string(severity)
  m["rule"] = Json::string(rule)
  m["message"] = Json::string(message)
  m["line"] = Json::number(line.to_double())
  m["col"] = Json::number(col.to_double())
  m["offset"] = Json::number(offset.to_double())
  Json::object(m)
}

///|
fn parse_error_json(err : @gbnf.ParseError) -> Json {
  error_json(
    "parse",
    "ParseError",
    "error",
    "",
    err.message,
    err.span.line,
    err.span.col,
    err.span.offset,
  )
}

///|
fn validation_issue_json(
  grammar : @gbnf.Grammar,
  issue : @gbnf.ValidationIssue,
) -> Json {
  let (line, col, offset) : (Int32, Int32, Int32) = match
    grammar.issue_span(issue) {
    Some(span) => (span.line, span.col, span.offset)
    None => (0, 0, -1)
  }
  error_json(
    "validation",
    validation_code_name(issue.code),
    validation_severity_name(issue.severity),
    issue.rule_name,
    issue.message,
    line,
    col,
    offset,
  )
}

///|
fn validation_issue_no_grammar_json(issue : @gbnf.ValidationIssue) -> Json {
  error_json(
    "validation",
    validation_code_name(issue.code),
    validation_severity_name(issue.severity),
    issue.rule_name,
    issue.message,
    0,
    0,
    -1,
  )
}

///|
fn compile_error_to_json_array(
  grammar : @gbnf.Grammar?,
  err : @gbnf.CompileError,
) -> Array[Json] {
  match err {
    ParseFailed(pe) => [parse_error_json(pe)]
    ValidationFailed(issues) => {
      let out : Array[Json] = []
      for issue in issues {
        match grammar {
          Some(g) => out.push(validation_issue_json(g, issue))
          None => out.push(validation_issue_no_grammar_json(issue))
        }
      }
      out
    }
  }
}

///|
fn schema_error_to_json_array(err : @gbnf.SchemaError) -> Array[Json] {
  match err {
    InvalidJson(msg) =>
      [error_json("schema", "InvalidJson", "error", "", msg, 0, 0, -1)]
    UnsupportedSchema(msg) =>
      [error_json("schema", "UnsupportedSchema", "error", "", msg, 0, 0, -1)]
    InvalidRef(msg) =>
      [error_json("schema", "InvalidRef", "error", "", msg, 0, 0, -1)]
    CompileFailure(ce) => compile_error_to_json_array(None, ce)
  }
}

///|
fn analyze_grammar(
  grammar : @gbnf.Grammar,
) -> (Bool, Array[Json], Array[Json], String) {
  let report = grammar.validate()
  let rules : Array[Json] = []
  for r in grammar.rules {
    rules.push(Json::string(r.name))
  }
  let formatted = grammar.to_gbnf()
  let errors : Array[Json] = []
  for issue in report.issues {
    errors.push(validation_issue_json(grammar, issue))
  }
  let mut ok = report.is_valid()
  if ok {
    match grammar.compile() {
      Ok(_) => ()
      Err(ce) => {
        ok = false
        for item in compile_error_to_json_array(Some(grammar), ce) {
          errors.push(item)
        }
      }
    }
  }
  (ok, errors, rules, formatted)
}

///|
/// Parse, statically validate, and compile GBNF grammar text for the Playground,
/// returning a JSON string `{ ok, errors, rules, formatted }` with line/column spans.
#export_name("compile_gbnf_playground")
pub fn compile_gbnf_playground(gbnf : String) -> String {
  let root : Map[String, Json] = Map([])
  match @gbnf.parse(gbnf) {
    Err(pe) => {
      root["ok"] = Json::boolean(false)
      root["errors"] = Json::array([parse_error_json(pe)])
      root["rules"] = Json::array([])
      root["formatted"] = Json::string("")
    }
    Ok(grammar) => {
      let (ok, errors, rules, formatted) = analyze_grammar(grammar)
      root["ok"] = Json::boolean(ok)
      root["errors"] = Json::array(errors)
      root["rules"] = Json::array(rules)
      root["formatted"] = Json::string(formatted)
    }
  }
  Json::object(root).stringify()
}

///|
fn decoder_mode_name(mode : @gbnf.DecoderMode) -> String {
  match mode {
    PureGbnf => "layer1_pure_gbnf"
    StatefulLayer2 => "layer2_stateful"
  }
}

///|
/// Validate a JSON `instance` string against a JSON Schema Draft 2020-12 `schema`
/// string for the Playground, returning a JSON string
/// `{ ok, valid, errors: [{ instance_path, schema_path, keyword, message }], error }`.
#export_name("validate_draft2020_playground")
pub fn validate_draft2020_playground(
  schema : String,
  instance : String,
  format_assertion : Bool,
) -> String {
  let root : Map[String, Json] = Map([])
  match @gbnf.validate_draft2020_12(schema, instance, format_assertion~) {
    Ok(res) => {
      let errs : Array[Json] = []
      for d in res.errors {
        let em : Map[String, Json] = Map([])
        em["instance_path"] = Json::string(d.instance_path)
        em["schema_path"] = Json::string(d.schema_path)
        em["keyword"] = Json::string(d.keyword)
        em["message"] = Json::string(d.message)
        errs.push(Json::object(em))
      }
      root["ok"] = Json::boolean(true)
      root["valid"] = Json::boolean(res.valid)
      root["errors"] = Json::array(errs)
      root["error"] = Json::null()
    }
    Err(e) => {
      root["ok"] = Json::boolean(false)
      root["valid"] = Json::boolean(false)
      root["errors"] = Json::array([])
      root["error"] = Json::string("\{e}")
    }
  }
  Json::object(root).stringify()
}

///|
/// Compile a JSON Schema string to GBNF, validate the generated grammar, and
/// probe dual-layer `SchemaDecoder` routing, returning a JSON string
/// `{ ok, gbnf, errors, rules, layer2_supported, decoder_mode, domain_gbnf }`.
#export_name("compile_schema_playground")
pub fn compile_schema_playground(schema : String) -> String {
  let root : Map[String, Json] = Map([])
  match @gbnf.json_schema_to_gbnf(schema) {
    Err(se) => {
      root["ok"] = Json::boolean(false)
      root["gbnf"] = Json::string("")
      root["errors"] = Json::array(schema_error_to_json_array(se))
      root["rules"] = Json::array([])
    }
    Ok(gbnf) =>
      match @gbnf.parse(gbnf) {
        Err(pe) => {
          root["ok"] = Json::boolean(false)
          root["gbnf"] = Json::string(gbnf)
          root["errors"] = Json::array([parse_error_json(pe)])
          root["rules"] = Json::array([])
        }
        Ok(grammar) => {
          let (ok, errors, rules, _) = analyze_grammar(grammar)
          root["ok"] = Json::boolean(ok)
          root["gbnf"] = Json::string(gbnf)
          root["errors"] = Json::array(errors)
          root["rules"] = Json::array(rules)
        }
      }
  }
  match @gbnf.SchemaDecoder::new(schema) {
    Ok(dec) => {
      let dec_mode = dec.mode()
      root["layer2_supported"] = Json::boolean(true)
      root["decoder_mode"] = Json::string(decoder_mode_name(dec_mode))
      root["domain_gbnf"] = Json::string(dec.domain_gbnf().unwrap_or(""))
    }
    Err(_) => {
      root["layer2_supported"] = Json::boolean(false)
      root["decoder_mode"] = Json::string("invalid")
      root["domain_gbnf"] = Json::string("")
    }
  }
  Json::object(root).stringify()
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
    if tokens[i] == "<eos>" {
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
      // Reject scientific notation / fractional forms like `1e-999` or `0.0` that could underflow.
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
    return Ok(([], -1))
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
        "vocab_json must be a JSON array of strings or { \"tokens\": [...], \"eos_token_id\": <int> }",
      )
  }
}

///|
fn step_error_response(message : String) -> String {
  let root : Map[String, Json] = Map([])
  root["ok"] = Json::boolean(false)
  root["accepted"] = Json::boolean(false)
  root["valid_prefix_len"] = Json::number(0.0)
  root["rejection_index"] = Json::number(-1.0)
  root["is_complete"] = Json::boolean(false)
  root["prefix_is_complete"] = Json::boolean(false)
  root["active_stacks"] = Json::number(0.0)
  root["allowed_ranges"] = Json::array([])
  root["next_chars_preview"] = Json::string("")
  root["masked_tokens"] = Json::array([])
  root["allowed_token_ids"] = Json::array([])
  root["eos_token_id"] = Json::number(-1.0)
  root["decoder_mode"] = Json::string("invalid")
  root["layer2_error"] = Json::null()
  root["eos_block_reason"] = Json::null()
  root["error"] = Json::string(message)
  Json::object(root).stringify()
}

///|
fn build_step_response(
  accepted : Bool,
  valid_prefix_len : Int32,
  rejection_index : Int32,
  is_complete : Bool,
  prefix_is_complete : Bool,
  active_stacks : Int32,
  ranges : Array[@gbnf.CharRange],
  vocab : Array[String],
  mask : Array[Bool],
  eos_token_id : Int32,
  decoder_mode : String,
  layer2_err : Json,
  eos_block_reason : Json,
  step_err : Json,
) -> String {
  let ranges_json : Array[Json] = []
  for r in ranges {
    let rm : Map[String, Json] = Map([])
    rm["start"] = Json::number(r.start.to_double())
    rm["end"] = Json::number(r.end.to_double())
    ranges_json.push(Json::object(rm))
  }
  let next_chars_preview = format_allowed_ranges(ranges)
  let masked_tokens_json : Array[Json] = []
  let allowed_ids_json : Array[Json] = []
  for i = 0; i < vocab.length(); i = i + 1 {
    let allowed = mask[i]
    let tm : Map[String, Json] = Map([])
    tm["id"] = Json::number(i.to_double())
    tm["token"] = Json::string(vocab[i])
    tm["allowed"] = Json::boolean(allowed)
    masked_tokens_json.push(Json::object(tm))
    if allowed {
      allowed_ids_json.push(Json::number(i.to_double()))
    }
  }
  let root : Map[String, Json] = Map([])
  root["ok"] = Json::boolean(true)
  root["accepted"] = Json::boolean(accepted)
  root["valid_prefix_len"] = Json::number(valid_prefix_len.to_double())
  root["rejection_index"] = Json::number(rejection_index.to_double())
  root["is_complete"] = Json::boolean(is_complete)
  root["prefix_is_complete"] = Json::boolean(prefix_is_complete)
  root["active_stacks"] = Json::number(active_stacks.to_double())
  root["allowed_ranges"] = Json::array(ranges_json)
  root["next_chars_preview"] = Json::string(next_chars_preview)
  root["masked_tokens"] = Json::array(masked_tokens_json)
  root["allowed_token_ids"] = Json::array(allowed_ids_json)
  root["eos_token_id"] = Json::number(eos_token_id.to_double())
  root["decoder_mode"] = Json::string(decoder_mode)
  root["layer2_error"] = layer2_err
  root["eos_block_reason"] = eos_block_reason
  root["error"] = step_err
  Json::object(root).stringify()
}

///|
/// Compile a GBNF grammar or JSON Schema (supporting automatic Layer 1 / Layer 2
/// routing via `SchemaDecoder`), step incrementally character-by-character over
/// `text`, and return allowed character ranges, vocabulary token masks, and
/// active decoder tier metadata as JSON.
#export_name("step_decode_playground")
pub fn step_decode_playground(
  source : String,
  mode : String,
  text : String,
  vocab_json : String,
) -> String {
  match mode {
    "gbnf" => {
      let compiled = match @gbnf.compile(source) {
        Ok(cg) => cg
        Err(ce) => return step_error_response("\{ce}")
      }
      let (vocab, eos_token_id) = match parse_vocab_json(vocab_json) {
        Ok(v) => v
        Err(msg) => return step_error_response(msg)
      }
      let state = @gbnf.GrammarState::new(compiled)
      let mut valid_prefix_len : Int32 = 0
      let mut accepted = true
      let mut rejection_index : Int32 = -1
      let mut step_err : Json = Json::null()
      for c in text {
        if state.accept_char(c) {
          valid_prefix_len += 1
        } else {
          accepted = false
          rejection_index = valid_prefix_len
          let desc = format_single_codepoint(c.to_int())
          step_err = Json::string(
            "Rejected character \{desc} at index \{valid_prefix_len}",
          )
          break
        }
      }
      let prefix_is_complete = state.is_complete()
      let is_complete = accepted && prefix_is_complete
      let active_stacks = state.active_stack_count()
      let ranges = state.allowed_ranges()
      let mask = state.mask_vocab(vocab, eos_token_id~)
      // Never allow <eos> on a rejected full input; keep prefix completeness separate.
      if !accepted && eos_token_id >= 0 && eos_token_id < mask.length() {
        mask[eos_token_id] = false
      }
      build_step_response(
        accepted,
        valid_prefix_len,
        rejection_index,
        is_complete,
        prefix_is_complete,
        active_stacks,
        ranges,
        vocab,
        mask,
        eos_token_id,
        "gbnf",
        Json::null(),
        Json::null(),
        step_err,
      )
    }
    "schema"
    | "json_schema"
    | "schema_layer2"
    | "schema_strict_format"
    | "schema_layer2_strict"
    | "schema_canonical" => {
      let force_layer2 = mode == "schema_layer2" ||
        mode == "schema_layer2_strict"
      let format_assertion = mode == "schema_strict_format" ||
        mode == "schema_layer2_strict"
      let canonical_layer1 = mode == "schema_canonical"
      let decoder = match
        @gbnf.SchemaDecoder::new(
          source,
          format_assertion~,
          force_layer2~,
          canonical_layer1~,
        ) {
        Ok(d) => d
        Err(se) => return step_error_response("\{se}")
      }
      let (vocab, eos_token_id) = match parse_vocab_json(vocab_json) {
        Ok(v) => v
        Err(msg) => return step_error_response(msg)
      }
      let mut valid_prefix_len : Int32 = 0
      let mut accepted = true
      let mut rejection_index : Int32 = -1
      let mut step_err : Json = Json::null()
      let mut layer2_err : Json = Json::null()
      for c in text {
        if decoder.accept_char(c) {
          valid_prefix_len += 1
        } else {
          accepted = false
          rejection_index = valid_prefix_len
          let desc = format_single_codepoint(c.to_int())
          let err_is_layer2 = decoder.mode() ==
            @gbnf.DecoderMode::StatefulLayer2
          if err_is_layer2 {
            match decoder.last_error() {
              Some(reason) => {
                layer2_err = Json::string(reason)
                step_err = Json::string(
                  "Rejected character \{desc} at index \{valid_prefix_len}: \{reason}",
                )
              }
              None =>
                step_err = Json::string(
                  "Rejected character \{desc} at index \{valid_prefix_len}",
                )
            }
          } else {
            step_err = Json::string(
              "Rejected character \{desc} at index \{valid_prefix_len}",
            )
          }
          break
        }
      }
      let dec_mode = decoder.mode()
      let is_layer2 = dec_mode == @gbnf.DecoderMode::StatefulLayer2
      let prefix_is_complete = decoder.is_complete()
      let is_complete = accepted && prefix_is_complete
      let mut eos_block_reason : Json = Json::null()
      if accepted && !is_complete && is_layer2 {
        match decoder.validate_current() {
          Some(Ok(vr)) =>
            if !vr.valid && vr.errors.length() > 0 {
              let d = vr.errors[0]
              eos_block_reason = Json::string("[\{d.keyword}] \{d.message}")
            }
          Some(Err(e)) => {
            let msg = "Draft202012Error: \{e}"
            layer2_err = Json::string(msg)
            eos_block_reason = Json::string(msg)
          }
          _ => ()
        }
      }
      let active_stacks = decoder.active_stack_count()
      let ranges = decoder.allowed_ranges()
      let mask = decoder.mask_vocab(vocab, eos_token_id~)
      // Never allow <eos> on a rejected full input; keep prefix completeness separate.
      if !accepted && eos_token_id >= 0 && eos_token_id < mask.length() {
        mask[eos_token_id] = false
      }
      build_step_response(
        accepted,
        valid_prefix_len,
        rejection_index,
        is_complete,
        prefix_is_complete,
        active_stacks,
        ranges,
        vocab,
        mask,
        eos_token_id,
        decoder_mode_name(dec_mode),
        layer2_err,
        eos_block_reason,
        step_err,
      )
    }
    _ =>
      step_error_response(
        "Unsupported mode '\{mode}': expected 'gbnf', 'schema', 'schema_layer2', 'schema_strict_format', 'schema_layer2_strict', or 'schema_canonical'",
      )
  }
}
