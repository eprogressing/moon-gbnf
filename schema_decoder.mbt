///|
/// Unified dual-layer JSON Schema constrained decoder combining:
/// - Layer 1 (`PureGbnf`): lossless pure GBNF automaton for CFG-expressible schemas;
/// - Layer 2 (`StatefulLayer2`): static domain GBNF + incremental JSON parser +
///   sound mid-stream semantic pruning + full JSON Schema Draft 2020-12 validation.

///|
/// Active constrained decoding execution layer selected for a JSON Schema.
#derive(Debug, Eq)
pub(all) enum DecoderMode {
  /// Layer 1: lossless pure GBNF automaton compiled directly from a CFG-expressible schema.
  PureGbnf
  /// Layer 2: hybrid static domain GBNF + incremental JSON parser + Draft 2020-12 semantics.
  StatefulLayer2
}

///|
/// Format `DecoderMode` for human-readable display.
pub impl Show for DecoderMode with fn output(self, logger) {
  match self {
    PureGbnf => logger.write_string("PureGbnf")
    StatefulLayer2 => logger.write_string("StatefulLayer2")
  }
}

///|
/// Unified dual-layer JSON Schema constrained decoder supporting zero-FFI incremental
/// token masking, beam-search cloning, transactional rollback, and full Draft 2020-12 semantics.
pub struct SchemaDecoder {
  priv mode : DecoderMode
  priv validator : Draft202012Validator
  priv mut gbnf_state : GrammarState
  priv mut inc_json : IncJsonState?
  priv raw_buf : Array[Char]
  priv has_dynamic_ref : Bool
  priv initial_dead : Bool
  priv mut dead : Bool
  priv mut last_err : String?
}

///|
/// Map a `Draft202012Error` into the unified `SchemaError` type.
fn map_draft2020_error(e : Draft202012Error) -> SchemaError {
  match e {
    InvalidJson(msg) => SchemaError::InvalidJson(msg)
    InvalidSchema(msg) => SchemaError::UnsupportedSchema(msg)
    UnresolvedRef(msg) => SchemaError::InvalidRef(msg)
    InvalidRegex(msg) => SchemaError::UnsupportedSchema(msg)
  }
}

///|
/// Check whether any schema-position node inside `node` declares the `"format"` keyword.
fn schema_contains_format(node : Json) -> Bool {
  let obj = match node {
    Object(m) => m
    _ => return false
  }
  match obj.get("format") {
    Some(String(_)) => return true
    _ => ()
  }
  let mut found = false
  obj.each(fn(k, v) {
    if found {
      return
    }
    if is_single_subschema_keyword(k) {
      if schema_contains_format(v) {
        found = true
      }
    } else if is_array_subschema_keyword(k) {
      match v {
        Array(arr) =>
          for item in arr {
            if schema_contains_format(item) {
              found = true
              break
            }
          }
        _ => ()
      }
    } else if is_map_subschema_keyword(k) {
      match v {
        Object(submap) =>
          submap.each(fn(_, subv) {
            if !found && schema_contains_format(subv) {
              found = true
            }
          })
        _ => ()
      }
    } else if k == "dependencies" {
      match v {
        Object(submap) =>
          submap.each(fn(_, subv) {
            match subv {
              Object(_) =>
                if !found && schema_contains_format(subv) {
                  found = true
                }
              _ => ()
            }
          })
        _ => ()
      }
    }
  })
  found
}

///|
/// Check whether any non-root schema-position node inside `node` declares an embedded `"$id"`.
fn schema_has_embedded_id(node : Json, is_root : Bool) -> Bool {
  let obj = match node {
    Object(m) => m
    _ => return false
  }
  if !is_root {
    match obj.get("$id") {
      Some(String(id_str)) if is_valid_id_value(id_str) => return true
      _ => ()
    }
  }
  let mut found = false
  obj.each(fn(k, v) {
    if found {
      return
    }
    if is_single_subschema_keyword(k) {
      if schema_has_embedded_id(v, false) {
        found = true
      }
    } else if is_array_subschema_keyword(k) {
      match v {
        Array(arr) =>
          for item in arr {
            if schema_has_embedded_id(item, false) {
              found = true
              break
            }
          }
        _ => ()
      }
    } else if is_map_subschema_keyword(k) {
      match v {
        Object(submap) =>
          submap.each(fn(_, subv) {
            if !found && schema_has_embedded_id(subv, false) {
              found = true
            }
          })
        _ => ()
      }
    } else if k == "dependencies" {
      match v {
        Object(submap) =>
          submap.each(fn(_, subv) {
            match subv {
              Object(_) =>
                if !found && schema_has_embedded_id(subv, false) {
                  found = true
                }
              _ => ()
            }
          })
        _ => ()
      }
    }
  })
  found
}

