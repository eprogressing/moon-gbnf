///|
/// Static domain GBNF over-approximation builder and cloneable character-by-character
/// incremental JSON parser for Layer 2 Draft 2020-12 constrained decoding.

///|
/// Bitmask constants for the 6 JSON value domains in static GBNF over-approximation.
let dom_object : Int32 = 1

///|
let dom_array : Int32 = 2

///|
let dom_string : Int32 = 4

///|
let dom_number : Int32 = 8

///|
let dom_boolean : Int32 = 16

///|
let dom_null : Int32 = 32

///|
let dom_all : Int32 = 63

///|
/// Map a JSON Schema `"type"` string to its static domain bitmask.
/// Both `"number"` and `"integer"` map to `dom_number` because Draft 2020-12
/// accepts fractional/exponential integer representations such as `1.0`, `1e2`, and `1.5e1`.
fn domain_mask_for_type_name(name : String) -> Int32 {
  match name {
    "object" => dom_object
    "array" => dom_array
    "string" => dom_string
    "number" | "integer" => dom_number
    "boolean" => dom_boolean
    "null" => dom_null
    _ => 0
  }
}

///|
/// Map a concrete JSON value to its single-bit static domain bitmask.
fn domain_mask_for_json_value(val : Json) -> Int32 {
  match val {
    Object(_) => dom_object
    Array(_) => dom_array
    String(_) => dom_string
    Number(_, ..) => dom_number
    True | False => dom_boolean
    Null => dom_null
  }
}

///|
/// Compute a sound static root domain bitmask for a Draft 2020-12 JSON Schema.
/// Returns `dom_all` whenever no tighter root type constraint is statically guaranteed
/// or when constraints are mutually contradictory (so GBNF compilation always succeeds).
fn schema_root_domain_mask(schema : Json) -> Int32 {
  let obj = match schema {
    Object(m) => m
    _ => return dom_all
  }
  let mut mask = dom_all
  match obj.get("type") {
    Some(String(t)) => {
      let tm = domain_mask_for_type_name(t)
      if tm != 0 {
        mask = mask & tm
      }
    }
    Some(Array(types)) =>
      if types.length() > 0 {
        let mut union_mask = 0
        let mut all_valid = true
        for item in types {
          match item {
            String(t) => {
              let tm = domain_mask_for_type_name(t)
              if tm == 0 {
                all_valid = false
                break
              }
              union_mask = union_mask | tm
            }
            _ => {
              all_valid = false
              break
            }
          }
        }
        if all_valid && union_mask != 0 {
          mask = mask & union_mask
        }
      }
    _ => ()
  }
  match obj.get("const") {
    Some(v) => mask = mask & domain_mask_for_json_value(v)
    None => ()
  }
  match obj.get("enum") {
    Some(Array(items)) =>
      if items.length() > 0 {
        let mut union_mask = 0
        for item in items {
          union_mask = union_mask | domain_mask_for_json_value(item)
        }
        if union_mask != 0 {
          mask = mask & union_mask
        }
      }
    _ => ()
  }
  if mask == 0 {
    dom_all
  } else {
    mask
  }
}

///|
/// Build a sound, lossless GBNF over-approximation grammar for a Layer 2 JSON Schema,
/// respecting whether the Draft 2020-12 `validation` vocabulary is enabled.
fn build_layer2_domain_gbnf(
  schema : Json,
  validation_enabled~ : Bool = true,
) -> String {
  let mask = if validation_enabled {
    schema_root_domain_mask(schema)
  } else {
    dom_all
  }
  // Optional sound narrowing for homogeneous root arrays (`type: "array"` + `items` without `prefixItems`).
  // Never narrow if `items` declares `$id` or `$schema` (which may switch vocabularies).
  let mut root_array_item_mask = dom_all
  if validation_enabled && mask == dom_array {
    match schema {
      Object(obj) if !obj.contains("prefixItems") =>
        match obj.get("items") {
          Some(Object(item_obj) as item_s) if !item_obj.contains("$id") &&
            !item_obj.contains("$schema") => {
            let im = schema_root_domain_mask(item_s)
            if im != 0 && im != dom_all {
              root_array_item_mask = im
            }
          }
          _ => ()
        }
      _ => ()
    }
  }
  let buf = StringBuilder()
  let domain_expr = fn(m : Int32) -> String {
    if m == dom_all {
      return "value"
    }
    let alts : Array[String] = []
    if (m & dom_object) != 0 {
      alts.push("object")
    }
    if (m & dom_array) != 0 {
      alts.push("array")
    }
    if (m & dom_string) != 0 {
      alts.push("string")
    }
    if (m & dom_number) != 0 {
      alts.push("number")
    }
    if (m & dom_boolean) != 0 {
      alts.push("boolean")
    }
    if (m & dom_null) != 0 {
      alts.push("null")
    }
    if alts.length() == 1 {
      alts[0]
    } else {
      let ab = StringBuilder()
      ab.write_char('(')
      for i = 0; i < alts.length(); i = i + 1 {
        if i > 0 {
          ab.write_string(" | ")
        }
        ab.write_string(alts[i])
      }
      ab.write_char(')')
      ab.to_string()
    }
  }
  if mask == dom_array && root_array_item_mask != dom_all {
    let item_nt = domain_expr(root_array_item_mask)
    buf.write_string(
      "root ::= ws \"[\" ws (\{item_nt} ws (\",\" ws \{item_nt} ws)*)? \"]\" ws\n",
    )
  } else {
    buf.write_string("root ::= ws \{domain_expr(mask)} ws\n")
  }
  buf.write_string("ws ::= [ \\t\\n\\r]*\n")
  let need_containers = if mask == dom_array && root_array_item_mask != dom_all {
    (root_array_item_mask & (dom_object | dom_array)) != 0
  } else {
    mask == dom_all || (mask & (dom_object | dom_array)) != 0
  }
  let eff_mask = if mask == dom_array && root_array_item_mask != dom_all {
    root_array_item_mask
  } else {
    mask
  }
  if need_containers {
    buf.write_string(
      "value ::= object | array | string | number | boolean | null\n",
    )
    buf.write_string(
      "object ::= \"{\" ws (string ws \":\" ws value ws (\",\" ws string ws \":\" ws value ws)*)? \"}\"\n",
    )
    buf.write_string(
      "array ::= \"[\" ws (value ws (\",\" ws value ws)*)? \"]\"\n",
    )
  }
  if need_containers || (eff_mask & dom_string) != 0 {
    buf.write_string("string ::= \"\\\"\" char* \"\\\"\"\n")
    buf.write_string(
      "char ::= [^\"\\\\\\x00-\\x1F] | \"\\\\\" ([\"\\\\bfnrt/] | \"u\" [0-9a-fA-F]{4})\n",
    )
  }
  if need_containers || (eff_mask & dom_number) != 0 {
    buf.write_string(
      "number ::= \"-\"? (\"0\" | [1-9] [0-9]*) (\".\" [0-9]+)? ([eE] [+-]? [0-9]+)?\n",
    )
  }
  if need_containers || (eff_mask & dom_boolean) != 0 {
    buf.write_string("boolean ::= \"true\" | \"false\"\n")
  }
  if need_containers || (eff_mask & dom_null) != 0 {
    buf.write_string("null ::= \"null\"\n")
  }
  buf.to_string()
}

