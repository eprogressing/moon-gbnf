///|
/// Exact `oneOf` (JSON Schema Draft 2020-12 exclusive-or) analysis and compilation.
///
/// Never downgrades `oneOf` to an ordinary union (`anyOf`). A `oneOf` node compiles
/// to pure GBNF only when one of the following sound, exact strategies succeeds:
/// 1. Exact finite-value XOR (when all branches have finite value domains);
/// 2. Exact integer-interval XOR (when all branches are pure integer range schemas);
/// 3. Provable pairwise disjointness of all active branches (types, bounds, finite
///    exclusion, discriminator properties, or `required` vs `additionalProperties: false`).
///
/// Otherwise compilation fails closed with `SchemaError::UnsupportedSchema`.

///|
/// Reject unsupported JSON Schema Draft 2020-12 / Draft-07 validation keywords
/// rather than silently dropping them and relaxing constrained decoding semantics.
fn reject_unsupported_keywords(
  obj : Map[String, Json],
) -> Result[Unit, SchemaError] {
  let unsupported : Array[String] = [
    "not", "if", "then", "else", "multipleOf", "prefixItems", "additionalItems",
    "contains", "minContains", "maxContains", "unevaluatedItems", "minProperties",
    "maxProperties", "patternProperties", "dependentRequired", "dependentSchemas",
    "dependencies", "propertyNames", "unevaluatedProperties", "$dynamicRef", "$dynamicAnchor",
    "$recursiveRef", "$recursiveAnchor", "contentEncoding", "contentMediaType", "contentSchema",
  ]
  for k in unsupported {
    if obj.contains(k) {
      return Err(
        UnsupportedSchema(
          "unsupported JSON Schema keyword '\{k}' cannot be compiled losslessly to pure GBNF (fail-closed)",
        ),
      )
    }
  }
  match obj.get("uniqueItems") {
    Some(False) | None => ()
    Some(True) =>
      return Err(
        UnsupportedSchema(
          "unsupported JSON Schema keyword 'uniqueItems: true' cannot be enforced in pure GBNF (fail-closed)",
        ),
      )
    Some(_) => return Err(UnsupportedSchema("'uniqueItems' must be a boolean"))
  }
  Ok(())
}

///|
fn is_metadata_keyword(k : String) -> Bool {
  k == "title" ||
  k == "description" ||
  k == "default" ||
  k == "examples" ||
  k == "$comment" ||
  k == "$id" ||
  k == "$schema" ||
  k == "$defs" ||
  k == "definitions" ||
  k == "readOnly" ||
  k == "writeOnly" ||
  k == "deprecated"
}

///|
fn has_non_metadata_siblings(obj : Map[String, Json], primary : String) -> Bool {
  let mut found = false
  obj.each(fn(k, _) {
    if k != primary && !is_metadata_keyword(k) {
      found = true
    }
  })
  found
}

///|
/// Dereference pure top-level `$ref` chains (without non-metadata sibling constraints)
/// so sibling keywords are never silently discarded during Draft 2020-12 analysis.
/// Enforces the shared `max_schema_compile_depth` and `max_schema_compile_steps` limits
/// and returns `(resolved_node, resulting_depth)`.
fn resolve_schema_node(
  node : Json,
  root_doc : Json,
  start_depth : Int32,
  work_steps : Ref[Int32],
) -> Result[(Json, Int32), SchemaError] {
  let mut cur = node
  let visited : Map[String, Bool] = Map([])
  let mut depth = start_depth
  while true {
    if depth >= max_schema_compile_depth {
      return Err(
        UnsupportedSchema(
          "maximum Layer 1 schema nesting depth (\{max_schema_compile_depth}) exceeded",
        ),
      )
    }
    work_steps.val += 1
    if work_steps.val > max_schema_compile_steps {
      return Err(
        UnsupportedSchema(
          "maximum Layer 1 schema compilation step budget (\{max_schema_compile_steps}) exceeded",
        ),
      )
    }
    match cur {
      Object(m) =>
        match m.get("$ref") {
          Some(String(ref_str)) => {
            if has_non_metadata_siblings(m, "$ref") {
              return Ok((cur, depth))
            }
            if visited.contains(ref_str) {
              return Ok((cur, depth))
            }
            visited[ref_str] = true
            match resolve_json_pointer(root_doc, ref_str) {
              Ok(next) => {
                cur = next
                depth += 1
              }
              Err(e) => return Err(e)
            }
          }
          _ => return Ok((cur, depth))
        }
      _ => return Ok((cur, depth))
    }
  }
  Ok((cur, depth))
}

///|
/// Extract an exact integer bound `(lo, hi)` if `node` is a pure integer range schema
/// (including Draft 2020-12 `$ref` combined with sibling integer bounds).
/// Returns `Ok(None)` if the schema is not a pure integer range schema.
fn extract_pure_int_interval(
  node : Json,
  root_doc : Json,
  depth : Int32,
  work_steps : Ref[Int32],
) -> Result[(Int64?, Int64?)?, SchemaError] {
  extract_pure_int_interval_inner(node, root_doc, Map([]), depth, work_steps)
}

