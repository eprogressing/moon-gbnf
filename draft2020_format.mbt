///|
/// Return the exact count of Unicode scalar values (code points) in `s`.
fn unicode_codepoint_len(s : String) -> Int32 {
  let mut count = 0
  for _ in s {
    count += 1
  }
  count
}

///|
fn fmt_is_ascii_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn fmt_is_ascii_alpha(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

///|
fn fmt_is_ascii_alnum(c : Char) -> Bool {
  fmt_is_ascii_alpha(c) || fmt_is_ascii_digit(c)
}

///|
fn fmt_is_ascii_hex(c : Char) -> Bool {
  (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')
}

///|
fn fmt_parse_2digits(chars : Array[Char], idx : Int32) -> Int32? {
  if idx + 2 > chars.length() {
    return None
  }
  let c0 = chars[idx]
  let c1 = chars[idx + 1]
  if !fmt_is_ascii_digit(c0) || !fmt_is_ascii_digit(c1) {
    return None
  }
  Some((c0.to_int() - 48) * 10 + (c1.to_int() - 48))
}

///|
fn fmt_parse_4digits(chars : Array[Char], idx : Int32) -> Int32? {
  match (fmt_parse_2digits(chars, idx), fmt_parse_2digits(chars, idx + 2)) {
    (Some(hi), Some(lo)) => Some(hi * 100 + lo)
    _ => None
  }
}

///|
fn fmt_is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
fn fmt_days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if fmt_is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Validate RFC 3339 `full-date` in `chars[start .. start + 10]`.
fn fmt_check_full_date(chars : Array[Char], start : Int32) -> Bool {
  if start + 10 > chars.length() {
    return false
  }
  if chars[start + 4] != '-' || chars[start + 7] != '-' {
    return false
  }
  let year = match fmt_parse_4digits(chars, start) {
    Some(y) => y
    None => return false
  }
  let month = match fmt_parse_2digits(chars, start + 5) {
    Some(m) => m
    None => return false
  }
  let day = match fmt_parse_2digits(chars, start + 8) {
    Some(d) => d
    None => return false
  }
  if month < 1 || month > 12 {
    return false
  }
  let max_day = fmt_days_in_month(year, month)
  day >= 1 && day <= max_day
}

///|
fn fmt_is_valid_date(s : String) -> Bool {
  let chars = s.to_array()
  chars.length() == 10 && fmt_check_full_date(chars, 0)
}

///|
/// Shift a Gregorian calendar date `(year, month, day)` by `day_delta` (`-1`, `0`, or `+1`).
fn fmt_shift_date(
  year : Int32,
  month : Int32,
  day : Int32,
  day_delta : Int32,
) -> (Int32, Int32, Int32) {
  if day_delta == 0 {
    return (year, month, day)
  }
  if day_delta > 0 {
    let max_d = fmt_days_in_month(year, month)
    if day < max_d {
      (year, month, day + 1)
    } else if month < 12 {
      (year, month + 1, 1)
    } else {
      (year + 1, 1, 1)
    }
  } else if day > 1 {
    (year, month, day - 1)
  } else if month > 1 {
    let prev_m = month - 1
    (year, prev_m, fmt_days_in_month(year, prev_m))
  } else {
    (year - 1, 12, 31)
  }
}

///|
/// Validate RFC 3339 `full-time` in `chars[start .. chars.length()]`.
/// Returns `Some((is_leap_second, utc_day_delta))` on success, `None` if invalid.
fn fmt_parse_full_time_meta(
  chars : Array[Char],
  start : Int32,
) -> (Bool, Int32)? {
  let len = chars.length()
  if start + 9 > len {
    return None
  }
  if chars[start + 2] != ':' || chars[start + 5] != ':' {
    return None
  }
  let hour = match fmt_parse_2digits(chars, start) {
    Some(h) => h
    None => return None
  }
  let minute = match fmt_parse_2digits(chars, start + 3) {
    Some(m) => m
    None => return None
  }
  let second = match fmt_parse_2digits(chars, start + 6) {
    Some(sec) => sec
    None => return None
  }
  if hour < 0 ||
    hour > 23 ||
    minute < 0 ||
    minute > 59 ||
    second < 0 ||
    second > 60 {
    return None
  }
  let mut i = start + 8
  // Optional fractional seconds: "." 1*DIGIT
  if i < len && chars[i] == '.' {
    i += 1
    let frac_start = i
    while i < len && fmt_is_ascii_digit(chars[i]) {
      i += 1
    }
    if i == frac_start {
      return None
    }
  }
  if i >= len {
    return None
  }
  // Required time-offset: "Z" | "z" | ("+" | "-") HH ":" MM
  let offset_mins = if chars[i] == 'Z' || chars[i] == 'z' {
    if i + 1 != len {
      return None
    }
    0
  } else if chars[i] == '+' || chars[i] == '-' {
    let sign = if chars[i] == '+' { 1 } else { -1 }
    if i + 6 != len || chars[i + 3] != ':' {
      return None
    }
    let off_h = match fmt_parse_2digits(chars, i + 1) {
      Some(h) => h
      None => return None
    }
    let off_m = match fmt_parse_2digits(chars, i + 4) {
      Some(m) => m
      None => return None
    }
    if off_h < 0 || off_h > 23 || off_m < 0 || off_m > 59 {
      return None
    }
    sign * (off_h * 60 + off_m)
  } else {
    return None
  }
  let raw_utc_mins = hour * 60 + minute - offset_mins
  let day_delta = if raw_utc_mins < 0 {
    -1
  } else if raw_utc_mins >= 1440 {
    1
  } else {
    0
  }
  // Leap second 60 is valid ONLY when UTC-adjusted time is 23:59:60
  if second == 60 {
    let utc_mins = (raw_utc_mins % 1440 + 1440) % 1440
    if utc_mins != 23 * 60 + 59 {
      return None
    }
    return Some((true, day_delta))
  }
  Some((false, day_delta))
}

///|
fn fmt_is_valid_time(s : String) -> Bool {
  let chars = s.to_array()
  fmt_parse_full_time_meta(chars, 0) is Some(_)
}

///|
/// Official IERS / NIST UTC positive leap-second dates (1972-06-30 through 2016-12-31;
/// no positive leap seconds have been announced by IERS Bulletin C since 2016-12-31).
fn fmt_is_announced_utc_leap_second_date(
  year : Int32,
  month : Int32,
  day : Int32,
) -> Bool {
  if month == 6 && day == 30 {
    year == 1972 ||
    year == 1981 ||
    year == 1982 ||
    year == 1983 ||
    year == 1985 ||
    year == 1992 ||
    year == 1993 ||
    year == 1994 ||
    year == 1997 ||
    year == 2012 ||
    year == 2015
  } else if month == 12 && day == 31 {
    year == 1972 ||
    year == 1973 ||
    year == 1974 ||
    year == 1975 ||
    year == 1976 ||
    year == 1977 ||
    year == 1978 ||
    year == 1979 ||
    year == 1987 ||
    year == 1989 ||
    year == 1990 ||
    year == 1995 ||
    year == 1998 ||
    year == 2005 ||
    year == 2008 ||
    year == 2016
  } else {
    false
  }
}

///|
fn fmt_is_valid_date_time(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() < 20 {
    return false
  }
  if !fmt_check_full_date(chars, 0) {
    return false
  }
  if chars[10] != 'T' && chars[10] != 't' {
    return false
  }
  match fmt_parse_full_time_meta(chars, 11) {
    None => false
    Some((false, _)) => true
    Some((true, day_delta)) => {
      // RFC 3339 §5.7 / IERS Bulletin C: positive leap seconds occur only at
      // 23:59:60Z on officially announced UTC leap-second dates.
      let year = match fmt_parse_4digits(chars, 0) {
        Some(y) => y
        None => return false
      }
      let month = match fmt_parse_2digits(chars, 5) {
        Some(m) => m
        None => return false
      }
      let day = match fmt_parse_2digits(chars, 8) {
        Some(d) => d
        None => return false
      }
      let (uy, um, ud) = fmt_shift_date(year, month, day, day_delta)
      fmt_is_announced_utc_leap_second_date(uy, um, ud)
    }
  }
}

///|
fn fmt_read_digits(chars : Array[Char], start : Int32) -> Int32 {
  let mut i = start
  while i < chars.length() && fmt_is_ascii_digit(chars[i]) {
    i += 1
  }
  i
}

///|
/// Parse RFC 3339 Appendix A `dur-time` starting at `T`.
fn fmt_check_dur_time(chars : Array[Char], start : Int32) -> Bool {
  let len = chars.length()
  if start >= len || chars[start] != 'T' {
    return false
  }
  let mut i = start + 1
  let d1 = fmt_read_digits(chars, i)
  if d1 == i || d1 >= len {
    return false
  }
  match chars[d1] {
    'S' => d1 + 1 == len
    'M' => {
      i = d1 + 1
      if i == len {
        return true
      }
      let d2 = fmt_read_digits(chars, i)
      d2 > i && d2 + 1 == len && chars[d2] == 'S'
    }
    'H' => {
      i = d1 + 1
      if i == len {
        return true
      }
      let d2 = fmt_read_digits(chars, i)
      if d2 == i || d2 >= len || chars[d2] != 'M' {
        return false
      }
      i = d2 + 1
      if i == len {
        return true
      }
      let d3 = fmt_read_digits(chars, i)
      d3 > i && d3 + 1 == len && chars[d3] == 'S'
    }
    _ => false
  }
}

///|
/// Validate RFC 3339 Appendix A `duration`.
fn fmt_is_valid_duration(s : String) -> Bool {
  let chars = s.to_array()
  let len = chars.length()
  if len < 2 || chars[0] != 'P' {
    return false
  }
  if chars[1] == 'T' {
    return fmt_check_dur_time(chars, 1)
  }
  let d1 = fmt_read_digits(chars, 1)
  if d1 == 1 || d1 >= len {
    return false
  }
  match chars[d1] {
    'W' => d1 + 1 == len
    'D' => {
      let i = d1 + 1
      i == len || fmt_check_dur_time(chars, i)
    }
    'M' => {
      let mut i = d1 + 1
      if i == len {
        return true
      }
      if chars[i] == 'T' {
        return fmt_check_dur_time(chars, i)
      }
      let d2 = fmt_read_digits(chars, i)
      if d2 == i || d2 >= len || chars[d2] != 'D' {
        return false
      }
      i = d2 + 1
      i == len || fmt_check_dur_time(chars, i)
    }
    'Y' => {
      let mut i = d1 + 1
      if i == len {
        return true
      }
      if chars[i] == 'T' {
        return fmt_check_dur_time(chars, i)
      }
      let d2 = fmt_read_digits(chars, i)
      if d2 == i || d2 >= len || chars[d2] != 'M' {
        return false
      }
      i = d2 + 1
      if i == len {
        return true
      }
      if chars[i] == 'T' {
        return fmt_check_dur_time(chars, i)
      }
      let d3 = fmt_read_digits(chars, i)
      if d3 == i || d3 >= len || chars[d3] != 'D' {
        return false
      }
      i = d3 + 1
      i == len || fmt_check_dur_time(chars, i)
    }
    _ => false
  }
}

///|
/// Validate RFC 4122 UUID (`8-4-4-4-12` ASCII hex).
fn fmt_is_valid_uuid(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() != 36 {
    return false
  }
  for i = 0; i < 36; i = i + 1 {
    if i == 8 || i == 13 || i == 18 || i == 23 {
      if chars[i] != '-' {
        return false
      }
    } else if !fmt_is_ascii_hex(chars[i]) {
      return false
    }
  }
  true
}

///|
/// Validate IPv4 dotted-quad in `chars[start .. end]`.
fn fmt_check_ipv4_slice(
  chars : Array[Char],
  start : Int32,
  end : Int32,
  reject_leading_zero : Bool,
) -> Bool {
  let mut parts = 0
  let mut i = start
  while true {
    let part_start = i
    let mut val = 0
    while i < end && fmt_is_ascii_digit(chars[i]) {
      val = val * 10 + (chars[i].to_int() - 48)
      i += 1
      if i - part_start > 3 {
        return false
      }
    }
    let part_len = i - part_start
    if part_len == 0 || val > 255 {
      return false
    }
    if reject_leading_zero && part_len > 1 && chars[part_start] == '0' {
      return false
    }
    parts += 1
    if i == end {
      break
    }
    if chars[i] != '.' || parts >= 4 {
      return false
    }
    i += 1
  }
  parts == 4
}

///|
fn fmt_is_valid_ipv4(s : String) -> Bool {
  let chars = s.to_array()
  fmt_check_ipv4_slice(chars, 0, chars.length(), true)
}

///|
/// Validate RFC 4291 IPv6 address in `chars[start .. end]`.
fn fmt_check_ipv6_slice(
  chars : Array[Char],
  start : Int32,
  end : Int32,
) -> Bool {
  let len = end - start
  if len < 2 {
    return false
  }
  // Find `::` if present; reject `:::` or more than one `::`
  let mut dbl_idx = -1
  for i = start; i + 1 < end; i = i + 1 {
    if chars[i] == ':' && chars[i + 1] == ':' {
      if dbl_idx != -1 {
        return false
      }
      if i + 2 < end && chars[i + 2] == ':' {
        return false
      }
      dbl_idx = i
    }
  }
  // Reject leading single `:` or trailing single `:`
  if chars[start] == ':' && dbl_idx != start {
    return false
  }
  if chars[end - 1] == ':' && dbl_idx != end - 2 {
    return false
  }
  let count_groups = fn(
    seg_start : Int32,
    seg_end : Int32,
    allow_ipv4_tail : Bool,
  ) -> Int32? {
    if seg_start == seg_end {
      return Some(0)
    }
    let mut groups = 0
    let mut i = seg_start
    while true {
      let g_start = i
      while i < seg_end && chars[i] != ':' {
        i += 1
      }
      let g_end = i
      if g_end == g_start {
        return None
      }
      // Check if last group is embedded IPv4
      let mut has_dot = false
      for k = g_start; k < g_end; k = k + 1 {
        if chars[k] == '.' {
          has_dot = true
          break
        }
      }
      if has_dot {
        if !allow_ipv4_tail || g_end != seg_end {
          return None
        }
        if !fmt_check_ipv4_slice(chars, g_start, g_end, true) {
          return None
        }
        groups += 2
      } else {
        if g_end - g_start > 4 {
          return None
        }
        for k = g_start; k < g_end; k = k + 1 {
          if !fmt_is_ascii_hex(chars[k]) {
            return None
          }
        }
        groups += 1
      }
      if i == seg_end {
        break
      }
      i += 1
      if i == seg_end {
        return None
      }
    }
    Some(groups)
  }
  if dbl_idx == -1 {
    match count_groups(start, end, true) {
      Some(8) => true
      _ => false
    }
  } else {
    let left_n = match count_groups(start, dbl_idx, false) {
      Some(n) => n
      None => return false
    }
    let right_n = match count_groups(dbl_idx + 2, end, true) {
      Some(n) => n
      None => return false
    }
    left_n + right_n <= 7
  }
}

///|
fn fmt_is_valid_ipv6(s : String) -> Bool {
  let chars = s.to_array()
  fmt_check_ipv6_slice(chars, 0, chars.length())
}

// ============================================================================
// Punycode (RFC 3492) & IDNA2008 (RFC 5890-5893) for hostname & idn-hostname
// ============================================================================

///|
fn puny_adapt(delta_in : Int32, numpoints : Int32, firsttime : Bool) -> Int32 {
  let mut delta = if firsttime { delta_in / 700 } else { delta_in / 2 }
  delta = delta + delta / numpoints
  let mut k = 0
  while delta > 455 {
    delta = delta / 35
    k += 36
  }
  k + 36 * delta / (delta + 38)
}

///|
fn puny_decode_digit(cp : Int32) -> Int32? {
  if cp >= 0x61 && cp <= 0x7A {
    Some(cp - 0x61)
  } else if cp >= 0x41 && cp <= 0x5A {
    Some(cp - 0x41)
  } else if cp >= 0x30 && cp <= 0x39 {
    Some(cp - 0x30 + 26)
  } else {
    None
  }
}

///|
fn puny_encode_digit(d : Int32) -> Char {
  if d < 26 {
    Int32::unsafe_to_char(d + 0x61)
  } else {
    Int32::unsafe_to_char(d - 26 + 0x30)
  }
}

///|
/// Decode RFC 3492 Punycode body (after `xn--`) into Unicode code points.
fn puny_decode(body : Array[Int32]) -> Array[Int32]? {
  let out : Array[Int32] = []
  let len = body.length()
  let mut last_dash = -1
  for i = 0; i < len; i = i + 1 {
    if body[i] == 0x2D {
      last_dash = i
    }
  }
  let mut idx = 0
  if last_dash >= 0 {
    for i = 0; i < last_dash; i = i + 1 {
      let c = body[i]
      if c >= 0x80 {
        return None
      }
      // Lowercase ASCII basic code points per RFC 5891 section 5.3
      out.push(if c >= 0x41 && c <= 0x5A { c + 32 } else { c })
    }
    idx = last_dash + 1
  }
  let mut n = 128
  let mut i_acc = 0
  let mut bias = 72
  while idx < len {
    let oldi = i_acc
    let mut w = 1
    let mut k = 36
    while true {
      if idx >= len {
        return None
      }
      let digit = match puny_decode_digit(body[idx]) {
        Some(d) => d
        None => return None
      }
      idx += 1
      if digit > (0x3FFFFFFF - i_acc) / w {
        return None
      }
      i_acc = i_acc + digit * w
      let t = if k <= bias { 1 } else if k >= bias + 26 { 26 } else { k - bias }
      if digit < t {
        break
      }
      let factor = 36 - t
      if w > 0x3FFFFFFF / factor {
        return None
      }
      w = w * factor
      k += 36
    }
    let out_len_plus1 = out.length() + 1
    bias = puny_adapt(i_acc - oldi, out_len_plus1, oldi == 0)
    let div = i_acc / out_len_plus1
    if div > 0x10FFFF - n {
      return None
    }
    n = n + div
    i_acc = i_acc % out_len_plus1
    if n > 0x10FFFF || (n >= 0xD800 && n <= 0xDFFF) {
      return None
    }
    out.insert(i_acc, n)
    i_acc += 1
  }
  Some(out)
}

///|
/// Encode Unicode code points into RFC 3492 Punycode (lowercase, without `xn--`).
fn puny_encode(input : Array[Int32]) -> String? {
  let buf = StringBuilder()
  let mut basic_count = 0
  for cp in input {
    if cp < 0x80 {
      buf.write_char(Int32::unsafe_to_char(cp))
      basic_count += 1
    }
  }
  let mut h = basic_count
  let b = basic_count
  if b > 0 {
    buf.write_char('-')
  }
  let mut n = 128
  let mut delta = 0
  let mut bias = 72
  while h < input.length() {
    let mut m = 0x110000
    for cp in input {
      if cp >= n && cp < m {
        m = cp
      }
    }
    if m == 0x110000 {
      return None
    }
    if m - n > (0x3FFFFFFF - delta) / (h + 1) {
      return None
    }
    delta = delta + (m - n) * (h + 1)
    n = m
    for cp in input {
      if cp < n {
        delta += 1
        if delta > 0x3FFFFFFF {
          return None
        }
      } else if cp == n {
        let mut q = delta
        let mut k = 36
        while true {
          let t = if k <= bias {
            1
          } else if k >= bias + 26 {
            26
          } else {
            k - bias
          }
          if q < t {
            break
          }
          let digit = t + (q - t) % (36 - t)
          buf.write_char(puny_encode_digit(digit))
          q = (q - t) / (36 - t)
          k += 36
        }
        buf.write_char(puny_encode_digit(q))
        bias = puny_adapt(delta, h + 1, h == b)
        delta = 0
        h += 1
      }
    }
    delta += 1
    n += 1
  }
  Some(buf.to_string())
}

///|
fn idna_is_combining_mark(cp : Int32) -> Bool {
  (cp >= 0x0300 && cp <= 0x036F) ||
  (cp >= 0x0483 && cp <= 0x0489) ||
  (cp >= 0x0591 && cp <= 0x05BD) ||
  cp == 0x05BF ||
  (cp >= 0x05C1 && cp <= 0x05C2) ||
  (cp >= 0x05C4 && cp <= 0x05C5) ||
  cp == 0x05C7 ||
  (cp >= 0x0610 && cp <= 0x061A) ||
  (cp >= 0x064B && cp <= 0x065F) ||
  cp == 0x0670 ||
  (cp >= 0x06D6 && cp <= 0x06DC) ||
  (cp >= 0x06DF && cp <= 0x06E4) ||
  (cp >= 0x06E7 && cp <= 0x06E8) ||
  (cp >= 0x06EA && cp <= 0x06ED) ||
  (cp >= 0x0900 && cp <= 0x0903) ||
  (cp >= 0x093A && cp <= 0x094F) ||
  (cp >= 0x0951 && cp <= 0x0957) ||
  (cp >= 0x0962 && cp <= 0x0963) ||
  (cp >= 0x0981 && cp <= 0x0983) ||
  (cp >= 0x09BC && cp <= 0x09CD) ||
  (cp >= 0x1AB0 && cp <= 0x1AFF) ||
  (cp >= 0x1DC0 && cp <= 0x1DFF) ||
  (cp >= 0x20D0 && cp <= 0x20FF) ||
  (cp >= 0x302A && cp <= 0x302F) ||
  (cp >= 0xFE00 && cp <= 0xFE0F) ||
  (cp >= 0xFE20 && cp <= 0xFE2F)
}

///|
fn idna_is_virama(cp : Int32) -> Bool {
  cp == 0x094D ||
  cp == 0x09CD ||
  cp == 0x0A4D ||
  cp == 0x0ACD ||
  cp == 0x0B4D ||
  cp == 0x0BCD ||
  cp == 0x0C4D ||
  cp == 0x0CCD ||
  cp == 0x0D3B ||
  cp == 0x0D3C ||
  cp == 0x0D4D ||
  cp == 0x0DCA ||
  cp == 0x0E3A ||
  cp == 0x0F84 ||
  cp == 0x1039 ||
  cp == 0x103A ||
  cp == 0x1714 ||
  cp == 0x1734 ||
  cp == 0x17D2 ||
  cp == 0x1A60 ||
  cp == 0x1B44 ||
  cp == 0x1BAA ||
  cp == 0x1BAB ||
  cp == 0x1BF2 ||
  cp == 0x1BF3 ||
  cp == 0xA806 ||
  cp == 0xA8C4 ||
  cp == 0xA953 ||
  cp == 0xA9C0 ||
  cp == 0xAAF6 ||
  cp == 0xABED
}

///|
/// Arabic/Syriac joining type: 0=Other, 1=Transparent(T), 2=Right(R), 3=Dual(D), 4=Left(L).
fn idna_joining_type(cp : Int32) -> Int32 {
  if (cp >= 0x0610 && cp <= 0x061A) ||
    (cp >= 0x064B && cp <= 0x065F) ||
    cp == 0x0670 ||
    (cp >= 0x06D6 && cp <= 0x06DC) ||
    (cp >= 0x06DF && cp <= 0x06E4) ||
    (cp >= 0x06E7 && cp <= 0x06E8) ||
    (cp >= 0x06EA && cp <= 0x06ED) {
    return 1 // T
  }
  if (cp >= 0x0622 && cp <= 0x0625) ||
    cp == 0x0627 ||
    cp == 0x0629 ||
    (cp >= 0x062F && cp <= 0x0632) ||
    cp == 0x0648 ||
    (cp >= 0x0671 && cp <= 0x0673) ||
    (cp >= 0x0675 && cp <= 0x0677) ||
    (cp >= 0x0688 && cp <= 0x0699) ||
    cp == 0x06C0 ||
    (cp >= 0x06C3 && cp <= 0x06CB) ||
    cp == 0x06CD ||
    cp == 0x06CF ||
    (cp >= 0x06D2 && cp <= 0x06D3) ||
    cp == 0x06D5 {
    return 2 // R
  }
  if cp == 0x0620 ||
    cp == 0x0626 ||
    cp == 0x0628 ||
    (cp >= 0x062A && cp <= 0x062E) ||
    (cp >= 0x0633 && cp <= 0x063F) ||
    (cp >= 0x0641 && cp <= 0x0647) ||
    (cp >= 0x0649 && cp <= 0x064A) ||
    (cp >= 0x066E && cp <= 0x066F) ||
    (cp >= 0x0678 && cp <= 0x0687) ||
    (cp >= 0x069A && cp <= 0x06BF) ||
    (cp >= 0x06C1 && cp <= 0x06C2) ||
    cp == 0x06CC ||
    cp == 0x06CE ||
    (cp >= 0x06D0 && cp <= 0x06D1) {
    return 3 // D
  }
  0
}

///|
fn idna_is_greek(cp : Int32) -> Bool {
  (cp >= 0x0370 && cp <= 0x03FF) || (cp >= 0x1F00 && cp <= 0x1FFF)
}

///|
fn idna_is_hebrew(cp : Int32) -> Bool {
  cp >= 0x0590 && cp <= 0x05FF
}

///|
fn idna_is_cjk_or_kana(cp : Int32) -> Bool {
  cp != 0x30FB &&
  (
    (cp >= 0x3040 && cp <= 0x309F) ||
    (cp >= 0x30A0 && cp <= 0x30FF) ||
    (cp >= 0x3400 && cp <= 0x4DBF) ||
    (cp >= 0x4E00 && cp <= 0x9FFF) ||
    (cp >= 0x20000 && cp <= 0x2EBEF)
  )
}

///|
fn idna_is_disallowed(cp : Int32) -> Bool {
  // RFC 5892 Section 2.6 DISALLOWED exceptions
  if cp == 0x0640 ||
    cp == 0x07FA ||
    cp == 0x302E ||
    cp == 0x302F ||
    (cp >= 0x3031 && cp <= 0x3035) ||
    cp == 0x303B {
    return true
  }
  // ASCII: only lowercase a-z, 0-9, '-' allowed in U-labels
  if cp < 0x80 {
    return !((cp >= 0x61 && cp <= 0x7A) ||
      (cp >= 0x30 && cp <= 0x39) ||
      cp == 0x2D)
  }
  // RFC 5892 Section 2.6 PVALID exceptions
  if cp == 0x00DF ||
    cp == 0x03C2 ||
    cp == 0x0F0B ||
    cp == 0x3007 ||
    cp == 0x06FD ||
    cp == 0x06FE {
    return false
  }
  // CONTEXTJ / CONTEXTO allowed (context checked separately)
  if cp == 0x200C ||
    cp == 0x200D ||
    cp == 0x00B7 ||
    cp == 0x0375 ||
    cp == 0x05F3 ||
    cp == 0x05F4 ||
    cp == 0x30FB {
    return false
  }
  // General allowed non-ASCII: Letters, Marks, Decimal Digits
  if ecma_match_unicode_prop(Letter, cp) ||
    idna_is_combining_mark(cp) ||
    ecma_match_unicode_prop(DecimalDigit, cp) {
    return false
  }
  true
}

///|
/// Bidi class for RFC 5893:
/// 0=L, 1=R, 2=AL, 3=AN, 4=EN, 5=NSM, 6=ES/CS/ET/ON/BN
fn idna_bidi_class(cp : Int32) -> Int32 {
  if idna_is_combining_mark(cp) || cp == 0x200C || cp == 0x200D {
    return 5 // NSM / BN
  }
  if cp >= 0x0660 && cp <= 0x0669 {
    return 3 // AN
  }
  if (cp >= 0x0030 && cp <= 0x0039) || (cp >= 0x06F0 && cp <= 0x06F9) {
    return 4 // EN
  }
  if cp >= 0x0590 && cp <= 0x05FF {
    return 1 // R (Hebrew)
  }
  if (cp >= 0x0600 && cp <= 0x06FF) ||
    (cp >= 0x0750 && cp <= 0x077F) ||
    (cp >= 0x08A0 && cp <= 0x08FF) {
    return 2 // AL (Arabic)
  }
  if (cp >= 0x0700 && cp <= 0x074F) || (cp >= 0x0780 && cp <= 0x07FF) {
    return 2 // AL/R (Syriac/Thaana/NKo)
  }
  if cp == 0x2D || cp == 0x00B7 || cp == 0x0375 || cp == 0x30FB {
    return 6 // ES/ON
  }
  0 // L
}

///|
/// RFC 5893 Section 2 Bidi domain validation across all labels.
fn idna_check_bidi_domain(labels : Array[Array[Int32]]) -> Bool {
  let mut is_bidi = false
  for label in labels {
    for cp in label {
      let bc = idna_bidi_class(cp)
      if bc == 1 || bc == 2 || bc == 3 {
        is_bidi = true
        break
      }
    }
    if is_bidi {
      break
    }
  }
  if !is_bidi {
    return true
  }
  for label in labels {
    if label.length() == 0 {
      return false
    }
    let first_bc = idna_bidi_class(label[0])
    if first_bc != 0 && first_bc != 1 && first_bc != 2 {
      return false
    }
    if first_bc == 1 || first_bc == 2 {
      // RTL label
      let mut has_en = false
      let mut has_an = false
      for cp in label {
        let bc = idna_bidi_class(cp)
        if bc == 0 {
          return false
        }
        if bc == 4 {
          has_en = true
        }
        if bc == 3 {
          has_an = true
        }
      }
      if has_en && has_an {
        return false
      }
      let mut last_idx = label.length() - 1
      while last_idx > 0 && idna_bidi_class(label[last_idx]) == 5 {
        last_idx -= 1
      }
      let end_bc = idna_bidi_class(label[last_idx])
      if end_bc != 1 && end_bc != 2 && end_bc != 3 && end_bc != 4 {
        return false
      }
    } else {
      // LTR label
      for cp in label {
        let bc = idna_bidi_class(cp)
        if bc == 1 || bc == 2 || bc == 3 {
          return false
        }
      }
      let mut last_idx = label.length() - 1
      while last_idx > 0 && idna_bidi_class(label[last_idx]) == 5 {
        last_idx -= 1
      }
      let end_bc = idna_bidi_class(label[last_idx])
      if end_bc != 0 && end_bc != 4 {
        return false
      }
    }
  }
  true
}

///|
/// Validate a single U-label's code points per RFC 5891/5892 (hyphens, leading combining mark,
/// disallowed code points, CONTEXTJ/CONTEXTO).
fn idna_validate_ulabel_cps(cps : Array[Int32]) -> Bool {
  let len = cps.length()
  if len == 0 {
    return false
  }
  // Hyphen rules: cannot start or end with '-', cannot have '--' at positions 2..3
  if cps[0] == 0x2D || cps[len - 1] == 0x2D {
    return false
  }
  if len >= 4 && cps[2] == 0x2D && cps[3] == 0x2D {
    return false
  }
  // Cannot begin with a combining mark
  if idna_is_combining_mark(cps[0]) {
    return false
  }
  let mut has_arabic_indic = false
  let mut has_ext_arabic_indic = false
  let mut has_katakana_dot = false
  let mut has_cjk_kana = false
  for i = 0; i < len; i = i + 1 {
    let cp = cps[i]
    if idna_is_disallowed(cp) {
      return false
    }
    if cp >= 0x0660 && cp <= 0x0669 {
      has_arabic_indic = true
    } else if cp >= 0x06F0 && cp <= 0x06F9 {
      has_ext_arabic_indic = true
    }
    if idna_is_cjk_or_kana(cp) {
      has_cjk_kana = true
    }
    // CONTEXTO / CONTEXTJ checks
    if cp == 0x00B7 {
      // MIDDLE DOT must be surrounded by 'l'
      if i == 0 || i + 1 >= len || cps[i - 1] != 0x6C || cps[i + 1] != 0x6C {
        return false
      }
    } else if cp == 0x0375 {
      // GREEK KERAIA must be followed by Greek
      if i + 1 >= len || !idna_is_greek(cps[i + 1]) {
        return false
      }
    } else if cp == 0x05F3 || cp == 0x05F4 {
      // HEBREW GERESH / GERSHAYIM must be preceded by Hebrew
      if i == 0 || !idna_is_hebrew(cps[i - 1]) {
        return false
      }
    } else if cp == 0x30FB {
      has_katakana_dot = true
    } else if cp == 0x200D {
      // ZWJ must be preceded by Virama
      if i == 0 || !idna_is_virama(cps[i - 1]) {
        return false
      }
    } else if cp == 0x200C {
      // ZWNJ: preceded by Virama OR joining context (L|D) T* ZWNJ T* (R|D)
      let virama_ok = i > 0 && idna_is_virama(cps[i - 1])
      if !virama_ok {
        let mut li = i - 1
        while li >= 0 && idna_joining_type(cps[li]) == 1 {
          li -= 1
        }
        let left_ok = li >= 0 &&
          (idna_joining_type(cps[li]) == 4 || idna_joining_type(cps[li]) == 3)
        let mut ri = i + 1
        while ri < len && idna_joining_type(cps[ri]) == 1 {
          ri += 1
        }
        let right_ok = ri < len &&
          (idna_joining_type(cps[ri]) == 2 || idna_joining_type(cps[ri]) == 3)
        if !(left_ok && right_ok) {
          return false
        }
      }
    }
  }
  if has_arabic_indic && has_ext_arabic_indic {
    return false
  }
  if has_katakana_dot && !has_cjk_kana {
    return false
  }
  true
}

///|
/// Decode and validate an ASCII `xn--...` A-label, returning its decoded U-label code points.
fn idna_decode_and_validate_alabel(label_ascii : Array[Int32]) -> Array[Int32]? {
  let len = label_ascii.length()
  if len <= 4 || len > 63 {
    return None
  }
  let body : Array[Int32] = []
  let lower_body_buf = StringBuilder()
  for i = 4; i < len; i = i + 1 {
    let c = label_ascii[i]
    let lc = if c >= 0x41 && c <= 0x5A { c + 32 } else { c }
    body.push(lc)
    lower_body_buf.write_char(Int32::unsafe_to_char(lc))
  }
  let decoded = match puny_decode(body) {
    Some(cps) => cps
    None => return None
  }
  // Must contain at least one non-ASCII code point
  let mut has_non_ascii = false
  for cp in decoded {
    if cp >= 0x80 {
      has_non_ascii = true
      break
    }
  }
  if !has_non_ascii {
    return None
  }
  // Round-trip canonical Punycode check
  match puny_encode(decoded) {
    Some(reencoded) =>
      if reencoded != lower_body_buf.to_string() {
        return None
      }
    None => return None
  }
  // RFC 5891 §5.4: decoded A-label MUST be in Unicode Normalization Form C (NFC)
  if !idna_is_nfc(decoded) {
    return None
  }
  if !idna_validate_ulabel_cps(decoded) {
    return None
  }
  Some(decoded)
}

///|
/// Validate Draft 2020-12 `hostname` (RFC 1123 + RFC 5890/5891 A-label validation).
fn fmt_is_valid_hostname(s : String) -> Bool {
  let chars = s.to_array()
  let len = chars.length()
  if len == 0 || len > 253 {
    return false
  }
  let all_decoded : Array[Array[Int32]] = []
  let mut i = 0
  while true {
    let l_start = i
    while i < len && chars[i] != '.' {
      i += 1
    }
    let l_len = i - l_start
    if l_len == 0 || l_len > 63 {
      return false
    }
    if chars[l_start] == '-' || chars[i - 1] == '-' {
      return false
    }
    let ascii_cps : Array[Int32] = []
    for k = l_start; k < i; k = k + 1 {
      let c = chars[k]
      if !(fmt_is_ascii_alnum(c) || c == '-') {
        return false
      }
      let cp = c.to_int()
      ascii_cps.push(if cp >= 0x41 && cp <= 0x5A { cp + 32 } else { cp })
    }
    // Check A-label (`xn--` case-insensitive)
    if l_len >= 4 &&
      ascii_cps[0] == 0x78 &&
      ascii_cps[1] == 0x6E &&
      ascii_cps[2] == 0x2D &&
      ascii_cps[3] == 0x2D {
      match idna_decode_and_validate_alabel(ascii_cps) {
        Some(decoded) => all_decoded.push(decoded)
        None => return false
      }
    } else {
      all_decoded.push(ascii_cps)
    }
    if i == len {
      break
    }
    i += 1
    if i == len {
      return false // trailing dot
    }
  }
  idna_check_bidi_domain(all_decoded)
}

///|
fn idna_is_label_sep(c : Char) -> Bool {
  let cp = c.to_int()
  cp == 0x002E || cp == 0x3002 || cp == 0xFF0E || cp == 0xFF61
}

///|
/// Validate Draft 2020-12 `idn-hostname` (RFC 5890-5893 + UTS #46 mapping).
fn fmt_is_valid_idn_hostname(s : String) -> Bool {
  let chars = s.to_array()
  let len = chars.length()
  if len == 0 {
    return false
  }
  let all_decoded : Array[Array[Int32]] = []
  let mut total_alabel_len = 0
  let mut label_count = 0
  let mut i = 0
  while true {
    let l_start = i
    while i < len && !idna_is_label_sep(chars[i]) {
      i += 1
    }
    if i == l_start {
      return false
    }
    // Apply UTS #46 mapping for this label
    let mapped : Array[Int32] = []
    let mut has_non_ascii = false
    for k = l_start; k < i; k = k + 1 {
      let cp = chars[k].to_int()
      // Ignored code points in UTS #46 IdnaMappingTable
      if cp == 0x200B || cp == 0x00AD || cp == 0x2060 || cp == 0xFEFF {
        continue
      }
      // Fullwidth ASCII -> ASCII
      let mapped_cp = if cp >= 0xFF01 && cp <= 0xFF5E {
        cp - 0xFEE0
      } else {
        cp
      }
      // Lowercase ASCII A-Z
      let lower_cp = if mapped_cp >= 0x41 && mapped_cp <= 0x5A {
        mapped_cp + 32
      } else {
        mapped_cp
      }
      if lower_cp >= 0x80 {
        has_non_ascii = true
      }
      mapped.push(lower_cp)
    }
    if mapped.length() == 0 {
      return false
    }
    let alabel_len = if !has_non_ascii {
      let mlen = mapped.length()
      if mlen > 63 || mapped[0] == 0x2D || mapped[mlen - 1] == 0x2D {
        return false
      }
      for cp in mapped {
        if !((cp >= 0x61 && cp <= 0x7A) ||
          (cp >= 0x30 && cp <= 0x39) ||
          cp == 0x2D) {
          return false
        }
      }
      if mlen >= 4 &&
        mapped[0] == 0x78 &&
        mapped[1] == 0x6E &&
        mapped[2] == 0x2D &&
        mapped[3] == 0x2D {
        match idna_decode_and_validate_alabel(mapped) {
          Some(decoded) => all_decoded.push(decoded)
          None => return false
        }
      } else {
        all_decoded.push(mapped)
      }
      mlen
    } else {
      if !idna_validate_ulabel_cps(mapped) {
        return false
      }
      let encoded = match puny_encode(mapped) {
        Some(e) => e
        None => return false
      }
      let alen = 4 + encoded.length()
      if alen > 63 {
        return false
      }
      all_decoded.push(mapped)
      alen
    }
    if label_count > 0 {
      total_alabel_len += 1
    }
    total_alabel_len += alabel_len
    if total_alabel_len > 253 {
      return false
    }
    label_count += 1
    if i == len {
      break
    }
    i += 1
    if i == len {
      return false // trailing separator
    }
  }
  idna_check_bidi_domain(all_decoded)
}

// ============================================================================
// Email (RFC 5321 Mailbox) & IDN-Email (RFC 6531)
// ============================================================================

///|
fn fmt_is_atext(c : Char, allow_utf8 : Bool) -> Bool {
  let cp = c.to_int()
  if cp >= 0x80 {
    return allow_utf8
  }
  fmt_is_ascii_alnum(c) ||
  c == '!' ||
  c == '#' ||
  c == '$' ||
  c == '%' ||
  c == '&' ||
  c == '\'' ||
  c == '*' ||
  c == '+' ||
  c == '-' ||
  c == '/' ||
  c == '=' ||
  c == '?' ||
  c == '^' ||
  c == '_' ||
  c == '`' ||
  c == '{' ||
  c == '|' ||
  c == '}' ||
  c == '~'
}

///|
fn fmt_utf8_byte_len(chars : Array[Char], start : Int32, end : Int32) -> Int32 {
  let mut bytes = 0
  for i = start; i < end; i = i + 1 {
    let cp = chars[i].to_int()
    if cp <= 0x7F {
      bytes += 1
    } else if cp <= 0x7FF {
      bytes += 2
    } else if cp <= 0xFFFF {
      bytes += 3
    } else {
      bytes += 4
    }
  }
  bytes
}

///|
fn fmt_is_valid_email_domain(
  chars : Array[Char],
  start : Int32,
  end : Int32,
  allow_utf8 : Bool,
) -> Bool {
  let len = end - start
  if len == 0 {
    return false
  }
  // Address literal: `[IPv4]` or `[IPv6:...]`
  if chars[start] == '[' {
    if len < 3 || chars[end - 1] != ']' {
      return false
    }
    let inner_start = start + 1
    let inner_end = end - 1
    // Check case-insensitive "IPv6:" prefix
    if inner_end - inner_start >= 5 &&
      (chars[inner_start] == 'I' || chars[inner_start] == 'i') &&
      (chars[inner_start + 1] == 'P' || chars[inner_start + 1] == 'p') &&
      (chars[inner_start + 2] == 'V' || chars[inner_start + 2] == 'v') &&
      chars[inner_start + 3] == '6' &&
      chars[inner_start + 4] == ':' {
      return fmt_check_ipv6_slice(chars, inner_start + 5, inner_end)
    }
    return fmt_check_ipv4_slice(chars, inner_start, inner_end, true)
  }
  // Domain: sub-domain *("." sub-domain)
  if !allow_utf8 {
    if len > 253 {
      return false
    }
    let mut i = start
    while true {
      let l_start = i
      while i < end && chars[i] != '.' {
        i += 1
      }
      let l_len = i - l_start
      if l_len == 0 || l_len > 63 {
        return false
      }
      if chars[l_start] == '-' || chars[i - 1] == '-' {
        return false
      }
      for k = l_start; k < i; k = k + 1 {
        let c = chars[k]
        if !(fmt_is_ascii_alnum(c) || c == '-') {
          return false
        }
      }
      if i == end {
        break
      }
      i += 1
      if i == end {
        return false
      }
    }
    true
  } else {
    // IDN domain: split on '.' (RFC 5321/6531) and validate labels
    let buf = StringBuilder()
    for i = start; i < end; i = i + 1 {
      buf.write_char(chars[i])
    }
    let dom = buf.to_string()
    // Reject leading/trailing/double dots explicitly and validate with IDN hostname rules
    if chars[start] == '.' || chars[end - 1] == '.' {
      return false
    }
    fmt_is_valid_idn_hostname(dom)
  }
}

///|
/// Validate RFC 5321 `email` (when `allow_utf8 == false`) or RFC 6531 `idn-email`.
fn fmt_is_valid_email(s : String, allow_utf8 : Bool) -> Bool {
  let chars = s.to_array()
  let len = chars.length()
  if len < 3 {
    return false
  }
  let mut i = 0
  if chars[0] == '"' {
    // Quoted-string local-part
    i = 1
    let mut closed = false
    while i < len {
      let c = chars[i]
      let cp = c.to_int()
      if c == '"' {
        i += 1
        closed = true
        break
      } else if c == '\\' {
        i += 1
        if i >= len {
          return false
        }
        let esc_cp = chars[i].to_int()
        // quoted-pairSMTP = "\" %d32-126
        if esc_cp < 0x20 || esc_cp > 0x7E {
          return false
        }
        i += 1
      } else {
        // qtextSMTP = %d32-33 / %d35-91 / %d93-126 [ / UTF8-non-ascii ]
        let ok = if cp >= 0x80 {
          allow_utf8
        } else {
          cp >= 0x20 && cp <= 0x7E && cp != 0x22 && cp != 0x5C
        }
        if !ok {
          return false
        }
        i += 1
      }
    }
    if !closed || i >= len || chars[i] != '@' {
      return false
    }
  } else {
    // Dot-string local-part: Atom *("." Atom)
    while true {
      let atom_start = i
      while i < len && fmt_is_atext(chars[i], allow_utf8) {
        i += 1
      }
      if i == atom_start {
        return false
      }
      if i < len && chars[i] == '.' {
        i += 1
      } else {
        break
      }
    }
    if i >= len || chars[i] != '@' {
      return false
    }
  }
  // RFC 5321 section 4.5.3.1.1: local-part max 64 octets
  if fmt_utf8_byte_len(chars, 0, i) > 64 {
    return false
  }
  fmt_is_valid_email_domain(chars, i + 1, len, allow_utf8)
}

// ============================================================================
// URI / URI-Reference (RFC 3986) & IRI / IRI-Reference (RFC 3987) & URI-Template (RFC 6570)
// ============================================================================

///|
fn fmt_is_ucschar(cp : Int32) -> Bool {
  (cp >= 0xA0 && cp <= 0xD7FF) ||
  (cp >= 0xF900 && cp <= 0xFDCF) ||
  (cp >= 0xFDF0 && cp <= 0xFFEF) ||
  (cp >= 0x10000 && cp <= 0x1FFFD) ||
  (cp >= 0x20000 && cp <= 0x2FFFD) ||
  (cp >= 0x30000 && cp <= 0x3FFFD) ||
  (cp >= 0x40000 && cp <= 0x4FFFD) ||
  (cp >= 0x50000 && cp <= 0x5FFFD) ||
  (cp >= 0x60000 && cp <= 0x6FFFD) ||
  (cp >= 0x70000 && cp <= 0x7FFFD) ||
  (cp >= 0x80000 && cp <= 0x8FFFD) ||
  (cp >= 0x90000 && cp <= 0x9FFFD) ||
  (cp >= 0xA0000 && cp <= 0xAFFFD) ||
  (cp >= 0xB0000 && cp <= 0xBFFFD) ||
  (cp >= 0xC0000 && cp <= 0xCFFFD) ||
  (cp >= 0xD0000 && cp <= 0xDFFFD) ||
  (cp >= 0xE1000 && cp <= 0xEFFFD)
}

///|
fn fmt_is_iprivate(cp : Int32) -> Bool {
  (cp >= 0xE000 && cp <= 0xF8FF) ||
  (cp >= 0xF0000 && cp <= 0xFFFFD) ||
  (cp >= 0x100000 && cp <= 0x10FFFD)
}

///|
fn fmt_is_unreserved(c : Char, allow_iri : Bool) -> Bool {
  let cp = c.to_int()
  if cp >= 0x80 {
    return allow_iri && fmt_is_ucschar(cp)
  }
  fmt_is_ascii_alnum(c) || c == '-' || c == '.' || c == '_' || c == '~'
}

///|
fn fmt_is_sub_delim(c : Char) -> Bool {
  match c {
    '!' | '$' | '&' | '\'' | '(' | ')' | '*' | '+' | ',' | ';' | '=' => true
    _ => false
  }
}

///|
fn fmt_check_pct_encoded(chars : Array[Char], idx : Int32, end : Int32) -> Bool {
  idx + 2 < end &&
  fmt_is_ascii_hex(chars[idx + 1]) &&
  fmt_is_ascii_hex(chars[idx + 2])
}

///|
fn fmt_check_pchar_seq(
  chars : Array[Char],
  start : Int32,
  end : Int32,
  allow_iri : Bool,
  allow_slash : Bool,
  allow_colon : Bool,
  allow_at : Bool,
  allow_qmark : Bool,
  allow_iprivate : Bool,
) -> Bool {
  let mut i = start
  while i < end {
    let c = chars[i]
    if c == '%' {
      if !fmt_check_pct_encoded(chars, i, end) {
        return false
      }
      i += 3
    } else if fmt_is_unreserved(c, allow_iri) ||
      fmt_is_sub_delim(c) ||
      (allow_slash && c == '/') ||
      (allow_colon && c == ':') ||
      (allow_at && c == '@') ||
      (allow_qmark && c == '?') ||
      (allow_iprivate && allow_iri && fmt_is_iprivate(c.to_int())) {
      i += 1
    } else {
      return false
    }
  }
  true
}

///|
fn fmt_check_ipvfuture(chars : Array[Char], start : Int32, end : Int32) -> Bool {
  if start + 4 > end {
    return false
  }
  if chars[start] != 'v' && chars[start] != 'V' {
    return false
  }
  let mut i = start + 1
  let hex_start = i
  while i < end && fmt_is_ascii_hex(chars[i]) {
    i += 1
  }
  if i == hex_start || i >= end || chars[i] != '.' {
    return false
  }
  i += 1
  if i >= end {
    return false
  }
  while i < end {
    let c = chars[i]
    if fmt_is_unreserved(c, false) || fmt_is_sub_delim(c) || c == ':' {
      i += 1
    } else {
      return false
    }
  }
  true
}

///|
fn fmt_check_authority(
  chars : Array[Char],
  start : Int32,
  end : Int32,
  allow_iri : Bool,
) -> Bool {
  // Optional userinfo "@" (at most one "@")
  let mut at_idx = -1
  for i = start; i < end; i = i + 1 {
    if chars[i] == '@' {
      if at_idx != -1 {
        return false
      }
      at_idx = i
    }
  }
  let host_start = if at_idx != -1 {
    if !fmt_check_pchar_seq(
        chars, start, at_idx, allow_iri, false, true, false, false, false,
      ) {
      return false
    }
    at_idx + 1
  } else {
    start
  }
  if host_start == end {
    return true // empty host (reg-name may be empty)
  }
  if chars[host_start] == '[' {
    // IP-literal: "[" ( IPv6address / IPvFuture ) "]" [ ":" *DIGIT ]
    let mut close_idx = -1
    for i = host_start + 1; i < end; i = i + 1 {
      if chars[i] == ']' {
        close_idx = i
        break
      }
    }
    if close_idx == -1 {
      return false
    }
    let ip_ok = fmt_check_ipv6_slice(chars, host_start + 1, close_idx) ||
      fmt_check_ipvfuture(chars, host_start + 1, close_idx)
    if !ip_ok {
      return false
    }
    let after = close_idx + 1
    if after == end {
      return true
    }
    if chars[after] != ':' {
      return false
    }
    for k = after + 1; k < end; k = k + 1 {
      if !fmt_is_ascii_digit(chars[k]) {
        return false
      }
    }
    true
  } else {
    // reg-name / IPv4address followed by optional ":" *DIGIT
    let mut colon_idx = -1
    for i = host_start; i < end; i = i + 1 {
      if chars[i] == ':' {
        colon_idx = i
        break
      }
    }
    let host_end = if colon_idx != -1 {
      for k = colon_idx + 1; k < end; k = k + 1 {
        if !fmt_is_ascii_digit(chars[k]) {
          return false
        }
      }
      colon_idx
    } else {
      end
    }
    fmt_check_pchar_seq(
      chars, host_start, host_end, allow_iri, false, false, false, false, false,
    )
  }
}

///|
/// Validate RFC 3986 `uri`/`uri-reference` and RFC 3987 `iri`/`iri-reference`.
fn fmt_is_valid_uri(
  s : String,
  allow_relative : Bool,
  allow_iri : Bool,
) -> Bool {
  let chars = s.to_array()
  let len = chars.length()
  if len == 0 {
    return allow_relative
  }
  // Check for ASCII scheme ":" before any '/', '?', '#'
  let mut has_scheme = false
  let mut pos = 0
  if fmt_is_ascii_alpha(chars[0]) {
    let mut k = 1
    while k < len &&
          (
            fmt_is_ascii_alnum(chars[k]) ||
            chars[k] == '+' ||
            chars[k] == '-' ||
            chars[k] == '.'
          ) {
      k += 1
    }
    if k < len && chars[k] == ':' {
      has_scheme = true
      pos = k + 1
    }
  }
  if !has_scheme && !allow_relative {
    return false
  }
  // Split optional #fragment and ?query
  let mut frag_start = len
  for i = pos; i < len; i = i + 1 {
    if chars[i] == '#' {
      frag_start = i
      break
    }
  }
  let mut query_start = frag_start
  for i = pos; i < frag_start; i = i + 1 {
    if chars[i] == '?' {
      query_start = i
      break
    }
  }
  // Validate authority + path in chars[pos .. query_start]
  let path_end = query_start
  if pos + 1 < path_end && chars[pos] == '/' && chars[pos + 1] == '/' {
    let auth_start = pos + 2
    let mut auth_end = auth_start
    while auth_end < path_end && chars[auth_end] != '/' {
      auth_end += 1
    }
    if !fmt_check_authority(chars, auth_start, auth_end, allow_iri) {
      return false
    }
    // path-abempty
    if !fmt_check_pchar_seq(
        chars, auth_end, path_end, allow_iri, true, true, true, false, false,
      ) {
      return false
    }
  } else if pos < path_end {
    if chars[pos] == '/' {
      // path-absolute
      if !fmt_check_pchar_seq(
          chars, pos, path_end, allow_iri, true, true, true, false, false,
        ) {
        return false
      }
    } else if has_scheme {
      // path-rootless
      if !fmt_check_pchar_seq(
          chars, pos, path_end, allow_iri, true, true, true, false, false,
        ) {
        return false
      }
    } else {
      // path-noscheme: first segment MUST NOT contain ':'
      let mut seg1_end = pos
      while seg1_end < path_end && chars[seg1_end] != '/' {
        seg1_end += 1
      }
      if !fmt_check_pchar_seq(
          chars, pos, seg1_end, allow_iri, false, false, true, false, false,
        ) {
        return false
      }
      if !fmt_check_pchar_seq(
          chars, seg1_end, path_end, allow_iri, true, true, true, false, false,
        ) {
        return false
      }
    }
  }
  // Validate query (allows '/', '?', and iprivate for IRI)
  if query_start < frag_start {
    if !fmt_check_pchar_seq(
        chars,
        query_start + 1,
        frag_start,
        allow_iri,
        true,
        true,
        true,
        true,
        true,
      ) {
      return false
    }
  }
  // Validate fragment (allows '/', '?')
  if frag_start < len {
    if !fmt_check_pchar_seq(
        chars,
        frag_start + 1,
        len,
        allow_iri,
        true,
        true,
        true,
        true,
        false,
      ) {
      return false
    }
  }
  true
}

///|
fn fmt_is_uri_template_literal(cp : Int32) -> Bool {
  cp == 0x21 ||
  (cp >= 0x23 && cp <= 0x24) ||
  (cp >= 0x26 && cp <= 0x3B) ||
  cp == 0x3D ||
  (cp >= 0x3F && cp <= 0x5B) ||
  cp == 0x5D ||
  cp == 0x5F ||
  (cp >= 0x61 && cp <= 0x7A) ||
  cp == 0x7E ||
  fmt_is_ucschar(cp) ||
  fmt_is_iprivate(cp)
}

///|
fn fmt_check_uri_template_varspec(
  chars : Array[Char],
  start : Int32,
  end : Int32,
) -> Bool {
  if start >= end {
    return false
  }
  // varname = varchar *( ["."] varchar )
  let mut i = start
  let mut need_varchar = true
  let mut saw_any = false
  while i < end {
    let c = chars[i]
    if c == ':' || c == '*' {
      break
    } else if c == '.' {
      if need_varchar {
        return false
      }
      need_varchar = true
      i += 1
    } else if c == '%' {
      if !fmt_check_pct_encoded(chars, i, end) {
        return false
      }
      need_varchar = false
      saw_any = true
      i += 3
    } else if fmt_is_ascii_alnum(c) || c == '_' {
      need_varchar = false
      saw_any = true
      i += 1
    } else {
      return false
    }
  }
  if !saw_any || need_varchar {
    return false
  }
  if i == end {
    return true
  }
  if chars[i] == '*' {
    return i + 1 == end
  }
  if chars[i] == ':' {
    let num_start = i + 1
    let num_len = end - num_start
    if num_len < 1 || num_len > 4 {
      return false
    }
    if chars[num_start] < '1' || chars[num_start] > '9' {
      return false
    }
    for k = num_start + 1; k < end; k = k + 1 {
      if !fmt_is_ascii_digit(chars[k]) {
        return false
      }
    }
    return true
  }
  false
}

///|
/// Validate RFC 6570 `uri-template`.
fn fmt_is_valid_uri_template(s : String) -> Bool {
  let chars = s.to_array()
  let len = chars.length()
  let mut i = 0
  while i < len {
    let c = chars[i]
    if c == '}' {
      return false
    } else if c == '{' {
      i += 1
      let expr_start = i
      while i < len && chars[i] != '}' {
        if chars[i] == '{' {
          return false
        }
        i += 1
      }
      if i >= len || i == expr_start {
        return false
      }
      let expr_end = i
      i += 1 // consume '}'
      let mut cur = expr_start
      match chars[cur] {
        '+' | '#' | '.' | '/' | ';' | '?' | '&' => cur += 1
        _ => ()
      }
      if cur >= expr_end {
        return false
      }
      // variable-list = varspec *( "," varspec )
      while true {
        let v_start = cur
        while cur < expr_end && chars[cur] != ',' {
          cur += 1
        }
        if !fmt_check_uri_template_varspec(chars, v_start, cur) {
          return false
        }
        if cur == expr_end {
          break
        }
        cur += 1
        if cur == expr_end {
          return false // trailing comma
        }
      }
    } else if c == '%' {
      if !fmt_check_pct_encoded(chars, i, len) {
        return false
      }
      i += 3
    } else if fmt_is_uri_template_literal(c.to_int()) {
      i += 1
    } else {
      return false
    }
  }
  true
}

// ============================================================================
// JSON Pointer (RFC 6901) & Relative JSON Pointer
// ============================================================================

///|
fn fmt_check_json_pointer_slice(
  chars : Array[Char],
  start : Int32,
  end : Int32,
) -> Bool {
  if start == end {
    return true
  }
  if chars[start] != '/' {
    return false
  }
  let mut i = start + 1
  while i < end {
    if chars[i] == '~' {
      if i + 1 >= end || (chars[i + 1] != '0' && chars[i + 1] != '1') {
        return false
      }
      i += 2
    } else {
      i += 1
    }
  }
  true
}

///|
fn fmt_is_valid_json_pointer(s : String) -> Bool {
  let chars = s.to_array()
  fmt_check_json_pointer_slice(chars, 0, chars.length())
}

///|
fn fmt_is_valid_relative_json_pointer(s : String) -> Bool {
  let chars = s.to_array()
  let len = chars.length()
  if len == 0 {
    return false
  }
  let mut i = 0
  if chars[0] == '0' {
    i = 1
    if i < len && fmt_is_ascii_digit(chars[i]) {
      return false // leading zero followed by digit
    }
  } else if chars[0] >= '1' && chars[0] <= '9' {
    i = 1
    while i < len && fmt_is_ascii_digit(chars[i]) {
      i += 1
    }
  } else {
    return false
  }
  if i == len {
    return true
  }
  if chars[i] == '#' {
    return i + 1 == len
  }
  fmt_check_json_pointer_slice(chars, i, len)
}

///|
/// Return `true` iff `fmt` is one of the 19 built-in Draft 2020-12 format names.
fn is_known_draft2020_format(fmt : String) -> Bool {
  match fmt {
    "date"
    | "time"
    | "date-time"
    | "duration"
    | "uuid"
    | "email"
    | "idn-email"
    | "ipv4"
    | "ipv6"
    | "hostname"
    | "idn-hostname"
    | "uri"
    | "uri-reference"
    | "iri"
    | "iri-reference"
    | "uri-template"
    | "json-pointer"
    | "relative-json-pointer"
    | "regex" => true
    _ => false
  }
}

///|
/// Validate a string against a JSON Schema Draft 2020-12 `format` identifier.
/// Unknown format names return `true` (unknown-format rejection under the
/// Format-Assertion vocabulary is enforced directly by `Draft202012Validator`).
pub fn validate_format_value(fmt : String, s : String) -> Bool {
  match fmt {
    "date" => fmt_is_valid_date(s)
    "time" => fmt_is_valid_time(s)
    "date-time" => fmt_is_valid_date_time(s)
    "duration" => fmt_is_valid_duration(s)
    "uuid" => fmt_is_valid_uuid(s)
    "email" => fmt_is_valid_email(s, false)
    "idn-email" => fmt_is_valid_email(s, true)
    "ipv4" => fmt_is_valid_ipv4(s)
    "ipv6" => fmt_is_valid_ipv6(s)
    "hostname" => fmt_is_valid_hostname(s)
    "idn-hostname" => fmt_is_valid_idn_hostname(s)
    "uri" => fmt_is_valid_uri(s, false, false)
    "uri-reference" => fmt_is_valid_uri(s, true, false)
    "iri" => fmt_is_valid_uri(s, false, true)
    "iri-reference" => fmt_is_valid_uri(s, true, true)
    "uri-template" => fmt_is_valid_uri_template(s)
    "json-pointer" => fmt_is_valid_json_pointer(s)
    "relative-json-pointer" => fmt_is_valid_relative_json_pointer(s)
    "regex" => ecma_regex_is_valid(s)
    _ => true
  }
}