///|
/// A single path segment identifying a location within a JSON document.
#derive(Debug, Eq)
pub(all) enum PathSeg {
  /// Object property name segment.
  Key(String)
  /// Zero-based array element index segment.
  Index(Int32)
}

///|
/// Format a `PathSeg` for human-readable diagnostics.
pub impl Show for PathSeg with fn output(self, logger) {
  match self {
    Key(k) => logger.write_string("Key(\{Json::string(k).stringify()})")
    Index(i) => logger.write_string("Index(\{i})")
  }
}

///|
/// Structured boundary events emitted incrementally as JSON tokens complete.
pub(all) enum IncJsonEvent {
  /// An object key string just closed (at closing `"` before `:`).
  /// Arguments: `(object_path, key_name, existing_keys_before_this_key, is_duplicate_key)`.
  KeyClosed(Array[PathSeg], String, Array[String], Bool)
  /// A property value inside an object just closed.
  /// Arguments: `(object_path, key_name, value_json, completed_props_including_this)`.
  PropertyValueClosed(Array[PathSeg], String, Json, Map[String, Json])
  /// An array element just closed.
  /// Arguments: `(array_path, index, value_json, completed_items_including_this)`.
  ArrayItemClosed(Array[PathSeg], Int32, Json, Array[Json])
  /// An object just closed at `}`.
  /// Arguments: `(object_path, object_json)`.
  ObjectClosed(Array[PathSeg], Json)
  /// An array just closed at `]`.
  /// Arguments: `(array_path, array_json)`.
  ArrayClosed(Array[PathSeg], Json)
  /// The top-level root JSON value just completed (including primitives).
  RootClosed(Json)
}

///|
fn write_path_segs(logger : &Logger, path : Array[PathSeg]) -> Unit {
  logger.write_char('[')
  for i = 0; i < path.length(); i = i + 1 {
    if i > 0 {
      logger.write_string(", ")
    }
    match path[i] {
      Key(k) => logger.write_string("Key(\{Json::string(k).stringify()})")
      Index(idx) => logger.write_string("Index(\{idx})")
    }
  }
  logger.write_char(']')
}

///|
fn write_string_list(logger : &Logger, items : Array[String]) -> Unit {
  logger.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      logger.write_string(", ")
    }
    logger.write_string(Json::string(items[i]).stringify())
  }
  logger.write_char(']')
}

///|
/// Format an `IncJsonEvent` for diagnostics and debugging.
pub impl Show for IncJsonEvent with fn output(self, logger) {
  match self {
    KeyClosed(path, key, existing, is_dup) => {
      logger.write_string("KeyClosed(")
      write_path_segs(logger, path)
      logger.write_string(", \{Json::string(key).stringify()}, ")
      write_string_list(logger, existing)
      logger.write_string(", \{is_dup})")
    }
    PropertyValueClosed(path, key, val, props) => {
      logger.write_string("PropertyValueClosed(")
      write_path_segs(logger, path)
      logger.write_string(
        ", \{Json::string(key).stringify()}, \{val.stringify()}, \{props.length()} props)",
      )
    }
    ArrayItemClosed(path, idx, val, items) => {
      logger.write_string("ArrayItemClosed(")
      write_path_segs(logger, path)
      logger.write_string(
        ", \{idx}, \{val.stringify()}, \{items.length()} items)",
      )
    }
    ObjectClosed(path, obj) => {
      logger.write_string("ObjectClosed(")
      write_path_segs(logger, path)
      logger.write_string(", \{obj.stringify()})")
    }
    ArrayClosed(path, arr) => {
      logger.write_string("ArrayClosed(")
      write_path_segs(logger, path)
      logger.write_string(", \{arr.stringify()})")
    }
    RootClosed(val) => logger.write_string("RootClosed(\{val.stringify()})")
  }
}

///|
priv enum RootPhase {
  BeforeRoot
  RootActive
  RootDone
}

///|
priv enum ObjPhase {
  ObjExpectKeyOrClose
  ObjExpectColon
  ObjExpectValue
  ObjExpectCommaOrClose
  ObjExpectKey
}

///|
priv enum ArrPhase {
  ArrExpectValueOrClose
  ArrExpectCommaOrClose
  ArrExpectValue
}

///|
priv enum ContainerFrame {
  ObjFrame(
    Map[String, Json],
    Array[String],
    Map[String, Bool],
    String?,
    ObjPhase,
  )
  ArrFrame(Array[Json], ArrPhase, Array[Int32], Map[String, Bool])
}

///|
priv enum StrState {
  StrNormal
  StrEscape
  StrUnicode(Int32, Int32)
}

///|
priv enum NumState {
  NumAfterMinus
  NumZero
  NumIntDigits
  NumAfterDot
  NumFracDigits
  NumAfterExp
  NumAfterExpSign
  NumExpDigits
}

///|
priv enum LiteralKind {
  LitTrue
  LitFalse
  LitNull
}

///|
priv enum TokenMode {
  TokenNone
  // (is_key, str_state, raw_buf, decoded_cp_len, surr_state: 0=ok, 1=pending_hi, 2=invalid)
  InString(Bool, StrState, Array[Char], Int32, Int32)
  InNumber(NumState, Array[Char])
  InLiteral(LiteralKind, Int32)
}

///|
/// Reversible single-step undo operations recorded during internal `SchemaDecoder`
/// transactions (`begin_tx` / `commit_tx` / `rollback_tx`), eliminating O(N^2) container
/// prefix cloning during character-by-character and token-by-token Layer 2 decoding.
priv enum IncUndoOp {
  PopStack
  PushStack(ContainerFrame)
  SetFrame(Int32, ContainerFrame)
  PopKeyOrder(Int32, String)
  RestoreProp(Int32, String, Json?)
  PopArrItem(Int32)
  SetArrContainsCount(Int32, Int32, Int32, Int32)
  RemoveArrUniqueKey(Int32, String)
  TruncateBuf(Array[Char], Int32)
}

///|
priv struct IncCheckpoint {
  phase : RootPhase
  token_mode : TokenMode
  root_value : Json?
  in_error : Bool
  ops_len : Int32
}

///|
/// Cloneable, zero-FFI character-by-character incremental JSON parser.
///
/// Tracks partial JSON structure, active container paths, duplicate keys, and exact
/// numeric representations while emitting `IncJsonEvent` boundary notifications as
/// tokens close. Use `clone()` for zero-interference speculative lookahead.
struct IncJsonState {
  mut phase : RootPhase
  mut stack : Array[ContainerFrame]
  mut token_mode : TokenMode
  mut root_value : Json?
  mut in_error : Bool
  snapshot_events : Bool
  mut tx_depth : Int32
  mut undo_ops : Array[IncUndoOp]?
}

///|
/// Create a fresh incremental JSON parser ready to consume a root JSON document.
pub fn IncJsonState::new() -> IncJsonState {
  {
    phase: BeforeRoot,
    stack: [],
    token_mode: TokenNone,
    root_value: None,
    in_error: false,
    snapshot_events: true,
    tx_depth: 0,
    undo_ops: None,
  }
}

