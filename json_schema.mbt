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
/// Maximum nesting depth allowed during Layer 1 pure-GBNF JSON Schema compilation.
let max_schema_compile_depth : Int32 = 64

///|
/// Maximum cumulative compilation work steps allowed during Layer 1 JSON Schema compilation
/// (bounds exponential acyclic `$ref` DAG expansion and massive literal/trie generation).
let max_schema_compile_steps : Int32 = 10_000

///|
/// Maximum property key length supported by Layer 1 key-exclusion tries.
let max_key_trie_depth : Int32 = 128

///|
/// Maximum distinct alternatives emitted in a single Layer 1 `enum` / `anyOf` / `oneOf` rule
/// (leaves ample headroom inside `max_active_stacks = 4096` for nested containers).
let max_layer1_union_alts : Int32 = 2048

///|
priv struct CandidateMatchCache {
  pattern_cache : Map[String, Result[CompiledGrammar, SchemaError]]
  format_cache : Map[String, Result[CompiledGrammar, SchemaError]]
}

///|
fn CandidateMatchCache::new() -> CandidateMatchCache {
  { pattern_cache: Map([]), format_cache: Map([]), }
}

///|
priv struct SchemaCompiler {
  root_doc : Json
  rules : Map[String, String]
  rule_order : Array[String]
  mut counter : Int32
  mut depth : Int32
  work_steps : Ref[Int32]
  mut last_err_unsatisfiable : Bool
  used_primitives : Map[String, Bool]
  ref_rules : Map[String, String]
  ref_unsat : Map[String, String]
  active_allof_checks : Map[String, Bool]
  match_cache : CandidateMatchCache
}

///|
fn SchemaCompiler::new(root_doc : Json) -> SchemaCompiler {
  {
    root_doc,
    rules: Map([]),
    rule_order: [],
    counter: 0,
    depth: 0,
    work_steps: { val: 0, },
    last_err_unsatisfiable: false,
    used_primitives: Map([]),
    ref_rules: Map([]),
    ref_unsat: Map([]),
    active_allof_checks: Map([]),
    match_cache: CandidateMatchCache::new(),
  }
}

///|
fn SchemaCompiler::new_child(parent : SchemaCompiler) -> SchemaCompiler {
  {
    root_doc: parent.root_doc,
    rules: Map([]),
    rule_order: [],
    counter: 0,
    depth: parent.depth + 1,
    work_steps: parent.work_steps,
    last_err_unsatisfiable: false,
    used_primitives: Map([]),
    ref_rules: Map([]),
    ref_unsat: Map([]),
    active_allof_checks: Map([]),
    match_cache: parent.match_cache,
  }
}

///|
fn SchemaCompiler::check_work_step(
  self : SchemaCompiler,
) -> Result[Unit, SchemaError] {
  self.work_steps.val += 1
  if self.work_steps.val > max_schema_compile_steps {
    self.last_err_unsatisfiable = false
    return Err(
      UnsupportedSchema(
        "maximum Layer 1 schema compilation step budget (\{max_schema_compile_steps}) exceeded",
      ),
    )
  }
  Ok(())
}

///|
/// Return `true` iff `name` is reserved for built-in GBNF primitive/root rules.
/// User-defined `$defs` / property hints must never allocate these names directly.
fn is_reserved_builtin_rule(name : String) -> Bool {
  name == "root" ||
  name == "ws" ||
  name == "char" ||
  name == "string" ||
  name == "integer" ||
  name == "number" ||
  name == "boolean" ||
  name == "null" ||
  name == "value" ||
  name == "object" ||
  name == "array" ||
  name == "fmt-date" ||
  name == "fmt-uuid" ||
  name == "fmt-datetime" ||
  name == "fmt-email"
}

///|
/// Roll back ALL speculative rules (including newly added built-in primitives) and
/// cached `$ref` bindings created since `saved_order_len`, preventing failed or pruned
/// branches from leaking empty, overwritten, or unreachable productions.
fn SchemaCompiler::rollback_rules_to(
  self : SchemaCompiler,
  saved_order_len : Int32,
) -> Unit {
  if self.rule_order.length() <= saved_order_len {
    return
  }
  let removed : Map[String, Bool] = Map([])
  while self.rule_order.length() > saved_order_len {
    match self.rule_order.pop() {
      Some(rname) => {
        self.rules.remove(rname)
        self.used_primitives.remove(rname)
        if rname == "object" || rname == "array" {
          self.used_primitives.remove("value")
        }
        removed[rname] = true
      }
      None => break
    }
  }
  if !removed.is_empty() {
    let dead_refs : Array[String] = []
    self.ref_rules.each(fn(rk, rname) {
      if removed.contains(rname) {
        dead_refs.push(rk)
      }
    })
    for rk in dead_refs {
      self.ref_rules.remove(rk)
    }
  }
}

///|
/// Record a mathematically provable unsatisfiable schema contradiction (empty language),
/// distinct from unsupported Draft 2020-12 features or resource limits.
fn SchemaCompiler::contradiction(
  self : SchemaCompiler,
  msg : String,
) -> Result[String, SchemaError] {
  self.last_err_unsatisfiable = true
  Err(UnsupportedSchema(msg))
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
  if !self.rules.contains(base) && !is_reserved_builtin_rule(base) {
    return base
  }
  while true {
    let candidate = "\{base}-\{self.counter}"
    self.counter += 1
    if !self.rules.contains(candidate) && !is_reserved_builtin_rule(candidate) {
      return candidate
    }
  }
  "\{base}-\{self.counter}"
}

