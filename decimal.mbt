///|
/// Arbitrary-precision base-10 decimal number represented as `(-1)^neg * coeff * 10^exp10`.
/// Normalized invariant:
/// - If `coeff.is_zero()`, then `neg == false` and `exp10 == 0L`.
/// - Otherwise `coeff > 0` and `coeff` has no trailing base-10 zeros.
priv struct DecNum {
  neg : Bool
  coeff : @bigint.BigInt
  exp10 : @bigint.BigInt
}

///|
/// Build a `BigInt` from an array of ASCII digit characters in `[start, end)`.
/// Uses 9-digit decimal chunks and avoids deprecated `BigInt::from_string`.
fn dec_bigint_from_digits(
  digits : Array[Int32],
  start : Int32,
  end : Int32,
) -> @bigint.BigInt {
  let chunk_base = @bigint.BigInt::from_int(1_000_000_000)
  let mut acc = @bigint.BigInt::from_int(0)
  let mut i = start
  while i < end {
    let mut chunk = 0
    let mut mul = 1
    let mut count = 0
    while i < end && count < 9 {
      chunk = chunk * 10 + digits[i]
      mul = mul * 10
      i += 1
      count += 1
    }
    if count == 9 {
      acc = acc * chunk_base + @bigint.BigInt::from_int(chunk)
    } else {
      acc = acc * @bigint.BigInt::from_int(mul) +
        @bigint.BigInt::from_int(chunk)
    }
  }
  acc
}

///|
/// Parse any valid JSON decimal number string into a canonical `DecNum`.
fn parse_dec_num(s : String) -> DecNum? {
  let chars = s.to_array()
  let len = chars.length()
  if len == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if chars[i] == '-' {
    neg = true
    i += 1
    if i >= len {
      return None
    }
  }
  // Parse integer digits (at least 1 ASCII digit required)
  let digits : Array[Int32] = []
  let int_start = i
  while i < len {
    let c = chars[i]
    if c >= '0' && c <= '9' {
      digits.push(c.to_int() - 48)
      i += 1
    } else {
      break
    }
  }
  if i == int_start {
    return None
  }
  // Optional fractional part
  let mut frac_digits : Int64 = 0L
  if i < len && chars[i] == '.' {
    i += 1
    let frac_start = i
    while i < len {
      let c = chars[i]
      if c >= '0' && c <= '9' {
        digits.push(c.to_int() - 48)
        i += 1
        frac_digits += 1L
      } else {
        break
      }
    }
    if i == frac_start {
      return None
    }
  }
  // Optional exponent part (arbitrary precision BigInt, zero clamping)
  let mut raw_exp = @bigint.BigInt::from_int(0)
  if i < len && (chars[i] == 'e' || chars[i] == 'E') {
    i += 1
    let mut exp_neg = false
    if i < len && (chars[i] == '+' || chars[i] == '-') {
      exp_neg = chars[i] == '-'
      i += 1
    }
    let exp_digits : Array[Int32] = []
    while i < len {
      let c = chars[i]
      if c >= '0' && c <= '9' {
        exp_digits.push(c.to_int() - 48)
        i += 1
      } else {
        break
      }
    }
    if exp_digits.length() == 0 {
      return None
    }
    let exp_abs = dec_bigint_from_digits(exp_digits, 0, exp_digits.length())
    raw_exp = if exp_neg { -exp_abs } else { exp_abs }
  }
  if i != len {
    return None
  }
  // Strip leading zeros
  let mut first_nz = 0
  while first_nz < digits.length() && digits[first_nz] == 0 {
    first_nz += 1
  }
  if first_nz == digits.length() {
    let zero = @bigint.BigInt::from_int(0)
    return Some({ neg: false, coeff: zero, exp10: zero, })
  }
  // Strip trailing zeros
  let mut last_nz = digits.length()
  let mut stripped_zeros : Int64 = 0L
  while last_nz > first_nz && digits[last_nz - 1] == 0 {
    last_nz -= 1
    stripped_zeros += 1L
  }
  let coeff = dec_bigint_from_digits(digits, first_nz, last_nz)
  let exp10 = raw_exp -
    @bigint.BigInt::from_int64(frac_digits) +
    @bigint.BigInt::from_int64(stripped_zeros)
  Some({ neg, coeff, exp10, })
}

///|
/// Construct a `DecNum` from a JSON number's `Double` value and optional exact text representation.
fn dec_from_json_number(n : Double, repr : String?) -> DecNum? {
  match repr {
    Some(r) => parse_dec_num(r)
    None =>
      if n.is_nan() || n.is_inf() {
        None
      } else {
        parse_dec_num(n.to_string())
      }
  }
}