///|
/// Internal constructor used by `SchemaDecoder` (which never mutates event payloads),
/// avoiding O(N^2) prefix container cloning on large JSON arrays and objects.
fn IncJsonState::new_internal() -> IncJsonState {
  {
    phase: BeforeRoot,
    stack: [],
    token_mode: TokenNone,
    root_value: None,
    in_error: false,
    snapshot_events: false,
    tx_depth: 0,
    undo_ops: None,
  }
}

///|
fn IncJsonState::record_undo(self : IncJsonState, op : IncUndoOp) -> Unit {
  match self.undo_ops {
    Some(ops) => ops.push(op)
    None => ()
  }
}

///|
fn IncJsonState::push_buf_char(
  self : IncJsonState,
  buf : Array[Char],
  c : Char,
) -> Unit {
  match self.undo_ops {
    Some(ops) => ops.push(TruncateBuf(buf, buf.length()))
    None => ()
  }
  buf.push(c)
}

///|
fn IncJsonState::begin_tx(self : IncJsonState) -> IncCheckpoint {
  let ops_len = match self.undo_ops {
    Some(ops) => ops.length()
    None => {
      self.undo_ops = Some([])
      0
    }
  }
  self.tx_depth += 1
  {
    phase: self.phase,
    token_mode: self.token_mode,
    root_value: self.root_value,
    in_error: self.in_error,
    ops_len,
  }
}

///|
fn IncJsonState::commit_tx(self : IncJsonState, _cp : IncCheckpoint) -> Unit {
  if self.tx_depth > 0 {
    self.tx_depth -= 1
  }
  if self.tx_depth == 0 {
    self.undo_ops = None
  }
}

///|
fn IncJsonState::rollback_tx(self : IncJsonState, cp : IncCheckpoint) -> Unit {
  match self.undo_ops {
    Some(ops) =>
      while ops.length() > cp.ops_len {
        match ops.pop() {
          None => break
          Some(PopStack) => {
            let _ = self.stack.pop()
          }
          Some(PushStack(frame)) => self.stack.push(frame)
          Some(SetFrame(idx, old_frame)) => self.stack[idx] = old_frame
          Some(PopKeyOrder(idx, k)) =>
            match self.stack[idx] {
              ObjFrame(_, key_order, seen_keys, _, _) => {
                let _ = key_order.pop()
                seen_keys.remove(k)
              }
              _ => ()
            }
          Some(RestoreProp(idx, k, prev_v)) =>
            match self.stack[idx] {
              ObjFrame(props, _, _, _, _) =>
                match prev_v {
                  Some(v) => props[k] = v
                  None => props.remove(k)
                }
              _ => ()
            }
          Some(PopArrItem(idx)) =>
            match self.stack[idx] {
              ArrFrame(items, _, _, _) => {
                let _ = items.pop()
              }
              _ => ()
            }
          Some(SetArrContainsCount(idx, slot, old_val, old_len)) =>
            match self.stack[idx] {
              ArrFrame(_, _, counts, _) => {
                if slot < old_len {
                  counts[slot] = old_val
                }
                while counts.length() > old_len {
                  let _ = counts.pop()
                }
              }
              _ => ()
            }
          Some(RemoveArrUniqueKey(idx, key)) =>
            match self.stack[idx] {
              ArrFrame(_, _, _, unique_keys) => unique_keys.remove(key)
              _ => ()
            }
          Some(TruncateBuf(buf, old_len)) =>
            while buf.length() > old_len {
              let _ = buf.pop()
            }
        }
      }
    None => ()
  }
  if self.tx_depth > 0 {
    self.tx_depth -= 1
  }
  if self.tx_depth == 0 {
    self.undo_ops = None
  }
  self.phase = cp.phase
  self.token_mode = cp.token_mode
  self.root_value = cp.root_value
  self.in_error = cp.in_error
}

///|
/// Reset this parser back to its clean initial state.
pub fn IncJsonState::reset(self : IncJsonState) -> Unit {
  self.phase = BeforeRoot
  self.stack = []
  self.token_mode = TokenNone
  self.root_value = None
  self.in_error = false
  self.tx_depth = 0
  self.undo_ops = None
}

///|
fn clone_chars(src : Array[Char]) -> Array[Char] {
  let out : Array[Char] = Array(capacity=src.length())
  for c in src {
    out.push(c)
  }
  out
}

///|
fn clone_strings(src : Array[String]) -> Array[String] {
  let out : Array[String] = Array(capacity=src.length())
  for s in src {
    out.push(s)
  }
  out
}

///|
priv enum CloneJsonFrame {
  Arr(Array[Json], Array[Json], Int32)
  Obj(Array[(String, Json)], Map[String, Json], Int32)
}

///|
/// Iterative deep clone of a `Json` value using an explicit heap stack so deeply
/// nested arrays/objects never overflow host JS/WASM call stacks.
fn clone_json_deep(root : Json) -> Json {
  let stack : Array[CloneJsonFrame] = []
  let mut cur = root
  while true {
    // Descend into `cur` until we reach a primitive or empty container.
    let mut ready : Json? = None
    while ready is None {
      match cur {
        Array(src) =>
          if src.length() == 0 {
            ready = Some(Json::array([]))
          } else {
            let dst : Array[Json] = Array(capacity=src.length())
            stack.push(Arr(src, dst, 0))
            cur = src[0]
          }
        Object(src_map) => {
          let entries : Array[(String, Json)] = []
          for k, v in src_map {
            entries.push((k, v))
          }
          if entries.length() == 0 {
            ready = Some(Json::object(Map([])))
          } else {
            let dst : Map[String, Json] = Map([])
            stack.push(Obj(entries, dst, 0))
            cur = entries[0].1
          }
        }
        _ => ready = Some(cur)
      }
    }
    let mut val = ready.unwrap()
    // Bubble `val` up into parent frames until a sibling needs descending or stack is empty.
    let mut descend_next = false
    while !descend_next {
      match stack.pop() {
        None => return val
        Some(Arr(src, dst, idx)) => {
          dst.push(val)
          let next_idx = idx + 1
          if next_idx < src.length() {
            stack.push(Arr(src, dst, next_idx))
            cur = src[next_idx]
            descend_next = true
          } else {
            val = Json::array(dst)
          }
        }
        Some(Obj(entries, dst, idx)) => {
          dst[entries[idx].0] = val
          let next_idx = idx + 1
          if next_idx < entries.length() {
            stack.push(Obj(entries, dst, next_idx))
            cur = entries[next_idx].1
            descend_next = true
          } else {
            val = Json::object(dst)
          }
        }
      }
    }
  }
  root
}

///|
fn clone_json_array(src : Array[Json]) -> Array[Json] {
  let out : Array[Json] = Array(capacity=src.length())
  for v in src {
    out.push(clone_json_deep(v))
  }
  out
}

///|
fn clone_json_map(src : Map[String, Json]) -> Map[String, Json] {
  let out : Map[String, Json] = Map([])
  for k, v in src {
    out[k] = clone_json_deep(v)
  }
  out
}

