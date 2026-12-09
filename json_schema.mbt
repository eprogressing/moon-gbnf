///|
/// Error produced while compiling a JSON Schema into GBNF.
#derive(Debug, Eq)
pub(all) enum SchemaError {
  InvalidJson(String)
  UnsupportedSchema(String)
  InvalidRef(String)
  CompileFailure(CompileError)
}

///|
/// Format JSON Schema compilation errors.
pub impl Show for SchemaError with fn output(self, logger) {
  match self {
    InvalidJson(msg) => logger.write_string("invalid JSON schema: \{msg}")
    UnsupportedSchema(msg) => logger.write_string("unsupported schema: \{msg}")
    InvalidRef(msg) => logger.write_string("invalid $ref: \{msg}")
    CompileFailure(e) => logger.write_string("GBNF compile error: \{e}")
  }
}

///|
priv struct SchemaCompiler {
  root_doc : Json
  rules : Map[String, String]
  rule_order : Array[String]
  mut counter : Int32
  used_primitives : Map[String, Bool]
  ref_rules : Map[String, String]
  active_allof_checks : Map[String, Bool]
}

///|
fn SchemaCompiler::new(root_doc : Json) -> SchemaCompiler {
  {
    root_doc,
    rules: Map([]),
    rule_order: [],
    counter: 0,
    used_primitives: Map([]),
    ref_rules: Map([]),
    active_allof_checks: Map([]),
  }
}

///|
fn SchemaCompiler::add_rule(
  self : SchemaCompiler,
  name : String,
  body : String,
) -> String {
  if !self.rules.contains(name) {
    self.rule_order.push(name)
  }
  self.rules[name] = body
  name
}

///|
fn SchemaCompiler::fresh_name(self : SchemaCompiler, hint : String) -> String {
  let clean = sanitize_rule_name(hint)
  let base = if clean.length() == 0 { "rule" } else { clean }
  if !self.rules.contains(base) && base != "root" {
    return base
  }
  while true {
    let candidate = "\{base}-\{self.counter}"
    self.counter += 1
    if !self.rules.contains(candidate) && candidate != "root" {
      return candidate
    }
  }
  "\{base}-\{self.counter}"
}

///|
fn sanitize_rule_name(raw : String) -> String {
  let buf = StringBuilder()
  let mut first = true
  for c in raw {
    let ok_start = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
    let ok_cont = ok_start || (c >= '0' && c <= '9') || c == '-'
    if first {
      if ok_start {
        buf.write_char(c)
        first = false
      } else if c >= '0' && c <= '9' {
        buf.write_char('r')
        buf.write_char(c)
        first = false
      }
    } else if ok_cont {
      buf.write_char(c)
    } else {
      buf.write_char('-')
    }
  }
  buf.to_string()
}

///|
/// Escape a raw string so it matches as a GBNF string literal.
fn gbnf_quote_literal(raw : String) -> String {
  let buf = StringBuilder()
  buf.write_char('"')
  for c in raw {
    write_escaped_string_cp(buf, c.to_int())
  }
  buf.write_char('"')
  buf.to_string()
}

///|
/// Format a JSON value into a GBNF expression matching that exact JSON literal.
fn json_value_to_gbnf(val : Json, compiler : SchemaCompiler) -> String {
  compiler.need_ws()
  match val {
    Null => "\"null\" ws"
    True => "\"true\" ws"
    False => "\"false\" ws"
    Number(n, repr~) => {
      let s = match repr {
        Some(r) => r
        None => n.to_string()
      }
      "\{gbnf_quote_literal(s)} ws"
    }
    String(_) => {
      let json_encoded = val.stringify()
      "\{gbnf_quote_literal(json_encoded)} ws"
    }
    Array(items) => {
      if items.length() == 0 {
        return "\"[\" ws \"]\" ws"
      }
      let buf = StringBuilder()
      buf.write_string("\"[\" ws ")
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(" \",\" ws ")
        }
        buf.write_string(json_value_to_gbnf(items[i], compiler))
      }
      buf.write_string(" \"]\" ws")
      buf.to_string()
    }
    Object(map) => {
      let keys : Array[String] = []
      map.each(fn(k, _) { keys.push(k) })
      if keys.length() == 0 {
        return "\"{\" ws \"}\" ws"
      }
      let buf = StringBuilder()
      buf.write_string("\"{\" ws ")
      for i = 0; i < keys.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(" \",\" ws ")
        }
        let k = keys[i]
        let key_lit = gbnf_quote_literal(Json::string(k).stringify())
        let v = map.get(k).unwrap_or(Json::null())
        buf.write_string(
          "\{key_lit} ws \":\" ws \{json_value_to_gbnf(v, compiler)}",
        )
      }
      buf.write_string(" \"}\" ws")
      buf.to_string()
    }
  }
}

///|
fn SchemaCompiler::need_ws(self : SchemaCompiler) -> Unit {
  if !self.used_primitives.contains("ws") {
    self.used_primitives["ws"] = true
    let _ = self.add_rule("ws", "[ \\t\\n\\r]*")
  }
}

///|
fn SchemaCompiler::need_char(self : SchemaCompiler) -> Unit {
  if !self.used_primitives.contains("char") {
    self.used_primitives["char"] = true
    let _ = self.add_rule(
      "char", "[^\"\\\\\\x7F\\x00-\\x1F] | \"\\\\\" ([\"\\\\bfnrt/] | \"u\" [0-9a-fA-F]{4})",
    )
  }
}

///|
fn SchemaCompiler::need_string(self : SchemaCompiler) -> Unit {
  self.need_ws()
  self.need_char()
  if !self.used_primitives.contains("string") {
    self.used_primitives["string"] = true
    let _ = self.add_rule("string", "\"\\\"\" char* \"\\\"\" ws")
  }
}

///|
fn SchemaCompiler::need_integer(self : SchemaCompiler) -> Unit {
  self.need_ws()
  if !self.used_primitives.contains("integer") {
    self.used_primitives["integer"] = true
    let _ = self.add_rule("integer", "\"-\"? (\"0\" | [1-9] [0-9]*) ws")
  }
}

///|
fn SchemaCompiler::need_number(self : SchemaCompiler) -> Unit {
  self.need_ws()
  if !self.used_primitives.contains("number") {
    self.used_primitives["number"] = true
    let _ = self.add_rule(
      "number", "\"-\"? (\"0\" | [1-9] [0-9]*) (\".\" [0-9]+)? ([eE] [+-]? [0-9]+)? ws",
    )
  }
}

///|
fn SchemaCompiler::need_boolean(self : SchemaCompiler) -> Unit {
  self.need_ws()
  if !self.used_primitives.contains("boolean") {
    self.used_primitives["boolean"] = true
    let _ = self.add_rule("boolean", "(\"true\" | \"false\") ws")
  }
}

///|
fn SchemaCompiler::need_null(self : SchemaCompiler) -> Unit {
  self.need_ws()
  if !self.used_primitives.contains("null") {
    self.used_primitives["null"] = true
    let _ = self.add_rule("null", "\"null\" ws")
  }
}

///|
fn SchemaCompiler::need_generic_value(self : SchemaCompiler) -> Unit {
  self.need_ws()
  self.need_string()
  self.need_number()
  self.need_boolean()
  self.need_null()
  if !self.used_primitives.contains("value") {
    self.used_primitives["value"] = true
    let _ = self.add_rule(
      "value", "object | array | string | number | boolean | null",
    )
    let _ = self.add_rule(
      "object", "\"{\" ws (string \":\" ws value (\",\" ws string \":\" ws value)*)? \"}\" ws",
    )
    let _ = self.add_rule(
      "array", "\"[\" ws (value (\",\" ws value)*)? \"]\" ws",
    )
  }
}

///|
fn parse_non_neg_int_opt(
  obj : Map[String, Json],
  key : String,
) -> Result[Int32?, SchemaError] {
  match obj.get(key) {
    None => Ok(None)
    Some(Number(n, ..)) => {
      if !n.is_finite() || n.floor() != n {
        return Err(UnsupportedSchema("'\{key}' must be an integer"))
      }
      if n < 0.0 {
        return Err(UnsupportedSchema("\{key} must be non-negative"))
      }
      if n > 2147483647.0 {
        return Err(UnsupportedSchema("'\{key}' exceeds Int32 range"))
      }
      Ok(Some(n.to_int()))
    }
    Some(_) => Err(UnsupportedSchema("'\{key}' must be an integer"))
  }
}

///|
fn format_quant(min_v : Int32, max_v : Int32?) -> String {
  match (min_v, max_v) {
    (0, None) => "*"
    (1, None) => "+"
    (0, Some(1)) => "?"
    (m, Some(n)) if m == n => "{\{m}}"
    (m, Some(n)) => "{\{m},\{n}}"
    (m, None) => "{\{m},}"
  }
}

///|
fn is_enforced_format(fmt : String) -> Bool {
  fmt == "date" || fmt == "uuid" || fmt == "date-time" || fmt == "email"
}

///|
fn len_in_bounds(n : Int32, lo : Int32, max_len : Int32?) -> Bool {
  if n < lo {
    return false
  }
  match max_len {
    None => true
    Some(hi) => n <= hi
  }
}

///|
/// Compile RFC 3339 `date-time` intersected with exact `[lo, max_len]` code-point length bounds.
///
/// Length anatomy of `fmt-datetime`:
/// - `YYYY-MM-DDTHH:MM:SS` = 19 chars
/// - `...Z` (no fractional seconds) = 20 chars
/// - `....[0-9]{f}Z` (`f >= 1`) = `21 + f` chars (`>= 22`)
/// - `...[+-]HH:MM` (no fractional seconds) = 25 chars
/// - `....[0-9]{f}[+-]HH:MM` (`f >= 1`) = `26 + f` chars (`>= 27`)
fn SchemaCompiler::compile_datetime_with_length(
  self : SchemaCompiler,
  lo : Int32,
  max_len : Int32?,
  name_hint : String,
) -> Result[String, SchemaError] {
  let dt_base = "[0-9]{4} \"-\" (\"0\" [1-9] | \"1\" [0-2]) \"-\" (\"0\" [1-9] | [12] [0-9] | \"3\" [01]) \"T\" ([01] [0-9] | \"2\" [0-3]) \":\" [0-5] [0-9] \":\" [0-5] [0-9]"
  let dt_tz_off = "[+-] ([01] [0-9] | \"2\" [0-3]) \":\" [0-5] [0-9]"
  let suffixes : Array[String] = []
  // 1. Z without fractional seconds (length 20)
  if len_in_bounds(20, lo, max_len) {
    suffixes.push("\"Z\"")
  }
  // 2. Z with fractional seconds (length 21 + f, f >= 1)
  let z_f_lo : Int32 = if lo - 21 > 1 { lo - 21 } else { 1 }
  let z_f_hi : Int32? = match max_len {
    None => None
    Some(hi) => Some(hi - 21)
  }
  let z_frac_ok = match z_f_hi {
    None => true
    Some(h) => z_f_lo <= h
  }
  if z_frac_ok {
    let q = format_quant(z_f_lo, z_f_hi)
    suffixes.push("\".\" [0-9]\{q} \"Z\"")
  }
  // 3. Offset without fractional seconds (length 25)
  if len_in_bounds(25, lo, max_len) {
    suffixes.push(dt_tz_off)
  }
  // 4. Offset with fractional seconds (length 26 + f, f >= 1)
  let o_f_lo : Int32 = if lo - 26 > 1 { lo - 26 } else { 1 }
  let o_f_hi : Int32? = match max_len {
    None => None
    Some(hi) => Some(hi - 26)
  }
  let o_frac_ok = match o_f_hi {
    None => true
    Some(h) => o_f_lo <= h
  }
  if o_frac_ok {
    let q = format_quant(o_f_lo, o_f_hi)
    suffixes.push("\".\" [0-9]\{q} \{dt_tz_off}")
  }
  if suffixes.length() == 0 {
    return Err(
      UnsupportedSchema(
        "unsatisfiable: format 'date-time' has no valid value matching minLength/maxLength",
      ),
    )
  }
  let tail = if suffixes.length() == 1 {
    suffixes[0]
  } else {
    let buf = StringBuilder()
    buf.write_char('(')
    for i = 0; i < suffixes.length(); i = i + 1 {
      if i > 0 {
        buf.write_string(" | ")
      }
      buf.write_string(suffixes[i])
    }
    buf.write_char(')')
    buf.to_string()
  }
  let rule_name = self.fresh_name("\{name_hint}-datetime")
  let _ = self.add_rule(rule_name, "\"\\\"\" \{dt_base} \{tail} \"\\\"\" ws")
  Ok(rule_name)
}