///|
fn sanitize_rule_name(raw : String) -> String {
  let buf = StringBuilder()
  let mut first = true
  let mut emitted = 0
  for c in raw {
    if emitted >= 48 {
      break
    }
    let ok_start = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
    let ok_cont = ok_start || (c >= '0' && c <= '9') || c == '-'
    if first {
      if ok_start {
        buf.write_char(c)
        first = false
        emitted += 1
      } else if c >= '0' && c <= '9' {
        buf.write_char('r')
        buf.write_char(c)
        first = false
        emitted += 2
      }
    } else if ok_cont {
      buf.write_char(c)
      emitted += 1
    } else {
      buf.write_char('-')
      emitted += 1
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
/// Format a JSON value into a GBNF expression matching that exact JSON literal,
/// enforcing Layer 1 nesting depth and compilation work budgets.
fn json_value_to_gbnf(
  val : Json,
  compiler : SchemaCompiler,
  depth : Int32,
) -> Result[String, SchemaError] {
  if depth >= max_schema_compile_depth {
    compiler.last_err_unsatisfiable = false
    return Err(
      UnsupportedSchema(
        "maximum Layer 1 JSON literal nesting depth (\{max_schema_compile_depth}) exceeded",
      ),
    )
  }
  match compiler.check_work_step() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  compiler.need_ws()
  match val {
    Null => Ok("\"null\" ws")
    True => Ok("\"true\" ws")
    False => Ok("\"false\" ws")
    Number(n, repr~) => {
      let s = match repr {
        Some(r) => r
        None => n.to_string()
      }
      Ok("\{gbnf_quote_literal(s)} ws")
    }
    String(_) => {
      let json_encoded = val.stringify()
      Ok("\{gbnf_quote_literal(json_encoded)} ws")
    }
    Array(items) => {
      if items.length() == 0 {
        return Ok("\"[\" ws \"]\" ws")
      }
      let buf = StringBuilder()
      buf.write_string("\"[\" ws ")
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(" \",\" ws ")
        }
        let elem = match json_value_to_gbnf(items[i], compiler, depth + 1) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        buf.write_string(elem)
      }
      buf.write_string(" \"]\" ws")
      Ok(buf.to_string())
    }
    Object(map) => {
      let keys : Array[String] = []
      map.each(fn(k, _) { keys.push(k) })
      if keys.length() == 0 {
        return Ok("\"{\" ws \"}\" ws")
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
        let val_s = match json_value_to_gbnf(v, compiler, depth + 1) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        buf.write_string("\{key_lit} ws \":\" ws \{val_s}")
      }
      buf.write_string(" \"}\" ws")
      Ok(buf.to_string())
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
      "char", "[^\"\\\\\\x00-\\x1F] | \"\\\\\" ([\"\\\\bfnrt/] | \"u\" ([0-9a-cA-Ce-fE-F] [0-9a-fA-F]{3} | [dD] [0-7] [0-9a-fA-F]{2} | [dD] [89abAB] [0-9a-fA-F]{2} \"\\\\u\" [dD] [c-fC-F] [0-9a-fA-F]{2}))",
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
    Some(Number(n, repr=r)) =>
      match dec_from_json_number(n, r) {
        None => Err(UnsupportedSchema("'\{key}' must be an integer"))
        Some(d) =>
          if !d.is_integer() {
            Err(UnsupportedSchema("'\{key}' must be an integer"))
          } else if d.neg {
            Err(UnsupportedSchema("\{key} must be non-negative"))
          } else {
            match d.to_int_exact() {
              Some(v) => Ok(Some(v))
              None => Err(UnsupportedSchema("'\{key}' exceeds Int32 range"))
            }
          }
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
    return self.contradiction(
      "unsatisfiable: format 'date-time' has no valid value matching minLength/maxLength",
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
      return self.contradiction("maxLength cannot be smaller than minLength")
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
        return self.contradiction(
          "unsatisfiable: format 'date' has fixed length 10, incompatible with minLength/maxLength",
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
        return self.contradiction(
          "unsatisfiable: format 'uuid' has fixed length 36, incompatible with minLength/maxLength",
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
          return self.contradiction(
            "unsatisfiable: format 'email' has minimum length 6, incompatible with maxLength",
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
fn json_number_to_int_bound(
  n : Double,
  repr : String?,
  is_lower : Bool,
  exclusive : Bool,
  keyword : String,
) -> Result[Int64, SchemaError] {
  match dec_from_json_number(n, repr) {
    None => Err(UnsupportedSchema("'\{keyword}' must be a finite number"))
    Some(d) =>
      match d.to_int64_bound(is_lower, exclusive) {
        Some(v) => Ok(v)
        None =>
          Err(UnsupportedSchema("'\{keyword}' exceeds exact Int64 bound range"))
      }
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
      return self.contradiction(
        "unsatisfiable integer range: min \{lo} > max \{hi}",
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
fn key_atom_codepoint(atom : JsonKeyAtom) -> Int32 {
  match atom {
    Plain(cp) => cp
    Hex4(cp) => cp
    Esc('"') => 0x22
    Esc('\\') => 0x5C
    Esc('b') => 0x08
    Esc('f') => 0x0C
    Esc('n') => 0x0A
    Esc('r') => 0x0D
    Esc('t') => 0x09
    Esc('/') => 0x2F
    Esc(ch) => ch.to_int()
  }
}

///|
fn key_atom_gbnf(atom : JsonKeyAtom) -> String {
  let cp = key_atom_codepoint(atom)
  let expr = encode_lit_json(cp)
  match expr {
    Alt(_) => "(\{expr.to_gbnf()})"
    _ => expr.to_gbnf()
  }
}

///|
fn trie_other_char_gbnf(children : Array[(JsonKeyAtom, KeyTrieNode)]) -> String {
  let excl_unesc : Array[CharRange] = [
    { start: 0x00, end: 0x1F, },
    { start: 0x22, end: 0x22, },
    { start: 0x5C, end: 0x5C, },
  ]
  let excl_esc : Array[Char] = []
  let excl_hex4 : Array[CharRange] = [{ start: 0xD800, end: 0xDFFF, }]
  let excl_non_bmp : Array[CharRange] = []
  for pair in children {
    let cp = key_atom_codepoint(pair.0)
    if cp >= 0x20 && cp != 0x22 && cp != 0x5C {
      excl_unesc.push({ start: cp, end: cp, })
    }
    if cp <= 0xFFFF {
      excl_hex4.push({ start: cp, end: cp, })
    } else {
      excl_non_bmp.push({ start: cp, end: cp, })
    }
    if cp == 0x22 {
      excl_esc.push('"')
    } else if cp == 0x5C {
      excl_esc.push('\\')
    } else if cp == 0x08 {
      excl_esc.push('b')
    } else if cp == 0x0C {
      excl_esc.push('f')
    } else if cp == 0x0A {
      excl_esc.push('n')
    } else if cp == 0x0D {
      excl_esc.push('r')
    } else if cp == 0x09 {
      excl_esc.push('t')
    } else if cp == 0x2F {
      excl_esc.push('/')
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
  let allowed_bmp = ranges_intersect(complement_ranges(excl_hex4), [
    { start: 0, end: 0xFFFF, },
  ])
  match build_bmp_hex_trie(allowed_bmp, 0, 0) {
    Some(trie) => esc_subs.push(Expr::Seq([Expr::Literal([117]), trie]))
    None => ()
  }
  let allowed_non_bmp = ranges_intersect(complement_ranges(excl_non_bmp), [
    { start: 0x10000, end: 0x10FFFF, },
  ])
  let non_bmp_steps : Ref[Int32] = { val: 0, }
  match encode_non_bmp_ranges_u_subs(allowed_non_bmp, non_bmp_steps) {
    Ok(subs) =>
      for sub in subs {
        esc_subs.push(sub)
      }
    Err(_) => ()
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
  trie_depth : Int32,
) -> Result[String, SchemaError] {
  if trie_depth >= max_key_trie_depth {
    self.last_err_unsatisfiable = false
    return Err(
      UnsupportedSchema(
        "property key length exceeds Layer 1 key-exclusion trie depth limit (\{max_key_trie_depth})",
      ),
    )
  }
  match self.check_work_step() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  self.need_char()
  if node.is_terminal && node.children.length() == 0 {
    return Ok("char+")
  }
  let other_char = trie_other_char_gbnf(node.children)
  let branches : Array[String] = ["(\{other_char}) char*"]
  for pair in node.children {
    let atom_gbnf = key_atom_gbnf(pair.0)
    let child = pair.1
    if child.is_terminal && child.children.length() == 0 {
      branches.push("\{atom_gbnf} char+")
    } else {
      let child_ref = match
        self.compile_key_trie_node(child, name_hint, trie_depth + 1) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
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
  Ok(self.add_rule(rule_name, body))
}

///|
fn SchemaCompiler::build_additional_key_rule(
  self : SchemaCompiler,
  declared_keys : Array[String],
  name_hint : String,
) -> Result[String, SchemaError] {
  self.need_ws()
  if declared_keys.length() == 0 {
    self.need_string()
    return Ok("string")
  }
  let root = KeyTrieNode::new()
  for k in declared_keys {
    let atoms = string_to_key_atoms(k)
    if atoms.length() > max_key_trie_depth {
      self.last_err_unsatisfiable = false
      return Err(
        UnsupportedSchema(
          "property key length (\{atoms.length()}) exceeds Layer 1 key-exclusion trie limit (\{max_key_trie_depth})",
        ),
      )
    }
    insert_key_trie(root, atoms)
  }
  let body_rule = match
    self.compile_key_trie_node(root, "\{name_hint}-addk-trie", 0) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let key_rule = self.fresh_name("\{name_hint}-addk")
  let _ = self.add_rule(key_rule, "\"\\\"\" \{body_rule} \"\\\"\" ws")
  Ok(key_rule)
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
      let saved_len = self.rule_order.length()
      match self.compile_node(ap_schema, "\{name_hint}-addprop") {
        Ok(r) => WithSchema(r)
        Err(_) if self.last_err_unsatisfiable => {
          // An unsatisfiable `additionalProperties` subschema forbids extra keys
          // identically to `additionalProperties: false` while preserving valid objects.
          self.rollback_rules_to(saved_len)
          self.last_err_unsatisfiable = false
          Disallow
        }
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
    let is_req = req_set.contains(k)
    let saved_len = self.rule_order.length()
    let val_expr = match self.compile_node(sub_schema, "\{name_hint}-\{k}") {
      Ok(e) => e
      Err(_) if !is_req && self.last_err_unsatisfiable => {
        // An optional property whose value schema is provably unsatisfiable (e.g. `"a": false`)
        // cannot appear in any valid object, while objects omitting `k` (such as `{}`)
        // remain completely valid. Keeping `k` in `declared_keys` prevents
        // `additionalProperties` from re-allowing it.
        self.rollback_rules_to(saved_len)
        self.last_err_unsatisfiable = false
        continue
      }
      Err(err) => return Err(err)
    }
    let key_lit = gbnf_quote_literal(Json::string(k).stringify())
    let kv_name = self.fresh_name("\{name_hint}-\{k}-kv")
    let _ = self.add_rule(kv_name, "\{key_lit} ws \":\" ws \{val_expr}")
    if is_req {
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
          return self.contradiction(
            "required property '\{k}' cannot exist with additionalProperties: false",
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
      let key_rule = match
        self.build_additional_key_rule(declared_keys, name_hint) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let kv_rule = self.fresh_name("\{name_hint}-add-kv")
      let _ = self.add_rule(kv_rule, "\{key_rule} \":\" ws value")
      Some(kv_rule)
    }
    WithSchema(ap_val) => {
      let key_rule = match
        self.build_additional_key_rule(declared_keys, name_hint) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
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
      return self.contradiction("maxItems cannot be smaller than minItems")
    Some(0) => {
      // An array with `maxItems: 0` (and `minItems: 0`) accepts only `[]`.
      // Still validate any declared `items` schema and roll back its speculative
      // rules so malformed `items` (e.g. `42`) or unresolved `$ref`s still report
      // errors without emitting unreachable item/value productions.
      match obj.get("items") {
        Some(item_schema) => {
          let saved_len = self.rule_order.length()
          match self.compile_node(item_schema, "\{name_hint}-item") {
            Ok(_) => self.rollback_rules_to(saved_len)
            Err(_) if self.last_err_unsatisfiable => {
              self.rollback_rules_to(saved_len)
              self.last_err_unsatisfiable = false
            }
            Err(err) => {
              self.rollback_rules_to(saved_len)
              return Err(err)
            }
          }
        }
        None => ()
      }
      let rule_name = self.fresh_name(name_hint)
      let _ = self.add_rule(rule_name, "\"[\" ws \"]\" ws")
      return Ok(rule_name)
    }
    _ => ()
  }
  let item_expr = match obj.get("items") {
    Some(item_schema) => {
      let saved_len = self.rule_order.length()
      match self.compile_node(item_schema, "\{name_hint}-item") {
        Ok(e) => e
        Err(_) if self.last_err_unsatisfiable => {
          self.rollback_rules_to(saved_len)
          if min_items == 0 {
            // An array with `minItems == 0` and an unsatisfiable `items` schema
            // (e.g. `items: false`) is still satisfied by the empty array `[]`.
            self.last_err_unsatisfiable = false
            let rule_name = self.fresh_name(name_hint)
            let _ = self.add_rule(rule_name, "\"[\" ws \"]\" ws")
            return Ok(rule_name)
          }
          return self.contradiction(
            "array items schema is unsatisfiable with minItems > 0",
          )
        }
        Err(err) => return Err(err)
      }
    }
    None => {
      self.need_generic_value()
      "value"
    }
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
fn resolve_json_pointer(
  root : Json,
  ref_str : String,
) -> Result[Json, SchemaError] {
  if ref_str == "#" {
    return Ok(root)
  }
  if !ref_str.has_prefix("#") {
    return Err(
      InvalidRef("only internal '#/' $ref pointers are supported: \{ref_str}"),
    )
  }
  let frag = ref_str.unsafe_substring(start=1, end=ref_str.length())
  match resolve_uri_fragment_pointer(root, frag) {
    Some(target) => Ok(target)
    None =>
      Err(
        InvalidRef(
          "pointer target not found or invalid internal '#/' $ref: \{ref_str}",
        ),
      )
  }
}

///|
fn SchemaCompiler::compile_ref(
  self : SchemaCompiler,
  ref_str : String,
) -> Result[String, SchemaError] {
  match self.ref_unsat.get(ref_str) {
    Some(msg) => return self.contradiction(msg)
    None => ()
  }
  match self.ref_rules.get(ref_str) {
    Some(existing_rule) => return Ok(existing_rule)
    None => ()
  }
  let target = match resolve_json_pointer(self.root_doc, ref_str) {
    Ok(node) => node
    Err(e) => return Err(e)
  }
  // Reserve a deterministic rule name BEFORE recursing so self-referential schemas work,
  // and roll back transactionally on any compilation error so failed refs never leave
  // reusable empty or dangling productions.
  let hint = {
    let parts = ref_str.split("/").collect()
    if parts.length() > 0 {
      let last = parts[parts.length() - 1].to_owned()
      if last.length() > 0 && last != "#" {
        json_pointer_unescape(last)
      } else {
        "ref"
      }
    } else {
      "ref"
    }
  }
  let saved_order_len = self.rule_order.length()
  let rule_name = self.fresh_name("ref-\{hint}")
  let _ = self.add_rule(rule_name, "")
  self.ref_rules[ref_str] = rule_name
  let expr = match self.compile_node(target, hint) {
    Ok(e) => e
    Err(e) => {
      let was_unsat = self.last_err_unsatisfiable
      self.ref_rules.remove(ref_str)
      self.rollback_rules_to(saved_order_len)
      if was_unsat {
        match e {
          UnsupportedSchema(msg) => self.ref_unsat[ref_str] = msg
          _ => ()
        }
      }
      self.last_err_unsatisfiable = was_unsat
      return Err(e)
    }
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
  if self.depth >= max_schema_compile_depth {
    self.last_err_unsatisfiable = false
    return Err(
      UnsupportedSchema(
        "maximum Layer 1 schema nesting depth (\{max_schema_compile_depth}) exceeded",
      ),
    )
  }
  match self.check_work_step() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  self.depth += 1
  let res = self.flatten_allof_inner(
    node, visiting_refs, out_branches, is_outer,
  )
  self.depth -= 1
  res
}

///|
/// Segment-trie node for single-pass deduplication of non-schema-position `$ref`
/// targets and their descendants during Layer 1 shape validation and routing scans
/// (constant expected map operations per path segment, hashing only the local
/// segment string rather than concatenating full RFC 6901 pointer paths).
priv struct ShapePtrTrie {
  mut visited : Bool
  children : Map[String, ShapePtrTrie]
}

///|
fn ShapePtrTrie::new() -> ShapePtrTrie {
  { visited: false, children: Map([]), }
}

///|
fn ShapePtrTrie::step_budgeted(
  self : ShapePtrTrie,
  seg : String,
  alloc_count : Ref[Int32],
  max_allocs : Int32,
) -> ShapePtrTrie? {
  match self.children.get(seg) {
    Some(child) => Some(child)
    None => {
      alloc_count.val += 1
      if alloc_count.val > max_allocs {
        return None
      }
      let created = ShapePtrTrie::new()
      self.children[seg] = created
      Some(created)
    }
  }
}

///|
fn step_shape_trie_opt_budgeted(
  cur_trie_opt : ShapePtrTrie?,
  seg : String,
  work_steps : Ref[Int32],
) -> Result[ShapePtrTrie?, SchemaError] {
  match cur_trie_opt {
    Some(tn) =>
      match tn.step_budgeted(seg, work_steps, max_schema_compile_steps) {
        Some(child) => Ok(Some(child))
        None =>
          Err(
            UnsupportedSchema(
              "schema compilation exceeds maximum complexity step budget (\{max_schema_compile_steps})",
            ),
          )
      }
    None => Ok(None)
  }
}

///|
fn resolve_shape_trie_ptr_budgeted(
  root_trie : ShapePtrTrie,
  decoded_ptr : String,
  alloc_count : Ref[Int32],
  max_allocs : Int32,
) -> ShapePtrTrie? {
  let raw_segs = match split_json_pointer_segments(decoded_ptr) {
    Some(s) => s
    None => return None
  }
  let mut cur = root_trie
  for raw in raw_segs {
    if !has_valid_pointer_escapes(raw) {
      return None
    }
    match
      cur.step_budgeted(json_pointer_unescape(raw), alloc_count, max_allocs) {
      Some(next) => cur = next
      None => return None
    }
  }
  Some(cur)
}

///|
fn validate_schema_node_shape(
  root_doc : Json,
  node : Json,
  depth : Int32,
  work_steps : Ref[Int32],
  root_trie : ShapePtrTrie,
  cur_trie_opt : ShapePtrTrie?,
) -> Result[Unit, SchemaError] {
  match cur_trie_opt {
    Some(tn) => if tn.visited { return Ok(()) } else { tn.visited = true }
    None => ()
  }
  if depth > max_schema_compile_depth {
    return Err(
      UnsupportedSchema(
        "schema nesting exceeds maximum nesting depth (\{max_schema_compile_depth})",
      ),
    )
  }
  work_steps.val += 1
  if work_steps.val > max_schema_compile_steps {
    return Err(
      UnsupportedSchema(
        "schema compilation exceeds maximum complexity step budget (\{max_schema_compile_steps})",
      ),
    )
  }
  match node {
    True | False => Ok(())
    Object(m) =>
      validate_schema_object_shape_depth(
        root_doc, m, depth, work_steps, root_trie, cur_trie_opt,
      )
    _ =>
      Err(
        UnsupportedSchema("JSON Schema node must be a JSON object or boolean"),
      )
  }
}

///|
/// Return `true` iff `decoded_ptr` (an RFC 6901 pointer starting with `/`)
/// traverses strictly through schema-position keywords already visited once by
/// the root `validate_schema_node_shape` tree walk (avoiding redundant re-walks).
fn is_pointer_covered_by_shape_walk(
  root_doc : Json,
  decoded_ptr : String,
) -> Bool {
  let raw_segs = match split_json_pointer_segments(decoded_ptr) {
    Some(s) => s
    None => return false
  }
  let mut cur = root_doc
  // 0 = AtSchema, 1 = AtSchemaArray, 2 = AtSchemaMap
  let mut state : Int32 = 0
  for raw in raw_segs {
    let key = json_pointer_unescape(raw)
    match (state, cur) {
      (0, Object(m)) =>
        match m.get(key) {
          Some(next_v) => {
            cur = next_v
            if is_single_subschema_keyword(key) {
              state = 0
            } else if is_array_subschema_keyword(key) {
              state = 1
            } else if is_map_subschema_keyword(key) || key == "definitions" {
              state = 2
            } else {
              return false
            }
          }
          None => return false
        }
      (1, Array(arr)) =>
        match parse_json_pointer_index(key, arr.length()) {
          Some(idx) => {
            cur = arr[idx]
            state = 0
          }
          None => return false
        }
      (2, Object(m)) =>
        match m.get(key) {
          Some(next_v) => {
            cur = next_v
            state = 0
          }
          None => return false
        }
      _ => return false
    }
  }
  state == 0
}

///|
fn validate_schema_object_shape_depth(
  root_doc : Json,
  m : Map[String, Json],
  depth : Int32,
  work_steps : Ref[Int32],
  root_trie : ShapePtrTrie,
  cur_trie_opt : ShapePtrTrie?,
) -> Result[Unit, SchemaError] {
  if depth > max_schema_compile_depth {
    return Err(
      UnsupportedSchema(
        "schema nesting exceeds maximum nesting depth (\{max_schema_compile_depth})",
      ),
    )
  }
  work_steps.val += 1
  if work_steps.val > max_schema_compile_steps {
    return Err(
      UnsupportedSchema(
        "schema compilation exceeds maximum complexity step budget (\{max_schema_compile_steps})",
      ),
    )
  }
  match m.get("$ref") {
    Some(String(ref_str)) =>
      if ref_str.has_prefix("#") && ref_str.length() > 1 {
        let frag = ref_str.unsafe_substring(start=1, end=ref_str.length())
        match percent_decode_utf8(frag) {
          Ok(decoded_ptr) if decoded_ptr.has_prefix("/") =>
            if !is_pointer_covered_by_shape_walk(root_doc, decoded_ptr) {
              match resolve_rfc6901_pointer(root_doc, decoded_ptr) {
                Some(target) =>
                  match
                    resolve_shape_trie_ptr_budgeted(
                      root_trie, decoded_ptr, work_steps, max_schema_compile_steps,
                    ) {
                    Some(target_trie) if !target_trie.visited =>
                      match
                        validate_schema_node_shape(
                          root_doc,
                          target,
                          depth + 1,
                          work_steps,
                          root_trie,
                          Some(target_trie),
                        ) {
                        Ok(_) => ()
                        Err(e) => return Err(e)
                      }
                    Some(_) => ()
                    None =>
                      if work_steps.val > max_schema_compile_steps {
                        return Err(
                          UnsupportedSchema(
                            "schema compilation exceeds maximum complexity step budget (\{max_schema_compile_steps})",
                          ),
                        )
                      }
                  }
                None => ()
              }
            }
          _ => ()
        }
      }
    Some(_) => return Err(InvalidRef("$ref must be a string"))
    None => ()
  }
  match m.get("type") {
    Some(tv) =>
      match parse_type_mask(tv) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    None => ()
  }
  match m.get("enum") {
    Some(Array(vals)) =>
      if vals.length() == 0 {
        return Err(UnsupportedSchema("enum cannot be empty"))
      }
    Some(_) => return Err(UnsupportedSchema("'enum' must be an array"))
    None => ()
  }
  match m.get("allOf") {
    Some(Array(vals)) => {
      let base_t = match
        step_shape_trie_opt_budgeted(cur_trie_opt, "allOf", work_steps) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
      for i = 0; i < vals.length(); i = i + 1 {
        let child_t = match
          step_shape_trie_opt_budgeted(base_t, i.to_string(), work_steps) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        match
          validate_schema_node_shape(
            root_doc,
            vals[i],
            depth + 1,
            work_steps,
            root_trie,
            child_t,
          ) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
    }
    Some(_) => return Err(UnsupportedSchema("'allOf' must be an array"))
    None => ()
  }
  for kw in ["anyOf", "oneOf"] {
    match m.get(kw) {
      Some(Array(vals)) => {
        if vals.length() == 0 {
          return Err(UnsupportedSchema("\{kw} cannot be empty"))
        }
        let base_t = match
          step_shape_trie_opt_budgeted(cur_trie_opt, kw, work_steps) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        for i = 0; i < vals.length(); i = i + 1 {
          let child_t = match
            step_shape_trie_opt_budgeted(base_t, i.to_string(), work_steps) {
            Ok(t) => t
            Err(e) => return Err(e)
          }
          match
            validate_schema_node_shape(
              root_doc,
              vals[i],
              depth + 1,
              work_steps,
              root_trie,
              child_t,
            ) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
      }
      Some(_) => return Err(UnsupportedSchema("'\{kw}' must be an array"))
      None => ()
    }
  }
  match m.get("prefixItems") {
    Some(Array(vals)) => {
      if vals.length() == 0 {
        return Err(UnsupportedSchema("'prefixItems' cannot be empty"))
      }
      let base_t = match
        step_shape_trie_opt_budgeted(cur_trie_opt, "prefixItems", work_steps) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
      for i = 0; i < vals.length(); i = i + 1 {
        let child_t = match
          step_shape_trie_opt_budgeted(base_t, i.to_string(), work_steps) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        match
          validate_schema_node_shape(
            root_doc,
            vals[i],
            depth + 1,
            work_steps,
            root_trie,
            child_t,
          ) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
    }
    Some(_) => return Err(UnsupportedSchema("'prefixItems' must be an array"))
    None => ()
  }
  for
    kw in [
      "items", "additionalProperties", "contains", "propertyNames", "not", "if",
      "then", "else", "unevaluatedItems", "unevaluatedProperties", "contentSchema",
    ] {
    match m.get(kw) {
      Some(sub) => {
        let child_t = match
          step_shape_trie_opt_budgeted(cur_trie_opt, kw, work_steps) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        match
          validate_schema_node_shape(
            root_doc,
            sub,
            depth + 1,
            work_steps,
            root_trie,
            child_t,
          ) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      None => ()
    }
  }
  for
    kw in [
      "properties", "patternProperties", "dependentSchemas", "$defs", "definitions",
    ] {
    match m.get(kw) {
      Some(Object(submap)) => {
        let base_t = match
          step_shape_trie_opt_budgeted(cur_trie_opt, kw, work_steps) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let mut first_err : SchemaError? = None
        submap.each(fn(k, sub) {
          if first_err is None {
            if kw == "patternProperties" {
              work_steps.val += 1 + k.length() / 16
              if work_steps.val > max_schema_compile_steps {
                first_err = Some(
                  UnsupportedSchema(
                    "schema compilation exceeds maximum complexity step budget (\{max_schema_compile_steps})",
                  ),
                )
              } else if !ecma_regex_is_valid(k) {
                first_err = Some(
                  UnsupportedSchema("invalid patternProperties regex '\{k}'"),
                )
              }
            }
            if first_err is None {
              match step_shape_trie_opt_budgeted(base_t, k, work_steps) {
                Err(e) => first_err = Some(e)
                Ok(child_t) =>
                  match
                    validate_schema_node_shape(
                      root_doc,
                      sub,
                      depth + 1,
                      work_steps,
                      root_trie,
                      child_t,
                    ) {
                    Ok(_) => ()
                    Err(e) => first_err = Some(e)
                  }
              }
            }
          }
        })
        match first_err {
          Some(e) => return Err(e)
          None => ()
        }
      }
      Some(_) => return Err(UnsupportedSchema("'\{kw}' must be a JSON object"))
      None => ()
    }
  }
  match m.get("required") {
    Some(Array(arr)) => {
      let seen_req : Map[String, Bool] = Map([])
      for item in arr {
        match item {
          String(k) =>
            if seen_req.contains(k) {
              return Err(
                UnsupportedSchema("'required' contains duplicate key '\{k}'"),
              )
            } else {
              seen_req[k] = true
            }
          _ =>
            return Err(UnsupportedSchema("'required' entries must be strings"))
        }
      }
    }
    Some(_) => return Err(UnsupportedSchema("'required' must be an array"))
    None => ()
  }
  match m.get("dependentRequired") {
    Some(Object(dep_map)) => {
      let mut first_err : SchemaError? = None
      dep_map.each(fn(dep_k, dep_val) {
        if first_err is None {
          match dep_val {
            Array(arr) => {
              let seen_dep : Map[String, Bool] = Map([])
              for item in arr {
                match item {
                  String(dk) =>
                    if seen_dep.contains(dk) {
                      first_err = Some(
                        UnsupportedSchema(
                          "'dependentRequired.\{dep_k}' contains duplicate key '\{dk}'",
                        ),
                      )
                    } else {
                      seen_dep[dk] = true
                    }
                  _ =>
                    first_err = Some(
                      UnsupportedSchema(
                        "'dependentRequired' entries must be arrays of strings",
                      ),
                    )
                }
              }
            }
            _ =>
              first_err = Some(
                UnsupportedSchema(
                  "'dependentRequired' entries must be arrays of strings",
                ),
              )
          }
        }
      })
      match first_err {
        Some(e) => return Err(e)
        None => ()
      }
    }
    Some(_) =>
      return Err(UnsupportedSchema("'dependentRequired' must be a JSON object"))
    None => ()
  }
  for kw in ["minimum", "maximum"] {
    match m.get(kw) {
      Some(Number(_, ..)) | None => ()
      Some(_) => return Err(UnsupportedSchema("'\{kw}' must be a number"))
    }
  }
  match m.get("exclusiveMinimum") {
    Some(Number(_, ..)) | None => ()
    Some(True) | Some(False) if m.contains("minimum") => ()
    Some(_) =>
      return Err(UnsupportedSchema("'exclusiveMinimum' must be a number"))
  }
  match m.get("exclusiveMaximum") {
    Some(Number(_, ..)) | None => ()
    Some(True) | Some(False) if m.contains("maximum") => ()
    Some(_) =>
      return Err(UnsupportedSchema("'exclusiveMaximum' must be a number"))
  }
  match m.get("multipleOf") {
    Some(Number(n, repr~)) => {
      let pos = match dec_from_json_number(n, repr) {
        Some(d) => !d.neg && !d.coeff.is_zero()
        None => n > 0.0
      }
      if !pos {
        return Err(UnsupportedSchema("'multipleOf' must be strictly positive"))
      }
    }
    Some(_) => return Err(UnsupportedSchema("'multipleOf' must be a number"))
    None => ()
  }
  match m.get("uniqueItems") {
    None | Some(True) | Some(False) => ()
    Some(_) => return Err(UnsupportedSchema("'uniqueItems' must be a boolean"))
  }
  match m.get("pattern") {
    None => ()
    Some(String(pat)) => {
      work_steps.val += 1 + pat.length() / 16
      if work_steps.val > max_schema_compile_steps {
        return Err(
          UnsupportedSchema(
            "schema compilation exceeds maximum complexity step budget (\{max_schema_compile_steps})",
          ),
        )
      }
      if !ecma_regex_is_valid(pat) {
        return Err(UnsupportedSchema("invalid regex pattern '\{pat}'"))
      }
    }
    Some(_) => return Err(UnsupportedSchema("'pattern' must be a string"))
  }
  match m.get("format") {
    None | Some(String(_)) => ()
    Some(_) => return Err(UnsupportedSchema("'format' must be a string"))
  }
  match m.get("$ref") {
    None | Some(String(_)) => ()
    Some(_) => return Err(InvalidRef("$ref must be a string"))
  }
  for
    kw in [
      "$dynamicRef", "$schema", "contentMediaType", "contentEncoding", "title", "description",
      "$comment",
    ] {
    match m.get(kw) {
      None | Some(String(_)) => ()
      Some(_) => return Err(UnsupportedSchema("'\{kw}' must be a string"))
    }
  }
  match m.get("$id") {
    None => ()
    Some(String(id_str)) =>
      if !is_valid_id_value(id_str) {
        return Err(
          UnsupportedSchema(
            "'$id' value '\{id_str}' must not contain a non-empty fragment",
          ),
        )
      }
    Some(_) => return Err(UnsupportedSchema("'$id' must be a string"))
  }
  match m.get("examples") {
    None | Some(Array(_)) => ()
    Some(_) => return Err(UnsupportedSchema("'examples' must be an array"))
  }
  for kw in ["deprecated", "readOnly", "writeOnly"] {
    match m.get(kw) {
      None | Some(True) | Some(False) => ()
      Some(_) => return Err(UnsupportedSchema("'\{kw}' must be a boolean"))
    }
  }
  for kw in ["$anchor", "$dynamicAnchor"] {
    match m.get(kw) {
      None => ()
      Some(String(a)) =>
        if !is_valid_anchor_name(a) {
          return Err(
            UnsupportedSchema("'\{kw}' value '\{a}' is not a valid anchor name"),
          )
        }
      Some(_) => return Err(UnsupportedSchema("'\{kw}' must be a string"))
    }
  }
  match m.get("$vocabulary") {
    None => ()
    Some(Object(vm)) => {
      let mut bad_vocab = false
      vm.each(fn(_, v) {
        match v {
          True | False => ()
          _ => bad_vocab = true
        }
      })
      if bad_vocab {
        return Err(UnsupportedSchema("'$vocabulary' values must be booleans"))
      }
    }
    Some(_) =>
      return Err(UnsupportedSchema("'$vocabulary' must be a JSON object"))
  }
  for
    kw in [
      "minLength", "maxLength", "minItems", "maxItems", "minProperties", "maxProperties",
      "minContains", "maxContains",
    ] {
    match parse_non_neg_int_opt(m, kw) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(())
}

///|
fn SchemaCompiler::flatten_allof_inner(
  self : SchemaCompiler,
  node : Json,
  visiting_refs : Map[String, Bool],
  out_branches : Array[AllOfBranch],
  is_outer : Bool,
) -> Result[Unit, SchemaError] {
  match node {
    True => return Ok(())
    False => {
      self.last_err_unsatisfiable = true
      return Err(UnsupportedSchema("schema contains 'false' (unsatisfiable)"))
    }
    Object(m) => {
      match reject_unsupported_keywords(m) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let mut unsat_err : SchemaError? = None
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
              if self.last_err_unsatisfiable {
                self.last_err_unsatisfiable = false
                if unsat_err is None {
                  unsat_err = Some(e)
                }
              } else {
                return Err(e)
              }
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
              Err(e) =>
                if self.last_err_unsatisfiable {
                  self.last_err_unsatisfiable = false
                  if unsat_err is None {
                    unsat_err = Some(e)
                  }
                } else {
                  return Err(e)
                }
            }
          }
        Some(_) => return Err(UnsupportedSchema("'allOf' must be an array"))
        None => ()
      }
      match unsat_err {
        Some(e) => {
          self.last_err_unsatisfiable = true
          return Err(e)
        }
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
      let seen_types : Map[String, Bool] = Map([])
      for item in arr {
        match item {
          String(t) =>
            if seen_types.contains(t) {
              return Err(
                UnsupportedSchema("type array contains duplicate type '\{t}'"),
              )
            } else {
              seen_types[t] = true
              match type_name_mask(t) {
                Ok(b) => mask = mask | b
                Err(e) => return Err(e)
              }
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
fn cmp_num_bound(a : NumBound, b : NumBound) -> Int32 {
  match
    (dec_from_json_number(a.val, a.repr), dec_from_json_number(b.val, b.repr)) {
    (Some(da), Some(db)) => da.compare(db)
    _ => if a.val < b.val { -1 } else if a.val > b.val { 1 } else { 0 }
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
    Number(n, repr=r) =>
      match dec_from_json_number(n, r) {
        Some(d) =>
          if d.is_integer() {
            (mask & type_bit_int) != 0
          } else {
            (mask & type_bit_frac) != 0
          }
        None =>
          if n.floor() == n {
            (mask & type_bit_int) != 0
          } else {
            (mask & type_bit_frac) != 0
          }
      }
  }
}

///|
fn schema_step_budget_err() -> SchemaError {
  UnsupportedSchema(
    "maximum Layer 1 schema compilation step budget (\{max_schema_compile_steps}) exceeded",
  )
}

///|
fn json_struct_eq_budgeted(
  a : Json,
  b : Json,
  work_steps : Ref[Int32],
) -> Result[Bool, SchemaError] {
  match json_deep_equal_budgeted(a, b, work_steps, max_schema_compile_steps) {
    Ok(eq) => Ok(eq)
    Err(_) => Err(schema_step_budget_err())
  }
}

///|
fn json_canon_key_schema(
  val : Json,
  work_steps : Ref[Int32],
) -> Result[String, SchemaError] {
  match json_canonical_key_budgeted(val, work_steps, max_schema_compile_steps) {
    Ok(k) => Ok(k)
    Err(_) => Err(schema_step_budget_err())
  }
}

///|
fn clone_map_without_key(
  obj : Map[String, Json],
  omit_key : String,
) -> Map[String, Json] {
  let out : Map[String, Json] = Map([])
  obj.each(fn(k, v) { if k != omit_key { out[k] = v } })
  out
}

///|
fn validate_json_against_schema(
  val : Json,
  schema : Json,
  root_doc : Json,
  visiting : Map[String, Bool],
  depth : Int32,
  work_steps : Ref[Int32],
  match_cache : CandidateMatchCache,
) -> Result[Bool, SchemaError] {
  work_steps.val += 1
  if work_steps.val > max_schema_compile_steps {
    return Err(
      UnsupportedSchema(
        "maximum Layer 1 schema compilation step budget (\{max_schema_compile_steps}) exceeded",
      ),
    )
  }
  if depth >= max_schema_compile_depth {
    return Err(
      UnsupportedSchema(
        "maximum Layer 1 schema nesting depth (\{max_schema_compile_depth}) exceeded",
      ),
    )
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
        validate_json_against_schema(
          val,
          target,
          root_doc,
          visiting,
          depth + 1,
          work_steps,
          match_cache,
        ) {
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
          validate_json_against_schema(
            val,
            sub,
            root_doc,
            visiting,
            depth + 1,
            work_steps,
            match_cache,
          ) {
          Ok(true) => ()
          Ok(false) => return Ok(false)
          Err(e) => return Err(e)
        }
      }
    Some(_) => return Err(UnsupportedSchema("'allOf' must be an array"))
    None => ()
  }
  match m.get("const") {
    Some(c) =>
      match json_struct_eq_budgeted(val, c, work_steps) {
        Ok(true) => ()
        Ok(false) => return Ok(false)
        Err(e) => return Err(e)
      }
    None => ()
  }
  match m.get("enum") {
    Some(Array(vals)) => {
      if vals.length() == 0 {
        return Err(UnsupportedSchema("enum cannot be empty"))
      }
      let mut matched = false
      for item in vals {
        match json_struct_eq_budgeted(item, val, work_steps) {
          Ok(true) => {
            matched = true
            break
          }
          Ok(false) => ()
          Err(e) => return Err(e)
        }
      }
      if !matched {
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
          validate_json_against_schema(
            val,
            v,
            root_doc,
            visiting,
            depth + 1,
            work_steps,
            match_cache,
          ) {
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
          validate_json_against_schema(
            val,
            v,
            root_doc,
            visiting,
            depth + 1,
            work_steps,
            match_cache,
          ) {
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
            let cg_res = match match_cache.format_cache.get(fmt) {
              Some(cached) => cached
              None => {
                let fmt_doc : Map[String, Json] = Map([
                  ("type", Json::string("string")),
                  ("format", Json::string(fmt)),
                ])
                let compiled = compile_json_schema(
                  Json::object(fmt_doc).stringify(),
                )
                if match_cache.format_cache.length() < 64 {
                  match_cache.format_cache[fmt] = compiled
                }
                compiled
              }
            }
            let cg = match cg_res {
              Ok(c) => c
              Err(e) => return Err(e)
            }
            let val_s = val.stringify()
            work_steps.val += 1 + val_s.length() / 16
            if work_steps.val > max_schema_compile_steps {
              return Err(schema_step_budget_err())
            }
            match cg.matches_checked(val_s) {
              Ok(true) => ()
              Ok(false) => return Ok(false)
              Err(_) =>
                return Err(
                  UnsupportedSchema(
                    "Layer 1 candidate format matching exceeded active-stack limit (\{max_active_stacks})",
                  ),
                )
            }
          }
        Some(_) => return Err(UnsupportedSchema("'format' must be a string"))
      }
      match m.get("pattern") {
        None => ()
        Some(String(pat)) => {
          let cg_res = match match_cache.pattern_cache.get(pat) {
            Some(cached) => cached
            None => {
              let pat_steps : Ref[Int32] = { val: 0, }
              let compiled : Result[CompiledGrammar, SchemaError] = match
                regex_to_expr_counted(pat, json_string=true, pat_steps) {
                Err(re) => Err(UnsupportedSchema("regex pattern error: \{re}"))
                Ok(expr) => {
                  work_steps.val += 1 + pat_steps.val
                  if work_steps.val > max_schema_compile_steps {
                    Err(schema_step_budget_err())
                  } else {
                    let gbnf = "root ::= ws \"\\\"\" (\{expr.to_gbnf()}) \"\\\"\" ws\nws ::= [ \\t\\n\\r]*"
                    match compile(gbnf) {
                      Ok(c) =>
                        if c.has_unexpandable_rule() {
                          Err(
                            UnsupportedSchema(
                              "compiled Layer 1 grammar exceeds active-stack limit (\{max_active_stacks})",
                            ),
                          )
                        } else {
                          Ok(c)
                        }
                      Err(e) => Err(CompileFailure(e))
                    }
                  }
                }
              }
              if match_cache.pattern_cache.length() < 64 {
                match_cache.pattern_cache[pat] = compiled
              }
              compiled
            }
          }
          let cg = match cg_res {
            Ok(c) => c
            Err(e) => return Err(e)
          }
          let val_s = val.stringify()
          work_steps.val += 1 + val_s.length() / 16
          if work_steps.val > max_schema_compile_steps {
            return Err(schema_step_budget_err())
          }
          match cg.matches_checked(val_s) {
            Ok(true) => ()
            Ok(false) => return Ok(false)
            Err(_) =>
              return Err(
                UnsupportedSchema(
                  "Layer 1 candidate pattern matching exceeded active-stack limit (\{max_active_stacks})",
                ),
              )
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
                work_steps,
                match_cache,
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
                  work_steps,
                  match_cache,
                ) {
                Ok(true) => ()
                Ok(false) => all_ok = false
                Err(e) => err_opt = Some(e)
              }
            None =>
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
                      work_steps,
                      match_cache,
                    ) {
                    Ok(true) => ()
                    Ok(false) => all_ok = false
                    Err(e) => err_opt = Some(e)
                  }
                Some(_) => ()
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
    }
    _ => ()
  }
  Ok(true)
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
  if self.depth >= max_schema_compile_depth {
    self.last_err_unsatisfiable = false
    return Err(
      UnsupportedSchema(
        "maximum Layer 1 schema nesting depth (\{max_schema_compile_depth}) exceeded",
      ),
    )
  }
  match self.check_work_step() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let check_compiler = SchemaCompiler::new_child(self)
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
  start_depth : Int32,
  work_steps : Ref[Int32],
  match_cache : CandidateMatchCache,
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
  validate_json_against_schema(
    cand,
    check_doc,
    root_doc,
    Map([]),
    start_depth,
    work_steps,
    match_cache,
  )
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
      return self.contradiction("allOf branches have incompatible types")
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
  // Draft 2020-12 §7.6.1 keyword-applicability & type-scoped contradiction checks:
  // Type-specific assertions only constrain values of their own JSON primitive type.
  // An unsatisfiable assertion removes ONLY its applicable type bit(s) from `type_mask`;
  // the schema is globally unsatisfiable iff `type_mask` becomes 0.
  let type_bit_num = type_bit_int | type_bit_frac
  if (type_mask & type_bit_num) == 0 {
    lo_bound = None
    hi_bound = None
  } else {
    match (lo_bound, hi_bound) {
      (Some(lo), Some(hi)) => {
        let cmp = cmp_num_bound(lo, hi)
        if cmp > 0 || (cmp == 0 && (lo.excl || hi.excl)) {
          type_mask = type_mask & type_bit_num.lnot()
          lo_bound = None
          hi_bound = None
          if type_mask == 0 {
            return self.contradiction("unsatisfiable numeric bounds in allOf")
          }
        }
      }
      _ => ()
    }
  }
  if (type_mask & type_bit_str) == 0 {
    min_len = None
    max_len = None
    enforced_fmt = None
    any_fmt = None
    pat_str = None
  } else {
    match (min_len, max_len) {
      (Some(lo), Some(hi)) if lo > hi => {
        type_mask = type_mask & type_bit_str.lnot()
        min_len = None
        max_len = None
        enforced_fmt = None
        any_fmt = None
        pat_str = None
        if type_mask == 0 {
          return self.contradiction(
            "maxLength cannot be smaller than minLength",
          )
        }
      }
      _ => ()
    }
  }
  if (type_mask & type_bit_arr) == 0 {
    min_items = None
    max_items = None
    item_schemas.clear()
  } else {
    match (min_items, max_items) {
      (Some(lo), Some(hi)) if lo > hi => {
        type_mask = type_mask & type_bit_arr.lnot()
        min_items = None
        max_items = None
        item_schemas.clear()
        if type_mask == 0 {
          return self.contradiction("maxItems cannot be smaller than minItems")
        }
      }
      _ => ()
    }
  }
  // Check additionalProperties conflicts and propagate schema-valued additionalProperties
  // strictly per Draft 2020-12 §10.3.2.3: every schema object's `additionalProperties`
  // sees ONLY its own sibling `properties` (never properties declared inside nested `allOf` branches).
  let mut inner_add_false = false
  let inner_add_prop_schemas : Array[Json] = []
  let forbidden_opt_props : Map[String, Bool] = Map([])
  let mut obj_conflict_msg : String? = None
  if (type_mask & type_bit_obj) != 0 {
    for i = 0; i < branches.length(); i = i + 1 {
      let b_props = branch_prop_sets[i]
      let (_, ap) = branch_add_props[i]
      match ap {
        False => {
          inner_add_false = true
          for rk in req_order {
            if !b_props.contains(rk) {
              obj_conflict_msg = Some(
                "allOf conflict: required key '\{rk}' forbidden by additionalProperties: false",
              )
              break
            }
          }
          if obj_conflict_msg is Some(_) {
            break
          }
          // Optional properties declared in another branch that are forbidden by this
          // branch's `additionalProperties: false` cannot appear in any valid instance,
          // while objects omitting them (e.g. `{}`) remain completely valid.
          for pk in prop_order {
            if !b_props.contains(pk) {
              forbidden_opt_props[pk] = true
            }
          }
        }
        True => ()
        Object(_) => {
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
    match obj_conflict_msg {
      Some(msg) => {
        type_mask = type_mask & type_bit_obj.lnot()
        inner_add_false = false
        inner_add_prop_schemas.clear()
        if type_mask == 0 {
          return self.contradiction(msg)
        }
      }
      None => ()
    }
  }
  // Build merged base schema map (without anyOf, const, enum)
  let merged : Map[String, Json] = Map([])
  match mask_to_type_json(type_mask) {
    Some(t_json) => merged["type"] = t_json
    None => ()
  }
  if (type_mask & type_bit_obj) != 0 {
    let effective_prop_order : Array[String] = []
    for pk in prop_order {
      if !forbidden_opt_props.contains(pk) {
        effective_prop_order.push(pk)
      }
    }
    if effective_prop_order.length() > 0 {
      let pm : Map[String, Json] = Map([])
      for pk in effective_prop_order {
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
    if inner_add_false {
      merged["additionalProperties"] = Json::boolean(false)
    } else if inner_add_prop_schemas.length() == 1 {
      merged["additionalProperties"] = inner_add_prop_schemas[0]
    } else if inner_add_prop_schemas.length() > 1 {
      merged["additionalProperties"] = Json::object(
        Map([("allOf", Json::array(inner_add_prop_schemas))]),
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
        let combined = Json::object(
          Map([("allOf", Json::array([base_json, variants[i]]))]),
        )
        let saved_len = self.rule_order.length()
        match self.compile_node(combined, "\{name_hint}-v\{i}") {
          Ok(r) => parts.push(r)
          Err(InvalidRef(msg)) => return Err(InvalidRef(msg))
          Err(UnsupportedSchema(msg)) =>
            if self.last_err_unsatisfiable {
              self.rollback_rules_to(saved_len)
              self.last_err_unsatisfiable = false
              last_err = Some(UnsupportedSchema(msg))
            } else {
              // Fail-closed: NEVER silently drop an unsupported Draft 2020-12 branch.
              return Err(UnsupportedSchema(msg))
            }
          Err(e) => return Err(e)
        }
      }
      if parts.length() == 0 {
        return match last_err {
          Some(UnsupportedSchema(msg)) => self.contradiction(msg)
          Some(e) => Err(e)
          None => self.contradiction("allOf/anyOf intersection is empty")
        }
      }
      if parts.length() == 1 {
        return Ok(parts[0])
      }
      if parts.length() > max_layer1_union_alts {
        return Err(
          UnsupportedSchema(
            "Layer 1 allOf/anyOf exceeds maximum branch limit (\{max_layer1_union_alts})",
          ),
        )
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
      let next_keys : Map[String, Bool] = Map([])
      for nv in next_set {
        let nk = match json_canon_key_schema(nv, self.work_steps) {
          Ok(k) => k
          Err(e) => return Err(e)
        }
        next_keys[nk] = true
      }
      let filtered : Array[Json] = []
      let seen_filtered : Map[String, Bool] = Map([])
      for c in cands {
        let ck = match json_canon_key_schema(c, self.work_steps) {
          Ok(k) => k
          Err(e) => return Err(e)
        }
        if next_keys.contains(ck) && !seen_filtered.contains(ck) {
          seen_filtered[ck] = true
          filtered.push(c)
        }
      }
      cands = filtered
    }
    if cands.length() == 0 {
      return self.contradiction("const/enum intersection in allOf is empty")
    }
    let merged_doc = Json::object(merged)
    let node_key = node.stringify()
    let mut check_doc_verified = false
    let valid_cands : Array[Json] = []
    let seen_valid : Map[String, Bool] = Map([])
    for c in cands {
      match
        validate_candidate_against_merged(
          c,
          merged_doc,
          self.root_doc,
          type_mask,
          lo_bound,
          hi_bound,
          self.depth,
          self.work_steps,
          self.match_cache,
        ) {
        Ok(true) => {
          if !check_doc_verified {
            match self.verify_merged_compiles(merged, node_key) {
              Ok(_) => check_doc_verified = true
              Err(e) => return Err(e)
            }
          }
          let ck = match json_canon_key_schema(c, self.work_steps) {
            Ok(k) => k
            Err(e) => return Err(e)
          }
          if !seen_valid.contains(ck) {
            seen_valid[ck] = true
            valid_cands.push(c)
          }
        }
        Ok(false) => ()
        Err(e) => return Err(e)
      }
    }
    if valid_cands.length() == 0 {
      return self.contradiction(
        "const/enum intersection with allOf constraints is empty",
      )
    }
    if valid_cands.length() == 1 {
      let lit = match json_value_to_gbnf(valid_cands[0], self, self.depth) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      return Ok("(\{lit})")
    }
    if valid_cands.length() > max_layer1_union_alts {
      return Err(
        UnsupportedSchema(
          "Layer 1 merged enum exceeds maximum branch limit (\{max_layer1_union_alts})",
        ),
      )
    }
    let buf = StringBuilder()
    for i = 0; i < valid_cands.length(); i = i + 1 {
      if i > 0 {
        buf.write_string(" | ")
      }
      let lit = match json_value_to_gbnf(valid_cands[i], self, self.depth) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      buf.write_string(lit)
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
  let mut last_contra : String? = None
  for i = 0; i < variants.length(); i = i + 1 {
    let saved_len = self.rule_order.length()
    match self.compile_node(variants[i], "\{name_hint}-v\{i}") {
      Ok(expr) => parts.push(expr)
      Err(UnsupportedSchema(msg)) if self.last_err_unsatisfiable => {
        self.rollback_rules_to(saved_len)
        self.last_err_unsatisfiable = false
        last_contra = Some(msg)
      }
      Err(err) => {
        self.last_err_unsatisfiable = false
        return Err(err)
      }
    }
  }
  if parts.length() == 0 {
    return self.contradiction(
      last_contra.unwrap_or("all anyOf/oneOf branches are unsatisfiable"),
    )
  }
  if parts.length() == 1 {
    return Ok(parts[0])
  }
  if parts.length() > max_layer1_union_alts {
    return Err(
      UnsupportedSchema(
        "Layer 1 anyOf/oneOf exceeds maximum branch limit (\{max_layer1_union_alts})",
      ),
    )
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
            self.depth,
            self.work_steps,
            self.match_cache,
          ) {
          Ok(true) => ()
          Ok(false) =>
            return self.contradiction(
              "const value violates sibling schema constraints",
            )
          Err(e) => return Err(e)
        }
      }
      let lit = match json_value_to_gbnf(val, self, self.depth) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      return Ok("(\{lit})")
    }
    None => ()
  }
  match obj.get("enum") {
    Some(Array(vals)) => {
      if vals.length() == 0 {
        return Err(UnsupportedSchema("enum cannot be empty"))
      }
      let check_siblings = has_non_metadata_siblings(obj, "enum")
      let sibling_schema = if check_siblings {
        Json::object(clone_map_without_key(obj, "enum"))
      } else {
        Json::boolean(true)
      }
      let valid_vals : Array[Json] = []
      let seen_vals : Map[String, Bool] = Map([])
      for v in vals {
        let ok_v = if check_siblings {
          let visiting : Map[String, Bool] = Map([])
          match
            validate_json_against_schema(
              v,
              sibling_schema,
              self.root_doc,
              visiting,
              self.depth,
              self.work_steps,
              self.match_cache,
            ) {
            Ok(ok) => ok
            Err(e) => return Err(e)
          }
        } else {
          true
        }
        if ok_v {
          let vk = match json_canon_key_schema(v, self.work_steps) {
            Ok(k) => k
            Err(e) => return Err(e)
          }
          if !seen_vals.contains(vk) {
            seen_vals[vk] = true
            valid_vals.push(v)
          }
        }
      }
      if valid_vals.length() == 0 {
        return self.contradiction(
          "enum has no values satisfying sibling schema constraints",
        )
      }
      if valid_vals.length() > max_layer1_union_alts {
        return Err(
          UnsupportedSchema(
            "Layer 1 enum exceeds maximum branch limit (\{max_layer1_union_alts})",
          ),
        )
      }
      let buf = StringBuilder()
      for i = 0; i < valid_vals.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(" | ")
        }
        let lit = match json_value_to_gbnf(valid_vals[i], self, self.depth) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        buf.write_string(lit)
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
      let mut last_contra : String? = None
      for i = 0; i < types.length(); i = i + 1 {
        match types[i] {
          String(t) => {
            self.last_err_unsatisfiable = false
            let saved_len = self.rule_order.length()
            match self.compile_type_name(t, obj, "\{name_hint}-\{t}") {
              Ok(e) => parts.push(e)
              Err(UnsupportedSchema(msg)) if self.last_err_unsatisfiable => {
                self.rollback_rules_to(saved_len)
                self.last_err_unsatisfiable = false
                last_contra = Some(msg)
              }
              Err(err) => {
                self.last_err_unsatisfiable = false
                return Err(err)
              }
            }
          }
          _ =>
            return Err(
              UnsupportedSchema("entries in type array must be strings"),
            )
        }
      }
      if parts.length() == 0 {
        return self.contradiction(
          last_contra.unwrap_or("all branches of type array are unsatisfiable"),
        )
      }
      if parts.length() == 1 {
        return Ok(parts[0])
      }
      if parts.length() > max_layer1_union_alts {
        return Err(
          UnsupportedSchema(
            "Layer 1 allOf/anyOf exceeds maximum branch limit (\{max_layer1_union_alts})",
          ),
        )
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
      // Draft 2020-12 §7.6.1: when `"type"` is omitted, type-specific keywords apply ONLY
      // to instances of that primitive type; all other 5 JSON primitive types remain valid.
      if has_obj {
        self.need_generic_value()
        let saved_len = self.rule_order.length()
        let r_expr = match self.compile_object(obj, name_hint) {
          Ok(e) => "\{e} | array | string | number | boolean | null"
          Err(_) if self.last_err_unsatisfiable => {
            self.rollback_rules_to(saved_len)
            self.last_err_unsatisfiable = false
            "array | string | number | boolean | null"
          }
          Err(e) => {
            self.last_err_unsatisfiable = false
            return Err(e)
          }
        }
        let rule_name = self.fresh_name("\{name_hint}-untyped-obj")
        let _ = self.add_rule(rule_name, r_expr)
        return Ok(rule_name)
      }
      if has_arr {
        self.need_generic_value()
        let saved_len = self.rule_order.length()
        let r_expr = match self.compile_array(obj, name_hint) {
          Ok(e) => "object | \{e} | string | number | boolean | null"
          Err(_) if self.last_err_unsatisfiable => {
            self.rollback_rules_to(saved_len)
            self.last_err_unsatisfiable = false
            "object | string | number | boolean | null"
          }
          Err(e) => {
            self.last_err_unsatisfiable = false
            return Err(e)
          }
        }
        let rule_name = self.fresh_name("\{name_hint}-untyped-arr")
        let _ = self.add_rule(rule_name, r_expr)
        return Ok(rule_name)
      }
      if has_str {
        self.need_generic_value()
        let saved_len = self.rule_order.length()
        let r_expr = match self.compile_string(obj, name_hint) {
          Ok(e) => "object | array | \{e} | number | boolean | null"
          Err(_) if self.last_err_unsatisfiable => {
            self.rollback_rules_to(saved_len)
            self.last_err_unsatisfiable = false
            "object | array | number | boolean | null"
          }
          Err(e) => {
            self.last_err_unsatisfiable = false
            return Err(e)
          }
        }
        let rule_name = self.fresh_name("\{name_hint}-untyped-str")
        let _ = self.add_rule(rule_name, r_expr)
        return Ok(rule_name)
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
  self.last_err_unsatisfiable = false
  if self.depth >= max_schema_compile_depth {
    return Err(
      UnsupportedSchema(
        "maximum Layer 1 schema nesting depth (\{max_schema_compile_depth}) exceeded",
      ),
    )
  }
  match self.check_work_step() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  self.depth += 1
  let res = self.compile_node_inner(node, name_hint)
  self.depth -= 1
  res
}

///|
fn SchemaCompiler::compile_node_inner(
  self : SchemaCompiler,
  node : Json,
  name_hint : String,
) -> Result[String, SchemaError] {
  let obj = match node {
    True => {
      self.need_generic_value()
      return Ok("value")
    }
    False => return self.contradiction("schema 'false' is unsatisfiable")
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
fn compile_json_schema_with_gbnf(
  schema_str : String,
) -> Result[(String, CompiledGrammar), SchemaError] {
  let doc = match parse_json_exact(schema_str) {
    Ok(d) => d
    Err(e) => return Err(InvalidJson(e))
  }
  // Strict Fail-Closed (Draft 2020-12 Core §8.1.2): Layer 1 pure GBNF implements
  // standard JSON Schema Draft 2020-12 semantics only. Reject legacy drafts
  // (Draft-04/06/07/2019-09 whose `$ref`/sibling rules differ), restricted
  // single-vocabulary dialects (`meta/core`, `meta/applicator`, etc.), custom
  // metaschemas, and root self-overrides (`$id` + `$vocabulary`) that alter the
  // effective Draft 2020-12 vocabulary set.
  match doc {
    Object(obj) => {
      match obj.get("$schema") {
        Some(String(s)) => {
          let norm = strip_empty_fragment(s)
          if norm != "https://json-schema.org/draft/2020-12/schema" {
            return Err(
              UnsupportedSchema(
                "unsupported or non-Draft-2020-12 $schema dialect '\{s}' in Layer 1 pure GBNF (use SchemaDecoder)",
              ),
            )
          }
        }
        Some(_) =>
          return Err(UnsupportedSchema("'$schema' must be a JSON string"))
        None => ()
      }
      // Strict Fail-Closed (Draft 2020-12 Core §8.2.1): embedded `$id` subschemas establish
      // independent base URIs / `$defs` scopes that require resource-aware Layer 2 `SchemaDecoder`.
      if schema_has_embedded_id(doc, true) {
        return Err(
          UnsupportedSchema(
            "embedded $id resource boundaries are unsupported in Layer 1 pure GBNF (use SchemaDecoder)",
          ),
        )
      }
      if obj.contains("$schema") ||
        obj.contains("$id") ||
        obj.contains("$vocabulary") {
        let reg = match SchemaRegistry::new(doc, Map([])) {
          Ok(r) => r
          Err(msg) => return Err(UnsupportedSchema(msg))
        }
        let eff_vocab = match
          resolve_schema_resource_vocab(
            reg,
            reg.root_res,
            false,
            default_vocab_config(false),
          ) {
          Ok(v) => v
          Err(_) =>
            return Err(
              UnsupportedSchema(
                "effective $schema dialect declares unsupported required vocabularies in Layer 1 pure GBNF (use SchemaDecoder)",
              ),
            )
        }
        let (has_app, has_uneval, has_content) = reg.lookup_vocab_flags(
          reg.root_res.dialect_schema_uri,
        )
        if !eff_vocab.applicator ||
          !eff_vocab.unevaluated ||
          !eff_vocab.validation ||
          eff_vocab.format_assertion ||
          eff_vocab.format_assertion_vocab ||
          !has_app ||
          !has_uneval ||
          !has_content {
          return Err(
            UnsupportedSchema(
              "effective $schema dialect alters standard Draft 2020-12 vocabularies and is unsupported in Layer 1 pure GBNF (use SchemaDecoder)",
            ),
          )
        }
      }
    }
    _ => ()
  }
  let compiler = SchemaCompiler::new(doc)
  // Validate the entire schema document's keyword shapes, nested subschemas, and
  // reachable internal `#...` `$ref` targets ONCE in O(N) (bounded by
  // `max_schema_compile_depth` and `work_steps`) so direct compilation, `$ref`
  // targets, and `allOf`/`maxItems: 0` paths enforce identical diagnostics.
  let shape_trie = ShapePtrTrie::new()
  match
    validate_schema_node_shape(
      doc,
      doc,
      0,
      compiler.work_steps,
      shape_trie,
      None,
    ) {
    Ok(_) => ()
    Err(err) => return Err(err)
  }
  let root_expr = match compiler.compile_node(doc, "root-body") {
    Ok(e) => e
    Err(err) => return Err(err)
  }
  let gbnf = compiler.assemble_gbnf(root_expr)
  let cg = match compile(gbnf) {
    Ok(c) => c
    Err(e) => return Err(CompileFailure(e))
  }
  if GrammarState::new(cg).stack_limit_exceeded() || cg.has_unexpandable_rule() {
    return Err(
      UnsupportedSchema(
        "compiled Layer 1 grammar exceeds safe active-stack threshold (\{max_active_stacks - 64} of \{max_active_stacks} max_active_stacks)",
      ),
    )
  }
  Ok((gbnf, cg))
}

///|
/// Compile a JSON Schema document string into canonical GBNF grammar text.
pub fn json_schema_to_gbnf(schema_str : String) -> Result[String, SchemaError] {
  match compile_json_schema_with_gbnf(schema_str) {
    Ok((gbnf, _)) => Ok(gbnf)
    Err(err) => Err(err)
  }
}

///|
/// Compile a JSON Schema directly into a ready-to-run `CompiledGrammar`.
pub fn compile_json_schema(
  schema_str : String,
) -> Result[CompiledGrammar, SchemaError] {
  match compile_json_schema_with_gbnf(schema_str) {
    Ok((_, cg)) => Ok(cg)
    Err(err) => Err(err)
  }
}
