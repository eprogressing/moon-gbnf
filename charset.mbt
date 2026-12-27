///|
/// Maximum valid Unicode scalar value.
let max_unicode : Int32 = 0x10FFFF

///|
/// Surrogate range bounds (excluded from valid Unicode scalar values).
let surrogate_start : Int32 = 0xD800

///|
let surrogate_end : Int32 = 0xDFFF

///|
/// Return the full set of valid Unicode scalar value intervals.
pub fn all_unicode_ranges() -> Array[CharRange] {
  [
    { start: 0, end: surrogate_start - 1, },
    { start: surrogate_end + 1, end: max_unicode, },
  ]
}

///|
/// Sort and merge overlapping or adjacent character ranges into canonical form.
pub fn normalize_ranges(ranges : Array[CharRange]) -> Array[CharRange] {
  let valid : Array[CharRange] = []
  for r in ranges {
    let s = if r.start < 0 { 0 } else { r.start }
    let e = if r.end > max_unicode { max_unicode } else { r.end }
    if s <= e {
      valid.push({ start: s, end: e, })
    }
  }
  if valid.length() <= 1 {
    return valid
  }
  // Insertion sort (character classes are typically small; deterministic & zero-alloc).
  for i = 1; i < valid.length(); i = i + 1 {
    let key = valid[i]
    let mut j = i - 1
    while j >= 0 &&
          (
            valid[j].start > key.start ||
            (valid[j].start == key.start && valid[j].end > key.end)
          ) {
      valid[j + 1] = valid[j]
      j -= 1
    }
    valid[j + 1] = key
  }
  let merged : Array[CharRange] = [valid[0]]
  for i = 1; i < valid.length(); i = i + 1 {
    let cur = valid[i]
    let last_idx = merged.length() - 1
    let prev = merged[last_idx]
    if cur.start <= prev.end + 1 {
      let new_end = if cur.end > prev.end { cur.end } else { prev.end }
      merged[last_idx] = { start: prev.start, end: new_end, }
    } else {
      merged.push(cur)
    }
  }
  merged
}

///|
/// Subtract `excluded` intervals from a single interval `[lo, hi]`.
fn subtract_from_interval(
  lo : Int32,
  hi : Int32,
  excluded : Array[CharRange],
  out : Array[CharRange],
) -> Unit {
  let mut cursor = lo
  for r in excluded {
    if r.end < cursor {
      continue
    }
    if r.start > hi {
      break
    }
    if r.start > cursor {
      out.push({ start: cursor, end: r.start - 1, })
    }
    if r.end >= hi {
      return
    }
    cursor = r.end + 1
  }
  if cursor <= hi {
    out.push({ start: cursor, end: hi, })
  }
}

///|
/// Compute the complement of `ranges` within valid Unicode scalar values.
pub fn complement_ranges(ranges : Array[CharRange]) -> Array[CharRange] {
  let norm = normalize_ranges(ranges)
  let out : Array[CharRange] = []
  subtract_from_interval(0, surrogate_start - 1, norm, out)
  subtract_from_interval(surrogate_end + 1, max_unicode, norm, out)
  out
}

///|
/// Exclude invalid UTF-16 surrogate code points (`U+D800..U+DFFF`) from normalized ranges.
fn exclude_surrogates(ranges : Array[CharRange]) -> Array[CharRange] {
  let out : Array[CharRange] = []
  for r in ranges {
    if r.end < surrogate_start || r.start > surrogate_end {
      out.push(r)
    } else {
      if r.start < surrogate_start {
        out.push({ start: r.start, end: surrogate_start - 1, })
      }
      if r.end > surrogate_end {
        out.push({ start: surrogate_end + 1, end: r.end, })
      }
    }
  }
  out
}

///|
/// Resolve a raw `(ranges, negated)` character class into positive normalized intervals
/// strictly within valid Unicode scalar values (never admitting surrogates `U+D800..U+DFFF`).
pub fn resolve_char_class(
  ranges : Array[CharRange],
  negated : Bool,
) -> Array[CharRange] {
  if negated {
    complement_ranges(ranges)
  } else {
    exclude_surrogates(normalize_ranges(ranges))
  }
}

///|
/// Binary search check whether `cp` lies inside a normalized range list.
pub fn ranges_contains(ranges : Array[CharRange], cp : Int32) -> Bool {
  let mut lo : Int32 = 0
  let mut hi : Int32 = ranges.length() - 1
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    let r = ranges[mid]
    if cp < r.start {
      hi = mid - 1
    } else if cp > r.end {
      lo = mid + 1
    } else {
      return true
    }
  }
  false
}

///|
/// Compute the normalized union of two range arrays.
pub fn ranges_union(
  a : Array[CharRange],
  b : Array[CharRange],
) -> Array[CharRange] {
  let combined : Array[CharRange] = []
  for r in a {
    combined.push(r)
  }
  for r in b {
    combined.push(r)
  }
  normalize_ranges(combined)
}

///|
/// Compute the normalized intersection of two normalized range arrays.
pub fn ranges_intersect(
  a : Array[CharRange],
  b : Array[CharRange],
) -> Array[CharRange] {
  let na = normalize_ranges(a)
  let nb = normalize_ranges(b)
  let out : Array[CharRange] = []
  let mut i = 0
  let mut j = 0
  while i < na.length() && j < nb.length() {
    let lo = if na[i].start > nb[j].start { na[i].start } else { nb[j].start }
    let hi = if na[i].end < nb[j].end { na[i].end } else { nb[j].end }
    if lo <= hi {
      out.push({ start: lo, end: hi, })
    }
    if na[i].end < nb[j].end {
      i += 1
    } else {
      j += 1
    }
  }
  out
}