///|
fn SchemaCompiler::compile_string(
  self : SchemaCompiler,
  obj : Map[String, Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  self.need_ws()
  let min_len = match parse_non_neg_int_opt(obj, "minLength") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let max_len = match parse_non_neg_int_opt(obj, "maxLength") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let lo = min_len.unwrap_or(0)
  match max_len {
    Some(hi) if hi < lo =>
      return Err(
        UnsupportedSchema("maxLength cannot be smaller than minLength"),
      )
    _ => ()
  }
  let fmt_opt : String? = match obj.get("format") {
    None => None
    Some(String(f)) => Some(f)
    Some(_) => return Err(UnsupportedSchema("'format' must be a string"))
  }
  let pat_opt : String? = match obj.get("pattern") {
    None => None
    Some(String(p)) => Some(p)
    Some(_) => return Err(UnsupportedSchema("'pattern' must be a string"))
  }
  match (fmt_opt, pat_opt) {
    (Some(fmt), Some(_)) if is_enforced_format(fmt) =>
      return Err(
        UnsupportedSchema(
          "cannot combine 'pattern' with enforced 'format' '\{fmt}'",
        ),
      )
    _ => ()
  }
  match fmt_opt {
    Some("date") => {
      if !len_in_bounds(10, lo, max_len) {
        return Err(
          UnsupportedSchema(
            "unsatisfiable: format 'date' has fixed length 10, incompatible with minLength/maxLength",
          ),
        )
      }
      if !self.used_primitives.contains("fmt-date") {
        self.used_primitives["fmt-date"] = true
        let _ = self.add_rule(
          "fmt-date", "\"\\\"\" [0-9]{4} \"-\" (\"0\" [1-9] | \"1\" [0-2]) \"-\" (\"0\" [1-9] | [12] [0-9] | \"3\" [01]) \"\\\"\" ws",
        )
      }
      return Ok("fmt-date")
    }
    Some("uuid") => {
      if !len_in_bounds(36, lo, max_len) {
        return Err(
          UnsupportedSchema(
            "unsatisfiable: format 'uuid' has fixed length 36, incompatible with minLength/maxLength",
          ),
        )
      }
      if !self.used_primitives.contains("fmt-uuid") {
        self.used_primitives["fmt-uuid"] = true
        let _ = self.add_rule(
          "fmt-uuid", "\"\\\"\" [0-9a-fA-F]{8} \"-\" [0-9a-fA-F]{4} \"-\" [0-9a-fA-F]{4} \"-\" [0-9a-fA-F]{4} \"-\" [0-9a-fA-F]{12} \"\\\"\" ws",
        )
      }
      return Ok("fmt-uuid")
    }
    Some("date-time") => {
      if lo <= 20 && max_len is None {
        if !self.used_primitives.contains("fmt-datetime") {
          self.used_primitives["fmt-datetime"] = true
          let _ = self.add_rule(
            "fmt-datetime", "\"\\\"\" [0-9]{4} \"-\" (\"0\" [1-9] | \"1\" [0-2]) \"-\" (\"0\" [1-9] | [12] [0-9] | \"3\" [01]) \"T\" ([01] [0-9] | \"2\" [0-3]) \":\" [0-5] [0-9] \":\" [0-5] [0-9] (\".\" [0-9]+)? (\"Z\" | [+-] ([01] [0-9] | \"2\" [0-3]) \":\" [0-5] [0-9]) \"\\\"\" ws",
          )
        }
        return Ok("fmt-datetime")
      }
      return self.compile_datetime_with_length(lo, max_len, name_hint)
    }
    Some("email") => {
      match max_len {
        Some(hi) if hi < 6 =>
          return Err(
            UnsupportedSchema(
              "unsatisfiable: format 'email' has minimum length 6, incompatible with maxLength",
            ),
          )
        _ => ()
      }
      if lo > 6 || max_len is Some(_) {
        return Err(
          UnsupportedSchema(
            "combining 'format' 'email' with 'minLength'/'maxLength' cannot be compiled losslessly to pure GBNF (fail-closed)",
          ),
        )
      }
      if !self.used_primitives.contains("fmt-email") {
        self.used_primitives["fmt-email"] = true
        let _ = self.add_rule(
          "fmt-email", "\"\\\"\" [a-zA-Z0-9._%+-]+ \"@\" [a-zA-Z0-9.-]+ \".\" [a-zA-Z]{2,} \"\\\"\" ws",
        )
      }
      return Ok("fmt-email")
    }
    _ => ()
  }
  match pat_opt {
    Some(pat) => {
      if lo > 0 || max_len is Some(_) {
        return Err(
          UnsupportedSchema(
            "combining 'pattern' with 'minLength'/'maxLength' is not supported",
          ),
        )
      }
      let expr = match regex_to_expr(pat, json_string=true) {
        Ok(e) => e
        Err(err) => return Err(UnsupportedSchema("regex pattern error: \{err}"))
      }
      let body = match expr {
        Literal(codes) if codes.length() == 0 => "\"\\\"\\\"\" ws"
        _ =>
          Expr::Seq([
            Expr::Literal([34]),
            expr,
            Expr::Literal([34]),
            Expr::RuleRef("ws"),
          ]).to_gbnf()
      }
      let rule_name = self.fresh_name("\{name_hint}-pat")
      let _ = self.add_rule(rule_name, body)
      return Ok(rule_name)
    }
    None => ()
  }
  match (min_len, max_len) {
    (None, None) => {
      self.need_string()
      Ok("string")
    }
    _ => {
      self.need_char()
      let q = format_quant(lo, max_len)
      let rule_name = self.fresh_name("\{name_hint}-str")
      let _ = self.add_rule(rule_name, "\"\\\"\" char\{q} \"\\\"\" ws")
      Ok(rule_name)
    }
  }
}

///|
fn parse_exact_int64_str(s : String) -> Int64? {
  if s.length() == 0 {
    return None
  }
  let mut neg = false
  let mut idx = 0
  let mut has_digit = false
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  if chars[0] == '-' {
    neg = true
    idx = 1
  }
  if idx >= chars.length() {
    return None
  }
  // Accumulate using negative value so Int64::min (-9223372036854775808) fits cleanly
  let mut acc : Int64 = 0L
  let limit : Int64 = if neg {
    -9223372036854775808L
  } else {
    -9223372036854775807L
  }
  while idx < chars.length() {
    let c = chars[idx]
    if c < '0' || c > '9' {
      return None
    }
    has_digit = true
    let d = (c.to_int() - 48).to_int64()
    if acc < limit / 10L {
      return None
    }
    acc = acc * 10L
    if acc < limit + d {
      return None
    }
    acc = acc - d
    idx += 1
  }
  if !has_digit {
    return None
  }
  if neg {
    Some(acc)
  } else {
    Some(-acc)
  }
}

///|
fn json_number_to_int_bound(
  n : Double,
  repr : String?,
  is_lower : Bool,
  exclusive : Bool,
  keyword : String,
) -> Result[Int64, SchemaError] {
  if !n.is_finite() {
    return Err(UnsupportedSchema("'\{keyword}' must be a finite number"))
  }
  match repr {
    Some(r) =>
      match parse_exact_int64_str(r) {
        Some(k) =>
          if exclusive {
            if is_lower {
              if k == 9223372036854775807L {
                return Err(
                  UnsupportedSchema("'\{keyword}' exceeds Int64 range"),
                )
              }
              return Ok(k + 1L)
            } else {
              if k == -9223372036854775808L {
                return Err(UnsupportedSchema("'\{keyword}' below Int64 range"))
              }
              return Ok(k - 1L)
            }
          } else {
            return Ok(k)
          }
        None => ()
      }
    None => ()
  }
  if n < -9007199254740991.0 || n > 9007199254740991.0 {
    return Err(
      UnsupportedSchema("'\{keyword}' exceeds exact numeric bound range"),
    )
  }
  if is_lower {
    if exclusive {
      Ok(n.floor().to_int64() + 1L)
    } else {
      Ok(n.ceil().to_int64())
    }
  } else if exclusive {
    Ok(n.ceil().to_int64() - 1L)
  } else {
    Ok(n.floor().to_int64())
  }
}

///|
fn abs_u64(x : Int64) -> UInt64 {
  if x >= 0L {
    x.reinterpret_as_uint64()
  } else {
    0UL - x.reinterpret_as_uint64()
  }
}

///|
fn max_i64_opt(a : Int64?, b : Int64?) -> Int64? {
  match (a, b) {
    (None, x) | (x, None) => x
    (Some(x), Some(y)) => Some(if x > y { x } else { y })
  }
}

///|
fn min_i64_opt(a : Int64?, b : Int64?) -> Int64? {
  match (a, b) {
    (None, x) | (x, None) => x
    (Some(x), Some(y)) => Some(if x < y { x } else { y })
  }
}

///|
fn digit_range_gbnf(a : Char, b : Char) -> String {
  if a == b {
    "\"\{a}\""
  } else {
    "[\{a}-\{b}]"
  }
}

///|
fn next_digit_char(c : Char) -> Char {
  (c.to_int() + 1).unsafe_to_char()
}

///|
fn prev_digit_char(c : Char) -> Char {
  (c.to_int() - 1).unsafe_to_char()
}

///|
fn digits_repeat_gbnf(n : Int32) -> String {
  if n <= 0 {
    ""
  } else if n == 1 {
    "[0-9]"
  } else {
    "[0-9]{\{n}}"
  }
}

///|
fn all_digits_equal(s : String, ch : Char) -> Bool {
  for c in s {
    if c != ch {
      return false
    }
  }
  true
}

///|
fn string_to_chars(s : String) -> Array[Char] {
  let out : Array[Char] = []
  for c in s {
    out.push(c)
  }
  out
}

///|
fn chars_slice_string(
  chars : Array[Char],
  start : Int32,
  end : Int32,
) -> String {
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn repeat_char_str(c : Char, count : Int32) -> String {
  let buf = StringBuilder()
  for i = 0; i < count; i = i + 1 {
    buf.write_char(c)
  }
  buf.to_string()
}

///|
fn gen_ge_fixed_len(s : String) -> String {
  let chars = string_to_chars(s)
  let k = chars.length()
  if k == 0 {
    return ""
  }
  if all_digits_equal(s, '0') {
    return digits_repeat_gbnf(k)
  }
  if k == 1 {
    return digit_range_gbnf(chars[0], '9')
  }
  let d = chars[0]
  let tail = chars_slice_string(chars, 1, k)
  if d == '9' {
    "\"9\" " + gen_ge_fixed_len(tail)
  } else if all_digits_equal(tail, '0') {
    digit_range_gbnf(d, '9') + " " + digits_repeat_gbnf(k - 1)
  } else {
    "(\"" +
    d.to_string() +
    "\" " +
    gen_ge_fixed_len(tail) +
    " | " +
    digit_range_gbnf(next_digit_char(d), '9') +
    " " +
    digits_repeat_gbnf(k - 1) +
    ")"
  }
}

///|
fn gen_le_fixed_len(s : String) -> String {
  let chars = string_to_chars(s)
  let k = chars.length()
  if k == 0 {
    return ""
  }
  if all_digits_equal(s, '9') {
    return digits_repeat_gbnf(k)
  }
  if k == 1 {
    return digit_range_gbnf('0', chars[0])
  }
  let d = chars[0]
  let tail = chars_slice_string(chars, 1, k)
  if d == '0' {
    "\"0\" " + gen_le_fixed_len(tail)
  } else if all_digits_equal(tail, '9') {
    digit_range_gbnf('0', d) + " " + digits_repeat_gbnf(k - 1)
  } else {
    "(" +
    digit_range_gbnf('0', prev_digit_char(d)) +
    " " +
    digits_repeat_gbnf(k - 1) +
    " | \"" +
    d.to_string() +
    "\" " +
    gen_le_fixed_len(tail) +
    ")"
  }
}

///|
fn gen_same_len_range(lo_s : String, hi_s : String) -> String {
  if lo_s == hi_s {
    return "\"\{lo_s}\""
  }
  let lo_c = string_to_chars(lo_s)
  let hi_c = string_to_chars(hi_s)
  let len = lo_c.length()
  let mut p = 0
  while p < len && lo_c[p] == hi_c[p] {
    p += 1
  }
  let prefix = chars_slice_string(lo_c, 0, p)
  let a = lo_c[p]
  let b = hi_c[p]
  let rem = len - p - 1
  let core = if rem == 0 {
    digit_range_gbnf(a, b)
  } else {
    let lo_tail = chars_slice_string(lo_c, p + 1, len)
    let hi_tail = chars_slice_string(hi_c, p + 1, len)
    let lo_zeros = all_digits_equal(lo_tail, '0')
    let hi_nines = all_digits_equal(hi_tail, '9')
    let branches : Array[String] = []
    if !lo_zeros {
      branches.push("\"\{a}\" " + gen_ge_fixed_len(lo_tail))
    }
    let mid_a = if lo_zeros { a } else { next_digit_char(a) }
    let mid_b = if hi_nines { b } else { prev_digit_char(b) }
    if mid_a <= mid_b {
      branches.push(
        digit_range_gbnf(mid_a, mid_b) + " " + digits_repeat_gbnf(rem),
      )
    }
    if !hi_nines {
      branches.push("\"\{b}\" " + gen_le_fixed_len(hi_tail))
    }
    if branches.length() == 1 {
      branches[0]
    } else {
      let buf = StringBuilder()
      if prefix.length() > 0 {
        buf.write_char('(')
      }
      for i = 0; i < branches.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(" | ")
        }
        buf.write_string(branches[i])
      }
      if prefix.length() > 0 {
        buf.write_char(')')
      }
      buf.to_string()
    }
  }
  if prefix.length() > 0 {
    "\"\{prefix}\" \{core}"
  } else {
    core
  }
}