///|
/// Exact mathematical ordering of two `DecNum` values (`-1`, `0`, `1`).
/// Avoids huge `BigInt` shifts even when exponents differ by millions.
fn DecNum::compare(self : DecNum, other : DecNum) -> Int32 {
  let z1 = self.coeff.is_zero()
  let z2 = other.coeff.is_zero()
  if z1 && z2 {
    return 0
  }
  if z1 {
    return if other.neg { 1 } else { -1 }
  }
  if z2 {
    return if self.neg { -1 } else { 1 }
  }
  if self.neg != other.neg {
    return if self.neg { -1 } else { 1 }
  }
  let s1 = self.coeff.to_string()
  let s2 = other.coeff.to_string()
  let mag1 = @bigint.BigInt::from_int(s1.length()) + self.exp10
  let mag2 = @bigint.BigInt::from_int(s2.length()) + other.exp10
  let mag_cmp = if mag1 < mag2 {
    -1
  } else if mag1 > mag2 {
    1
  } else {
    // Same order of magnitude, and neither string has leading or trailing zeros:
    // exact magnitude order is lexicographical order of the normalized digit strings.
    let len1 = s1.length()
    let len2 = s2.length()
    let min_len = if len1 < len2 { len1 } else { len2 }
    let mut cmp = 0
    for i = 0; i < min_len; i = i + 1 {
      let c1 = s1.code_unit_at(i)
      let c2 = s2.code_unit_at(i)
      if c1 < c2 {
        cmp = -1
        break
      } else if c1 > c2 {
        cmp = 1
        break
      }
    }
    if cmp == 0 {
      if len1 < len2 {
        -1
      } else if len1 > len2 {
        1
      } else {
        0
      }
    } else {
      cmp
    }
  }
  if self.neg {
    -mag_cmp
  } else {
    mag_cmp
  }
}

///|
/// Exact numerical equality between two canonical `DecNum` values.
fn DecNum::eq(self : DecNum, other : DecNum) -> Bool {
  self.neg == other.neg &&
  self.exp10 == other.exp10 &&
  self.coeff == other.coeff
}

///|
/// Return `true` iff this `DecNum` represents an exact mathematical integer.
fn DecNum::is_integer(self : DecNum) -> Bool {
  self.coeff.is_zero() || self.exp10 >= @bigint.BigInt::from_int(0)
}

///|
/// Euclidean GCD on non-negative `BigInt` values.
fn bigint_gcd(a : @bigint.BigInt, b : @bigint.BigInt) -> @bigint.BigInt {
  let mut x = a
  let mut y = b
  while !y.is_zero() {
    let r = x % y
    x = y
    y = r
  }
  x
}

///|
/// Exact mathematical `multipleOf` test: `self / divisor` is an integer,
/// with `divisor > 0`. Runs in O(log(divisor)) with zero OOM risk even for `1e308 / 0.5`.
fn DecNum::is_multiple_of(self : DecNum, divisor : DecNum) -> Bool {
  if divisor.neg || divisor.coeff.is_zero() {
    return false
  }
  if self.coeff.is_zero() {
    return true
  }
  let zero = @bigint.BigInt::from_int(0)
  let diff = self.exp10 - divisor.exp10
  if diff < zero {
    return false
  }
  let g = bigint_gcd(self.coeff, divisor.coeff)
  let mut rem = divisor.coeff / g
  let one = @bigint.BigInt::from_int(1)
  if rem == one {
    return true
  }
  // Strip up to `diff` factors of 2
  let twos = rem.ctz()
  if @bigint.BigInt::from_int(twos) > diff {
    return false
  }
  if twos > 0 {
    rem = rem >> twos
  }
  if rem == one {
    return true
  }
  // Strip up to `diff` factors of 5
  let five = @bigint.BigInt::from_int(5)
  let mut fives = zero
  while fives < diff && (rem % five).is_zero() {
    rem = rem / five
    fives = fives + one
    if rem == one {
      return true
    }
  }
  rem == one
}

///|
/// Convert an exact integer `DecNum` into a 32-bit signed `Int` if it fits in range.
fn DecNum::to_int_exact(self : DecNum) -> Int32? {
  if !self.is_integer() {
    return None
  }
  if self.coeff.is_zero() {
    return Some(0)
  }
  if self.exp10 > @bigint.BigInt::from_int(10) || self.coeff.bit_length() > 35 {
    return None
  }
  let mut val = self.coeff
  let ten = @bigint.BigInt::from_int(10)
  let mut e = self.exp10.to_int()
  while e > 0 {
    val = val * ten
    e -= 1
  }
  let signed = if self.neg { -val } else { val }
  let min_i32 = @bigint.BigInt::from_int(-2147483648)
  let max_i32 = @bigint.BigInt::from_int(2147483647)
  if signed < min_i32 || signed > max_i32 {
    None
  } else {
    Some(signed.to_int())
  }
}

