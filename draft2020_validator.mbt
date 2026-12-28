///|
/// Full JSON Schema Draft 2020-12 validator implementing Core, Applicator,
/// Unevaluated, Validation, Format-Assertion/Annotation, and `$vocabulary`
/// semantics in pure MoonBit 1.0.

///|
/// Errors raised while constructing or running a Draft 2020-12 validator.
#derive(Debug, Eq)
pub(all) enum Draft202012Error {
  InvalidJson(String)
  InvalidSchema(String)
  UnresolvedRef(String)
  InvalidRegex(String)
  EvaluationLimit(String)
}

///|
/// Format Draft 2020-12 validator errors for display.
pub impl Show for Draft202012Error with fn output(self, logger) {
  match self {
    InvalidJson(msg) => logger.write_string("InvalidJson(\{msg})")
    InvalidSchema(msg) => logger.write_string("InvalidSchema(\{msg})")
    UnresolvedRef(msg) => logger.write_string("UnresolvedRef(\{msg})")
    InvalidRegex(msg) => logger.write_string("InvalidRegex(\{msg})")
    EvaluationLimit(msg) => logger.write_string("EvaluationLimit(\{msg})")
  }
}

///|
/// A single structured validation failure diagnostic.
#derive(Debug, Eq)
pub(all) struct ValidationDetail {
  instance_path : String
  schema_path : String
  keyword : String
  message : String
}

///|
/// Format a validation detail diagnostic for display.
pub impl Show for ValidationDetail with fn output(self, logger) {
  logger.write_string(
    "ValidationDetail(instance=\{self.instance_path}, schema=\{self.schema_path}, keyword=\{self.keyword}, message=\{self.message})",
  )
}

///|
/// Result of validating a JSON instance against a Draft 2020-12 schema.
#derive(Debug, Eq)
pub(all) struct Draft202012Result {
  valid : Bool
  errors : Array[ValidationDetail]
}

///|
/// Format a validation result for display.
pub impl Show for Draft202012Result with fn output(self, logger) {
  logger.write_string(
    "Draft202012Result(valid=\{self.valid}, errors=\{self.errors.length()})",
  )
}

///|
/// Compiled JSON Schema Draft 2020-12 validator with offline metaschema and
/// remote schema registry.
struct Draft202012Validator {
  root_schema : Json
  registry : SchemaRegistry
  format_assertion : Bool
  eval_steps : Ref[Int32]
  step_limit : Ref[Int32]
  in_schema_pos : Ref[Bool]
  use_enum_cache : Ref[Bool]
  regex_cache : Map[String, Result[EcmaRegex, String]]
  enum_cache : Map[String, Map[String, Bool]]
}

///|
fn Draft202012Validator::last_eval_steps(self : Draft202012Validator) -> Int32 {
  if self.eval_steps.val > self.step_limit.val {
    self.step_limit.val
  } else {
    self.eval_steps.val
  }
}

///|
fn Draft202012Validator::compile_regex_cached(
  self : Draft202012Validator,
  pattern : String,
) -> Result[EcmaRegex, String] {
  match self.regex_cache.get(pattern) {
    Some(r) => r
    None => {
      let r = ecma_compile_regex(pattern)
      if self.regex_cache.length() < 512 {
        self.regex_cache[pattern] = r
      }
      r
    }
  }
}

///|
/// Evaluate `pattern` against pre-converted `chars` with an explicit ECMA regex
/// step cap, returning `(outcome, steps_used)` without touching `self.eval_steps`.
fn Draft202012Validator::eval_regex_chars_with_budget(
  self : Draft202012Validator,
  pattern : String,
  chars : Array[Char],
  max_regex_steps : Int32,
) -> (EcmaEvalOutcome, Int32) {
  match self.compile_regex_cached(pattern) {
    Ok(compiled) =>
      ecma_regex_eval_compiled_chars_budgeted(
        compiled, pattern, chars, max_regex_steps,
      )
    Err(e) => (EcmaSyntaxError(e), 0)
  }
}

///|
/// Evaluate `pattern` against pre-converted `chars` within the validator's active
/// remaining evaluation step budget, charging `(regex_steps + 3) / 4` steps.
fn Draft202012Validator::eval_regex_chars(
  self : Draft202012Validator,
  pattern : String,
  chars : Array[Char],
) -> EcmaEvalOutcome {
  let rem_eval = self.step_limit.val - self.eval_steps.val
  if rem_eval <= 0 {
    self.eval_steps.val = self.step_limit.val
    return EcmaBudgetExceeded(
      "maximum Draft 2020-12 evaluation step budget (\{self.step_limit.val}) exceeded",
    )
  }
  let regex_cap = if rem_eval >= 50_000 {
    ecma_max_steps
  } else {
    let scaled = rem_eval * 4
    if scaled > ecma_max_steps {
      ecma_max_steps
    } else {
      scaled
    }
  }
  let (outcome, used_regex_steps) = self.eval_regex_chars_with_budget(
    pattern, chars, regex_cap,
  )
  let charged = if used_regex_steps > 0 {
    (used_regex_steps + 3) / 4
  } else {
    0
  }
  self.eval_steps.val += charged
  if self.eval_steps.val > self.step_limit.val {
    self.eval_steps.val = self.step_limit.val
    return EcmaBudgetExceeded(
      "maximum Draft 2020-12 evaluation step budget (\{self.step_limit.val}) exceeded",
    )
  }
  outcome
}

///|
/// Charge input-string preparation (`text.to_array()`) once per string conversion
/// against `self.eval_steps` (1 step per 64 UTF-16 code units).
fn Draft202012Validator::prepare_regex_chars(
  self : Draft202012Validator,
  text : String,
) -> Result[Array[Char], String] {
  let prep_cost = text.length() / 64
  if prep_cost > 0 {
    self.eval_steps.val += prep_cost
    if self.eval_steps.val > self.step_limit.val {
      self.eval_steps.val = self.step_limit.val
      return Err(
        "maximum Draft 2020-12 evaluation step budget (\{self.step_limit.val}) exceeded",
      )
    }
  }
  Ok(text.to_array())
}

///|
/// Evaluate `pattern` against `text` within the validator's active remaining
/// evaluation step budget (charging both input conversion and regex execution).
fn Draft202012Validator::eval_regex(
  self : Draft202012Validator,
  pattern : String,
  text : String,
) -> EcmaEvalOutcome {
  let chars = match self.prepare_regex_chars(text) {
    Ok(c) => c
    Err(msg) => return EcmaBudgetExceeded(msg)
  }
  self.eval_regex_chars(pattern, chars)
}

///|
/// Active Draft 2020-12 vocabulary enablement flags for a schema resource.
priv struct VocabConfig {
  applicator : Bool
  unevaluated : Bool
  validation : Bool
  format_assertion : Bool
  format_assertion_vocab : Bool
}

///|
/// Internal evaluation result carrying validity, diagnostics, and current-node
/// annotations for `unevaluatedProperties` and `unevaluatedItems`.
priv struct EvalResult {
  valid : Bool
  errors : Array[ValidationDetail]
  evaluated_props : Map[String, Bool]
  evaluated_items_all : Bool
  evaluated_items_indices : Map[Int32, Bool]
}

///|
/// Maximum recursive schema evaluation depth to guard against infinite `$ref` cycles.
let draft2020_max_eval_depth : Int32 = 80

///|
/// Maximum total subschema evaluation calls per validation invocation (guards against
/// exponential acyclic `$ref` DAG amplification below the depth limit).
let draft2020_max_eval_steps : Int32 = 50_000

///|
let vocab_uri_core : String = "https://json-schema.org/draft/2020-12/vocab/core"

///|
let vocab_uri_applicator : String = "https://json-schema.org/draft/2020-12/vocab/applicator"

///|
let vocab_uri_unevaluated : String = "https://json-schema.org/draft/2020-12/vocab/unevaluated"

///|
let vocab_uri_validation : String = "https://json-schema.org/draft/2020-12/vocab/validation"

///|
let vocab_uri_meta_data : String = "https://json-schema.org/draft/2020-12/vocab/meta-data"

///|
let vocab_uri_format_annotation : String = "https://json-schema.org/draft/2020-12/vocab/format-annotation"

///|
let vocab_uri_format_assertion : String = "https://json-schema.org/draft/2020-12/vocab/format-assertion"

///|
let vocab_uri_content : String = "https://json-schema.org/draft/2020-12/vocab/content"

///|
fn is_known_draft2020_vocab(uri : String) -> Bool {
  uri == vocab_uri_core ||
  uri == vocab_uri_applicator ||
  uri == vocab_uri_unevaluated ||
  uri == vocab_uri_validation ||
  uri == vocab_uri_meta_data ||
  uri == vocab_uri_format_annotation ||
  uri == vocab_uri_format_assertion ||
  uri == vocab_uri_content
}