///|
fn is_pow10_str(s : String) -> Bool {
  let chars = string_to_chars(s)
  if chars.length() == 0 || chars[0] != '1' {
    return false
  }
  for i = 1; i < chars.length(); i = i + 1 {
    if chars[i] != '0' {
      return false
    }
  }
  true
}

///|
fn uint_range_gbnf(lo : UInt64, hi : UInt64?) -> String {
  let lo_s = lo.to_string()
  let len_lo = lo_s.length()
  match hi {
    None =>
      if is_pow10_str(lo_s) {
        if len_lo == 1 {
          "[1-9] [0-9]*"
        } else {
          "[1-9] [0-9]" + format_quant(len_lo - 1, None)
        }
      } else {
        let lower_part = gen_same_len_range(lo_s, repeat_char_str('9', len_lo))
        let tail_part = "[1-9] [0-9]" + format_quant(len_lo, None)
        "\{lower_part} | \{tail_part}"
      }
    Some(hi_u) => {
      let hi_s = hi_u.to_string()
      let len_hi = hi_s.length()
      if len_lo == len_hi {
        return gen_same_len_range(lo_s, hi_s)
      }
      let parts : Array[String] = []
      let lo_is_pow10 = is_pow10_str(lo_s)
      let hi_is_nines = all_digits_equal(hi_s, '9')
      if !lo_is_pow10 {
        parts.push(gen_same_len_range(lo_s, repeat_char_str('9', len_lo)))
      }
      let mid_min_len = if lo_is_pow10 { len_lo } else { len_lo + 1 }
      let mid_max_len = if hi_is_nines { len_hi } else { len_hi - 1 }
      if mid_min_len <= mid_max_len {
        let min_tail = mid_min_len - 1
        let max_tail = mid_max_len - 1
        if max_tail == 0 {
          parts.push("[1-9]")
        } else {
          parts.push("[1-9] [0-9]" + format_quant(min_tail, Some(max_tail)))
        }
      }
      if !hi_is_nines {
        parts.push(
          gen_same_len_range("1" + repeat_char_str('0', len_hi - 1), hi_s),
        )
      }
      if parts.length() == 1 {
        parts[0]
      } else {
        let buf = StringBuilder()
        for i = 0; i < parts.length(); i = i + 1 {
          if i > 0 {
            buf.write_string(" | ")
          }
          buf.write_string(parts[i])
        }
        buf.to_string()
      }
    }
  }
}

///|
fn SchemaCompiler::compile_integer(
  self : SchemaCompiler,
  obj : Map[String, Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  let mut min_incl : Int64? = None
  let mut min_excl : Int64? = None
  let mut max_incl : Int64? = None
  let mut max_excl : Int64? = None
  // Draft-04 boolean exclusiveMinimum / exclusiveMaximum support
  let draft4_ex_min = match obj.get("exclusiveMinimum") {
    Some(True) => true
    Some(False) => false
    _ => false
  }
  let draft4_ex_max = match obj.get("exclusiveMaximum") {
    Some(True) => true
    Some(False) => false
    _ => false
  }
  match obj.get("minimum") {
    None => ()
    Some(Number(n, repr~)) =>
      match json_number_to_int_bound(n, repr, true, draft4_ex_min, "minimum") {
        Ok(v) => min_incl = Some(v)
        Err(e) => return Err(e)
      }
    Some(_) => return Err(UnsupportedSchema("'minimum' must be a number"))
  }
  match obj.get("exclusiveMinimum") {
    None | Some(True) | Some(False) => ()
    Some(Number(n, repr~)) =>
      match json_number_to_int_bound(n, repr, true, true, "exclusiveMinimum") {
        Ok(v) => min_excl = Some(v)
        Err(e) => return Err(e)
      }
    Some(_) =>
      return Err(
        UnsupportedSchema("'exclusiveMinimum' must be a number or boolean"),
      )
  }
  match obj.get("maximum") {
    None => ()
    Some(Number(n, repr~)) =>
      match json_number_to_int_bound(n, repr, false, draft4_ex_max, "maximum") {
        Ok(v) => max_incl = Some(v)
        Err(e) => return Err(e)
      }
    Some(_) => return Err(UnsupportedSchema("'maximum' must be a number"))
  }
  match obj.get("exclusiveMaximum") {
    None | Some(True) | Some(False) => ()
    Some(Number(n, repr~)) =>
      match json_number_to_int_bound(n, repr, false, true, "exclusiveMaximum") {
        Ok(v) => max_excl = Some(v)
        Err(e) => return Err(e)
      }
    Some(_) =>
      return Err(
        UnsupportedSchema("'exclusiveMaximum' must be a number or boolean"),
      )
  }
  let eff_min = max_i64_opt(min_incl, min_excl)
  let eff_max = min_i64_opt(max_incl, max_excl)
  match (eff_min, eff_max) {
    (None, None) => {
      self.need_integer()
      return Ok("integer")
    }
    (Some(lo), Some(hi)) if lo > hi =>
      return Err(
        UnsupportedSchema("unsatisfiable integer range: min \{lo} > max \{hi}"),
      )
    _ => ()
  }
  self.need_ws()
  let branches : Array[String] = []
  let has_neg = match eff_min {
    None => true
    Some(lo) => lo < 0L
  }
  if has_neg {
    let mag_hi : UInt64? = match eff_min {
      Some(lo) if lo < 0L => Some(abs_u64(lo))
      _ => None
    }
    let mag_lo : UInt64 = match eff_max {
      Some(hi) if hi < 0L => abs_u64(hi)
      _ => 1UL
    }
    let mag_expr = uint_range_gbnf(mag_lo, mag_hi)
    if mag_expr.contains("|") {
      branches.push("\"-\" (\{mag_expr})")
    } else {
      branches.push("\"-\" \{mag_expr}")
    }
  }
  let has_zero = match (eff_min, eff_max) {
    (Some(lo), Some(hi)) => lo <= 0L && hi >= 0L
    (Some(lo), None) => lo <= 0L
    (None, Some(hi)) => hi >= 0L
    (None, None) => true
  }
  if has_zero {
    branches.push("\"0\"")
  }
  let has_pos = match eff_max {
    None => true
    Some(hi) => hi > 0L
  }
  if has_pos {
    let pos_lo : UInt64 = match eff_min {
      Some(lo) if lo > 0L => lo.reinterpret_as_uint64()
      _ => 1UL
    }
    let pos_hi : UInt64? = match eff_max {
      Some(hi) if hi > 0L => Some(hi.reinterpret_as_uint64())
      _ => None
    }
    branches.push(uint_range_gbnf(pos_lo, pos_hi))
  }
  let body = if branches.length() == 1 {
    if branches[0].contains("|") {
      "(\{branches[0]}) ws"
    } else {
      "\{branches[0]} ws"
    }
  } else {
    let buf = StringBuilder()
    buf.write_char('(')
    for i = 0; i < branches.length(); i = i + 1 {
      if i > 0 {
        buf.write_string(" | ")
      }
      buf.write_string(branches[i])
    }
    buf.write_string(") ws")
    buf.to_string()
  }
  let rule_name = self.fresh_name("\{name_hint}-int")
  let _ = self.add_rule(rule_name, body)
  Ok(rule_name)
}

///|
#derive(Eq)
priv enum JsonKeyAtom {
  Plain(Int32)
  Esc(Char)
  Hex4(Int32)
}

///|
priv struct KeyTrieNode {
  mut is_terminal : Bool
  children : Array[(JsonKeyAtom, KeyTrieNode)]
}

///|
fn KeyTrieNode::new() -> KeyTrieNode {
  { is_terminal: false, children: [], }
}

///|
fn string_to_key_atoms(key : String) -> Array[JsonKeyAtom] {
  let atoms : Array[JsonKeyAtom] = []
  for c in key {
    let cp = c.to_int()
    if c == '"' {
      atoms.push(Esc('"'))
    } else if c == '\\' {
      atoms.push(Esc('\\'))
    } else if cp == 0x08 {
      atoms.push(Esc('b'))
    } else if cp == 0x0C {
      atoms.push(Esc('f'))
    } else if cp == 0x0A {
      atoms.push(Esc('n'))
    } else if cp == 0x0D {
      atoms.push(Esc('r'))
    } else if cp == 0x09 {
      atoms.push(Esc('t'))
    } else if cp < 0x20 || cp == 0x7F {
      atoms.push(Hex4(cp))
    } else {
      atoms.push(Plain(cp))
    }
  }
  atoms
}

///|
fn insert_key_trie(root : KeyTrieNode, atoms : Array[JsonKeyAtom]) -> Unit {
  let mut cur = root
  for atom in atoms {
    let mut found : KeyTrieNode? = None
    for pair in cur.children {
      if pair.0 == atom {
        found = Some(pair.1)
        break
      }
    }
    match found {
      Some(next) => cur = next
      None => {
        let next = KeyTrieNode::new()
        cur.children.push((atom, next))
        cur = next
      }
    }
  }
  cur.is_terminal = true
}

///|
fn key_atom_gbnf(atom : JsonKeyAtom) -> String {
  match atom {
    Plain(cp) => gbnf_quote_literal(cp.unsafe_to_char().to_string())
    Esc(ch) => gbnf_quote_literal("\\" + ch.to_string())
    Hex4(cp) => {
      let n3 = (cp >> 12) & 0xF
      let n2 = (cp >> 8) & 0xF
      let n1 = (cp >> 4) & 0xF
      let n0 = cp & 0xF
      Expr::Seq([
        Expr::Literal([92, 117]),
        nibbles_to_hex_expr([n3]),
        nibbles_to_hex_expr([n2]),
        nibbles_to_hex_expr([n1]),
        nibbles_to_hex_expr([n0]),
      ]).to_gbnf()
    }
  }
}

///|
fn trie_other_char_gbnf(children : Array[(JsonKeyAtom, KeyTrieNode)]) -> String {
  let excl_unesc : Array[CharRange] = [
    { start: 0x00, end: 0x1F, },
    { start: 0x22, end: 0x22, },
    { start: 0x5C, end: 0x5C, },
    { start: 0x7F, end: 0x7F, },
  ]
  let excl_esc : Array[Char] = []
  let excl_hex4 : Array[CharRange] = []
  for pair in children {
    match pair.0 {
      Plain(cp) => excl_unesc.push({ start: cp, end: cp, })
      Esc(ch) => excl_esc.push(ch)
      Hex4(cp) => excl_hex4.push({ start: cp, end: cp, })
    }
  }
  let unesc_cls = Expr::CharClass(normalize_ranges(excl_unesc), true)
  let short_candidates : Array[Char] = ['"', '\\', 'b', 'f', 'n', 'r', 't', '/']
  let short_ranges : Array[CharRange] = []
  for c in short_candidates {
    if !excl_esc.contains(c) {
      let cp = c.to_int()
      short_ranges.push({ start: cp, end: cp, })
    }
  }
  let esc_subs : Array[Expr] = []
  let norm_short = normalize_ranges(short_ranges)
  if norm_short.length() == 1 && norm_short[0].start == norm_short[0].end {
    esc_subs.push(Expr::Literal([norm_short[0].start]))
  } else if norm_short.length() > 0 {
    esc_subs.push(Expr::CharClass(norm_short, false))
  }
  if excl_hex4.length() == 0 {
    esc_subs.push(
      Expr::Seq([
        Expr::Literal([117]),
        Expr::Repeat(hex_digit_class(), 4, Some(4)),
      ]),
    )
  } else {
    let allowed_bmp = ranges_intersect(complement_ranges(excl_hex4), [
      { start: 0, end: 0xFFFF, },
    ])
    match build_bmp_hex_trie(allowed_bmp, 0, 0) {
      Some(trie) => esc_subs.push(Expr::Seq([Expr::Literal([117]), trie]))
      None => ()
    }
  }
  let esc_expr = if esc_subs.length() == 1 {
    Expr::Seq([Expr::Literal([92]), esc_subs[0]])
  } else {
    Expr::Seq([Expr::Literal([92]), Expr::Alt(esc_subs)])
  }
  Expr::Alt([unesc_cls, esc_expr]).to_gbnf()
}

///|
fn SchemaCompiler::compile_key_trie_node(
  self : SchemaCompiler,
  node : KeyTrieNode,
  name_hint : String,
) -> String {
  self.need_char()
  if node.is_terminal && node.children.length() == 0 {
    return "char+"
  }
  let other_char = trie_other_char_gbnf(node.children)
  let branches : Array[String] = ["(\{other_char}) char*"]
  for pair in node.children {
    let atom_gbnf = key_atom_gbnf(pair.0)
    let child = pair.1
    if child.is_terminal && child.children.length() == 0 {
      branches.push("\{atom_gbnf} char+")
    } else {
      let child_ref = self.compile_key_trie_node(child, name_hint)
      branches.push("\{atom_gbnf} \{child_ref}")
    }
  }
  let buf = StringBuilder()
  for i = 0; i < branches.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(" | ")
    }
    buf.write_string(branches[i])
  }
  let body = if node.is_terminal {
    buf.to_string()
  } else {
    "(\{buf.to_string()})?"
  }
  let rule_name = self.fresh_name(name_hint)
  self.add_rule(rule_name, body)
}