///|
/// Check whether any schema-position node inside `node` uses `"$dynamicRef"` or `"$dynamicAnchor"`.
fn schema_uses_dynamic_scope(node : Json) -> Bool {
  let obj = match node {
    Object(m) => m
    _ => return false
  }
  if obj.contains("$dynamicRef") || obj.contains("$dynamicAnchor") {
    return true
  }
  let mut found = false
  obj.each(fn(k, v) {
    if found {
      return
    }
    if is_single_subschema_keyword(k) {
      if schema_uses_dynamic_scope(v) {
        found = true
      }
    } else if is_array_subschema_keyword(k) {
      match v {
        Array(arr) =>
          for item in arr {
            if schema_uses_dynamic_scope(item) {
              found = true
              break
            }
          }
        _ => ()
      }
    } else if is_map_subschema_keyword(k) {
      match v {
        Object(submap) =>
          submap.each(fn(_, subv) {
            if !found && schema_uses_dynamic_scope(subv) {
              found = true
            }
          })
        _ => ()
      }
    } else if k == "dependencies" {
      match v {
        Object(submap) =>
          submap.each(fn(_, subv) {
            match subv {
              Object(_) =>
                if !found && schema_uses_dynamic_scope(subv) {
                  found = true
                }
              _ => ()
            }
          })
        _ => ()
      }
    }
  })
  found
}

///|
/// Resolve the active `VocabConfig` for a resource identified by `base_uri`.
fn vocab_for_base_uri(
  validator : Draft202012Validator,
  base_uri : String,
) -> VocabConfig {
  let fmt = validator.format_assertion_enabled()
  let fallback = default_vocab_config(fmt)
  let reg = validator.registry()
  match reg.lookup_resource(base_uri) {
    Some(res) =>
      match resolve_resource_vocab(reg, res.schema, fmt, fallback) {
        Ok(v) => v
        Err(_) => fallback
      }
    None => fallback
  }
}

///|
/// Format a concise diagnostic string from a `Draft202012Result` failure.
fn format_validation_failure(res : Draft202012Result) -> String {
  if res.errors.length() > 0 {
    let d = res.errors[0]
    "[\{d.keyword}] \{d.message}"
  } else {
    "Draft 2020-12 validation failed"
  }
}

///|
/// Construct a `SchemaDecoder` from a JSON Schema string with automatic dual-layer routing.
///
/// Routes to Layer 1 (`DecoderMode::PureGbnf`) when `!force_layer2`, `remotes` is empty,
/// strict `format_assertion` is not required on a schema containing `"format"`, no embedded
/// `"$id"` resource exists, and Layer 1 lossless compilation succeeds. Otherwise automatically
/// upgrades to Layer 2 (`DecoderMode::StatefulLayer2`) with full Draft 2020-12 semantics.
pub fn SchemaDecoder::new(
  schema_str : String,
  format_assertion~ : Bool = false,
  remotes~ : Map[String, String] = Map([]),
  force_layer2~ : Bool = false,
) -> Result[SchemaDecoder, SchemaError] {
  let validator = match
    Draft202012Validator::new(schema_str, format_assertion~, remotes~) {
    Ok(v) => v
    Err(e) => return Err(map_draft2020_error(e))
  }
  let root_schema = validator.root_schema()
  let root_vocab = vocab_for_base_uri(validator, validator.registry().root_uri)
  let effective_format_assertion = format_assertion ||
    root_vocab.format_assertion
  let has_fmt_assertion_keyword = effective_format_assertion &&
    schema_contains_format(root_schema)
  let has_embedded_id = schema_has_embedded_id(root_schema, true)
  let can_try_layer1 = !force_layer2 &&
    remotes.is_empty() &&
    !has_fmt_assertion_keyword &&
    !has_embedded_id

  if can_try_layer1 {
    match compile_json_schema(schema_str) {
      Ok(cg) =>
        return Ok({
          mode: DecoderMode::PureGbnf,
          validator,
          gbnf_state: GrammarState::new(cg),
          inc_json: None,
          raw_buf: [],
          has_dynamic_ref: false,
          initial_dead: false,
          dead: false,
          last_err: None,
        })
      Err(UnsupportedSchema(_)) | Err(InvalidRef(_)) => ()
      Err(e) => return Err(e)
    }
  }

  let domain_gbnf = build_layer2_domain_gbnf(root_schema)
  let domain_cg = match compile(domain_gbnf) {
    Ok(cg) => cg
    Err(e) => return Err(SchemaError::CompileFailure(e))
  }
  let mut has_dyn = schema_uses_dynamic_scope(root_schema)
  if !has_dyn {
    for _, rem_str in remotes {
      match parse_json_exact(rem_str) {
        Ok(rem_doc) =>
          if schema_uses_dynamic_scope(rem_doc) {
            has_dyn = true
            break
          }
        Err(_) => ()
      }
    }
  }
  let is_false_root = match root_schema {
    False => true
    _ => false
  }
  Ok({
    mode: DecoderMode::StatefulLayer2,
    validator,
    gbnf_state: GrammarState::new(domain_cg),
    inc_json: Some(IncJsonState::new()),
    raw_buf: [],
    has_dynamic_ref: has_dyn,
    initial_dead: is_false_root,
    dead: is_false_root,
    last_err: None,
  })
}