///|
fn clone_bool_map(src : Map[String, Bool]) -> Map[String, Bool] {
  let out : Map[String, Bool] = Map([])
  for k, v in src {
    out[k] = v
  }
  out
}

///|
fn clone_frame(frame : ContainerFrame) -> ContainerFrame {
  match frame {
    ObjFrame(props, key_order, seen_keys, cur_key, obj_phase) =>
      ObjFrame(
        clone_json_map(props),
        clone_strings(key_order),
        clone_bool_map(seen_keys),
        cur_key,
        obj_phase,
      )
    ArrFrame(items, arr_phase, contains_counts, unique_keys) =>
      ArrFrame(
        clone_json_array(items),
        arr_phase,
        contains_counts.copy(),
        clone_bool_map(unique_keys),
      )
  }
}

///|
fn clone_token_mode(mode : TokenMode) -> TokenMode {
  match mode {
    TokenNone => TokenNone
    InString(is_key, str_state, buf, cp_len, surr_state) =>
      InString(is_key, str_state, clone_chars(buf), cp_len, surr_state)
    InNumber(num_state, buf) => InNumber(num_state, clone_chars(buf))
    InLiteral(kind, matched) => InLiteral(kind, matched)
  }
}

///|
/// Create a deep independent copy of this parser state for speculative lookahead.
pub fn IncJsonState::clone(self : IncJsonState) -> IncJsonState {
  let stack_copy : Array[ContainerFrame] = Array(capacity=self.stack.length())
  for frame in self.stack {
    stack_copy.push(clone_frame(frame))
  }
  let root_copy = match self.root_value {
    Some(v) => Some(clone_json_deep(v))
    None => None
  }
  {
    phase: self.phase,
    stack: stack_copy,
    token_mode: clone_token_mode(self.token_mode),
    root_value: root_copy,
    in_error: self.in_error,
    snapshot_events: self.snapshot_events,
    tx_depth: 0,
    undo_ops: None,
  }
}

///|
/// Return `true` iff this parser has encountered a JSON syntax error.
pub fn IncJsonState::is_in_error(self : IncJsonState) -> Bool {
  self.in_error
}

///|
fn is_json_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn is_number_delimiter(c : Char) -> Bool {
  is_json_ws(c) || c == ',' || c == ']' || c == '}'
}

///|
fn is_complete_num_state(ns : NumState) -> Bool {
  match ns {
    NumZero | NumIntDigits | NumFracDigits | NumExpDigits => true
    NumAfterMinus | NumAfterDot | NumAfterExp | NumAfterExpSign => false
  }
}

///|
fn chars_to_string(chars : Array[Char]) -> String {
  let buf = StringBuilder()
  for c in chars {
    buf.write_char(c)
  }
  buf.to_string()
}

///|
fn decode_json_string_body(raw_body : Array[Char]) -> Result[String, String] {
  let buf = StringBuilder()
  buf.write_char('"')
  for c in raw_body {
    buf.write_char(c)
  }
  buf.write_char('"')
  match parse_json_exact(buf.to_string()) {
    Ok(String(s)) => Ok(s)
    Ok(_) => Err("internal error: expected JSON string")
    Err(e) => Err("invalid JSON string: \{e}")
  }
}

///|
fn decode_json_number_raw(raw_chars : Array[Char]) -> Result[Json, String] {
  let raw = chars_to_string(raw_chars)
  match parse_json_exact(raw) {
    Ok(v) => Ok(v)
    Err(e) => Err("invalid JSON number '\{raw}': \{e}")
  }
}

///|
/// Build the path of the container at index `depth` (`0 <= depth < stack.length()`).
fn container_path_at(
  stack : Array[ContainerFrame],
  depth : Int32,
) -> Array[PathSeg] {
  let path : Array[PathSeg] = Array(capacity=depth)
  for i = 0; i < depth; i = i + 1 {
    match stack[i] {
      ObjFrame(_, _, _, Some(k), _) => path.push(PathSeg::Key(k))
      ObjFrame(_, _, _, None, _) => ()
      ArrFrame(items, _, _, _) => path.push(PathSeg::Index(items.length()))
    }
  }
  path
}

///|
fn IncJsonState::fail_err(
  self : IncJsonState,
  msg : String,
) -> Result[Array[IncJsonEvent], String] {
  self.in_error = true
  Err(msg)
}

///|
/// Deliver a completed JSON value to the top container frame (or to root if stack is empty).
fn IncJsonState::deliver_value(
  self : IncJsonState,
  val : Json,
  events : Array[IncJsonEvent],
) -> Result[Unit, String] {
  let depth = self.stack.length()
  if depth == 0 {
    self.root_value = Some(val)
    self.phase = RootDone
    events.push(
      IncJsonEvent::RootClosed(
        if self.snapshot_events {
          clone_json_deep(val)
        } else {
          val
        },
      ),
    )
    return Ok(())
  }
  let top_idx = depth - 1
  let parent_path = container_path_at(self.stack, top_idx)
  match self.stack[top_idx] {
    ObjFrame(props, key_order, seen_keys, Some(k), ObjExpectValue) => {
      self.record_undo(RestoreProp(top_idx, k, props.get(k)))
      self.record_undo(SetFrame(top_idx, self.stack[top_idx]))
      props[k] = val
      self.stack[top_idx] = ObjFrame(
        props,
        key_order,
        seen_keys,
        None,
        ObjExpectCommaOrClose,
      )
      events.push(
        IncJsonEvent::PropertyValueClosed(
          parent_path,
          k,
          if self.snapshot_events {
            clone_json_deep(val)
          } else {
            val
          },
          if self.snapshot_events {
            clone_json_map(props)
          } else {
            props
          },
        ),
      )
      Ok(())
    }
    ArrFrame(items, ArrExpectValueOrClose, counts, ukeys)
    | ArrFrame(items, ArrExpectValue, counts, ukeys) => {
      let item_idx = items.length()
      self.record_undo(PopArrItem(top_idx))
      self.record_undo(SetFrame(top_idx, self.stack[top_idx]))
      items.push(val)
      self.stack[top_idx] = ArrFrame(
        items,
        ArrExpectCommaOrClose,
        counts,
        ukeys,
      )
      events.push(
        IncJsonEvent::ArrayItemClosed(
          parent_path,
          item_idx,
          if self.snapshot_events {
            clone_json_deep(val)
          } else {
            val
          },
          if self.snapshot_events {
            clone_json_array(items)
          } else {
            items
          },
        ),
      )
      Ok(())
    }
    _ => Err("internal error: unexpected container state receiving value")
  }
}