///|
fn SchemaCompiler::build_additional_key_rule(
  self : SchemaCompiler,
  declared_keys : Array[String],
  name_hint : String,
) -> String {
  self.need_ws()
  if declared_keys.length() == 0 {
    self.need_string()
    return "string"
  }
  let root = KeyTrieNode::new()
  for k in declared_keys {
    insert_key_trie(root, string_to_key_atoms(k))
  }
  let body_rule = self.compile_key_trie_node(root, "\{name_hint}-addk-trie")
  let key_rule = self.fresh_name("\{name_hint}-addk")
  let _ = self.add_rule(key_rule, "\"\\\"\" \{body_rule} \"\\\"\" ws")
  key_rule
}

///|
priv enum AddPropSpec {
  AllowAll
  Disallow
  WithSchema(String)
}

///|
fn SchemaCompiler::compile_object(
  self : SchemaCompiler,
  obj : Map[String, Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  self.need_ws()
  let props : Map[String, Json] = match obj.get("properties") {
    None => Map([])
    Some(Object(p)) => p
    Some(_) =>
      return Err(UnsupportedSchema("'properties' must be a JSON object"))
  }
  let req_set : Map[String, Bool] = Map([])
  let req_order : Array[String] = []
  match obj.get("required") {
    None => ()
    Some(Array(req_arr)) =>
      for item in req_arr {
        match item {
          String(k) =>
            if !req_set.contains(k) {
              req_set[k] = true
              req_order.push(k)
            }
          _ =>
            return Err(UnsupportedSchema("'required' entries must be strings"))
        }
      }
    Some(_) => return Err(UnsupportedSchema("'required' must be an array"))
  }
  let add_prop = match obj.get("additionalProperties") {
    None | Some(True) => AllowAll
    Some(False) => Disallow
    Some(Object(_)) => {
      let ap_schema = obj.get("additionalProperties").unwrap_or(Json::null())
      match self.compile_node(ap_schema, "\{name_hint}-addprop") {
        Ok(r) => WithSchema(r)
        Err(e) => return Err(e)
      }
    }
    Some(_) =>
      return Err(
        UnsupportedSchema(
          "'additionalProperties' must be a boolean or schema object",
        ),
      )
  }
  let prop_keys : Array[String] = []
  props.each(fn(k, _) { prop_keys.push(k) })
  if prop_keys.length() == 0 && req_order.length() == 0 {
    match add_prop {
      AllowAll => {
        self.need_generic_value()
        return Ok("object")
      }
      Disallow => {
        let rule_name = self.fresh_name(name_hint)
        let _ = self.add_rule(rule_name, "\"{\" ws \"}\" ws")
        return Ok(rule_name)
      }
      WithSchema(ap_val) => {
        self.need_string()
        let kv_name = self.fresh_name("\{name_hint}-add-kv")
        let _ = self.add_rule(kv_name, "string \":\" ws \{ap_val}")
        let rule_name = self.fresh_name(name_hint)
        let _ = self.add_rule(
          rule_name,
          "\"{\" ws (\{kv_name} (\",\" ws \{kv_name})*)? \"}\" ws",
        )
        return Ok(rule_name)
      }
    }
  }
  let declared_keys : Array[String] = []
  let req_kv_rules : Array[String] = []
  let opt_kv_rules : Array[String] = []
  for k in prop_keys {
    declared_keys.push(k)
    let sub_schema = props.get(k).unwrap_or(Json::null())
    let val_expr = match self.compile_node(sub_schema, "\{name_hint}-\{k}") {
      Ok(e) => e
      Err(err) => return Err(err)
    }
    let key_lit = gbnf_quote_literal(Json::string(k).stringify())
    let kv_name = self.fresh_name("\{name_hint}-\{k}-kv")
    let _ = self.add_rule(kv_name, "\{key_lit} ws \":\" ws \{val_expr}")
    if req_set.contains(k) {
      req_kv_rules.push(kv_name)
    } else {
      opt_kv_rules.push(kv_name)
    }
  }
  // Required keys not declared in `properties`
  for k in req_order {
    if !props.contains(k) {
      match add_prop {
        Disallow =>
          return Err(
            UnsupportedSchema(
              "required property '\{k}' cannot exist with additionalProperties: false",
            ),
          )
        AllowAll => {
          declared_keys.push(k)
          self.need_generic_value()
          let key_lit = gbnf_quote_literal(Json::string(k).stringify())
          let kv_name = self.fresh_name("\{name_hint}-\{k}-kv")
          let _ = self.add_rule(kv_name, "\{key_lit} ws \":\" ws value")
          req_kv_rules.push(kv_name)
        }
        WithSchema(ap_val) => {
          declared_keys.push(k)
          let key_lit = gbnf_quote_literal(Json::string(k).stringify())
          let kv_name = self.fresh_name("\{name_hint}-\{k}-kv")
          let _ = self.add_rule(kv_name, "\{key_lit} ws \":\" ws \{ap_val}")
          req_kv_rules.push(kv_name)
        }
      }
    }
  }
  let add_kv_opt : String? = match add_prop {
    Disallow => None
    AllowAll => {
      self.need_generic_value()
      let key_rule = self.build_additional_key_rule(declared_keys, name_hint)
      let kv_rule = self.fresh_name("\{name_hint}-add-kv")
      let _ = self.add_rule(kv_rule, "\{key_rule} \":\" ws value")
      Some(kv_rule)
    }
    WithSchema(ap_val) => {
      let key_rule = self.build_additional_key_rule(declared_keys, name_hint)
      let kv_rule = self.fresh_name("\{name_hint}-add-kv")
      let _ = self.add_rule(kv_rule, "\{key_rule} \":\" ws \{ap_val}")
      Some(kv_rule)
    }
  }
  let buf = StringBuilder()
  buf.write_string("\"{\" ws ")
  match add_kv_opt {
    None =>
      if req_kv_rules.length() == 0 && opt_kv_rules.length() == 0 {
        let rule_name = self.fresh_name(name_hint)
        let _ = self.add_rule(rule_name, "\"{\" ws \"}\" ws")
        return Ok(rule_name)
      } else if req_kv_rules.length() > 0 {
        for i = 0; i < req_kv_rules.length(); i = i + 1 {
          if i > 0 {
            buf.write_string(" \",\" ws ")
          }
          buf.write_string(req_kv_rules[i])
        }
        for opt in opt_kv_rules {
          buf.write_string(" (\",\" ws \{opt})?")
        }
      } else {
        let mut tail_rule = opt_kv_rules[opt_kv_rules.length() - 1]
        for i = opt_kv_rules.length() - 2; i >= 0; i = i - 1 {
          let cur = opt_kv_rules[i]
          let chain_name = self.fresh_name("\{name_hint}-opt")
          let _ = self.add_rule(
            chain_name,
            "\{cur} (\",\" ws \{tail_rule})? | \{tail_rule}",
          )
          tail_rule = chain_name
        }
        buf.write_string("(\{tail_rule})?")
      }
    Some(add_kv) =>
      if req_kv_rules.length() > 0 {
        for i = 0; i < req_kv_rules.length(); i = i + 1 {
          if i > 0 {
            buf.write_string(" \",\" ws ")
          }
          buf.write_string(req_kv_rules[i])
        }
        for opt in opt_kv_rules {
          buf.write_string(" (\",\" ws \{opt})?")
        }
        buf.write_string(" (\",\" ws \{add_kv})*")
      } else if opt_kv_rules.length() == 0 {
        buf.write_string("(\{add_kv} (\",\" ws \{add_kv})*)?")
      } else {
        let add_chain = self.fresh_name("\{name_hint}-add-chain")
        let _ = self.add_rule(add_chain, "\{add_kv} (\",\" ws \{add_kv})*")
        let mut tail_rule = add_chain
        for i = opt_kv_rules.length() - 1; i >= 0; i = i - 1 {
          let cur = opt_kv_rules[i]
          let chain_name = self.fresh_name("\{name_hint}-opt")
          let _ = self.add_rule(
            chain_name,
            "\{cur} (\",\" ws \{tail_rule})? | \{tail_rule}",
          )
          tail_rule = chain_name
        }
        buf.write_string("(\{tail_rule})?")
      }
  }
  buf.write_string(" \"}\" ws")
  let rule_name = self.fresh_name(name_hint)
  let _ = self.add_rule(rule_name, buf.to_string())
  Ok(rule_name)
}

///|
fn SchemaCompiler::compile_array(
  self : SchemaCompiler,
  obj : Map[String, Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  self.need_ws()
  let item_expr = match obj.get("items") {
    Some(item_schema) =>
      match self.compile_node(item_schema, "\{name_hint}-item") {
        Ok(e) => e
        Err(err) => return Err(err)
      }
    None => {
      self.need_generic_value()
      "value"
    }
  }
  let min_items = match parse_non_neg_int_opt(obj, "minItems") {
    Ok(v) => v.unwrap_or(0)
    Err(e) => return Err(e)
  }
  let max_items = match parse_non_neg_int_opt(obj, "maxItems") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match max_items {
    Some(hi) if hi < min_items =>
      return Err(UnsupportedSchema("maxItems cannot be smaller than minItems"))
    _ => ()
  }
  let body = match (min_items, max_items) {
    (0, Some(0)) => "\"[\" ws \"]\" ws"
    (0, None) => "\"[\" ws (\{item_expr} (\",\" ws \{item_expr})*)? \"]\" ws"
    (0, Some(1)) => "\"[\" ws (\{item_expr})? \"]\" ws"
    (0, Some(hi)) => {
      let tail_q = format_quant(0, Some(hi - 1))
      "\"[\" ws (\{item_expr} (\",\" ws \{item_expr})\{tail_q})? \"]\" ws"
    }
    (1, Some(1)) => "\"[\" ws \{item_expr} \"]\" ws"
    (lo, None) => {
      let tail_q = format_quant(lo - 1, None)
      "\"[\" ws \{item_expr} (\",\" ws \{item_expr})\{tail_q} \"]\" ws"
    }
    (lo, Some(hi)) => {
      let tail_q = format_quant(lo - 1, Some(hi - 1))
      "\"[\" ws \{item_expr} (\",\" ws \{item_expr})\{tail_q} \"]\" ws"
    }
  }
  let rule_name = self.fresh_name(name_hint)
  let _ = self.add_rule(rule_name, body)
  Ok(rule_name)
}

///|
fn split_pointer(ptr : String) -> Array[String] {
  let parts : Array[String] = []
  let buf = StringBuilder()
  let mut idx = 0
  for c in ptr {
    if idx < 2 {
      idx += 1
      continue
    }
    if c == '/' {
      parts.push(buf.to_string())
      buf.reset()
    } else {
      buf.write_char(c)
    }
    idx += 1
  }
  parts.push(buf.to_string())
  parts
}

///|
fn resolve_json_pointer(
  root : Json,
  ref_str : String,
) -> Result[Json, SchemaError] {
  if ref_str == "#" {
    return Ok(root)
  }
  if !ref_str.has_prefix("#/") {
    return Err(
      InvalidRef("only internal '#/' $ref pointers are supported: \{ref_str}"),
    )
  }
  let segments = split_pointer(ref_str)
  let mut cur = root
  for seg in segments {
    match cur {
      Object(m) =>
        match m.get(seg) {
          Some(next) => cur = next
          None =>
            return Err(InvalidRef("segment '\{seg}' not found in \{ref_str}"))
        }
      _ => return Err(InvalidRef("cannot traverse '\{seg}' in \{ref_str}"))
    }
  }
  Ok(cur)
}

///|
fn SchemaCompiler::compile_ref(
  self : SchemaCompiler,
  ref_str : String,
) -> Result[String, SchemaError] {
  match self.ref_rules.get(ref_str) {
    Some(existing_rule) => return Ok(existing_rule)
    None => ()
  }
  let target = match resolve_json_pointer(self.root_doc, ref_str) {
    Ok(node) => node
    Err(e) => return Err(e)
  }
  // Reserve a deterministic rule name BEFORE recursing so self-referential schemas work!
  let segs = split_pointer(ref_str)
  let hint = if segs.length() > 0 { segs[segs.length() - 1] } else { "ref" }
  let rule_name = self.fresh_name("ref-\{hint}")
  let _ = self.add_rule(rule_name, "")
  self.ref_rules[ref_str] = rule_name
  let expr = match self.compile_node(target, hint) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let _ = self.add_rule(rule_name, expr)
  Ok(rule_name)
}

///|
fn is_annotation_keyword(k : String) -> Bool {
  k == "$schema" ||
  k == "$id" ||
  k == "$defs" ||
  k == "definitions" ||
  k == "title" ||
  k == "description" ||
  k == "default" ||
  k == "examples" ||
  k == "$comment" ||
  k == "readOnly" ||
  k == "writeOnly" ||
  k == "deprecated"
}

///|
priv struct AllOfBranch {
  obj : Map[String, Json]
  is_outer : Bool
}

///|
fn SchemaCompiler::flatten_allof(
  self : SchemaCompiler,
  node : Json,
  visiting_refs : Map[String, Bool],
  out_branches : Array[AllOfBranch],
  is_outer : Bool,
) -> Result[Unit, SchemaError] {
  match node {
    True => return Ok(())
    False =>
      return Err(UnsupportedSchema("schema contains 'false' (unsatisfiable)"))
    Object(m) => {
      match reject_unsupported_keywords(m) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      match m.get("$ref") {
        Some(String(ref_str)) => {
          if visiting_refs.contains(ref_str) {
            return Err(InvalidRef("cyclic $ref in allOf: \{ref_str}"))
          }
          let target = match resolve_json_pointer(self.root_doc, ref_str) {
            Ok(t) => t
            Err(e) => return Err(e)
          }
          visiting_refs[ref_str] = true
          match self.flatten_allof(target, visiting_refs, out_branches, false) {
            Ok(_) => ()
            Err(e) => {
              visiting_refs.remove(ref_str)
              return Err(e)
            }
          }
          visiting_refs.remove(ref_str)
        }
        Some(_) => return Err(InvalidRef("$ref must be a string"))
        None => ()
      }
      match m.get("allOf") {
        Some(Array(arr)) =>
          for sub in arr {
            match self.flatten_allof(sub, visiting_refs, out_branches, false) {
              Ok(_) => ()
              Err(e) => return Err(e)
            }
          }
        Some(_) => return Err(UnsupportedSchema("'allOf' must be an array"))
        None => ()
      }
      let sibling : Map[String, Json] = Map([])
      m.each(fn(k, v) {
        if k != "$ref" && k != "allOf" && !is_annotation_keyword(k) {
          sibling[k] = v
        }
      })
      if !sibling.is_empty() {
        out_branches.push({ obj: sibling, is_outer, })
      }
      Ok(())
    }
    _ => Err(UnsupportedSchema("JSON Schema node must be a JSON object"))
  }
}

///|
let type_bit_str : Int32 = 1

///|
let type_bit_bool : Int32 = 2

///|
let type_bit_null : Int32 = 4

///|
let type_bit_obj : Int32 = 8

///|
let type_bit_arr : Int32 = 16

///|
let type_bit_int : Int32 = 32

///|
let type_bit_frac : Int32 = 64

///|
let type_bit_all : Int32 = 127

///|
fn type_name_mask(t : String) -> Result[Int32, SchemaError] {
  match t {
    "string" => Ok(type_bit_str)
    "boolean" => Ok(type_bit_bool)
    "null" => Ok(type_bit_null)
    "object" => Ok(type_bit_obj)
    "array" => Ok(type_bit_arr)
    "integer" => Ok(type_bit_int)
    "number" => Ok(type_bit_int | type_bit_frac)
    _ => Err(UnsupportedSchema("unsupported schema type: \{t}"))
  }
}

///|
fn parse_type_mask(val : Json) -> Result[Int32, SchemaError] {
  match val {
    String(t) => type_name_mask(t)
    Array(arr) => {
      if arr.length() == 0 {
        return Err(UnsupportedSchema("type array cannot be empty"))
      }
      let mut mask : Int32 = 0
      for item in arr {
        match item {
          String(t) =>
            match type_name_mask(t) {
              Ok(b) => mask = mask | b
              Err(e) => return Err(e)
            }
          _ =>
            return Err(
              UnsupportedSchema("entries in type array must be strings"),
            )
        }
      }
      Ok(mask)
    }
    _ => Err(UnsupportedSchema("unsupported schema type: \{val.stringify()}"))
  }
}

///|
fn mask_to_type_json(mask : Int32) -> Json? {
  if mask == type_bit_all {
    return None
  }
  let names : Array[String] = []
  if (mask & type_bit_str) != 0 {
    names.push("string")
  }
  if (mask & type_bit_bool) != 0 {
    names.push("boolean")
  }
  if (mask & type_bit_null) != 0 {
    names.push("null")
  }
  if (mask & type_bit_obj) != 0 {
    names.push("object")
  }
  if (mask & type_bit_arr) != 0 {
    names.push("array")
  }
  if (mask & type_bit_int) != 0 && (mask & type_bit_frac) != 0 {
    names.push("number")
  } else if (mask & type_bit_int) != 0 {
    names.push("integer")
  } else if (mask & type_bit_frac) != 0 {
    names.push("number")
  }
  if names.length() == 1 {
    Some(Json::string(names[0]))
  } else {
    let arr : Array[Json] = []
    for n in names {
      arr.push(Json::string(n))
    }
    Some(Json::array(arr))
  }
}

///|
priv struct NumBound {
  val : Double
  repr : String?
  excl : Bool
}

///|
fn num_bound_int64(b : NumBound) -> Int64? {
  match b.repr {
    Some(r) => parse_exact_int64_str(r)
    None => None
  }
}

///|
fn cmp_i64_vs_double(ia : Int64, d : Double) -> Int32 {
  if d < -9223372036854775808.0 {
    return 1
  }
  if d >= 9223372036854775808.0 {
    return -1
  }
  if d.floor() == d {
    let ib = d.to_int64()
    if ia < ib {
      -1
    } else if ia > ib {
      1
    } else {
      0
    }
  } else {
    let da = ia.to_double()
    if da < d {
      -1
    } else if da > d {
      1
    } else {
      0
    }
  }
}

///|
fn cmp_num_bound(a : NumBound, b : NumBound) -> Int32 {
  match (num_bound_int64(a), num_bound_int64(b)) {
    (Some(ia), Some(ib)) => if ia < ib { -1 } else if ia > ib { 1 } else { 0 }
    (Some(ia), None) => cmp_i64_vs_double(ia, b.val)
    (None, Some(ib)) => -cmp_i64_vs_double(ib, a.val)
    (None, None) =>
      if a.val < b.val {
        -1
      } else if a.val > b.val {
        1
      } else {
        0
      }
  }
}

///|
fn tighten_lower(cur : NumBound?, next : NumBound) -> NumBound {
  match cur {
    None => next
    Some(c) => {
      let cmp = cmp_num_bound(next, c)
      if cmp > 0 {
        next
      } else if cmp < 0 {
        c
      } else {
        let repr = match c.repr {
          Some(_) => c.repr
          None => next.repr
        }
        { val: c.val, repr, excl: c.excl || next.excl, }
      }
    }
  }
}

///|
fn tighten_upper(cur : NumBound?, next : NumBound) -> NumBound {
  match cur {
    None => next
    Some(c) => {
      let cmp = cmp_num_bound(next, c)
      if cmp < 0 {
        next
      } else if cmp > 0 {
        c
      } else {
        let repr = match c.repr {
          Some(_) => c.repr
          None => next.repr
        }
        { val: c.val, repr, excl: c.excl || next.excl, }
      }
    }
  }
}

///|
fn json_type_matches_mask(val : Json, mask : Int32) -> Bool {
  match val {
    String(_) => (mask & type_bit_str) != 0
    True | False => (mask & type_bit_bool) != 0
    Null => (mask & type_bit_null) != 0
    Object(_) => (mask & type_bit_obj) != 0
    Array(_) => (mask & type_bit_arr) != 0
    Number(n, ..) =>
      if n.floor() == n {
        (mask & type_bit_int) != 0
      } else {
        (mask & type_bit_frac) != 0
      }
  }
}

///|
fn json_struct_eq(a : Json, b : Json) -> Bool {
  match (a, b) {
    (Null, Null) | (True, True) | (False, False) => true
    (String(sa), String(sb)) => sa == sb
    (Number(na, repr=ra), Number(nb, repr=rb)) => {
      let ba : NumBound = { val: na, repr: ra, excl: false, }
      let bb : NumBound = { val: nb, repr: rb, excl: false, }
      cmp_num_bound(ba, bb) == 0
    }
    (Array(aa), Array(ab)) => {
      if aa.length() != ab.length() {
        return false
      }
      for i = 0; i < aa.length(); i = i + 1 {
        if !json_struct_eq(aa[i], ab[i]) {
          return false
        }
      }
      true
    }
    (Object(ma), Object(mb)) => {
      if ma.length() != mb.length() {
        return false
      }
      let mut ok = true
      ma.each(fn(k, va) {
        if ok {
          match mb.get(k) {
            Some(vb) => if !json_struct_eq(va, vb) { ok = false }
            None => ok = false
          }
        }
      })
      ok
    }
    _ => false
  }
}

///|
fn json_array_contains_struct(arr : Array[Json], target : Json) -> Bool {
  for item in arr {
    if json_struct_eq(item, target) {
      return true
    }
  }
  false
}

///|
fn validate_json_against_schema(
  val : Json,
  schema : Json,
  root_doc : Json,
  visiting : Map[String, Bool],
  depth : Int32,
) -> Result[Bool, SchemaError] {
  if depth > 128 {
    return Err(UnsupportedSchema("schema nesting too deep"))
  }
  let m = match schema {
    True => return Ok(true)
    False => return Ok(false)
    Object(obj) => obj
    _ => return Err(UnsupportedSchema("JSON Schema node must be a JSON object"))
  }
  match reject_unsupported_keywords(m) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match m.get("$ref") {
    Some(String(ref_str)) => {
      if visiting.contains(ref_str) {
        return Err(InvalidRef("cyclic $ref in allOf: \{ref_str}"))
      }
      let target = match resolve_json_pointer(root_doc, ref_str) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
      visiting[ref_str] = true
      let ok = match
        validate_json_against_schema(val, target, root_doc, visiting, depth + 1) {
        Ok(res) => {
          visiting.remove(ref_str)
          res
        }
        Err(e) => {
          visiting.remove(ref_str)
          return Err(e)
        }
      }
      if !ok {
        return Ok(false)
      }
    }
    Some(_) => return Err(InvalidRef("$ref must be a string"))
    None => ()
  }
  match m.get("allOf") {
    Some(Array(branches)) =>
      for sub in branches {
        match
          validate_json_against_schema(val, sub, root_doc, visiting, depth + 1) {
          Ok(true) => ()
          Ok(false) => return Ok(false)
          Err(e) => return Err(e)
        }
      }
    Some(_) => return Err(UnsupportedSchema("'allOf' must be an array"))
    None => ()
  }
  match m.get("const") {
    Some(c) => if !json_struct_eq(val, c) { return Ok(false) }
    None => ()
  }
  match m.get("enum") {
    Some(Array(vals)) => {
      if vals.length() == 0 {
        return Err(UnsupportedSchema("enum cannot be empty"))
      }
      if !json_array_contains_struct(vals, val) {
        return Ok(false)
      }
    }
    Some(_) => return Err(UnsupportedSchema("'enum' must be an array"))
    None => ()
  }
  match m.get("anyOf") {
    Some(Array(variants)) => {
      if variants.length() == 0 {
        return Err(UnsupportedSchema("anyOf cannot be empty"))
      }
      let mut any_ok = false
      for v in variants {
        match
          validate_json_against_schema(val, v, root_doc, visiting, depth + 1) {
          Ok(true) => {
            any_ok = true
            break
          }
          Ok(false) => ()
          Err(e) => return Err(e)
        }
      }
      if !any_ok {
        return Ok(false)
      }
    }
    Some(_) => return Err(UnsupportedSchema("'anyOf' must be an array"))
    None => ()
  }
  match m.get("oneOf") {
    Some(Array(variants)) => {
      if variants.length() == 0 {
        return Err(UnsupportedSchema("oneOf cannot be empty"))
      }
      let mut hit = 0
      for v in variants {
        match
          validate_json_against_schema(val, v, root_doc, visiting, depth + 1) {
          Ok(true) => hit += 1
          Ok(false) => ()
          Err(e) => return Err(e)
        }
      }
      if hit != 1 {
        return Ok(false)
      }
    }
    Some(_) => return Err(UnsupportedSchema("'oneOf' must be an array"))
    None => ()
  }
  match m.get("type") {
    Some(tv) => {
      let mask = match parse_type_mask(tv) {
        Ok(bm) => bm
        Err(e) => return Err(e)
      }
      if !json_type_matches_mask(val, mask) {
        return Ok(false)
      }
    }
    None => ()
  }
  match val {
    String(s) => {
      let min_len = match parse_non_neg_int_opt(m, "minLength") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let max_len = match parse_non_neg_int_opt(m, "maxLength") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let lo = min_len.unwrap_or(0)
      match max_len {
        Some(hi) if hi < lo =>
          return Err(
            UnsupportedSchema("maxLength cannot be smaller than minLength"),
          )
        _ => ()
      }
      if min_len is Some(_) || max_len is Some(_) {
        let mut cp_len : Int32 = 0
        for _ in s {
          cp_len += 1
        }
        if !len_in_bounds(cp_len, lo, max_len) {
          return Ok(false)
        }
      }
      match m.get("format") {
        None => ()
        Some(String(fmt)) =>
          if is_enforced_format(fmt) {
            let fmt_doc : Map[String, Json] = Map([
              ("type", Json::string("string")),
              ("format", Json::string(fmt)),
            ])
            let cg = match
              compile_json_schema(Json::object(fmt_doc).stringify()) {
              Ok(c) => c
              Err(e) => return Err(e)
            }
            if !cg.matches(val.stringify()) {
              return Ok(false)
            }
          }
        Some(_) => return Err(UnsupportedSchema("'format' must be a string"))
      }
      match m.get("pattern") {
        None => ()
        Some(String(pat)) => {
          let pat_doc : Map[String, Json] = Map([
            ("type", Json::string("string")),
            ("pattern", Json::string(pat)),
          ])
          let cg = match
            compile_json_schema(Json::object(pat_doc).stringify()) {
            Ok(c) => c
            Err(e) => return Err(e)
          }
          if !cg.matches(val.stringify()) {
            return Ok(false)
          }
        }
        Some(_) => return Err(UnsupportedSchema("'pattern' must be a string"))
      }
    }
    Number(n, repr~) => {
      let cand_b : NumBound = { val: n, repr, excl: false, }
      let d4_ex_min = m.get("exclusiveMinimum") == Some(Json::boolean(true))
      let d4_ex_max = m.get("exclusiveMaximum") == Some(Json::boolean(true))
      match m.get("minimum") {
        Some(Number(v, repr=mr)) => {
          if !v.is_finite() {
            return Err(UnsupportedSchema("'minimum' must be a finite number"))
          }
          let b : NumBound = { val: v, repr: mr, excl: d4_ex_min, }
          let cmp = cmp_num_bound(cand_b, b)
          if cmp < 0 || (d4_ex_min && cmp == 0) {
            return Ok(false)
          }
        }
        Some(_) => return Err(UnsupportedSchema("'minimum' must be a number"))
        None => ()
      }
      match m.get("exclusiveMinimum") {
        None | Some(True) | Some(False) => ()
        Some(Number(v, repr=mr)) => {
          if !v.is_finite() {
            return Err(
              UnsupportedSchema("'exclusiveMinimum' must be a finite number"),
            )
          }
          let b : NumBound = { val: v, repr: mr, excl: true, }
          if cmp_num_bound(cand_b, b) <= 0 {
            return Ok(false)
          }
        }
        Some(_) =>
          return Err(
            UnsupportedSchema("'exclusiveMinimum' must be a number or boolean"),
          )
      }
      match m.get("maximum") {
        Some(Number(v, repr=mr)) => {
          if !v.is_finite() {
            return Err(UnsupportedSchema("'maximum' must be a finite number"))
          }
          let b : NumBound = { val: v, repr: mr, excl: d4_ex_max, }
          let cmp = cmp_num_bound(cand_b, b)
          if cmp > 0 || (d4_ex_max && cmp == 0) {
            return Ok(false)
          }
        }
        Some(_) => return Err(UnsupportedSchema("'maximum' must be a number"))
        None => ()
      }
      match m.get("exclusiveMaximum") {
        None | Some(True) | Some(False) => ()
        Some(Number(v, repr=mr)) => {
          if !v.is_finite() {
            return Err(
              UnsupportedSchema("'exclusiveMaximum' must be a finite number"),
            )
          }
          let b : NumBound = { val: v, repr: mr, excl: true, }
          if cmp_num_bound(cand_b, b) >= 0 {
            return Ok(false)
          }
        }
        Some(_) =>
          return Err(
            UnsupportedSchema("'exclusiveMaximum' must be a number or boolean"),
          )
      }
    }
    Array(arr) => {
      match parse_non_neg_int_opt(m, "minItems") {
        Ok(Some(min_i)) => if arr.length() < min_i { return Ok(false) }
        Ok(None) => ()
        Err(e) => return Err(e)
      }
      match parse_non_neg_int_opt(m, "maxItems") {
        Ok(Some(max_i)) => if arr.length() > max_i { return Ok(false) }
        Ok(None) => ()
        Err(e) => return Err(e)
      }
      match m.get("items") {
        Some(item_schema) =>
          for el in arr {
            match
              validate_json_against_schema(
                el,
                item_schema,
                root_doc,
                Map([]),
                depth + 1,
              ) {
              Ok(true) => ()
              Ok(false) => return Ok(false)
              Err(e) => return Err(e)
            }
          }
        None => ()
      }
    }
    Object(obj_map) => {
      match m.get("required") {
        Some(Array(rarr)) =>
          for item in rarr {
            match item {
              String(rk) => if !obj_map.contains(rk) { return Ok(false) }
              _ =>
                return Err(
                  UnsupportedSchema("'required' entries must be strings"),
                )
            }
          }
        Some(_) => return Err(UnsupportedSchema("'required' must be an array"))
        None => ()
      }
      let prop_map : Map[String, Json] = match m.get("properties") {
        Some(Object(pm)) => pm
        Some(_) =>
          return Err(UnsupportedSchema("'properties' must be a JSON object"))
        None => Map([])
      }
      let ap_opt = m.get("additionalProperties")
      match ap_opt {
        None | Some(True) | Some(False) | Some(Object(_)) => ()
        Some(_) =>
          return Err(
            UnsupportedSchema(
              "'additionalProperties' must be a boolean or schema object",
            ),
          )
      }
      let defer_ap_to_allof = m.contains("allOf") && prop_map.is_empty()
      let mut err_opt : SchemaError? = None
      let mut all_ok = true
      obj_map.each(fn(k, v) {
        if all_ok && err_opt is None {
          match prop_map.get(k) {
            Some(ps) =>
              match
                validate_json_against_schema(
                  v,
                  ps,
                  root_doc,
                  Map([]),
                  depth + 1,
                ) {
                Ok(true) => ()
                Ok(false) => all_ok = false
                Err(e) => err_opt = Some(e)
              }
            None =>
              if !defer_ap_to_allof {
                match ap_opt {
                  Some(False) => all_ok = false
                  Some(True) | None => ()
                  Some(Object(_) as ap_schema) =>
                    match
                      validate_json_against_schema(
                        v,
                        ap_schema,
                        root_doc,
                        Map([]),
                        depth + 1,
                      ) {
                      Ok(true) => ()
                      Ok(false) => all_ok = false
                      Err(e) => err_opt = Some(e)
                    }
                  Some(_) => ()
                }
              }
          }
        }
      })
      match err_opt {
        Some(e) => return Err(e)
        None => ()
      }
      if !all_ok {
        return Ok(false)
      }
      if defer_ap_to_allof {
        match ap_opt {
          Some(False) | Some(Object(_)) => {
            let decl : AllOfDeclared = { base_props: Map([]), anyofs: [], }
            match
              collect_allof_declared_inner(
                schema, root_doc, visiting, decl, depth,
              ) {
              Ok(_) => ()
              Err(e) => return Err(e)
            }
            match
              check_allof_ap_with_anyofs(
                val,
                obj_map,
                decl.base_props,
                decl.anyofs,
                0,
                ap_opt,
                root_doc,
                visiting,
                depth,
              ) {
              Ok(true) => ()
              Ok(false) => return Ok(false)
              Err(e) => return Err(e)
            }
          }
          _ => ()
        }
      }
    }
    _ => ()
  }
  Ok(true)
}

///|
priv struct AllOfDeclared {
  base_props : Map[String, Bool]
  anyofs : Array[Array[Json]]
}

///|
fn collect_allof_declared_inner(
  node : Json,
  root_doc : Json,
  visiting : Map[String, Bool],
  out : AllOfDeclared,
  depth : Int32,
) -> Result[Unit, SchemaError] {
  if depth > 128 {
    return Err(UnsupportedSchema("schema nesting too deep"))
  }
  let m = match node {
    True | False => return Ok(())
    Object(obj) => obj
    _ => return Err(UnsupportedSchema("JSON Schema node must be a JSON object"))
  }
  match reject_unsupported_keywords(m) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match m.get("$ref") {
    Some(String(ref_str)) => {
      if visiting.contains(ref_str) {
        return Err(InvalidRef("cyclic $ref in allOf: \{ref_str}"))
      }
      let target = match resolve_json_pointer(root_doc, ref_str) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
      visiting[ref_str] = true
      let res = collect_allof_declared_inner(
        target,
        root_doc,
        visiting,
        out,
        depth + 1,
      )
      visiting.remove(ref_str)
      match res {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
    Some(_) => return Err(InvalidRef("$ref must be a string"))
    None => ()
  }
  match m.get("allOf") {
    Some(Array(arr)) =>
      for sub in arr {
        match
          collect_allof_declared_inner(sub, root_doc, visiting, out, depth + 1) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
    Some(_) => return Err(UnsupportedSchema("'allOf' must be an array"))
    None => ()
  }
  match m.get("properties") {
    Some(Object(pm)) => pm.each(fn(k, _) { out.base_props[k] = true })
    Some(_) =>
      return Err(UnsupportedSchema("'properties' must be a JSON object"))
    None => ()
  }
  match m.get("anyOf") {
    Some(Array(variants)) => out.anyofs.push(variants)
    Some(_) => return Err(UnsupportedSchema("'anyOf' must be an array"))
    None => ()
  }
  Ok(())
}

///|
fn check_ap_against_declared(
  obj_map : Map[String, Json],
  declared : Map[String, Bool],
  ap_opt : Json?,
  root_doc : Json,
  depth : Int32,
) -> Result[Bool, SchemaError] {
  let mut err_opt : SchemaError? = None
  let mut all_ok = true
  obj_map.each(fn(k, v) {
    if all_ok && err_opt is None && !declared.contains(k) {
      match ap_opt {
        Some(False) => all_ok = false
        Some(True) | None => ()
        Some(Object(_) as ap_schema) =>
          match
            validate_json_against_schema(
              v,
              ap_schema,
              root_doc,
              Map([]),
              depth + 1,
            ) {
            Ok(true) => ()
            Ok(false) => all_ok = false
            Err(e) => err_opt = Some(e)
          }
        Some(_) =>
          err_opt = Some(
            UnsupportedSchema(
              "'additionalProperties' must be a boolean or schema object",
            ),
          )
      }
    }
  })
  match err_opt {
    Some(e) => Err(e)
    None => Ok(all_ok)
  }
}

///|
fn check_allof_ap_with_anyofs(
  val : Json,
  obj_map : Map[String, Json],
  declared : Map[String, Bool],
  anyofs : Array[Array[Json]],
  idx : Int32,
  ap_opt : Json?,
  root_doc : Json,
  visiting : Map[String, Bool],
  depth : Int32,
) -> Result[Bool, SchemaError] {
  if depth > 128 {
    return Err(UnsupportedSchema("schema nesting too deep"))
  }
  if idx >= anyofs.length() {
    return check_ap_against_declared(obj_map, declared, ap_opt, root_doc, depth)
  }
  let variants = anyofs[idx]
  for variant in variants {
    match
      validate_json_against_schema(val, variant, root_doc, visiting, depth + 1) {
      Ok(true) => {
        let v_decl : AllOfDeclared = { base_props: Map([]), anyofs: [], }
        match
          collect_allof_declared_inner(
            variant,
            root_doc,
            visiting,
            v_decl,
            depth + 1,
          ) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        let next_declared : Map[String, Bool] = Map([])
        declared.each(fn(k, v) { next_declared[k] = v })
        v_decl.base_props.each(fn(k, v) { next_declared[k] = v })
        let next_anyofs : Array[Array[Json]] = []
        for j = idx + 1; j < anyofs.length(); j = j + 1 {
          next_anyofs.push(anyofs[j])
        }
        for a in v_decl.anyofs {
          next_anyofs.push(a)
        }
        match
          check_allof_ap_with_anyofs(
            val,
            obj_map,
            next_declared,
            next_anyofs,
            0,
            ap_opt,
            root_doc,
            visiting,
            depth + 1,
          ) {
          Ok(true) => return Ok(true)
          Ok(false) => ()
          Err(e) => return Err(e)
        }
      }
      Ok(false) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(false)
}

///|
fn SchemaCompiler::assemble_gbnf(
  self : SchemaCompiler,
  root_expr : String,
) -> String {
  self.need_ws()
  let buf = StringBuilder()
  buf.write_string("root ::= ws \{root_expr}")
  for name in self.rule_order {
    match self.rules.get(name) {
      Some(body) => {
        buf.write_char('\n')
        buf.write_string("\{name} ::= \{body}")
      }
      None => ()
    }
  }
  buf.to_string()
}

///|
fn SchemaCompiler::verify_merged_compiles(
  self : SchemaCompiler,
  merged : Map[String, Json],
  node_key : String,
) -> Result[Unit, SchemaError] {
  if self.active_allof_checks.contains(node_key) {
    return Ok(())
  }
  let check_compiler = SchemaCompiler::new(self.root_doc)
  self.active_allof_checks.each(fn(k, v) {
    check_compiler.active_allof_checks[k] = v
  })
  check_compiler.active_allof_checks[node_key] = true
  let root_expr = match
    check_compiler.compile_object_or_type(merged, "root-body") {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let gbnf = check_compiler.assemble_gbnf(root_expr)
  match compile(gbnf) {
    Ok(_) => Ok(())
    Err(e) => Err(CompileFailure(e))
  }
}

///|
fn validate_candidate_against_merged(
  cand : Json,
  check_doc : Json,
  root_doc : Json,
  type_mask : Int32,
  lo_bound : NumBound?,
  hi_bound : NumBound?,
) -> Result[Bool, SchemaError] {
  if !json_type_matches_mask(cand, type_mask) {
    return Ok(false)
  }
  match cand {
    Number(n, repr~) => {
      let cand_b : NumBound = { val: n, repr, excl: false, }
      match lo_bound {
        Some(lo) => {
          let cmp = cmp_num_bound(cand_b, lo)
          if (lo.excl && cmp <= 0) || (!lo.excl && cmp < 0) {
            return Ok(false)
          }
        }
        None => ()
      }
      match hi_bound {
        Some(hi) => {
          let cmp = cmp_num_bound(cand_b, hi)
          if (hi.excl && cmp >= 0) || (!hi.excl && cmp > 0) {
            return Ok(false)
          }
        }
        None => ()
      }
    }
    _ => ()
  }
  validate_json_against_schema(cand, check_doc, root_doc, Map([]), 0)
}

///|
fn SchemaCompiler::compile_allof(
  self : SchemaCompiler,
  node : Json,
  name_hint : String,
) -> Result[String, SchemaError] {
  let branches : Array[AllOfBranch] = []
  let visiting : Map[String, Bool] = Map([])
  match self.flatten_allof(node, visiting, branches, true) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if branches.length() == 0 {
    self.need_generic_value()
    return Ok("value")
  }
  let mut type_mask = type_bit_all
  let prop_schemas : Map[String, Array[Json]] = Map([])
  let prop_order : Array[String] = []
  let req_set : Map[String, Bool] = Map([])
  let req_order : Array[String] = []
  let mut lo_bound : NumBound? = None
  let mut hi_bound : NumBound? = None
  let mut min_len : Int32? = None
  let mut max_len : Int32? = None
  let mut min_items : Int32? = None
  let mut max_items : Int32? = None
  let item_schemas : Array[Json] = []
  let mut enforced_fmt : String? = None
  let mut any_fmt : String? = None
  let mut pat_str : String? = None
  let mut anyof_list : Array[Json]? = None
  let const_enum_sets : Array[Array[Json]] = []
  // Track per-branch properties & additionalProperties
  let branch_prop_sets : Array[Map[String, Bool]] = []
  let branch_add_props : Array[(Bool, Json)] = []
  for br in branches {
    let m = br.obj
    match m.get("oneOf") {
      Some(_) =>
        return Err(UnsupportedSchema("'oneOf' inside 'allOf' is not supported"))
      None => ()
    }
    match m.get("anyOf") {
      Some(Array(variants)) => {
        if variants.length() == 0 {
          return Err(UnsupportedSchema("anyOf cannot be empty"))
        }
        match anyof_list {
          Some(_) =>
            return Err(
              UnsupportedSchema(
                "multiple 'anyOf' branches inside 'allOf' are not supported",
              ),
            )
          None => anyof_list = Some(variants)
        }
      }
      Some(_) => return Err(UnsupportedSchema("'anyOf' must be an array"))
      None => ()
    }
    match m.get("type") {
      Some(tv) =>
        match parse_type_mask(tv) {
          Ok(bm) => type_mask = type_mask & bm
          Err(e) => return Err(e)
        }
      None => ()
    }
    if type_mask == 0 {
      return Err(UnsupportedSchema("allOf branches have incompatible types"))
    }
    let b_props : Map[String, Bool] = Map([])
    match m.get("properties") {
      Some(Object(pm)) =>
        pm.each(fn(k, v) {
          b_props[k] = true
          match prop_schemas.get(k) {
            Some(arr) => arr.push(v)
            None => {
              prop_schemas[k] = [v]
              prop_order.push(k)
            }
          }
        })
      Some(_) =>
        return Err(UnsupportedSchema("'properties' must be a JSON object"))
      None => ()
    }
    branch_prop_sets.push(b_props)
    match m.get("additionalProperties") {
      Some(ap) => branch_add_props.push((br.is_outer && b_props.is_empty(), ap))
      None => branch_add_props.push((false, Json::boolean(true)))
    }
    match m.get("required") {
      Some(Array(rarr)) =>
        for item in rarr {
          match item {
            String(k) =>
              if !req_set.contains(k) {
                req_set[k] = true
                req_order.push(k)
              }
            _ =>
              return Err(
                UnsupportedSchema("'required' entries must be strings"),
              )
          }
        }
      Some(_) => return Err(UnsupportedSchema("'required' must be an array"))
      None => ()
    }
    let d4_ex_min = m.get("exclusiveMinimum") == Some(Json::boolean(true))
    let d4_ex_max = m.get("exclusiveMaximum") == Some(Json::boolean(true))
    match m.get("minimum") {
      Some(Number(v, repr~)) => {
        if !v.is_finite() {
          return Err(UnsupportedSchema("'minimum' must be a finite number"))
        }
        lo_bound = Some(
          tighten_lower(lo_bound, { val: v, repr, excl: d4_ex_min, }),
        )
      }
      Some(_) => return Err(UnsupportedSchema("'minimum' must be a number"))
      None => ()
    }
    match m.get("exclusiveMinimum") {
      None | Some(True) | Some(False) => ()
      Some(Number(v, repr~)) => {
        if !v.is_finite() {
          return Err(
            UnsupportedSchema("'exclusiveMinimum' must be a finite number"),
          )
        }
        lo_bound = Some(tighten_lower(lo_bound, { val: v, repr, excl: true, }))
      }
      Some(_) =>
        return Err(
          UnsupportedSchema("'exclusiveMinimum' must be a number or boolean"),
        )
    }
    match m.get("maximum") {
      Some(Number(v, repr~)) => {
        if !v.is_finite() {
          return Err(UnsupportedSchema("'maximum' must be a finite number"))
        }
        hi_bound = Some(
          tighten_upper(hi_bound, { val: v, repr, excl: d4_ex_max, }),
        )
      }
      Some(_) => return Err(UnsupportedSchema("'maximum' must be a number"))
      None => ()
    }
    match m.get("exclusiveMaximum") {
      None | Some(True) | Some(False) => ()
      Some(Number(v, repr~)) => {
        if !v.is_finite() {
          return Err(
            UnsupportedSchema("'exclusiveMaximum' must be a finite number"),
          )
        }
        hi_bound = Some(tighten_upper(hi_bound, { val: v, repr, excl: true, }))
      }
      Some(_) =>
        return Err(
          UnsupportedSchema("'exclusiveMaximum' must be a number or boolean"),
        )
    }
    match parse_non_neg_int_opt(m, "minLength") {
      Ok(Some(v)) =>
        min_len = Some(
          match min_len {
            None => v
            Some(cur) => if v > cur { v } else { cur }
          },
        )
      Ok(None) => ()
      Err(e) => return Err(e)
    }
    match parse_non_neg_int_opt(m, "maxLength") {
      Ok(Some(v)) =>
        max_len = Some(
          match max_len {
            None => v
            Some(cur) => if v < cur { v } else { cur }
          },
        )
      Ok(None) => ()
      Err(e) => return Err(e)
    }
    match parse_non_neg_int_opt(m, "minItems") {
      Ok(Some(v)) =>
        min_items = Some(
          match min_items {
            None => v
            Some(cur) => if v > cur { v } else { cur }
          },
        )
      Ok(None) => ()
      Err(e) => return Err(e)
    }
    match parse_non_neg_int_opt(m, "maxItems") {
      Ok(Some(v)) =>
        max_items = Some(
          match max_items {
            None => v
            Some(cur) => if v < cur { v } else { cur }
          },
        )
      Ok(None) => ()
      Err(e) => return Err(e)
    }
    match m.get("items") {
      Some(it) => item_schemas.push(it)
      None => ()
    }
    match m.get("format") {
      Some(String(f)) => {
        if is_enforced_format(f) {
          match enforced_fmt {
            Some(prev) if prev != f =>
              return Err(
                UnsupportedSchema("conflicting 'format' values in allOf"),
              )
            _ => enforced_fmt = Some(f)
          }
        }
        if any_fmt is None {
          any_fmt = Some(f)
        }
      }
      Some(_) => return Err(UnsupportedSchema("'format' must be a string"))
      None => ()
    }
    match m.get("pattern") {
      Some(String(p)) =>
        match pat_str {
          Some(prev) if prev != p =>
            return Err(
              UnsupportedSchema(
                "multiple distinct 'pattern' constraints in allOf are not supported",
              ),
            )
          _ => pat_str = Some(p)
        }
      Some(_) => return Err(UnsupportedSchema("'pattern' must be a string"))
      None => ()
    }
    match m.get("const") {
      Some(v) => const_enum_sets.push([v])
      None => ()
    }
    match m.get("enum") {
      Some(Array(vals)) => {
        if vals.length() == 0 {
          return Err(UnsupportedSchema("enum cannot be empty"))
        }
        const_enum_sets.push(vals)
      }
      Some(_) => return Err(UnsupportedSchema("'enum' must be an array"))
      None => ()
    }
  }
  // Bounds consistency checks
  match (lo_bound, hi_bound) {
    (Some(lo), Some(hi)) => {
      let cmp = cmp_num_bound(lo, hi)
      if cmp > 0 || (cmp == 0 && (lo.excl || hi.excl)) {
        return Err(UnsupportedSchema("unsatisfiable numeric bounds in allOf"))
      }
    }
    _ => ()
  }
  match (min_len, max_len) {
    (Some(lo), Some(hi)) if lo > hi =>
      return Err(
        UnsupportedSchema("maxLength cannot be smaller than minLength"),
      )
    _ => ()
  }
  match (min_items, max_items) {
    (Some(lo), Some(hi)) if lo > hi =>
      return Err(UnsupportedSchema("maxItems cannot be smaller than minItems"))
    _ => ()
  }
  // Check additionalProperties conflicts and propagate schema-valued additionalProperties
  let mut inner_add_false = false
  let mut outer_add_false = false
  let inner_add_prop_schemas : Array[Json] = []
  let outer_add_prop_schemas : Array[Json] = []
  for i = 0; i < branches.length(); i = i + 1 {
    let b_props = branch_prop_sets[i]
    let (is_outer_no_props, ap) = branch_add_props[i]
    match ap {
      False =>
        if is_outer_no_props {
          outer_add_false = true
        } else {
          inner_add_false = true
          for rk in req_order {
            if !b_props.contains(rk) {
              return Err(
                UnsupportedSchema(
                  "allOf conflict: required key '\{rk}' forbidden by additionalProperties: false",
                ),
              )
            }
          }
          for pk in prop_order {
            if !b_props.contains(pk) {
              return Err(
                UnsupportedSchema(
                  "allOf conflict: property '\{pk}' conflicts with additionalProperties: false in another branch",
                ),
              )
            }
          }
        }
      True => ()
      Object(_) =>
        if is_outer_no_props {
          outer_add_prop_schemas.push(ap)
        } else {
          for pk in prop_order {
            if !b_props.contains(pk) {
              match prop_schemas.get(pk) {
                Some(arr) => arr.push(ap)
                None => ()
              }
            }
          }
          inner_add_prop_schemas.push(ap)
        }
      _ =>
        return Err(
          UnsupportedSchema(
            "'additionalProperties' must be a boolean or schema object",
          ),
        )
    }
  }
  // Build merged base schema map (without anyOf, const, enum)
  let merged : Map[String, Json] = Map([])
  match mask_to_type_json(type_mask) {
    Some(t_json) => merged["type"] = t_json
    None => ()
  }
  if prop_order.length() > 0 {
    let pm : Map[String, Json] = Map([])
    for pk in prop_order {
      let arr = prop_schemas.get(pk).unwrap_or([])
      if arr.length() == 1 {
        pm[pk] = arr[0]
      } else {
        pm[pk] = Json::object(Map([("allOf", Json::array(arr))]))
      }
    }
    merged["properties"] = Json::object(pm)
  }
  if req_order.length() > 0 {
    let rarr : Array[Json] = []
    for rk in req_order {
      rarr.push(Json::string(rk))
    }
    merged["required"] = Json::array(rarr)
  }
  let has_anyof = anyof_list is Some(_)
  if inner_add_false || (!has_anyof && outer_add_false) {
    merged["additionalProperties"] = Json::boolean(false)
  } else {
    let base_ap_schemas : Array[Json] = []
    for s in inner_add_prop_schemas {
      base_ap_schemas.push(s)
    }
    if !has_anyof {
      for s in outer_add_prop_schemas {
        base_ap_schemas.push(s)
      }
    }
    if base_ap_schemas.length() == 1 {
      merged["additionalProperties"] = base_ap_schemas[0]
    } else if base_ap_schemas.length() > 1 {
      merged["additionalProperties"] = Json::object(
        Map([("allOf", Json::array(base_ap_schemas))]),
      )
    }
  }
  match lo_bound {
    Some(lo) =>
      if lo.excl {
        merged["exclusiveMinimum"] = Json::number(lo.val, repr?=lo.repr)
      } else {
        merged["minimum"] = Json::number(lo.val, repr?=lo.repr)
      }
    None => ()
  }
  match hi_bound {
    Some(hi) =>
      if hi.excl {
        merged["exclusiveMaximum"] = Json::number(hi.val, repr?=hi.repr)
      } else {
        merged["maximum"] = Json::number(hi.val, repr?=hi.repr)
      }
    None => ()
  }
  match min_len {
    Some(v) => merged["minLength"] = Json::number(v.to_double())
    None => ()
  }
  match max_len {
    Some(v) => merged["maxLength"] = Json::number(v.to_double())
    None => ()
  }
  match min_items {
    Some(v) => merged["minItems"] = Json::number(v.to_double())
    None => ()
  }
  match max_items {
    Some(v) => merged["maxItems"] = Json::number(v.to_double())
    None => ()
  }
  if item_schemas.length() == 1 {
    merged["items"] = item_schemas[0]
  } else if item_schemas.length() > 1 {
    merged["items"] = Json::object(Map([("allOf", Json::array(item_schemas))]))
  }
  match enforced_fmt {
    Some(f) => merged["format"] = Json::string(f)
    None =>
      match any_fmt {
        Some(f) => merged["format"] = Json::string(f)
        None => ()
      }
  }
  match pat_str {
    Some(p) => merged["pattern"] = Json::string(p)
    None => ()
  }
  // Distribute single anyOf if present
  match anyof_list {
    Some(variants) => {
      if const_enum_sets.length() > 0 {
        return Err(
          UnsupportedSchema(
            "combining 'anyOf' with 'const'/'enum' inside 'allOf' is not supported",
          ),
        )
      }
      let base_json = Json::object(merged)
      let parts : Array[String] = []
      let mut last_err : SchemaError? = None
      for i = 0; i < variants.length(); i = i + 1 {
        let combined_map : Map[String, Json] = Map([
          ("allOf", Json::array([base_json, variants[i]])),
        ])
        if !inner_add_false {
          if outer_add_false {
            combined_map["additionalProperties"] = Json::boolean(false)
          } else if outer_add_prop_schemas.length() == 1 {
            combined_map["additionalProperties"] = outer_add_prop_schemas[0]
          } else if outer_add_prop_schemas.length() > 1 {
            combined_map["additionalProperties"] = Json::object(
              Map([("allOf", Json::array(outer_add_prop_schemas))]),
            )
          }
        }
        let combined = Json::object(combined_map)
        match self.compile_node(combined, "\{name_hint}-v\{i}") {
          Ok(r) => parts.push(r)
          Err(InvalidRef(msg)) => return Err(InvalidRef(msg))
          Err(e) => last_err = Some(e)
        }
      }
      if parts.length() == 0 {
        return match last_err {
          Some(e) => Err(e)
          None => Err(UnsupportedSchema("allOf/anyOf intersection is empty"))
        }
      }
      if parts.length() == 1 {
        return Ok(parts[0])
      }
      let buf = StringBuilder()
      for i = 0; i < parts.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(" | ")
        }
        buf.write_string(parts[i])
      }
      let rule_name = self.fresh_name("\{name_hint}-allof-any")
      let _ = self.add_rule(rule_name, buf.to_string())
      return Ok(rule_name)
    }
    None => ()
  }
  // Handle const / enum intersection and validation against merged constraints
  if const_enum_sets.length() > 0 {
    let mut cands = const_enum_sets[0]
    for i = 1; i < const_enum_sets.length(); i = i + 1 {
      let next_set = const_enum_sets[i]
      let filtered : Array[Json] = []
      for c in cands {
        if json_array_contains_struct(next_set, c) &&
          !json_array_contains_struct(filtered, c) {
          filtered.push(c)
        }
      }
      cands = filtered
    }
    if cands.length() == 0 {
      return Err(UnsupportedSchema("const/enum intersection in allOf is empty"))
    }
    let merged_doc = Json::object(merged)
    let node_key = node.stringify()
    let mut check_doc_verified = false
    let valid_cands : Array[Json] = []
    for c in cands {
      match
        validate_candidate_against_merged(
          c,
          merged_doc,
          self.root_doc,
          type_mask,
          lo_bound,
          hi_bound,
        ) {
        Ok(true) => {
          if !check_doc_verified {
            match self.verify_merged_compiles(merged, node_key) {
              Ok(_) => check_doc_verified = true
              Err(e) => return Err(e)
            }
          }
          if !json_array_contains_struct(valid_cands, c) {
            valid_cands.push(c)
          }
        }
        Ok(false) => ()
        Err(e) => return Err(e)
      }
    }
    if valid_cands.length() == 0 {
      return Err(
        UnsupportedSchema(
          "const/enum intersection with allOf constraints is empty",
        ),
      )
    }
    if valid_cands.length() == 1 {
      return Ok("(\{json_value_to_gbnf(valid_cands[0], self)})")
    }
    let buf = StringBuilder()
    for i = 0; i < valid_cands.length(); i = i + 1 {
      if i > 0 {
        buf.write_string(" | ")
      }
      buf.write_string(json_value_to_gbnf(valid_cands[i], self))
    }
    let rule_name = self.fresh_name("\{name_hint}-enum")
    let _ = self.add_rule(rule_name, buf.to_string())
    return Ok(rule_name)
  }
  self.compile_object_or_type(merged, name_hint)
}

///|
fn SchemaCompiler::compile_type_name(
  self : SchemaCompiler,
  type_name : String,
  obj : Map[String, Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  match type_name {
    "string" => self.compile_string(obj, name_hint)
    "integer" => self.compile_integer(obj, name_hint)
    "number" => {
      if obj.contains("minimum") ||
        obj.contains("maximum") ||
        obj.contains("exclusiveMinimum") ||
        obj.contains("exclusiveMaximum") {
        return Err(
          UnsupportedSchema(
            "numeric range bounds ('minimum'/'maximum') are only supported for 'integer', not floating-point 'number'",
          ),
        )
      }
      self.need_number()
      Ok("number")
    }
    "boolean" => {
      self.need_boolean()
      Ok("boolean")
    }
    "null" => {
      self.need_null()
      Ok("null")
    }
    "object" => self.compile_object(obj, name_hint)
    "array" => self.compile_array(obj, name_hint)
    _ => Err(UnsupportedSchema("unsupported schema type: \{type_name}"))
  }
}

///|
fn SchemaCompiler::compile_union(
  self : SchemaCompiler,
  variants : Array[Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  if variants.length() == 0 {
    return Err(UnsupportedSchema("anyOf/oneOf cannot be empty"))
  }
  let parts : Array[String] = []
  for i = 0; i < variants.length(); i = i + 1 {
    let e = match self.compile_node(variants[i], "\{name_hint}-v\{i}") {
      Ok(expr) => expr
      Err(err) => return Err(err)
    }
    parts.push(e)
  }
  let buf = StringBuilder()
  for i = 0; i < parts.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(" | ")
    }
    buf.write_string(parts[i])
  }
  let rule_name = self.fresh_name(name_hint)
  let _ = self.add_rule(rule_name, buf.to_string())
  Ok(rule_name)
}

///|
fn SchemaCompiler::compile_object_or_type(
  self : SchemaCompiler,
  obj : Map[String, Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  match reject_unsupported_keywords(obj) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match obj.get("const") {
    Some(val) => {
      if has_non_metadata_siblings(obj, "const") {
        let visiting : Map[String, Bool] = Map([])
        match
          validate_json_against_schema(
            val,
            Json::object(obj),
            self.root_doc,
            visiting,
            0,
          ) {
          Ok(true) => ()
          Ok(false) =>
            return Err(
              UnsupportedSchema(
                "const value violates sibling schema constraints",
              ),
            )
          Err(e) => return Err(e)
        }
      }
      return Ok("(\{json_value_to_gbnf(val, self)})")
    }
    None => ()
  }
  match obj.get("enum") {
    Some(Array(vals)) => {
      if vals.length() == 0 {
        return Err(UnsupportedSchema("enum cannot be empty"))
      }
      let check_siblings = has_non_metadata_siblings(obj, "enum")
      let valid_vals : Array[Json] = []
      for v in vals {
        if check_siblings {
          let visiting : Map[String, Bool] = Map([])
          match
            validate_json_against_schema(
              v,
              Json::object(obj),
              self.root_doc,
              visiting,
              0,
            ) {
            Ok(true) =>
              if !json_array_contains_struct(valid_vals, v) {
                valid_vals.push(v)
              }
            Ok(false) => ()
            Err(e) => return Err(e)
          }
        } else if !json_array_contains_struct(valid_vals, v) {
          valid_vals.push(v)
        }
      }
      if valid_vals.length() == 0 {
        return Err(
          UnsupportedSchema(
            "enum has no values satisfying sibling schema constraints",
          ),
        )
      }
      let buf = StringBuilder()
      for i = 0; i < valid_vals.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(" | ")
        }
        buf.write_string(json_value_to_gbnf(valid_vals[i], self))
      }
      let rule_name = self.fresh_name("\{name_hint}-enum")
      let _ = self.add_rule(rule_name, buf.to_string())
      return Ok(rule_name)
    }
    Some(_) => return Err(UnsupportedSchema("'enum' must be an array"))
    None => ()
  }
  match obj.get("anyOf") {
    Some(Array(variants)) => {
      if has_non_metadata_siblings(obj, "anyOf") {
        return Err(
          UnsupportedSchema(
            "combining 'anyOf' with sibling schema constraints is not supported directly; wrap with 'allOf' or push shared constraints into each branch",
          ),
        )
      }
      return self.compile_union(variants, "\{name_hint}-anyof")
    }
    Some(_) => return Err(UnsupportedSchema("'anyOf' must be an array"))
    None => ()
  }
  match obj.get("oneOf") {
    Some(Array(variants)) =>
      return self.compile_oneof(obj, variants, "\{name_hint}-oneof")
    Some(_) => return Err(UnsupportedSchema("'oneOf' must be an array"))
    None => ()
  }
  match obj.get("type") {
    Some(String(t)) => self.compile_type_name(t, obj, name_hint)
    Some(Array(types)) => {
      if types.length() == 0 {
        return Err(UnsupportedSchema("type array cannot be empty"))
      }
      let parts : Array[String] = []
      for i = 0; i < types.length(); i = i + 1 {
        match types[i] {
          String(t) =>
            match self.compile_type_name(t, obj, "\{name_hint}-\{t}") {
              Ok(e) => parts.push(e)
              Err(err) => return Err(err)
            }
          _ =>
            return Err(
              UnsupportedSchema("entries in type array must be strings"),
            )
        }
      }
      let buf = StringBuilder()
      for i = 0; i < parts.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(" | ")
        }
        buf.write_string(parts[i])
      }
      let rule_name = self.fresh_name("\{name_hint}-union")
      let _ = self.add_rule(rule_name, buf.to_string())
      Ok(rule_name)
    }
    None => {
      let has_obj = obj.contains("properties") ||
        obj.contains("required") ||
        obj.contains("additionalProperties")
      let has_arr = obj.contains("items") ||
        obj.contains("minItems") ||
        obj.contains("maxItems")
      let has_str = obj.contains("pattern") ||
        obj.contains("format") ||
        obj.contains("minLength") ||
        obj.contains("maxLength")
      let has_num = obj.contains("minimum") ||
        obj.contains("maximum") ||
        obj.contains("exclusiveMinimum") ||
        obj.contains("exclusiveMaximum")
      let mut groups : Int32 = 0
      if has_obj {
        groups += 1
      }
      if has_arr {
        groups += 1
      }
      if has_str {
        groups += 1
      }
      if has_num {
        groups += 1
      }
      if groups > 1 {
        return Err(
          UnsupportedSchema(
            "untyped schema combines constraints from multiple JSON types; specify explicit 'type'",
          ),
        )
      }
      if has_obj {
        return self.compile_object(obj, name_hint)
      }
      if has_arr {
        return self.compile_array(obj, name_hint)
      }
      if has_str {
        return self.compile_string(obj, name_hint)
      }
      if has_num {
        return Err(
          UnsupportedSchema(
            "numeric range bounds require explicit '\"type\": \"integer\"'",
          ),
        )
      }
      self.need_generic_value()
      Ok("value")
    }
    Some(other) =>
      Err(UnsupportedSchema("unsupported schema type: \{other.stringify()}"))
  }
}

///|
fn SchemaCompiler::compile_node(
  self : SchemaCompiler,
  node : Json,
  name_hint : String,
) -> Result[String, SchemaError] {
  let obj = match node {
    True => {
      self.need_generic_value()
      return Ok("value")
    }
    False => return Err(UnsupportedSchema("schema 'false' is unsatisfiable"))
    Object(m) => m
    _ => return Err(UnsupportedSchema("JSON Schema node must be a JSON object"))
  }
  if obj.contains("allOf") {
    return self.compile_allof(node, name_hint)
  }
  match obj.get("$ref") {
    Some(String(ref_str)) =>
      if has_non_metadata_siblings(obj, "$ref") {
        // Draft 2020-12: `$ref` MUST be evaluated in conjunction with all sibling keywords.
        return self.compile_allof(node, name_hint)
      } else {
        return self.compile_ref(ref_str)
      }
    Some(_) => return Err(InvalidRef("$ref must be a string"))
    None => ()
  }
  self.compile_object_or_type(obj, name_hint)
}

///|
/// Compile a JSON Schema document string into canonical GBNF grammar text.
pub fn json_schema_to_gbnf(schema_str : String) -> Result[String, SchemaError] {
  let doc = @json.parse(schema_str) catch {
    e => return Err(InvalidJson("\{e}"))
  }
  let compiler = SchemaCompiler::new(doc)
  let root_expr = match compiler.compile_node(doc, "root-body") {
    Ok(e) => e
    Err(err) => return Err(err)
  }
  Ok(compiler.assemble_gbnf(root_expr))
}

///|
/// Compile a JSON Schema directly into a ready-to-run `CompiledGrammar`.
pub fn compile_json_schema(
  schema_str : String,
) -> Result[CompiledGrammar, SchemaError] {
  let gbnf = match json_schema_to_gbnf(schema_str) {
    Ok(g) => g
    Err(err) => return Err(err)
  }
  match compile(gbnf) {
    Ok(cg) => Ok(cg)
    Err(e) => Err(CompileFailure(e))
  }
}