///|
/// Return the active execution layer (`PureGbnf` or `StatefulLayer2`) of this decoder.
pub fn SchemaDecoder::mode(self : SchemaDecoder) -> DecoderMode {
  self.mode
}

///|
/// Return the concise diagnostic reason for the most recent rejection, if any.
pub fn SchemaDecoder::last_error(self : SchemaDecoder) -> String? {
  self.last_err
}

///|
/// Determine the effective base URI for `schema` entered under `base_uri`,
/// accounting for embedded `$id` resource transitions without double-resolving
/// a resource's own root `$id`.
fn effective_base_uri_for_schema(
  reg : SchemaRegistry,
  schema : Json,
  base_uri : String,
) -> String {
  let norm_base = strip_empty_fragment(base_uri)
  let obj = match schema {
    Object(m) => m
    _ => return norm_base
  }
  match obj.get("$id") {
    Some(String(id_str)) if is_valid_id_value(id_str) => {
      match reg.lookup_resource(norm_base) {
        Some(res) =>
          if json_deep_equal(res.schema, schema) {
            return res.canonical_uri
          }
        None => ()
      }
      let new_uri = strip_empty_fragment(resolve_uri_ref(norm_base, id_str))
      match reg.lookup_resource(new_uri) {
        Some(embedded) => embedded.canonical_uri
        None => norm_base
      }
    }
    _ => norm_base
  }
}

///|
/// Expand all unconditionally applicable schemas from `seeds` by following `$ref`
/// and `allOf` (never disjunctive/conditional combinators such as `anyOf`/`oneOf`/`not`/`if`).
fn expand_unconditional_schemas(
  validator : Draft202012Validator,
  seeds : Array[(Json, String)],
) -> Array[(Json, String)] {
  let reg = validator.registry()
  let out : Array[(Json, String)] = []
  let visited : Map[String, Bool] = Map([])
  let work : Array[(Json, String)] = []
  for seed in seeds {
    work.push(seed)
  }
  let mut idx = 0
  let max_nodes : Int32 = 128
  while idx < work.length() && out.length() < max_nodes {
    let (schema, raw_base) = work[idx]
    idx += 1
    let eff_base = effective_base_uri_for_schema(reg, schema, raw_base)
    let visit_key = "\{eff_base}\u0000\{schema.stringify()}"
    if visited.contains(visit_key) {
      continue
    }
    visited[visit_key] = true
    out.push((schema, eff_base))

    match schema {
      Object(obj) => {
        match obj.get("$ref") {
          Some(String(ref_str)) =>
            match reg.resolve_ref(eff_base, ref_str) {
              Some((target_res, target_schema, _, _)) =>
                work.push((target_schema, target_res.canonical_uri))
              None => ()
            }
          _ => ()
        }
        let vocab = vocab_for_base_uri(validator, eff_base)
        if vocab.applicator {
          match obj.get("allOf") {
            Some(Array(branches)) =>
              for branch in branches {
                work.push((branch, eff_base))
              }
            _ => ()
          }
        }
      }
      _ => ()
    }
  }
  out
}

