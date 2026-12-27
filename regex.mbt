///|
/// Maximum quantifier repetition bound allowed to avoid exponential or unbounded unfolding.
let max_quantifier : Int32 = 1000

///|
/// Maximum parenthesized group nesting depth allowed by the regex parser.
let max_regex_depth : Int32 = 128

///|
/// Errors raised when parsing or compiling a regular expression pattern to GBNF.
#derive(Debug, Eq)
pub(all) enum RegexError {
  /// Construct is outside regular/CFG GBNF capabilities or configured limits.
  UnsupportedFeature(String)
  /// Pattern violates ECMA-262 / regex syntax rules.
  InvalidSyntax(String)
}

///|
/// Format regex-to-GBNF compilation errors.
pub impl Show for RegexError with fn output(self, logger) {
  match self {
    UnsupportedFeature(msg) =>
      logger.write_string("unsupported regex feature: \{msg}")
    InvalidSyntax(msg) => logger.write_string("invalid regex syntax: \{msg}")
  }
}

///|
priv enum RNode {
  REmpty
  RLit(Int32)
  RClass(Array[CharRange])
  RStartAnchor
  REndAnchor
  RSeq(Array[RNode])
  RAlt(Array[RNode])
  RRepeat(RNode, Int32, Int32?)
}

///|
priv enum ClassAtom {
  SingleCp(Int32)
  RangeSet(Array[CharRange])
}

///|
priv struct RegexParser {
  chars : Array[Char]
  mut pos : Int32
  mut depth : Int32
}

///|
fn RegexParser::new(pattern : String) -> RegexParser {
  let chars : Array[Char] = []
  for c in pattern {
    chars.push(c)
  }
  { chars, pos: 0, depth: 0, }
}

///|
fn RegexParser::peek(self : RegexParser) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn RegexParser::peek_at(self : RegexParser, delta : Int32) -> Char? {
  let idx = self.pos + delta
  if idx >= 0 && idx < self.chars.length() {
    Some(self.chars[idx])
  } else {
    None
  }
}

///|
fn RegexParser::advance(self : RegexParser) -> Char? {
  if self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    self.pos += 1
    Some(c)
  } else {
    None
  }
}

///|
fn regex_hex_val(c : Char) -> Int32? {
  if c >= '0' && c <= '9' {
    Some(c.to_int() - 48)
  } else if c >= 'a' && c <= 'f' {
    Some(c.to_int() - 87)
  } else if c >= 'A' && c <= 'F' {
    Some(c.to_int() - 55)
  } else {
    None
  }
}

///|
fn is_ascii_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn is_ascii_alpha_or_digit(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
}

///|
fn is_valid_gbnf_rule_name(name : String) -> Bool {
  if name.length() == 0 {
    return false
  }
  let mut first = true
  for c in name {
    let ok_start = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
    if first {
      if !ok_start {
        return false
      }
      first = false
    } else if !(ok_start || (c >= '0' && c <= '9') || c == '-') {
      return false
    }
  }
  true
}

///|
fn digit_ranges() -> Array[CharRange] {
  [{ start: 48, end: 57, }]
}

///|
fn word_ranges() -> Array[CharRange] {
  [
    { start: 48, end: 57, },
    { start: 65, end: 90, },
    { start: 95, end: 95, },
    { start: 97, end: 122, },
  ]
}

///|
fn space_ranges() -> Array[CharRange] {
  [
    { start: 0x09, end: 0x0D, },
    { start: 0x20, end: 0x20, },
    { start: 0xA0, end: 0xA0, },
    { start: 0x1680, end: 0x1680, },
    { start: 0x2000, end: 0x200A, },
    { start: 0x2028, end: 0x2029, },
    { start: 0x202F, end: 0x202F, },
    { start: 0x205F, end: 0x205F, },
    { start: 0x3000, end: 0x3000, },
    { start: 0xFEFF, end: 0xFEFF, },
  ]
}

///|
fn dot_ranges() -> Array[CharRange] {
  complement_ranges([
    { start: 0x0A, end: 0x0A, },
    { start: 0x0D, end: 0x0D, },
    { start: 0x2028, end: 0x2029, },
  ])
}

///|
fn shorthand_ranges(c : Char) -> Array[CharRange]? {
  match c {
    'd' => Some(digit_ranges())
    'D' => Some(complement_ranges(digit_ranges()))
    'w' => Some(word_ranges())
    'W' => Some(complement_ranges(word_ranges()))
    's' => Some(space_ranges())
    'S' => Some(complement_ranges(space_ranges()))
    _ => None
  }
}

///|
fn RegexParser::read_fixed_hex(self : RegexParser, digits : Int32) -> Int32? {
  let saved = self.pos
  let mut val : Int32 = 0
  for i = 0; i < digits; i = i + 1 {
    match self.advance() {
      Some(c) =>
        match regex_hex_val(c) {
          Some(d) => val = (val << 4) | d
          None => {
            self.pos = saved
            return None
          }
        }
      None => {
        self.pos = saved
        return None
      }
    }
  }
  Some(val)
}

///|
fn RegexParser::read_unicode_escape(
  self : RegexParser,
) -> Result[Int32, RegexError] {
  match self.peek() {
    Some('{') => {
      let _ = self.advance()
      let mut val : Int32 = 0
      let mut count = 0
      while true {
        match self.advance() {
          Some('}') => break
          Some(c) =>
            match regex_hex_val(c) {
              Some(d) => {
                count += 1
                val = (val << 4) | d
                if val > 0x10FFFF {
                  return Err(
                    InvalidSyntax("Unicode code point escape exceeds 0x10FFFF"),
                  )
                }
              }
              None =>
                return Err(
                  InvalidSyntax("Invalid hex digit in \\u{...} escape"),
                )
            }
          None =>
            return Err(InvalidSyntax("Unterminated \\u{...} Unicode escape"))
        }
      }
      if count == 0 {
        return Err(InvalidSyntax("Empty \\u{} Unicode escape"))
      }
      if val > 0x10FFFF {
        return Err(InvalidSyntax("Unicode code point escape exceeds 0x10FFFF"))
      }
      if val >= 0xD800 && val <= 0xDFFF {
        return Err(InvalidSyntax("Lone UTF-16 surrogate escape is not allowed"))
      }
      Ok(val)
    }
    _ =>
      match self.read_fixed_hex(4) {
        Some(hi) =>
          if hi >= 0xD800 && hi <= 0xDBFF {
            // Try UTF-16 surrogate pair \uD800..\uDBFF + \uDC00..\uDFFF
            if self.peek() == Some('\\') && self.peek_at(1) == Some('u') {
              let saved = self.pos
              let _ = self.advance()
              let _ = self.advance()
              match self.read_fixed_hex(4) {
                Some(lo) if lo >= 0xDC00 && lo <= 0xDFFF => {
                  let combined = 0x10000 + ((hi - 0xD800) << 10) + (lo - 0xDC00)
                  Ok(combined)
                }
                _ => {
                  self.pos = saved
                  Err(
                    InvalidSyntax("Lone UTF-16 surrogate escape is not allowed"),
                  )
                }
              }
            } else {
              Err(InvalidSyntax("Lone UTF-16 surrogate escape is not allowed"))
            }
          } else if hi >= 0xDC00 && hi <= 0xDFFF {
            Err(InvalidSyntax("Lone UTF-16 surrogate escape is not allowed"))
          } else {
            Ok(hi)
          }
        None => Err(InvalidSyntax("Invalid \\uHHHH Unicode escape"))
      }
  }
}