///|
fn default_vocab_config(format_assertion : Bool) -> VocabConfig {
  {
    applicator: true,
    unevaluated: true,
    validation: true,
    format_assertion,
    format_assertion_vocab: false,
  }
}

///|
/// Implementation-defined single-vocabulary `VocabConfig` policy when a schema
/// directly specifies one of the eight built-in Draft 2020-12 individual
/// vocabulary meta-schemas as `$schema` (kept separate from the upstream JSON
/// documents, which omit `$vocabulary`, and active only when the built-in
/// meta-schema resource has not been overridden by a caller document).
fn builtin_single_vocab_config(
  uri : String,
  global_format_assertion : Bool,
) -> VocabConfig? {
  match strip_empty_fragment(uri) {
    "https://json-schema.org/draft/2020-12/meta/core"
    | "https://json-schema.org/draft/2020-12/meta/meta-data"
    | "https://json-schema.org/draft/2020-12/meta/format-annotation"
    | "https://json-schema.org/draft/2020-12/meta/content" =>
      Some({
        applicator: false,
        unevaluated: false,
        validation: false,
        format_assertion: global_format_assertion,
        format_assertion_vocab: false,
      })
    "https://json-schema.org/draft/2020-12/meta/applicator" =>
      Some({
        applicator: true,
        unevaluated: false,
        validation: false,
        format_assertion: global_format_assertion,
        format_assertion_vocab: false,
      })
    "https://json-schema.org/draft/2020-12/meta/unevaluated" =>
      Some({
        applicator: false,
        unevaluated: true,
        validation: false,
        format_assertion: global_format_assertion,
        format_assertion_vocab: false,
      })
    "https://json-schema.org/draft/2020-12/meta/validation" =>
      Some({
        applicator: false,
        unevaluated: false,
        validation: true,
        format_assertion: global_format_assertion,
        format_assertion_vocab: false,
      })
    "https://json-schema.org/draft/2020-12/meta/format-assertion" =>
      Some({
        applicator: false,
        unevaluated: false,
        validation: false,
        format_assertion: true,
        format_assertion_vocab: true,
      })
    _ => None
  }
}

///|
/// Resolve the active `VocabConfig` for a metaschema URI (if present), falling back
/// to `fallback` if `meta_uri_opt` is `None` or declares no `$vocabulary`.
fn resolve_dialect_vocab_uri(
  registry : SchemaRegistry,
  meta_uri_opt : String?,
  global_format_assertion : Bool,
  fallback : VocabConfig,
) -> Result[VocabConfig, Draft202012Error] {
  let meta_uri = match meta_uri_opt {
    Some(s) => s
    None => return Ok(fallback)
  }
  let (meta_res, meta_schema, is_builtin_root) = match
    registry.resolve_metaschema_target(meta_uri) {
    Some(triple) => triple
    None => return Ok(fallback)
  }
  let vocab_map = match meta_schema {
    Object(meta_obj) =>
      match meta_obj.get("$vocabulary") {
        Some(Object(vm)) => vm
        _ =>
          if is_builtin_root {
            return Ok(
              builtin_single_vocab_config(
                meta_res.canonical_uri,
                global_format_assertion,
              ).unwrap_or(fallback),
            )
          } else {
            return Ok(fallback)
          }
      }
    _ => return Ok(fallback)
  }
  for uri, req in vocab_map {
    if !is_known_draft2020_vocab(uri) {
      match req {
        True =>
          return Err(
            Draft202012Error::InvalidSchema(
              "unsupported required vocabulary: \{uri}",
            ),
          )
        _ => ()
      }
    }
  }
  let has_fmt_assert_vocab = vocab_map.contains(vocab_uri_format_assertion)
  Ok({
    applicator: vocab_map.contains(vocab_uri_applicator),
    unevaluated: vocab_map.contains(vocab_uri_unevaluated),
    validation: vocab_map.contains(vocab_uri_validation),
    format_assertion: global_format_assertion || has_fmt_assert_vocab,
    format_assertion_vocab: has_fmt_assert_vocab,
  })
}

///|
/// Resolve the active `VocabConfig` for a registered `SchemaResource` using its
/// effective (declared or inherited) `$schema` dialect URI.
fn resolve_schema_resource_vocab(
  registry : SchemaRegistry,
  res : SchemaResource,
  global_format_assertion : Bool,
  fallback : VocabConfig,
) -> Result[VocabConfig, Draft202012Error] {
  resolve_dialect_vocab_uri(
    registry,
    res.dialect_schema_uri,
    global_format_assertion,
    fallback,
  )
}

///|
/// Resolve the active `VocabConfig` for a schema resource based on its `$schema`
/// metaschema `$vocabulary` declaration, falling back to `fallback` if `$schema`
/// is absent or declares no `$vocabulary`.
fn resolve_resource_vocab(
  registry : SchemaRegistry,
  res_schema : Json,
  global_format_assertion : Bool,
  fallback : VocabConfig,
) -> Result[VocabConfig, Draft202012Error] {
  let meta_uri_opt = match res_schema {
    Object(obj) =>
      match obj.get("$schema") {
        Some(String(s)) => Some(s)
        _ => None
      }
    _ => None
  }
  resolve_dialect_vocab_uri(
    registry, meta_uri_opt, global_format_assertion, fallback,
  )
}

///|
fn eval_ok_empty() -> EvalResult {
  {
    valid: true,
    errors: [],
    evaluated_props: Map([]),
    evaluated_items_all: false,
    evaluated_items_indices: Map([]),
  }
}

///|
fn eval_fail_one(
  instance_path : String,
  schema_path : String,
  keyword : String,
  message : String,
) -> EvalResult {
  {
    valid: false,
    errors: [{ instance_path, schema_path, keyword, message, }],
    evaluated_props: Map([]),
    evaluated_items_all: false,
    evaluated_items_indices: Map([]),
  }
}

///|
/// Build a canonical `DecNum` from a non-negative `Int32`.
fn dec_from_nonneg_int(n : Int32) -> DecNum {
  if n == 0 {
    let zero = @bigint.BigInt::from_int(0)
    { neg: false, coeff: zero, exp10: zero, }
  } else {
    let mut x = n
    let mut e = 0
    while x % 10 == 0 {
      x = x / 10
      e += 1
    }
    {
      neg: false,
      coeff: @bigint.BigInt::from_int(x),
      exp10: @bigint.BigInt::from_int(e),
    }
  }
}

///|
/// Compare a non-negative `Int32` count against a JSON number value using exact
/// decimal arithmetic. Returns `Some(-1 | 0 | 1)` or `None` if `num_json` is not a number.
fn compare_count_with_json_num(count : Int32, num_json : Json) -> Int32? {
  match num_json {
    Number(n, repr=r) =>
      match dec_from_json_number(n, r) {
        Some(target) => Some(dec_from_nonneg_int(count).compare(target))
        None => None
      }
    _ => None
  }
}

///|
/// Check whether `val` matches a single Draft 2020-12 primitive type name.
fn matches_json_type(val : Json, type_name : String) -> Bool {
  match type_name {
    "null" =>
      match val {
        Null => true
        _ => false
      }
    "boolean" =>
      match val {
        True | False => true
        _ => false
      }
    "object" =>
      match val {
        Object(_) => true
        _ => false
      }
    "array" =>
      match val {
        Array(_) => true
        _ => false
      }
    "string" =>
      match val {
        String(_) => true
        _ => false
      }
    "number" =>
      match val {
        Number(_, ..) => true
        _ => false
      }
    "integer" =>
      match val {
        Number(n, repr=r) =>
          match dec_from_json_number(n, r) {
            Some(d) => d.is_integer()
            None => false
          }
        _ => false
      }
    _ => false
  }
}

///|
/// Build a schema location pointer string by appending a keyword token.
fn schema_loc(schema_ptr : String, keyword : String) -> String {
  append_pointer_segment(schema_ptr, keyword)
}

///|
/// Append all diagnostics from `src` into `dst`.
fn push_all_errors(
  dst : Array[ValidationDetail],
  src : Array[ValidationDetail],
) -> Unit {
  for e in src {
    dst.push(e)
  }
}

///|
/// Merge annotations from a passing `EvalResult` into local tracking state.
fn merge_eval_annotations(
  props : Map[String, Bool],
  items_all : Ref[Bool],
  items_indices : Map[Int32, Bool],
  res : EvalResult,
) -> Unit {
  res.evaluated_props.each(fn(k, _) { props[k] = true })
  if res.evaluated_items_all {
    items_all.val = true
  }
  res.evaluated_items_indices.each(fn(idx, _) { items_indices[idx] = true })
}

///|
/// Check whether `schema_json` is a valid JSON Schema root (object or boolean).
fn is_valid_schema_node(schema_json : Json) -> Bool {
  match schema_json {
    Object(_) | True | False => true
    _ => false
  }
}

