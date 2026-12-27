///|
/// Maximum quantifier repetition bound allowed to avoid exponential or unbounded unfolding.
let max_quantifier : Int32 = 1000

///|
/// Maximum parenthesized group nesting depth allowed by the regex parser.
let max_regex_depth : Int32 = 128

///|
/// Maximum cumulative compilation steps across Layer 1 regex anchor resolution,
/// AST encoding, and expression simplification (guards against O(N^2)/exponential blowup).
let max_regex_compile_steps : Int32 = 100_000

///|
/// Maximum distinct alternation branches emitted for a single Layer 1 regex `Alt` node.
let max_regex_alt_branches : Int32 = 4096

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
/// Bounded structural equality check for small `RNode` trees (iterative, O(1) call stack).
/// Returns `true` only when `a` and `b` are provably identical within `max_nodes` checks.
fn rnode_bounded_eq(a : RNode, b : RNode, max_nodes : Int32) -> Bool {
  let work : Array[(RNode, RNode)] = [(a, b)]
  let mut checked = 0
  while work.length() > 0 {
    checked += 1
    if checked > max_nodes {
      return false
    }
    let (lhs, rhs) = match work.pop() {
      Some(p) => p
      None => break
    }
    match (lhs, rhs) {
      (REmpty, REmpty)
      | (RStartAnchor, RStartAnchor)
      | (REndAnchor, REndAnchor) => ()
      (RLit(ca), RLit(cb)) => if ca != cb { return false }
      (RClass(ra), RClass(rb)) => if ra != rb { return false }
      (RSeq(sa), RSeq(sb)) => {
        if sa.length() != sb.length() {
          return false
        }
        for i = 0; i < sa.length(); i = i + 1 {
          work.push((sa[i], sb[i]))
        }
      }
      (RAlt(aa), RAlt(ab)) => {
        if aa.length() != ab.length() {
          return false
        }
        for i = 0; i < aa.length(); i = i + 1 {
          work.push((aa[i], ab[i]))
        }
      }
      (RRepeat(ia, mina, maxa), RRepeat(ib, minb, maxb)) => {
        if mina != minb || maxa != maxb {
          return false
        }
        work.push((ia, ib))
      }
      _ => return false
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
  nullable : Bool
}

///|
fn add_bucket(
  buckets : Array[AnchoredBucket],
  start : Bool,
  end : Bool,
  node : RNode,
  nullable : Bool,
) -> Unit {
  for i = 0; i < buckets.length(); i = i + 1 {
    if buckets[i].start == start && buckets[i].end == end {
      let existing = buckets[i].node
      let merged_nullable = buckets[i].nullable || nullable
      let merged = match (existing, node) {
        (REmpty, REmpty) => REmpty
        _ =>
          if rnode_bounded_eq(existing, node, 16) {
            existing
          } else {
            match existing {
              RAlt(bs) if bs.length() > 0 &&
                rnode_bounded_eq(bs[bs.length() - 1], node, 16) => existing
              _ => RAlt([existing, node])
            }
          }
      }
      buckets[i] = { start, end, node: merged, nullable: merged_nullable, }
      return
    }
  }
  buckets.push({ start, end, node, nullable, })
}

///|
fn merge_buckets(list : Array[AnchoredBucket]) -> Array[AnchoredBucket] {
  let out : Array[AnchoredBucket] = []
  for b in list {
    add_bucket(out, b.start, b.end, b.node, b.nullable)
  }
  out
}

///|
fn find_bucket(
  buckets : Array[AnchoredBucket],
  start : Bool,
  end : Bool,
) -> AnchoredBucket? {
  for b in buckets {
    if b.start == start && b.end == end {
      return Some(b)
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
        if a.nullable && b.nullable {
          add_bucket(out, true, true, REmpty, true)
        }
      } else if a.end {
        if b.nullable {
          add_bucket(out, a.start, true, a.node, a.nullable)
        }
      } else if b.start {
        if a.nullable {
          add_bucket(out, true, b.end, b.node, b.nullable)
        }
      } else {
        add_bucket(
          out,
          a.start,
          b.end,
          rseq2(a.node, b.node),
          a.nullable && b.nullable,
        )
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
    add_bucket(out, false, false, REmpty, true)
    return out
  }
  let free = find_bucket(inner, false, false)
  let s_only = find_bucket(inner, true, false)
  let e_only = find_bucket(inner, false, true)
  let both = find_bucket(inner, true, true)
  if min_v == 0 {
    add_bucket(out, false, false, REmpty, true)
  }
  match free {
    Some(fb) => {
      let lo = if min_v == 0 { 1 } else { min_v }
      match max_v {
        Some(mx) if mx < lo => ()
        _ =>
          add_bucket(
            out,
            false,
            false,
            RRepeat(fb.node, lo, max_v),
            lo == 0 || fb.nullable,
          )
      }
    }
    None => ()
  }
  let s_nullable = match s_only {
    Some(sb) => sb.nullable
    None => false
  }
  let e_nullable = match e_only {
    Some(eb) => eb.nullable
    None => false
  }
  let f_nullable = match free {
    Some(fb) => fb.nullable
    None => false
  }
  match s_only {
    Some(sb) =>
      match free {
        Some(fb) => {
          let rem_min = if min_v > 1 && !(s_nullable || f_nullable) {
            min_v - 1
          } else {
            0
          }
          let rem_max = dec_opt_bound(max_v, 1)
          let (tail, tail_null) = match rem_max {
            Some(0) => (REmpty, true)
            Some(mx) if mx < rem_min => (REmpty, true)
            _ =>
              (RRepeat(fb.node, rem_min, rem_max), rem_min == 0 || f_nullable)
          }
          let ok_max = match rem_max {
            None => true
            Some(mx) => mx >= 0 && mx >= rem_min
          }
          if ok_max {
            add_bucket(
              out,
              true,
              false,
              rseq2(sb.node, tail),
              s_nullable && tail_null,
            )
          }
        }
        None => {
          let ok_min = min_v <= 1 || s_nullable
          let ok_max = match max_v {
            None => true
            Some(mx) => mx >= 1 && mx >= min_v
          }
          if ok_min && ok_max {
            add_bucket(out, true, false, sb.node, s_nullable)
          }
        }
      }
    None => ()
  }
  match e_only {
    Some(eb) =>
      match free {
        Some(fb) => {
          let rem_min = if min_v > 1 && !(e_nullable || f_nullable) {
            min_v - 1
          } else {
            0
          }
          let rem_max = dec_opt_bound(max_v, 1)
          let (head, head_null) = match rem_max {
            Some(0) => (REmpty, true)
            Some(mx) if mx < rem_min => (REmpty, true)
            _ =>
              (RRepeat(fb.node, rem_min, rem_max), rem_min == 0 || f_nullable)
          }
          let ok_max = match rem_max {
            None => true
            Some(mx) => mx >= 0 && mx >= rem_min
          }
          if ok_max {
            add_bucket(
              out,
              false,
              true,
              rseq2(head, eb.node),
              head_null && e_nullable,
            )
          }
        }
        None => {
          let ok_min = min_v <= 1 || e_nullable
          let ok_max = match max_v {
            None => true
            Some(mx) => mx >= 1 && mx >= min_v
          }
          if ok_min && ok_max {
            add_bucket(out, false, true, eb.node, e_nullable)
          }
        }
      }
    None => ()
  }
  match (s_only, e_only) {
    (Some(sb), Some(eb)) =>
      match free {
        Some(fb) => {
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
            let (mid, mid_null) = match rem_max {
              Some(0) => (REmpty, true)
              _ =>
                (RRepeat(fb.node, rem_min, rem_max), rem_min == 0 || f_nullable)
            }
            add_bucket(
              out,
              true,
              true,
              rseq2(sb.node, rseq2(mid, eb.node)),
              s_nullable && mid_null && e_nullable,
            )
          }
        }
        None => {
          let ok_min = min_v <= 2 || s_nullable || e_nullable
          let ok_max = match max_v {
            None => true
            Some(mx) => mx >= 2 && mx >= min_v
          }
          if ok_min && ok_max {
            add_bucket(
              out,
              true,
              true,
              rseq2(sb.node, eb.node),
              s_nullable && e_nullable,
            )
          }
        }
      }
    _ => ()
  }
  match both {
    Some(bb) => {
      let ok_max = match max_v {
        None => true
        Some(mx) => mx >= 1 && mx >= min_v
      }
      if ok_max {
        if min_v <= 1 || f_nullable || s_nullable || e_nullable {
          add_bucket(out, true, true, bb.node, bb.nullable)
        } else if bb.nullable {
          add_bucket(out, true, true, REmpty, true)
        }
      }
    }
    None => ()
  }
  out
}

///|
fn check_regex_step(steps : Ref[Int32]) -> Result[Unit, RegexError] {
  steps.val += 1
  if steps.val > max_regex_compile_steps {
    return Err(
      UnsupportedFeature(
        "regex compilation complexity budget (\{max_regex_compile_steps}) exceeded",
      ),
    )
  }
  Ok(())
}

///|
priv enum AnchorTask {
  VisitAnchor(RNode)
  CombineAlt(Int32)
  CombineSeq(Int32)
  CombineRepeat(Int32, Int32?)
}

///|
/// Iteratively resolve `^` / `$` anchors into anchored buckets (O(1) call stack,
/// O(1) cached nullability, and bounded by `max_regex_compile_steps`).
fn resolve_anchors(
  root : RNode,
  steps : Ref[Int32],
) -> Result[Array[AnchoredBucket], RegexError] {
  let tasks : Array[AnchorTask] = [VisitAnchor(root)]
  let results : Array[Array[AnchoredBucket]] = []
  while tasks.length() > 0 {
    match tasks.pop() {
      None => break
      Some(VisitAnchor(node)) => {
        match check_regex_step(steps) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        match node {
          REmpty =>
            results.push([
              { start: false, end: false, node: REmpty, nullable: true, },
            ])
          RLit(_) | RClass(_) =>
            results.push([{ start: false, end: false, node, nullable: false, }])
          RStartAnchor =>
            results.push([
              { start: true, end: false, node: REmpty, nullable: true, },
            ])
          REndAnchor =>
            results.push([
              { start: false, end: true, node: REmpty, nullable: true, },
            ])
          RAlt(branches) => {
            tasks.push(CombineAlt(branches.length()))
            for i = branches.length() - 1; i >= 0; i = i - 1 {
              tasks.push(VisitAnchor(branches[i]))
            }
          }
          RSeq(items) => {
            tasks.push(CombineSeq(items.length()))
            for i = items.length() - 1; i >= 0; i = i - 1 {
              tasks.push(VisitAnchor(items[i]))
            }
          }
          RRepeat(inner, min_v, max_v) => {
            tasks.push(CombineRepeat(min_v, max_v))
            tasks.push(VisitAnchor(inner))
          }
        }
      }
      Some(CombineAlt(count)) => {
        let base = results.length() - count
        let all : Array[AnchoredBucket] = []
        for i = base; i < results.length(); i = i + 1 {
          for item in results[i] {
            all.push(item)
          }
        }
        for _i = 0; _i < count; _i = _i + 1 {
          let _ = results.pop()
        }
        results.push(merge_buckets(all))
      }
      Some(CombineSeq(count)) => {
        let base = results.length() - count
        let mut acc : Array[AnchoredBucket] = [
          { start: false, end: false, node: REmpty, nullable: true, },
        ]
        for i = base; i < results.length(); i = i + 1 {
          acc = concat_buckets(acc, results[i])
          if acc.length() == 0 {
            break
          }
        }
        for _i = 0; _i < count; _i = _i + 1 {
          let _ = results.pop()
        }
        results.push(acc)
      }
      Some(CombineRepeat(min_v, max_v)) => {
        let inner = results.pop().unwrap_or([])
        results.push(repeat_buckets(inner, min_v, max_v))
      }
    }
  }
  Ok(results.pop().unwrap_or([]))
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
/// Build a minimal BMP `\uXXXX` hex-nibble trie over normalized sorted disjoint
/// `ranges[lo_idx ..< hi_idx)` using a single monotonic cursor per level (O(N)
/// total interval visits instead of quadratic rescanning) and charging every
/// visited trie node against `steps`.
fn build_bmp_hex_trie_slice(
  ranges : Array[CharRange],
  lo_idx : Int32,
  hi_idx : Int32,
  depth : Int32,
  prefix : Int32,
  steps : Ref[Int32],
) -> Result[Expr?, RegexError] {
  if lo_idx >= hi_idx {
    return Ok(None)
  }
  match check_regex_step(steps) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if depth == 4 {
    return Ok(Some(Literal([])))
  }
  let shift = (3 - depth) * 4
  let span = 1 << shift
  let full_hi = prefix + span * 16 - 1
  if ranges[lo_idx].start <= prefix && ranges[lo_idx].end >= full_hi {
    return Ok(Some(hex_digits_repeat(4 - depth)))
  }
  let grouped_nibbles : Array[Array[Int32]] = []
  let grouped_suffixes : Array[Expr] = []
  let mut cursor = lo_idx
  for d = 0; d < 16; d = d + 1 {
    let sub_lo = prefix + d * span
    let sub_hi = sub_lo + span - 1
    while cursor < hi_idx && ranges[cursor].end < sub_lo {
      cursor += 1
    }
    if cursor >= hi_idx || ranges[cursor].start > sub_hi {
      continue
    }
    let sub_opt : Expr? = if ranges[cursor].start <= sub_lo &&
      ranges[cursor].end >= sub_hi {
      Some(hex_digits_repeat(3 - depth))
    } else {
      let mut sub_end = cursor
      while sub_end < hi_idx && ranges[sub_end].start <= sub_hi {
        sub_end += 1
      }
      let res = match
        build_bmp_hex_trie_slice(
          ranges,
          cursor,
          sub_end,
          depth + 1,
          sub_lo,
          steps,
        ) {
        Ok(opt) => opt
        Err(e) => return Err(e)
      }
      if ranges[sub_end - 1].end <= sub_hi {
        cursor = sub_end
      } else {
        cursor = sub_end - 1
      }
      res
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
    return Ok(None)
  }
  let branches : Array[Expr] = []
  for i = 0; i < grouped_suffixes.length(); i = i + 1 {
    let head = nibbles_to_hex_expr(grouped_nibbles[i])
    let tail = grouped_suffixes[i]
    let branch = match tail {
      Literal(codes) if codes.length() == 0 => head
      _ => simplify_seq_shallow([head, tail])
    }
    branches.push(branch)
  }
  if branches.length() == 1 {
    Ok(Some(branches[0]))
  } else {
    match simplify_alt_shallow(branches) {
      Ok(e) => Ok(Some(e))
      Err(_) => Ok(Some(Alt(branches)))
    }
  }
}

///|
fn build_bmp_hex_trie_budgeted(
  ranges : Array[CharRange],
  steps : Ref[Int32],
) -> Result[Expr?, RegexError] {
  build_bmp_hex_trie_slice(ranges, 0, ranges.length(), 0, 0, steps)
}

///|
fn build_bmp_hex_trie(
  ranges : Array[CharRange],
  depth : Int32,
  prefix : Int32,
) -> Expr? {
  let local_steps : Ref[Int32] = { val: 0, }
  match
    build_bmp_hex_trie_slice(
      ranges,
      0,
      ranges.length(),
      depth,
      prefix,
      local_steps,
    ) {
    Ok(opt) => opt
    Err(_) => None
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
/// UTF-16 surrogate pair escape sub-expressions (`uXXXX\\uYYYY`), grouped by high
/// surrogate (`0xD800..0xDBFF`) so ANY Unicode character class produces at most
/// 1,025 branches (strictly within `max_regex_alt_branches` and `max_active_stacks`).
fn encode_non_bmp_ranges_u_subs(
  non_bmp : Array[CharRange],
  steps : Ref[Int32],
) -> Result[Array[Expr], RegexError] {
  let out : Array[Expr] = []
  if non_bmp.length() == 0 {
    return Ok(out)
  }
  if non_bmp.length() == 1 &&
    non_bmp[0].start == 0x10000 &&
    non_bmp[0].end == 0x10FFFF {
    out.push(json_surrogate_pair_expr())
    return Ok(out)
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
  let full_hi_ranges : Array[CharRange] = []
  let partial_by_hi : Map[Int32, Array[CharRange]] = Map([])
  let partial_hi_order : Array[Int32] = []
  let add_partial = fn(h : Int32, lo_l : Int32, hi_l : Int32) {
    match partial_by_hi.get(h) {
      Some(arr) => arr.push({ start: lo_l, end: hi_l, })
      None => {
        partial_by_hi[h] = [{ start: lo_l, end: hi_l, }]
        partial_hi_order.push(h)
      }
    }
  }
  for r in non_bmp {
    match check_regex_step(steps) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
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
      if l1 == 0xDC00 && l2 == 0xDFFF {
        full_hi_ranges.push({ start: h1, end: h1, })
      } else {
        add_partial(h1, l1, l2)
      }
    } else {
      let mut mid_h_lo = h1
      let mut mid_h_hi = h2
      if l1 > 0xDC00 {
        add_partial(h1, l1, 0xDFFF)
        mid_h_lo = h1 + 1
      }
      if l2 < 0xDFFF {
        mid_h_hi = h2 - 1
      }
      if mid_h_lo <= mid_h_hi {
        full_hi_ranges.push({ start: mid_h_lo, end: mid_h_hi, })
      }
      if l2 < 0xDFFF {
        add_partial(h2, 0xDC00, l2)
      }
    }
  }
  partial_hi_order.sort()
  for h in partial_hi_order {
    match check_regex_step(steps) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    match partial_by_hi.get(h) {
      Some(raw_lows) => {
        let norm_lows = normalize_ranges(raw_lows)
        if norm_lows.length() == 1 &&
          norm_lows[0].start == 0xDC00 &&
          norm_lows[0].end == 0xDFFF {
          full_hi_ranges.push({ start: h, end: h, })
        } else {
          let ht_opt = match
            build_bmp_hex_trie_budgeted([{ start: h, end: h, }], steps) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          let lt_opt = match build_bmp_hex_trie_budgeted(norm_lows, steps) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          match (ht_opt, lt_opt) {
            (Some(ht), Some(lt)) =>
              out.push(
                simplify_seq_shallow([
                  Literal([117]),
                  ht,
                  Literal([92, 117]),
                  lt,
                ]),
              )
            _ => ()
          }
        }
      }
      None => ()
    }
  }
  if full_hi_ranges.length() > 0 {
    let norm_his = normalize_ranges(full_hi_ranges)
    match build_bmp_hex_trie_budgeted(norm_his, steps) {
      Ok(Some(ht)) =>
        out.push(simplify_seq_shallow([Literal([117]), ht, low_full]))
      Ok(None) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(out)
}

///|
fn encode_charset_json(
  ranges : Array[CharRange],
  steps : Ref[Int32],
) -> Result[Expr, RegexError] {
  if is_all_unicode_ranges(ranges) {
    return Ok(json_char_expr())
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
    match build_bmp_hex_trie_budgeted(u_ranges, steps) {
      Ok(Some(trie)) =>
        esc_subs.push(simplify_seq_shallow([Literal([117]), trie]))
      Ok(None) => ()
      Err(e) => return Err(e)
    }
  }
  // 3. Non-BMP UTF-16 surrogate pair escapes (\uD800-\uDBFF\uDC00-\uDFFF) — high-surrogate grouped
  let non_bmp = ranges_intersect(ranges, [{ start: 0x10000, end: 0x10FFFF, }])
  let non_bmp_subs = match encode_non_bmp_ranges_u_subs(non_bmp, steps) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  for sub in non_bmp_subs {
    esc_subs.push(sub)
  }
  if esc_subs.length() == 1 {
    branches.push(simplify_seq_shallow([Literal([92]), esc_subs[0]]))
  } else if esc_subs.length() > 1 {
    let esc_alt = match simplify_alt_shallow(esc_subs) {
      Ok(e) => e
      Err(e) => return Err(e)
    }
    branches.push(simplify_seq_shallow([Literal([92]), esc_alt]))
  }
  if branches.length() == 0 {
    Ok(json_char_expr())
  } else if branches.length() == 1 {
    Ok(branches[0])
  } else {
    simplify_alt_shallow(branches)
  }
}

///|
priv enum EncodeTask {
  EncNode(RNode)
  BuildSeq(Int32)
  BuildAlt(Int32)
  BuildRepeat(Int32, Int32?)
}

///|
/// Bounded structural key for `Expr` deduplication (iterative, O(1) call stack).
/// Returns `Some(key)` when `expr` has at most `max_nodes` AST nodes, or `None` if larger.
fn expr_key_bounded(root : Expr, max_nodes : Int32) -> String? {
  let buf = StringBuilder()
  let ops : Array[WriteExprOp] = [WriteNode(root, 0)]
  let mut nodes = 0
  while ops.length() > 0 {
    match ops.pop() {
      None => break
      Some(WriteText(s)) => buf.write_string(s)
      Some(WriteNode(expr, _)) => {
        nodes += 1
        if nodes > max_nodes {
          return None
        }
        match expr {
          Literal(codes) => {
            nodes += codes.length()
            if nodes > max_nodes {
              return None
            }
            buf.write_string("L[")
            for c in codes {
              buf.write_string("\{c},")
            }
            buf.write_char(']')
          }
          CharClass(ranges, neg) => {
            nodes += ranges.length()
            if nodes > max_nodes {
              return None
            }
            buf.write_string(if neg { "CN[" } else { "CP[" })
            for r in ranges {
              buf.write_string("\{r.start}-\{r.end},")
            }
            buf.write_char(']')
          }
          RuleRef(name) => buf.write_string("R(\{name})")
          AnyChar => buf.write_char('.')
          Seq(items) => {
            buf.write_string("S(")
            ops.push(WriteText(")"))
            for i = items.length() - 1; i >= 0; i = i - 1 {
              ops.push(WriteNode(items[i], 0))
              if i > 0 {
                ops.push(WriteText(","))
              }
            }
          }
          Alt(branches) => {
            buf.write_string("A(")
            ops.push(WriteText(")"))
            for i = branches.length() - 1; i >= 0; i = i - 1 {
              ops.push(WriteNode(branches[i], 0))
              if i > 0 {
                ops.push(WriteText("|"))
              }
            }
          }
          Repeat(inner, min_v, max_v) => {
            let max_s = match max_v {
              Some(m) => "\{m}"
              None => "*"
            }
            buf.write_string("Q(\{min_v},\{max_s},")
            ops.push(WriteText(")"))
            ops.push(WriteNode(inner, 0))
          }
        }
      }
    }
  }
  Some(buf.to_string())
}

///|
/// Single-level O(N) sequence simplifier (children already simplified): flattens direct
/// `Seq` children, drops empty literals, and coalesces adjacent `Literal` nodes in O(N)
/// without quadratic array copying.
fn simplify_seq_shallow(items : Array[Expr]) -> Expr {
  let coalesced : Array[Expr] = []
  let mut cur_lit : Array[Int32]? = None
  let flush_lit = fn() {
    match cur_lit {
      Some(buf) => {
        if buf.length() > 0 {
          coalesced.push(Literal(buf))
        }
        cur_lit = None
      }
      None => ()
    }
  }
  let push_flat_item = fn(item : Expr) {
    match item {
      Literal(codes) =>
        if codes.length() > 0 {
          match cur_lit {
            Some(buf) =>
              for c in codes {
                buf.push(c)
              }
            None => cur_lit = Some(codes.copy())
          }
        }
      _ => {
        flush_lit()
        coalesced.push(item)
      }
    }
  }
  for item in items {
    match item {
      Seq(inner) =>
        for sub in inner {
          push_flat_item(sub)
        }
      _ => push_flat_item(item)
    }
  }
  flush_lit()
  if coalesced.length() == 0 {
    Literal([])
  } else if coalesced.length() == 1 {
    coalesced[0]
  } else {
    Seq(coalesced)
  }
}

///|
/// Single-level O(N) alternation simplifier (children already simplified): flattens direct
/// `Alt` children, deduplicates small branches via O(1) map lookup, and enforces
/// `max_regex_alt_branches`.
fn simplify_alt_shallow(branches : Array[Expr]) -> Result[Expr, RegexError] {
  let flat : Array[Expr] = []
  let seen : Map[String, Bool] = Map([])
  let push_branch = fn(b : Expr) -> Result[Unit, RegexError] {
    match expr_key_bounded(b, 64) {
      Some(k) => if seen.contains(k) { return Ok(()) } else { seen[k] = true }
      None => ()
    }
    flat.push(b)
    if flat.length() > max_regex_alt_branches {
      return Err(
        UnsupportedFeature(
          "regex alternation exceeds maximum distinct branch limit (\{max_regex_alt_branches})",
        ),
      )
    }
    Ok(())
  }
  for b in branches {
    match b {
      Alt(inner) =>
        for sub in inner {
          match push_branch(sub) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
      _ =>
        match push_branch(b) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
    }
  }
  if flat.length() == 0 {
    Ok(Literal([]))
  } else if flat.length() == 1 {
    Ok(flat[0])
  } else {
    Ok(Alt(flat))
  }
}

///|
fn simplify_repeat_shallow(inner : Expr, min_v : Int32, max_v : Int32?) -> Expr {
  if min_v == 0 && max_v == Some(0) {
    return Literal([])
  }
  match inner {
    Literal(codes) if codes.length() == 0 => Literal([])
    _ =>
      if min_v == 1 && max_v == Some(1) {
        inner
      } else {
        Repeat(inner, min_v, max_v)
      }
  }
}

///|
/// Iteratively encode an `RNode` (including arbitrarily deep generated `RSeq`, `RAlt`,
/// and `RRepeat` trees) into a simplified GBNF `Expr` in O(1) call stack while enforcing
/// `max_regex_compile_steps` and `max_regex_alt_branches`.
fn encode_rnode(
  root : RNode,
  json_string : Bool,
  steps : Ref[Int32],
) -> Result[Expr, RegexError] {
  let tasks : Array[EncodeTask] = [EncNode(root)]
  let out_stack : Array[Expr] = []
  while tasks.length() > 0 {
    match tasks.pop() {
      None => break
      Some(EncNode(node)) => {
        match check_regex_step(steps) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        match node {
          REmpty | RStartAnchor | REndAnchor => out_stack.push(Literal([]))
          RLit(cp) =>
            out_stack.push(
              if json_string {
                encode_lit_json(cp)
              } else {
                Literal([cp])
              },
            )
          RClass(ranges) => {
            steps.val += ranges.length()
            if steps.val > max_regex_compile_steps {
              return Err(
                UnsupportedFeature(
                  "regex compilation complexity budget (\{max_regex_compile_steps}) exceeded",
                ),
              )
            }
            if json_string {
              match encode_charset_json(ranges, steps) {
                Ok(e) => out_stack.push(e)
                Err(e) => return Err(e)
              }
            } else if is_all_unicode_ranges(ranges) {
              out_stack.push(AnyChar)
            } else {
              let comp = complement_ranges(ranges)
              if comp.length() > 0 && comp.length() < ranges.length() {
                out_stack.push(CharClass(comp, true))
              } else if ranges.length() == 1 && ranges[0].start == ranges[0].end {
                out_stack.push(Literal([ranges[0].start]))
              } else {
                out_stack.push(CharClass(ranges, false))
              }
            }
          }
          RSeq(items) => {
            // Iteratively flatten nested RSeq trees without call-stack recursion.
            let flat_nodes : Array[RNode] = []
            let work : Array[RNode] = []
            for i = items.length() - 1; i >= 0; i = i - 1 {
              work.push(items[i])
            }
            while work.length() > 0 {
              match work.pop() {
                None => break
                Some(RSeq(sub)) => {
                  match check_regex_step(steps) {
                    Ok(_) => ()
                    Err(e) => return Err(e)
                  }
                  for i = sub.length() - 1; i >= 0; i = i - 1 {
                    work.push(sub[i])
                  }
                }
                Some(other) => flat_nodes.push(other)
              }
            }
            tasks.push(BuildSeq(flat_nodes.length()))
            for i = flat_nodes.length() - 1; i >= 0; i = i - 1 {
              tasks.push(EncNode(flat_nodes[i]))
            }
          }
          RAlt(branches) => {
            // Iteratively flatten nested RAlt trees without call-stack recursion.
            let flat_nodes : Array[RNode] = []
            let work : Array[RNode] = []
            for i = branches.length() - 1; i >= 0; i = i - 1 {
              work.push(branches[i])
            }
            while work.length() > 0 {
              match work.pop() {
                None => break
                Some(RAlt(sub)) => {
                  match check_regex_step(steps) {
                    Ok(_) => ()
                    Err(e) => return Err(e)
                  }
                  for i = sub.length() - 1; i >= 0; i = i - 1 {
                    work.push(sub[i])
                  }
                }
                Some(other) => flat_nodes.push(other)
              }
            }
            tasks.push(BuildAlt(flat_nodes.length()))
            for i = flat_nodes.length() - 1; i >= 0; i = i - 1 {
              tasks.push(EncNode(flat_nodes[i]))
            }
          }
          RRepeat(inner, min_v, max_v) => {
            tasks.push(BuildRepeat(min_v, max_v))
            tasks.push(EncNode(inner))
          }
        }
      }
      Some(BuildSeq(count)) => {
        let base = out_stack.length() - count
        let items : Array[Expr] = Array(capacity=count)
        for i = base; i < out_stack.length(); i = i + 1 {
          items.push(out_stack[i])
        }
        for _i = 0; _i < count; _i = _i + 1 {
          let _ = out_stack.pop()
        }
        out_stack.push(simplify_seq_shallow(items))
      }
      Some(BuildAlt(count)) => {
        let base = out_stack.length() - count
        let branches : Array[Expr] = Array(capacity=count)
        for i = base; i < out_stack.length(); i = i + 1 {
          branches.push(out_stack[i])
        }
        for _i = 0; _i < count; _i = _i + 1 {
          let _ = out_stack.pop()
        }
        match simplify_alt_shallow(branches) {
          Ok(e) => out_stack.push(e)
          Err(e) => return Err(e)
        }
      }
      Some(BuildRepeat(min_v, max_v)) => {
        let inner = out_stack.pop().unwrap_or(Literal([]))
        out_stack.push(simplify_repeat_shallow(inner, min_v, max_v))
      }
    }
  }
  Ok(out_stack.pop().unwrap_or(Literal([])))
}

///|
/// Internal regex-to-GBNF compiler exposing the cumulative regex work-step counter
/// for shared Layer 1 schema compilation budgeting.
fn regex_to_expr_counted(
  pattern : String,
  json_string~ : Bool = false,
  steps : Ref[Int32],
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
  let buckets = match resolve_anchors(ast, steps) {
    Ok(bs) => bs
    Err(e) => return Err(e)
  }
  if buckets.length() == 0 {
    return Err(UnsupportedFeature("Impossible or mid-pattern anchor in regex"))
  }
  let any_atom = if json_string { json_char_expr() } else { AnyChar }
  let any_star = Repeat(any_atom, 0, None)
  let branches : Array[Expr] = []
  for b in buckets {
    let body = match encode_rnode(b.node, json_string, steps) {
      Ok(e) => e
      Err(e) => return Err(e)
    }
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
    branches.push(simplify_seq_shallow(parts))
  }
  simplify_alt_shallow(branches)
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
  let steps : Ref[Int32] = { val: 0, }
  regex_to_expr_counted(pattern, json_string~, steps)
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
