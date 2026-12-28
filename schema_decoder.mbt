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
/// Cumulative step budget for speculative Layer 2 mid-stream subschema pruning.
/// Once reached on an accepted prefix, further mid-stream subschema checks safely
/// defer to final `RootClosed` Draft 2020-12 validation (which always enforces
/// `draft2020_max_eval_steps` and gates `<eos>`).
let max_layer2_prune_steps : Int32 = 100_000

///|
/// Compact path-trie node for O(1)-per-segment `must_hold` memoization with zero
/// prefix-string concatenation or quadratic hashing and a hard `<= 512` node cap.
priv struct PathTrieNode {
  mut cached : (Array[(Json, SchemaResource, String, Bool)], Int32)?
  key_edges : Map[String, Int32]
  idx_edges : Map[Int32, Int32]
}

///|
fn PathTrieNode::new() -> PathTrieNode {
  { cached: None, key_edges: Map([]), idx_edges: Map([]), }
}

///|
fn PathTrieNode::clone(self : PathTrieNode) -> PathTrieNode {
  let k_copy : Map[String, Int32] = Map([])
  self.key_edges.each(fn(k, v) { k_copy[k] = v })
  let i_copy : Map[Int32, Int32] = Map([])
  self.idx_edges.each(fn(k, v) { i_copy[k] = v })
  { cached: self.cached, key_edges: k_copy, idx_edges: i_copy, }
}

///|
let max_mh_cache_entries : Int32 = 512

///|
/// Unified dual-layer JSON Schema constrained decoder supporting zero-FFI incremental
/// token masking, beam-search cloning, transactional rollback, and full Draft 2020-12 semantics.
struct SchemaDecoder {
  initial_mode : DecoderMode
  initial_gbnf_grammar : CompiledGrammar
  mut mode : DecoderMode
  validator : Draft202012Validator
  mut gbnf_state : GrammarState
  mut inc_json : IncJsonState?
  raw_buf : Array[Char]
  mut domain_gbnf_text : String?
  mut has_dynamic_ref : Bool
  initial_dead : Bool
  mut dead : Bool
  mut last_err : String?
  mut prune_eval_steps : Int32
  mut root_must_hold : Array[(Json, SchemaResource, String, Bool)]
  mut mh_trie : Array[PathTrieNode]
  mut last_mh_path : Array[PathSeg]?
  mut last_mh_schemas : Array[(Json, SchemaResource, String, Bool)]
  mut last_mh_cost : Int32
  mut last_mh_trie_id : Int32
}

///|
/// Map a `Draft202012Error` into the unified `SchemaError` type.
fn map_draft2020_error(e : Draft202012Error) -> SchemaError {
  match e {
    InvalidJson(msg) => SchemaError::InvalidJson(msg)
    InvalidSchema(msg) => SchemaError::UnsupportedSchema(msg)
    UnresolvedRef(msg) => SchemaError::InvalidRef(msg)
    InvalidRegex(msg) => SchemaError::UnsupportedSchema(msg)
    EvaluationLimit(msg) => SchemaError::UnsupportedSchema(msg)
  }
}

///|
/// Push all direct schema-position child nodes of `obj` onto `work` iteratively (O(1) call stack).
fn enqueue_schema_children(
  obj : Map[String, Json],
  work : Array[Json],
  include_dependencies : Bool,
) -> Unit {
  obj.each(fn(k, v) {
    if is_single_subschema_keyword(k) {
      work.push(v)
    } else if is_array_subschema_keyword(k) {
      match v {
        Array(arr) =>
          for item in arr {
            work.push(item)
          }
        _ => ()
      }
    } else if is_map_subschema_keyword(k) ||
      (include_dependencies && k == "definitions") {
      match v {
        Object(submap) => submap.each(fn(_, subv) { work.push(subv) })
        _ => ()
      }
    } else if include_dependencies && k == "dependencies" {
      match v {
        Object(submap) =>
          submap.each(fn(_, subv) {
            match subv {
              Object(_) => work.push(subv)
              _ => ()
            }
          })
        _ => ()
      }
    }
  })
}

///|
/// Push schema-position children of `obj` onto `work` with their corresponding
/// `ShapePtrTrie` nodes so every reachable schema location is visited at most
/// once across both direct tree traversal and differently percent-encoded `$ref`
/// spellings (RFC 6901 §6). Charges every newly allocated trie node against
/// `max_routing_scan_nodes` and returns `false` on budget exhaustion.
fn enqueue_schema_children_trie(
  obj : Map[String, Json],
  cur_trie : ShapePtrTrie,
  work : Array[(Json, ShapePtrTrie, Bool)],
  include_dependencies : Bool,
  trie_nodes : Ref[Int32],
) -> Bool {
  let mut within_budget = true
  obj.each(fn(k, v) {
    if !within_budget {
      return
    }
    if is_single_subschema_keyword(k) {
      match cur_trie.step_budgeted(k, trie_nodes, max_routing_scan_nodes) {
        Some(child) => work.push((v, child, false))
        None => within_budget = false
      }
    } else if is_array_subschema_keyword(k) {
      match v {
        Array(arr) =>
          match cur_trie.step_budgeted(k, trie_nodes, max_routing_scan_nodes) {
            Some(base) =>
              for i = 0; i < arr.length(); i = i + 1 {
                match
                  base.step_budgeted(
                    i.to_string(),
                    trie_nodes,
                    max_routing_scan_nodes,
                  ) {
                  Some(child) => work.push((arr[i], child, false))
                  None => {
                    within_budget = false
                    break
                  }
                }
              }
            None => within_budget = false
          }
        _ => ()
      }
    } else if is_map_subschema_keyword(k) ||
      (include_dependencies && k == "definitions") {
      match v {
        Object(submap) =>
          match cur_trie.step_budgeted(k, trie_nodes, max_routing_scan_nodes) {
            Some(base) =>
              submap.each(fn(subk, subv) {
                if !within_budget {
                  return
                }
                match
                  base.step_budgeted(subk, trie_nodes, max_routing_scan_nodes) {
                  Some(child) => work.push((subv, child, false))
                  None => within_budget = false
                }
              })
            None => within_budget = false
          }
        _ => ()
      }
    } else if include_dependencies && k == "dependencies" {
      match v {
        Object(submap) =>
          match cur_trie.step_budgeted(k, trie_nodes, max_routing_scan_nodes) {
            Some(base) =>
              submap.each(fn(subk, subv) {
                if !within_budget {
                  return
                }
                match subv {
                  Object(_) =>
                    match
                      base.step_budgeted(
                        subk, trie_nodes, max_routing_scan_nodes,
                      ) {
                      Some(child) => work.push((subv, child, false))
                      None => within_budget = false
                    }
                  _ => ()
                }
              })
            None => within_budget = false
          }
        _ => ()
      }
    }
  })
  within_budget
}

///|
/// Push any internal `#...` `$ref` JSON Pointer target (including percent-encoded
/// fragments such as `#%2Fcomponents%2Fschemas%2FIp` per RFC 6901 §6) reachable
/// from `obj` onto `work`, deduplicated by canonical decoded `ShapePtrTrie` node.
/// Resolves `root` before touching `root_trie` so dangling pointers allocate zero
/// trie nodes, and charges every newly allocated trie node against `max_routing_scan_nodes`.
fn enqueue_internal_ref_target_trie(
  root : Json,
  obj : Map[String, Json],
  root_trie : ShapePtrTrie,
  work : Array[(Json, ShapePtrTrie, Bool)],
  trie_nodes : Ref[Int32],
) -> Bool {
  match obj.get("$ref") {
    Some(String(ref_str)) if ref_str.has_prefix("#") && ref_str.length() > 1 => {
      let frag = ref_str.unsafe_substring(start=1, end=ref_str.length())
      match percent_decode_utf8(frag) {
        Ok(decoded_ptr) if decoded_ptr.has_prefix("/") =>
          match resolve_rfc6901_pointer(root, decoded_ptr) {
            Some(target) =>
              match
                resolve_shape_trie_ptr_budgeted(
                  root_trie, decoded_ptr, trie_nodes, max_routing_scan_nodes,
                ) {
                Some(target_trie) if !target_trie.visited => {
                  work.push((target, target_trie, false))
                  true
                }
                Some(_) => true
                None => trie_nodes.val <= max_routing_scan_nodes
              }
            None => true
          }
        _ => true
      }
    }
    _ => true
  }
}

///|
let max_routing_scan_nodes : Int32 = 65_536

///|
/// Check whether any schema-position or reachable internal `$ref` target inside `root`
/// declares the `"format"` keyword (single-pass decoded-trie deduplication, failing
/// conservatively `true` if `max_routing_scan_nodes` visits or trie allocations are exceeded).
fn schema_contains_format(root : Json) -> Bool {
  let root_trie = ShapePtrTrie::new()
  let trie_nodes : Ref[Int32] = { val: 1, }
  let work : Array[(Json, ShapePtrTrie, Bool)] = [(root, root_trie, true)]
  let mut visited_count : Int32 = 0
  while work.length() > 0 {
    let (node, trie_node, _) = match work.pop() {
      Some(item) => item
      None => break
    }
    if trie_node.visited {
      continue
    }
    trie_node.visited = true
    visited_count += 1
    if visited_count > max_routing_scan_nodes {
      return true
    }
    let obj = match node {
      Object(m) => m
      _ => continue
    }
    match obj.get("format") {
      Some(String(_)) => return true
      _ => ()
    }
    if !enqueue_internal_ref_target_trie(root, obj, root_trie, work, trie_nodes) {
      return true
    }
    if !enqueue_schema_children_trie(obj, trie_node, work, true, trie_nodes) {
      return true
    }
  }
  false
}

///|
/// Check whether any non-root schema-position or reachable internal `$ref` target inside
/// `root` declares an embedded `"$id"` (single-pass decoded-trie deduplication, failing
/// closed `true` if `max_routing_scan_nodes` visits or trie allocations are exceeded).
fn schema_has_embedded_id(root : Json, is_root : Bool) -> Bool {
  let root_trie = ShapePtrTrie::new()
  let trie_nodes : Ref[Int32] = { val: 1, }
  let work : Array[(Json, ShapePtrTrie, Bool)] = [(root, root_trie, is_root)]
  let mut visited_count : Int32 = 0
  while work.length() > 0 {
    let (node, trie_node, cur_is_root) = match work.pop() {
      Some(item) => item
      None => break
    }
    if trie_node.visited {
      continue
    }
    trie_node.visited = true
    visited_count += 1
    if visited_count > max_routing_scan_nodes {
      return true
    }
    let obj = match node {
      Object(m) => m
      _ => continue
    }
    if !cur_is_root {
      match obj.get("$id") {
        Some(String(id_str)) if is_valid_id_value(id_str) => return true
        _ => ()
      }
    }
    if !enqueue_internal_ref_target_trie(root, obj, root_trie, work, trie_nodes) {
      return true
    }
    if !enqueue_schema_children_trie(obj, trie_node, work, true, trie_nodes) {
      return true
    }
  }
  false
}