///|
fn extract_pure_int_interval_inner(
  node : Json,
  root_doc : Json,
  visiting : Map[String, Bool],
  depth : Int32,
  work_steps : Ref[Int32],
) -> Result[(Int64?, Int64?)?, SchemaError] {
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
  let (resolved, next_depth) = match
    resolve_schema_node(node, root_doc, depth, work_steps) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let obj = match resolved {
    Object(m) => m
    _ => return Ok(None)
  }
  match reject_unsupported_keywords(obj) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let mut has_int_type = match obj.get("type") {
    Some(String("integer")) => true
    None => false
    _ => return Ok(None)
  }
  let mut ref_lo : Int64? = None
  let mut ref_hi : Int64? = None
  match obj.get("$ref") {
    Some(String(ref_str)) => {
      if visiting.contains(ref_str) {
        return Err(InvalidRef("cyclic $ref: \{ref_str}"))
      }
      let target = match resolve_json_pointer(root_doc, ref_str) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
      visiting[ref_str] = true
      let sub_res = extract_pure_int_interval_inner(
        target,
        root_doc,
        visiting,
        next_depth + 1,
        work_steps,
      )
      visiting.remove(ref_str)
      match sub_res {
        Ok(Some((rlo, rhi))) => {
          has_int_type = true
          ref_lo = rlo
          ref_hi = rhi
        }
        Ok(None) => return Ok(None)
        Err(e) => return Err(e)
      }
    }
    Some(_) => return Err(InvalidRef("$ref must be a string"))
    None => ()
  }
  if !has_int_type {
    return Ok(None)
  }
  let mut pure = true
  obj.each(fn(k, _) {
    if k != "type" &&
      k != "$ref" &&
      k != "minimum" &&
      k != "maximum" &&
      k != "exclusiveMinimum" &&
      k != "exclusiveMaximum" &&
      !is_metadata_keyword(k) {
      pure = false
    }
  })
  if !pure {
    return Ok(None)
  }
  let mut min_incl : Int64? = None
  let mut min_excl : Int64? = None
  let mut max_incl : Int64? = None
  let mut max_excl : Int64? = None
  let draft4_ex_min = match obj.get("exclusiveMinimum") {
    Some(True) => true
    _ => false
  }
  let draft4_ex_max = match obj.get("exclusiveMaximum") {
    Some(True) => true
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
  let eff_min = max_i64_opt(ref_lo, max_i64_opt(min_incl, min_excl))
  let eff_max = min_i64_opt(ref_hi, min_i64_opt(max_incl, max_excl))
  Ok(Some((eff_min, eff_max)))
}

///|
/// Extract an exact finite set of JSON values accepted by `node`, if provably finite
/// and within `max_items`. Enforces the enclosing `depth` and shared `work_steps`
/// budget during extraction and applies the `max_items` cutoff incrementally.
fn extract_finite_values(
  node : Json,
  root_doc : Json,
  depth : Int32,
  work_steps : Ref[Int32],
  match_cache : CandidateMatchCache,
  max_items~ : Int32 = 256,
) -> Result[Array[Json]?, SchemaError] {
  let (resolved, eff_depth) = match
    resolve_schema_node(node, root_doc, depth, work_steps) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  match resolved {
    False => return Ok(Some([]))
    True => return Ok(None)
    Object(obj) => {
      // Check `const`
      match obj.get("const") {
        Some(v) => {
          let visiting : Map[String, Bool] = Map([])
          match
            validate_json_against_schema(
              v, resolved, root_doc, visiting, eff_depth, work_steps, match_cache,
            ) {
            Ok(true) => return Ok(Some([v]))
            Ok(false) => return Ok(Some([]))
            Err(e) => return Err(e)
          }
        }
        None => ()
      }
      // Check `enum`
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
          let out : Array[Json] = []
          let seen : Map[String, Bool] = Map([])
          for v in vals {
            let ok_v = if check_siblings {
              let visiting : Map[String, Bool] = Map([])
              match
                validate_json_against_schema(
                  v, sibling_schema, root_doc, visiting, eff_depth, work_steps, match_cache,
                ) {
                Ok(ok) => ok
                Err(e) => return Err(e)
              }
            } else {
              true
            }
            if ok_v {
              let vk = match json_canon_key_schema(v, work_steps) {
                Ok(k) => k
                Err(e) => return Err(e)
              }
              if !seen.contains(vk) {
                seen[vk] = true
                out.push(v)
                if out.length() > max_items {
                  return Ok(None)
                }
              }
            }
          }
          return Ok(Some(out))
        }
        Some(_) => return Err(UnsupportedSchema("'enum' must be an array"))
        None => ()
      }
      // Pure `null` or `boolean` (no extra non-metadata keywords)
      if !has_non_metadata_siblings(obj, "type") {
        match obj.get("type") {
          Some(String("null")) => return Ok(Some([Json::null()]))
          Some(String("boolean")) =>
            return Ok(Some([Json::boolean(true), Json::boolean(false)]))
          _ => ()
        }
      }
      // Small bounded integer interval (<= 64 values); use BigInt difference to prevent Int64 overflow.
      match
        extract_pure_int_interval(resolved, root_doc, eff_depth, work_steps) {
        Ok(Some((Some(lo), Some(hi)))) =>
          if lo > hi {
            return Ok(Some([]))
          } else {
            let count_big = @bigint.BigInt::from_int64(hi) -
              @bigint.BigInt::from_int64(lo) +
              @bigint.BigInt::from_int(1)
            if count_big <= @bigint.BigInt::from_int(64) {
              let out : Array[Json] = []
              let mut v = lo
              while v <= hi {
                out.push(Json::number(v.to_double(), repr=v.to_string()))
                if v == hi {
                  break
                }
                v += 1L
              }
              return Ok(Some(out))
            }
          }
        Err(e) => return Err(e)
        _ => ()
      }
      Ok(None)
    }
    _ => Err(UnsupportedSchema("JSON Schema node must be a JSON object"))
  }
}