///|
/// Eagerly pre-index large `enum` sets (`length >= 16`) strictly per canonical,
/// uncollided `SchemaResource` directly from `registry.resources` (plus `root_res`
/// if uncollided), walking each resource exclusively on its own `res.schema` and
/// stopping at embedded `$id` boundaries (since every uncollided embedded `$id`
/// is already its own canonical entry in `registry.resources`). Eliminates
/// cross-document enum cache poisoning and unbudgeted `json_deep_equal` by construction.
fn preindex_enum_cache(
  registry : SchemaRegistry,
  root_res : SchemaResource,
) -> Map[String, Map[String, Bool]] {
  let cache : Map[String, Map[String, Bool]] = Map([])
  let max_tables : Int32 = 512
  let max_single_enum : Int32 = 16_384
  let max_total_items : Int32 = 100_000
  let max_item_key_steps : Int32 = 4096
  let max_preindex_nodes : Int32 = 16_384
  let max_total_ptr_chars : Int32 = 500_000
  let mut total_items : Int32 = 0
  let mut total_nodes : Int32 = 0
  let mut total_ptr_chars : Int32 = 0

  let add_seg_ptr_len = fn(base_len : Int32, seg : String) -> Int32 {
    let cap = max_total_ptr_chars + 1
    if base_len >= cap {
      return cap
    }
    let mut len = base_len + 1 + seg.length()
    if len >= cap {
      return cap
    }
    for c in seg {
      if c == '~' || c == '/' {
        len += 1
        if len >= cap {
          return cap
        }
      }
    }
    len
  }

  let index_resource_own_schema = fn(res : SchemaResource) -> Unit {
    if registry.collided_uris.contains(res.canonical_uri) {
      return
    }
    let (has_app, has_uneval, has_content) = registry.lookup_vocab_flags(
      res.dialect_schema_uri,
    )
    let work : Array[(Json, PtrNode, Int32, Bool)] = [
      (res.schema, PtrNode::PtrRoot, 0, true),
    ]
    let mut head = 0
    while head < work.length() &&
          cache.length() < max_tables &&
          total_nodes < max_preindex_nodes {
      let (node, pointer_node, ptr_char_len, is_resource_root) = work[head]
      head += 1
      total_nodes += 1
      let obj = match node {
        Object(m) => m
        _ => continue
      }
      // Stop at embedded `$id` boundaries: each uncollided embedded resource is
      // indexed independently from its own canonical entry in `registry.resources`.
      if !is_resource_root {
        match obj.get("$id") {
          Some(String(id_str)) if is_valid_id_value(id_str) => continue
          _ => ()
        }
      }

      if cache.length() < max_tables &&
        ptr_char_len <= max_total_ptr_chars - total_ptr_chars {
        match obj.get("enum") {
          Some(Array(allowed)) if allowed.length() >= 16 => {
            let ptr_str = pointer_node.to_pointer_string()
            total_ptr_chars += ptr_str.length()
            let node_key = "\{res.canonical_uri}\u0000\{ptr_str}"
            if !cache.contains(node_key) &&
              allowed.length() <= max_single_enum &&
              cache.length() < max_tables &&
              total_items + allowed.length() <= max_total_items {
              let built : Map[String, Bool] = Map([])
              let mut all_ok = true
              for candidate in allowed {
                let item_steps : Ref[Int32] = { val: 0, }
                match
                  json_canonical_key_budgeted(
                    candidate, item_steps, max_item_key_steps,
                  ) {
                  Ok(ck) => built[ck] = true
                  Err(_) => {
                    all_ok = false
                    break
                  }
                }
              }
              if all_ok {
                cache[node_key] = built
                total_items += allowed.length()
              }
            }
          }
          _ => ()
        }
      }

      obj.each(fn(k, v) {
        if is_single_subschema_keyword_for_vocab(
            k, has_app, has_uneval, has_content,
          ) {
          work.push(
            (
              v,
              ptr_seg(pointer_node, k),
              add_seg_ptr_len(ptr_char_len, k),
              false,
            ),
          )
        } else if is_array_subschema_keyword_for_vocab(k, has_app) {
          match v {
            Array(arr) => {
              let base_ptr = ptr_seg(pointer_node, k)
              let base_len = add_seg_ptr_len(ptr_char_len, k)
              for i = 0; i < arr.length(); i = i + 1 {
                let iseg = i.to_string()
                work.push(
                  (
                    arr[i],
                    ptr_seg(base_ptr, iseg),
                    add_seg_ptr_len(base_len, iseg),
                    false,
                  ),
                )
              }
            }
            _ => ()
          }
        } else if is_map_subschema_keyword_for_vocab(
            k,
            res.dialect_schema_uri,
            has_app,
          ) {
          match v {
            Object(submap) => {
              let base_ptr = ptr_seg(pointer_node, k)
              let base_len = add_seg_ptr_len(ptr_char_len, k)
              submap.each(fn(subk, subv) {
                work.push(
                  (
                    subv,
                    ptr_seg(base_ptr, subk),
                    add_seg_ptr_len(base_len, subk),
                    false,
                  ),
                )
              })
            }
            _ => ()
          }
        }
      })
    }
  }

  let seen_res_ids : Map[Int32, Bool] = Map([])
  if !registry.collided_uris.contains(root_res.canonical_uri) {
    seen_res_ids[root_res.res_id] = true
    index_resource_own_schema(root_res)
  }
  let canonical_uris : Array[String] = []
  registry.resources.each(fn(u, res) {
    if res.canonical_uri == u && !registry.collided_uris.contains(u) {
      canonical_uris.push(u)
    }
  })
  canonical_uris.sort()
  for u in canonical_uris {
    match registry.resources.get(u) {
      Some(res) if !seen_res_ids.contains(res.res_id) => {
        seen_res_ids[res.res_id] = true
        index_resource_own_schema(res)
      }
      _ => ()
    }
  }
  cache
}