///|
/// Start parsing any JSON value from its first character `c`.
fn IncJsonState::start_value(
  self : IncJsonState,
  c : Char,
) -> Result[Unit, String] {
  match c {
    '{' => {
      self.record_undo(PopStack)
      self.stack.push(ObjFrame(Map([]), [], Map([]), None, ObjExpectKeyOrClose))
      Ok(())
    }
    '[' => {
      self.record_undo(PopStack)
      self.stack.push(ArrFrame([], ArrExpectValueOrClose, [], Map([])))
      Ok(())
    }
    '"' => {
      self.token_mode = InString(false, StrNormal, [], 0, 0)
      Ok(())
    }
    '-' => {
      self.token_mode = InNumber(NumAfterMinus, ['-'])
      Ok(())
    }
    '0' => {
      self.token_mode = InNumber(NumZero, ['0'])
      Ok(())
    }
    '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
      self.token_mode = InNumber(NumIntDigits, [c])
      Ok(())
    }
    't' => {
      self.token_mode = InLiteral(LitTrue, 1)
      Ok(())
    }
    'f' => {
      self.token_mode = InLiteral(LitFalse, 1)
      Ok(())
    }
    'n' => {
      self.token_mode = InLiteral(LitNull, 1)
      Ok(())
    }
    _ => Err("unexpected character '\{c}' while expecting JSON value")
  }
}

///|
/// Process a structural character when `token_mode == TokenNone`.
fn IncJsonState::step_structural(
  self : IncJsonState,
  c : Char,
  events : Array[IncJsonEvent],
) -> Result[Unit, String] {
  match self.phase {
    BeforeRoot => {
      if is_json_ws(c) {
        return Ok(())
      }
      self.phase = RootActive
      self.start_value(c)
    }
    RootDone =>
      if is_json_ws(c) {
        Ok(())
      } else {
        Err("unexpected trailing character '\{c}' after root JSON value")
      }
    RootActive => {
      let depth = self.stack.length()
      if depth == 0 {
        return Err("unexpected character '\{c}' at root")
      }
      if is_json_ws(c) {
        return Ok(())
      }
      let top_idx = depth - 1
      match self.stack[top_idx] {
        ObjFrame(props, key_order, seen_keys, cur_key, obj_phase) =>
          match obj_phase {
            ObjExpectKeyOrClose =>
              if c == '}' {
                let obj_path = container_path_at(self.stack, top_idx)
                self.record_undo(PushStack(self.stack[top_idx]))
                let _ = self.stack.pop()
                let obj_json = Json::object(props)
                events.push(
                  IncJsonEvent::ObjectClosed(
                    obj_path,
                    if self.snapshot_events {
                      clone_json_deep(obj_json)
                    } else {
                      obj_json
                    },
                  ),
                )
                self.deliver_value(obj_json, events)
              } else if c == '"' {
                self.token_mode = InString(true, StrNormal, [], 0, 0)
                Ok(())
              } else {
                Err("expected object key or '}' but got '\{c}'")
              }
            ObjExpectKey =>
              if c == '"' {
                self.token_mode = InString(true, StrNormal, [], 0, 0)
                Ok(())
              } else {
                Err("expected object key string after ',' but got '\{c}'")
              }
            ObjExpectColon =>
              if c == ':' {
                self.record_undo(SetFrame(top_idx, self.stack[top_idx]))
                self.stack[top_idx] = ObjFrame(
                  props,
                  key_order,
                  seen_keys,
                  cur_key,
                  ObjExpectValue,
                )
                Ok(())
              } else {
                Err("expected ':' after object key but got '\{c}'")
              }
            ObjExpectValue => self.start_value(c)
            ObjExpectCommaOrClose =>
              if c == ',' {
                self.record_undo(SetFrame(top_idx, self.stack[top_idx]))
                self.stack[top_idx] = ObjFrame(
                  props,
                  key_order,
                  seen_keys,
                  None,
                  ObjExpectKey,
                )
                Ok(())
              } else if c == '}' {
                let obj_path = container_path_at(self.stack, top_idx)
                self.record_undo(PushStack(self.stack[top_idx]))
                let _ = self.stack.pop()
                let obj_json = Json::object(props)
                events.push(
                  IncJsonEvent::ObjectClosed(
                    obj_path,
                    if self.snapshot_events {
                      clone_json_deep(obj_json)
                    } else {
                      obj_json
                    },
                  ),
                )
                self.deliver_value(obj_json, events)
              } else {
                Err("expected ',' or '}' in object but got '\{c}'")
              }
          }
        ArrFrame(items, arr_phase, counts, ukeys) =>
          match arr_phase {
            ArrExpectValueOrClose =>
              if c == ']' {
                let arr_path = container_path_at(self.stack, top_idx)
                self.record_undo(PushStack(self.stack[top_idx]))
                let _ = self.stack.pop()
                let arr_json = Json::array(items)
                events.push(
                  IncJsonEvent::ArrayClosed(
                    arr_path,
                    if self.snapshot_events {
                      clone_json_deep(arr_json)
                    } else {
                      arr_json
                    },
                  ),
                )
                self.deliver_value(arr_json, events)
              } else {
                self.start_value(c)
              }
            ArrExpectValue => self.start_value(c)
            ArrExpectCommaOrClose =>
              if c == ',' {
                self.record_undo(SetFrame(top_idx, self.stack[top_idx]))
                self.stack[top_idx] = ArrFrame(
                  items,
                  ArrExpectValue,
                  counts,
                  ukeys,
                )
                Ok(())
              } else if c == ']' {
                let arr_path = container_path_at(self.stack, top_idx)
                self.record_undo(PushStack(self.stack[top_idx]))
                let _ = self.stack.pop()
                let arr_json = Json::array(items)
                events.push(
                  IncJsonEvent::ArrayClosed(
                    arr_path,
                    if self.snapshot_events {
                      clone_json_deep(arr_json)
                    } else {
                      arr_json
                    },
                  ),
                )
                self.deliver_value(arr_json, events)
              } else {
                Err("expected ',' or ']' in array but got '\{c}'")
              }
          }
      }
    }
  }
}

