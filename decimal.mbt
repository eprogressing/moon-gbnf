///|
/// Arbitrary-precision base-10 decimal number represented as `(-1)^neg * coeff * 10^exp10`.
/// Normalized invariant:
/// - If `coeff.is_zero()`, then `neg == false` and `exp10 == 0L`.
/// - Otherwise `coeff > 0` and `coeff` has no trailing base-10 zeros.
pub struct DecNum {
  neg : Bool
  coeff : @bigint.BigInt
  exp10 : Int64
}

///|
/// Exponent clamp limit so `exp10` differences never overflow `Int64`.
let dec_max_exp10 : Int64 = 1_000_000_000_000_000L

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
pub fn parse_dec_num(s : String) -> DecNum? {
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
  // Optional exponent part
  let mut raw_exp : Int64 = 0L
  if i < len && (chars[i] == 'e' || chars[i] == 'E') {
    i += 1
    let mut exp_neg = false
    if i < len && (chars[i] == '+' || chars[i] == '-') {
      exp_neg = chars[i] == '-'
      i += 1
    }
    let exp_start = i
    let mut exp_abs : Int64 = 0L
    while i < len {
      let c = chars[i]
      if c >= '0' && c <= '9' {
        let d = (c.to_int() - 48).to_int64()
        if exp_abs < dec_max_exp10 {
          exp_abs = exp_abs * 10L + d
          if exp_abs > dec_max_exp10 {
            exp_abs = dec_max_exp10
          }
        }
        i += 1
      } else {
        break
      }
    }
    if i == exp_start {
      return None
    }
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
    return Some({ neg: false, coeff: @bigint.BigInt::from_int(0), exp10: 0L, })
  }
  // Strip trailing zeros
  let mut last_nz = digits.length()
  let mut stripped_zeros : Int64 = 0L
  while last_nz > first_nz && digits[last_nz - 1] == 0 {
    last_nz -= 1
    stripped_zeros += 1L
  }
  let coeff = dec_bigint_from_digits(digits, first_nz, last_nz)
  let exp10 = raw_exp - frac_digits + stripped_zeros
  Some({ neg, coeff, exp10, })
}

///|
/// Construct a `DecNum` from a JSON number's `Double` value and optional exact text representation.
pub fn dec_from_json_number(n : Double, repr : String?) -> DecNum? {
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
pub fn DecNum::compare(self : DecNum, other : DecNum) -> Int32 {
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
  let mag1 = s1.length().to_int64() + self.exp10
  let mag2 = s2.length().to_int64() + other.exp10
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
pub fn DecNum::eq(self : DecNum, other : DecNum) -> Bool {
  self.neg == other.neg &&
  self.exp10 == other.exp10 &&
  self.coeff == other.coeff
}

///|
/// Return `true` iff this `DecNum` represents an exact mathematical integer.
pub fn DecNum::is_integer(self : DecNum) -> Bool {
  self.coeff.is_zero() || self.exp10 >= 0L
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
pub fn DecNum::is_multiple_of(self : DecNum, divisor : DecNum) -> Bool {
  if divisor.neg || divisor.coeff.is_zero() {
    return false
  }
  if self.coeff.is_zero() {
    return true
  }
  let diff = self.exp10 - divisor.exp10
  if diff < 0L {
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
  if twos.to_int64() > diff {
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
  let mut fives : Int64 = 0L
  while fives < diff && (rem % five).is_zero() {
    rem = rem / five
    fives += 1L
    if rem == one {
      return true
    }
  }
  rem == one
}

///|
/// Convert an exact integer `DecNum` into a 32-bit signed `Int` if it fits in range.
pub fn DecNum::to_int_exact(self : DecNum) -> Int32? {
  if !self.is_integer() {
    return None
  }
  if self.coeff.is_zero() {
    return Some(0)
  }
  if self.exp10 > 10L || self.coeff.bit_length() > 35 {
    return None
  }
  let mut val = self.coeff
  let ten = @bigint.BigInt::from_int(10)
  let mut e = self.exp10
  while e > 0L {
    val = val * ten
    e -= 1L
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
/// Parse a JSON document preserving exact raw numeric text in `Json::Number(_, repr=Some(...))`.
pub fn parse_json_exact(s : String) -> Result[Json, String] {
  let doc = @json.parse(s, preserve_number_repr=true) catch {
    e => return Err("\{e}")
  }
  Ok(doc)
}

///|
/// JSON Schema Draft 2020-12 structural equality (`Number` compared by exact decimal value,
/// `True != 1`, `False != 0`, `Object` key-order independent, `Array` order dependent).
pub fn json_deep_equal(a : Json, b : Json) -> Bool {
  match (a, b) {
    (Null, Null) => true
    (True, True) => true
    (False, False) => true
    (String(sa), String(sb)) => sa == sb
    (Number(na, repr=ra), Number(nb, repr=rb)) =>
      match (dec_from_json_number(na, ra), dec_from_json_number(nb, rb)) {
        (Some(da), Some(db)) => da.eq(db)
        _ => na == nb
      }
    (Array(aa), Array(ab)) => {
      if aa.length() != ab.length() {
        return false
      }
      for i = 0; i < aa.length(); i = i + 1 {
        if !json_deep_equal(aa[i], ab[i]) {
          return false
        }
      }
      true
    }
    (Object(ma), Object(mb)) => {
      if ma.length() != mb.length() {
        return false
      }
      for k, va in ma {
        match mb.get(k) {
          Some(vb) => if !json_deep_equal(va, vb) { return false }
          None => return false
        }
      }
      true
    }
    _ => false
  }
}