///|
/// Strategy 1: Exact finite-set XOR when every branch has a finite value domain.
fn SchemaCompiler::try_compile_oneof_finite(
  self : SchemaCompiler,
  variants : Array[Json],
  name_hint : String,
) -> Result[String?, SchemaError] {
  let all_cands : Array[Json] = []
  let seen_cands : Map[String, Bool] = Map([])
  for v in variants {
    match
      extract_finite_values(
        v,
        self.root_doc,
        self.depth,
        self.work_steps,
        self.match_cache,
        max_items=256,
      ) {
      Err(e) => return Err(e)
      Ok(None) => return Ok(None)
      Ok(Some(vals)) =>
        for item in vals {
          let ik = match json_canon_key_schema(item, self.work_steps) {
            Ok(k) => k
            Err(e) => return Err(e)
          }
          if !seen_cands.contains(ik) {
            seen_cands[ik] = true
            all_cands.push(item)
            if all_cands.length() > 256 {
              return Ok(None)
            }
          }
        }
    }
  }
  let survivors : Array[Json] = []
  for cand in all_cands {
    let mut hits = 0
    for branch in variants {
      let visiting : Map[String, Bool] = Map([])
      match
        validate_json_against_schema(
          cand,
          branch,
          self.root_doc,
          visiting,
          self.depth,
          self.work_steps,
          self.match_cache,
        ) {
        Ok(true) => hits += 1
        Ok(false) => ()
        Err(e) => return Err(e)
      }
    }
    if hits == 1 {
      survivors.push(cand)
    }
  }
  if survivors.length() == 0 {
    return Err(
      UnsupportedSchema(
        "oneOf is unsatisfiable: no value matches exactly one branch",
      ),
    )
  }
  if survivors.length() == 1 {
    let lit = match json_value_to_gbnf(survivors[0], self, self.depth) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    return Ok(Some("(\{lit})"))
  }
  if survivors.length() > max_layer1_union_alts {
    return Err(
      UnsupportedSchema(
        "Layer 1 oneOf finite union exceeds maximum branch limit (\{max_layer1_union_alts})",
      ),
    )
  }
  let buf = StringBuilder()
  for i = 0; i < survivors.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(" | ")
    }
    let lit = match json_value_to_gbnf(survivors[i], self, self.depth) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    buf.write_string(lit)
  }
  let rule_name = self.fresh_name(name_hint)
  let _ = self.add_rule(rule_name, buf.to_string())
  Ok(Some(rule_name))
}

///|
priv struct IntInterval {
  lo : @bigint.BigInt?
  hi : @bigint.BigInt?
}