///|
/// Resolve all `(subschema, base_uri)` pairs guaranteed to apply unconditionally
/// to the JSON value located at `path` from the root document.
fn resolve_must_hold_schemas(
  validator : Draft202012Validator,
  path : Array[PathSeg],
) -> Array[(Json, String)] {
  let mut current = expand_unconditional_schemas(validator, [
    (validator.root_schema(), validator.registry().root_uri),
  ])
  for seg in path {
    let next_seeds : Array[(Json, String)] = []
    match seg {
      PathSeg::Key(k) =>
        for pair in current {
          let (schema, base_uri) = pair
          match schema {
            Object(obj) => {
              let vocab = vocab_for_base_uri(validator, base_uri)
              if !vocab.applicator {
                continue
              }
              let mut matched = false
              match obj.get("properties") {
                Some(Object(props_map)) =>
                  match props_map.get(k) {
                    Some(prop_schema) => {
                      matched = true
                      next_seeds.push((prop_schema, base_uri))
                    }
                    None => ()
                  }
                _ => ()
              }
              match obj.get("patternProperties") {
                Some(Object(pat_map)) =>
                  for pat, pat_schema in pat_map {
                    match ecma_regex_matches(pat, k) {
                      Ok(true) => {
                        matched = true
                        next_seeds.push((pat_schema, base_uri))
                      }
                      _ => ()
                    }
                  }
                _ => ()
              }
              if !matched {
                match obj.get("additionalProperties") {
                  Some(add_schema) => next_seeds.push((add_schema, base_uri))
                  None => ()
                }
              }
            }
            _ => ()
          }
        }
      PathSeg::Index(item_idx) =>
        for pair in current {
          let (schema, base_uri) = pair
          match schema {
            Object(obj) => {
              let vocab = vocab_for_base_uri(validator, base_uri)
              if !vocab.applicator {
                continue
              }
              let mut matched_prefix = false
              match obj.get("prefixItems") {
                Some(Array(prefix_arr)) =>
                  if item_idx >= 0 && item_idx < prefix_arr.length() {
                    matched_prefix = true
                    next_seeds.push((prefix_arr[item_idx], base_uri))
                  }
                _ => ()
              }
              if !matched_prefix {
                match obj.get("items") {
                  Some(items_schema) =>
                    next_seeds.push((items_schema, base_uri))
                  None => ()
                }
              }
            }
            _ => ()
          }
        }
    }
    current = expand_unconditional_schemas(validator, next_seeds)
    if current.length() == 0 {
      break
    }
  }
  current
}

///|
/// Build a child path by appending `seg` to `parent`.
fn append_path_seg(parent : Array[PathSeg], seg : PathSeg) -> Array[PathSeg] {
  let out : Array[PathSeg] = Array(capacity=parent.length() + 1)
  for s in parent {
    out.push(s)
  }
  out.push(seg)
  out
}

///|
/// Validate `val` against every `(schema, base_uri)` pair in `schemas`.
fn SchemaDecoder::validate_must_hold(
  self : SchemaDecoder,
  schemas : Array[(Json, String)],
  val : Json,
) -> Result[Unit, String] {
  for pair in schemas {
    let (schema, base_uri) = pair
    match self.validator.validate_subschema(schema, val, base_uri) {
      Ok(res) => if !res.valid { return Err(format_validation_failure(res)) }
      Err(e) => return Err("\{e}")
    }
  }
  Ok(())
}