///|
fn RegexParser::read_common_escape_cp(
  self : RegexParser,
  c : Char,
) -> Result[Int32, RegexError] {
  match c {
    'n' => Ok(0x0A)
    'r' => Ok(0x0D)
    't' => Ok(0x09)
    'f' => Ok(0x0C)
    'v' => Ok(0x0B)
    '0' =>
      match self.peek() {
        Some(next) if is_ascii_digit(next) =>
          Err(UnsupportedFeature("Legacy octal escapes are not supported"))
        _ => Ok(0)
      }
    '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' =>
      Err(UnsupportedFeature("Backreferences (\\1..\\9) are not supported"))
    'k' =>
      Err(
        UnsupportedFeature("Named backreferences (\\k<...>) are not supported"),
      )
    'p' | 'P' =>
      Err(
        UnsupportedFeature(
          "Unicode property escapes (\\p{...}, \\P{...}) are not supported",
        ),
      )
    'c' =>
      match self.advance() {
        Some(ctrl) if (ctrl >= 'a' && ctrl <= 'z') ||
          (ctrl >= 'A' && ctrl <= 'Z') => Ok(ctrl.to_int() % 32)
        _ => Err(InvalidSyntax("Invalid control escape \\c"))
      }
    'x' =>
      match self.read_fixed_hex(2) {
        Some(val) => Ok(val)
        None => Err(InvalidSyntax("Invalid \\xHH hexadecimal escape"))
      }
    'u' => self.read_unicode_escape()
    _ =>
      if is_ascii_alpha_or_digit(c) {
        Err(InvalidSyntax("Invalid escape sequence '\\\{c}'"))
      } else {
        Ok(c.to_int())
      }
  }
}

///|
fn RegexParser::parse_escape_outside(
  self : RegexParser,
) -> Result[RNode, RegexError] {
  let c = match self.advance() {
    Some(ch) => ch
    None => return Err(InvalidSyntax("Trailing backslash in regex"))
  }
  match shorthand_ranges(c) {
    Some(rs) => return Ok(RClass(rs))
    None => ()
  }
  match c {
    'b' | 'B' =>
      Err(
        UnsupportedFeature(
          "Word boundary assertions (\\b, \\B) are not supported",
        ),
      )
    'A' | 'Z' | 'z' | 'G' =>
      Err(
        UnsupportedFeature("Non-ECMA anchor escape '\\\{c}' is not supported"),
      )
    _ =>
      match self.read_common_escape_cp(c) {
        Ok(cp) => Ok(RLit(cp))
        Err(e) => Err(e)
      }
  }
}

///|
fn RegexParser::read_class_atom(
  self : RegexParser,
) -> Result[ClassAtom, RegexError] {
  let c = match self.advance() {
    Some(ch) => ch
    None => return Err(InvalidSyntax("Unterminated character class"))
  }
  if c != '\\' {
    return Ok(SingleCp(c.to_int()))
  }
  let esc = match self.advance() {
    Some(ch) => ch
    None => return Err(InvalidSyntax("Unterminated character class"))
  }
  match shorthand_ranges(esc) {
    Some(rs) => return Ok(RangeSet(rs))
    None => ()
  }
  match esc {
    'b' => Ok(SingleCp(0x08))
    'B' => Err(InvalidSyntax("Invalid escape '\\B' inside character class"))
    _ =>
      match self.read_common_escape_cp(esc) {
        Ok(cp) => Ok(SingleCp(cp))
        Err(e) => Err(e)
      }
  }
}