///|
fn bigint_pos_range_gbnf(lo : @bigint.BigInt, hi : @bigint.BigInt?) -> String {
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
    Some(hi_b) => {
      let hi_s = hi_b.to_string()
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
fn SchemaCompiler::compile_bigint_interval_expr(
  self : SchemaCompiler,
  eff_min : @bigint.BigInt?,
  eff_max : @bigint.BigInt?,
) -> String {
  self.need_ws()
  let zero = @bigint.BigInt::from_int(0)
  let one = @bigint.BigInt::from_int(1)
  match (eff_min, eff_max) {
    (None, None) => {
      self.need_integer()
      return "integer"
    }
    _ => ()
  }
  let branches : Array[String] = []
  let has_neg = match eff_min {
    None => true
    Some(lo) => lo < zero
  }
  if has_neg {
    let mag_hi : @bigint.BigInt? = match eff_min {
      Some(lo) if lo < zero => Some(-lo)
      _ => None
    }
    let mag_lo : @bigint.BigInt = match eff_max {
      Some(hi) if hi < zero => -hi
      _ => one
    }
    let mag_expr = bigint_pos_range_gbnf(mag_lo, mag_hi)
    if mag_expr.contains("|") {
      branches.push("\"-\" (\{mag_expr})")
    } else {
      branches.push("\"-\" \{mag_expr}")
    }
  }
  let has_zero = match (eff_min, eff_max) {
    (Some(lo), Some(hi)) => lo <= zero && hi >= zero
    (Some(lo), None) => lo <= zero
    (None, Some(hi)) => hi >= zero
    (None, None) => true
  }
  if has_zero {
    branches.push("\"0\"")
  }
  let has_pos = match eff_max {
    None => true
    Some(hi) => hi > zero
  }
  if has_pos {
    let pos_lo : @bigint.BigInt = match eff_min {
      Some(lo) if lo > zero => lo
      _ => one
    }
    let pos_hi : @bigint.BigInt? = match eff_max {
      Some(hi) if hi > zero => Some(hi)
      _ => None
    }
    branches.push(bigint_pos_range_gbnf(pos_lo, pos_hi))
  }
  if branches.length() == 1 {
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
}

///|
/// Strategy 2: Exact symmetric-difference (count == 1) decomposition over arbitrary-precision integer intervals.
fn SchemaCompiler::try_compile_oneof_int_intervals(
  self : SchemaCompiler,
  variants : Array[Json],
  name_hint : String,
) -> Result[String?, SchemaError] {
  let intervals : Array[IntInterval] = []
  for v in variants {
    match self.check_work_step() {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let (resolved, eff_depth) = match
      resolve_schema_node(v, self.root_doc, self.depth, self.work_steps) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    match resolved {
      False => continue
      _ => ()
    }
    match
      extract_pure_int_interval(
        resolved,
        self.root_doc,
        eff_depth,
        self.work_steps,
      ) {
      Err(e) => return Err(e)
      Ok(None) => return Ok(None)
      Ok(Some((lo, hi))) => {
        let lo_b = match lo {
          Some(l) => Some(@bigint.BigInt::from_int64(l))
          None => None
        }
        let hi_b = match hi {
          Some(h) => Some(@bigint.BigInt::from_int64(h))
          None => None
        }
        // Skip empty/unsatisfiable intervals (they match 0 integers).
        match (lo_b, hi_b) {
          (Some(l), Some(h)) if l > h => continue
          _ => intervals.push({ lo: lo_b, hi: hi_b, })
        }
      }
    }
  }
  if intervals.length() == 0 {
    return Err(
      UnsupportedSchema(
        "oneOf integer branches are unsatisfiable: no integer matches any branch",
      ),
    )
  }
  // O(M log M) sweep-line exact symmetric-difference (active == 1) in exact BigInt.
  let one = @bigint.BigInt::from_int(1)
  let mut active : Int32 = 0
  let events : Array[(@bigint.BigInt, Int32)] = []
  for iv in intervals {
    match iv.lo {
      Some(l) => events.push((l, 1))
      None => active += 1
    }
    match iv.hi {
      Some(h) => events.push((h + one, -1))
      None => ()
    }
  }
  events.sort_by(fn(a, b) { a.0.compare(b.0) })
  let survivors : Array[IntInterval] = []
  let push_survivor = fn(seg_lo : @bigint.BigInt?, seg_hi : @bigint.BigInt?) {
    if survivors.length() > 0 {
      let prev = survivors[survivors.length() - 1]
      match (prev.hi, seg_lo) {
        (Some(ph), Some(sl)) if ph + one == sl => {
          survivors[survivors.length() - 1] = { lo: prev.lo, hi: seg_hi, }
          return
        }
        _ => ()
      }
    }
    survivors.push({ lo: seg_lo, hi: seg_hi, })
  }
  let mut prev_pos : @bigint.BigInt? = None
  let mut idx = 0
  while idx < events.length() {
    match self.check_work_step() {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let pos = events[idx].0
    if active == 1 {
      let seg_hi = pos - one
      match prev_pos {
        None => push_survivor(None, Some(seg_hi))
        Some(lo) => if lo <= seg_hi { push_survivor(Some(lo), Some(seg_hi)) }
      }
    }
    while idx < events.length() && events[idx].0 == pos {
      active += events[idx].1
      idx += 1
    }
    prev_pos = Some(pos)
  }
  if active == 1 {
    push_survivor(prev_pos, None)
  }
  if survivors.length() == 0 {
    return Err(
      UnsupportedSchema(
        "oneOf integer branches are unsatisfiable: every integer matches 0 or >=2 branches",
      ),
    )
  }
  if survivors.length() > max_layer1_union_alts {
    return Err(
      UnsupportedSchema(
        "Layer 1 oneOf integer intervals exceed maximum branch limit (\{max_layer1_union_alts})",
      ),
    )
  }
  let buf = StringBuilder()
  for i = 0; i < survivors.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(" | ")
    }
    buf.write_string(
      self.compile_bigint_interval_expr(survivors[i].lo, survivors[i].hi),
    )
  }
  let rule_name = self.fresh_name(name_hint)
  let _ = self.add_rule(rule_name, buf.to_string())
  Ok(Some(rule_name))
}

///|
/// Infer a sound upper-bound bitmask of JSON value types a schema can possibly match,
/// charging every traversal step against the shared Layer 1 compilation step budget.
fn infer_possible_type_mask(
  node : Json,
  root_doc : Json,
  depth : Int32,
  work_steps : Ref[Int32],
) -> Int32 {
  work_steps.val += 1
  if work_steps.val > max_schema_compile_steps || depth > 12 {
    return type_bit_all
  }
  let (resolved, _) = match
    resolve_schema_node(node, root_doc, depth, work_steps) {
    Ok(r) => r
    Err(_) => return type_bit_all
  }
  match resolved {
    False => 0
    True => type_bit_all
    Object(obj) => {
      let mut mask = type_bit_all
      match obj.get("$ref") {
        Some(String(ref_str)) =>
          match resolve_json_pointer(root_doc, ref_str) {
            Ok(target) =>
              mask = mask &
                infer_possible_type_mask(
                  target,
                  root_doc,
                  depth + 1,
                  work_steps,
                )
            Err(_) => ()
          }
        _ => ()
      }
      match obj.get("type") {
        Some(tv) =>
          match parse_type_mask(tv) {
            Ok(tm) => mask = mask & tm
            Err(_) => ()
          }
        None => ()
      }
      match obj.get("const") {
        Some(v) => mask = mask & json_value_type_bit(v)
        None => ()
      }
      match obj.get("enum") {
        Some(Array(vals)) => {
          let mut em : Int32 = 0
          for v in vals {
            work_steps.val += 1
            if work_steps.val > max_schema_compile_steps {
              return type_bit_all
            }
            em = em | json_value_type_bit(v)
          }
          mask = mask & em
        }
        _ => ()
      }
      match obj.get("allOf") {
        Some(Array(subs)) =>
          for sub in subs {
            if work_steps.val > max_schema_compile_steps {
              return type_bit_all
            }
            mask = mask &
              infer_possible_type_mask(sub, root_doc, depth + 1, work_steps)
          }
        _ => ()
      }
      match obj.get("anyOf") {
        Some(Array(subs)) => {
          let mut um : Int32 = 0
          for sub in subs {
            if work_steps.val > max_schema_compile_steps {
              return type_bit_all
            }
            um = um |
              infer_possible_type_mask(sub, root_doc, depth + 1, work_steps)
          }
          mask = mask & um
        }
        _ => ()
      }
      match obj.get("oneOf") {
        Some(Array(subs)) => {
          let mut um : Int32 = 0
          for sub in subs {
            if work_steps.val > max_schema_compile_steps {
              return type_bit_all
            }
            um = um |
              infer_possible_type_mask(sub, root_doc, depth + 1, work_steps)
          }
          mask = mask & um
        }
        _ => ()
      }
      mask
    }
    _ => type_bit_all
  }
}

///|
fn oneof_json_int_opt(obj : Map[String, Json], key : String) -> Int32? {
  match obj.get(key) {
    Some(Number(n, repr=r)) =>
      match dec_from_json_number(n, r) {
        Some(d) if !d.neg => d.to_int_exact()
        _ => None
      }
    _ => None
  }
}

///|
fn json_value_type_bit(v : Json) -> Int32 {
  match v {
    Null => type_bit_null
    True | False => type_bit_bool
    String(_) => type_bit_str
    Array(_) => type_bit_arr
    Object(_) => type_bit_obj
    Number(n, repr~) =>
      match dec_from_json_number(n, repr) {
        Some(d) => if d.is_integer() { type_bit_int } else { type_bit_frac }
        None => if n.floor() == n { type_bit_int } else { type_bit_frac }
      }
  }
}

///|
fn extract_required_set(obj : Map[String, Json]) -> Map[String, Bool] {
  let req : Map[String, Bool] = Map([])
  match obj.get("required") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(k) => req[k] = true
          _ => ()
        }
      }
    _ => ()
  }
  req
}