///|
/// Feed one Unicode scalar value `c` into the incremental JSON parser.
///
/// Returns `Ok(events)` with all boundary events triggered by `c` (in inner-to-outer
/// completion order), or `Err(msg)` immediately upon encountering invalid JSON syntax.
pub fn IncJsonState::accept_char(
  self : IncJsonState,
  c : Char,
) -> Result[Array[IncJsonEvent], String] {
  if self.in_error {
    return Err("parser is in error state")
  }
  let events : Array[IncJsonEvent] = []
  match self.token_mode {
    TokenNone =>
      match self.step_structural(c, events) {
        Ok(_) => Ok(events)
        Err(e) => self.fail_err(e)
      }
    InString(is_key, str_state, buf, cp_len, surr_state) =>
      match str_state {
        StrNormal => {
          let cp = c.to_int()
          if cp < 0x20 {
            return self.fail_err(
              "unescaped control character U+\{cp} in JSON string",
            )
          }
          if c == '"' {
            self.token_mode = TokenNone
            let decoded = match decode_json_string_body(buf) {
              Ok(s) => s
              Err(e) => return self.fail_err(e)
            }
            if is_key {
              let depth = self.stack.length()
              if depth == 0 {
                return self.fail_err("internal error: key outside object")
              }
              let top_idx = depth - 1
              let obj_path = container_path_at(self.stack, top_idx)
              match self.stack[top_idx] {
                ObjFrame(props, key_order, seen_keys, _, _) => {
                  let is_dup = seen_keys.contains(decoded)
                  let existing = if self.snapshot_events {
                    clone_strings(key_order)
                  } else {
                    key_order
                  }
                  if !is_dup {
                    self.record_undo(PopKeyOrder(top_idx, decoded))
                    seen_keys[decoded] = true
                    key_order.push(decoded)
                  }
                  self.record_undo(SetFrame(top_idx, self.stack[top_idx]))
                  self.stack[top_idx] = ObjFrame(
                    props,
                    key_order,
                    seen_keys,
                    Some(decoded),
                    ObjExpectColon,
                  )
                  events.push(
                    IncJsonEvent::KeyClosed(obj_path, decoded, existing, is_dup),
                  )
                  Ok(events)
                }
                _ => self.fail_err("internal error: key in non-object frame")
              }
            } else {
              match self.deliver_value(Json::string(decoded), events) {
                Ok(_) => Ok(events)
                Err(e) => self.fail_err(e)
              }
            }
          } else if c == '\\' {
            self.push_buf_char(buf, c)
            self.token_mode = InString(
              is_key,
              StrEscape,
              buf,
              cp_len,
              surr_state,
            )
            Ok(events)
          } else {
            self.push_buf_char(buf, c)
            if surr_state == 0 {
              self.token_mode = InString(is_key, StrNormal, buf, cp_len + 1, 0)
            } else {
              self.token_mode = InString(is_key, StrNormal, buf, cp_len, 2)
            }
            Ok(events)
          }
        }
        StrEscape =>
          match c {
            '"' | '\\' | '/' | 'b' | 'f' | 'n' | 'r' | 't' => {
              self.push_buf_char(buf, c)
              if surr_state == 0 {
                self.token_mode = InString(
                  is_key,
                  StrNormal,
                  buf,
                  cp_len + 1,
                  0,
                )
              } else {
                self.token_mode = InString(is_key, StrNormal, buf, cp_len, 2)
              }
              Ok(events)
            }
            'u' => {
              self.push_buf_char(buf, c)
              self.token_mode = InString(
                is_key,
                StrUnicode(0, 0),
                buf,
                cp_len,
                surr_state,
              )
              Ok(events)
            }
            _ =>
              self.fail_err("invalid escape sequence '\\\{c}' in JSON string")
          }
        StrUnicode(count, acc) => {
          let digit = if c >= '0' && c <= '9' {
            c.to_int() - 48
          } else if c >= 'a' && c <= 'f' {
            c.to_int() - 87
          } else if c >= 'A' && c <= 'F' {
            c.to_int() - 55
          } else {
            -1
          }
          if digit >= 0 {
            self.push_buf_char(buf, c)
            let next_acc = (acc << 4) | digit
            if count + 1 < 4 {
              self.token_mode = InString(
                is_key,
                StrUnicode(count + 1, next_acc),
                buf,
                cp_len,
                surr_state,
              )
            } else if surr_state == 0 {
              if next_acc >= 0xD800 && next_acc <= 0xDBFF {
                self.token_mode = InString(is_key, StrNormal, buf, cp_len, 1)
              } else if next_acc >= 0xDC00 && next_acc <= 0xDFFF {
                self.token_mode = InString(is_key, StrNormal, buf, cp_len, 2)
              } else {
                self.token_mode = InString(
                  is_key,
                  StrNormal,
                  buf,
                  cp_len + 1,
                  0,
                )
              }
            } else if surr_state == 1 {
              if next_acc >= 0xDC00 && next_acc <= 0xDFFF {
                self.token_mode = InString(
                  is_key,
                  StrNormal,
                  buf,
                  cp_len + 1,
                  0,
                )
              } else {
                self.token_mode = InString(is_key, StrNormal, buf, cp_len, 2)
              }
            } else {
              self.token_mode = InString(is_key, StrNormal, buf, cp_len, 2)
            }
            Ok(events)
          } else {
            self.fail_err(
              "invalid hex digit '\{c}' in \\uXXXX JSON string escape",
            )
          }
        }
      }
    InNumber(num_state, buf) =>
      match num_state {
        NumAfterMinus =>
          if c == '0' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumZero, buf)
            Ok(events)
          } else if c >= '1' && c <= '9' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumIntDigits, buf)
            Ok(events)
          } else {
            self.fail_err("expected digit after '-' in JSON number, got '\{c}'")
          }
        NumZero =>
          if c == '.' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumAfterDot, buf)
            Ok(events)
          } else if c == 'e' || c == 'E' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumAfterExp, buf)
            Ok(events)
          } else if is_number_delimiter(c) {
            self.token_mode = TokenNone
            let num_json = match decode_json_number_raw(buf) {
              Ok(v) => v
              Err(e) => return self.fail_err(e)
            }
            match self.deliver_value(num_json, events) {
              Ok(_) => ()
              Err(e) => return self.fail_err(e)
            }
            match self.step_structural(c, events) {
              Ok(_) => Ok(events)
              Err(e) => self.fail_err(e)
            }
          } else {
            self.fail_err(
              "unexpected character '\{c}' after leading '0' in JSON number",
            )
          }
        NumIntDigits =>
          if c >= '0' && c <= '9' {
            self.push_buf_char(buf, c)
            Ok(events)
          } else if c == '.' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumAfterDot, buf)
            Ok(events)
          } else if c == 'e' || c == 'E' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumAfterExp, buf)
            Ok(events)
          } else if is_number_delimiter(c) {
            self.token_mode = TokenNone
            let num_json = match decode_json_number_raw(buf) {
              Ok(v) => v
              Err(e) => return self.fail_err(e)
            }
            match self.deliver_value(num_json, events) {
              Ok(_) => ()
              Err(e) => return self.fail_err(e)
            }
            match self.step_structural(c, events) {
              Ok(_) => Ok(events)
              Err(e) => self.fail_err(e)
            }
          } else {
            self.fail_err("unexpected character '\{c}' in JSON number")
          }
        NumAfterDot =>
          if c >= '0' && c <= '9' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumFracDigits, buf)
            Ok(events)
          } else {
            self.fail_err(
              "expected digit after decimal point in JSON number, got '\{c}'",
            )
          }
        NumFracDigits =>
          if c >= '0' && c <= '9' {
            self.push_buf_char(buf, c)
            Ok(events)
          } else if c == 'e' || c == 'E' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumAfterExp, buf)
            Ok(events)
          } else if is_number_delimiter(c) {
            self.token_mode = TokenNone
            let num_json = match decode_json_number_raw(buf) {
              Ok(v) => v
              Err(e) => return self.fail_err(e)
            }
            match self.deliver_value(num_json, events) {
              Ok(_) => ()
              Err(e) => return self.fail_err(e)
            }
            match self.step_structural(c, events) {
              Ok(_) => Ok(events)
              Err(e) => self.fail_err(e)
            }
          } else {
            self.fail_err("unexpected character '\{c}' in JSON number fraction")
          }
        NumAfterExp =>
          if c == '+' || c == '-' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumAfterExpSign, buf)
            Ok(events)
          } else if c >= '0' && c <= '9' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumExpDigits, buf)
            Ok(events)
          } else {
            self.fail_err(
              "expected sign or digit in JSON number exponent, got '\{c}'",
            )
          }
        NumAfterExpSign =>
          if c >= '0' && c <= '9' {
            self.push_buf_char(buf, c)
            self.token_mode = InNumber(NumExpDigits, buf)
            Ok(events)
          } else {
            self.fail_err(
              "expected digit after exponent sign in JSON number, got '\{c}'",
            )
          }
        NumExpDigits =>
          if c >= '0' && c <= '9' {
            self.push_buf_char(buf, c)
            Ok(events)
          } else if is_number_delimiter(c) {
            self.token_mode = TokenNone
            let num_json = match decode_json_number_raw(buf) {
              Ok(v) => v
              Err(e) => return self.fail_err(e)
            }
            match self.deliver_value(num_json, events) {
              Ok(_) => ()
              Err(e) => return self.fail_err(e)
            }
            match self.step_structural(c, events) {
              Ok(_) => Ok(events)
              Err(e) => self.fail_err(e)
            }
          } else {
            self.fail_err("unexpected character '\{c}' in JSON number exponent")
          }
      }
    InLiteral(kind, matched) => {
      let (expected, total_len, val) = match kind {
        LitTrue => {
          let ch = match matched {
            1 => 'r'
            2 => 'u'
            _ => 'e'
          }
          (ch, 4, Json::boolean(true))
        }
        LitFalse => {
          let ch = match matched {
            1 => 'a'
            2 => 'l'
            3 => 's'
            _ => 'e'
          }
          (ch, 5, Json::boolean(false))
        }
        LitNull => {
          let ch = match matched {
            1 => 'u'
            2 => 'l'
            _ => 'l'
          }
          (ch, 4, Json::null())
        }
      }
      if c != expected {
        return self.fail_err(
          "expected '\{expected}' in JSON literal but got '\{c}'",
        )
      }
      let next_matched = matched + 1
      if next_matched == total_len {
        self.token_mode = TokenNone
        match self.deliver_value(val, events) {
          Ok(_) => Ok(events)
          Err(e) => self.fail_err(e)
        }
      } else {
        self.token_mode = InLiteral(kind, next_matched)
        Ok(events)
      }
    }
  }
}