///|
fn RegexParser::parse_char_class(
  self : RegexParser,
) -> Result[RNode, RegexError] {
  let negated = match self.peek() {
    Some('^') => {
      let _ = self.advance()
      true
    }
    _ => false
  }
  if self.peek() == Some(']') {
    let _ = self.advance()
    if negated {
      return Ok(RClass(all_unicode_ranges()))
    } else {
      return Err(InvalidSyntax("Empty character class '[]'"))
    }
  }
  let ranges : Array[CharRange] = []
  while true {
    match self.peek() {
      None => return Err(InvalidSyntax("Unterminated character class"))
      Some(']') => {
        let _ = self.advance()
        break
      }
      _ => ()
    }
    let first = match self.read_class_atom() {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    if self.peek() == Some('-') && self.peek_at(1) != Some(']') {
      // If at end of input right after '-', read_class_atom below reports unterminated
      let _ = self.advance()
      let start_cp = match first {
        SingleCp(cp) => cp
        RangeSet(_) =>
          return Err(
            InvalidSyntax("Character class range cannot start with shorthand"),
          )
      }
      let second = match self.read_class_atom() {
        Ok(a) => a
        Err(e) => return Err(e)
      }
      let end_cp = match second {
        SingleCp(cp) => cp
        RangeSet(_) =>
          return Err(
            InvalidSyntax("Character class range cannot end with shorthand"),
          )
      }
      if end_cp < start_cp {
        return Err(
          InvalidSyntax(
            "Invalid character range: end code point precedes start",
          ),
        )
      }
      ranges.push({ start: start_cp, end: end_cp, })
    } else {
      match first {
        SingleCp(cp) => ranges.push({ start: cp, end: cp, })
        RangeSet(rs) =>
          for r in rs {
            ranges.push(r)
          }
      }
    }
  }
  let resolved = if negated {
    resolve_char_class(ranges, true)
  } else {
    ranges_intersect(resolve_char_class(ranges, false), all_unicode_ranges())
  }
  if resolved.length() == 0 {
    return Err(UnsupportedFeature("Character class matches no characters"))
  }
  Ok(RClass(resolved))
}

///|
fn RegexParser::read_quant_uint(
  self : RegexParser,
) -> Result[Int32, RegexError] {
  let mut has_digit = false
  let mut val : Int32 = 0
  while true {
    match self.peek() {
      Some(c) if is_ascii_digit(c) => {
        has_digit = true
        let _ = self.advance()
        let d = c.to_int() - 48
        if val > 1000000 {
          return Err(InvalidSyntax("Quantifier bound overflow"))
        }
        val = val * 10 + d
        if val > 1000000 {
          return Err(InvalidSyntax("Quantifier bound overflow"))
        }
      }
      _ => break
    }
  }
  if !has_digit {
    return Err(
      InvalidSyntax(
        "Invalid or unclosed '{' quantifier; escape literal braces as '\\{'",
      ),
    )
  }
  Ok(val)
}

///|
fn RegexParser::parse_brace_quant(
  self : RegexParser,
) -> Result[(Int32, Int32?), RegexError] {
  // Consumes '{' ... '}'
  let _ = self.advance()
  let min_v = match self.read_quant_uint() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let max_v : Int32? = match self.advance() {
    Some('}') => Some(min_v)
    Some(',') =>
      match self.peek() {
        Some('}') => {
          let _ = self.advance()
          None
        }
        Some(_) => {
          let mx = match self.read_quant_uint() {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          match self.advance() {
            Some('}') => Some(mx)
            _ =>
              return Err(
                InvalidSyntax(
                  "Invalid or unclosed '{' quantifier; escape literal braces as '\\{'",
                ),
              )
          }
        }
        None =>
          return Err(
            InvalidSyntax(
              "Invalid or unclosed '{' quantifier; escape literal braces as '\\{'",
            ),
          )
      }
    _ =>
      return Err(
        InvalidSyntax(
          "Invalid or unclosed '{' quantifier; escape literal braces as '\\{'",
        ),
      )
  }
  match max_v {
    Some(mx) if mx < min_v =>
      return Err(InvalidSyntax("Quantifier max cannot be smaller than min"))
    _ => ()
  }
  if min_v > max_quantifier {
    return Err(
      UnsupportedFeature(
        "Quantifier bound exceeds maximum supported limit (1000)",
      ),
    )
  }
  match max_v {
    Some(mx) if mx > max_quantifier =>
      return Err(
        UnsupportedFeature(
          "Quantifier bound exceeds maximum supported limit (1000)",
        ),
      )
    _ => ()
  }
  Ok((min_v, max_v))
}

///|
fn RegexParser::parse_group(self : RegexParser) -> Result[RNode, RegexError] {
  if self.depth >= max_regex_depth {
    return Err(UnsupportedFeature("Regex nesting depth exceeds maximum limit"))
  }
  self.depth += 1
  if self.peek() == Some('?') {
    let _ = self.advance()
    match self.peek() {
      Some(':') => {
        let _ = self.advance()
        let inner = match self.parse_alt() {
          Ok(n) => n
          Err(e) => return Err(e)
        }
        if self.advance() != Some(')') {
          return Err(InvalidSyntax("Unclosed '(' in regex"))
        }
        self.depth -= 1
        return Ok(inner)
      }
      Some('=') | Some('!') =>
        return Err(
          UnsupportedFeature(
            "Lookaround assertions (?=..., ?!..., ?<=..., ?<!...) are not supported",
          ),
        )
      Some('>') =>
        return Err(
          UnsupportedFeature("Atomic groups (?>...) are not supported"),
        )
      Some('<') =>
        match self.peek_at(1) {
          Some('=') | Some('!') =>
            return Err(
              UnsupportedFeature(
                "Lookaround assertions (?=..., ?!..., ?<=..., ?<!...) are not supported",
              ),
            )
          _ =>
            return Err(
              UnsupportedFeature(
                "Named capturing groups (?<name>...) are not supported",
              ),
            )
        }
      _ =>
        return Err(
          UnsupportedFeature(
            "Inline flags or extended group syntax (?...) is not supported",
          ),
        )
    }
  }
  let inner = match self.parse_alt() {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  if self.advance() != Some(')') {
    return Err(InvalidSyntax("Unclosed '(' in regex"))
  }
  self.depth -= 1
  Ok(inner)
}

///|
fn RegexParser::parse_atom(self : RegexParser) -> Result[RNode, RegexError] {
  match self.peek() {
    None | Some('|') | Some(')') => Err(InvalidSyntax("Unexpected end of atom"))
    Some('*') | Some('+') | Some('?') | Some('{') =>
      Err(InvalidSyntax("Quantifier has nothing to repeat"))
    Some('^') => {
      let _ = self.advance()
      Ok(RStartAnchor)
    }
    Some('$') => {
      let _ = self.advance()
      Ok(REndAnchor)
    }
    Some('.') => {
      let _ = self.advance()
      Ok(RClass(dot_ranges()))
    }
    Some('(') => {
      let _ = self.advance()
      self.parse_group()
    }
    Some('[') => {
      let _ = self.advance()
      self.parse_char_class()
    }
    Some('\\') => {
      let _ = self.advance()
      self.parse_escape_outside()
    }
    Some(c) => {
      let _ = self.advance()
      Ok(RLit(c.to_int()))
    }
  }
}

///|
fn RegexParser::parse_quantified(
  self : RegexParser,
) -> Result[RNode, RegexError] {
  let atom = match self.parse_atom() {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let quant : (Int32, Int32?)? = match self.peek() {
    Some('*') => {
      let _ = self.advance()
      Some((0, None))
    }
    Some('+') => {
      let _ = self.advance()
      Some((1, None))
    }
    Some('?') => {
      let _ = self.advance()
      Some((0, Some(1)))
    }
    Some('{') =>
      match self.parse_brace_quant() {
        Ok(q) => Some(q)
        Err(e) => return Err(e)
      }
    _ => None
  }
  match quant {
    None => Ok(atom)
    Some((min_v, max_v)) => {
      match atom {
        RStartAnchor | REndAnchor =>
          return Err(InvalidSyntax("Quantifier has nothing to repeat"))
        _ => ()
      }
      // Consume optional lazy '?' or detect possessive '+' / stacked quantifiers
      match self.peek() {
        Some('?') => {
          let _ = self.advance()
          match self.peek() {
            Some('*') | Some('+') | Some('?') | Some('{') =>
              return Err(InvalidSyntax("Stacked quantifiers are not allowed"))
            _ => ()
          }
        }
        Some('+') =>
          return Err(
            UnsupportedFeature(
              "Possessive quantifiers (*+, ++, ?+, {m,n}+) are not supported",
            ),
          )
        Some('*') | Some('{') =>
          return Err(InvalidSyntax("Stacked quantifiers are not allowed"))
        _ => ()
      }
      Ok(RRepeat(atom, min_v, max_v))
    }
  }
}

///|
fn RegexParser::parse_seq(self : RegexParser) -> Result[RNode, RegexError] {
  let items : Array[RNode] = []
  while true {
    match self.peek() {
      None | Some('|') | Some(')') => break
      _ =>
        match self.parse_quantified() {
          Ok(n) => items.push(n)
          Err(e) => return Err(e)
        }
    }
  }
  if items.length() == 0 {
    Ok(REmpty)
  } else if items.length() == 1 {
    Ok(items[0])
  } else {
    Ok(RSeq(items))
  }
}

///|
fn RegexParser::parse_alt(self : RegexParser) -> Result[RNode, RegexError] {
  let branches : Array[RNode] = []
  let first = match self.parse_seq() {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  branches.push(first)
  while self.peek() == Some('|') {
    let _ = self.advance()
    let next = match self.parse_seq() {
      Ok(n) => n
      Err(e) => return Err(e)
    }
    branches.push(next)
  }
  if branches.length() == 1 {
    Ok(branches[0])
  } else {
    Ok(RAlt(branches))
  }
}

///|
fn rnode_is_nullable(node : RNode) -> Bool {
  // Flatten RSeq chains iteratively so long flat regexes never overflow the call stack.
  let stack : Array[RNode] = [node]
  while stack.length() > 0 {
    match stack.pop() {
      None => break
      Some(cur) =>
        match cur {
          REmpty => ()
          RLit(_) | RClass(_) | RStartAnchor | REndAnchor => return false
          RSeq(items) =>
            for i = items.length() - 1; i >= 0; i = i - 1 {
              stack.push(items[i])
            }
          RAlt(branches) => {
            let mut any_null = false
            for b in branches {
              if rnode_is_nullable(b) {
                any_null = true
                break
              }
            }
            if !any_null {
              return false
            }
          }
          RRepeat(inner, min_v, _) =>
            if min_v > 0 && !rnode_is_nullable(inner) {
              return false
            }
        }
    }
  }
  true
}

///|
fn rseq2(a : RNode, b : RNode) -> RNode {
  match (a, b) {
    (REmpty, x) | (x, REmpty) => x
    _ => RSeq([a, b])
  }
}

///|
priv struct AnchoredBucket {
  start : Bool
  end : Bool
  node : RNode
}

///|
fn add_bucket(
  buckets : Array[AnchoredBucket],
  start : Bool,
  end : Bool,
  node : RNode,
) -> Unit {
  for i = 0; i < buckets.length(); i = i + 1 {
    if buckets[i].start == start && buckets[i].end == end {
      let existing = buckets[i].node
      let merged = match (existing, node) {
        (REmpty, REmpty) => REmpty
        (RAlt(bs), _) => {
          let next = bs.copy()
          next.push(node)
          RAlt(next)
        }
        _ => RAlt([existing, node])
      }
      buckets[i] = { start, end, node: merged, }
      return
    }
  }
  buckets.push({ start, end, node, })
}

///|
fn merge_buckets(list : Array[AnchoredBucket]) -> Array[AnchoredBucket] {
  let out : Array[AnchoredBucket] = []
  for b in list {
    add_bucket(out, b.start, b.end, b.node)
  }
  out
}

///|
fn find_bucket(
  buckets : Array[AnchoredBucket],
  start : Bool,
  end : Bool,
) -> RNode? {
  for b in buckets {
    if b.start == start && b.end == end {
      return Some(b.node)
    }
  }
  None
}

///|
fn concat_buckets(
  left : Array[AnchoredBucket],
  right : Array[AnchoredBucket],
) -> Array[AnchoredBucket] {
  let out : Array[AnchoredBucket] = []
  for a in left {
    for b in right {
      if a.end && b.start {
        if rnode_is_nullable(a.node) && rnode_is_nullable(b.node) {
          add_bucket(out, true, true, REmpty)
        }
      } else if a.end {
        if rnode_is_nullable(b.node) {
          add_bucket(out, a.start, true, a.node)
        }
      } else if b.start {
        if rnode_is_nullable(a.node) {
          add_bucket(out, true, b.end, b.node)
        }
      } else {
        add_bucket(out, a.start, b.end, rseq2(a.node, b.node))
      }
    }
  }
  out
}

///|
fn dec_opt_bound(max_v : Int32?, used : Int32) -> Int32? {
  match max_v {
    None => None
    Some(mx) => Some(mx - used)
  }
}

///|
fn repeat_buckets(
  inner : Array[AnchoredBucket],
  min_v : Int32,
  max_v : Int32?,
) -> Array[AnchoredBucket] {
  let out : Array[AnchoredBucket] = []
  if min_v == 0 && max_v == Some(0) {
    add_bucket(out, false, false, REmpty)
    return out
  }
  let free = find_bucket(inner, false, false)
  let s_only = find_bucket(inner, true, false)
  let e_only = find_bucket(inner, false, true)
  let both = find_bucket(inner, true, true)
  if min_v == 0 {
    add_bucket(out, false, false, REmpty)
  }
  match free {
    Some(f) => {
      let lo = if min_v == 0 { 1 } else { min_v }
      match max_v {
        Some(mx) if mx < lo => ()
        _ => add_bucket(out, false, false, RRepeat(f, lo, max_v))
      }
    }
    None => ()
  }
  let s_nullable = match s_only {
    Some(s) => rnode_is_nullable(s)
    None => false
  }
  let e_nullable = match e_only {
    Some(e) => rnode_is_nullable(e)
    None => false
  }
  let f_nullable = match free {
    Some(f) => rnode_is_nullable(f)
    None => false
  }
  match s_only {
    Some(s) =>
      match free {
        Some(f) => {
          let rem_min = if min_v > 1 && !(s_nullable || f_nullable) {
            min_v - 1
          } else {
            0
          }
          let rem_max = dec_opt_bound(max_v, 1)
          let tail = match rem_max {
            Some(0) => REmpty
            Some(mx) if mx < rem_min => REmpty
            _ => RRepeat(f, rem_min, rem_max)
          }
          let ok_max = match rem_max {
            None => true
            Some(mx) => mx >= 0 && mx >= rem_min
          }
          if ok_max {
            add_bucket(out, true, false, rseq2(s, tail))
          }
        }
        None => {
          let ok_min = min_v <= 1 || s_nullable
          let ok_max = match max_v {
            None => true
            Some(mx) => mx >= 1 && mx >= min_v
          }
          if ok_min && ok_max {
            add_bucket(out, true, false, s)
          }
        }
      }
    None => ()
  }
  match e_only {
    Some(e) =>
      match free {
        Some(f) => {
          let rem_min = if min_v > 1 && !(e_nullable || f_nullable) {
            min_v - 1
          } else {
            0
          }
          let rem_max = dec_opt_bound(max_v, 1)
          let head = match rem_max {
            Some(0) => REmpty
            Some(mx) if mx < rem_min => REmpty
            _ => RRepeat(f, rem_min, rem_max)
          }
          let ok_max = match rem_max {
            None => true
            Some(mx) => mx >= 0 && mx >= rem_min
          }
          if ok_max {
            add_bucket(out, false, true, rseq2(head, e))
          }
        }
        None => {
          let ok_min = min_v <= 1 || e_nullable
          let ok_max = match max_v {
            None => true
            Some(mx) => mx >= 1 && mx >= min_v
          }
          if ok_min && ok_max {
            add_bucket(out, false, true, e)
          }
        }
      }
    None => ()
  }
  match (s_only, e_only) {
    (Some(s), Some(e)) =>
      match free {
        Some(f) => {
          let ok_max = match max_v {
            None => true
            Some(mx) => mx >= 2 && mx >= min_v
          }
          if ok_max {
            let rem_min = if min_v > 2 &&
              !(s_nullable || e_nullable || f_nullable) {
              min_v - 2
            } else {
              0
            }
            let rem_max = dec_opt_bound(max_v, 2)
            let mid = match rem_max {
              Some(0) => REmpty
              _ => RRepeat(f, rem_min, rem_max)
            }
            add_bucket(out, true, true, rseq2(s, rseq2(mid, e)))
          }
        }
        None => {
          let ok_min = min_v <= 2 || s_nullable || e_nullable
          let ok_max = match max_v {
            None => true
            Some(mx) => mx >= 2 && mx >= min_v
          }
          if ok_min && ok_max {
            add_bucket(out, true, true, rseq2(s, e))
          }
        }
      }
    _ => ()
  }
  match both {
    Some(b) => {
      let ok_max = match max_v {
        None => true
        Some(mx) => mx >= 1 && mx >= min_v
      }
      if ok_max {
        if min_v <= 1 || f_nullable || s_nullable || e_nullable {
          add_bucket(out, true, true, b)
        } else if rnode_is_nullable(b) {
          add_bucket(out, true, true, REmpty)
        }
      }
    }
    None => ()
  }
  out
}

///|
fn resolve_anchors(node : RNode) -> Array[AnchoredBucket] {
  match node {
    REmpty => [{ start: false, end: false, node: REmpty, }]
    RLit(_) | RClass(_) => [{ start: false, end: false, node, }]
    RStartAnchor => [{ start: true, end: false, node: REmpty, }]
    REndAnchor => [{ start: false, end: true, node: REmpty, }]
    RAlt(branches) => {
      let all : Array[AnchoredBucket] = []
      for b in branches {
        for item in resolve_anchors(b) {
          all.push(item)
        }
      }
      merge_buckets(all)
    }
    RSeq(items) => {
      let mut acc : Array[AnchoredBucket] = [
        { start: false, end: false, node: REmpty, },
      ]
      for item in items {
        acc = concat_buckets(acc, resolve_anchors(item))
        if acc.length() == 0 {
          return acc
        }
      }
      acc
    }
    RRepeat(inner, min_v, max_v) =>
      repeat_buckets(resolve_anchors(inner), min_v, max_v)
  }
}

///|
fn json_unescaped_ranges() -> Array[CharRange] {
  [
    { start: 0x20, end: 0x21, },
    { start: 0x23, end: 0x5B, },
    { start: 0x5D, end: 0xD7FF, },
    { start: 0xE000, end: 0x10FFFF, },
  ]
}

///|
fn is_all_unicode_ranges(ranges : Array[CharRange]) -> Bool {
  ranges.length() == 2 &&
  ranges[0].start == 0 &&
  ranges[0].end == 0xD7FF &&
  ranges[1].start == 0xE000 &&
  ranges[1].end == 0x10FFFF
}

///|
fn json_surrogate_pair_expr() -> Expr {
  let d_char = CharClass(
    [{ start: 68, end: 68, }, { start: 100, end: 100, }],
    false,
  )
  let hi_n2 = CharClass(
    [{ start: 56, end: 57, }, { start: 65, end: 66, }, { start: 97, end: 98, }],
    false,
  )
  let lo_n2 = CharClass(
    [{ start: 67, end: 70, }, { start: 99, end: 102, }],
    false,
  )
  let hex = hex_digit_class()
  Seq([
    Literal([117]),
    d_char,
    hi_n2,
    hex,
    hex,
    Literal([92, 117]),
    d_char,
    lo_n2,
    hex,
    hex,
  ])
}

///|
fn json_char_expr() -> Expr {
  let unesc_excl = CharClass(
    [
      { start: 0x00, end: 0x1F, },
      { start: 0x22, end: 0x22, },
      { start: 0x5C, end: 0x5C, },
    ],
    true,
  )
  let short_chars = CharClass(
    normalize_ranges([
      { start: 34, end: 34, },
      { start: 47, end: 47, },
      { start: 92, end: 92, },
      { start: 98, end: 98, },
      { start: 102, end: 102, },
      { start: 110, end: 110, },
      { start: 114, end: 114, },
      { start: 116, end: 116, },
    ]),
    false,
  )
  let hex = hex_digit_class()
  let non_d_n3 = CharClass(
    [
      { start: 48, end: 57, },
      { start: 65, end: 67, },
      { start: 69, end: 70, },
      { start: 97, end: 99, },
      { start: 101, end: 102, },
    ],
    false,
  )
  let d_char = CharClass(
    [{ start: 68, end: 68, }, { start: 100, end: 100, }],
    false,
  )
  let low_bmp_n2 = CharClass([{ start: 48, end: 55, }], false)
  let bmp_u_escape = Seq([
    Literal([117]),
    Alt([Seq([non_d_n3, hex, hex, hex]), Seq([d_char, low_bmp_n2, hex, hex])]),
  ])
  let escaped = Seq([
    Literal([92]),
    Alt([short_chars, bmp_u_escape, json_surrogate_pair_expr()]),
  ])
  Alt([unesc_excl, escaped])
}

///|
fn hex_digit_class() -> Expr {
  CharClass(
    [{ start: 48, end: 57, }, { start: 65, end: 70, }, { start: 97, end: 102, }],
    false,
  )
}

///|
fn hex_digits_repeat(k : Int32) -> Expr {
  if k <= 0 {
    Literal([])
  } else if k == 1 {
    hex_digit_class()
  } else {
    Repeat(hex_digit_class(), k, Some(k))
  }
}

///|
fn nibble_to_ranges(d : Int32) -> Array[CharRange] {
  if d < 10 {
    let cp = 48 + d
    [{ start: cp, end: cp, }]
  } else {
    let upper = 65 + (d - 10)
    let lower = 97 + (d - 10)
    [{ start: upper, end: upper, }, { start: lower, end: lower, }]
  }
}

///|
fn nibbles_to_hex_expr(nibbles : Array[Int32]) -> Expr {
  let raw : Array[CharRange] = []
  for d in nibbles {
    for r in nibble_to_ranges(d) {
      raw.push(r)
    }
  }
  let norm = normalize_ranges(raw)
  if norm.length() == 1 && norm[0].start == norm[0].end {
    Literal([norm[0].start])
  } else {
    CharClass(norm, false)
  }
}

///|
fn ranges_contains_interval(
  ranges : Array[CharRange],
  lo : Int32,
  hi : Int32,
) -> Bool {
  for r in ranges {
    if r.start <= lo && r.end >= hi {
      return true
    }
    if r.start > lo {
      return false
    }
  }
  false
}

///|
fn ranges_intersects_interval(
  ranges : Array[CharRange],
  lo : Int32,
  hi : Int32,
) -> Bool {
  for r in ranges {
    if r.end >= lo && r.start <= hi {
      return true
    }
    if r.start > hi {
      return false
    }
  }
  false
}

///|
fn build_bmp_hex_trie(
  ranges : Array[CharRange],
  depth : Int32,
  prefix : Int32,
) -> Expr? {
  if depth == 4 {
    return if ranges_contains(ranges, prefix) {
      Some(Literal([]))
    } else {
      None
    }
  }
  let shift = (3 - depth) * 4
  let span = 1 << shift
  let full_hi = prefix + span * 16 - 1
  if ranges_contains_interval(ranges, prefix, full_hi) {
    return Some(hex_digits_repeat(4 - depth))
  }
  let grouped_nibbles : Array[Array[Int32]] = []
  let grouped_suffixes : Array[Expr] = []
  for d = 0; d < 16; d = d + 1 {
    let sub_lo = prefix + d * span
    let sub_hi = sub_lo + span - 1
    if !ranges_intersects_interval(ranges, sub_lo, sub_hi) {
      continue
    }
    let sub_opt = if ranges_contains_interval(ranges, sub_lo, sub_hi) {
      Some(hex_digits_repeat(3 - depth))
    } else {
      build_bmp_hex_trie(ranges, depth + 1, sub_lo)
    }
    match sub_opt {
      None => ()
      Some(sub_expr) => {
        let mut found = -1
        for i = 0; i < grouped_suffixes.length(); i = i + 1 {
          if grouped_suffixes[i] == sub_expr {
            found = i
            break
          }
        }
        if found >= 0 {
          grouped_nibbles[found].push(d)
        } else {
          grouped_nibbles.push([d])
          grouped_suffixes.push(sub_expr)
        }
      }
    }
  }
  if grouped_suffixes.length() == 0 {
    return None
  }
  let branches : Array[Expr] = []
  for i = 0; i < grouped_suffixes.length(); i = i + 1 {
    let head = nibbles_to_hex_expr(grouped_nibbles[i])
    let tail = grouped_suffixes[i]
    let branch = match tail {
      Literal(codes) if codes.length() == 0 => head
      _ => simplify_expr(Seq([head, tail]))
    }
    branches.push(branch)
  }
  if branches.length() == 1 {
    Some(branches[0])
  } else {
    Some(simplify_expr(Alt(branches)))
  }
}

///|
fn encode_lit_u_sub(cp : Int32) -> Expr {
  let n3 = (cp >> 12) & 0xF
  let n2 = (cp >> 8) & 0xF
  let n1 = (cp >> 4) & 0xF
  let n0 = cp & 0xF
  Seq([
    Literal([117]),
    nibbles_to_hex_expr([n3]),
    nibbles_to_hex_expr([n2]),
    nibbles_to_hex_expr([n1]),
    nibbles_to_hex_expr([n0]),
  ])
}

///|
fn encode_surrogate_pair_u_sub(cp : Int32) -> Expr {
  let u = cp - 0x10000
  let hi = 0xD800 + (u >> 10)
  let lo = 0xDC00 + (u & 0x3FF)
  Seq([encode_lit_u_sub(hi), Literal([92]), encode_lit_u_sub(lo)])
}

///|
fn encode_lit_json(cp : Int32) -> Expr {
  if cp > 0xFFFF {
    return Alt([
      Literal([cp]),
      Seq([Literal([92]), encode_surrogate_pair_u_sub(cp)]),
    ])
  }
  let u_sub = encode_lit_u_sub(cp)
  if cp == 0x22 {
    Seq([Literal([92]), Alt([Literal([34]), u_sub])])
  } else if cp == 0x5C {
    Seq([Literal([92]), Alt([Literal([92]), u_sub])])
  } else if cp == 0x0A {
    Seq([Literal([92]), Alt([Literal([110]), u_sub])])
  } else if cp == 0x0D {
    Seq([Literal([92]), Alt([Literal([114]), u_sub])])
  } else if cp == 0x09 {
    Seq([Literal([92]), Alt([Literal([116]), u_sub])])
  } else if cp == 0x08 {
    Seq([Literal([92]), Alt([Literal([98]), u_sub])])
  } else if cp == 0x0C {
    Seq([Literal([92]), Alt([Literal([102]), u_sub])])
  } else if cp == 0x2F {
    Alt([Literal([47]), Seq([Literal([92]), Alt([Literal([47]), u_sub])])])
  } else if cp < 0x20 {
    Seq([Literal([92]), u_sub])
  } else {
    Alt([Literal([cp]), Seq([Literal([92]), u_sub])])
  }
}

///|
/// Encode any non-BMP Unicode code point range set (`U+10000..U+10FFFF`) into exact
/// UTF-16 surrogate pair escape sub-expressions (`uXXXX\\uYYYY`) with O(1) branches per range.
fn encode_non_bmp_ranges_u_subs(non_bmp : Array[CharRange]) -> Array[Expr] {
  let out : Array[Expr] = []
  if non_bmp.length() == 0 {
    return out
  }
  if non_bmp.length() == 1 &&
    non_bmp[0].start == 0x10000 &&
    non_bmp[0].end == 0x10FFFF {
    out.push(json_surrogate_pair_expr())
    return out
  }
  let hex_digit = CharClass(
    [{ start: 48, end: 57, }, { start: 65, end: 70, }, { start: 97, end: 102, }],
    false,
  )
  let low_full = Seq([
    Literal([92, 117]),
    CharClass([{ start: 68, end: 68, }, { start: 100, end: 100, }], false),
    CharClass([{ start: 67, end: 70, }, { start: 99, end: 102, }], false),
    hex_digit,
    hex_digit,
  ])
  for r in non_bmp {
    let lo = if r.start < 0x10000 { 0x10000 } else { r.start }
    let hi = if r.end > 0x10FFFF { 0x10FFFF } else { r.end }
    if lo > hi {
      continue
    }
    let lo_off = lo - 0x10000
    let hi_off = hi - 0x10000
    let h1 = 0xD800 + (lo_off >> 10)
    let l1 = 0xDC00 + (lo_off & 0x3FF)
    let h2 = 0xD800 + (hi_off >> 10)
    let l2 = 0xDC00 + (hi_off & 0x3FF)
    if h1 == h2 {
      match
        (
          build_bmp_hex_trie([{ start: h1, end: h1, }], 0, 0),
          build_bmp_hex_trie([{ start: l1, end: l2, }], 0, 0),
        ) {
        (Some(ht), Some(lt)) =>
          out.push(
            simplify_expr(Seq([Literal([117]), ht, Literal([92, 117]), lt])),
          )
        _ => ()
      }
    } else {
      let mut mid_h_lo = h1
      let mut mid_h_hi = h2
      if l1 > 0xDC00 {
        match
          (
            build_bmp_hex_trie([{ start: h1, end: h1, }], 0, 0),
            build_bmp_hex_trie([{ start: l1, end: 0xDFFF, }], 0, 0),
          ) {
          (Some(ht), Some(lt)) =>
            out.push(
              simplify_expr(Seq([Literal([117]), ht, Literal([92, 117]), lt])),
            )
          _ => ()
        }
        mid_h_lo = h1 + 1
      }
      if l2 < 0xDFFF {
        mid_h_hi = h2 - 1
      }
      if mid_h_lo <= mid_h_hi {
        match build_bmp_hex_trie([{ start: mid_h_lo, end: mid_h_hi, }], 0, 0) {
          Some(ht) =>
            out.push(simplify_expr(Seq([Literal([117]), ht, low_full])))
          None => ()
        }
      }
      if l2 < 0xDFFF {
        match
          (
            build_bmp_hex_trie([{ start: h2, end: h2, }], 0, 0),
            build_bmp_hex_trie([{ start: 0xDC00, end: l2, }], 0, 0),
          ) {
          (Some(ht), Some(lt)) =>
            out.push(
              simplify_expr(Seq([Literal([117]), ht, Literal([92, 117]), lt])),
            )
          _ => ()
        }
      }
    }
  }
  out
}

///|
fn encode_charset_json(ranges : Array[CharRange]) -> Expr {
  if is_all_unicode_ranges(ranges) {
    return json_char_expr()
  }
  let branches : Array[Expr] = []
  // 1. Unescaped JSON string chars
  let unesc = ranges_intersect(ranges, json_unescaped_ranges())
  if unesc.length() > 0 {
    let comp = complement_ranges(unesc)
    if comp.length() > 0 && comp.length() < unesc.length() {
      branches.push(CharClass(comp, true))
    } else if unesc.length() == 1 && unesc[0].start == unesc[0].end {
      branches.push(Literal([unesc[0].start]))
    } else {
      branches.push(CharClass(unesc, false))
    }
  }
  // 2. Backslash-escaped branches (short escapes and \uXXXX)
  let short_table : Array[(Int32, Int32)] = [
    (0x22, 34), // '"'
    (0x5C, 92), // '\\'
    (0x2F, 47), // '/'
    (0x08, 98), // 'b'
    (0x0C, 102), // 'f'
    (0x0A, 110), // 'n'
    (0x0D, 114), // 'r'
    (0x09, 116), // 't'
  ]
  let short_raw : Array[CharRange] = []
  for pair in short_table {
    if ranges_contains(ranges, pair.0) {
      short_raw.push({ start: pair.1, end: pair.1, })
    }
  }
  let short_norm = normalize_ranges(short_raw)
  let esc_subs : Array[Expr] = []
  if short_norm.length() > 0 {
    if short_norm.length() == 1 && short_norm[0].start == short_norm[0].end {
      esc_subs.push(Literal([short_norm[0].start]))
    } else {
      esc_subs.push(CharClass(short_norm, false))
    }
  }
  let u_ranges = ranges_intersect(ranges, [
    { start: 0, end: 0xD7FF, },
    { start: 0xE000, end: 0xFFFF, },
  ])
  if u_ranges.length() > 0 {
    match build_bmp_hex_trie(u_ranges, 0, 0) {
      Some(trie) => esc_subs.push(simplify_expr(Seq([Literal([117]), trie])))
      None => ()
    }
  }
  // 3. Non-BMP UTF-16 surrogate pair escapes (\uD800-\uDBFF\uDC00-\uDFFF) — exact for ANY range size
  let non_bmp = ranges_intersect(ranges, [{ start: 0x10000, end: 0x10FFFF, }])
  for sub in encode_non_bmp_ranges_u_subs(non_bmp) {
    esc_subs.push(sub)
  }
  if esc_subs.length() == 1 {
    branches.push(simplify_expr(Seq([Literal([92]), esc_subs[0]])))
  } else if esc_subs.length() > 1 {
    branches.push(simplify_expr(Seq([Literal([92]), Alt(esc_subs)])))
  }
  if branches.length() == 0 {
    // Fallback should never trigger for non-empty ranges, keep safe single-char class
    json_char_expr()
  } else if branches.length() == 1 {
    branches[0]
  } else {
    simplify_expr(Alt(branches))
  }
}

///|
fn encode_rnode(node : RNode, json_string : Bool) -> Expr {
  match node {
    REmpty => Literal([])
    RLit(cp) => if json_string { encode_lit_json(cp) } else { Literal([cp]) }
    RClass(ranges) =>
      if json_string {
        encode_charset_json(ranges)
      } else if is_all_unicode_ranges(ranges) {
        AnyChar
      } else {
        let comp = complement_ranges(ranges)
        if comp.length() > 0 && comp.length() < ranges.length() {
          CharClass(comp, true)
        } else if ranges.length() == 1 && ranges[0].start == ranges[0].end {
          Literal([ranges[0].start])
        } else {
          CharClass(ranges, false)
        }
      }
    RStartAnchor | REndAnchor => Literal([])
    RSeq(items) => {
      // Iteratively flatten nested binary RSeq trees produced by `resolve_anchors`
      // so long flat regex patterns (e.g. 12,000 literals) encode in O(1) call stack.
      let flat_nodes : Array[RNode] = []
      let work : Array[RNode] = []
      for i = items.length() - 1; i >= 0; i = i - 1 {
        work.push(items[i])
      }
      while work.length() > 0 {
        match work.pop() {
          None => break
          Some(RSeq(sub)) =>
            for i = sub.length() - 1; i >= 0; i = i - 1 {
              work.push(sub[i])
            }
          Some(other) => flat_nodes.push(other)
        }
      }
      let exprs : Array[Expr] = []
      for item in flat_nodes {
        exprs.push(encode_rnode(item, json_string))
      }
      simplify_expr(Seq(exprs))
    }
    RAlt(branches) => {
      let exprs : Array[Expr] = []
      for b in branches {
        exprs.push(encode_rnode(b, json_string))
      }
      simplify_expr(Alt(exprs))
    }
    RRepeat(inner, min_v, max_v) =>
      simplify_expr(Repeat(encode_rnode(inner, json_string), min_v, max_v))
  }
}

///|
fn simplify_expr(expr : Expr) -> Expr {
  match expr {
    Seq(items) => {
      let flat : Array[Expr] = []
      for item in items {
        let s = simplify_expr(item)
        match s {
          Seq(inner) =>
            for sub in inner {
              flat.push(sub)
            }
          Literal(codes) if codes.length() == 0 => ()
          _ => flat.push(s)
        }
      }
      // Coalesce adjacent Literal nodes
      let coalesced : Array[Expr] = []
      for item in flat {
        match item {
          Literal(codes) if coalesced.length() > 0 =>
            match coalesced[coalesced.length() - 1] {
              Literal(prev) => {
                let combined = prev.copy()
                for c in codes {
                  combined.push(c)
                }
                coalesced[coalesced.length() - 1] = Literal(combined)
              }
              _ => coalesced.push(item)
            }
          _ => coalesced.push(item)
        }
      }
      if coalesced.length() == 0 {
        Literal([])
      } else if coalesced.length() == 1 {
        coalesced[0]
      } else {
        Seq(coalesced)
      }
    }
    Alt(branches) => {
      let flat : Array[Expr] = []
      for b in branches {
        let s = simplify_expr(b)
        match s {
          Alt(inner) =>
            for sub in inner {
              if !flat.contains(sub) {
                flat.push(sub)
              }
            }
          _ => if !flat.contains(s) { flat.push(s) }
        }
      }
      if flat.length() == 0 {
        Literal([])
      } else if flat.length() == 1 {
        flat[0]
      } else {
        Alt(flat)
      }
    }
    Repeat(inner, min_v, max_v) => {
      if min_v == 0 && max_v == Some(0) {
        return Literal([])
      }
      let s = simplify_expr(inner)
      match s {
        Literal(codes) if codes.length() == 0 => Literal([])
        _ =>
          if min_v == 1 && max_v == Some(1) {
            s
          } else {
            Repeat(s, min_v, max_v)
          }
      }
    }
    _ => expr
  }
}

///|
/// Compile an ECMA-262 / JSON Schema regular expression `pattern` into a GBNF `Expr`.
///
/// Patterns are unanchored by default (matching anywhere in the string) unless
/// `^` or `$` anchors are specified. When `json_string` is `true`, the returned
/// `Expr` matches the **unquoted** RFC 8259 JSON-string-encoded body (without
/// outer `"` quotes or trailing whitespace), suitable for wrapping in `"\"" (...) "\""`.
pub fn regex_to_expr(
  pattern : String,
  json_string~ : Bool = false,
) -> Result[Expr, RegexError] {
  let parser = RegexParser::new(pattern)
  let ast = match parser.parse_alt() {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  match parser.peek() {
    Some(')') => return Err(InvalidSyntax("Unmatched ')' in regex"))
    Some(_) => return Err(InvalidSyntax("Unexpected trailing input in regex"))
    None => ()
  }
  let buckets = resolve_anchors(ast)
  if buckets.length() == 0 {
    return Err(UnsupportedFeature("Impossible or mid-pattern anchor in regex"))
  }
  let any_atom = if json_string { json_char_expr() } else { AnyChar }
  let any_star = Repeat(any_atom, 0, None)
  let branches : Array[Expr] = []
  for b in buckets {
    let body = encode_rnode(b.node, json_string)
    let parts : Array[Expr] = []
    if !b.start {
      parts.push(any_star)
    }
    match body {
      Literal(codes) if codes.length() == 0 =>
        if !b.start && !b.end {
          // Avoid emitting any_star twice when body is empty and unanchored
          ()
        } else {
          parts.push(body)
        }
      _ => parts.push(body)
    }
    if !b.end &&
      (
        b.start ||
        parts.length() > 1 ||
        (match body {
          Literal(codes) => codes.length() > 0
          _ => true
        })
      ) {
      parts.push(any_star)
    }
    branches.push(simplify_expr(Seq(parts)))
  }
  Ok(simplify_expr(Alt(branches)))
}

///|
/// Compile an ECMA-262 / JSON Schema regular expression `pattern` into a
/// self-contained single-rule GBNF grammar string (`rule_name ::= ...`).
///
/// Validates `rule_name` as a legal GBNF identifier (`[a-zA-Z_][a-zA-Z0-9_-]*`).
/// When `json_string` is `true`, emits the unquoted RFC 8259 JSON-string body.
pub fn regex_to_gbnf(
  pattern : String,
  rule_name~ : String = "root",
  json_string~ : Bool = false,
) -> Result[String, RegexError] {
  if !is_valid_gbnf_rule_name(rule_name) {
    return Err(InvalidSyntax("Invalid GBNF rule name '\{rule_name}'"))
  }
  let expr = match regex_to_expr(pattern, json_string~) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  Ok("\{rule_name} ::= \{expr.to_gbnf()}")
}