///|
/// Sound static check proving two JSON Schema branches cannot both match any JSON value.
/// Returning `Ok(false)` means "unknown / possibly overlapping" (conservative, fail-closed);
/// resource-limit errors (depth / work budget) propagate via `Err`.
fn schemas_provably_disjoint(
  a : Json,
  b : Json,
  root_doc : Json,
  base_depth : Int32,
  disjoint_depth : Int32,
  work_steps : Ref[Int32],
  match_cache : CandidateMatchCache,
) -> Result[Bool, SchemaError] {
  work_steps.val += 1
  if work_steps.val > max_schema_compile_steps {
    return Err(schema_step_budget_err())
  }
  if disjoint_depth > 12 {
    return Ok(false)
  }
  let eff_depth = base_depth + disjoint_depth
  if eff_depth >= max_schema_compile_depth {
    return Err(
      UnsupportedSchema(
        "maximum Layer 1 schema nesting depth (\{max_schema_compile_depth}) exceeded",
      ),
    )
  }
  let (ra, depth_a) = match
    resolve_schema_node(a, root_doc, eff_depth, work_steps) {
    Ok(r) => r
    Err(e) =>
      return if work_steps.val > max_schema_compile_steps {
        Err(e)
      } else {
        match e {
          UnsupportedSchema(msg) if msg.contains("nesting depth") => Err(e)
          _ => Ok(false)
        }
      }
  }
  let (rb, depth_b) = match
    resolve_schema_node(b, root_doc, eff_depth, work_steps) {
    Ok(r) => r
    Err(e) =>
      return if work_steps.val > max_schema_compile_steps {
        Err(e)
      } else {
        match e {
          UnsupportedSchema(msg) if msg.contains("nesting depth") => Err(e)
          _ => Ok(false)
        }
      }
  }
  match (ra, rb) {
    (False, _) | (_, False) => return Ok(true)
    (True, _) | (_, True) => return Ok(false)
    _ => ()
  }
  // 1. Disjoint possible JSON type masks (handles integer vs number overlap soundly!)
  let mask_a = infer_possible_type_mask(
    ra, root_doc, disjoint_depth, work_steps,
  )
  let mask_b = infer_possible_type_mask(
    rb, root_doc, disjoint_depth, work_steps,
  )
  if work_steps.val > max_schema_compile_steps {
    return Err(schema_step_budget_err())
  }
  if (mask_a & mask_b) == 0 {
    return Ok(true)
  }
  // 2. Finite branch vs arbitrary branch: check every finite value against the other schema
  match
    extract_finite_values(
      ra,
      root_doc,
      depth_a,
      work_steps,
      match_cache,
      max_items=256,
    ) {
    Ok(Some(vals_a)) => {
      let mut all_rejected = true
      for v in vals_a {
        let visiting : Map[String, Bool] = Map([])
        match
          validate_json_against_schema(
            v, rb, root_doc, visiting, depth_b, work_steps, match_cache,
          ) {
          Ok(false) => ()
          Ok(true) => {
            all_rejected = false
            break
          }
          Err(e) => return Err(e)
        }
      }
      if all_rejected {
        return Ok(true)
      }
    }
    Ok(None) => ()
    Err(e) => return Err(e)
  }
  match
    extract_finite_values(
      rb,
      root_doc,
      depth_b,
      work_steps,
      match_cache,
      max_items=256,
    ) {
    Ok(Some(vals_b)) => {
      let mut all_rejected = true
      for v in vals_b {
        let visiting : Map[String, Bool] = Map([])
        match
          validate_json_against_schema(
            v, ra, root_doc, visiting, depth_a, work_steps, match_cache,
          ) {
          Ok(false) => ()
          Ok(true) => {
            all_rejected = false
            break
          }
          Err(e) => return Err(e)
        }
      }
      if all_rejected {
        return Ok(true)
      }
    }
    Ok(None) => ()
    Err(e) => return Err(e)
  }
  // 3. Structural object / combinator / bound checks
  let (oa, ob) = match (ra, rb) {
    (Object(ma), Object(mb)) => (ma, mb)
    _ => return Ok(false)
  }
  // 3a. `$ref` with siblings & `allOf` decomposition:
  // If A = ref(T) ∧ S, A is disjoint from B whenever T is disjoint from B.
  match oa.get("$ref") {
    Some(String(ref_str)) =>
      match resolve_json_pointer(root_doc, ref_str) {
        Ok(target) =>
          match
            schemas_provably_disjoint(
              target,
              rb,
              root_doc,
              base_depth,
              disjoint_depth + 1,
              work_steps,
              match_cache,
            ) {
            Ok(true) => return Ok(true)
            Ok(false) => ()
            Err(e) => return Err(e)
          }
        Err(_) => ()
      }
    _ => ()
  }
  match ob.get("$ref") {
    Some(String(ref_str)) =>
      match resolve_json_pointer(root_doc, ref_str) {
        Ok(target) =>
          match
            schemas_provably_disjoint(
              ra,
              target,
              root_doc,
              base_depth,
              disjoint_depth + 1,
              work_steps,
              match_cache,
            ) {
            Ok(true) => return Ok(true)
            Ok(false) => ()
            Err(e) => return Err(e)
          }
        Err(_) => ()
      }
    _ => ()
  }
  match oa.get("allOf") {
    Some(Array(subs)) =>
      for sub in subs {
        match
          schemas_provably_disjoint(
            sub,
            rb,
            root_doc,
            base_depth,
            disjoint_depth + 1,
            work_steps,
            match_cache,
          ) {
          Ok(true) => return Ok(true)
          Ok(false) => ()
          Err(e) => return Err(e)
        }
      }
    _ => ()
  }
  match ob.get("allOf") {
    Some(Array(subs)) =>
      for sub in subs {
        match
          schemas_provably_disjoint(
            ra,
            sub,
            root_doc,
            base_depth,
            disjoint_depth + 1,
            work_steps,
            match_cache,
          ) {
          Ok(true) => return Ok(true)
          Ok(false) => ()
          Err(e) => return Err(e)
        }
      }
    _ => ()
  }
  // 3b. anyOf / oneOf decomposition: A is disjoint from (B1 | ... | Bk) if disjoint from every Bi
  match ob.get("anyOf") {
    Some(Array(subs)) if subs.length() > 0 => {
      let mut all_disjoint = true
      for sub in subs {
        match
          schemas_provably_disjoint(
            ra,
            sub,
            root_doc,
            base_depth,
            disjoint_depth + 1,
            work_steps,
            match_cache,
          ) {
          Ok(true) => ()
          Ok(false) => {
            all_disjoint = false
            break
          }
          Err(e) => return Err(e)
        }
      }
      if all_disjoint {
        return Ok(true)
      }
    }
    _ => ()
  }
  match ob.get("oneOf") {
    Some(Array(subs)) if subs.length() > 0 => {
      let mut all_disjoint = true
      for sub in subs {
        match
          schemas_provably_disjoint(
            ra,
            sub,
            root_doc,
            base_depth,
            disjoint_depth + 1,
            work_steps,
            match_cache,
          ) {
          Ok(true) => ()
          Ok(false) => {
            all_disjoint = false
            break
          }
          Err(e) => return Err(e)
        }
      }
      if all_disjoint {
        return Ok(true)
      }
    }
    _ => ()
  }
  match oa.get("anyOf") {
    Some(Array(subs)) if subs.length() > 0 => {
      let mut all_disjoint = true
      for sub in subs {
        match
          schemas_provably_disjoint(
            sub,
            rb,
            root_doc,
            base_depth,
            disjoint_depth + 1,
            work_steps,
            match_cache,
          ) {
          Ok(true) => ()
          Ok(false) => {
            all_disjoint = false
            break
          }
          Err(e) => return Err(e)
        }
      }
      if all_disjoint {
        return Ok(true)
      }
    }
    _ => ()
  }
  match oa.get("oneOf") {
    Some(Array(subs)) if subs.length() > 0 => {
      let mut all_disjoint = true
      for sub in subs {
        match
          schemas_provably_disjoint(
            sub,
            rb,
            root_doc,
            base_depth,
            disjoint_depth + 1,
            work_steps,
            match_cache,
          ) {
          Ok(true) => ()
          Ok(false) => {
            all_disjoint = false
            break
          }
          Err(e) => return Err(e)
        }
      }
      if all_disjoint {
        return Ok(true)
      }
    }
    _ => ()
  }
  // 3c. Disjoint integer intervals (when both restrict to integer)
  if mask_a == type_bit_int && mask_b == type_bit_int {
    match
      (
        extract_pure_int_interval(ra, root_doc, depth_a, work_steps),
        extract_pure_int_interval(rb, root_doc, depth_b, work_steps),
      ) {
      (Err(e), _) | (_, Err(e)) => return Err(e)
      (Ok(Some((alo, ahi))), Ok(Some((blo, bhi)))) => {
        match (ahi, blo) {
          (Some(ah), Some(bl)) if ah < bl => return Ok(true)
          _ => ()
        }
        match (bhi, alo) {
          (Some(bh), Some(al)) if bh < al => return Ok(true)
          _ => ()
        }
      }
      _ => ()
    }
  }
  // 3d. Disjoint string minLength / maxLength
  if mask_a == type_bit_str && mask_b == type_bit_str {
    let a_min = oneof_json_int_opt(oa, "minLength").unwrap_or(0)
    let a_max = oneof_json_int_opt(oa, "maxLength")
    let b_min = oneof_json_int_opt(ob, "minLength").unwrap_or(0)
    let b_max = oneof_json_int_opt(ob, "maxLength")
    match a_max {
      Some(am) if am < b_min => return Ok(true)
      _ => ()
    }
    match b_max {
      Some(bm) if bm < a_min => return Ok(true)
      _ => ()
    }
  }
  // 3e. Disjoint array minItems / maxItems
  if mask_a == type_bit_arr && mask_b == type_bit_arr {
    let a_min = oneof_json_int_opt(oa, "minItems").unwrap_or(0)
    let a_max = oneof_json_int_opt(oa, "maxItems")
    let b_min = oneof_json_int_opt(ob, "minItems").unwrap_or(0)
    let b_max = oneof_json_int_opt(ob, "maxItems")
    match a_max {
      Some(am) if am < b_min => return Ok(true)
      _ => ()
    }
    match b_max {
      Some(bm) if bm < a_min => return Ok(true)
      _ => ()
    }
  }
  // 3f. Object disjointness (discriminators & required vs additionalProperties: false)
  if mask_a == type_bit_obj && mask_b == type_bit_obj {
    let req_a = extract_required_set(oa)
    let req_b = extract_required_set(ob)
    let props_a = match oa.get("properties") {
      Some(Object(p)) => p
      _ => Map([])
    }
    let props_b = match ob.get("properties") {
      Some(Object(p)) => p
      _ => Map([])
    }
    // Check shared required discriminator property
    let mut found_disjoint = false
    let mut prop_err : SchemaError? = None
    req_a.each(fn(k, _) {
      if !found_disjoint && prop_err is None && req_b.contains(k) {
        match (props_a.get(k), props_b.get(k)) {
          (Some(pa), Some(pb)) =>
            match
              schemas_provably_disjoint(
                pa,
                pb,
                root_doc,
                base_depth,
                disjoint_depth + 1,
                work_steps,
                match_cache,
              ) {
              Ok(true) => found_disjoint = true
              Ok(false) => ()
              Err(e) => prop_err = Some(e)
            }
          _ => ()
        }
      }
    })
    match prop_err {
      Some(e) => return Err(e)
      None => ()
    }
    if found_disjoint {
      return Ok(true)
    }
    // Check required key in A forbidden by B (`additionalProperties: false` & key not in B.properties)
    match ob.get("additionalProperties") {
      Some(False) => {
        let mut forbidden = false
        req_a.each(fn(k, _) { if !props_b.contains(k) { forbidden = true } })
        if forbidden {
          return Ok(true)
        }
      }
      _ => ()
    }
    // Symmetric check: required key in B forbidden by A
    match oa.get("additionalProperties") {
      Some(False) => {
        let mut forbidden = false
        req_b.each(fn(k, _) { if !props_a.contains(k) { forbidden = true } })
        if forbidden {
          return Ok(true)
        }
      }
      _ => ()
    }
  }
  Ok(false)
}