///|
/// Check whether any schema-position or reachable internal `$ref` target inside `root`
/// uses `"$dynamicRef"` or `"$dynamicAnchor"` (single-pass decoded-trie deduplication,
/// failing conservatively `true` if `max_routing_scan_nodes` visits or trie allocations are exceeded).
fn schema_uses_dynamic_scope(root : Json) -> Bool {
  let root_trie = ShapePtrTrie::new()
  let trie_nodes : Ref[Int32] = { val: 1, }
  let work : Array[(Json, ShapePtrTrie, Bool)] = [(root, root_trie, true)]
  let mut visited_count : Int32 = 0
  while work.length() > 0 {
    let (node, trie_node, _) = match work.pop() {
      Some(item) => item
      None => break
    }
    if trie_node.visited {
      continue
    }
    trie_node.visited = true
    visited_count += 1
    if visited_count > max_routing_scan_nodes {
      return true
    }
    let obj = match node {
      Object(m) => m
      _ => continue
    }
    if obj.contains("$dynamicRef") || obj.contains("$dynamicAnchor") {
      return true
    }
    if !enqueue_internal_ref_target_trie(root, obj, root_trie, work, trie_nodes) {
      return true
    }
    if !enqueue_schema_children_trie(obj, trie_node, work, true, trie_nodes) {
      return true
    }
  }
  false
}