///|
/// Check all incremental boundary events emitted by `IncJsonState` against sound
/// mid-stream Draft 2020-12 invariants. Returns `Err(reason)` immediately if any
/// constraint is provably violated.
fn SchemaDecoder::check_events(
  self : SchemaDecoder,
  events : Array[IncJsonEvent],
) -> Result[Unit, String] {
  for ev in events {
    match ev {
      KeyClosed(obj_path, key, existing_keys, is_dup) => {
        if is_dup {
          return Err("Duplicate object key: \{key}")
        }
        let schemas = resolve_must_hold_schemas(self.validator, obj_path)
        for pair in schemas {
          let (schema, base_uri) = pair
          match schema {
            False => return Err("boolean schema 'false' rejects object")
            Object(obj) => {
              let vocab = vocab_for_base_uri(self.validator, base_uri)
              if vocab.validation {
                match obj.get("maxProperties") {
                  Some(max_props_json) =>
                    match
                      compare_count_with_json_num(
                        existing_keys.length() + 1,
                        max_props_json,
                      ) {
                      Some(cmp) if cmp > 0 =>
                        return Err(
                          "[maxProperties] object property count exceeds maxProperties at key '\{key}'",
                        )
                      _ => ()
                    }
                  None => ()
                }
              }
              if vocab.applicator {
                if !self.has_dynamic_ref {
                  match obj.get("propertyNames") {
                    Some(prop_names_schema) =>
                      match
                        self.validator.validate_subschema(
                          prop_names_schema,
                          Json::string(key),
                          base_uri,
                        ) {
                        Ok(res) =>
                          if !res.valid {
                            return Err(
                              "[propertyNames] property name '\{key}' rejected: \{format_validation_failure(res)}",
                            )
                          }
                        Err(e) => return Err("\{e}")
                      }
                    None => ()
                  }
                }
                let mut matched = false
                match obj.get("properties") {
                  Some(Object(props_map)) =>
                    match props_map.get(key) {
                      Some(False) =>
                        return Err(
                          "[properties] property '\{key}' is forbidden by boolean schema 'false'",
                        )
                      Some(_) => matched = true
                      None => ()
                    }
                  _ => ()
                }
                match obj.get("patternProperties") {
                  Some(Object(pat_map)) =>
                    for pat, pat_schema in pat_map {
                      match ecma_regex_matches(pat, key) {
                        Ok(true) => {
                          matched = true
                          match pat_schema {
                            False =>
                              return Err(
                                "[patternProperties] property '\{key}' matches pattern '\{pat}' with schema 'false'",
                              )
                            _ => ()
                          }
                        }
                        _ => ()
                      }
                    }
                  _ => ()
                }
                if !matched {
                  match obj.get("additionalProperties") {
                    Some(False) =>
                      return Err(
                        "[additionalProperties] additional property '\{key}' is not allowed",
                      )
                    _ => ()
                  }
                }
              }
            }
            _ => ()
          }
        }
      }
      PropertyValueClosed(obj_path, key, val, _) =>
        if !self.has_dynamic_ref {
          let child_path = append_path_seg(obj_path, PathSeg::Key(key))
          let child_schemas = resolve_must_hold_schemas(
            self.validator,
            child_path,
          )
          match self.validate_must_hold(child_schemas, val) {
            Ok(_) => ()
            Err(reason) => return Err(reason)
          }
        }
      ArrayItemClosed(arr_path, idx, val, items_so_far) => {
        let arr_schemas = resolve_must_hold_schemas(self.validator, arr_path)
        for pair in arr_schemas {
          let (schema, base_uri) = pair
          match schema {
            False => return Err("boolean schema 'false' rejects array")
            Object(obj) => {
              let vocab = vocab_for_base_uri(self.validator, base_uri)
              if vocab.validation {
                match obj.get("maxItems") {
                  Some(max_items_json) =>
                    match
                      compare_count_with_json_num(
                        items_so_far.length(),
                        max_items_json,
                      ) {
                      Some(cmp) if cmp > 0 =>
                        return Err(
                          "[maxItems] array length \{items_so_far.length()} exceeds maxItems",
                        )
                      _ => ()
                    }
                  None => ()
                }
                match obj.get("uniqueItems") {
                  Some(True) =>
                    for j = 0; j < idx; j = j + 1 {
                      if json_deep_equal(items_so_far[j], val) {
                        return Err(
                          "[uniqueItems] duplicate array item at index \{idx}",
                        )
                      }
                    }
                  _ => ()
                }
                if !self.has_dynamic_ref && vocab.applicator {
                  match (obj.get("contains"), obj.get("maxContains")) {
                    (Some(contains_schema), Some(max_c_json)) => {
                      let mut count : Int32 = 0
                      for item in items_so_far {
                        match
                          self.validator.validate_subschema(
                            contains_schema, item, base_uri,
                          ) {
                          Ok(res) => if res.valid { count += 1 }
                          Err(_) => ()
                        }
                      }
                      match compare_count_with_json_num(count, max_c_json) {
                        Some(cmp) if cmp > 0 =>
                          return Err(
                            "[maxContains] matching array items (\{count}) exceed maxContains",
                          )
                        _ => ()
                      }
                    }
                    _ => ()
                  }
                }
              }
            }
            _ => ()
          }
        }
        if !self.has_dynamic_ref {
          let child_path = append_path_seg(arr_path, PathSeg::Index(idx))
          let child_schemas = resolve_must_hold_schemas(
            self.validator,
            child_path,
          )
          match self.validate_must_hold(child_schemas, val) {
            Ok(_) => ()
            Err(reason) => return Err(reason)
          }
        }
      }
      ObjectClosed(obj_path, obj_json) =>
        // Root object closure is immediately followed by `RootClosed` in the same batch.
        if !self.has_dynamic_ref && obj_path.length() > 0 {
          let schemas = resolve_must_hold_schemas(self.validator, obj_path)
          match self.validate_must_hold(schemas, obj_json) {
            Ok(_) => ()
            Err(reason) => return Err(reason)
          }
        }
      ArrayClosed(arr_path, arr_json) =>
        // Root array closure is immediately followed by `RootClosed` in the same batch.
        if !self.has_dynamic_ref && arr_path.length() > 0 {
          let schemas = resolve_must_hold_schemas(self.validator, arr_path)
          match self.validate_must_hold(schemas, arr_json) {
            Ok(_) => ()
            Err(reason) => return Err(reason)
          }
        }
      RootClosed(root_json) =>
        match self.validator.validate_json(root_json) {
          Ok(res) =>
            if !res.valid {
              return Err(format_validation_failure(res))
            }
          Err(e) => return Err("\{e}")
        }
    }
  }
  Ok(())
}