///|
/// Convert an arbitrary-precision `DecNum` into an exact inclusive `Int64` integer bound:
/// - `is_lower=true, exclusive=false`: `ceil(self)`
/// - `is_lower=true, exclusive=true`: `floor(self) + 1`
/// - `is_lower=false, exclusive=false`: `floor(self)`
/// - `is_lower=false, exclusive=true`: `ceil(self) - 1`
/// Returns `None` if the exact integer bound falls outside signed `Int64` range.
fn DecNum::to_int64_bound(
  self : DecNum,
  is_lower : Bool,
  exclusive : Bool,
) -> Int64? {
  let zero = @bigint.BigInt::from_int(0)
  let one = @bigint.BigInt::from_int(1)
  let min_i64 = @bigint.BigInt::from_int64(-9223372036854775808L)
  let max_i64 = @bigint.BigInt::from_int64(9223372036854775807L)

  let bound_big : @bigint.BigInt = if self.coeff.is_zero() {
    if exclusive {
      if is_lower {
        one
      } else {
        -one
      }
    } else {
      zero
    }
  } else if self.exp10 >= zero {
    // Exact integer value: reject huge exponents before expanding.
    if self.exp10 > @bigint.BigInt::from_int(20) || self.coeff.bit_length() > 70 {
      return None
    }
    let mut val = self.coeff
    let ten = @bigint.BigInt::from_int(10)
    let mut e = self.exp10.to_int()
    while e > 0 {
      val = val * ten
      e -= 1
    }
    let signed = if self.neg { -val } else { val }
    if exclusive {
      if is_lower {
        signed + one
      } else {
        signed - one
      }
    } else {
      signed
    }
  } else {
    // Strictly non-integer value (`exp10 < 0` and normalized `coeff` has no trailing zeros).
    // For any non-integer x: ceil(x) == floor(x) + 1, so inclusive and exclusive bounds coincide.
    let neg_exp = -self.exp10
    let s = self.coeff.to_string()
    let slen_big = @bigint.BigInt::from_int(s.length())
    let (fl, cl) = if slen_big <= neg_exp {
      // 0 < |x| < 1
      if self.neg {
        (-one, zero)
      } else {
        (zero, one)
      }
    } else {
      let split = (slen_big - neg_exp).to_int()
      if split > 22 {
        return None
      }
      let digits : Array[Int32] = []
      for i = 0; i < split; i = i + 1 {
        digits.push(s.code_unit_at(i).to_int() - 48)
      }
      let int_part = dec_bigint_from_digits(digits, 0, split)
      if self.neg {
        (-(int_part + one), -int_part)
      } else {
        (int_part, int_part + one)
      }
    }
    if is_lower {
      cl
    } else {
      fl
    }
  }

  if bound_big < min_i64 || bound_big > max_i64 {
    None
  } else {
    Some(bound_big.to_int64())
  }
}

///|
/// Parse a JSON document preserving exact raw numeric text in `Json::Number(_, repr=Some(...))`.
fn parse_json_exact(s : String) -> Result[Json, String] {
  let doc = @json.parse(s, preserve_number_repr=true) catch {
    e => return Err("\{e}")
  }
  Ok(doc)
}

///|
/// JSON Schema Draft 2020-12 structural equality (`Number` compared by exact decimal value,
/// `True != 1`, `False != 0`, `Object` key-order independent, `Array` order dependent).
/// Uses an explicit heap pair-stack (O(1) call stack even on deeply nested JSON values).
fn json_deep_equal(a : Json, b : Json) -> Bool {
  let work : Array[(Json, Json)] = [(a, b)]
  while work.length() > 0 {
    let (lhs, rhs) = match work.pop() {
      Some(pair) => pair
      None => break
    }
    match (lhs, rhs) {
      (Null, Null) | (True, True) | (False, False) => ()
      (String(sa), String(sb)) => if sa != sb { return false }
      (Number(na, repr=ra), Number(nb, repr=rb)) => {
        let eq = match
          (dec_from_json_number(na, ra), dec_from_json_number(nb, rb)) {
          (Some(da), Some(db)) => da.eq(db)
          _ => na == nb
        }
        if !eq {
          return false
        }
      }
      (Array(aa), Array(ab)) => {
        if aa.length() != ab.length() {
          return false
        }
        for i = 0; i < aa.length(); i = i + 1 {
          work.push((aa[i], ab[i]))
        }
      }
      (Object(ma), Object(mb)) => {
        if ma.length() != mb.length() {
          return false
        }
        for k, va in ma {
          match mb.get(k) {
            Some(vb) => work.push((va, vb))
            None => return false
          }
        }
      }
      _ => return false
    }
  }
  true
}