///|
/// Resolve the active `VocabConfig` directly for a specific `SchemaResource`
/// (preserving resource-local `$schema` dialects even when two resources share a URI).
fn vocab_for_resource(
  validator : Draft202012Validator,
  res : SchemaResource,
) -> VocabConfig {
  let fmt = validator.format_assertion_enabled()
  let fallback = default_vocab_config(fmt)
  let reg = validator.registry()
  match resolve_schema_resource_vocab(reg, res, fmt, fallback) {
    Ok(v) => v
    Err(_) => fallback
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
/// Check whether `node` belongs to the provably 100%-Draft-2020-12-equivalent
/// pure CFG fragment (zero semantic gap on key order, escaped keys, integer float forms,
/// format annotations, untyped keywords, `$id`/`$dynamicRef`, or numeric precision).
fn is_layer1_exact_draft2020_node(node : Json, depth : Int32) -> Bool {
  if depth > 32 {
    return false
  }
  match node {
    True => true
    False => false
    Object(obj) => {
      let mut only_meta = true
      let mut has_type = false
      let mut type_str = ""
      let mut ok = true
      obj.each(fn(k, v) {
        if !ok {
          return
        }
        // Pure annotation / metadata keywords
        if k == "$schema" ||
          k == "$comment" ||
          k == "title" ||
          k == "description" ||
          k == "default" ||
          k == "examples" ||
          k == "deprecated" ||
          k == "readOnly" ||
          k == "writeOnly" ||
          k == "$defs" ||
          k == "definitions" {
          return
        }
        only_meta = false
        if k == "type" {
          match v {
            String(t) if t == "boolean" ||
              t == "null" ||
              t == "string" ||
              t == "number" ||
              t == "array" => {
              has_type = true
              type_str = t
            }
            _ => ok = false
          }
        } else if k == "minLength" || k == "maxLength" {
          // Exact ONLY when paired with explicit `"type": "string"` (verified after loop)
          match v {
            Number(n, repr=r) =>
              match dec_from_json_number(n, r) {
                Some(d) =>
                  match d.to_int_exact() {
                    Some(iv) if iv >= 0 && iv <= 256 => ()
                    _ => ok = false
                  }
                None => ok = false
              }
            _ => ok = false
          }
        } else if k == "minItems" || k == "maxItems" {
          match v {
            Number(n, repr=r) =>
              match dec_from_json_number(n, r) {
                Some(d) =>
                  match d.to_int_exact() {
                    Some(iv) if iv >= 0 && iv <= 256 => ()
                    _ => ok = false
                  }
                None => ok = false
              }
            _ => ok = false
          }
        } else if k == "items" {
          if !is_layer1_exact_draft2020_node(v, depth + 1) {
            ok = false
          }
        } else {
          // Any other keyword (`properties`, `integer`, `format`, `pattern`, `const`, `enum`,
          // `$ref`, `$id`, `$dynamicRef`, `allOf`, `anyOf`, `oneOf`, `not`, etc.) routes to Layer 2
          // by default so `SchemaDecoder::new` guarantees 100% Draft 2020-12 equivalence.
          ok = false
        }
      })
      if !ok {
        return false
      }
      if only_meta {
        return true
      }
      if !has_type {
        return false
      }
      if (obj.contains("minLength") || obj.contains("maxLength")) &&
        type_str != "string" {
        return false
      }
      if (
          obj.contains("minItems") ||
          obj.contains("maxItems") ||
          obj.contains("items")
        ) &&
        type_str != "array" {
        return false
      }
      true
    }
    _ => false
  }
}

///|
/// Check whether any schema-position node inside `root` references an external or metaschema URI.
fn schema_has_external_ref(root : Json) -> Bool {
  let work : Array[Json] = [root]
  while work.length() > 0 {
    let node = match work.pop() {
      Some(n) => n
      None => break
    }
    let obj = match node {
      Object(m) => m
      _ => continue
    }
    match obj.get("$ref") {
      Some(String(r)) if !r.has_prefix("#") => return true
      _ => ()
    }
    enqueue_schema_children(obj, work, false)
  }
  false
}

///|
/// Construct a `SchemaDecoder` from a JSON Schema string with automatic dual-layer routing.
///
/// By default (`canonical_layer1=false`), routes to Layer 1 (`DecoderMode::PureGbnf`) only on the
/// provably exact pure-CFG fragment and automatically uses Layer 2 (`DecoderMode::StatefulLayer2`)
/// whenever Draft 2020-12 semantics allow arbitrary key order, escaped keys, float-form integers
/// (`1.0`), annotation-only `format`, untyped schemas, or non-CFG keywords.
///
/// Operational notes:
/// - Verified 2,306/2,306 across all 67 embedded official Draft 2020-12 test files.
/// - Layer 2 intentionally rejects duplicate JSON object keys (RFC 8259 §4 I-JSON safety), whereas
///   pure-CFG Layer 1 and standalone `Draft202012Validator` do not deduplicate object keys.
/// - Standalone `Draft202012Validator` and Layer 2 enforce a per-validation evaluation step budget
///   (`draft2020_max_eval_steps = 50_000`), whereas pure-CFG Layer 1 (`PureGbnf`) decodes purely via
///   grammar state transitions without invoking the validator step counter; pass `force_layer2=true`
///   if identical validator step-budget enforcement is required on pure-CFG schemas.
/// - Pass `canonical_layer1=true` to opt into the ultra-fast canonical-JSON Layer 1 GBNF fast path
///   (declared key order, canonical integers, inline `pattern`/`oneOf`) for LLM tool-calling generation.
pub fn SchemaDecoder::new(
  schema_str : String,
  format_assertion~ : Bool = false,
  remotes~ : Map[String, String] = Map([]),
  force_layer2~ : Bool = false,
  canonical_layer1~ : Bool = false,
) -> Result[SchemaDecoder, SchemaError] {
  let validator = match
    Draft202012Validator::new(schema_str, format_assertion~, remotes~) {
    Ok(v) => v
    Err(e) => return Err(map_draft2020_error(e))
  }
  let root_schema = validator.root_schema()
  let root_res = validator.registry().root_res
  let root_vocab = vocab_for_resource(validator, root_res)
  let effective_format_assertion = format_assertion ||
    root_vocab.format_assertion
  let has_standard_vocabs = root_vocab.applicator &&
    root_vocab.validation &&
    root_vocab.unevaluated
  let has_fmt_keyword = schema_contains_format(root_schema)
  let has_embedded_id = schema_has_embedded_id(root_schema, true)
  let can_try_layer1 = !force_layer2 &&
    remotes.is_empty() &&
    has_standard_vocabs &&
    !has_embedded_id &&
    (if canonical_layer1 {
      !(effective_format_assertion && has_fmt_keyword)
    } else {
      !has_fmt_keyword && is_layer1_exact_draft2020_node(root_schema, 0)
    })

  if can_try_layer1 {
    match compile_json_schema(schema_str) {
      Ok(cg) =>
        return Ok({
          initial_mode: DecoderMode::PureGbnf,
          initial_gbnf_grammar: cg,
          mode: DecoderMode::PureGbnf,
          validator,
          gbnf_state: GrammarState::new(cg),
          inc_json: None,
          raw_buf: [],
          domain_gbnf_text: None,
          has_dynamic_ref: false,
          initial_dead: false,
          dead: false,
          last_err: None,
          prune_eval_steps: 0,
          root_must_hold: [],
          mh_trie: [PathTrieNode::new()],
          last_mh_path: None,
          last_mh_schemas: [],
          last_mh_cost: 0,
          last_mh_trie_id: -1,
        })
      Err(UnsupportedSchema(_)) | Err(InvalidRef(_)) => ()
      Err(e) => return Err(e)
    }
  }

  let domain_gbnf = build_layer2_domain_gbnf(
    root_schema,
    validation_enabled=root_vocab.validation && root_vocab.applicator,
  )
  let domain_cg = match compile(domain_gbnf) {
    Ok(cg) => cg
    Err(e) => return Err(SchemaError::CompileFailure(e))
  }
  let mut has_dyn = schema_uses_dynamic_scope(root_schema) ||
    schema_has_external_ref(root_schema)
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
  let root_must_hold = expand_unconditional_schemas(validator, [
    (root_schema, root_res, "", true, true),
  ])
  Ok({
    initial_mode: DecoderMode::StatefulLayer2,
    initial_gbnf_grammar: domain_cg,
    mode: DecoderMode::StatefulLayer2,
    validator,
    gbnf_state: GrammarState::new(domain_cg),
    inc_json: Some(IncJsonState::new_internal()),
    raw_buf: [],
    domain_gbnf_text: Some(domain_gbnf),
    has_dynamic_ref: has_dyn,
    initial_dead: is_false_root,
    dead: is_false_root,
    last_err: None,
    prune_eval_steps: 0,
    root_must_hold,
    mh_trie: [PathTrieNode::new()],
    last_mh_path: None,
    last_mh_schemas: [],
    last_mh_cost: 0,
    last_mh_trie_id: -1,
  })
}

///|
/// Build a standalone staged `StatefulLayer2` decoder replayed to `self.raw_buf`
/// WITHOUT mutating `self` (enabling transactional fallback and isolated per-token probes).
fn SchemaDecoder::build_staged_layer2(self : SchemaDecoder) -> SchemaDecoder? {
  let root_schema = self.validator.root_schema()
  let root_res = self.validator.registry().root_res
  let root_vocab = vocab_for_resource(self.validator, root_res)
  let domain_gbnf = build_layer2_domain_gbnf(
    root_schema,
    validation_enabled=root_vocab.validation && root_vocab.applicator,
  )
  let domain_cg = match compile(domain_gbnf) {
    Ok(cg) => cg
    Err(_) => return None
  }
  let has_dyn = schema_uses_dynamic_scope(root_schema) ||
    schema_has_external_ref(root_schema)
  let root_must_hold = expand_unconditional_schemas(self.validator, [
    (root_schema, root_res, "", true, true),
  ])
  let is_false_root = match root_schema {
    False => true
    _ => false
  }
  let staged : SchemaDecoder = {
    initial_mode: self.initial_mode,
    initial_gbnf_grammar: self.initial_gbnf_grammar,
    mode: DecoderMode::StatefulLayer2,
    validator: self.validator,
    gbnf_state: GrammarState::new(domain_cg),
    inc_json: Some(IncJsonState::new_internal()),
    raw_buf: [],
    domain_gbnf_text: Some(domain_gbnf),
    has_dynamic_ref: has_dyn,
    initial_dead: is_false_root,
    dead: is_false_root,
    last_err: None,
    prune_eval_steps: 0,
    root_must_hold,
    mh_trie: [PathTrieNode::new()],
    last_mh_path: None,
    last_mh_schemas: [],
    last_mh_cost: 0,
    last_mh_trie_id: -1,
  }
  for ch in self.raw_buf {
    if !staged.accept_char(ch) {
      return None
    }
  }
  Some(staged)
}

///|
/// Commit a successfully advanced staged `StatefulLayer2` decoder into `self`.
fn SchemaDecoder::commit_staged_layer2(
  self : SchemaDecoder,
  staged : SchemaDecoder,
) -> Unit {
  self.mode = staged.mode
  self.gbnf_state = staged.gbnf_state
  self.inc_json = staged.inc_json
  self.domain_gbnf_text = staged.domain_gbnf_text
  self.has_dynamic_ref = staged.has_dynamic_ref
  self.dead = staged.dead
  self.last_err = staged.last_err
  self.prune_eval_steps = staged.prune_eval_steps
  self.root_must_hold = staged.root_must_hold
  self.mh_trie = staged.mh_trie
  self.last_mh_path = staged.last_mh_path
  self.last_mh_schemas = staged.last_mh_schemas
  self.last_mh_cost = staged.last_mh_cost
  self.last_mh_trie_id = staged.last_mh_trie_id
}

///|
/// Return the Layer 2 static domain GBNF text when running in `StatefulLayer2` mode,
/// or `None` when running in `PureGbnf` mode.
pub fn SchemaDecoder::domain_gbnf(self : SchemaDecoder) -> String? {
  self.domain_gbnf_text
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
/// Determine the effective `(res, schema_ptr, in_schema_pos)` for `schema`
/// entered under `(res, schema_ptr, in_schema_pos)`, switching embedded `$id`
/// resources via `res.embedded_trie` independently of `collided_uris` / enum caching.
fn effective_res_and_ptr_for_schema(
  schema : Json,
  res : SchemaResource,
  schema_ptr : String,
  is_resource_root : Bool,
  in_schema_pos : Bool,
) -> (SchemaResource, String, Bool) {
  if is_resource_root || !in_schema_pos {
    return (res, schema_ptr, in_schema_pos)
  }
  let obj = match schema {
    Object(m) => m
    _ => return (res, schema_ptr, in_schema_pos)
  }
  match obj.get("$id") {
    Some(String(id_str)) if is_valid_id_value(id_str) =>
      match res.lookup_embedded(schema_ptr) {
        Some(embedded) => (embedded, "", true)
        None => (res, schema_ptr, false)
      }
    _ => (res, schema_ptr, in_schema_pos)
  }
}

///|
/// Return `true` iff `schema` imposes zero unconditional validation or applicator
/// constraints (`true`, `{}`, or annotation-only objects without `$ref`/`allOf`).
fn is_noop_must_hold_schema(schema : Json) -> Bool {
  match schema {
    True => true
    Object(obj) => {
      let mut has_effective = false
      obj.each(fn(k, _) {
        if !is_annotation_keyword(k) {
          has_effective = true
        }
      })
      !has_effective
    }
    _ => false
  }
}

///|
/// Expand all unconditionally applicable schemas from `seeds` by following `$ref`
/// and `allOf` (never disjunctive/conditional combinators such as `anyOf`/`oneOf`/`not`/`if`),
/// carrying each subschema's exact `(SchemaResource, schema_ptr, in_schema_pos)`.
fn expand_unconditional_schemas(
  validator : Draft202012Validator,
  seeds : Array[(Json, SchemaResource, String, Bool, Bool)],
) -> Array[(Json, SchemaResource, String, Bool)] {
  let reg = validator.registry()
  let out : Array[(Json, SchemaResource, String, Bool)] = []
  let visited_refs : Map[String, Bool] = Map([])
  let work : Array[(Json, SchemaResource, String, Bool, Bool)] = []
  for seed in seeds {
    work.push(seed)
  }
  let mut idx = 0
  let max_nodes : Int32 = 128
  let max_work : Int32 = 1024
  while idx < work.length() && out.length() < max_nodes && idx < max_work {
    let (schema, raw_res, raw_ptr, is_res_root, raw_in_schema_pos) = work[idx]
    idx += 1
    if is_noop_must_hold_schema(schema) {
      continue
    }
    let (eff_res, eff_ptr, eff_in_schema_pos) = effective_res_and_ptr_for_schema(
      schema, raw_res, raw_ptr, is_res_root, raw_in_schema_pos,
    )
    out.push((schema, eff_res, eff_ptr, eff_in_schema_pos))

    match schema {
      Object(obj) => {
        match obj.get("$ref") {
          Some(String(ref_str)) => {
            let ref_key = "\{eff_res.canonical_uri}\u0000\{eff_ptr}\u0000\{ref_str}"
            if !visited_refs.contains(ref_key) {
              visited_refs[ref_key] = true
              match reg.resolve_ref_from_checked(eff_res, ref_str) {
                Some((target_res, target_schema, target_ptr, _, target_in_pos)) =>
                  work.push(
                    (
                      target_schema,
                      target_res,
                      target_ptr,
                      target_ptr == "",
                      target_in_pos,
                    ),
                  )
                None => ()
              }
            }
          }
          _ => ()
        }
        let vocab = vocab_for_resource(validator, eff_res)
        if vocab.applicator {
          match obj.get("allOf") {
            Some(Array(branches)) => {
              let allof_base = schema_loc(eff_ptr, "allOf")
              for i = 0; i < branches.length(); i = i + 1 {
                work.push(
                  (
                    branches[i],
                    eff_res,
                    append_pointer_segment(allof_base, i.to_string()),
                    false,
                    eff_in_schema_pos,
                  ),
                )
              }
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
/// Look up the child node ID in `self.mh_trie` for `seg` under `node_id` in O(1).
fn SchemaDecoder::mh_trie_step(
  self : SchemaDecoder,
  node_id : Int32,
  seg : PathSeg,
) -> Int32? {
  let node = self.mh_trie[node_id]
  match seg {
    PathSeg::Key(k) => node.key_edges.get(k)
    PathSeg::Index(i) => node.idx_edges.get(i)
  }
}

///|
/// Evict stale entries from `self.mh_trie` when reaching `max_mh_cache_entries` (512),
/// retaining ONLY the active ancestor prefix chain of `path[0..<keep_depth]` strictly
/// capped so the non-root node count never exceeds `max_mh_cache_entries` (512).
fn SchemaDecoder::evict_mh_trie_keeping_ancestors(
  self : SchemaDecoder,
  path : Array[PathSeg],
  keep_depth : Int32,
) -> Int32 {
  let max_keep = if keep_depth < max_mh_cache_entries - 1 {
    keep_depth
  } else {
    max_mh_cache_entries - 1
  }
  let saved : Array[
    (PathSeg, (Array[(Json, SchemaResource, String, Bool)], Int32)?),
  ] = []
  let mut old_id : Int32 = 0
  for i = 0; i < max_keep; i = i + 1 {
    match self.mh_trie_step(old_id, path[i]) {
      Some(next_id) => {
        saved.push((path[i], self.mh_trie[next_id].cached))
        old_id = next_id
      }
      None => break
    }
  }
  let fresh : Array[PathTrieNode] = [PathTrieNode::new()]
  let mut cur_id : Int32 = 0
  for item in saved {
    let (seg, cached_val) = item
    let next_id = fresh.length()
    let child = PathTrieNode::new()
    child.cached = cached_val
    fresh.push(child)
    match seg {
      PathSeg::Key(k) => fresh[cur_id].key_edges[k] = next_id
      PathSeg::Index(idx) => fresh[cur_id].idx_edges[idx] = next_id
    }
    cur_id = next_id
  }
  self.mh_trie = fresh
  self.last_mh_trie_id = -1
  cur_id
}

///|
/// Advance or insert a single child node under `parent_id` for `path[depth_idx]`,
/// storing `(schemas, cost)` in O(1) while enforcing `mh_trie.length() - 1 <= 512`.
/// Returns the child trie node ID (or `-1` if beyond the depth cap).
fn SchemaDecoder::mh_trie_step_or_insert(
  self : SchemaDecoder,
  parent_id : Int32,
  path : Array[PathSeg],
  depth_idx : Int32,
  schemas : Array[(Json, SchemaResource, String, Bool)],
  cost : Int32,
) -> Int32 {
  if depth_idx >= max_mh_cache_entries {
    return -1
  }
  let mut cur_id = parent_id
  if cur_id < 0 || cur_id >= self.mh_trie.length() {
    cur_id = 0
    for i = 0; i < depth_idx; i = i + 1 {
      let seg = path[i]
      match self.mh_trie_step(cur_id, seg) {
        Some(next_id) => cur_id = next_id
        None => {
          if self.mh_trie.length() - 1 >= max_mh_cache_entries {
            cur_id = self.evict_mh_trie_keeping_ancestors(path, i)
            if self.mh_trie.length() - 1 >= max_mh_cache_entries {
              return -1
            }
          }
          let next_id = self.mh_trie.length()
          self.mh_trie.push(PathTrieNode::new())
          match seg {
            PathSeg::Key(k) => self.mh_trie[cur_id].key_edges[k] = next_id
            PathSeg::Index(idx) => self.mh_trie[cur_id].idx_edges[idx] = next_id
          }
          cur_id = next_id
        }
      }
    }
  }
  let seg = path[depth_idx]
  let child_id = match self.mh_trie_step(cur_id, seg) {
    Some(next_id) => next_id
    None => {
      if self.mh_trie.length() - 1 >= max_mh_cache_entries {
        cur_id = self.evict_mh_trie_keeping_ancestors(path, depth_idx)
        if self.mh_trie.length() - 1 >= max_mh_cache_entries {
          return -1
        }
      }
      let next_id = self.mh_trie.length()
      self.mh_trie.push(PathTrieNode::new())
      match seg {
        PathSeg::Key(k) => self.mh_trie[cur_id].key_edges[k] = next_id
        PathSeg::Index(idx) => self.mh_trie[cur_id].idx_edges[idx] = next_id
      }
      next_id
    }
  }
  self.mh_trie[child_id].cached = Some((schemas, cost))
  child_id
}

///|
/// Resolve all `(subschema, res, schema_ptr, in_schema_pos)` tuples guaranteed to
/// apply unconditionally to the JSON value located at `path` from the root document.
///
/// Cache invariants:
/// - Compact integer path-trie (`mh_trie`) gives O(1)-per-segment lookup and
///   incremental continuation from `last_mh_trie_id`, bounded at `<= 512` nodes.
/// - Every cached entry records its exact cumulative logical regex cost (`Int32`)
///   and charges that cost on hit (falling through if `prune_steps + cost` exceeds
///   `max_layer2_prune_steps`), guaranteeing cache-warming never alters pruning outcomes.
/// - Speculative probes pass `allow_cache_write=false` so probing never mutates caches.
fn SchemaDecoder::resolve_must_hold(
  self : SchemaDecoder,
  path : Array[PathSeg],
  prune_steps : Ref[Int32],
  allow_cache_write~ : Bool = true,
) -> Array[(Json, SchemaResource, String, Bool)] {
  let plen = path.length()
  if plen == 0 {
    return self.root_must_hold
  }
  let mut current = self.root_must_hold
  let mut start_idx = 0
  let mut total_cost : Int32 = 0
  let mut write_trie_id : Int32 = 0
  let mut matched_last_prefix = false
  match self.last_mh_path {
    Some(prev) if prune_steps.val + self.last_mh_cost <= max_layer2_prune_steps => {
      let prev_len = prev.length()
      if prev_len == plen && prev == path {
        prune_steps.val += self.last_mh_cost
        return self.last_mh_schemas
      }
      // Fast incremental continuation when extending `last_mh_path` by 1 segment
      // (O(depth) prefix segment check with zero extra trie lookups beyond depth 512,
      // eliminating redundant root-to-leaf trie walks at deep nesting levels).
      if prev_len == plen - 1 {
        let mut is_pref = true
        for i = 0; i < prev_len; i = i + 1 {
          if prev[i] != path[i] {
            is_pref = false
            break
          }
        }
        if is_pref {
          matched_last_prefix = true
          if self.last_mh_trie_id >= 0 &&
            self.last_mh_trie_id < self.mh_trie.length() {
            match self.mh_trie_step(self.last_mh_trie_id, path[plen - 1]) {
              Some(child_id) =>
                match self.mh_trie[child_id].cached {
                  Some((cached, cached_cost)) if prune_steps.val + cached_cost <=
                    max_layer2_prune_steps => {
                    prune_steps.val += cached_cost
                    if allow_cache_write {
                      self.last_mh_path = Some(path)
                      self.last_mh_schemas = cached
                      self.last_mh_cost = cached_cost
                      self.last_mh_trie_id = child_id
                    }
                    return cached
                  }
                  _ => {
                    current = self.last_mh_schemas
                    start_idx = prev_len
                    total_cost = self.last_mh_cost
                    write_trie_id = self.last_mh_trie_id
                  }
                }
              None => {
                current = self.last_mh_schemas
                start_idx = prev_len
                total_cost = self.last_mh_cost
                write_trie_id = self.last_mh_trie_id
              }
            }
          } else {
            current = self.last_mh_schemas
            start_idx = prev_len
            total_cost = self.last_mh_cost
            write_trie_id = -1
          }
        }
      }
    }
    _ => ()
  }
  if !matched_last_prefix {
    // Walk `mh_trie` from root in O(depth) to find exact hit or longest cached ancestor.
    if self.mh_trie.length() > 1 {
      let mut cur_id : Int32 = 0
      for i = 0; i < plen; i = i + 1 {
        match self.mh_trie_step(cur_id, path[i]) {
          Some(next_id) => {
            cur_id = next_id
            match self.mh_trie[cur_id].cached {
              Some((cached, cached_cost)) if prune_steps.val + cached_cost <=
                max_layer2_prune_steps => {
                current = cached
                start_idx = i + 1
                total_cost = cached_cost
                write_trie_id = cur_id
              }
              _ => ()
            }
          }
          None => break
        }
      }
    }
    if start_idx == plen {
      prune_steps.val += total_cost
      if allow_cache_write {
        self.last_mh_path = Some(path)
        self.last_mh_schemas = current
        self.last_mh_cost = total_cost
        self.last_mh_trie_id = write_trie_id
      }
      return current
    }
    // Also check `last_mh_path` if it is an even longer strict prefix than `start_idx`.
    match self.last_mh_path {
      Some(prev) if prev.length() > start_idx &&
        prev.length() < plen &&
        prune_steps.val + self.last_mh_cost <= max_layer2_prune_steps => {
        let mut is_pref = true
        for i = 0; i < prev.length(); i = i + 1 {
          if prev[i] != path[i] {
            is_pref = false
            break
          }
        }
        if is_pref {
          current = self.last_mh_schemas
          start_idx = prev.length()
          total_cost = self.last_mh_cost
          write_trie_id = self.last_mh_trie_id
        }
      }
      _ => ()
    }
  }
  if total_cost > 0 {
    prune_steps.val += total_cost
  }
  let mut deferred_regex = false
  for seg_i = start_idx; seg_i < plen; seg_i = seg_i + 1 {
    let seg = path[seg_i]
    let next_seeds : Array[(Json, SchemaResource, String, Bool, Bool)] = []
    match seg {
      PathSeg::Key(k) => {
        let mut key_chars_opt : Array[Char]? = None
        for entry in current {
          let (schema, res, schema_ptr, in_schema_pos) = entry
          match schema {
            Object(obj) => {
              let vocab = vocab_for_resource(self.validator, res)
              if !vocab.applicator {
                continue
              }
              let mut matched = false
              match obj.get("properties") {
                Some(Object(props_map)) =>
                  match props_map.get(k) {
                    Some(prop_schema) => {
                      matched = true
                      let prop_ptr = append_pointer_segment(
                        schema_loc(schema_ptr, "properties"),
                        k,
                      )
                      next_seeds.push(
                        (prop_schema, res, prop_ptr, false, in_schema_pos),
                      )
                    }
                    None => ()
                  }
                _ => ()
              }
              match obj.get("patternProperties") {
                Some(Object(pat_map)) => {
                  let pat_base = schema_loc(schema_ptr, "patternProperties")
                  let chars_ready : Array[Char]? = match key_chars_opt {
                    Some(cs) => Some(cs)
                    None => {
                      let prep_cost = k.length() / 64
                      let rem_prep = max_layer2_prune_steps - prune_steps.val
                      if prep_cost > rem_prep {
                        prune_steps.val = max_layer2_prune_steps
                        matched = true
                        deferred_regex = true
                        None
                      } else {
                        prune_steps.val += prep_cost
                        total_cost += prep_cost
                        let cs = k.to_array()
                        key_chars_opt = Some(cs)
                        Some(cs)
                      }
                    }
                  }
                  match chars_ready {
                    None => ()
                    Some(key_chars) =>
                      for pat, pat_schema in pat_map {
                        let rem = max_layer2_prune_steps - prune_steps.val
                        if rem <= 0 {
                          // Speculative pruning budget exhausted: treat as matched so
                          // `additionalProperties` never falsely prunes, and defer to RootClosed.
                          matched = true
                          deferred_regex = true
                          break
                        }
                        let regex_cap = if rem >= 50_000 {
                          ecma_max_steps
                        } else {
                          let s = rem * 4
                          if s > ecma_max_steps {
                            ecma_max_steps
                          } else {
                            s
                          }
                        }
                        let (outcome, rsteps) = self.validator.eval_regex_chars_with_budget(
                          pat, key_chars, regex_cap,
                        )
                        let charged = if rsteps > 0 {
                          (rsteps + 3) / 4
                        } else {
                          0
                        }
                        prune_steps.val += charged
                        total_cost += charged
                        if prune_steps.val > max_layer2_prune_steps {
                          prune_steps.val = max_layer2_prune_steps
                        }
                        match outcome {
                          EcmaMatched => {
                            matched = true
                            next_seeds.push(
                              (
                                pat_schema,
                                res,
                                append_pointer_segment(pat_base, pat),
                                false,
                                in_schema_pos,
                              ),
                            )
                          }
                          EcmaSyntaxError(_) | EcmaBudgetExceeded(_) => {
                            matched = true
                            deferred_regex = true
                            if regex_cap < ecma_max_steps {
                              prune_steps.val = max_layer2_prune_steps
                              break
                            }
                          }
                          EcmaNoMatch => ()
                        }
                      }
                  }
                }
                _ => ()
              }
              if !matched {
                match obj.get("additionalProperties") {
                  Some(add_schema) =>
                    next_seeds.push(
                      (
                        add_schema,
                        res,
                        schema_loc(schema_ptr, "additionalProperties"),
                        false,
                        in_schema_pos,
                      ),
                    )
                  None => ()
                }
              }
            }
            _ => ()
          }
        }
      }
      PathSeg::Index(item_idx) =>
        for entry in current {
          let (schema, res, schema_ptr, in_schema_pos) = entry
          match schema {
            Object(obj) => {
              let vocab = vocab_for_resource(self.validator, res)
              if !vocab.applicator {
                continue
              }
              let mut matched_prefix = false
              match obj.get("prefixItems") {
                Some(Array(prefix_arr)) =>
                  if item_idx >= 0 && item_idx < prefix_arr.length() {
                    matched_prefix = true
                    let pi_ptr = append_pointer_segment(
                      schema_loc(schema_ptr, "prefixItems"),
                      item_idx.to_string(),
                    )
                    next_seeds.push(
                      (prefix_arr[item_idx], res, pi_ptr, false, in_schema_pos),
                    )
                  }
                _ => ()
              }
              if !matched_prefix {
                match obj.get("items") {
                  Some(items_schema) =>
                    next_seeds.push(
                      (
                        items_schema,
                        res,
                        schema_loc(schema_ptr, "items"),
                        false,
                        in_schema_pos,
                      ),
                    )
                  None => ()
                }
              }
            }
            _ => ()
          }
        }
    }
    current = expand_unconditional_schemas(self.validator, next_seeds)
    if allow_cache_write && !deferred_regex {
      write_trie_id = self.mh_trie_step_or_insert(
        write_trie_id, path, seg_i, current, total_cost,
      )
    }
    if current.length() == 0 {
      if allow_cache_write && !deferred_regex && seg_i + 1 < plen {
        write_trie_id = self.mh_trie_step_or_insert(
          -1,
          path,
          plen - 1,
          current,
          total_cost,
        )
      }
      break
    }
  }
  if allow_cache_write && !deferred_regex {
    self.last_mh_path = Some(path)
    self.last_mh_schemas = current
    self.last_mh_cost = total_cost
    self.last_mh_trie_id = write_trie_id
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
/// Run one speculative mid-stream subschema validation strictly bounded by the
/// remaining `max_layer2_prune_steps - prune_steps.val` ceiling.
///
/// Returns:
/// - `Ok(Some(res))` when validation completed within budget;
/// - `Ok(None)` when the remaining pruning ceiling was exhausted (safely deferring
///   to final `RootClosed` validation without falsely rejecting valid prefixes);
/// - `Err(e)` when validation hit a genuine error or exceeded the full
///   `draft2020_max_eval_steps` budget on a single subschema check.
fn SchemaDecoder::run_pruning_subschema(
  self : SchemaDecoder,
  schema : Json,
  val : Json,
  res : SchemaResource,
  schema_ptr : String,
  in_schema_pos : Bool,
  prune_steps : Ref[Int32],
) -> Result[Draft202012Result?, Draft202012Error] {
  let rem = max_layer2_prune_steps - prune_steps.val
  if rem <= 0 {
    return Ok(None)
  }
  let budget = if rem < draft2020_max_eval_steps {
    rem
  } else {
    draft2020_max_eval_steps
  }
  let use_enum_cache = in_schema_pos &&
    !self.validator.registry().collided_uris.contains(res.canonical_uri)
  match
    self.validator.validate_subschema_in_resource(
      schema,
      val,
      res,
      schema_ptr~,
      is_resource_root=schema_ptr.length() == 0,
      in_schema_pos~,
      use_enum_cache~,
      step_limit=budget,
    ) {
    Ok(res) => {
      prune_steps.val += self.validator.last_eval_steps()
      if prune_steps.val > max_layer2_prune_steps {
        prune_steps.val = max_layer2_prune_steps
      }
      Ok(Some(res))
    }
    Err(EvaluationLimit(_) as e) => {
      prune_steps.val += self.validator.last_eval_steps()
      if prune_steps.val > max_layer2_prune_steps {
        prune_steps.val = max_layer2_prune_steps
      }
      if budget < draft2020_max_eval_steps {
        // Reduced speculative pruning budget hit: safely defer to `RootClosed`.
        prune_steps.val = max_layer2_prune_steps
        Ok(None)
      } else {
        Err(e)
      }
    }
    Err(e) => {
      prune_steps.val += self.validator.last_eval_steps()
      if prune_steps.val > max_layer2_prune_steps {
        prune_steps.val = max_layer2_prune_steps
      }
      Err(e)
    }
  }
}

///|
/// Validate `val` against every `(schema, res, schema_ptr, in_schema_pos)` tuple in `schemas`,
/// strictly respecting `max_layer2_prune_steps` and deferring cleanly to `RootClosed`.
fn SchemaDecoder::validate_must_hold(
  self : SchemaDecoder,
  schemas : Array[(Json, SchemaResource, String, Bool)],
  val : Json,
  prune_steps : Ref[Int32],
) -> Result[Unit, String] {
  for i = 0; i < schemas.length(); i = i + 1 {
    if prune_steps.val >= max_layer2_prune_steps {
      return Ok(())
    }
    let (schema, res, schema_ptr, in_schema_pos) = schemas[i]
    match
      self.run_pruning_subschema(
        schema, val, res, schema_ptr, in_schema_pos, prune_steps,
      ) {
      Ok(Some(res)) =>
        if !res.valid {
          return Err(format_validation_failure(res))
        }
      Ok(None) => return Ok(())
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
  inc : IncJsonState,
  events : Array[IncJsonEvent],
  prune_steps : Ref[Int32],
  allow_cache_write~ : Bool = true,
) -> Result[Unit, String] {
  for ev in events {
    match ev {
      KeyClosed(obj_path, key, existing_keys, is_dup) => {
        if is_dup {
          return Err("Duplicate object key: \{key}")
        }
        let schemas = self.resolve_must_hold(
          obj_path,
          prune_steps,
          allow_cache_write~,
        )
        let seen_keys_opt = inc.seen_keys_at_path(obj_path)
        let mut key_chars_opt : Array[Char]? = None
        for slot = 0; slot < schemas.length(); slot = slot + 1 {
          let (schema, res, schema_ptr, in_schema_pos) = schemas[slot]
          match schema {
            False => return Err("boolean schema 'false' rejects object")
            Object(obj) => {
              let vocab = vocab_for_resource(self.validator, res)
              if vocab.validation {
                match obj.get("maxProperties") {
                  Some(max_props_json) => {
                    match
                      compare_count_with_json_num(
                        existing_keys.length(),
                        max_props_json,
                      ) {
                      Some(cmp) if cmp > 0 =>
                        return Err(
                          "[maxProperties] object property count exceeds maxProperties at key '\{key}'",
                        )
                      _ => ()
                    }
                    // Necessary-condition pruning: if `dependentRequired[key]` requires
                    // additional unseen keys such that total required keys > `maxProperties`,
                    // no valid object continuation can exist. Uses `seen_keys` in O(|deps|).
                    match obj.get("dependentRequired") {
                      Some(Object(dep_map)) =>
                        match dep_map.get(key) {
                          Some(Array(req_deps)) => {
                            let min_total = match seen_keys_opt {
                              Some(seen_keys) => {
                                let mut missing = 0
                                let extra : Map[String, Bool] = Map([])
                                for dep_item in req_deps {
                                  match dep_item {
                                    String(dk) =>
                                      if !seen_keys.contains(dk) &&
                                        !extra.contains(dk) {
                                        extra[dk] = true
                                        missing += 1
                                      }
                                    _ => ()
                                  }
                                }
                                seen_keys.length() + missing
                              }
                              None => {
                                let seen_set : Map[String, Bool] = Map([])
                                for ek in existing_keys {
                                  seen_set[ek] = true
                                }
                                seen_set[key] = true
                                for dep_item in req_deps {
                                  match dep_item {
                                    String(dk) => seen_set[dk] = true
                                    _ => ()
                                  }
                                }
                                seen_set.length()
                              }
                            }
                            match
                              compare_count_with_json_num(
                                min_total, max_props_json,
                              ) {
                              Some(cmp) if cmp > 0 =>
                                return Err(
                                  "[dependentRequired] key '\{key}' requires at least \{min_total} properties, exceeding maxProperties",
                                )
                              _ => ()
                            }
                          }
                          _ => ()
                        }
                      _ => ()
                    }
                  }
                  None => ()
                }
              }
              if vocab.applicator {
                if !self.has_dynamic_ref &&
                  prune_steps.val < max_layer2_prune_steps {
                  match obj.get("propertyNames") {
                    Some(prop_names_schema) =>
                      match
                        self.run_pruning_subschema(
                          prop_names_schema,
                          Json::string(key),
                          res,
                          schema_loc(schema_ptr, "propertyNames"),
                          in_schema_pos,
                          prune_steps,
                        ) {
                        Ok(Some(res)) =>
                          if !res.valid {
                            return Err(
                              "[propertyNames] property name '\{key}' rejected: \{format_validation_failure(res)}",
                            )
                          }
                        Ok(None) => ()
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
                  Some(Object(pat_map)) => {
                    let chars_ready : Array[Char]? = match key_chars_opt {
                      Some(cs) => Some(cs)
                      None => {
                        let prep_cost = key.length() / 64
                        let rem_prep = max_layer2_prune_steps - prune_steps.val
                        if prep_cost > rem_prep {
                          prune_steps.val = max_layer2_prune_steps
                          matched = true
                          None
                        } else {
                          prune_steps.val += prep_cost
                          let cs = key.to_array()
                          key_chars_opt = Some(cs)
                          Some(cs)
                        }
                      }
                    }
                    match chars_ready {
                      None => ()
                      Some(key_chars) =>
                        for pat, pat_schema in pat_map {
                          let rem = max_layer2_prune_steps - prune_steps.val
                          if rem <= 0 {
                            // Speculative pruning budget exhausted: assume matched so we never falsely reject via additionalProperties.
                            matched = true
                            break
                          }
                          let regex_cap = if rem >= 50_000 {
                            ecma_max_steps
                          } else {
                            let s = rem * 4
                            if s > ecma_max_steps {
                              ecma_max_steps
                            } else {
                              s
                            }
                          }
                          let (outcome, rsteps) = self.validator.eval_regex_chars_with_budget(
                            pat, key_chars, regex_cap,
                          )
                          let charged = if rsteps > 0 {
                            (rsteps + 3) / 4
                          } else {
                            0
                          }
                          prune_steps.val += charged
                          if prune_steps.val > max_layer2_prune_steps {
                            prune_steps.val = max_layer2_prune_steps
                          }
                          match outcome {
                            EcmaMatched => {
                              matched = true
                              match pat_schema {
                                False =>
                                  return Err(
                                    "[patternProperties] property '\{key}' matches pattern '\{pat}' with schema 'false'",
                                  )
                                _ => ()
                              }
                            }
                            EcmaBudgetExceeded(msg) =>
                              if regex_cap < ecma_max_steps {
                                prune_steps.val = max_layer2_prune_steps
                                matched = true
                                break
                              } else {
                                return Err("EvaluationLimit(\{msg})")
                              }
                            EcmaSyntaxError(msg) =>
                              return Err("InvalidRegex(\{msg})")
                            EcmaNoMatch => ()
                          }
                        }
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
          // Container values (`Object`/`Array`) were already validated by `ObjectClosed`/`ArrayClosed`.
          match val {
            Object(_) | Array(_) => ()
            _ => {
              let child_path = append_path_seg(obj_path, PathSeg::Key(key))
              let child_schemas = self.resolve_must_hold(
                child_path,
                prune_steps,
                allow_cache_write~,
              )
              match self.validate_must_hold(child_schemas, val, prune_steps) {
                Ok(_) => ()
                Err(reason) => return Err(reason)
              }
            }
          }
        }
      ArrayItemClosed(arr_path, idx, val, items_so_far) => {
        let arr_schemas = self.resolve_must_hold(
          arr_path,
          prune_steps,
          allow_cache_write~,
        )
        let mut unique_checked = false
        for slot = 0; slot < arr_schemas.length(); slot = slot + 1 {
          let (schema, res, schema_ptr, in_schema_pos) = arr_schemas[slot]
          match schema {
            False => return Err("boolean schema 'false' rejects array")
            Object(obj) => {
              let vocab = vocab_for_resource(self.validator, res)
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
                  Some(True) if !unique_checked => {
                    unique_checked = true
                    let val_key = json_canonical_key_unbounded(val)
                    match inc.arr_unique_key_insert(arr_path, val_key) {
                      Some(true) => ()
                      Some(false) =>
                        return Err(
                          "[uniqueItems] duplicate array item at index \{idx}",
                        )
                      None => ()
                    }
                  }
                  _ => ()
                }
                if !self.has_dynamic_ref &&
                  vocab.applicator &&
                  prune_steps.val < max_layer2_prune_steps {
                  match (obj.get("contains"), obj.get("maxContains")) {
                    (Some(contains_schema), Some(max_c_json)) =>
                      match
                        self.run_pruning_subschema(
                          contains_schema,
                          val,
                          res,
                          schema_loc(schema_ptr, "contains"),
                          in_schema_pos,
                          prune_steps,
                        ) {
                        Ok(Some(res)) =>
                          match
                            inc.arr_contains_count_update(
                              arr_path,
                              slot,
                              res.valid,
                            ) {
                            Some(count) =>
                              match
                                compare_count_with_json_num(count, max_c_json) {
                                Some(cmp) if cmp > 0 =>
                                  return Err(
                                    "[maxContains] matching array items (\{count}) exceed maxContains",
                                  )
                                _ => ()
                              }
                            // Frame already popped in same `]` transition: `ArrayClosed`/`RootClosed` validates it.
                            None => ()
                          }
                        Ok(None) => ()
                        Err(EvaluationLimit(_) as e) => return Err("\{e}")
                        Err(_) => ()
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
          match val {
            Object(_) | Array(_) => ()
            _ => {
              let child_path = append_path_seg(arr_path, PathSeg::Index(idx))
              let child_schemas = self.resolve_must_hold(
                child_path,
                prune_steps,
                allow_cache_write~,
              )
              match self.validate_must_hold(child_schemas, val, prune_steps) {
                Ok(_) => ()
                Err(reason) => return Err(reason)
              }
            }
          }
        }
      }
      ObjectClosed(obj_path, obj_json) =>
        // Root object closure is immediately followed by `RootClosed` in the same batch.
        if !self.has_dynamic_ref && obj_path.length() > 0 {
          let schemas = self.resolve_must_hold(
            obj_path,
            prune_steps,
            allow_cache_write~,
          )
          match self.validate_must_hold(schemas, obj_json, prune_steps) {
            Ok(_) => ()
            Err(reason) => return Err(reason)
          }
        }
      ArrayClosed(arr_path, arr_json) =>
        // Root array closure is immediately followed by `RootClosed` in the same batch.
        if !self.has_dynamic_ref && arr_path.length() > 0 {
          let schemas = self.resolve_must_hold(
            arr_path,
            prune_steps,
            allow_cache_write~,
          )
          match self.validate_must_hold(schemas, arr_json, prune_steps) {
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
/// Compute the tightest `maxLength` bound active on string values at `path`, if any.
fn SchemaDecoder::active_string_max_length(
  self : SchemaDecoder,
  path : Array[PathSeg],
  prune_steps : Ref[Int32],
  allow_cache_write~ : Bool = true,
) -> Int32? {
  if self.has_dynamic_ref {
    return None
  }
  let schemas = self.resolve_must_hold(path, prune_steps, allow_cache_write~)
  let mut best : Int32? = None
  for entry in schemas {
    let (schema, res, _, _) = entry
    match schema {
      Object(obj) => {
        let vocab = vocab_for_resource(self.validator, res)
        if vocab.validation {
          match obj.get("maxLength") {
            Some(Number(n, repr~)) =>
              match dec_from_json_number(n, repr) {
                Some(dec) =>
                  match dec.to_int_exact() {
                    Some(limit) if limit >= 0 =>
                      best = match best {
                        None => Some(limit)
                        Some(cur) => Some(if limit < cur { limit } else { cur })
                      }
                    _ => ()
                  }
                None => ()
              }
            _ => ()
          }
        }
      }
      _ => ()
    }
  }
  best
}

///|
/// Bitmask for the 6 JSON value start categories:
/// bit 0 (1): object (`{`)
/// bit 1 (2): array (`[`)
/// bit 2 (4): string (`"`)
/// bit 3 (8): number/integer (`-`, `0`..`9`)
/// bit 4 (16): boolean (`t`, `f`)
/// bit 5 (32): null (`n`)
fn json_type_name_bit(t : String) -> Int32 {
  match t {
    "object" => 1
    "array" => 2
    "string" => 4
    "number" | "integer" => 8
    "boolean" => 16
    "null" => 32
    _ => 63
  }
}

///|
fn json_value_start_bit(v : Json) -> Int32 {
  match v {
    Object(_) => 1
    Array(_) => 2
    String(_) => 4
    Number(_, ..) => 8
    True | False => 16
    Null => 32
  }
}

///|
fn char_allowed_by_value_type_mask(c : Char, mask : Int32) -> Bool {
  if c == '{' {
    (mask & 1) != 0
  } else if c == '[' {
    (mask & 2) != 0
  } else if c == '"' {
    (mask & 4) != 0
  } else if c == '-' || (c >= '0' && c <= '9') {
    (mask & 8) != 0
  } else if c == 't' || c == 'f' {
    (mask & 16) != 0
  } else if c == 'n' {
    (mask & 32) != 0
  } else {
    false
  }
}

///|
/// Compute the sound bitmask of JSON value start types permitted unconditionally at `val_path`.
fn SchemaDecoder::allowed_value_start_type_mask(
  self : SchemaDecoder,
  val_path : Array[PathSeg],
  prune_steps : Ref[Int32],
  allow_cache_write~ : Bool = true,
) -> Int32 {
  let schemas = self.resolve_must_hold(
    val_path,
    prune_steps,
    allow_cache_write~,
  )
  let mut mask : Int32 = 63
  for entry in schemas {
    if mask == 0 {
      return 0
    }
    let (schema, res, _, _) = entry
    match schema {
      False => return 0
      Object(obj) => {
        let vocab = vocab_for_resource(self.validator, res)
        if vocab.validation {
          match obj.get("type") {
            Some(String(t)) => mask = mask & json_type_name_bit(t)
            Some(Array(arr)) => {
              let mut union_bits : Int32 = 0
              for item in arr {
                match item {
                  String(t) => union_bits = union_bits | json_type_name_bit(t)
                  _ => ()
                }
              }
              mask = mask & union_bits
            }
            _ => ()
          }
          match obj.get("const") {
            Some(cv) => mask = mask & json_value_start_bit(cv)
            None => ()
          }
          match obj.get("enum") {
            Some(Array(arr)) => {
              let mut union_bits : Int32 = 0
              for item in arr {
                union_bits = union_bits | json_value_start_bit(item)
              }
              mask = mask & union_bits
            }
            _ => ()
          }
        }
      }
      _ => ()
    }
  }
  mask
}

///|
/// Filter a small set of ASCII JSON-structural `CharRange`s using predicate `keep`.
fn filter_ascii_ranges(
  ranges : Array[CharRange],
  keep : (Char) -> Bool,
) -> Array[CharRange] {
  let out : Array[CharRange] = []
  for r in ranges {
    if r.end > 127 {
      out.push(r)
      continue
    }
    let mut cur_start : Int32 = -1
    let mut cur_end : Int32 = -1
    for cp = r.start; cp <= r.end; cp = cp + 1 {
      let ok = match cp.to_char() {
        Some(ch) => keep(ch)
        None => false
      }
      if ok {
        if cur_start < 0 {
          cur_start = cp
          cur_end = cp
        } else {
          cur_end = cp
        }
      } else if cur_start >= 0 {
        out.push({ start: cur_start, end: cur_end, })
        cur_start = -1
        cur_end = -1
      }
    }
    if cur_start >= 0 {
      out.push({ start: cur_start, end: cur_end, })
    }
  }
  out
}

///|
/// Check necessary-condition mid-stream constraints on `inc` before feeding `c`:
/// - Reject `,` when an array is already at `maxItems` or an object is at `maxProperties`.
/// - Reject impossible first characters when expecting a JSON value whose unconditional
///   schema restricts `type` / `const` / `enum` / `false`.
fn SchemaDecoder::check_pre_char_pruning(
  self : SchemaDecoder,
  inc : IncJsonState,
  c : Char,
  prune_steps : Ref[Int32],
  allow_cache_write~ : Bool = true,
) -> Result[Unit, String] {
  if !is_json_ws(c) {
    match inc.active_expecting_value_info() {
      Some((val_path, allow_close_bracket)) =>
        if !(allow_close_bracket && c == ']') {
          let type_mask = self.allowed_value_start_type_mask(
            val_path,
            prune_steps,
            allow_cache_write~,
          )
          if type_mask != 63 && !char_allowed_by_value_type_mask(c, type_mask) {
            return Err(
              "[type] value cannot start with '\{c}' under active schema constraints",
            )
          }
        }
      None => ()
    }
  }
  if c == ',' {
    match inc.active_array_comma_info() {
      Some((arr_path, cur_len)) => {
        let arr_schemas = self.resolve_must_hold(
          arr_path,
          prune_steps,
          allow_cache_write~,
        )
        for entry in arr_schemas {
          let (schema, res, _, _) = entry
          match schema {
            Object(obj) => {
              let vocab = vocab_for_resource(self.validator, res)
              if vocab.validation {
                match obj.get("maxItems") {
                  Some(max_items_json) =>
                    match
                      compare_count_with_json_num(cur_len + 1, max_items_json) {
                      Some(cmp) if cmp > 0 =>
                        return Err(
                          "[maxItems] cannot start another array item; length \{cur_len} already reached maxItems",
                        )
                      _ => ()
                    }
                  None => ()
                }
              }
            }
            _ => ()
          }
        }
      }
      None => ()
    }
    match inc.active_object_comma_info() {
      Some((obj_path, cur_len)) => {
        let obj_schemas = self.resolve_must_hold(
          obj_path,
          prune_steps,
          allow_cache_write~,
        )
        for entry in obj_schemas {
          let (schema, res, _, _) = entry
          match schema {
            Object(obj) => {
              let vocab = vocab_for_resource(self.validator, res)
              if vocab.validation {
                match obj.get("maxProperties") {
                  Some(max_props_json) =>
                    match
                      compare_count_with_json_num(cur_len + 1, max_props_json) {
                      Some(cmp) if cmp > 0 =>
                        return Err(
                          "[maxProperties] cannot start another object property; count \{cur_len} already reached maxProperties",
                        )
                      _ => ()
                    }
                  None => ()
                }
              }
            }
            _ => ()
          }
        }
      }
      None => ()
    }
  }
  Ok(())
}

///|
/// Check necessary-condition post-char invariants on `inc` (e.g., mid-string `maxLength`).
fn SchemaDecoder::check_post_char_pruning(
  self : SchemaDecoder,
  inc : IncJsonState,
  prune_steps : Ref[Int32],
  allow_cache_write~ : Bool = true,
) -> Result[Unit, String] {
  match inc.active_normal_value_string_info() {
    Some((val_path, cur_cp_len)) =>
      match
        self.active_string_max_length(val_path, prune_steps, allow_cache_write~) {
        Some(limit) if cur_cp_len > limit =>
          return Err(
            "[maxLength] string prefix length \{cur_cp_len} already exceeds maxLength \{limit}",
          )
        _ => ()
      }
    None => ()
  }
  match inc.active_expecting_next_item_info() {
    Some((false, arr_path, cur_len)) if cur_len > 0 => {
      let arr_schemas = self.resolve_must_hold(
        arr_path,
        prune_steps,
        allow_cache_write~,
      )
      for entry in arr_schemas {
        let (schema, res, _, _) = entry
        match schema {
          Object(obj) => {
            let vocab = vocab_for_resource(self.validator, res)
            if vocab.validation {
              match obj.get("maxItems") {
                Some(max_items_json) =>
                  match
                    compare_count_with_json_num(cur_len + 1, max_items_json) {
                    Some(cmp) if cmp > 0 =>
                      return Err(
                        "[maxItems] cannot start another array item; length \{cur_len} already reached maxItems",
                      )
                    _ => ()
                  }
                None => ()
              }
            }
          }
          _ => ()
        }
      }
    }
    Some((true, obj_path, cur_len)) if cur_len > 0 => {
      let obj_schemas = self.resolve_must_hold(
        obj_path,
        prune_steps,
        allow_cache_write~,
      )
      for entry in obj_schemas {
        let (schema, res, _, _) = entry
        match schema {
          Object(obj) => {
            let vocab = vocab_for_resource(self.validator, res)
            if vocab.validation {
              match obj.get("maxProperties") {
                Some(max_props_json) =>
                  match
                    compare_count_with_json_num(cur_len + 1, max_props_json) {
                    Some(cmp) if cmp > 0 =>
                      return Err(
                        "[maxProperties] cannot start another object property; count \{cur_len} already reached maxProperties",
                      )
                    _ => ()
                  }
                None => ()
              }
            }
          }
          _ => ()
        }
      }
    }
    _ => ()
  }
  Ok(())
}

///|
fn hex_u16_val(u : Int32) -> Int32? {
  if u >= 48 && u <= 57 {
    Some(u - 48)
  } else if u >= 65 && u <= 70 {
    Some(u - 55)
  } else if u >= 97 && u <= 102 {
    Some(u - 87)
  } else {
    None
  }
}

///|
/// Scan a candidate token while inside `InString(_, StrNormal, _)`:
/// if `s` consists strictly of complete JSON string body characters/escapes (no unescaped `"`,
/// no raw control chars, no unterminated escape, no lone surrogate), return `Some(decoded_cp_len)`
/// in O(len(s)) with zero heap allocations so `mask_vocab` stays fast on plain AND escaped vocabularies.
fn scan_open_string_body_token(s : String) -> Int32? {
  let n = s.length()
  let mut i = 0
  let mut cp_len = 0
  while i < n {
    let u = s.code_unit_at(i).to_int()
    if u < 0x20 || u == 34 {
      return None
    }
    if u != 92 {
      // Handle raw UTF-16 surrogate pairs in MoonBit `String` as 1 Unicode scalar value
      if u >= 0xD800 && u <= 0xDBFF {
        if i + 1 >= n {
          return None
        }
        let u2 = s.code_unit_at(i + 1).to_int()
        if u2 < 0xDC00 || u2 > 0xDFFF {
          return None
        }
        cp_len += 1
        i += 2
      } else if u >= 0xDC00 && u <= 0xDFFF {
        return None
      } else {
        cp_len += 1
        i += 1
      }
    } else {
      if i + 1 >= n {
        return None
      }
      let esc = s.code_unit_at(i + 1).to_int()
      if esc == 34 ||
        esc == 92 ||
        esc == 47 ||
        esc == 98 ||
        esc == 102 ||
        esc == 110 ||
        esc == 114 ||
        esc == 116 {
        cp_len += 1
        i += 2
      } else if esc == 117 {
        if i + 6 > n {
          return None
        }
        let mut h = 0
        for j = 0; j < 4; j = j + 1 {
          match hex_u16_val(s.code_unit_at(i + 2 + j).to_int()) {
            Some(d) => h = (h << 4) | d
            None => return None
          }
        }
        if h >= 0xD800 && h <= 0xDBFF {
          // Require complete low surrogate pair inside `s` to stay on the zero-clone path.
          if i + 12 > n ||
            s.code_unit_at(i + 6).to_int() != 92 ||
            s.code_unit_at(i + 7).to_int() != 117 {
            return None
          }
          let mut lo = 0
          for j = 0; j < 4; j = j + 1 {
            match hex_u16_val(s.code_unit_at(i + 8 + j).to_int()) {
              Some(d) => lo = (lo << 4) | d
              None => return None
            }
          }
          if lo < 0xDC00 || lo > 0xDFFF {
            return None
          }
          cp_len += 1
          i += 12
        } else if h >= 0xDC00 && h <= 0xDFFF {
          return None
        } else {
          cp_len += 1
          i += 6
        }
      } else {
        return None
      }
    }
  }
  Some(cp_len)
}

///|
/// Return `true` iff `s` is a non-empty token containing only JSON number characters
/// (`-`, `+`, `.`, `e`, `E`, `0`..`9`) with no structural delimiter or whitespace.
/// Because `domain_gbnf` already validated JSON number syntax, such a token starting
/// at `ExpectValue` stays inside `InNumber` and cannot fire any `IncJsonEvent`.
fn is_pure_incomplete_number_token(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  for c in s {
    let ok = (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '+' ||
      c == '.' ||
      c == 'e' ||
      c == 'E'
    if !ok {
      return false
    }
  }
  true
}

///|
/// Speculatively check whether `s` passes Layer 2 incremental JSON parsing and
/// mid-stream semantic checks without mutating `self` (assuming GBNF syntax already passed).
fn SchemaDecoder::can_accept_str_inc_only(
  self : SchemaDecoder,
  s : String,
) -> Bool {
  let inc = match self.inc_json {
    Some(st) => st
    None => return false
  }
  let cp = inc.begin_tx()
  let tx_steps : Ref[Int32] = { val: self.prune_eval_steps, }
  let mut ok = true
  for c in s {
    match
      self.check_pre_char_pruning(inc, c, tx_steps, allow_cache_write=false) {
      Ok(_) => ()
      Err(_) => {
        ok = false
        break
      }
    }
    match inc.accept_char(c) {
      Err(_) => {
        ok = false
        break
      }
      Ok(events) => {
        match
          self.check_events(inc, events, tx_steps, allow_cache_write=false) {
          Ok(_) => ()
          Err(_) => {
            ok = false
            break
          }
        }
        match
          self.check_post_char_pruning(inc, tx_steps, allow_cache_write=false) {
          Ok(_) => ()
          Err(_) => {
            ok = false
            break
          }
        }
      }
    }
  }
  inc.rollback_tx(cp)
  ok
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
      } else if self.gbnf_state.stack_limit_exceeded() {
        self.gbnf_state.limit_exceeded = false
        self.gbnf_state.scratch.overflowed = false
        match self.build_staged_layer2() {
          Some(staged) =>
            if staged.accept_char(c) {
              self.commit_staged_layer2(staged)
              self.raw_buf.push(c)
              true
            } else {
              self.last_err = staged.last_err
              false
            }
          None => {
            self.last_err = Some("rejected by GBNF grammar")
            false
          }
        }
      } else {
        self.last_err = Some("rejected by GBNF grammar")
        false
      }
    StatefulLayer2 => {
      if self.dead {
        self.last_err = Some("schema is unsatisfiable (false)")
        return false
      }
      let inc = match self.inc_json {
        Some(st) => st
        None => return false
      }
      // Inside a normal JSON string body (`InString(_, StrNormal, _, _, 0)`), the
      // Layer 2 static domain grammar (`char ::= [^"\\\x00-\x1F] | ...`) is a
      // mathematical identity on `gbnf_state.stacks` for every unescaped char >= 0x20.
      let gbnf_str_noop = inc.is_in_normal_string() &&
        c.to_int() >= 0x20 &&
        c != '"' &&
        c != '\\' &&
        self.gbnf_state.stacks.length() > 0
      let next_gbnf_stacks_opt : Array[Array[StackFrame]]? = if gbnf_str_noop {
        None
      } else {
        let ns = step_stacks_with(
          self.gbnf_state.grammar,
          self.gbnf_state.stacks,
          c.to_int(),
          self.gbnf_state.scratch,
        )
        if ns.length() == 0 {
          self.gbnf_state.limit_exceeded = self.gbnf_state.scratch.overflowed
          self.last_err = Some("rejected by Layer 2 JSON domain grammar")
          return false
        }
        Some(ns)
      }
      let cp = inc.begin_tx()
      let tx_steps : Ref[Int32] = { val: self.prune_eval_steps, }
      match self.check_pre_char_pruning(inc, c, tx_steps) {
        Ok(_) => ()
        Err(reason) => {
          inc.rollback_tx(cp)
          self.last_err = Some(reason)
          return false
        }
      }
      match inc.accept_char(c) {
        Err(msg) => {
          inc.rollback_tx(cp)
          self.last_err = Some("JSON syntax error: \{msg}")
          false
        }
        Ok(events) =>
          match self.check_events(inc, events, tx_steps) {
            Ok(_) =>
              match self.check_post_char_pruning(inc, tx_steps) {
                Ok(_) => {
                  inc.commit_tx(cp)
                  self.prune_eval_steps = tx_steps.val
                  match next_gbnf_stacks_opt {
                    Some(ns) => {
                      self.gbnf_state.stacks = ns
                      self.gbnf_state.limit_exceeded = false
                      self.gbnf_state.invalidate_cache()
                    }
                    None => ()
                  }
                  self.last_err = None
                  true
                }
                Err(reason) => {
                  inc.rollback_tx(cp)
                  self.last_err = Some(reason)
                  false
                }
              }
            Err(reason) => {
              inc.rollback_tx(cp)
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
      } else if self.gbnf_state.stack_limit_exceeded() {
        self.gbnf_state.limit_exceeded = false
        self.gbnf_state.scratch.overflowed = false
        match self.build_staged_layer2() {
          Some(staged) =>
            if staged.accept_codepoint(cp) {
              self.commit_staged_layer2(staged)
              match cp.to_char() {
                Some(c) => self.raw_buf.push(c)
                None => ()
              }
              true
            } else {
              self.last_err = staged.last_err
              false
            }
          None => {
            self.last_err = Some("rejected by GBNF grammar")
            false
          }
        }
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
      } else if self.gbnf_state.stack_limit_exceeded() {
        self.gbnf_state.limit_exceeded = false
        self.gbnf_state.scratch.overflowed = false
        match self.build_staged_layer2() {
          Some(staged) =>
            if staged.accept_str(s) {
              self.commit_staged_layer2(staged)
              for c in s {
                self.raw_buf.push(c)
              }
              true
            } else {
              self.last_err = staged.last_err
              false
            }
          None => {
            self.last_err = Some("rejected by GBNF grammar")
            false
          }
        }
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
      let inc = match self.inc_json {
        Some(st) => st
        None => return false
      }
      let gbnf_str_noop = inc.is_in_normal_string() &&
        self.gbnf_state.stacks.length() > 0 &&
        scan_open_string_body_token(s) is Some(_)
      let next_gbnf_stacks_opt : Array[Array[StackFrame]]? = if gbnf_str_noop {
        None
      } else {
        match
          step_str_stacks(
            self.gbnf_state.grammar,
            self.gbnf_state.stacks,
            s,
            scratch=self.gbnf_state.scratch,
          ) {
          Some(ns) => Some(ns)
          None => {
            self.gbnf_state.limit_exceeded = self.gbnf_state.scratch.overflowed
            self.last_err = Some("rejected by Layer 2 JSON domain grammar")
            return false
          }
        }
      }
      let cp = inc.begin_tx()
      let tx_steps : Ref[Int32] = { val: self.prune_eval_steps, }
      for c in s {
        match self.check_pre_char_pruning(inc, c, tx_steps) {
          Ok(_) => ()
          Err(reason) => {
            inc.rollback_tx(cp)
            self.last_err = Some(reason)
            return false
          }
        }
        match inc.accept_char(c) {
          Err(msg) => {
            inc.rollback_tx(cp)
            self.last_err = Some("JSON syntax error: \{msg}")
            return false
          }
          Ok(events) => {
            match self.check_events(inc, events, tx_steps) {
              Ok(_) => ()
              Err(reason) => {
                inc.rollback_tx(cp)
                self.last_err = Some(reason)
                return false
              }
            }
            match self.check_post_char_pruning(inc, tx_steps) {
              Ok(_) => ()
              Err(reason) => {
                inc.rollback_tx(cp)
                self.last_err = Some(reason)
                return false
              }
            }
          }
        }
      }
      inc.commit_tx(cp)
      self.prune_eval_steps = tx_steps.val
      match next_gbnf_stacks_opt {
        Some(ns) => {
          self.gbnf_state.stacks = ns
          self.gbnf_state.limit_exceeded = false
          self.gbnf_state.invalidate_cache()
        }
        None => ()
      }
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
    PureGbnf =>
      if self.gbnf_state.can_accept_codepoint(cp) {
        true
      } else if self.gbnf_state.scratch.overflowed {
        self.gbnf_state.scratch.overflowed = false
        match self.build_staged_layer2() {
          Some(staged) => staged.can_accept_codepoint(cp)
          None => false
        }
      } else {
        false
      }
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
        Some(st) => st
        None => return false
      }
      let tx = inc.begin_tx()
      let tx_steps : Ref[Int32] = { val: self.prune_eval_steps, }
      let ok = match
        self.check_pre_char_pruning(inc, c, tx_steps, allow_cache_write=false) {
        Err(_) => false
        Ok(_) =>
          match inc.accept_char(c) {
            Err(_) => false
            Ok(events) =>
              match
                self.check_events(
                  inc,
                  events,
                  tx_steps,
                  allow_cache_write=false,
                ) {
                Ok(_) =>
                  self.check_post_char_pruning(
                    inc,
                    tx_steps,
                    allow_cache_write=false,
                  )
                  is Ok(_)
                Err(_) => false
              }
          }
      }
      inc.rollback_tx(tx)
      ok
    }
  }
}

///|
/// Non-mutating check whether a multi-character token string `s` can legally be accepted next.
pub fn SchemaDecoder::can_accept_str(self : SchemaDecoder, s : String) -> Bool {
  match self.mode {
    PureGbnf =>
      if self.gbnf_state.can_accept_str(s) {
        true
      } else if self.gbnf_state.scratch.overflowed {
        self.gbnf_state.scratch.overflowed = false
        match self.build_staged_layer2() {
          Some(staged) => staged.can_accept_str(s)
          None => false
        }
      } else {
        false
      }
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
/// Return the normalized union of Unicode code point ranges allowed next.
pub fn SchemaDecoder::allowed_ranges(self : SchemaDecoder) -> Array[CharRange] {
  if self.dead {
    return []
  }
  let base = self.gbnf_state.allowed_ranges()
  match self.mode {
    PureGbnf => base
    StatefulLayer2 =>
      match self.inc_json {
        None => base
        Some(inc) => {
          let probe_steps : Ref[Int32] = { val: self.prune_eval_steps, }
          match inc.active_expecting_value_info() {
            Some((val_path, allow_close_bracket)) => {
              let type_mask = self.allowed_value_start_type_mask(
                val_path,
                probe_steps,
                allow_cache_write=false,
              )
              if type_mask != 63 {
                return filter_ascii_ranges(base, fn(ch) {
                  is_json_ws(ch) ||
                  (allow_close_bracket && ch == ']') ||
                  char_allowed_by_value_type_mask(ch, type_mask)
                })
              }
            }
            None => ()
          }
          if self.check_pre_char_pruning(
              inc,
              ',',
              probe_steps,
              allow_cache_write=false,
            )
            is Err(_) {
            return filter_ascii_ranges(base, fn(ch) { ch != ',' })
          }
          base
        }
      }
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
    PureGbnf => {
      let (mask, overflowed_ids) = self.gbnf_state.mask_vocab_checked(
        vocab,
        eos_token_id~,
      )
      if overflowed_ids.length() > 0 {
        match self.build_staged_layer2() {
          Some(staged) =>
            for id in overflowed_ids {
              mask[id] = staged.can_accept_str(vocab[id])
            }
          None => ()
        }
      }
      mask
    }
    StatefulLayer2 => {
      let n = vocab.length()
      if self.dead {
        return Array::make(n, false)
      }
      let mask = self.gbnf_state.mask_vocab(vocab, eos_token_id~)
      let complete = self.is_complete()
      // Zero-clone fast path #1: inside a normal string body (plain OR complete escape tokens
      // such as `\u0071123` that do not close the string cannot fire any `IncJsonEvent`).
      // Only enable when `active_string_max_length` incurs zero regex step cost so multi-char
      // string tokens match `can_accept_str`/`accept_str` 100% under pruning-budget exhaustion.
      let fast_probe_steps : Ref[Int32] = { val: self.prune_eval_steps, }
      let fast_str_info : (Bool, Int32, Int32?)? = match self.inc_json {
        Some(inc) =>
          match inc.active_normal_string_info() {
            Some((is_key, val_path, cur_cp_len)) => {
              let max_len = if is_key {
                None
              } else {
                self.active_string_max_length(
                  val_path,
                  fast_probe_steps,
                  allow_cache_write=false,
                )
              }
              if fast_probe_steps.val == self.prune_eval_steps {
                Some((is_key, cur_cp_len, max_len))
              } else {
                None
              }
            }
            None => None
          }
        None => None
      }
      // Zero-clone fast path #2: expecting a JSON value where numbers are allowed (`type_mask & 8 != 0`):
      // pure incomplete number tokens (already syntax-checked by `domain_gbnf`) cannot fire any `IncJsonEvent`.
      let fast_expect_num : Bool = match self.inc_json {
        Some(inc) =>
          match inc.active_expecting_value_info() {
            Some((val_path, _)) =>
              (
                self.allowed_value_start_type_mask(
                  val_path,
                  fast_probe_steps,
                  allow_cache_write=false,
                ) &
                8
              ) !=
              0
            None => false
          }
        None => false
      }
      for id = 0; id < n; id = id + 1 {
        if id == eos_token_id {
          mask[id] = complete
        } else if mask[id] {
          let tok = vocab[id]
          match fast_str_info {
            Some((_, cur_cp_len, max_len_opt)) =>
              match scan_open_string_body_token(tok) {
                Some(tok_cp) =>
                  match max_len_opt {
                    None => ()
                    Some(limit) =>
                      if cur_cp_len + tok_cp > limit {
                        mask[id] = false
                      }
                  }
                None => mask[id] = self.can_accept_str_inc_only(tok)
              }
            None =>
              if fast_expect_num && is_pure_incomplete_number_token(tok) {
                // `domain_gbnf` already validated JSON number prefix syntax and `type_mask` permits numbers.
                ()
              } else {
                mask[id] = self.can_accept_str_inc_only(tok)
              }
          }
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
  let mask = self.mask_vocab(vocab, eos_token_id~)
  let ids : Array[Int32] = []
  for i = 0; i < mask.length(); i = i + 1 {
    if mask[i] {
      ids.push(i)
    }
  }
  ids
}

///|
/// Deep-clone the decoder state for beam search, backtracking, or speculative decoding.
pub fn SchemaDecoder::clone(self : SchemaDecoder) -> SchemaDecoder {
  let inc_copy = match self.inc_json {
    Some(inc) => Some(inc.clone())
    None => None
  }
  let trie_copy : Array[PathTrieNode] = Array(capacity=self.mh_trie.length())
  for n in self.mh_trie {
    trie_copy.push(n.clone())
  }
  {
    initial_mode: self.initial_mode,
    initial_gbnf_grammar: self.initial_gbnf_grammar,
    mode: self.mode,
    validator: self.validator,
    gbnf_state: self.gbnf_state.clone(),
    inc_json: inc_copy,
    raw_buf: self.raw_buf.copy(),
    domain_gbnf_text: self.domain_gbnf_text,
    has_dynamic_ref: self.has_dynamic_ref,
    initial_dead: self.initial_dead,
    dead: self.dead,
    last_err: self.last_err,
    prune_eval_steps: self.prune_eval_steps,
    root_must_hold: self.root_must_hold,
    mh_trie: trie_copy,
    last_mh_path: self.last_mh_path,
    last_mh_schemas: self.last_mh_schemas,
    last_mh_cost: self.last_mh_cost,
    last_mh_trie_id: self.last_mh_trie_id,
  }
}

///|
/// Reset this decoder back to its initial state (and initial execution layer)
/// ready to decode a fresh JSON document.
pub fn SchemaDecoder::reset(self : SchemaDecoder) -> Unit {
  if self.mode != self.initial_mode {
    self.mode = self.initial_mode
    self.gbnf_state = GrammarState::new(self.initial_gbnf_grammar)
    if self.initial_mode is PureGbnf {
      self.inc_json = None
      self.domain_gbnf_text = None
      self.has_dynamic_ref = false
      self.root_must_hold = []
    }
  } else {
    self.gbnf_state.reset()
    match self.inc_json {
      Some(inc) => inc.reset()
      None => ()
    }
  }
  self.raw_buf.clear()
  self.dead = self.initial_dead
  self.last_err = None
  self.prune_eval_steps = 0
  self.mh_trie = [PathTrieNode::new()]
  self.last_mh_path = None
  self.last_mh_schemas = []
  self.last_mh_cost = 0
  self.last_mh_trie_id = -1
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