///|
/// Speculatively check whether `s` passes Layer 2 incremental JSON parsing and
/// mid-stream semantic checks without mutating `self` (assuming GBNF syntax already passed).
fn SchemaDecoder::can_accept_str_inc_only(
  self : SchemaDecoder,
  s : String,
) -> Bool {
  let inc = match self.inc_json {
    Some(st) => st.clone()
    None => return false
  }
  for c in s {
    match inc.accept_char(c) {
      Err(_) => return false
      Ok(events) =>
        match self.check_events(events) {
          Ok(_) => ()
          Err(_) => return false
        }
    }
  }
  true
}

///|
/// Transactionally feed one Unicode scalar value `c` into the decoder.
///
/// Returns `true` and advances the state if legal; returns `false` leaving the
/// decoder completely unchanged (with a diagnostic available via `last_error()`) otherwise.
pub fn SchemaDecoder::accept_char(self : SchemaDecoder, c : Char) -> Bool {
  match self.mode {
    PureGbnf =>
      if self.gbnf_state.accept_char(c) {
        self.raw_buf.push(c)
        self.last_err = None
        true
      } else {
        self.last_err = Some("rejected by GBNF grammar")
        false
      }
    StatefulLayer2 => {
      if self.dead {
        self.last_err = Some("schema is unsatisfiable (false)")
        return false
      }
      let gbnf_next = self.gbnf_state.clone()
      if !gbnf_next.accept_char(c) {
        self.last_err = Some("rejected by Layer 2 JSON domain grammar")
        return false
      }
      let inc_next = match self.inc_json {
        Some(inc) => inc.clone()
        None => return false
      }
      match inc_next.accept_char(c) {
        Err(msg) => {
          self.last_err = Some("JSON syntax error: \{msg}")
          false
        }
        Ok(events) =>
          match self.check_events(events) {
            Ok(_) => {
              self.gbnf_state = gbnf_next
              self.inc_json = Some(inc_next)
              self.last_err = None
              true
            }
            Err(reason) => {
              self.last_err = Some(reason)
              false
            }
          }
      }
    }
  }
}

///|
/// Transactionally feed one Unicode code point `cp` into the decoder.
///
/// Returns `true` and advances state if legal; returns `false` leaving state unchanged otherwise.
pub fn SchemaDecoder::accept_codepoint(
  self : SchemaDecoder,
  cp : Int32,
) -> Bool {
  match self.mode {
    PureGbnf =>
      if self.gbnf_state.accept_codepoint(cp) {
        match cp.to_char() {
          Some(c) => self.raw_buf.push(c)
          None => ()
        }
        self.last_err = None
        true
      } else {
        self.last_err = Some("rejected by GBNF grammar")
        false
      }
    StatefulLayer2 =>
      match cp.to_char() {
        Some(c) => self.accept_char(c)
        None => {
          self.last_err = Some("invalid Unicode scalar value: \{cp}")
          false
        }
      }
  }
}