///|
/// Feed every Unicode scalar value of `s` into the incremental JSON parser.
/// Returns all accumulated boundary events in order, or stops at the first error.
pub fn IncJsonState::accept_str(
  self : IncJsonState,
  s : String,
) -> Result[Array[IncJsonEvent], String] {
  let all_events : Array[IncJsonEvent] = []
  for c in s {
    match self.accept_char(c) {
      Ok(evts) =>
        for e in evts {
          all_events.push(e)
        }
      Err(err) => return Err(err)
    }
  }
  Ok(all_events)
}

///|
/// Return `true` iff a complete, valid root JSON value has been parsed so far.
///
/// This is `true` both when the root value has already closed (including trailing whitespace)
/// and when the root is a valid complete number buffer (e.g. `"42"`, `"-0.5"`, `"1e2"`,
/// whereas `"-"`, `"1."`, `"1e"`, and `"1e+"` return `false`).
pub fn IncJsonState::is_complete_value(self : IncJsonState) -> Bool {
  if self.in_error {
    return false
  }
  match self.phase {
    RootDone => true
    RootActive =>
      if self.stack.length() == 0 {
        match self.token_mode {
          InNumber(ns, _) => is_complete_num_state(ns)
          _ => false
        }
      } else {
        false
      }
    BeforeRoot => false
  }
}

///|
/// Return the completed root `Json` value if one is available right now.
///
/// If the root is currently in a valid complete number buffer (no trailing delimiter yet),
/// this parses the number buffer with exact text preservation (`repr=Some(...)`) without
/// mutating the parser state.
pub fn IncJsonState::current_root_json(self : IncJsonState) -> Json? {
  if self.in_error {
    return None
  }
  match self.phase {
    RootDone =>
      match self.root_value {
        Some(v) =>
          Some(if self.snapshot_events { clone_json_deep(v) } else { v })
        None => None
      }
    RootActive =>
      if self.stack.length() == 0 {
        match self.token_mode {
          InNumber(ns, buf) if is_complete_num_state(ns) =>
            match decode_json_number_raw(buf) {
              Ok(v) => Some(v)
              Err(_) => None
            }
          _ => None
        }
      } else {
        None
      }
    BeforeRoot => None
  }
}

///|
/// Internal O(1) lookup for the `seen_keys` map of an open `ObjFrame` at `obj_path`.
fn IncJsonState::seen_keys_at_path(
  self : IncJsonState,
  obj_path : Array[PathSeg],
) -> Map[String, Bool]? {
  let idx = obj_path.length()
  if idx >= self.stack.length() {
    return None
  }
  match self.stack[idx] {
    ObjFrame(_, _, seen_keys, _, _) => Some(seen_keys)
    _ => None
  }
}

///|
/// Internal O(1) reversible increment of the incremental `contains` match counter
/// for `slot` on an open `ArrFrame` at `arr_path`. Returns `None` if that array frame
/// was already closed and popped in the same character transition (in which case
/// `ArrayClosed` / `RootClosed` immediately performs full validation).
fn IncJsonState::arr_contains_count_update(
  self : IncJsonState,
  arr_path : Array[PathSeg],
  slot : Int32,
  matched : Bool,
) -> Int32? {
  let idx = arr_path.length()
  if idx >= self.stack.length() {
    return None
  }
  match self.stack[idx] {
    ArrFrame(_, _, counts, _) => {
      let old_len = counts.length()
      let old_val = if slot < old_len { counts[slot] } else { 0 }
      if !matched {
        return Some(old_val)
      }
      self.record_undo(SetArrContainsCount(idx, slot, old_val, old_len))
      while counts.length() <= slot {
        counts.push(0)
      }
      let next_val = old_val + 1
      counts[slot] = next_val
      Some(next_val)
    }
    _ => None
  }
}

///|
/// Internal O(1) reversible duplicate check/insertion for `uniqueItems: true` on an
/// open (or just-popped during the same closing `]` character) `ArrFrame` at `arr_path`.
/// Returns `Some(true)` if unique, `Some(false)` if duplicate, or `None` if unavailable.
fn IncJsonState::arr_unique_key_insert(
  self : IncJsonState,
  arr_path : Array[PathSeg],
  key : String,
) -> Bool? {
  let idx = arr_path.length()
  if idx < self.stack.length() {
    return match self.stack[idx] {
      ArrFrame(_, _, _, unique_keys) =>
        if unique_keys.contains(key) {
          Some(false)
        } else {
          self.record_undo(RemoveArrUniqueKey(idx, key))
          unique_keys[key] = true
          Some(true)
        }
      _ => None
    }
  }
  // If `]` closed a number AND popped this array frame in the same `accept_char(']')`,
  // inspect the just-popped `ArrFrame` stored in `undo_ops` (without mutating it, so
  // rollback restores it untouched and closing frames with `$dynamicAnchor` still prune).
  match self.undo_ops {
    Some(ops) => {
      let mut i = ops.length() - 1
      let min_i = if ops.length() > 8 { ops.length() - 8 } else { 0 }
      while i >= min_i {
        match ops[i] {
          PushStack(ArrFrame(_, _, _, unique_keys)) =>
            return Some(!unique_keys.contains(key))
          _ => ()
        }
        i -= 1
      }
      None
    }
    None => None
  }
}