///|
/// Budgeted variant of `json_deep_equal` charging every compared JSON node pair
/// against `steps` (returning `Err(())` immediately if `steps.val > max_steps`).
fn json_deep_equal_budgeted(
  a : Json,
  b : Json,
  steps : Ref[Int32],
  max_steps : Int32,
) -> Result[Bool, Unit] {
  let work : Array[(Json, Json)] = [(a, b)]
  while work.length() > 0 {
    steps.val += 1
    if steps.val > max_steps {
      return Err(())
    }
    let (lhs, rhs) = match work.pop() {
      Some(pair) => pair
      None => break
    }
    match (lhs, rhs) {
      (Null, Null) | (True, True) | (False, False) => ()
      (String(sa), String(sb)) => if sa != sb { return Ok(false) }
      (Number(na, repr=ra), Number(nb, repr=rb)) => {
        let eq = match
          (dec_from_json_number(na, ra), dec_from_json_number(nb, rb)) {
          (Some(da), Some(db)) => da.eq(db)
          _ => na == nb
        }
        if !eq {
          return Ok(false)
        }
      }
      (Array(aa), Array(ab)) => {
        if aa.length() != ab.length() {
          return Ok(false)
        }
        for i = 0; i < aa.length(); i = i + 1 {
          work.push((aa[i], ab[i]))
        }
      }
      (Object(ma), Object(mb)) => {
        if ma.length() != mb.length() {
          return Ok(false)
        }
        for k, va in ma {
          match mb.get(k) {
            Some(vb) => work.push((va, vb))
            None => return Ok(false)
          }
        }
      }
      _ => return Ok(false)
    }
  }
  Ok(true)
}

///|
priv enum CanonKeyOp {
  VisitVal(Json)
  WriteRaw(String)
}

///|
/// Compute a bijective canonical string key for any `Json` value respecting exact
/// Draft 2020-12 equality (`1 == 1.0 == 1e0`, `-0 == 0.0`, `true != 1`, object keys
/// sorted lexicographically, array order preserved).
/// Uses an explicit heap stack (O(1) call stack) and charges `steps` per JSON node
/// when `max_steps > 0`.
fn json_canonical_key_impl(
  root : Json,
  steps : Ref[Int32],
  max_steps : Int32,
) -> Result[String, Unit] {
  let buf = StringBuilder()
  let ops : Array[CanonKeyOp] = [VisitVal(root)]
  while ops.length() > 0 {
    match ops.pop() {
      None => break
      Some(WriteRaw(s)) => buf.write_string(s)
      Some(VisitVal(val)) => {
        if max_steps > 0 {
          steps.val += 1
          if steps.val > max_steps {
            return Err(())
          }
        }
        match val {
          Null => buf.write_char('N')
          True => buf.write_char('T')
          False => buf.write_char('F')
          String(s) => {
            buf.write_string("S:")
            buf.write_string(Json::string(s).stringify())
          }
          Number(n, repr~) =>
            match dec_from_json_number(n, repr) {
              Some(d) => {
                buf.write_string("D:")
                if d.neg {
                  buf.write_char('-')
                }
                buf.write_string(d.coeff.to_string())
                buf.write_char('e')
                buf.write_string(d.exp10.to_string())
              }
              None => {
                buf.write_string("F:")
                buf.write_string(n.to_string())
              }
            }
          Array(arr) => {
            buf.write_string("A[")
            ops.push(WriteRaw("]"))
            for i = arr.length() - 1; i >= 0; i = i - 1 {
              ops.push(VisitVal(arr[i]))
              if i > 0 {
                ops.push(WriteRaw(","))
              }
            }
          }
          Object(obj) => {
            let keys : Array[String] = []
            for k, _ in obj {
              keys.push(k)
            }
            keys.sort()
            buf.write_string("O{")
            ops.push(WriteRaw("}"))
            for i = keys.length() - 1; i >= 0; i = i - 1 {
              let k = keys[i]
              match obj.get(k) {
                Some(v) => ops.push(VisitVal(v))
                None => ()
              }
              ops.push(WriteRaw("\{Json::string(k).stringify()}:"))
              if i > 0 {
                ops.push(WriteRaw(","))
              }
            }
          }
        }
      }
    }
  }
  Ok(buf.to_string())
}

///|
fn json_canonical_key_budgeted(
  root : Json,
  steps : Ref[Int32],
  max_steps : Int32,
) -> Result[String, Unit] {
  json_canonical_key_impl(root, steps, max_steps)
}

///|
fn json_canonical_key_unbounded(root : Json) -> String {
  let dummy : Ref[Int32] = { val: 0, }
  match json_canonical_key_impl(root, dummy, 0) {
    Ok(s) => s
    Err(_) => ""
  }
}