///|
/// Construct a Draft 2020-12 validator from a JSON Schema string and optional
/// remote schema map (`uri -> raw JSON string`).
///
/// Setting `format_assertion=true` enforces all Draft 2020-12 `format` keywords
/// as assertions regardless of the schema's `$vocabulary`.
pub fn Draft202012Validator::new(
  schema_str : String,
  format_assertion~ : Bool = false,
  remotes~ : Map[String, String] = Map([]),
) -> Result[Draft202012Validator, Draft202012Error] {
  let root_schema = match parse_json_exact(schema_str) {
    Ok(doc) => doc
    Err(msg) => return Err(Draft202012Error::InvalidJson(msg))
  }
  if !is_valid_schema_node(root_schema) {
    return Err(
      Draft202012Error::InvalidSchema(
        "root schema must be a JSON object or boolean",
      ),
    )
  }
  let parsed_remotes : Map[String, Json] = Map([])
  for uri, rem_str in remotes {
    match parse_json_exact(rem_str) {
      Ok(doc) => parsed_remotes[uri] = doc
      Err(msg) =>
        return Err(
          Draft202012Error::InvalidJson("remote schema '\{uri}': \{msg}"),
        )
    }
  }
  let registry = match SchemaRegistry::new(root_schema, parsed_remotes) {
    Ok(r) => r
    Err(msg) => return Err(Draft202012Error::EvaluationLimit(msg))
  }
  // Validate root `$schema` vocabulary early so unsupported required vocabularies fail at init.
  let root_res = registry.root_res
  match
    resolve_resource_vocab(
      registry,
      root_res.schema,
      format_assertion,
      default_vocab_config(format_assertion),
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let enum_cache = preindex_enum_cache(registry, root_res)
  Ok({
    root_schema,
    registry,
    format_assertion,
    eval_steps: { val: 0, },
    step_limit: { val: draft2020_max_eval_steps, },
    in_schema_pos: { val: true, },
    use_enum_cache: { val: true, },
    regex_cache: Map([]),
    enum_cache,
  })
}

///|
/// Return the parsed root schema JSON (package-internal helper).
fn Draft202012Validator::root_schema(self : Draft202012Validator) -> Json {
  self.root_schema
}

///|
/// Return the compiled `SchemaRegistry` (package-internal helper).
fn Draft202012Validator::registry(
  self : Draft202012Validator,
) -> SchemaRegistry {
  self.registry
}

///|
/// Return whether global `format_assertion` is enabled (package-internal helper).
fn Draft202012Validator::format_assertion_enabled(
  self : Draft202012Validator,
) -> Bool {
  self.format_assertion
}

///|
/// Validate a JSON instance string against this schema.
pub fn Draft202012Validator::validate(
  self : Draft202012Validator,
  instance_str : String,
) -> Result[Draft202012Result, Draft202012Error] {
  let val = match parse_json_exact(instance_str) {
    Ok(doc) => doc
    Err(msg) => return Err(Draft202012Error::InvalidJson(msg))
  }
  self.validate_json(val)
}

///|
/// Validate an already-parsed `Json` value against this schema.
pub fn Draft202012Validator::validate_json(
  self : Draft202012Validator,
  val : Json,
) -> Result[Draft202012Result, Draft202012Error] {
  self.validate_subschema_in_resource(
    self.root_schema(),
    val,
    self.registry().root_res,
    schema_ptr="",
    is_resource_root=true,
    in_schema_pos=true,
    use_enum_cache=!self.registry().collided_uris.contains(
      self.registry().root_uri,
    ),
    step_limit=draft2020_max_eval_steps,
  )
}

///|
/// Return `true` iff `instance_str` is valid JSON conforming to this schema.
pub fn Draft202012Validator::is_valid(
  self : Draft202012Validator,
  instance_str : String,
) -> Bool {
  match self.validate(instance_str) {
    Ok(res) => res.valid
    Err(_) => false
  }
}

///|
/// Validate a parsed `Json` value against a subschema inside an explicit active
/// `SchemaResource`, preserving independent `in_schema_pos` (resource-switching)
/// and `use_enum_cache` (cache-lookup) semantics with O(1) `is_resource_root`
/// tracking (avoiding uncharged `json_deep_equal` comparisons).
fn Draft202012Validator::validate_subschema_in_resource(
  self : Draft202012Validator,
  subschema : Json,
  val : Json,
  res : SchemaResource,
  schema_ptr~ : String = "",
  is_resource_root~ : Bool = false,
  in_schema_pos~ : Bool = false,
  use_enum_cache~ : Bool = false,
  step_limit~ : Int32 = draft2020_max_eval_steps,
) -> Result[Draft202012Result, Draft202012Error] {
  let reg = self.registry()
  let fmt_assert = self.format_assertion_enabled()
  let vocab = match
    resolve_schema_resource_vocab(
      reg,
      res,
      fmt_assert,
      default_vocab_config(fmt_assert),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dynamic_scope : Array[SchemaResource] = [res]
  let eff_limit = if step_limit < 1 {
    1
  } else if step_limit > draft2020_max_eval_steps {
    draft2020_max_eval_steps
  } else {
    step_limit
  }
  self.eval_steps.val = 0
  self.step_limit.val = eff_limit
  self.in_schema_pos.val = in_schema_pos
  self.use_enum_cache.val = use_enum_cache &&
    in_schema_pos &&
    !reg.collided_uris.contains(res.canonical_uri)
  match
    self.eval_schema(
      subschema, val, "", schema_ptr, res, vocab, dynamic_scope, is_resource_root,
      0,
    ) {
    Ok(ev) => Ok({ valid: ev.valid, errors: ev.errors, })
    Err(e) => Err(e)
  }
}

///|
/// One-shot convenience function to validate `instance_str` against `schema_str`
/// under JSON Schema Draft 2020-12.
pub fn validate_draft2020_12(
  schema_str : String,
  instance_str : String,
  format_assertion~ : Bool = false,
) -> Result[Draft202012Result, Draft202012Error] {
  match Draft202012Validator::new(schema_str, format_assertion~) {
    Ok(v) => v.validate(instance_str)
    Err(e) => Err(e)
  }
}

///|
/// Core recursive Draft 2020-12 schema evaluator returning validity, errors,
/// and current-instance-node annotations.
fn Draft202012Validator::eval_schema(
  self : Draft202012Validator,
  schema : Json,
  val : Json,
  instance_path : String,
  schema_ptr : String,
  current_res : SchemaResource,
  current_vocab : VocabConfig,
  dynamic_scope : Array[SchemaResource],
  entered_as_resource_root : Bool,
  depth : Int32,
) -> Result[EvalResult, Draft202012Error] {
  if depth > draft2020_max_eval_depth {
    return Err(
      Draft202012Error::EvaluationLimit(
        "maximum schema evaluation depth (\{draft2020_max_eval_depth}) exceeded",
      ),
    )
  }
  self.eval_steps.val += 1
  if self.eval_steps.val > self.step_limit.val {
    self.eval_steps.val = self.step_limit.val
    return Err(
      Draft202012Error::EvaluationLimit(
        "maximum schema evaluation step budget (\{self.step_limit.val}) exceeded",
      ),
    )
  }
  match schema {
    True => return Ok(eval_ok_empty())
    False =>
      return Ok(
        eval_fail_one(
          instance_path, schema_ptr, "false", "boolean schema 'false' rejects all instances",
        ),
      )
    Object(obj) => {
      // Handle embedded `$id` resource transition when entering a genuine
      // Draft 2020-12 schema-position embedded resource (`in_schema_pos == true`).
      // Resource scope switching is strictly decoupled from `enum_cache` eligibility
      // so remote preloading or duplicate `$id` never loses base URI, `$schema` dialect,
      // or `$dynamicAnchor` scope.
      let mut active_res = current_res
      let mut active_ptr = schema_ptr
      let mut active_vocab = current_vocab
      let mut pushed_scope = false
      let prev_use_cache = self.use_enum_cache.val

      if !entered_as_resource_root && self.in_schema_pos.val {
        match obj.get("$id") {
          Some(String(id_str)) if is_valid_id_value(id_str) =>
            match current_res.lookup_embedded(schema_ptr) {
              Some(embedded_res) => {
                active_res = embedded_res
                active_ptr = ""
                self.use_enum_cache.val = !self.registry.collided_uris.contains(
                  embedded_res.canonical_uri,
                )
                dynamic_scope.push(embedded_res)
                pushed_scope = true
                match
                  resolve_schema_resource_vocab(
                    self.registry,
                    embedded_res,
                    self.format_assertion,
                    default_vocab_config(self.format_assertion),
                  ) {
                  Ok(v) => active_vocab = v
                  Err(e) => {
                    self.use_enum_cache.val = prev_use_cache
                    let _ = dynamic_scope.pop()
                    return Err(e)
                  }
                }
              }
              None => self.use_enum_cache.val = false
            }
          _ => ()
        }
      }

      let res = self.eval_schema_object(
        obj, val, instance_path, active_ptr, active_res, active_vocab, dynamic_scope,
        depth,
      )
      self.use_enum_cache.val = prev_use_cache
      if pushed_scope {
        let _ = dynamic_scope.pop()
      }
      res
    }
    _ =>
      Err(
        Draft202012Error::InvalidSchema(
          "subschema at '\{schema_ptr}' must be an object or boolean",
        ),
      )
  }
}

///|
/// Evaluate a JSON Schema object node against `val`, managing annotation scoping
/// and keyword evaluation order (Core -> Applicators -> Validation -> Unevaluated).
fn Draft202012Validator::eval_schema_object(
  self : Draft202012Validator,
  obj : Map[String, Json],
  val : Json,
  instance_path : String,
  schema_ptr : String,
  active_res : SchemaResource,
  vocab : VocabConfig,
  dynamic_scope : Array[SchemaResource],
  depth : Int32,
) -> Result[EvalResult, Draft202012Error] {
  let mut all_valid = true
  let errors : Array[ValidationDetail] = []
  let local_props : Map[String, Bool] = Map([])
  let local_items_all : Ref[Bool] = { val: false, }
  let local_items_indices : Map[Int32, Bool] = Map([])

  // ---------------------------------------------------------------------------
  // 1. Core reference keywords: `$ref` and `$dynamicRef`
  // ---------------------------------------------------------------------------
  match obj.get("$ref") {
    Some(String(ref_str)) => {
      match self.registry.dialect_collided_ref_uri(active_res, ref_str) {
        Some(ambig_uri) =>
          return Err(
            Draft202012Error::InvalidSchema(
              "ambiguous schema resource URI '\{ambig_uri}' registered under conflicting $schema dialects",
            ),
          )
        None => ()
      }
      match self.registry.resolve_ref_from_checked(active_res, ref_str) {
        None =>
          return Err(
            Draft202012Error::UnresolvedRef(
              "cannot resolve $ref '\{ref_str}' from base '\{active_res.canonical_uri}'",
            ),
          )
        Some((target_res, target_schema, target_ptr, _, in_schema_pos)) => {
          let target_vocab = match
            resolve_schema_resource_vocab(
              self.registry,
              target_res,
              self.format_assertion,
              default_vocab_config(self.format_assertion),
            ) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          let prev_in_schema = self.in_schema_pos.val
          let prev_cache = self.use_enum_cache.val
          self.in_schema_pos.val = in_schema_pos
          self.use_enum_cache.val = in_schema_pos &&
            !self.registry.collided_uris.contains(target_res.canonical_uri)
          dynamic_scope.push(target_res)
          let ref_ev = self.eval_schema(
            target_schema,
            val,
            instance_path,
            target_ptr,
            target_res,
            target_vocab,
            dynamic_scope,
            target_ptr.length() == 0,
            depth + 1,
          )
          let _ = dynamic_scope.pop()
          self.in_schema_pos.val = prev_in_schema
          self.use_enum_cache.val = prev_cache
          match ref_ev {
            Err(e) => return Err(e)
            Ok(ev) =>
              if ev.valid {
                merge_eval_annotations(
                  local_props, local_items_all, local_items_indices, ev,
                )
              } else {
                all_valid = false
                push_all_errors(errors, ev.errors)
              }
          }
        }
      }
    }
    _ => ()
  }

  match obj.get("$dynamicRef") {
    Some(String(ref_str)) => {
      match self.registry.dialect_collided_ref_uri(active_res, ref_str) {
        Some(ambig_uri) =>
          return Err(
            Draft202012Error::InvalidSchema(
              "ambiguous schema resource URI '\{ambig_uri}' registered under conflicting $schema dialects",
            ),
          )
        None => ()
      }
      match self.registry.resolve_ref_from_checked(active_res, ref_str) {
        None =>
          return Err(
            Draft202012Error::UnresolvedRef(
              "cannot resolve $dynamicRef '\{ref_str}' from base '\{active_res.canonical_uri}'",
            ),
          )
        Some((init_res, init_schema, init_ptr, is_dyn_anchor, init_in_schema)) => {
          let mut target_res = init_res
          let mut target_schema = init_schema
          let mut target_ptr = init_ptr
          let mut target_in_schema = init_in_schema

          // Draft 2020-12 §8.2.3.2 bookend requirement:
          // Only perform outermost-first dynamic scope override when the initial
          // static resolution landed on a plain-name `$dynamicAnchor`.
          if is_dyn_anchor {
            let full = resolve_uri_ref(active_res.canonical_uri, ref_str)
            match split_uri_fragment(full) {
              (_, Some(frag)) if frag.length() > 0 =>
                match percent_decode_utf8(frag) {
                  Ok(decoded_frag) =>
                    for scope_res in dynamic_scope {
                      match scope_res.dynamic_anchors.get(decoded_frag) {
                        Some((dyn_schema, dyn_ptr_node)) => {
                          target_res = scope_res
                          target_schema = dyn_schema
                          target_ptr = dyn_ptr_node.to_pointer_string()
                          target_in_schema = true
                          break
                        }
                        None => ()
                      }
                    }
                  Err(_) => ()
                }
              _ => ()
            }
          }

          let target_vocab = match
            resolve_schema_resource_vocab(
              self.registry,
              target_res,
              self.format_assertion,
              default_vocab_config(self.format_assertion),
            ) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          let prev_in_schema = self.in_schema_pos.val
          let prev_cache = self.use_enum_cache.val
          self.in_schema_pos.val = target_in_schema
          self.use_enum_cache.val = target_in_schema &&
            !self.registry.collided_uris.contains(target_res.canonical_uri)
          dynamic_scope.push(target_res)
          let dyn_ev = self.eval_schema(
            target_schema,
            val,
            instance_path,
            target_ptr,
            target_res,
            target_vocab,
            dynamic_scope,
            target_ptr.length() == 0,
            depth + 1,
          )
          let _ = dynamic_scope.pop()
          self.in_schema_pos.val = prev_in_schema
          self.use_enum_cache.val = prev_cache
          match dyn_ev {
            Err(e) => return Err(e)
            Ok(ev) =>
              if ev.valid {
                merge_eval_annotations(
                  local_props, local_items_all, local_items_indices, ev,
                )
              } else {
                all_valid = false
                push_all_errors(errors, ev.errors)
              }
          }
        }
      }
    }
    _ => ()
  }

  // ---------------------------------------------------------------------------
  // 2. Applicator vocabulary keywords
  // ---------------------------------------------------------------------------
  if vocab.applicator {
    // `allOf`
    match obj.get("allOf") {
      Some(Array(branches)) => {
        let base_ptr = schema_loc(schema_ptr, "allOf")
        let mut all_ok = true
        let branch_results : Array[EvalResult] = []
        for i = 0; i < branches.length(); i = i + 1 {
          match
            self.eval_schema(
              branches[i],
              val,
              instance_path,
              append_pointer_segment(base_ptr, i.to_string()),
              active_res,
              vocab,
              dynamic_scope,
              false,
              depth + 1,
            ) {
            Err(e) => return Err(e)
            Ok(ev) =>
              if ev.valid {
                branch_results.push(ev)
              } else {
                all_ok = false
                all_valid = false
                push_all_errors(errors, ev.errors)
              }
          }
        }
        if all_ok {
          for ev in branch_results {
            merge_eval_annotations(
              local_props, local_items_all, local_items_indices, ev,
            )
          }
        }
      }
      _ => ()
    }

    // `anyOf` (must evaluate ALL branches to collect all passing annotations)
    match obj.get("anyOf") {
      Some(Array(branches)) => {
        let base_ptr = schema_loc(schema_ptr, "anyOf")
        let passing : Array[EvalResult] = []
        for i = 0; i < branches.length(); i = i + 1 {
          match
            self.eval_schema(
              branches[i],
              val,
              instance_path,
              append_pointer_segment(base_ptr, i.to_string()),
              active_res,
              vocab,
              dynamic_scope,
              false,
              depth + 1,
            ) {
            Err(e) => return Err(e)
            Ok(ev) => if ev.valid { passing.push(ev) }
          }
        }
        if passing.length() > 0 {
          for ev in passing {
            merge_eval_annotations(
              local_props, local_items_all, local_items_indices, ev,
            )
          }
        } else {
          all_valid = false
          errors.push({
            instance_path,
            schema_path: base_ptr,
            keyword: "anyOf",
            message: "instance did not match any schema in anyOf",
          })
        }
      }
      _ => ()
    }

    // `oneOf`
    match obj.get("oneOf") {
      Some(Array(branches)) => {
        let base_ptr = schema_loc(schema_ptr, "oneOf")
        let passing : Array[EvalResult] = []
        for i = 0; i < branches.length(); i = i + 1 {
          match
            self.eval_schema(
              branches[i],
              val,
              instance_path,
              append_pointer_segment(base_ptr, i.to_string()),
              active_res,
              vocab,
              dynamic_scope,
              false,
              depth + 1,
            ) {
            Err(e) => return Err(e)
            Ok(ev) => if ev.valid { passing.push(ev) }
          }
        }
        if passing.length() == 1 {
          merge_eval_annotations(
            local_props,
            local_items_all,
            local_items_indices,
            passing[0],
          )
        } else {
          all_valid = false
          let msg = if passing.length() == 0 {
            "instance matched 0 schemas in oneOf (expected 1)"
          } else {
            "instance matched \{passing.length()} schemas in oneOf (expected 1)"
          }
          errors.push({
            instance_path,
            schema_path: base_ptr,
            keyword: "oneOf",
            message: msg,
          })
        }
      }
      _ => ()
    }

    // `not` (NEVER propagates inner annotations)
    match obj.get("not") {
      Some(not_schema) => {
        let not_ptr = schema_loc(schema_ptr, "not")
        match
          self.eval_schema(
            not_schema,
            val,
            instance_path,
            not_ptr,
            active_res,
            vocab,
            dynamic_scope,
            false,
            depth + 1,
          ) {
          Err(e) => return Err(e)
          Ok(ev) =>
            if ev.valid {
              all_valid = false
              errors.push({
                instance_path,
                schema_path: not_ptr,
                keyword: "not",
                message: "instance must not match 'not' subschema",
              })
            }
        }
      }
      None => ()
    }

    // `if` / `then` / `else` (`then` and `else` are ignored when `if` is absent)
    match obj.get("if") {
      Some(if_schema) => {
        let if_ptr = schema_loc(schema_ptr, "if")
        match
          self.eval_schema(
            if_schema,
            val,
            instance_path,
            if_ptr,
            active_res,
            vocab,
            dynamic_scope,
            false,
            depth + 1,
          ) {
          Err(e) => return Err(e)
          Ok(if_ev) =>
            if if_ev.valid {
              merge_eval_annotations(
                local_props, local_items_all, local_items_indices, if_ev,
              )
              match obj.get("then") {
                Some(then_schema) => {
                  let then_ptr = schema_loc(schema_ptr, "then")
                  match
                    self.eval_schema(
                      then_schema,
                      val,
                      instance_path,
                      then_ptr,
                      active_res,
                      vocab,
                      dynamic_scope,
                      false,
                      depth + 1,
                    ) {
                    Err(e) => return Err(e)
                    Ok(then_ev) =>
                      if then_ev.valid {
                        merge_eval_annotations(
                          local_props, local_items_all, local_items_indices, then_ev,
                        )
                      } else {
                        all_valid = false
                        push_all_errors(errors, then_ev.errors)
                      }
                  }
                }
                None => ()
              }
            } else {
              // Discard `if` annotations and evaluate `else` if present.
              match obj.get("else") {
                Some(else_schema) => {
                  let else_ptr = schema_loc(schema_ptr, "else")
                  match
                    self.eval_schema(
                      else_schema,
                      val,
                      instance_path,
                      else_ptr,
                      active_res,
                      vocab,
                      dynamic_scope,
                      false,
                      depth + 1,
                    ) {
                    Err(e) => return Err(e)
                    Ok(else_ev) =>
                      if else_ev.valid {
                        merge_eval_annotations(
                          local_props, local_items_all, local_items_indices, else_ev,
                        )
                      } else {
                        all_valid = false
                        push_all_errors(errors, else_ev.errors)
                      }
                  }
                }
                None => ()
              }
            }
        }
      }
      None => ()
    }

    // Object applicators: `dependentSchemas`, `properties`, `patternProperties`,
    // `additionalProperties`, `propertyNames`
    match val {
      Object(inst_map) => {
        // `dependentSchemas`
        match obj.get("dependentSchemas") {
          Some(Object(dep_map)) => {
            let base_ptr = schema_loc(schema_ptr, "dependentSchemas")
            for dep_key, dep_schema in dep_map {
              if inst_map.contains(dep_key) {
                match
                  self.eval_schema(
                    dep_schema,
                    val,
                    instance_path,
                    append_pointer_segment(base_ptr, dep_key),
                    active_res,
                    vocab,
                    dynamic_scope,
                    false,
                    depth + 1,
                  ) {
                  Err(e) => return Err(e)
                  Ok(ev) =>
                    if ev.valid {
                      merge_eval_annotations(
                        local_props, local_items_all, local_items_indices, ev,
                      )
                    } else {
                      all_valid = false
                      push_all_errors(errors, ev.errors)
                    }
                }
              }
            }
          }
          _ => ()
        }

        // Track properties matched by `properties` and `patternProperties` in THIS
        // schema object so `additionalProperties` skips them.
        let same_schema_matched_props : Map[String, Bool] = Map([])

        // `properties`
        match obj.get("properties") {
          Some(Object(prop_map)) => {
            let base_ptr = schema_loc(schema_ptr, "properties")
            let mut props_ok = true
            let prop_annots : Array[String] = []
            for prop_key, prop_schema in prop_map {
              match inst_map.get(prop_key) {
                Some(prop_val) => {
                  same_schema_matched_props[prop_key] = true
                  match
                    self.eval_schema(
                      prop_schema,
                      prop_val,
                      append_pointer_segment(instance_path, prop_key),
                      append_pointer_segment(base_ptr, prop_key),
                      active_res,
                      vocab,
                      dynamic_scope,
                      false,
                      depth + 1,
                    ) {
                    Err(e) => return Err(e)
                    Ok(ev) =>
                      if ev.valid {
                        prop_annots.push(prop_key)
                      } else {
                        props_ok = false
                        all_valid = false
                        push_all_errors(errors, ev.errors)
                      }
                  }
                }
                None => ()
              }
            }
            if props_ok {
              for k in prop_annots {
                local_props[k] = true
              }
            }
          }
          _ => ()
        }

        // `patternProperties` (convert each `inst_key` to `Array[Char]` ONCE across all patterns)
        match obj.get("patternProperties") {
          Some(Object(pat_map)) if !pat_map.is_empty() => {
            let base_ptr = schema_loc(schema_ptr, "patternProperties")
            let mut pats_ok = true
            let pat_annots : Array[String] = []
            for inst_key, inst_val in inst_map {
              let key_chars = match self.prepare_regex_chars(inst_key) {
                Ok(c) => c
                Err(msg) => return Err(Draft202012Error::EvaluationLimit(msg))
              }
              let inst_child_ptr = append_pointer_segment(
                instance_path, inst_key,
              )
              for pat_str, pat_schema in pat_map {
                let matched = match self.eval_regex_chars(pat_str, key_chars) {
                  EcmaMatched => true
                  EcmaNoMatch => false
                  EcmaSyntaxError(msg) =>
                    return Err(Draft202012Error::InvalidRegex(msg))
                  EcmaBudgetExceeded(msg) =>
                    return Err(Draft202012Error::EvaluationLimit(msg))
                }
                if matched {
                  same_schema_matched_props[inst_key] = true
                  let pat_ptr = append_pointer_segment(base_ptr, pat_str)
                  match
                    self.eval_schema(
                      pat_schema,
                      inst_val,
                      inst_child_ptr,
                      pat_ptr,
                      active_res,
                      vocab,
                      dynamic_scope,
                      false,
                      depth + 1,
                    ) {
                    Err(e) => return Err(e)
                    Ok(ev) =>
                      if ev.valid {
                        pat_annots.push(inst_key)
                      } else {
                        pats_ok = false
                        all_valid = false
                        push_all_errors(errors, ev.errors)
                      }
                  }
                }
              }
            }
            if pats_ok {
              for k in pat_annots {
                local_props[k] = true
              }
            }
          }
          _ => ()
        }

        // `additionalProperties`
        match obj.get("additionalProperties") {
          Some(add_schema) => {
            let add_ptr = schema_loc(schema_ptr, "additionalProperties")
            let mut add_ok = true
            let add_annots : Array[String] = []
            for inst_key, inst_val in inst_map {
              if !same_schema_matched_props.contains(inst_key) {
                match
                  self.eval_schema(
                    add_schema,
                    inst_val,
                    append_pointer_segment(instance_path, inst_key),
                    add_ptr,
                    active_res,
                    vocab,
                    dynamic_scope,
                    false,
                    depth + 1,
                  ) {
                  Err(e) => return Err(e)
                  Ok(ev) =>
                    if ev.valid {
                      add_annots.push(inst_key)
                    } else {
                      add_ok = false
                      all_valid = false
                      push_all_errors(errors, ev.errors)
                    }
                }
              }
            }
            if add_ok {
              for k in add_annots {
                local_props[k] = true
              }
            }
          }
          None => ()
        }

        // `propertyNames` (does NOT mark properties as evaluated)
        match obj.get("propertyNames") {
          Some(pn_schema) => {
            let pn_ptr = schema_loc(schema_ptr, "propertyNames")
            for inst_key, _ in inst_map {
              match
                self.eval_schema(
                  pn_schema,
                  Json::string(inst_key),
                  append_pointer_segment(instance_path, inst_key),
                  pn_ptr,
                  active_res,
                  vocab,
                  dynamic_scope,
                  false,
                  depth + 1,
                ) {
                Err(e) => return Err(e)
                Ok(ev) =>
                  if !ev.valid {
                    all_valid = false
                    push_all_errors(errors, ev.errors)
                  }
              }
            }
          }
          None => ()
        }
      }
      _ => ()
    }

    // Array applicators: `prefixItems`, `items`, `contains` (+ `minContains`/`maxContains`)
    match val {
      Array(arr) => {
        let mut prefix_len = 0

        // `prefixItems`
        match obj.get("prefixItems") {
          Some(Array(prefix_schemas)) => {
            prefix_len = prefix_schemas.length()
            let base_ptr = schema_loc(schema_ptr, "prefixItems")
            let limit = if prefix_len < arr.length() {
              prefix_len
            } else {
              arr.length()
            }
            let mut prefix_ok = true
            for i = 0; i < limit; i = i + 1 {
              match
                self.eval_schema(
                  prefix_schemas[i],
                  arr[i],
                  append_pointer_segment(instance_path, i.to_string()),
                  append_pointer_segment(base_ptr, i.to_string()),
                  active_res,
                  vocab,
                  dynamic_scope,
                  false,
                  depth + 1,
                ) {
                Err(e) => return Err(e)
                Ok(ev) =>
                  if !ev.valid {
                    prefix_ok = false
                    all_valid = false
                    push_all_errors(errors, ev.errors)
                  }
              }
            }
            if prefix_ok {
              for i = 0; i < limit; i = i + 1 {
                local_items_indices[i] = true
              }
            }
          }
          _ => ()
        }

        // `items`
        match obj.get("items") {
          Some(items_schema) => {
            let items_ptr = schema_loc(schema_ptr, "items")
            let mut items_ok = true
            let mut applied_any = false
            for i = prefix_len; i < arr.length(); i = i + 1 {
              applied_any = true
              match
                self.eval_schema(
                  items_schema,
                  arr[i],
                  append_pointer_segment(instance_path, i.to_string()),
                  items_ptr,
                  active_res,
                  vocab,
                  dynamic_scope,
                  false,
                  depth + 1,
                ) {
                Err(e) => return Err(e)
                Ok(ev) =>
                  if !ev.valid {
                    items_ok = false
                    all_valid = false
                    push_all_errors(errors, ev.errors)
                  }
              }
            }
            if items_ok && applied_any {
              local_items_all.val = true
            }
          }
          None => ()
        }

        // `contains` (produces array-index annotations in Draft 2020-12)
        match obj.get("contains") {
          Some(contains_schema) => {
            let contains_ptr = schema_loc(schema_ptr, "contains")
            let matched_indices : Array[Int32] = []
            for i = 0; i < arr.length(); i = i + 1 {
              match
                self.eval_schema(
                  contains_schema,
                  arr[i],
                  append_pointer_segment(instance_path, i.to_string()),
                  contains_ptr,
                  active_res,
                  vocab,
                  dynamic_scope,
                  false,
                  depth + 1,
                ) {
                Err(e) => return Err(e)
                Ok(ev) => if ev.valid { matched_indices.push(i) }
              }
            }
            let match_count = matched_indices.length()
            let mut contains_ok = true

            // Check `minContains` (if validation vocab enabled and present) or default >= 1.
            let has_min_contains = if vocab.validation {
              match obj.get("minContains") {
                Some(min_c_json) =>
                  match compare_count_with_json_num(match_count, min_c_json) {
                    Some(cmp) => {
                      if cmp < 0 {
                        contains_ok = false
                        all_valid = false
                        errors.push({
                          instance_path,
                          schema_path: schema_loc(schema_ptr, "minContains"),
                          keyword: "minContains",
                          message: "array matched contains \{match_count} times, fewer than minContains",
                        })
                      }
                      true
                    }
                    None => false
                  }
                None => false
              }
            } else {
              false
            }

            if !has_min_contains && match_count == 0 {
              contains_ok = false
              all_valid = false
              errors.push({
                instance_path,
                schema_path: contains_ptr,
                keyword: "contains",
                message: "array did not contain any element matching 'contains' schema",
              })
            }

            // Check `maxContains` (only when validation vocab is enabled).
            if vocab.validation {
              match obj.get("maxContains") {
                Some(max_c_json) =>
                  match compare_count_with_json_num(match_count, max_c_json) {
                    Some(cmp) =>
                      if cmp > 0 {
                        contains_ok = false
                        all_valid = false
                        errors.push({
                          instance_path,
                          schema_path: schema_loc(schema_ptr, "maxContains"),
                          keyword: "maxContains",
                          message: "array matched contains \{match_count} times, exceeding maxContains",
                        })
                      }
                    None => ()
                  }
                None => ()
              }
            }

            if contains_ok {
              for idx in matched_indices {
                local_items_indices[idx] = true
              }
            }
          }
          None => ()
        }
      }
      _ => ()
    }
  }

  // ---------------------------------------------------------------------------
  // 3. Validation vocabulary keywords
  // ---------------------------------------------------------------------------
  if vocab.validation {
    // `type`
    match obj.get("type") {
      Some(String(t)) =>
        if !matches_json_type(val, t) {
          all_valid = false
          errors.push({
            instance_path,
            schema_path: schema_loc(schema_ptr, "type"),
            keyword: "type",
            message: "instance does not match type '\{t}'",
          })
        }
      Some(Array(types)) => {
        let mut matched_any = false
        for item in types {
          match item {
            String(t) =>
              if matches_json_type(val, t) {
                matched_any = true
                break
              }
            _ => ()
          }
        }
        if !matched_any {
          all_valid = false
          errors.push({
            instance_path,
            schema_path: schema_loc(schema_ptr, "type"),
            keyword: "type",
            message: "instance does not match any allowed type",
          })
        }
      }
      _ => ()
    }

    // `const`
    match obj.get("const") {
      Some(expected) =>
        match
          json_deep_equal_budgeted(
            val,
            expected,
            self.eval_steps,
            self.step_limit.val,
          ) {
          Ok(true) => ()
          Ok(false) => {
            all_valid = false
            errors.push({
              instance_path,
              schema_path: schema_loc(schema_ptr, "const"),
              keyword: "const",
              message: "instance does not equal const value",
            })
          }
          Err(_) => {
            self.eval_steps.val = self.step_limit.val
            return Err(
              EvaluationLimit(
                "maximum Draft 2020-12 evaluation step budget (\{self.step_limit.val}) exceeded",
              ),
            )
          }
        }
      None => ()
    }

    // `enum`
    match obj.get("enum") {
      Some(Array(allowed)) => {
        let mut found = false
        let cached_set_opt : Map[String, Bool]? = if self.use_enum_cache.val &&
          allowed.length() >= 16 &&
          !self.registry.collided_uris.contains(active_res.canonical_uri) {
          self.enum_cache.get("\{active_res.canonical_uri}\u0000\{schema_ptr}")
        } else {
          None
        }
        match cached_set_opt {
          Some(enum_set) =>
            match
              json_canonical_key_budgeted(
                val,
                self.eval_steps,
                self.step_limit.val,
              ) {
              Ok(vk) => found = enum_set.contains(vk)
              Err(_) => {
                self.eval_steps.val = self.step_limit.val
                return Err(
                  EvaluationLimit(
                    "maximum Draft 2020-12 evaluation step budget (\{self.step_limit.val}) exceeded",
                  ),
                )
              }
            }
          None =>
            for candidate in allowed {
              match
                json_deep_equal_budgeted(
                  val,
                  candidate,
                  self.eval_steps,
                  self.step_limit.val,
                ) {
                Ok(true) => {
                  found = true
                  break
                }
                Ok(false) => ()
                Err(_) => {
                  self.eval_steps.val = self.step_limit.val
                  return Err(
                    EvaluationLimit(
                      "maximum Draft 2020-12 evaluation step budget (\{self.step_limit.val}) exceeded",
                    ),
                  )
                }
              }
            }
        }
        if !found {
          all_valid = false
          errors.push({
            instance_path,
            schema_path: schema_loc(schema_ptr, "enum"),
            keyword: "enum",
            message: "instance is not one of the allowed enum values",
          })
        }
      }
      _ => ()
    }

    // Numeric validation keywords
    match val {
      Number(n, repr=r) =>
        match dec_from_json_number(n, r) {
          Some(val_dec) => {
            match obj.get("multipleOf") {
              Some(Number(m, repr=mr)) =>
                match dec_from_json_number(m, mr) {
                  Some(div_dec) =>
                    if !val_dec.is_multiple_of(div_dec) {
                      all_valid = false
                      errors.push({
                        instance_path,
                        schema_path: schema_loc(schema_ptr, "multipleOf"),
                        keyword: "multipleOf",
                        message: "number is not a multiple of divisor",
                      })
                    }
                  None => ()
                }
              _ => ()
            }

            match obj.get("maximum") {
              Some(Number(m, repr=mr)) =>
                match dec_from_json_number(m, mr) {
                  Some(max_dec) =>
                    if val_dec.compare(max_dec) > 0 {
                      all_valid = false
                      errors.push({
                        instance_path,
                        schema_path: schema_loc(schema_ptr, "maximum"),
                        keyword: "maximum",
                        message: "number exceeds maximum",
                      })
                    }
                  None => ()
                }
              _ => ()
            }

            match obj.get("exclusiveMaximum") {
              Some(Number(m, repr=mr)) =>
                match dec_from_json_number(m, mr) {
                  Some(emax_dec) =>
                    if val_dec.compare(emax_dec) >= 0 {
                      all_valid = false
                      errors.push({
                        instance_path,
                        schema_path: schema_loc(schema_ptr, "exclusiveMaximum"),
                        keyword: "exclusiveMaximum",
                        message: "number is not strictly less than exclusiveMaximum",
                      })
                    }
                  None => ()
                }
              _ => ()
            }

            match obj.get("minimum") {
              Some(Number(m, repr=mr)) =>
                match dec_from_json_number(m, mr) {
                  Some(min_dec) =>
                    if val_dec.compare(min_dec) < 0 {
                      all_valid = false
                      errors.push({
                        instance_path,
                        schema_path: schema_loc(schema_ptr, "minimum"),
                        keyword: "minimum",
                        message: "number is less than minimum",
                      })
                    }
                  None => ()
                }
              _ => ()
            }

            match obj.get("exclusiveMinimum") {
              Some(Number(m, repr=mr)) =>
                match dec_from_json_number(m, mr) {
                  Some(emin_dec) =>
                    if val_dec.compare(emin_dec) <= 0 {
                      all_valid = false
                      errors.push({
                        instance_path,
                        schema_path: schema_loc(schema_ptr, "exclusiveMinimum"),
                        keyword: "exclusiveMinimum",
                        message: "number is not strictly greater than exclusiveMinimum",
                      })
                    }
                  None => ()
                }
              _ => ()
            }
          }
          None => ()
        }
      _ => ()
    }

    // String validation keywords
    match val {
      String(s) => {
        let mut cp_len_opt : Int32? = None
        match obj.get("maxLength") {
          Some(max_len_json) => {
            let cp_len = unicode_codepoint_len(s)
            cp_len_opt = Some(cp_len)
            match compare_count_with_json_num(cp_len, max_len_json) {
              Some(cmp) if cmp > 0 => {
                all_valid = false
                errors.push({
                  instance_path,
                  schema_path: schema_loc(schema_ptr, "maxLength"),
                  keyword: "maxLength",
                  message: "string length \{cp_len} exceeds maxLength",
                })
              }
              _ => ()
            }
          }
          None => ()
        }

        match obj.get("minLength") {
          Some(min_len_json) => {
            let cp_len = match cp_len_opt {
              Some(n) => n
              None => unicode_codepoint_len(s)
            }
            match compare_count_with_json_num(cp_len, min_len_json) {
              Some(cmp) if cmp < 0 => {
                all_valid = false
                errors.push({
                  instance_path,
                  schema_path: schema_loc(schema_ptr, "minLength"),
                  keyword: "minLength",
                  message: "string length \{cp_len} is less than minLength",
                })
              }
              _ => ()
            }
          }
          None => ()
        }

        match obj.get("pattern") {
          Some(String(pat)) =>
            match self.eval_regex(pat, s) {
              EcmaMatched => ()
              EcmaNoMatch => {
                all_valid = false
                errors.push({
                  instance_path,
                  schema_path: schema_loc(schema_ptr, "pattern"),
                  keyword: "pattern",
                  message: "string does not match pattern '\{pat}'",
                })
              }
              EcmaSyntaxError(msg) =>
                return Err(Draft202012Error::InvalidRegex(msg))
              EcmaBudgetExceeded(msg) =>
                return Err(Draft202012Error::EvaluationLimit(msg))
            }
          _ => ()
        }
      }
      _ => ()
    }

    // Array validation keywords
    match val {
      Array(arr) => {
        let len = arr.length()
        match obj.get("maxItems") {
          Some(max_items_json) =>
            match compare_count_with_json_num(len, max_items_json) {
              Some(cmp) if cmp > 0 => {
                all_valid = false
                errors.push({
                  instance_path,
                  schema_path: schema_loc(schema_ptr, "maxItems"),
                  keyword: "maxItems",
                  message: "array length \{len} exceeds maxItems",
                })
              }
              _ => ()
            }
          None => ()
        }

        match obj.get("minItems") {
          Some(min_items_json) =>
            match compare_count_with_json_num(len, min_items_json) {
              Some(cmp) if cmp < 0 => {
                all_valid = false
                errors.push({
                  instance_path,
                  schema_path: schema_loc(schema_ptr, "minItems"),
                  keyword: "minItems",
                  message: "array length \{len} is less than minItems",
                })
              }
              _ => ()
            }
          None => ()
        }

        match obj.get("uniqueItems") {
          Some(True) => {
            let mut has_dup = false
            let seen_keys : Map[String, Bool] = Map([])
            for i = 0; i < len && !has_dup; i = i + 1 {
              match
                json_canonical_key_budgeted(
                  arr[i],
                  self.eval_steps,
                  self.step_limit.val,
                ) {
                Ok(key) =>
                  if seen_keys.contains(key) {
                    has_dup = true
                  } else {
                    seen_keys[key] = true
                  }
                Err(_) => {
                  self.eval_steps.val = self.step_limit.val
                  return Err(
                    EvaluationLimit(
                      "maximum Draft 2020-12 evaluation step budget (\{self.step_limit.val}) exceeded",
                    ),
                  )
                }
              }
            }
            if has_dup {
              all_valid = false
              errors.push({
                instance_path,
                schema_path: schema_loc(schema_ptr, "uniqueItems"),
                keyword: "uniqueItems",
                message: "array contains duplicate items",
              })
            }
          }
          _ => ()
        }
      }
      _ => ()
    }

    // Object validation keywords
    match val {
      Object(inst_map) => {
        let prop_count = inst_map.length()
        match obj.get("maxProperties") {
          Some(max_props_json) =>
            match compare_count_with_json_num(prop_count, max_props_json) {
              Some(cmp) if cmp > 0 => {
                all_valid = false
                errors.push({
                  instance_path,
                  schema_path: schema_loc(schema_ptr, "maxProperties"),
                  keyword: "maxProperties",
                  message: "object property count \{prop_count} exceeds maxProperties",
                })
              }
              _ => ()
            }
          None => ()
        }

        match obj.get("minProperties") {
          Some(min_props_json) =>
            match compare_count_with_json_num(prop_count, min_props_json) {
              Some(cmp) if cmp < 0 => {
                all_valid = false
                errors.push({
                  instance_path,
                  schema_path: schema_loc(schema_ptr, "minProperties"),
                  keyword: "minProperties",
                  message: "object property count \{prop_count} is less than minProperties",
                })
              }
              _ => ()
            }
          None => ()
        }

        match obj.get("required") {
          Some(Array(req_arr)) => {
            let req_ptr = schema_loc(schema_ptr, "required")
            for item in req_arr {
              match item {
                String(req_key) =>
                  if !inst_map.contains(req_key) {
                    all_valid = false
                    errors.push({
                      instance_path,
                      schema_path: req_ptr,
                      keyword: "required",
                      message: "missing required property '\{req_key}'",
                    })
                  }
                _ => ()
              }
            }
          }
          _ => ()
        }

        match obj.get("dependentRequired") {
          Some(Object(dep_req_map)) => {
            let base_ptr = schema_loc(schema_ptr, "dependentRequired")
            for trigger_key, req_val in dep_req_map {
              if inst_map.contains(trigger_key) {
                match req_val {
                  Array(req_arr) =>
                    for item in req_arr {
                      match item {
                        String(req_key) =>
                          if !inst_map.contains(req_key) {
                            all_valid = false
                            errors.push({
                              instance_path,
                              schema_path: append_pointer_segment(
                                base_ptr, trigger_key,
                              ),
                              keyword: "dependentRequired",
                              message: "property '\{trigger_key}' requires missing property '\{req_key}'",
                            })
                          }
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
      _ => ()
    }
  }

  // ---------------------------------------------------------------------------
  // 4. Format assertion keyword
  // ---------------------------------------------------------------------------
  if vocab.format_assertion {
    match obj.get("format") {
      Some(String(fmt_name)) => {
        // Draft 2020-12 Validation §7.2.3: when the Format-Assertion vocabulary
        // is in effect, an unrecognized format MUST fail schema processing (never
        // absorbed as a normal boolean mismatch by `not`/`anyOf`/`oneOf`).
        if vocab.format_assertion_vocab && !is_known_draft2020_format(fmt_name) {
          return Err(
            Draft202012Error::InvalidSchema(
              "unknown format '\{fmt_name}' is unsupported under format-assertion vocabulary",
            ),
          )
        }
        match val {
          String(s) =>
            if !validate_format_value(fmt_name, s) {
              all_valid = false
              errors.push({
                instance_path,
                schema_path: schema_loc(schema_ptr, "format"),
                keyword: "format",
                message: "string does not conform to format '\{fmt_name}'",
              })
            }
          _ => ()
        }
      }
      _ => ()
    }
  }

  // ---------------------------------------------------------------------------
  // 5. Unevaluated vocabulary keywords (evaluated LAST)
  // ---------------------------------------------------------------------------
  if vocab.unevaluated {
    match (val, obj.get("unevaluatedProperties")) {
      (Object(inst_map), Some(uneval_prop_schema)) => {
        let up_ptr = schema_loc(schema_ptr, "unevaluatedProperties")
        let mut up_ok = true
        let up_annots : Array[String] = []
        for inst_key, inst_val in inst_map {
          if !local_props.contains(inst_key) {
            match
              self.eval_schema(
                uneval_prop_schema,
                inst_val,
                append_pointer_segment(instance_path, inst_key),
                up_ptr,
                active_res,
                vocab,
                dynamic_scope,
                false,
                depth + 1,
              ) {
              Err(e) => return Err(e)
              Ok(ev) =>
                if ev.valid {
                  up_annots.push(inst_key)
                } else {
                  up_ok = false
                  all_valid = false
                  push_all_errors(errors, ev.errors)
                }
            }
          }
        }
        if up_ok {
          for k in up_annots {
            local_props[k] = true
          }
        }
      }
      _ => ()
    }

    match (val, obj.get("unevaluatedItems")) {
      (Array(arr), Some(uneval_item_schema)) =>
        if !local_items_all.val {
          let ui_ptr = schema_loc(schema_ptr, "unevaluatedItems")
          let mut ui_ok = true
          let mut applied_any = false
          for i = 0; i < arr.length(); i = i + 1 {
            if !local_items_indices.contains(i) {
              applied_any = true
              match
                self.eval_schema(
                  uneval_item_schema,
                  arr[i],
                  append_pointer_segment(instance_path, i.to_string()),
                  ui_ptr,
                  active_res,
                  vocab,
                  dynamic_scope,
                  false,
                  depth + 1,
                ) {
                Err(e) => return Err(e)
                Ok(ev) =>
                  if !ev.valid {
                    ui_ok = false
                    all_valid = false
                    push_all_errors(errors, ev.errors)
                  }
              }
            }
          }
          if ui_ok && applied_any {
            local_items_all.val = true
          }
        }
      _ => ()
    }
  }

  // Failing subschemas MUST discard all annotations.
  if all_valid {
    Ok({
      valid: true,
      errors: [],
      evaluated_props: local_props,
      evaluated_items_all: local_items_all.val,
      evaluated_items_indices: local_items_indices,
    })
  } else {
    Ok({
      valid: false,
      errors,
      evaluated_props: Map([]),
      evaluated_items_all: false,
      evaluated_items_indices: Map([]),
    })
  }
}
