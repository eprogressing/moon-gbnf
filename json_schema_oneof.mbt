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
fn resolve_schema_node(
  node : Json,
  root_doc : Json,
  max_depth : Int32,
) -> Result[Json, SchemaError] {
  let mut cur = node
  let visited : Map[String, Bool] = Map([])
  let mut depth = 0
  while depth < max_depth {
    match cur {
      Object(m) =>
        match m.get("$ref") {
          Some(String(ref_str)) => {
            if has_non_metadata_siblings(m, "$ref") {
              return Ok(cur)
            }
            if visited.contains(ref_str) {
              return Ok(cur)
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
          _ => return Ok(cur)
        }
      _ => return Ok(cur)
    }
  }
  Ok(cur)
}

///|
/// Extract an exact integer bound `(lo, hi)` if `node` is a pure integer range schema
/// (including Draft 2020-12 `$ref` combined with sibling integer bounds).
/// Returns `Ok(None)` if the schema is not a pure integer range schema.
fn extract_pure_int_interval(
  node : Json,
  root_doc : Json,
) -> Result[(Int64?, Int64?)?, SchemaError] {
  extract_pure_int_interval_inner(node, root_doc, Map([]), 0)
}

///|
fn extract_pure_int_interval_inner(
  node : Json,
  root_doc : Json,
  visiting : Map[String, Bool],
  depth : Int32,
) -> Result[(Int64?, Int64?)?, SchemaError] {
  if depth > 16 {
    return Ok(None)
  }
  let resolved = match resolve_schema_node(node, root_doc, 16) {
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
        depth + 1,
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
/// Extract an exact finite set of JSON values accepted by `node`, if provably finite and small.
fn extract_finite_values(
  node : Json,
  root_doc : Json,
) -> Result[Array[Json]?, SchemaError] {
  let resolved = match resolve_schema_node(node, root_doc, 16) {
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
            validate_json_against_schema(v, resolved, root_doc, visiting, 0) {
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
          let out : Array[Json] = []
          for v in vals {
            let visiting : Map[String, Bool] = Map([])
            match
              validate_json_against_schema(v, resolved, root_doc, visiting, 0) {
              Ok(true) => if !json_array_contains_struct(out, v) { out.push(v) }
              Ok(false) => ()
              Err(e) => return Err(e)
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
      // Small bounded integer interval (<= 64 values)
      match extract_pure_int_interval(resolved, root_doc) {
        Ok(Some((Some(lo), Some(hi)))) =>
          if lo > hi {
            return Ok(Some([]))
          } else if hi - lo <= 64L {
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
        Err(e) => return Err(e)
        _ => ()
      }
      Ok(None)
    }
    _ => Err(UnsupportedSchema("JSON Schema node must be a JSON object"))
  }
}

///|
/// Build a single GBNF integer expression (with trailing `ws`) for an exact `Int64` interval.
fn SchemaCompiler::compile_int_interval_expr(
  self : SchemaCompiler,
  lo : Int64?,
  hi : Int64?,
) -> String {
  self.need_ws()
  match (lo, hi) {
    (None, None) => {
      self.need_integer()
      return "integer"
    }
    _ => ()
  }
  let branches : Array[String] = []
  let has_neg = match lo {
    None => true
    Some(v) => v < 0L
  }
  if has_neg {
    let mag_hi : UInt64? = match lo {
      Some(v) if v < 0L => Some(abs_u64(v))
      _ => None
    }
    let mag_lo : UInt64 = match hi {
      Some(v) if v < 0L => abs_u64(v)
      _ => 1UL
    }
    let mag_expr = uint_range_gbnf(mag_lo, mag_hi)
    if mag_expr.contains("|") {
      branches.push("\"-\" (\{mag_expr})")
    } else {
      branches.push("\"-\" \{mag_expr}")
    }
  }
  let has_zero = match (lo, hi) {
    (Some(l), Some(h)) => l <= 0L && h >= 0L
    (Some(l), None) => l <= 0L
    (None, Some(h)) => h >= 0L
    (None, None) => true
  }
  if has_zero {
    branches.push("\"0\"")
  }
  let has_pos = match hi {
    None => true
    Some(h) => h > 0L
  }
  if has_pos {
    let pos_lo : UInt64 = match lo {
      Some(l) if l > 0L => l.reinterpret_as_uint64()
      _ => 1UL
    }
    let pos_hi : UInt64? = match hi {
      Some(h) if h > 0L => Some(h.reinterpret_as_uint64())
      _ => None
    }
    branches.push(uint_range_gbnf(pos_lo, pos_hi))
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
/// Strategy 1: Exact finite-set XOR when every branch has a finite value domain.
fn SchemaCompiler::try_compile_oneof_finite(
  self : SchemaCompiler,
  variants : Array[Json],
  name_hint : String,
) -> Result[String?, SchemaError] {
  let all_cands : Array[Json] = []
  for v in variants {
    match extract_finite_values(v, self.root_doc) {
      Err(e) => return Err(e)
      Ok(None) => return Ok(None)
      Ok(Some(vals)) =>
        for item in vals {
          if !json_array_contains_struct(all_cands, item) {
            all_cands.push(item)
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
        validate_json_against_schema(cand, branch, self.root_doc, visiting, 0) {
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
    return Ok(Some("(\{json_value_to_gbnf(survivors[0], self)})"))
  }
  let buf = StringBuilder()
  for i = 0; i < survivors.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(" | ")
    }
    buf.write_string(json_value_to_gbnf(survivors[i], self))
  }
  let rule_name = self.fresh_name(name_hint)
  let _ = self.add_rule(rule_name, buf.to_string())
  Ok(Some(rule_name))
}

///|
priv struct IntInterval {
  lo : Int64?
  hi : Int64?
}

///|
fn interval_contains_interval(outer : IntInterval, inner : IntInterval) -> Bool {
  let lo_ok = match (outer.lo, inner.lo) {
    (None, _) => true
    (Some(_), None) => false
    (Some(o), Some(i)) => o <= i
  }
  let hi_ok = match (outer.hi, inner.hi) {
    (None, _) => true
    (Some(_), None) => false
    (Some(o), Some(i)) => o >= i
  }
  lo_ok && hi_ok
}

///|
fn sort_unique_i64(xs : Array[Int64]) -> Array[Int64] {
  if xs.length() <= 1 {
    return xs
  }
  let arr = xs.copy()
  for i = 1; i < arr.length(); i = i + 1 {
    let key = arr[i]
    let mut j = i - 1
    while j >= 0 && arr[j] > key {
      arr[j + 1] = arr[j]
      j -= 1
    }
    arr[j + 1] = key
  }
  let out : Array[Int64] = [arr[0]]
  for i = 1; i < arr.length(); i = i + 1 {
    if arr[i] != out[out.length() - 1] {
      out.push(arr[i])
    }
  }
  out
}

///|
/// Strategy 2: Exact symmetric-difference (count == 1) decomposition over integer intervals.
fn SchemaCompiler::try_compile_oneof_int_intervals(
  self : SchemaCompiler,
  variants : Array[Json],
  name_hint : String,
) -> Result[String?, SchemaError] {
  let intervals : Array[IntInterval] = []
  for v in variants {
    let resolved = match resolve_schema_node(v, self.root_doc, 16) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    match resolved {
      False => continue
      _ => ()
    }
    match extract_pure_int_interval(resolved, self.root_doc) {
      Err(e) => return Err(e)
      Ok(None) => return Ok(None)
      Ok(Some((lo, hi))) =>
        // Skip empty/unsatisfiable intervals (they match 0 integers).
        match (lo, hi) {
          (Some(l), Some(h)) if l > h => continue
          _ => intervals.push({ lo, hi, })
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
  // Collect finite boundary cut-points (each interval [lo, hi] splits the integer line
  // at `lo` and `hi + 1`). Guard against Int64 overflow at MAX_VALUE.
  let max_i64 : Int64 = 9223372036854775807L
  let min_i64 : Int64 = -9223372036854775808L
  let cuts_raw : Array[Int64] = []
  for iv in intervals {
    match iv.lo {
      Some(l) => cuts_raw.push(l)
      None => ()
    }
    match iv.hi {
      Some(h) =>
        if h < max_i64 {
          cuts_raw.push(h + 1L)
        } else {
          // Include max_i64 itself as a cut so [max_i64, max_i64] is isolated.
          cuts_raw.push(max_i64)
        }
      None => ()
    }
  }
  let cuts = sort_unique_i64(cuts_raw)
  // Build elementary disjoint segments partitioning (-inf, +inf).
  let segments : Array[IntInterval] = []
  if cuts.length() == 0 {
    segments.push({ lo: None, hi: None, })
  } else {
    if cuts[0] > min_i64 {
      segments.push({ lo: None, hi: Some(cuts[0] - 1L), })
    }
    for i = 0; i < cuts.length() - 1; i = i + 1 {
      let seg_lo = cuts[i]
      let seg_hi = cuts[i + 1] - 1L
      if seg_lo <= seg_hi {
        segments.push({ lo: Some(seg_lo), hi: Some(seg_hi), })
      }
    }
    segments.push({ lo: Some(cuts[cuts.length() - 1]), hi: None, })
  }
  // Keep only segments covered by EXACTLY 1 branch.
  let survivors : Array[IntInterval] = []
  for seg in segments {
    let mut cover = 0
    for iv in intervals {
      if interval_contains_interval(iv, seg) {
        cover += 1
      }
    }
    if cover == 1 {
      if survivors.length() > 0 {
        let prev = survivors[survivors.length() - 1]
        match (prev.hi, seg.lo) {
          (Some(ph), Some(sl)) if ph < max_i64 && ph + 1L == sl => {
            survivors[survivors.length() - 1] = { lo: prev.lo, hi: seg.hi, }
            continue
          }
          _ => ()
        }
      }
      survivors.push(seg)
    }
  }
  if survivors.length() == 0 {
    return Err(
      UnsupportedSchema(
        "oneOf integer branches are unsatisfiable: every integer matches 0 or >=2 branches",
      ),
    )
  }
  let buf = StringBuilder()
  for i = 0; i < survivors.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(" | ")
    }
    buf.write_string(
      self.compile_int_interval_expr(survivors[i].lo, survivors[i].hi),
    )
  }
  let rule_name = self.fresh_name(name_hint)
  let _ = self.add_rule(rule_name, buf.to_string())
  Ok(Some(rule_name))
}

///|
/// Infer a sound upper-bound bitmask of JSON value types a schema can possibly match.
fn infer_possible_type_mask(
  node : Json,
  root_doc : Json,
  depth : Int32,
) -> Int32 {
  if depth > 12 {
    return type_bit_all
  }
  let resolved = match resolve_schema_node(node, root_doc, 16) {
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
                infer_possible_type_mask(target, root_doc, depth + 1)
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
            em = em | json_value_type_bit(v)
          }
          mask = mask & em
        }
        _ => ()
      }
      match obj.get("allOf") {
        Some(Array(subs)) =>
          for sub in subs {
            mask = mask & infer_possible_type_mask(sub, root_doc, depth + 1)
          }
        _ => ()
      }
      match obj.get("anyOf") {
        Some(Array(subs)) => {
          let mut um : Int32 = 0
          for sub in subs {
            um = um | infer_possible_type_mask(sub, root_doc, depth + 1)
          }
          mask = mask & um
        }
        _ => ()
      }
      match obj.get("oneOf") {
        Some(Array(subs)) => {
          let mut um : Int32 = 0
          for sub in subs {
            um = um | infer_possible_type_mask(sub, root_doc, depth + 1)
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
    Some(Number(n, ..)) =>
      if n.floor() == n && n >= 0.0 && n <= 2147483647.0 {
        Some(n.to_int())
      } else {
        None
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
      match repr {
        Some(r) =>
          match parse_exact_int64_str(r) {
            Some(_) => type_bit_int
            None => if n.floor() == n { type_bit_int } else { type_bit_frac }
          }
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
/// Returning `false` means "unknown / possibly overlapping" (conservative, fail-closed).
fn schemas_provably_disjoint(
  a : Json,
  b : Json,
  root_doc : Json,
  depth : Int32,
) -> Bool {
  if depth > 12 {
    return false
  }
  let ra = match resolve_schema_node(a, root_doc, 16) {
    Ok(r) => r
    Err(_) => return false
  }
  let rb = match resolve_schema_node(b, root_doc, 16) {
    Ok(r) => r
    Err(_) => return false
  }
  match (ra, rb) {
    (False, _) | (_, False) => return true
    (True, _) | (_, True) => return false
    _ => ()
  }
  // 1. Disjoint possible JSON type masks (handles integer vs number overlap soundly!)
  let mask_a = infer_possible_type_mask(ra, root_doc, depth)
  let mask_b = infer_possible_type_mask(rb, root_doc, depth)
  if (mask_a & mask_b) == 0 {
    return true
  }
  // 2. Finite branch vs arbitrary branch: check every finite value against the other schema
  match extract_finite_values(ra, root_doc) {
    Ok(Some(vals_a)) => {
      let mut all_rejected = true
      for v in vals_a {
        let visiting : Map[String, Bool] = Map([])
        match validate_json_against_schema(v, rb, root_doc, visiting, 0) {
          Ok(false) => ()
          _ => {
            all_rejected = false
            break
          }
        }
      }
      if all_rejected {
        return true
      }
    }
    _ => ()
  }
  match extract_finite_values(rb, root_doc) {
    Ok(Some(vals_b)) => {
      let mut all_rejected = true
      for v in vals_b {
        let visiting : Map[String, Bool] = Map([])
        match validate_json_against_schema(v, ra, root_doc, visiting, 0) {
          Ok(false) => ()
          _ => {
            all_rejected = false
            break
          }
        }
      }
      if all_rejected {
        return true
      }
    }
    _ => ()
  }
  // 3. Structural object / combinator / bound checks
  let (oa, ob) = match (ra, rb) {
    (Object(ma), Object(mb)) => (ma, mb)
    _ => return false
  }
  // 3a. `$ref` with siblings & `allOf` decomposition:
  // If A = ref(T) ∧ S, A is disjoint from B whenever T is disjoint from B.
  match oa.get("$ref") {
    Some(String(ref_str)) =>
      match resolve_json_pointer(root_doc, ref_str) {
        Ok(target) =>
          if schemas_provably_disjoint(target, rb, root_doc, depth + 1) {
            return true
          }
        Err(_) => ()
      }
    _ => ()
  }
  match ob.get("$ref") {
    Some(String(ref_str)) =>
      match resolve_json_pointer(root_doc, ref_str) {
        Ok(target) =>
          if schemas_provably_disjoint(ra, target, root_doc, depth + 1) {
            return true
          }
        Err(_) => ()
      }
    _ => ()
  }
  match oa.get("allOf") {
    Some(Array(subs)) =>
      for sub in subs {
        if schemas_provably_disjoint(sub, rb, root_doc, depth + 1) {
          return true
        }
      }
    _ => ()
  }
  match ob.get("allOf") {
    Some(Array(subs)) =>
      for sub in subs {
        if schemas_provably_disjoint(ra, sub, root_doc, depth + 1) {
          return true
        }
      }
    _ => ()
  }
  // 3b. anyOf / oneOf decomposition: A is disjoint from (B1 | ... | Bk) if disjoint from every Bi
  match ob.get("anyOf") {
    Some(Array(subs)) if subs.length() > 0 => {
      let mut all_disjoint = true
      for sub in subs {
        if !schemas_provably_disjoint(ra, sub, root_doc, depth + 1) {
          all_disjoint = false
          break
        }
      }
      if all_disjoint {
        return true
      }
    }
    _ => ()
  }
  match ob.get("oneOf") {
    Some(Array(subs)) if subs.length() > 0 => {
      let mut all_disjoint = true
      for sub in subs {
        if !schemas_provably_disjoint(ra, sub, root_doc, depth + 1) {
          all_disjoint = false
          break
        }
      }
      if all_disjoint {
        return true
      }
    }
    _ => ()
  }
  match oa.get("anyOf") {
    Some(Array(subs)) if subs.length() > 0 => {
      let mut all_disjoint = true
      for sub in subs {
        if !schemas_provably_disjoint(sub, rb, root_doc, depth + 1) {
          all_disjoint = false
          break
        }
      }
      if all_disjoint {
        return true
      }
    }
    _ => ()
  }
  match oa.get("oneOf") {
    Some(Array(subs)) if subs.length() > 0 => {
      let mut all_disjoint = true
      for sub in subs {
        if !schemas_provably_disjoint(sub, rb, root_doc, depth + 1) {
          all_disjoint = false
          break
        }
      }
      if all_disjoint {
        return true
      }
    }
    _ => ()
  }
  // 3c. Disjoint integer intervals (when both restrict to integer)
  if mask_a == type_bit_int && mask_b == type_bit_int {
    match
      (
        extract_pure_int_interval(ra, root_doc),
        extract_pure_int_interval(rb, root_doc),
      ) {
      (Ok(Some((alo, ahi))), Ok(Some((blo, bhi)))) => {
        match (ahi, blo) {
          (Some(ah), Some(bl)) if ah < bl => return true
          _ => ()
        }
        match (bhi, alo) {
          (Some(bh), Some(al)) if bh < al => return true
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
      Some(am) if am < b_min => return true
      _ => ()
    }
    match b_max {
      Some(bm) if bm < a_min => return true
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
      Some(am) if am < b_min => return true
      _ => ()
    }
    match b_max {
      Some(bm) if bm < a_min => return true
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
    req_a.each(fn(k, _) {
      if !found_disjoint && req_b.contains(k) {
        match (props_a.get(k), props_b.get(k)) {
          (Some(pa), Some(pb)) =>
            if schemas_provably_disjoint(pa, pb, root_doc, depth + 1) {
              found_disjoint = true
            }
          _ => ()
        }
      }
    })
    if found_disjoint {
      return true
    }
    // Check required key in A forbidden by B (`additionalProperties: false` & key not in B.properties)
    match ob.get("additionalProperties") {
      Some(False) => {
        let mut forbidden = false
        req_a.each(fn(k, _) { if !props_b.contains(k) { forbidden = true } })
        if forbidden {
          return true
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
          return true
        }
      }
      _ => ()
    }
  }
  false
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
    match resolve_schema_node(v, self.root_doc, 16) {
      Ok(False) => ()
      Ok(_) => active.push(v)
      Err(e) => return Err(e)
    }
  }
  if active.length() == 0 {
    return Err(
      UnsupportedSchema("oneOf is unsatisfiable: all branches are false"),
    )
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
      if !schemas_provably_disjoint(active[i], active[j], self.root_doc, 0) {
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