///|
/// Transactionally feed an entire string `s` (e.g., an LLM token) into the decoder.
///
/// If any character violates grammar syntax or Draft 2020-12 semantics, returns `false`
/// and leaves the decoder rolled back to its prior state.
pub fn SchemaDecoder::accept_str(self : SchemaDecoder, s : String) -> Bool {
  match self.mode {
    PureGbnf => {
      if s.length() == 0 {
        return true
      }
      if self.gbnf_state.accept_str(s) {
        for c in s {
          self.raw_buf.push(c)
        }
        self.last_err = None
        true
      } else {
        self.last_err = Some("rejected by GBNF grammar")
        false
      }
    }
    StatefulLayer2 => {
      if self.dead {
        self.last_err = Some("schema is unsatisfiable (false)")
        return false
      }
      if s.length() == 0 {
        return true
      }
      let gbnf_next = self.gbnf_state.clone()
      if !gbnf_next.accept_str(s) {
        self.last_err = Some("rejected by Layer 2 JSON domain grammar")
        return false
      }
      let inc_next = match self.inc_json {
        Some(inc) => inc.clone()
        None => return false
      }
      for c in s {
        match inc_next.accept_char(c) {
          Err(msg) => {
            self.last_err = Some("JSON syntax error: \{msg}")
            return false
          }
          Ok(events) =>
            match self.check_events(events) {
              Ok(_) => ()
              Err(reason) => {
                self.last_err = Some(reason)
                return false
              }
            }
        }
      }
      self.gbnf_state = gbnf_next
      self.inc_json = Some(inc_next)
      self.last_err = None
      true
    }
  }
}

///|
/// Non-mutating check whether a single Unicode code point `cp` can legally be accepted next.
pub fn SchemaDecoder::can_accept_codepoint(
  self : SchemaDecoder,
  cp : Int32,
) -> Bool {
  match self.mode {
    PureGbnf => self.gbnf_state.can_accept_codepoint(cp)
    StatefulLayer2 => {
      if self.dead {
        return false
      }
      if !self.gbnf_state.can_accept_codepoint(cp) {
        return false
      }
      let c = match cp.to_char() {
        Some(ch) => ch
        None => return false
      }
      let inc = match self.inc_json {
        Some(st) => st.clone()
        None => return false
      }
      match inc.accept_char(c) {
        Err(_) => false
        Ok(events) =>
          match self.check_events(events) {
            Ok(_) => true
            Err(_) => false
          }
      }
    }
  }
}

///|
/// Non-mutating check whether a multi-character token string `s` can legally be accepted next.
pub fn SchemaDecoder::can_accept_str(self : SchemaDecoder, s : String) -> Bool {
  match self.mode {
    PureGbnf => self.gbnf_state.can_accept_str(s)
    StatefulLayer2 => {
      if self.dead {
        return false
      }
      if s.length() == 0 {
        return true
      }
      if !self.gbnf_state.can_accept_str(s) {
        return false
      }
      self.can_accept_str_inc_only(s)
    }
  }
}

///|
/// Return `true` iff the input consumed so far is a complete, valid JSON document
/// satisfying the schema (gating `<eos>` termination).
pub fn SchemaDecoder::is_complete(self : SchemaDecoder) -> Bool {
  match self.mode {
    PureGbnf => self.gbnf_state.is_complete()
    StatefulLayer2 => {
      if self.dead || !self.gbnf_state.is_complete() {
        return false
      }
      match self.inc_json {
        Some(inc) =>
          if !inc.is_complete_value() {
            false
          } else {
            match inc.current_root_json() {
              Some(j) =>
                match self.validator.validate_json(j) {
                  Ok(res) => res.valid
                  Err(_) => false
                }
              None => false
            }
          }
        None => false
      }
    }
  }
}

///|
/// Return the normalized union of Unicode code point ranges syntactically allowed next.
pub fn SchemaDecoder::allowed_ranges(self : SchemaDecoder) -> Array[CharRange] {
  if self.dead {
    []
  } else {
    self.gbnf_state.allowed_ranges()
  }
}