///|
/// Compile JSON Schema Draft 2020-12 `oneOf` with exact exclusive-or semantics.
fn SchemaCompiler::compile_oneof(
  self : SchemaCompiler,
  obj : Map[String, Json],
  variants : Array[Json],
  name_hint : String,
) -> Result[String, SchemaError] {
  if variants.length() == 0 {
    return Err(UnsupportedSchema("oneOf cannot be empty"))
  }
  if has_non_metadata_siblings(obj, "oneOf") {
    return Err(
      UnsupportedSchema(
        "combining 'oneOf' with sibling schema constraints is not supported directly; push shared constraints into each branch or wrap with 'allOf'",
      ),
    )
  }
  // Filter out trivially unsatisfiable `false` boolean branches.
  let active : Array[Json] = []
  for v in variants {
    match resolve_schema_node(v, self.root_doc, self.depth, self.work_steps) {
      Ok((False, _)) => ()
      Ok(_) => active.push(v)
      Err(e) => return Err(e)
    }
  }
  if active.length() == 0 {
    return self.contradiction("oneOf is unsatisfiable: all branches are false")
  }
  if active.length() == 1 {
    return self.compile_node(active[0], "\{name_hint}-v0")
  }
  // Strategy 1: Exact finite-set XOR
  match self.try_compile_oneof_finite(active, name_hint) {
    Err(e) => return Err(e)
    Ok(Some(rule)) => return Ok(rule)
    Ok(None) => ()
  }
  // Strategy 2: Exact integer-interval XOR
  match self.try_compile_oneof_int_intervals(active, name_hint) {
    Err(e) => return Err(e)
    Ok(Some(rule)) => return Ok(rule)
    Ok(None) => ()
  }
  // Strategy 3: Provable pairwise disjointness of all active branches
  for i = 0; i < active.length(); i = i + 1 {
    for j = i + 1; j < active.length(); j = j + 1 {
      let disjoint = match
        schemas_provably_disjoint(
          active[i],
          active[j],
          self.root_doc,
          self.depth,
          0,
          self.work_steps,
          self.match_cache,
        ) {
        Ok(d) => d
        Err(e) => {
          self.last_err_unsatisfiable = false
          return Err(e)
        }
      }
      if self.work_steps.val > max_schema_compile_steps {
        self.last_err_unsatisfiable = false
        return Err(
          UnsupportedSchema(
            "maximum Layer 1 schema compilation step budget (\{max_schema_compile_steps}) exceeded",
          ),
        )
      }
      if !disjoint {
        return Err(
          UnsupportedSchema(
            "oneOf branches \{i} and \{j} may overlap and cannot be lowered to pure GBNF without relaxing exclusive-or semantics; make branches provably disjoint (e.g., via disjoint types, discriminator const/enum, additionalProperties: false, or disjoint bounds) or use 'anyOf' if union semantics are intended",
          ),
        )
      }
    }
  }
  // All branches are provably pairwise disjoint -> alternation is exact XOR.
  self.compile_union(active, name_hint)
}