///|
/// Return `true` iff the parser is currently inside a normal string body
/// (`InString(_, StrNormal, _, _, 0)`) in O(1) with zero allocations.
fn IncJsonState::is_in_normal_string(self : IncJsonState) -> Bool {
  if self.in_error {
    return false
  }
  match self.token_mode {
    InString(_, StrNormal, _, _, 0) => true
    _ => false
  }
}

///|
/// Internal fast-path inspection: if the parser is currently inside a normal VALUE
/// string body (`InString(false, StrNormal, _, cp_len, 0)`), return `(val_path, cp_len)`.
/// Returns `None` in O(1) without path allocation for object keys.
fn IncJsonState::active_normal_value_string_info(
  self : IncJsonState,
) -> (Array[PathSeg], Int32)? {
  if self.in_error {
    return None
  }
  match self.token_mode {
    InString(false, StrNormal, _, cp_len, 0) =>
      Some((current_value_path(self.stack), cp_len))
    _ => None
  }
}

///|
/// Internal fast-path inspection: if the parser is currently inside a normal string body
/// (`InString(is_key, StrNormal, _, cp_len, 0)`), return `(is_key, current_value_path, cp_len)`
/// in O(1) without re-decoding the open string prefix.
fn IncJsonState::active_normal_string_info(
  self : IncJsonState,
) -> (Bool, Array[PathSeg], Int32)? {
  if self.in_error {
    return None
  }
  match self.token_mode {
    InString(is_key, StrNormal, _, cp_len, 0) =>
      Some((is_key, current_value_path(self.stack), cp_len))
    _ => None
  }
}

///|
/// Internal fast-path inspection: if the parser is immediately after a `,` expecting
/// another array item (`ArrExpectValue`) or object key (`ObjExpectKey`), return container path & count.
fn IncJsonState::active_expecting_next_item_info(
  self : IncJsonState,
) -> (Bool, Array[PathSeg], Int32)? {
  if self.in_error {
    return None
  }
  match self.token_mode {
    TokenNone => {
      let depth = self.stack.length()
      if depth == 0 {
        return None
      }
      let top_idx = depth - 1
      match self.stack[top_idx] {
        ArrFrame(items, ArrExpectValue, _, _) =>
          Some((false, container_path_at(self.stack, top_idx), items.length()))
        ObjFrame(_, key_order, _, _, ObjExpectKey) =>
          Some(
            (true, container_path_at(self.stack, top_idx), key_order.length()),
          )
        _ => None
      }
    }
    _ => None
  }
}

///|
/// Internal fast-path inspection: if the parser is immediately after an array element
/// (`ArrExpectCommaOrClose`) with `TokenNone`, return `(arr_path, item_count)`.
fn IncJsonState::active_array_comma_info(
  self : IncJsonState,
) -> (Array[PathSeg], Int32)? {
  if self.in_error {
    return None
  }
  match self.token_mode {
    TokenNone => {
      let depth = self.stack.length()
      if depth == 0 {
        return None
      }
      let top_idx = depth - 1
      match self.stack[top_idx] {
        ArrFrame(items, ArrExpectCommaOrClose, _, _) =>
          Some((container_path_at(self.stack, top_idx), items.length()))
        _ => None
      }
    }
    _ => None
  }
}

///|
/// Internal fast-path inspection: if the parser is immediately after an object property
/// value (`ObjExpectCommaOrClose`) with `TokenNone`, return `(obj_path, prop_count)`.
fn IncJsonState::active_object_comma_info(
  self : IncJsonState,
) -> (Array[PathSeg], Int32)? {
  if self.in_error {
    return None
  }
  match self.token_mode {
    TokenNone => {
      let depth = self.stack.length()
      if depth == 0 {
        return None
      }
      let top_idx = depth - 1
      match self.stack[top_idx] {
        ObjFrame(_, key_order, _, _, ObjExpectCommaOrClose) =>
          Some((container_path_at(self.stack, top_idx), key_order.length()))
        _ => None
      }
    }
    _ => None
  }
}

///|
/// Internal fast-path inspection: if the parser is currently expecting the start of a
/// JSON value (`BeforeRoot`, `ObjExpectValue`, `ArrExpectValue`, or `ArrExpectValueOrClose`),
/// return `(value_path, allow_close_bracket)`.
fn IncJsonState::active_expecting_value_info(
  self : IncJsonState,
) -> (Array[PathSeg], Bool)? {
  if self.in_error {
    return None
  }
  match self.token_mode {
    TokenNone =>
      match self.phase {
        BeforeRoot => Some(([], false))
        RootDone => None
        RootActive => {
          let depth = self.stack.length()
          if depth == 0 {
            return None
          }
          let top_idx = depth - 1
          match self.stack[top_idx] {
            ObjFrame(_, _, _, Some(_), ObjExpectValue) =>
              Some((current_value_path(self.stack), false))
            ArrFrame(_, ArrExpectValue, _, _) =>
              Some((current_value_path(self.stack), false))
            ArrFrame(_, ArrExpectValueOrClose, _, _) =>
              Some((current_value_path(self.stack), true))
            _ => None
          }
        }
      }
    _ => None
  }
}

///|
/// Compute the path to the JSON value currently being parsed (including active key or array index).
fn current_value_path(stack : Array[ContainerFrame]) -> Array[PathSeg] {
  let out : Array[PathSeg] = []
  for frame in stack {
    match frame {
      ObjFrame(_, _, _, Some(k), _) => out.push(PathSeg::Key(k))
      ObjFrame(_, _, _, None, _) => ()
      ArrFrame(items, _, _, _) => out.push(PathSeg::Index(items.length()))
    }
  }
  out
}

///|
/// Finalize parsing at end-of-input (EOF).
///
/// If a root number is still open in a valid complete state, finalizes it and emits
/// `RootClosed(json)`. Returns `Ok((root_json, final_events))` if the document is
/// complete, or `Err(msg)` if the parser is in error or the JSON document is incomplete.
pub fn IncJsonState::finish(
  self : IncJsonState,
) -> Result[(Json, Array[IncJsonEvent]), String] {
  if self.in_error {
    return Err("parser is in error state")
  }
  match self.phase {
    RootDone =>
      match self.root_value {
        Some(v) => Ok((clone_json_deep(v), []))
        None => Err("internal error: missing root value")
      }
    RootActive =>
      if self.stack.length() == 0 {
        match self.token_mode {
          InNumber(ns, buf) if is_complete_num_state(ns) => {
            let num_json = match decode_json_number_raw(buf) {
              Ok(v) => v
              Err(e) => {
                self.in_error = true
                return Err(e)
              }
            }
            self.token_mode = TokenNone
            self.root_value = Some(num_json)
            self.phase = RootDone
            Ok((num_json, [IncJsonEvent::RootClosed(num_json)]))
          }
          _ => Err("incomplete JSON value at end of input")
        }
      } else {
        Err("unclosed JSON container at end of input")
      }
    BeforeRoot => Err("empty JSON input")
  }
}
