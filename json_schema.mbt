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
fn json_int_opt(obj : Map[String, Json], key : String) -> Int32? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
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
fn SchemaCompiler::compile_string(
  self : SchemaCompiler,
  obj : Map[String, Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  self.need_ws()
  match obj.get("format") {
    Some(String("date")) => {
      if !self.used_primitives.contains("fmt-date") {
        self.used_primitives["fmt-date"] = true
        let _ = self.add_rule(
          "fmt-date", "\"\\\"\" [0-9]{4} \"-\" (\"0\" [1-9] | \"1\" [0-2]) \"-\" (\"0\" [1-9] | [12] [0-9] | \"3\" [01]) \"\\\"\" ws",
        )
      }
      return Ok("fmt-date")
    }
    Some(String("uuid")) => {
      if !self.used_primitives.contains("fmt-uuid") {
        self.used_primitives["fmt-uuid"] = true
        let _ = self.add_rule(
          "fmt-uuid", "\"\\\"\" [0-9a-fA-F]{8} \"-\" [0-9a-fA-F]{4} \"-\" [0-9a-fA-F]{4} \"-\" [0-9a-fA-F]{4} \"-\" [0-9a-fA-F]{12} \"\\\"\" ws",
        )
      }
      return Ok("fmt-uuid")
    }
    Some(String("date-time")) => {
      if !self.used_primitives.contains("fmt-datetime") {
        self.used_primitives["fmt-datetime"] = true
        let _ = self.add_rule(
          "fmt-datetime", "\"\\\"\" [0-9]{4} \"-\" (\"0\" [1-9] | \"1\" [0-2]) \"-\" (\"0\" [1-9] | [12] [0-9] | \"3\" [01]) \"T\" ([01] [0-9] | \"2\" [0-3]) \":\" [0-5] [0-9] \":\" [0-5] [0-9] (\".\" [0-9]+)? (\"Z\" | [+-] ([01] [0-9] | \"2\" [0-3]) \":\" [0-5] [0-9]) \"\\\"\" ws",
        )
      }
      return Ok("fmt-datetime")
    }
    Some(String("email")) => {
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
  let min_len = json_int_opt(obj, "minLength")
  let max_len = json_int_opt(obj, "maxLength")
  match (min_len, max_len) {
    (None, None) => {
      self.need_string()
      Ok("string")
    }
    _ => {
      self.need_char()
      let lo = min_len.unwrap_or(0)
      if lo < 0 {
        return Err(UnsupportedSchema("minLength must be non-negative"))
      }
      match max_len {
        Some(hi) if hi < lo =>
          return Err(
            UnsupportedSchema("maxLength cannot be smaller than minLength"),
          )
        _ => ()
      }
      let q = format_quant(lo, max_len)
      let rule_name = self.fresh_name("\{name_hint}-str")
      let _ = self.add_rule(rule_name, "\"\\\"\" char\{q} \"\\\"\" ws")
      Ok(rule_name)
    }
  }
}

///|
fn SchemaCompiler::compile_object(
  self : SchemaCompiler,
  obj : Map[String, Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  self.need_ws()
  let props = match obj.get("properties") {
    Some(Object(p)) => p
    _ => {
      self.need_generic_value()
      return Ok("object")
    }
  }
  let req_set : Map[String, Bool] = Map([])
  match obj.get("required") {
    Some(Array(req_arr)) =>
      for item in req_arr {
        match item {
          String(k) => req_set[k] = true
          _ => ()
        }
      }
    _ => ()
  }
  let req_kv_rules : Array[String] = []
  let opt_kv_rules : Array[String] = []
  let prop_keys : Array[String] = []
  props.each(fn(k, _) { prop_keys.push(k) })
  for k in prop_keys {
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
  if req_kv_rules.length() == 0 && opt_kv_rules.length() == 0 {
    return Ok("\"{\" ws \"}\" ws")
  }
  let buf = StringBuilder()
  buf.write_string("\"{\" ws ")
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
  let min_items = json_int_opt(obj, "minItems").unwrap_or(0)
  let max_items = json_int_opt(obj, "maxItems")
  if min_items < 0 {
    return Err(UnsupportedSchema("minItems must be non-negative"))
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
fn SchemaCompiler::compile_type_name(
  self : SchemaCompiler,
  type_name : String,
  obj : Map[String, Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  match type_name {
    "string" => self.compile_string(obj, name_hint)
    "integer" => {
      self.need_integer()
      Ok("integer")
    }
    "number" => {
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
fn SchemaCompiler::compile_node(
  self : SchemaCompiler,
  node : Json,
  name_hint : String,
) -> Result[String, SchemaError] {
  let obj = match node {
    Object(m) => m
    _ => return Err(UnsupportedSchema("JSON Schema node must be a JSON object"))
  }
  match obj.get("$ref") {
    Some(String(ref_str)) => return self.compile_ref(ref_str)
    _ => ()
  }
  match obj.get("const") {
    Some(val) => return Ok("(\{json_value_to_gbnf(val, self)})")
    None => ()
  }
  match obj.get("enum") {
    Some(Array(vals)) => {
      if vals.length() == 0 {
        return Err(UnsupportedSchema("enum cannot be empty"))
      }
      let buf = StringBuilder()
      for i = 0; i < vals.length(); i = i + 1 {
        if i > 0 {
          buf.write_string(" | ")
        }
        buf.write_string(json_value_to_gbnf(vals[i], self))
      }
      let rule_name = self.fresh_name("\{name_hint}-enum")
      let _ = self.add_rule(rule_name, buf.to_string())
      return Ok(rule_name)
    }
    _ => ()
  }
  match obj.get("anyOf") {
    Some(Array(variants)) =>
      return self.compile_union(variants, "\{name_hint}-anyof")
    _ => ()
  }
  match obj.get("oneOf") {
    Some(Array(variants)) =>
      return self.compile_union(variants, "\{name_hint}-oneof")
    _ => ()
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
      if obj.contains("properties") {
        return self.compile_object(obj, name_hint)
      }
      self.need_generic_value()
      Ok("value")
    }
    Some(other) =>
      Err(UnsupportedSchema("unsupported schema type: \{other.stringify()}"))
  }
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
  let buf = StringBuilder()
  buf.write_string("root ::= ws \{root_expr}")
  for name in compiler.rule_order {
    match compiler.rules.get(name) {
      Some(body) => {
        buf.write_char('\n')
        buf.write_string("\{name} ::= \{body}")
      }
      None => ()
    }
  }
  Ok(buf.to_string())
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