///|
/// Return the number of currently active GBNF parse stacks (or `0` when unsatisfiable).
pub fn SchemaDecoder::active_stack_count(self : SchemaDecoder) -> Int32 {
  if self.dead {
    0
  } else {
    self.gbnf_state.active_stack_count()
  }
}

///|
/// Compute a boolean allow-mask over an LLM token vocabulary.
///
/// If `eos_token_id` is in `0 ..< vocab.length()`, that entry is set to `self.is_complete()`,
/// enforcing the strict Draft 2020-12 completion gate directly inside vocabulary masking.
pub fn SchemaDecoder::mask_vocab(
  self : SchemaDecoder,
  vocab : Array[String],
  eos_token_id~ : Int32 = -1,
) -> Array[Bool] {
  match self.mode {
    PureGbnf => self.gbnf_state.mask_vocab(vocab, eos_token_id~)
    StatefulLayer2 => {
      let n = vocab.length()
      if self.dead {
        return Array::make(n, false)
      }
      let mask = self.gbnf_state.mask_vocab(vocab, eos_token_id~)
      let complete = self.is_complete()
      for id = 0; id < n; id = id + 1 {
        if id == eos_token_id {
          mask[id] = complete
        } else if mask[id] {
          mask[id] = self.can_accept_str_inc_only(vocab[id])
        }
      }
      mask
    }
  }
}

///|
/// Return the sorted list of allowed token IDs for an LLM vocabulary at the current state.
///
/// If `eos_token_id` is in `0 ..< vocab.length()`, it is included iff `self.is_complete()`.
pub fn SchemaDecoder::allowed_token_ids(
  self : SchemaDecoder,
  vocab : Array[String],
  eos_token_id~ : Int32 = -1,
) -> Array[Int32] {
  match self.mode {
    PureGbnf => self.gbnf_state.allowed_token_ids(vocab, eos_token_id~)
    StatefulLayer2 => {
      let mask = self.mask_vocab(vocab, eos_token_id~)
      let ids : Array[Int32] = []
      for i = 0; i < mask.length(); i = i + 1 {
        if mask[i] {
          ids.push(i)
        }
      }
      ids
    }
  }
}

///|
/// Deep-clone the decoder state for beam search, backtracking, or speculative decoding.
pub fn SchemaDecoder::clone(self : SchemaDecoder) -> SchemaDecoder {
  let inc_copy = match self.inc_json {
    Some(inc) => Some(inc.clone())
    None => None
  }
  {
    mode: self.mode,
    validator: self.validator,
    gbnf_state: self.gbnf_state.clone(),
    inc_json: inc_copy,
    raw_buf: self.raw_buf.copy(),
    has_dynamic_ref: self.has_dynamic_ref,
    initial_dead: self.initial_dead,
    dead: self.dead,
    last_err: self.last_err,
  }
}

///|
/// Reset this decoder back to its initial state ready to decode a fresh JSON document.
pub fn SchemaDecoder::reset(self : SchemaDecoder) -> Unit {
  self.gbnf_state.reset()
  match self.inc_json {
    Some(inc) => inc.reset()
    None => ()
  }
  self.raw_buf.clear()
  self.dead = self.initial_dead
  self.last_err = None
}

///|
/// Non-mutating whole-document check returning `true` iff `s` is a complete, valid
/// JSON instance accepted by this decoder.
pub fn SchemaDecoder::matches(self : SchemaDecoder, s : String) -> Bool {
  let tmp = self.clone()
  tmp.reset()
  tmp.accept_str(s) && tmp.is_complete()
}

///|
/// Run full Draft 2020-12 validation on the currently buffered complete JSON value,
/// or return `None` if no complete JSON value has been buffered yet.
pub fn SchemaDecoder::validate_current(
  self : SchemaDecoder,
) -> Result[Draft202012Result, Draft202012Error]? {
  match self.mode {
    StatefulLayer2 => {
      if self.dead {
        return None
      }
      match self.inc_json {
        Some(inc) =>
          match inc.current_root_json() {
            Some(j) => Some(self.validator.validate_json(j))
            None => None
          }
        None => None
      }
    }
    PureGbnf => {
      if !self.gbnf_state.is_complete() {
        return None
      }
      let buf = StringBuilder()
      for c in self.raw_buf {
        buf.write_char(c)
      }
      Some(self.validator.validate(buf.to_string()))
    }
  }
}
