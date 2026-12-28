///|
/// Maximum backtracking steps allowed during a single `ecma_regex_matches` call.
let ecma_max_steps : Int32 = 200_000

///|
/// Maximum nesting depth allowed in ECMA-262 regex parsing.
let ecma_max_depth : Int32 = 128

///|
/// Maximum live runtime call frames allowed during complex regex backtracking (prevents JS/WASM stack overflow).
let ecma_max_live_frames : Int32 = 280

///|
#derive(Eq)
priv enum EcmaUnicodeProp {
  Letter
  CasedLetter
  UppercaseLetter
  LowercaseLetter
  TitlecaseLetter
  ModifierLetter
  OtherLetter
  Mark
  NonspacingMark
  SpacingMark
  EnclosingMark
  Number
  DecimalDigit
  LetterNumber
  OtherNumber
  Punctuation
  ConnectorPunctuation
  DashPunctuation
  OpenPunctuation
  ClosePunctuation
  InitialPunctuation
  FinalPunctuation
  OtherPunctuation
  Symbol
  MathSymbol
  CurrencySymbol
  ModifierSymbol
  OtherSymbol
  Separator
  SpaceSeparator
  LineSeparator
  ParagraphSeparator
  Other
  Control
  Format
  Surrogate
  PrivateUse
  Unassigned
  Any
  Assigned
  Ascii
  AsciiHexDigit
  WhiteSpace
  Alphabetic
  IdStart
  IdContinue
  HexDigit
  Lowercase
  Uppercase
  DefaultIgnorable
  Dash
  QuotationMark
  Math
  Emoji
  EmojiPresentation
  ExtendedPictographic
  ScriptLatin
  ScriptGreek
  ScriptCyrillic
  ScriptHan
  ScriptHiragana
  ScriptKatakana
  ScriptArabic
  ScriptHebrew
  ScriptDevanagari
  ScriptHangul
  ScriptThai
  ScriptCommon
  ScriptInherited
  ScriptExtLatin
  ScriptExtGreek
  ScriptExtCyrillic
  ScriptExtHan
  ScriptExtHiragana
  ScriptExtKatakana
  ScriptExtArabic
  ScriptExtHebrew
  ScriptExtDevanagari
  ScriptExtHangul
  ScriptExtThai
  ScriptExtCommon
  ScriptExtInherited
}

///|
#derive(Eq)
priv enum EcmaClassItem {
  Single(Int32)
  Range(Int32, Int32)
  Digit(Bool)
  Word(Bool)
  Space(Bool)
  Prop(Bool, EcmaUnicodeProp)
}

///|
priv enum EcmaNode {
  EEmpty
  ELit(Int32)
  EDot
  ECharClass(Bool, Array[CharRange], Array[EcmaClassItem])
  EUnicodeProp(Bool, EcmaUnicodeProp)
  EStartAnchor
  EEndAnchor
  EWordBoundary(Bool)
  ESeq(Array[EcmaNode])
  EAlt(Array[EcmaNode], Bool, Bool)
  EGroup(Int32, EcmaNode)
  ERepeat(EcmaNode, Int32, Int32?, Bool, Int32, Int32, Bool)
  ELookahead(Bool, EcmaNode, Bool)
  ELookbehind(Bool, EcmaNode, Bool)
  EBackref(Int32)
  ENamedBackref(String)
}

///|
priv enum EcmaClassAtom {
  AtomCp(Int32)
  AtomItem(EcmaClassItem)
}

///|
priv struct EcmaRegex {
  root : EcmaNode
  num_groups : Int32
  anchored_start : Bool
}

///|
priv struct EcmaParser {
  chars : Array[Char]
  mut pos : Int32
  mut depth : Int32
  mut group_count : Int32
  named_groups : Map[String, Int32]
}

///|
fn EcmaParser::new(pattern : String) -> EcmaParser {
  {
    chars: pattern.to_array(),
    pos: 0,
    depth: 0,
    group_count: 0,
    named_groups: Map([]),
  }
}

///|
fn EcmaParser::peek(self : EcmaParser) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn EcmaParser::peek_at(self : EcmaParser, delta : Int32) -> Char? {
  let idx = self.pos + delta
  if idx >= 0 && idx < self.chars.length() {
    Some(self.chars[idx])
  } else {
    None
  }
}

///|
fn EcmaParser::advance(self : EcmaParser) -> Char? {
  if self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    self.pos += 1
    Some(c)
  } else {
    None
  }
}

///|
fn ecma_hex_val(c : Char) -> Int32? {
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
fn ecma_is_ascii_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn ecma_is_syntax_char(c : Char) -> Bool {
  match c {
    '^'
    | '$'
    | '\\'
    | '.'
    | '*'
    | '+'
    | '?'
    | '('
    | ')'
    | '['
    | ']'
    | '{'
    | '}'
    | '|'
    | '/' => true
    _ => false
  }
}

///|
fn ecma_is_line_terminator(cp : Int32) -> Bool {
  cp == 0x0A || cp == 0x0D || cp == 0x2028 || cp == 0x2029
}

///|
fn ecma_is_digit(cp : Int32) -> Bool {
  cp >= 0x30 && cp <= 0x39
}

///|
fn ecma_is_word(cp : Int32) -> Bool {
  (cp >= 0x30 && cp <= 0x39) ||
  (cp >= 0x41 && cp <= 0x5A) ||
  (cp >= 0x61 && cp <= 0x7A) ||
  cp == 0x5F
}

///|
fn ecma_is_space(cp : Int32) -> Bool {
  cp == 0x09 ||
  cp == 0x0A ||
  cp == 0x0B ||
  cp == 0x0C ||
  cp == 0x0D ||
  cp == 0x20 ||
  cp == 0xA0 ||
  cp == 0x1680 ||
  (cp >= 0x2000 && cp <= 0x200A) ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000 ||
  cp == 0xFEFF
}

///|
fn ecma_match_unicode_prop(prop : EcmaUnicodeProp, cp : Int32) -> Bool {
  match prop {
    Letter =>
      unicode_ranges_contains(ucd_gc_lu, cp) ||
      unicode_ranges_contains(ucd_gc_ll, cp) ||
      unicode_ranges_contains(ucd_gc_lt, cp) ||
      unicode_ranges_contains(ucd_gc_lm, cp) ||
      unicode_ranges_contains(ucd_gc_lo, cp)
    CasedLetter =>
      unicode_ranges_contains(ucd_gc_lu, cp) ||
      unicode_ranges_contains(ucd_gc_ll, cp) ||
      unicode_ranges_contains(ucd_gc_lt, cp)
    UppercaseLetter => unicode_ranges_contains(ucd_gc_lu, cp)
    LowercaseLetter => unicode_ranges_contains(ucd_gc_ll, cp)
    TitlecaseLetter => unicode_ranges_contains(ucd_gc_lt, cp)
    ModifierLetter => unicode_ranges_contains(ucd_gc_lm, cp)
    OtherLetter => unicode_ranges_contains(ucd_gc_lo, cp)
    Mark =>
      unicode_ranges_contains(ucd_gc_mn, cp) ||
      unicode_ranges_contains(ucd_gc_mc, cp) ||
      unicode_ranges_contains(ucd_gc_me, cp)
    NonspacingMark => unicode_ranges_contains(ucd_gc_mn, cp)
    SpacingMark => unicode_ranges_contains(ucd_gc_mc, cp)
    EnclosingMark => unicode_ranges_contains(ucd_gc_me, cp)
    Number =>
      unicode_ranges_contains(ucd_gc_nd, cp) ||
      unicode_ranges_contains(ucd_gc_nl, cp) ||
      unicode_ranges_contains(ucd_gc_no, cp)
    DecimalDigit => unicode_ranges_contains(ucd_gc_nd, cp)
    LetterNumber => unicode_ranges_contains(ucd_gc_nl, cp)
    OtherNumber => unicode_ranges_contains(ucd_gc_no, cp)
    Punctuation =>
      unicode_ranges_contains(ucd_gc_pc, cp) ||
      unicode_ranges_contains(ucd_gc_pd, cp) ||
      unicode_ranges_contains(ucd_gc_ps, cp) ||
      unicode_ranges_contains(ucd_gc_pe, cp) ||
      unicode_ranges_contains(ucd_gc_pi, cp) ||
      unicode_ranges_contains(ucd_gc_pf, cp) ||
      unicode_ranges_contains(ucd_gc_po, cp)
    ConnectorPunctuation => unicode_ranges_contains(ucd_gc_pc, cp)
    DashPunctuation => unicode_ranges_contains(ucd_gc_pd, cp)
    OpenPunctuation => unicode_ranges_contains(ucd_gc_ps, cp)
    ClosePunctuation => unicode_ranges_contains(ucd_gc_pe, cp)
    InitialPunctuation => unicode_ranges_contains(ucd_gc_pi, cp)
    FinalPunctuation => unicode_ranges_contains(ucd_gc_pf, cp)
    OtherPunctuation => unicode_ranges_contains(ucd_gc_po, cp)
    Symbol =>
      unicode_ranges_contains(ucd_gc_sm, cp) ||
      unicode_ranges_contains(ucd_gc_sc, cp) ||
      unicode_ranges_contains(ucd_gc_sk, cp) ||
      unicode_ranges_contains(ucd_gc_so, cp)
    MathSymbol => unicode_ranges_contains(ucd_gc_sm, cp)
    CurrencySymbol => unicode_ranges_contains(ucd_gc_sc, cp)
    ModifierSymbol => unicode_ranges_contains(ucd_gc_sk, cp)
    OtherSymbol => unicode_ranges_contains(ucd_gc_so, cp)
    Separator =>
      unicode_ranges_contains(ucd_gc_zs, cp) ||
      unicode_ranges_contains(ucd_gc_zl, cp) ||
      unicode_ranges_contains(ucd_gc_zp, cp)
    SpaceSeparator => unicode_ranges_contains(ucd_gc_zs, cp)
    LineSeparator => unicode_ranges_contains(ucd_gc_zl, cp)
    ParagraphSeparator => unicode_ranges_contains(ucd_gc_zp, cp)
    Other =>
      unicode_ranges_contains(ucd_gc_cc, cp) ||
      unicode_ranges_contains(ucd_gc_cf, cp) ||
      unicode_ranges_contains(ucd_gc_co, cp) ||
      unicode_ranges_contains(ucd_gc_cn, cp)
    Control => unicode_ranges_contains(ucd_gc_cc, cp)
    Format => unicode_ranges_contains(ucd_gc_cf, cp)
    Surrogate => false
    PrivateUse => unicode_ranges_contains(ucd_gc_co, cp)
    Unassigned => unicode_ranges_contains(ucd_gc_cn, cp)
    Any => cp >= 0 && cp <= 0x10FFFF
    Assigned => !unicode_ranges_contains(ucd_gc_cn, cp)
    Ascii => cp >= 0 && cp <= 0x7F
    AsciiHexDigit =>
      (cp >= 0x30 && cp <= 0x39) ||
      (cp >= 0x41 && cp <= 0x46) ||
      (cp >= 0x61 && cp <= 0x66)
    WhiteSpace => unicode_ranges_contains(ucd_bin_white_space, cp)
    Alphabetic => unicode_ranges_contains(ucd_bin_alphabetic, cp)
    IdStart => unicode_ranges_contains(ucd_bin_id_start, cp)
    IdContinue => unicode_ranges_contains(ucd_bin_id_continue, cp)
    HexDigit => unicode_ranges_contains(ucd_bin_hex_digit, cp)
    Lowercase => unicode_ranges_contains(ucd_bin_lowercase, cp)
    Uppercase => unicode_ranges_contains(ucd_bin_uppercase, cp)
    DefaultIgnorable => unicode_ranges_contains(ucd_bin_default_ignorable, cp)
    Dash => unicode_ranges_contains(ucd_bin_dash, cp)
    QuotationMark => unicode_ranges_contains(ucd_bin_quotation_mark, cp)
    Math => unicode_ranges_contains(ucd_bin_math, cp)
    Emoji => unicode_ranges_contains(ucd_bin_emoji, cp)
    EmojiPresentation => unicode_ranges_contains(ucd_bin_emoji_presentation, cp)
    ExtendedPictographic =>
      unicode_ranges_contains(ucd_bin_extended_pictographic, cp)
    ScriptLatin => unicode_ranges_contains(ucd_sc_latin, cp)
    ScriptGreek => unicode_ranges_contains(ucd_sc_greek, cp)
    ScriptCyrillic => unicode_ranges_contains(ucd_sc_cyrillic, cp)
    ScriptHan => unicode_ranges_contains(ucd_sc_han, cp)
    ScriptHiragana => unicode_ranges_contains(ucd_sc_hiragana, cp)
    ScriptKatakana => unicode_ranges_contains(ucd_sc_katakana, cp)
    ScriptArabic => unicode_ranges_contains(ucd_sc_arabic, cp)
    ScriptHebrew => unicode_ranges_contains(ucd_sc_hebrew, cp)
    ScriptDevanagari => unicode_ranges_contains(ucd_sc_devanagari, cp)
    ScriptHangul => unicode_ranges_contains(ucd_sc_hangul, cp)
    ScriptThai => unicode_ranges_contains(ucd_sc_thai, cp)
    ScriptCommon => unicode_ranges_contains(ucd_sc_common, cp)
    ScriptInherited => unicode_ranges_contains(ucd_sc_inherited, cp)
    ScriptExtLatin => unicode_ranges_contains(ucd_scx_latin, cp)
    ScriptExtGreek => unicode_ranges_contains(ucd_scx_greek, cp)
    ScriptExtCyrillic => unicode_ranges_contains(ucd_scx_cyrillic, cp)
    ScriptExtHan => unicode_ranges_contains(ucd_scx_han, cp)
    ScriptExtHiragana => unicode_ranges_contains(ucd_scx_hiragana, cp)
    ScriptExtKatakana => unicode_ranges_contains(ucd_scx_katakana, cp)
    ScriptExtArabic => unicode_ranges_contains(ucd_scx_arabic, cp)
    ScriptExtHebrew => unicode_ranges_contains(ucd_scx_hebrew, cp)
    ScriptExtDevanagari => unicode_ranges_contains(ucd_scx_devanagari, cp)
    ScriptExtHangul => unicode_ranges_contains(ucd_scx_hangul, cp)
    ScriptExtThai => unicode_ranges_contains(ucd_scx_thai, cp)
    ScriptExtCommon => unicode_ranges_contains(ucd_scx_common, cp)
    ScriptExtInherited => unicode_ranges_contains(ucd_scx_inherited, cp)
  }
}

///|
fn ecma_parse_gc_name(name : String) -> EcmaUnicodeProp? {
  match name {
    "L" | "Letter" => Some(Letter)
    "LC" | "Cased_Letter" => Some(CasedLetter)
    "Lu" | "Uppercase_Letter" => Some(UppercaseLetter)
    "Ll" | "Lowercase_Letter" => Some(LowercaseLetter)
    "Lt" | "Titlecase_Letter" => Some(TitlecaseLetter)
    "Lm" | "Modifier_Letter" => Some(ModifierLetter)
    "Lo" | "Other_Letter" => Some(OtherLetter)
    "M" | "Mark" | "Combining_Mark" => Some(Mark)
    "Mn" | "Nonspacing_Mark" => Some(NonspacingMark)
    "Mc" | "Spacing_Mark" => Some(SpacingMark)
    "Me" | "Enclosing_Mark" => Some(EnclosingMark)
    "N" | "Number" => Some(Number)
    "Nd" | "Decimal_Number" | "digit" => Some(DecimalDigit)
    "Nl" | "Letter_Number" => Some(LetterNumber)
    "No" | "Other_Number" => Some(OtherNumber)
    "P" | "Punctuation" | "punct" => Some(Punctuation)
    "Pc" | "Connector_Punctuation" => Some(ConnectorPunctuation)
    "Pd" | "Dash_Punctuation" => Some(DashPunctuation)
    "Ps" | "Open_Punctuation" => Some(OpenPunctuation)
    "Pe" | "Close_Punctuation" => Some(ClosePunctuation)
    "Pi" | "Initial_Punctuation" => Some(InitialPunctuation)
    "Pf" | "Final_Punctuation" => Some(FinalPunctuation)
    "Po" | "Other_Punctuation" => Some(OtherPunctuation)
    "S" | "Symbol" => Some(Symbol)
    "Sm" | "Math_Symbol" => Some(MathSymbol)
    "Sc" | "Currency_Symbol" => Some(CurrencySymbol)
    "Sk" | "Modifier_Symbol" => Some(ModifierSymbol)
    "So" | "Other_Symbol" => Some(OtherSymbol)
    "Z" | "Separator" => Some(Separator)
    "Zs" | "Space_Separator" => Some(SpaceSeparator)
    "Zl" | "Line_Separator" => Some(LineSeparator)
    "Zp" | "Paragraph_Separator" => Some(ParagraphSeparator)
    "C" | "Other" => Some(Other)
    "Cc" | "Control" | "cntrl" => Some(Control)
    "Cf" | "Format" => Some(Format)
    "Cs" | "Surrogate" => Some(Surrogate)
    "Co" | "Private_Use" => Some(PrivateUse)
    "Cn" | "Unassigned" => Some(Unassigned)
    _ => None
  }
}

///|
fn ecma_parse_prop_name(raw : String) -> EcmaUnicodeProp? {
  // Handle Script= / sc= separately from Script_Extensions= / scx=
  if raw.has_prefix("Script=") || raw.has_prefix("sc=") {
    let eq_idx = if raw.has_prefix("Script=") { 7 } else { 3 }
    let sc = raw.unsafe_substring(start=eq_idx, end=raw.length())
    return match sc {
      "Latin" | "Latn" => Some(ScriptLatin)
      "Greek" | "Grek" => Some(ScriptGreek)
      "Cyrillic" | "Cyrl" => Some(ScriptCyrillic)
      "Han" | "Hani" => Some(ScriptHan)
      "Hiragana" | "Hira" => Some(ScriptHiragana)
      "Katakana" | "Kana" => Some(ScriptKatakana)
      "Arabic" | "Arab" => Some(ScriptArabic)
      "Hebrew" | "Hebr" => Some(ScriptHebrew)
      "Devanagari" | "Deva" => Some(ScriptDevanagari)
      "Hangul" | "Hang" => Some(ScriptHangul)
      "Thai" => Some(ScriptThai)
      "Common" | "Zyyy" => Some(ScriptCommon)
      "Inherited" | "Zinh" | "Qaai" => Some(ScriptInherited)
      _ => None
    }
  }
  if raw.has_prefix("Script_Extensions=") || raw.has_prefix("scx=") {
    let eq_idx = if raw.has_prefix("Script_Extensions=") { 18 } else { 4 }
    let sc = raw.unsafe_substring(start=eq_idx, end=raw.length())
    return match sc {
      "Latin" | "Latn" => Some(ScriptExtLatin)
      "Greek" | "Grek" => Some(ScriptExtGreek)
      "Cyrillic" | "Cyrl" => Some(ScriptExtCyrillic)
      "Han" | "Hani" => Some(ScriptExtHan)
      "Hiragana" | "Hira" => Some(ScriptExtHiragana)
      "Katakana" | "Kana" => Some(ScriptExtKatakana)
      "Arabic" | "Arab" => Some(ScriptExtArabic)
      "Hebrew" | "Hebr" => Some(ScriptExtHebrew)
      "Devanagari" | "Deva" => Some(ScriptExtDevanagari)
      "Hangul" | "Hang" => Some(ScriptExtHangul)
      "Thai" => Some(ScriptExtThai)
      "Common" | "Zyyy" => Some(ScriptExtCommon)
      "Inherited" | "Zinh" | "Qaai" => Some(ScriptExtInherited)
      _ => None
    }
  }
  // Strictly scope `General_Category=` / `gc=` to General Category values only
  if raw.has_prefix("General_Category=") {
    let gc = raw.unsafe_substring(start=17, end=raw.length())
    return ecma_parse_gc_name(gc)
  }
  if raw.has_prefix("gc=") {
    let gc = raw.unsafe_substring(start=3, end=raw.length())
    return ecma_parse_gc_name(gc)
  }
  match ecma_parse_gc_name(raw) {
    Some(p) => return Some(p)
    None => ()
  }
  match raw {
    "Any" => Some(Any)
    "Assigned" => Some(Assigned)
    "ASCII" => Some(Ascii)
    "ASCII_Hex_Digit" | "AHex" => Some(AsciiHexDigit)
    "White_Space" | "WSpace" | "space" => Some(WhiteSpace)
    "Alphabetic" | "Alpha" => Some(Alphabetic)
    "ID_Start" | "IDS" => Some(IdStart)
    "ID_Continue" | "IDC" => Some(IdContinue)
    "Hex_Digit" | "Hex" => Some(HexDigit)
    "Lowercase" | "Lower" => Some(Lowercase)
    "Uppercase" | "Upper" => Some(Uppercase)
    "Default_Ignorable_Code_Point" | "DI" => Some(DefaultIgnorable)
    "Dash" => Some(Dash)
    "Quotation_Mark" | "QMark" => Some(QuotationMark)
    "Math" => Some(Math)
    "Emoji" => Some(Emoji)
    "Emoji_Presentation" | "EPres" => Some(EmojiPresentation)
    "Extended_Pictographic" | "ExtPict" => Some(ExtendedPictographic)
    _ => None
  }
}

///|
fn EcmaParser::read_fixed_hex(self : EcmaParser, count : Int32) -> Int32? {
  let mut val = 0
  for i = 0; i < count; i = i + 1 {
    match self.advance() {
      Some(c) =>
        match ecma_hex_val(c) {
          Some(d) => val = (val << 4) | d
          None => return None
        }
      None => return None
    }
  }
  Some(val)
}

///|
/// Parse `\uHHHH` (combining UTF-16 surrogate pairs `\uD800..\uDBFF\uDC00..\uDFFF`)
/// or `\u{H+}` after `\u` has been consumed.
fn EcmaParser::read_unicode_escape(self : EcmaParser) -> Result[Int32, String] {
  match self.peek() {
    Some('{') => {
      let _ = self.advance()
      let mut val = 0
      let mut digits = 0
      while true {
        match self.advance() {
          Some('}') => break
          Some(c) =>
            match ecma_hex_val(c) {
              Some(d) => {
                digits += 1
                if val <= 0x10FFFF {
                  val = (val << 4) | d
                }
              }
              None => return Err("invalid hex digit in \\u{...} escape")
            }
          None => return Err("unterminated \\u{...} escape")
        }
      }
      if digits == 0 || val > 0x10FFFF {
        return Err("unicode escape out of range")
      }
      Ok(val)
    }
    _ =>
      match self.read_fixed_hex(4) {
        None => Err("invalid \\uHHHH escape")
        Some(hi) => {
          // Combine surrogate pair if high surrogate is followed by \u<low surrogate>
          if hi >= 0xD800 && hi <= 0xDBFF {
            let saved = self.pos
            if self.peek() == Some('\\') && self.peek_at(1) == Some('u') {
              let _ = self.advance()
              let _ = self.advance()
              match self.peek() {
                Some('{') => self.pos = saved
                _ =>
                  match self.read_fixed_hex(4) {
                    Some(lo) if lo >= 0xDC00 && lo <= 0xDFFF => {
                      let combined = ((hi - 0xD800) << 10) +
                        (lo - 0xDC00) +
                        0x10000
                      return Ok(combined)
                    }
                    _ => self.pos = saved
                  }
              }
            }
          }
          Ok(hi)
        }
      }
  }
}

///|
/// Parse `{PropName}` after `\p` or `\P`.
fn EcmaParser::read_unicode_prop(
  self : EcmaParser,
) -> Result[EcmaUnicodeProp, String] {
  if self.advance() != Some('{') {
    return Err("expected '{' after \\p or \\P")
  }
  let buf = StringBuilder()
  let mut closed = false
  while true {
    match self.advance() {
      Some('}') => {
        closed = true
        break
      }
      Some(c) => buf.write_char(c)
      None => break
    }
  }
  if !closed {
    return Err("unterminated unicode property escape")
  }
  let name = buf.to_string()
  match ecma_parse_prop_name(name) {
    Some(prop) => Ok(prop)
    None => Err("unknown unicode property '\{name}'")
  }
}

///|
/// Parse ECMA-262 `RegExpIdentifierName` up to `'>'` (enforcing `ID_Start` / `$`
/// / `_` on the first scalar, `ID_Continue` / `$` / ZWNJ / ZWJ on subsequent
/// scalars, and `\uXXXX` / `\u{...}` Unicode escape sequences).
fn EcmaParser::read_group_name(self : EcmaParser) -> Result[String, String] {
  let buf = StringBuilder()
  let mut first = true
  let mut closed = false
  while true {
    match self.advance() {
      Some('>') => {
        closed = true
        break
      }
      Some(c) => {
        let cp = if c == '\\' {
          match self.advance() {
            Some('u') =>
              match self.read_unicode_escape() {
                Ok(u) =>
                  if u >= 0xD800 && u <= 0xDFFF {
                    return Err("lone surrogate in group name")
                  } else {
                    u
                  }
                Err(e) => return Err(e)
              }
            _ => return Err("invalid escape in group name")
          }
        } else {
          c.to_int()
        }
        let ok = if first {
          cp == 0x24 || cp == 0x5F || ecma_match_unicode_prop(IdStart, cp)
        } else {
          cp == 0x24 ||
          cp == 0x5F ||
          cp == 0x200C ||
          cp == 0x200D ||
          ecma_match_unicode_prop(IdContinue, cp)
        }
        if !ok {
          return Err("invalid character in group name")
        }
        buf.write_char(Int32::unsafe_to_char(cp))
        first = false
      }
      None => break
    }
  }
  if !closed || first {
    return Err("invalid or unterminated group name")
  }
  Ok(buf.to_string())
}

///|
/// Parse a single class atom inside `[...]`.
fn EcmaParser::read_class_atom(
  self : EcmaParser,
) -> Result[EcmaClassAtom, String] {
  match self.advance() {
    None => Err("unterminated character class")
    Some('\\') =>
      match self.advance() {
        None => Err("trailing backslash in character class")
        Some('d') => Ok(AtomItem(Digit(false)))
        Some('D') => Ok(AtomItem(Digit(true)))
        Some('w') => Ok(AtomItem(Word(false)))
        Some('W') => Ok(AtomItem(Word(true)))
        Some('s') => Ok(AtomItem(Space(false)))
        Some('S') => Ok(AtomItem(Space(true)))
        Some('p') =>
          match self.read_unicode_prop() {
            Ok(prop) => Ok(AtomItem(Prop(false, prop)))
            Err(e) => Err(e)
          }
        Some('P') =>
          match self.read_unicode_prop() {
            Ok(prop) => Ok(AtomItem(Prop(true, prop)))
            Err(e) => Err(e)
          }
        Some('b') => Ok(AtomCp(0x08))
        Some('f') => Ok(AtomCp(0x0C))
        Some('n') => Ok(AtomCp(0x0A))
        Some('r') => Ok(AtomCp(0x0D))
        Some('t') => Ok(AtomCp(0x09))
        Some('v') => Ok(AtomCp(0x0B))
        Some('0') =>
          match self.peek() {
            Some(d) if ecma_is_ascii_digit(d) =>
              Err("invalid decimal escape in character class")
            _ => Ok(AtomCp(0x00))
          }
        Some('c') =>
          match self.advance() {
            Some(c) if (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') =>
              Ok(AtomCp(c.to_int() % 32))
            _ => Err("invalid control escape \\c in character class")
          }
        Some('x') =>
          match self.read_fixed_hex(2) {
            Some(v) => Ok(AtomCp(v))
            None => Err("invalid \\xHH escape in character class")
          }
        Some('u') =>
          match self.read_unicode_escape() {
            Ok(v) => Ok(AtomCp(v))
            Err(e) => Err(e)
          }
        Some('-') => Ok(AtomCp(0x2D))
        Some(c) if ecma_is_syntax_char(c) => Ok(AtomCp(c.to_int()))
        Some(_) => Err("invalid escape in character class")
      }
    Some(c) => Ok(AtomCp(c.to_int()))
  }
}

///|
/// Parse `[...]` or `[^...]` after `[` has been consumed.
fn EcmaParser::parse_char_class(self : EcmaParser) -> Result[EcmaNode, String] {
  let mut negated = false
  if self.peek() == Some('^') {
    let _ = self.advance()
    negated = true
  }
  let items : Array[EcmaClassItem] = []
  while true {
    match self.peek() {
      None => return Err("unterminated character class")
      Some(']') => {
        let _ = self.advance()
        break
      }
      _ => {
        let first = match self.read_class_atom() {
          Ok(a) => a
          Err(e) => return Err(e)
        }
        // Check for range `first - second`
        if self.peek() == Some('-') && self.peek_at(1) != Some(']') {
          let _ = self.advance() // consume '-'
          let second = match self.read_class_atom() {
            Ok(a) => a
            Err(e) => return Err(e)
          }
          match (first, second) {
            (AtomCp(lo), AtomCp(hi)) => {
              if lo > hi {
                return Err("character class range out of order")
              }
              items.push(Range(lo, hi))
            }
            _ => return Err("invalid character class range")
          }
        } else {
          match first {
            AtomCp(cp) => items.push(Single(cp))
            AtomItem(item) => items.push(item)
          }
        }
      }
    }
  }
  let raw_ranges : Array[CharRange] = []
  let extras : Array[EcmaClassItem] = []
  for item in items {
    match item {
      Single(cp) => raw_ranges.push({ start: cp, end: cp, })
      Range(lo, hi) => raw_ranges.push({ start: lo, end: hi, })
      _ => if !extras.contains(item) { extras.push(item) }
    }
  }
  Ok(ECharClass(negated, normalize_ranges(raw_ranges), extras))
}

///|
/// Parse an escape sequence outside a character class after `\` has been consumed.
fn EcmaParser::parse_escape_outside(
  self : EcmaParser,
) -> Result[EcmaNode, String] {
  match self.advance() {
    None => Err("trailing backslash")
    Some('b') => Ok(EWordBoundary(true))
    Some('B') => Ok(EWordBoundary(false))
    Some('d') => Ok(ECharClass(false, [], [Digit(false)]))
    Some('D') => Ok(ECharClass(false, [], [Digit(true)]))
    Some('w') => Ok(ECharClass(false, [], [Word(false)]))
    Some('W') => Ok(ECharClass(false, [], [Word(true)]))
    Some('s') => Ok(ECharClass(false, [], [Space(false)]))
    Some('S') => Ok(ECharClass(false, [], [Space(true)]))
    Some('p') =>
      match self.read_unicode_prop() {
        Ok(prop) => Ok(EUnicodeProp(false, prop))
        Err(e) => Err(e)
      }
    Some('P') =>
      match self.read_unicode_prop() {
        Ok(prop) => Ok(EUnicodeProp(true, prop))
        Err(e) => Err(e)
      }
    Some('f') => Ok(ELit(0x0C))
    Some('n') => Ok(ELit(0x0A))
    Some('r') => Ok(ELit(0x0D))
    Some('t') => Ok(ELit(0x09))
    Some('v') => Ok(ELit(0x0B))
    Some('0') =>
      match self.peek() {
        Some(d) if ecma_is_ascii_digit(d) =>
          Err("octal escapes are not allowed in unicode mode")
        _ => Ok(ELit(0x00))
      }
    Some(c) if c >= '1' && c <= '9' => {
      let mut n = c.to_int() - 48
      while true {
        match self.peek() {
          Some(d) if ecma_is_ascii_digit(d) => {
            let _ = self.advance()
            if n < 1_000_000 {
              n = n * 10 + (d.to_int() - 48)
            }
          }
          _ => break
        }
      }
      Ok(EBackref(n))
    }
    Some('k') => {
      if self.advance() != Some('<') {
        return Err("expected '<' after \\k")
      }
      match self.read_group_name() {
        Ok(name) => Ok(ENamedBackref(name))
        Err(e) => Err(e)
      }
    }
    Some('c') =>
      match self.advance() {
        Some(c) if (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') =>
          Ok(ELit(c.to_int() % 32))
        _ => Err("invalid control escape \\c")
      }
    Some('x') =>
      match self.read_fixed_hex(2) {
        Some(v) => Ok(ELit(v))
        None => Err("invalid \\xHH escape")
      }
    Some('u') =>
      match self.read_unicode_escape() {
        Ok(v) => Ok(ELit(v))
        Err(e) => Err(e)
      }
    Some(c) if ecma_is_syntax_char(c) => Ok(ELit(c.to_int()))
    Some(_) => Err("invalid identity escape in unicode mode")
  }
}

///|
/// Parse a parenthesized group or assertion after `(` has been consumed.
fn EcmaParser::parse_group(self : EcmaParser) -> Result[EcmaNode, String] {
  if self.depth >= ecma_max_depth {
    return Err("regex nesting depth exceeded")
  }
  self.depth += 1
  let result : Result[EcmaNode, String] = match self.peek() {
    Some('?') => {
      let _ = self.advance()
      match self.peek() {
        Some(':') => {
          let _ = self.advance()
          match self.parse_alt() {
            Ok(inner) => Ok(EGroup(0, inner))
            Err(e) => Err(e)
          }
        }
        Some('=') => {
          let _ = self.advance()
          match self.parse_alt() {
            Ok(inner) => Ok(ELookahead(true, inner, false))
            Err(e) => Err(e)
          }
        }
        Some('!') => {
          let _ = self.advance()
          match self.parse_alt() {
            Ok(inner) => Ok(ELookahead(false, inner, false))
            Err(e) => Err(e)
          }
        }
        Some('<') => {
          let _ = self.advance()
          match self.peek() {
            Some('=') => {
              let _ = self.advance()
              match self.parse_alt() {
                Ok(inner) => Ok(ELookbehind(true, inner, false))
                Err(e) => Err(e)
              }
            }
            Some('!') => {
              let _ = self.advance()
              match self.parse_alt() {
                Ok(inner) => Ok(ELookbehind(false, inner, false))
                Err(e) => Err(e)
              }
            }
            _ =>
              match self.read_group_name() {
                Err(e) => Err(e)
                Ok(name) => {
                  if self.named_groups.contains(name) {
                    return Err("duplicate capture group name '\{name}'")
                  }
                  self.group_count += 1
                  let gid = self.group_count
                  self.named_groups[name] = gid
                  match self.parse_alt() {
                    Ok(inner) => Ok(EGroup(gid, inner))
                    Err(e) => Err(e)
                  }
                }
              }
          }
        }
        _ => Err("invalid group syntax '(?...'")
      }
    }
    _ => {
      self.group_count += 1
      let gid = self.group_count
      match self.parse_alt() {
        Ok(inner) => Ok(EGroup(gid, inner))
        Err(e) => Err(e)
      }
    }
  }
  self.depth -= 1
  match result {
    Err(e) => Err(e)
    Ok(node) =>
      if self.advance() != Some(')') {
        Err("unclosed group '('")
      } else {
        Ok(node)
      }
  }
}

///|
/// Compare two canonical unsigned decimal digit strings (no leading zeros except `"0"`).
fn compare_decimal_digits(a : String, b : String) -> Int32 {
  if a.length() != b.length() {
    return if a.length() < b.length() { -1 } else { 1 }
  }
  let n = a.length()
  for i = 0; i < n; i = i + 1 {
    let ca = a[i]
    let cb = b[i]
    if ca != cb {
      return if ca < cb { -1 } else { 1 }
    }
  }
  0
}

///|
fn EcmaParser::read_quant_uint(self : EcmaParser) -> (Int32, String)? {
  let mut val : Int32 = 0
  let mut count = 0
  let digits = StringBuilder()
  let mut seen_nonzero = false
  while true {
    match self.peek() {
      Some(c) if ecma_is_ascii_digit(c) => {
        let _ = self.advance()
        count += 1
        if c != '0' {
          seen_nonzero = true
        }
        if seen_nonzero {
          digits.write_char(c)
        }
        let d = c.to_int() - 48
        if val < 100_000_000 {
          let next = val * 10 + d
          val = if next > 100_000_000 { 100_000_000 } else { next }
        }
      }
      _ => break
    }
  }
  if count == 0 {
    None
  } else {
    let canon = if seen_nonzero { digits.to_string() } else { "0" }
    Some((val, canon))
  }
}

///|
fn EcmaParser::parse_brace_quant(
  self : EcmaParser,
) -> Result[(Int32, Int32?), String] {
  // '{' already consumed
  let (min_v, min_digits) = match self.read_quant_uint() {
    Some(pair) => pair
    None => return Err("invalid brace quantifier")
  }
  match self.advance() {
    Some('}') => Ok((min_v, Some(min_v)))
    Some(',') =>
      if self.peek() == Some('}') {
        let _ = self.advance()
        Ok((min_v, None))
      } else {
        let (max_v, max_digits) = match self.read_quant_uint() {
          Some(pair) => pair
          None => return Err("invalid brace quantifier upper bound")
        }
        if self.advance() != Some('}') {
          return Err("unterminated brace quantifier")
        }
        if compare_decimal_digits(max_digits, min_digits) < 0 {
          return Err("quantifier range out of order")
        }
        Ok((min_v, Some(max_v)))
      }
    _ => Err("unterminated brace quantifier")
  }
}

///|
fn ecma_is_assertion(node : EcmaNode) -> Bool {
  match node {
    EStartAnchor
    | EEndAnchor
    | EWordBoundary(_)
    | ELookahead(_, _, _)
    | ELookbehind(_, _, _) => true
    _ => false
  }
}

///|
fn EcmaParser::parse_term(self : EcmaParser) -> Result[EcmaNode, String] {
  let g_start = self.group_count + 1
  let atom = match self.peek() {
    None | Some('|') | Some(')') => return Ok(EEmpty)
    Some('*') | Some('+') | Some('?') | Some('{') =>
      return Err("nothing to repeat")
    Some('}') | Some(']') => return Err("lone closing delimiter")
    Some('^') => {
      let _ = self.advance()
      EStartAnchor
    }
    Some('$') => {
      let _ = self.advance()
      EEndAnchor
    }
    Some('.') => {
      let _ = self.advance()
      EDot
    }
    Some('[') => {
      let _ = self.advance()
      match self.parse_char_class() {
        Ok(n) => n
        Err(e) => return Err(e)
      }
    }
    Some('(') => {
      let _ = self.advance()
      match self.parse_group() {
        Ok(n) => n
        Err(e) => return Err(e)
      }
    }
    Some('\\') => {
      let _ = self.advance()
      match self.parse_escape_outside() {
        Ok(n) => n
        Err(e) => return Err(e)
      }
    }
    Some(c) => {
      let _ = self.advance()
      ELit(c.to_int())
    }
  }
  let g_end = self.group_count
  // Check for quantifier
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
    Some('{') => {
      let _ = self.advance()
      match self.parse_brace_quant() {
        Ok(q) => Some(q)
        Err(e) => return Err(e)
      }
    }
    _ => None
  }
  match quant {
    None => Ok(atom)
    Some((min_v, max_v)) => {
      if ecma_is_assertion(atom) {
        return Err("assertion cannot be quantified")
      }
      let greedy = if self.peek() == Some('?') {
        let _ = self.advance()
        false
      } else {
        true
      }
      // Reject chained quantifiers like `a**`, `a+?+`, `a{1}{2}`
      match self.peek() {
        Some('*') | Some('+') | Some('?') | Some('{') =>
          return Err("unexpected repeated quantifier")
        _ => ()
      }
      Ok(ERepeat(atom, min_v, max_v, greedy, g_start, g_end, false))
    }
  }
}

///|
fn EcmaParser::parse_seq(self : EcmaParser) -> Result[EcmaNode, String] {
  let items : Array[EcmaNode] = []
  while true {
    match self.peek() {
      None | Some('|') | Some(')') => break
      _ =>
        match self.parse_term() {
          Ok(term) => items.push(term)
          Err(e) => return Err(e)
        }
    }
  }
  if items.length() == 0 {
    Ok(EEmpty)
  } else if items.length() == 1 {
    Ok(items[0])
  } else {
    Ok(ESeq(items))
  }
}

///|
fn EcmaParser::parse_alt(self : EcmaParser) -> Result[EcmaNode, String] {
  let branches : Array[EcmaNode] = []
  match self.parse_seq() {
    Ok(seq) => branches.push(seq)
    Err(e) => return Err(e)
  }
  while self.peek() == Some('|') {
    let _ = self.advance()
    match self.parse_seq() {
      Ok(seq) => branches.push(seq)
      Err(e) => return Err(e)
    }
  }
  if branches.length() == 1 {
    Ok(branches[0])
  } else {
    Ok(EAlt(branches, false, false))
  }
}

///|
/// Resolve named backreferences and validate numeric backreference indices.

///|
fn ecma_node_has_captures(node : EcmaNode) -> Bool {
  match node {
    EGroup(gid, inner) => gid > 0 || ecma_node_has_captures(inner)
    ESeq(items) => {
      for item in items {
        if ecma_node_has_captures(item) {
          return true
        }
      }
      false
    }
    EAlt(branches, _, _) => {
      for br in branches {
        if ecma_node_has_captures(br) {
          return true
        }
      }
      false
    }
    ERepeat(body, _, _, _, g_lo, g_hi, _) =>
      g_lo <= g_hi || ecma_node_has_captures(body)
    ELookahead(_, inner, _) | ELookbehind(_, inner, _) =>
      ecma_node_has_captures(inner)
    _ => false
  }
}

///|
fn ecma_resolve_refs(
  node : EcmaNode,
  num_groups : Int32,
  named_groups : Map[String, Int32],
) -> Result[EcmaNode, String] {
  match node {
    EBackref(n) =>
      if n < 1 || n > num_groups {
        Err("backreference \\\{n} out of range")
      } else {
        Ok(EBackref(n))
      }
    ENamedBackref(name) =>
      match named_groups.get(name) {
        Some(gid) => Ok(EBackref(gid))
        None => Err("unknown named backreference '\\k<\{name}>'")
      }
    ESeq(items) => {
      let out : Array[EcmaNode] = []
      for item in items {
        match ecma_resolve_refs(item, num_groups, named_groups) {
          Ok(n) => out.push(n)
          Err(e) => return Err(e)
        }
      }
      Ok(ESeq(out))
    }
    EAlt(branches, _, _) => {
      let out : Array[EcmaNode] = []
      let mut all_single = branches.length() > 0
      let mut any_caps = false
      for br in branches {
        match ecma_resolve_refs(br, num_groups, named_groups) {
          Ok(n) => {
            if all_single && !ecma_is_single_atom(n) {
              all_single = false
            }
            if !any_caps && ecma_node_has_captures(n) {
              any_caps = true
            }
            out.push(n)
          }
          Err(e) => return Err(e)
        }
      }
      Ok(EAlt(out, all_single, any_caps))
    }
    EGroup(gid, inner) =>
      match ecma_resolve_refs(inner, num_groups, named_groups) {
        Ok(n) => Ok(EGroup(gid, n))
        Err(e) => Err(e)
      }
    ERepeat(body, min_v, max_v, greedy, g_lo, g_hi, _) =>
      match ecma_resolve_refs(body, num_groups, named_groups) {
        Ok(n) =>
          Ok(
            ERepeat(
              n,
              min_v,
              max_v,
              greedy,
              g_lo,
              g_hi,
              ecma_body_is_unique_match(n),
            ),
          )
        Err(e) => Err(e)
      }
    ELookahead(pos_la, inner, _) =>
      match ecma_resolve_refs(inner, num_groups, named_groups) {
        Ok(n) => Ok(ELookahead(pos_la, n, ecma_node_has_captures(n)))
        Err(e) => Err(e)
      }
    ELookbehind(pos_lb, inner, _) =>
      match ecma_resolve_refs(inner, num_groups, named_groups) {
        Ok(n) => Ok(ELookbehind(pos_lb, n, ecma_node_has_captures(n)))
        Err(e) => Err(e)
      }
    _ => Ok(node)
  }
}

///|
fn ecma_node_anchored_start(node : EcmaNode) -> Bool {
  match node {
    EStartAnchor => true
    ESeq(items) => items.length() > 0 && ecma_node_anchored_start(items[0])
    EGroup(_, inner) => ecma_node_anchored_start(inner)
    EAlt(branches, _, _) => {
      for br in branches {
        if !ecma_node_anchored_start(br) {
          return false
        }
      }
      branches.length() > 0
    }
    _ => false
  }
}

///|
fn ecma_compile_regex(pattern : String) -> Result[EcmaRegex, String] {
  let parser = EcmaParser::new(pattern)
  let raw_root = match parser.parse_alt() {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  if parser.pos != parser.chars.length() {
    return Err("unexpected character in regex")
  }
  let root = match
    ecma_resolve_refs(raw_root, parser.group_count, parser.named_groups) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let anchored_start = ecma_node_anchored_start(root)
  Ok({ root, num_groups: parser.group_count, anchored_start, })
}

///|
fn ecma_match_class_item(item : EcmaClassItem, cp : Int32) -> Bool {
  match item {
    Single(c) => cp == c
    Range(lo, hi) => cp >= lo && cp <= hi
    Digit(neg) => if neg { !ecma_is_digit(cp) } else { ecma_is_digit(cp) }
    Word(neg) => if neg { !ecma_is_word(cp) } else { ecma_is_word(cp) }
    Space(neg) => if neg { !ecma_is_space(cp) } else { ecma_is_space(cp) }
    Prop(neg, prop) => {
      let m = ecma_match_unicode_prop(prop, cp)
      if neg {
        !m
      } else {
        m
      }
    }
  }
}

///|
fn ecma_ranges_contain(ranges : Array[CharRange], cp : Int32) -> Bool {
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
fn ecma_match_class(
  negated : Bool,
  ranges : Array[CharRange],
  extras : Array[EcmaClassItem],
  cp : Int32,
) -> Bool {
  let mut matched = ranges.length() > 0 && ecma_ranges_contain(ranges, cp)
  if !matched {
    for item in extras {
      if ecma_match_class_item(item, cp) {
        matched = true
        break
      }
    }
  }
  if negated {
    !matched
  } else {
    matched
  }
}

///|
/// Match a normalized character class while charging binary-search probes and
/// every extra class-item check against `steps`.
fn ecma_match_class_charged(
  negated : Bool,
  ranges : Array[CharRange],
  extras : Array[EcmaClassItem],
  cp : Int32,
  steps : Ref[Int32],
  budget_exceeded : Ref[Bool],
) -> Bool {
  let mut matched = false
  if ranges.length() > 0 {
    // Binary search over normalized disjoint ranges (`<= 21` steps max for all Unicode)
    let mut lo : Int32 = 0
    let mut hi : Int32 = ranges.length() - 1
    while lo <= hi {
      steps.val += 1
      if steps.val > ecma_max_steps {
        budget_exceeded.val = true
        return false
      }
      let mid = lo + (hi - lo) / 2
      let r = ranges[mid]
      if cp < r.start {
        hi = mid - 1
      } else if cp > r.end {
        lo = mid + 1
      } else {
        matched = true
        break
      }
    }
  }
  if !matched {
    for item in extras {
      steps.val += 1
      if steps.val > ecma_max_steps {
        budget_exceeded.val = true
        return false
      }
      if ecma_match_class_item(item, cp) {
        matched = true
        break
      }
    }
  }
  if negated {
    !matched
  } else {
    matched
  }
}

///|
fn ecma_charge_caps_work(
  len : Int32,
  steps : Ref[Int32],
  budget_exceeded : Ref[Bool],
) -> Unit {
  if len > 0 {
    let cost = (len + 7) / 8
    steps.val += cost
    if steps.val > ecma_max_steps {
      budget_exceeded.val = true
    }
  }
}

///|
fn ecma_clone_caps_charged(
  caps : Array[(Int32, Int32)?],
  steps : Ref[Int32],
  budget_exceeded : Ref[Bool],
) -> Array[(Int32, Int32)?] {
  ecma_charge_caps_work(caps.length(), steps, budget_exceeded)
  if budget_exceeded.val {
    return []
  }
  let out : Array[(Int32, Int32)?] = Array(capacity=caps.length())
  for c in caps {
    out.push(c)
  }
  out
}

///|
fn ecma_restore_caps_charged(
  dst : Array[(Int32, Int32)?],
  src : Array[(Int32, Int32)?],
  steps : Ref[Int32],
  budget_exceeded : Ref[Bool],
) -> Unit {
  if src.length() != dst.length() || dst.length() == 0 {
    return
  }
  ecma_charge_caps_work(dst.length(), steps, budget_exceeded)
  for i = 0; i < dst.length(); i = i + 1 {
    dst[i] = src[i]
  }
}

///|
/// Fast single-codepoint matcher for simple non-capturing atoms so repetitions
/// like `^a+$`, `\d+`, `.*`, `[a-z]*`, `\p{L}+` run iteratively in O(1) call stack.
fn ecma_match_single_atom(
  node : EcmaNode,
  text : Array[Char],
  pos : Int32,
  dir : Int32,
  steps : Ref[Int32],
  budget_exceeded : Ref[Bool],
) -> Bool? {
  match node {
    ELit(cp) =>
      if dir == 1 {
        Some(pos < text.length() && text[pos].to_int() == cp)
      } else {
        Some(pos > 0 && text[pos - 1].to_int() == cp)
      }
    EDot =>
      if dir == 1 {
        Some(
          pos < text.length() && !ecma_is_line_terminator(text[pos].to_int()),
        )
      } else {
        Some(pos > 0 && !ecma_is_line_terminator(text[pos - 1].to_int()))
      }
    ECharClass(negated, ranges, extras) =>
      if dir == 1 {
        Some(
          pos < text.length() &&
          ecma_match_class_charged(
            negated,
            ranges,
            extras,
            text[pos].to_int(),
            steps,
            budget_exceeded,
          ),
        )
      } else {
        Some(
          pos > 0 &&
          ecma_match_class_charged(
            negated,
            ranges,
            extras,
            text[pos - 1].to_int(),
            steps,
            budget_exceeded,
          ),
        )
      }
    EUnicodeProp(negated, prop) =>
      if dir == 1 {
        if pos < text.length() {
          let m = ecma_match_unicode_prop(prop, text[pos].to_int())
          Some(if negated { !m } else { m })
        } else {
          Some(false)
        }
      } else if pos > 0 {
        let m = ecma_match_unicode_prop(prop, text[pos - 1].to_int())
        Some(if negated { !m } else { m })
      } else {
        Some(false)
      }
    EGroup(0, inner) =>
      ecma_match_single_atom(inner, text, pos, dir, steps, budget_exceeded)
    EAlt(branches, all_single, _) => {
      if !all_single {
        return None
      }
      for br in branches {
        steps.val += 1
        if steps.val > ecma_max_steps {
          budget_exceeded.val = true
          return Some(false)
        }
        match
          ecma_match_single_atom(br, text, pos, dir, steps, budget_exceeded) {
          Some(true) => return Some(true)
          _ => if budget_exceeded.val { return Some(false) }
        }
      }
      Some(false)
    }
    _ => None
  }
}

///|
/// Check whether `node` is a single-codepoint non-capturing atom (O(1) via precomputed `EAlt` flag).
fn ecma_is_single_atom(node : EcmaNode) -> Bool {
  match node {
    ELit(_) | EDot | ECharClass(_, _, _) | EUnicodeProp(_, _) => true
    EGroup(0, inner) => ecma_is_single_atom(inner)
    EAlt(_, all_single, _) => all_single
    _ => false
  }
}

///|
/// Evaluate whether a single-codepoint atom `node` matches code point `cp`.
fn ecma_single_atom_matches_cp(node : EcmaNode, cp : Int32) -> Bool {
  match node {
    ELit(lit) => cp == lit
    EDot => !ecma_is_line_terminator(cp)
    ECharClass(negated, ranges, extras) =>
      ecma_match_class(negated, ranges, extras, cp)
    EUnicodeProp(negated, prop) => {
      let m = ecma_match_unicode_prop(prop, cp)
      if negated {
        !m
      } else {
        m
      }
    }
    EGroup(0, inner) => ecma_single_atom_matches_cp(inner, cp)
    EAlt(branches, _, _) => {
      for br in branches {
        if ecma_single_atom_matches_cp(br, cp) {
          return true
        }
      }
      false
    }
    _ => true
  }
}

///|
/// Extract a non-empty fixed sequence of single-codepoint atoms plus any outer
/// capturing group IDs wrapping the whole sequence (including fixed `{k}` unrolling up to 32).
fn ecma_extract_fixed_atom_seq(
  node : EcmaNode,
  gids : Array[Int32],
) -> Array[EcmaNode]? {
  match node {
    EGroup(gid, inner) => {
      if gid > 0 {
        gids.push(gid)
      }
      ecma_extract_fixed_atom_seq(inner, gids)
    }
    ESeq(items) => {
      if items.length() == 0 {
        return None
      }
      let out : Array[EcmaNode] = []
      for item in items {
        if ecma_is_single_atom(item) {
          out.push(item)
        } else {
          match item {
            ERepeat(inner, min_v, Some(max_v), _, g_lo, g_hi, _) if min_v ==
              max_v &&
              min_v >= 1 &&
              min_v <= 32 &&
              g_lo > g_hi => {
              let sub_gids : Array[Int32] = []
              match ecma_extract_fixed_atom_seq(inner, sub_gids) {
                Some(sub_atoms) if sub_gids.length() == 0 &&
                  out.length() + sub_atoms.length() * min_v <= 64 =>
                  for rep = 0; rep < min_v; rep = rep + 1 {
                    for a in sub_atoms {
                      out.push(a)
                    }
                  }
                _ => return None
              }
            }
            _ => return None
          }
        }
      }
      if out.length() > 0 {
        Some(out)
      } else {
        None
      }
    }
    _ => if ecma_is_single_atom(node) { Some([node]) } else { None }
  }
}

///|
/// Extract the guaranteed leading single-codepoint atom of `node`, if any.
fn ecma_leading_atom(node : EcmaNode) -> EcmaNode? {
  match node {
    EGroup(_, inner) => ecma_leading_atom(inner)
    ESeq(items) if items.length() > 0 => ecma_leading_atom(items[0])
    _ => if ecma_is_single_atom(node) { Some(node) } else { None }
  }
}

///|
/// Return `true` iff two single-codepoint atoms are provably disjoint (can never both match the same char).
fn ecma_atoms_provably_disjoint(a : EcmaNode, b : EcmaNode) -> Bool {
  match (a, b) {
    (ELit(cp), other) => !ecma_single_atom_matches_cp(other, cp)
    (other, ELit(cp)) => !ecma_single_atom_matches_cp(other, cp)
    (EGroup(0, inner), other) => ecma_atoms_provably_disjoint(inner, other)
    (other, EGroup(0, inner)) => ecma_atoms_provably_disjoint(other, inner)
    _ => false
  }
}

///|
/// Provably sound sufficient condition for a repeat body to have at most ONE valid
/// end position at any input offset (enabling O(1)-stack iterative repeat execution
/// without losing backtracking completeness).
fn ecma_body_is_unique_match(node : EcmaNode) -> Bool {
  if ecma_is_single_atom(node) {
    return true
  }
  match node {
    EGroup(_, inner) => ecma_body_is_unique_match(inner)
    ERepeat(inner, min_v, Some(max_v), _, _, _, _) if min_v == max_v =>
      ecma_body_is_unique_match(inner)
    ESeq(items) => {
      let n = items.length()
      let mut i = 0
      while i < n {
        if ecma_body_is_unique_match(items[i]) {
          i += 1
        } else {
          // Delimited greedy single-atom repeat followed by a disjoint literal separator
          // (e.g., `[a-z0-9]+\.`, `[a-z]+,`, `[^/]+/`): stops uniquely at the first separator.
          match items[i] {
            ERepeat(atom, _, None, true, g_lo, g_hi, _) if g_lo > g_hi &&
              ecma_is_single_atom(atom) &&
              i + 1 < n =>
              match ecma_leading_atom(items[i + 1]) {
                Some(ELit(sep_cp)) if !ecma_single_atom_matches_cp(atom, sep_cp) &&
                  ecma_body_is_unique_match(items[i + 1]) => i += 2
                _ => return false
              }
            _ => return false
          }
        }
      }
      true
    }
    EAlt(branches, _, _) => {
      // Bound compile-time pairwise disjointness checks (`<= 16` branches -> `<= 120` checks).
      if branches.length() == 0 || branches.length() > 16 {
        return false
      }
      for br in branches {
        if !ecma_body_is_unique_match(br) {
          return false
        }
      }
      // Require pairwise first-char disjointness across branches (e.g. `\\.|[^"\\]`)
      for i = 0; i < branches.length(); i = i + 1 {
        let li = match ecma_leading_atom(branches[i]) {
          Some(a) => a
          None => return false
        }
        for j = i + 1; j < branches.length(); j = j + 1 {
          let lj = match ecma_leading_atom(branches[j]) {
            Some(a) => a
            None => return false
          }
          if !ecma_atoms_provably_disjoint(li, lj) {
            return false
          }
        }
      }
      true
    }
    _ => false
  }
}

///|
/// Match a fixed sequence of single-codepoint atoms at `pos` in direction `dir`,
/// charging every character comparison against `steps`.
fn ecma_match_fixed_atoms_at(
  atoms : Array[EcmaNode],
  text : Array[Char],
  pos : Int32,
  dir : Int32,
  steps : Ref[Int32],
  budget_exceeded : Ref[Bool],
) -> Bool {
  let n = atoms.length()
  if dir == 1 {
    if pos + n > text.length() {
      return false
    }
    for i = 0; i < n; i = i + 1 {
      steps.val += 1
      if steps.val > ecma_max_steps {
        budget_exceeded.val = true
        return false
      }
      match
        ecma_match_single_atom(
          atoms[i],
          text,
          pos + i,
          1,
          steps,
          budget_exceeded,
        ) {
        Some(true) => ()
        _ => return false
      }
    }
    true
  } else {
    if pos - n < 0 {
      return false
    }
    for i = 0; i < n; i = i + 1 {
      steps.val += 1
      if steps.val > ecma_max_steps {
        budget_exceeded.val = true
        return false
      }
      let atom_idx = n - 1 - i
      match
        ecma_match_single_atom(
          atoms[atom_idx],
          text,
          pos - i,
          -1,
          steps,
          budget_exceeded,
        ) {
        Some(true) => ()
        _ => return false
      }
    }
    true
  }
}

///|
fn ecma_match_seq_from(
  items : Array[EcmaNode],
  idx : Int32,
  text : Array[Char],
  pos : Int32,
  dir : Int32,
  caps : Array[(Int32, Int32)?],
  steps : Ref[Int32],
  budget_exceeded : Ref[Bool],
  live_frames : Ref[Int32],
  cont : (Int32, Array[(Int32, Int32)?]) -> Bool,
) -> Bool {
  if budget_exceeded.val {
    return false
  }
  live_frames.val += 1
  if live_frames.val > ecma_max_live_frames {
    live_frames.val -= 1
    budget_exceeded.val = true
    return false
  }
  let res = if dir == 1 {
    let mut cur_idx = idx
    let mut cur_pos = pos
    let mut done = false
    let mut out = false
    while !done && cur_idx < items.length() {
      steps.val += 1
      if steps.val > ecma_max_steps {
        budget_exceeded.val = true
        done = true
        out = false
        break
      }
      match
        ecma_match_single_atom(
          items[cur_idx],
          text,
          cur_pos,
          1,
          steps,
          budget_exceeded,
        ) {
        Some(true) => {
          cur_pos += 1
          cur_idx += 1
        }
        Some(false) => {
          done = true
          out = false
        }
        None => {
          done = true
          out = ecma_match_node(
            items[cur_idx],
            text,
            cur_pos,
            1,
            caps,
            steps,
            budget_exceeded,
            live_frames,
            fn(next_pos, c2) {
              ecma_match_seq_from(
                items,
                cur_idx + 1,
                text,
                next_pos,
                1,
                c2,
                steps,
                budget_exceeded,
                live_frames,
                cont,
              )
            },
          )
        }
      }
    }
    if done {
      out
    } else {
      cont(cur_pos, caps)
    }
  } else {
    let mut cur_idx = idx
    let mut cur_pos = pos
    let mut done = false
    let mut out = false
    while !done && cur_idx >= 0 {
      steps.val += 1
      if steps.val > ecma_max_steps {
        budget_exceeded.val = true
        done = true
        out = false
        break
      }
      match
        ecma_match_single_atom(
          items[cur_idx],
          text,
          cur_pos,
          -1,
          steps,
          budget_exceeded,
        ) {
        Some(true) => {
          cur_pos -= 1
          cur_idx -= 1
        }
        Some(false) => {
          done = true
          out = false
        }
        None => {
          done = true
          out = ecma_match_node(
            items[cur_idx],
            text,
            cur_pos,
            -1,
            caps,
            steps,
            budget_exceeded,
            live_frames,
            fn(next_pos, c2) {
              ecma_match_seq_from(
                items,
                cur_idx - 1,
                text,
                next_pos,
                -1,
                c2,
                steps,
                budget_exceeded,
                live_frames,
                cont,
              )
            },
          )
        }
      }
    }
    if done {
      out
    } else {
      cont(cur_pos, caps)
    }
  }
  live_frames.val -= 1
  res
}

///|
fn ecma_match_repeat(
  body : EcmaNode,
  min_v : Int32,
  max_v : Int32?,
  greedy : Bool,
  g_lo : Int32,
  g_hi : Int32,
  unique_body : Bool,
  text : Array[Char],
  pos : Int32,
  count : Int32,
  dir : Int32,
  caps : Array[(Int32, Int32)?],
  steps : Ref[Int32],
  budget_exceeded : Ref[Bool],
  live_frames : Ref[Int32],
  cont : (Int32, Array[(Int32, Int32)?]) -> Bool,
) -> Bool {
  if budget_exceeded.val {
    return false
  }
  steps.val += 1
  if steps.val > ecma_max_steps {
    budget_exceeded.val = true
    return false
  }
  live_frames.val += 1
  if live_frames.val > ecma_max_live_frames {
    live_frames.val -= 1
    budget_exceeded.val = true
    return false
  }
  // Iterative O(1)-stack fast path for any fixed sequence of single-codepoint atoms
  // (including non-capturing and nested whole-sequence capturing groups like `(a)+`, `(?:ab)+`).
  if count == 0 {
    let outer_gids : Array[Int32] = []
    match ecma_extract_fixed_atom_seq(body, outer_gids) {
      Some(atoms) => {
        let stride = atoms.length()
        let has_caps = outer_gids.length() > 0
        let saved = if has_caps {
          Some(ecma_clone_caps_charged(caps, steps, budget_exceeded))
        } else {
          None
        }
        if budget_exceeded.val {
          live_frames.val -= 1
          return false
        }
        let try_k = fn(k : Int32) -> Bool {
          let end_pos = pos + dir * (k * stride)
          if has_caps {
            if k == 0 {
              match saved {
                Some(s) =>
                  ecma_restore_caps_charged(caps, s, steps, budget_exceeded)
                None => ()
              }
            } else {
              let last_start = pos + dir * ((k - 1) * stride)
              let lo = if dir == 1 { last_start } else { end_pos }
              let hi = if dir == 1 { end_pos } else { last_start }
              for gid in outer_gids {
                caps[gid - 1] = Some((lo, hi))
              }
            }
          }
          if cont(end_pos, caps) {
            true
          } else {
            if has_caps {
              match saved {
                Some(s) =>
                  ecma_restore_caps_charged(caps, s, steps, budget_exceeded)
                None => ()
              }
            }
            false
          }
        }
        let mut ok = false
        if greedy {
          let mut matched_k = 0
          let mut cur_pos = pos
          while true {
            match max_v {
              Some(m) if matched_k >= m => break
              _ => ()
            }
            if ecma_match_fixed_atoms_at(
                atoms, text, cur_pos, dir, steps, budget_exceeded,
              ) {
              cur_pos += dir * stride
              matched_k += 1
            } else {
              break
            }
          }
          if budget_exceeded.val || matched_k < min_v {
            live_frames.val -= 1
            return false
          }
          let mut k = matched_k
          while k >= min_v {
            steps.val += 1
            if steps.val > ecma_max_steps {
              budget_exceeded.val = true
              break
            }
            if try_k(k) {
              ok = true
              break
            }
            if budget_exceeded.val {
              break
            }
            k -= 1
          }
        } else {
          // Lazy quantifier: test `cont` incrementally at each `k >= min_v` before scanning further
          let mut matched_k = 0
          let mut cur_pos = pos
          while true {
            if matched_k >= min_v {
              steps.val += 1
              if steps.val > ecma_max_steps {
                budget_exceeded.val = true
                break
              }
              if try_k(matched_k) {
                ok = true
                break
              }
              if budget_exceeded.val {
                break
              }
            }
            match max_v {
              Some(m) if matched_k >= m => break
              _ => ()
            }
            if ecma_match_fixed_atoms_at(
                atoms, text, cur_pos, dir, steps, budget_exceeded,
              ) {
              cur_pos += dir * stride
              matched_k += 1
            } else {
              break
            }
          }
        }
        live_frames.val -= 1
        return ok
      }
      None => ()
    }
    // Fast Path B: O(1)-stack iterative repeat for compile-time proven unique-match bodies
    // (e.g., `(?:\\.|[^"\\])*`, `(?:[a-z0-9]+\.)+`, `(?:[a-z]+,)+`).
    if dir == 1 && unique_body {
      let has_inner_caps = g_lo <= g_hi
      let saved_caps = if has_inner_caps {
        Some(ecma_clone_caps_charged(caps, steps, budget_exceeded))
      } else {
        None
      }
      if budget_exceeded.val {
        live_frames.val -= 1
        return false
      }
      let work_caps = if has_inner_caps {
        ecma_clone_caps_charged(caps, steps, budget_exceeded)
      } else {
        caps
      }
      if budget_exceeded.val {
        live_frames.val -= 1
        return false
      }
      if !greedy {
        // Lazy quantifier: test `cont` incrementally at each `matched_k >= min_v`
        let mut cur_pos = pos
        let mut matched_k = 0
        let mut ok = false
        while true {
          if matched_k >= min_v {
            steps.val += 1
            if steps.val > ecma_max_steps {
              budget_exceeded.val = true
              break
            }
            if has_inner_caps {
              ecma_restore_caps_charged(caps, work_caps, steps, budget_exceeded)
            }
            if cont(cur_pos, caps) {
              ok = true
              break
            }
            if has_inner_caps {
              match saved_caps {
                Some(s) =>
                  ecma_restore_caps_charged(caps, s, steps, budget_exceeded)
                None => ()
              }
            }
            if budget_exceeded.val {
              break
            }
          }
          match max_v {
            Some(m) if matched_k >= m => break
            _ => ()
          }
          if has_inner_caps {
            for g = g_lo; g <= g_hi; g = g + 1 {
              work_caps[g - 1] = None
            }
          }
          let next_pos_ref : Ref[Int32] = { val: -1, }
          let step_ok = ecma_match_node(
            body,
            text,
            cur_pos,
            1,
            work_caps,
            steps,
            budget_exceeded,
            live_frames,
            fn(np, _) {
              next_pos_ref.val = np
              true
            },
          )
          if budget_exceeded.val || !step_ok {
            break
          }
          let np = next_pos_ref.val
          if matched_k >= min_v && np == cur_pos {
            break
          }
          cur_pos = np
          matched_k += 1
        }
        if !ok {
          match saved_caps {
            Some(s) =>
              ecma_restore_caps_charged(caps, s, steps, budget_exceeded)
            None => ()
          }
        }
        live_frames.val -= 1
        return ok
      }
      let positions : Array[Int32] = [pos]
      let cap_snaps : Array[Array[(Int32, Int32)?]] = []
      if has_inner_caps {
        cap_snaps.push(ecma_clone_caps_charged(caps, steps, budget_exceeded))
        if budget_exceeded.val {
          live_frames.val -= 1
          return false
        }
      }
      let mut cur_pos = pos
      let mut matched_k = 0
      while true {
        match max_v {
          Some(m) if matched_k >= m => break
          _ => ()
        }
        if has_inner_caps {
          for g = g_lo; g <= g_hi; g = g + 1 {
            work_caps[g - 1] = None
          }
        }
        let next_pos_ref : Ref[Int32] = { val: -1, }
        let step_ok = ecma_match_node(
          body,
          text,
          cur_pos,
          1,
          work_caps,
          steps,
          budget_exceeded,
          live_frames,
          fn(np, _) {
            next_pos_ref.val = np
            true
          },
        )
        if budget_exceeded.val {
          match saved_caps {
            Some(s) =>
              ecma_restore_caps_charged(caps, s, steps, budget_exceeded)
            None => ()
          }
          live_frames.val -= 1
          return false
        }
        if !step_ok {
          break
        }
        let np = next_pos_ref.val
        if matched_k >= min_v && np == cur_pos {
          break
        }
        cur_pos = np
        matched_k += 1
        positions.push(cur_pos)
        if has_inner_caps {
          cap_snaps.push(
            ecma_clone_caps_charged(work_caps, steps, budget_exceeded),
          )
          if budget_exceeded.val {
            match saved_caps {
              Some(s) =>
                ecma_restore_caps_charged(caps, s, steps, budget_exceeded)
              None => ()
            }
            live_frames.val -= 1
            return false
          }
        }
      }
      if matched_k < min_v {
        match saved_caps {
          Some(s) => ecma_restore_caps_charged(caps, s, steps, budget_exceeded)
          None => ()
        }
        live_frames.val -= 1
        return false
      }
      let mut ok = false
      let try_idx = fn(k : Int32) -> Bool {
        if has_inner_caps {
          ecma_restore_caps_charged(caps, cap_snaps[k], steps, budget_exceeded)
        }
        if cont(positions[k], caps) {
          true
        } else {
          if has_inner_caps {
            match saved_caps {
              Some(s) =>
                ecma_restore_caps_charged(caps, s, steps, budget_exceeded)
              None => ()
            }
          }
          false
        }
      }
      let mut k = matched_k
      while k >= min_v {
        steps.val += 1
        if steps.val > ecma_max_steps {
          budget_exceeded.val = true
          break
        }
        if try_idx(k) {
          ok = true
          break
        }
        if budget_exceeded.val {
          break
        }
        k -= 1
      }
      if !ok {
        match saved_caps {
          Some(s) => ecma_restore_caps_charged(caps, s, steps, budget_exceeded)
          None => ()
        }
      }
      live_frames.val -= 1
      return ok
    }
  }
  let can_stop = count >= min_v
  let can_more = match max_v {
    None => true
    Some(m) => count < m
  }
  let try_more = fn() -> Bool {
    let saved = if g_lo <= g_hi {
      Some(ecma_clone_caps_charged(caps, steps, budget_exceeded))
    } else {
      None
    }
    if budget_exceeded.val {
      return false
    }
    if g_lo <= g_hi {
      for g = g_lo; g <= g_hi; g = g + 1 {
        caps[g - 1] = None
      }
    }
    let ok = ecma_match_node(
      body,
      text,
      pos,
      dir,
      caps,
      steps,
      budget_exceeded,
      live_frames,
      fn(next_pos, c2) {
        if count >= min_v && next_pos == pos {
          false
        } else {
          ecma_match_repeat(
            body,
            min_v,
            max_v,
            greedy,
            g_lo,
            g_hi,
            unique_body,
            text,
            next_pos,
            count + 1,
            dir,
            c2,
            steps,
            budget_exceeded,
            live_frames,
            cont,
          )
        }
      },
    )
    if !ok {
      match saved {
        Some(s) => ecma_restore_caps_charged(caps, s, steps, budget_exceeded)
        None => ()
      }
    }
    ok
  }
  let res = if greedy {
    if can_more && try_more() {
      true
    } else if budget_exceeded.val {
      false
    } else if can_stop {
      cont(pos, caps)
    } else {
      false
    }
  } else if can_stop && cont(pos, caps) {
    true
  } else if budget_exceeded.val {
    false
  } else if can_more {
    try_more()
  } else {
    false
  }
  live_frames.val -= 1
  res
}

///|
fn ecma_match_node(
  node : EcmaNode,
  text : Array[Char],
  pos : Int32,
  dir : Int32,
  caps : Array[(Int32, Int32)?],
  steps : Ref[Int32],
  budget_exceeded : Ref[Bool],
  live_frames : Ref[Int32],
  cont : (Int32, Array[(Int32, Int32)?]) -> Bool,
) -> Bool {
  if budget_exceeded.val {
    return false
  }
  steps.val += 1
  if steps.val > ecma_max_steps {
    budget_exceeded.val = true
    return false
  }
  live_frames.val += 1
  if live_frames.val > ecma_max_live_frames {
    live_frames.val -= 1
    budget_exceeded.val = true
    return false
  }
  let res = match node {
    EEmpty => cont(pos, caps)
    ELit(cp) =>
      if dir == 1 {
        if pos < text.length() && text[pos].to_int() == cp {
          cont(pos + 1, caps)
        } else {
          false
        }
      } else if pos > 0 && text[pos - 1].to_int() == cp {
        cont(pos - 1, caps)
      } else {
        false
      }
    EDot =>
      if dir == 1 {
        if pos < text.length() && !ecma_is_line_terminator(text[pos].to_int()) {
          cont(pos + 1, caps)
        } else {
          false
        }
      } else if pos > 0 && !ecma_is_line_terminator(text[pos - 1].to_int()) {
        cont(pos - 1, caps)
      } else {
        false
      }
    ECharClass(negated, ranges, extras) =>
      if dir == 1 {
        if pos < text.length() &&
          ecma_match_class_charged(
            negated,
            ranges,
            extras,
            text[pos].to_int(),
            steps,
            budget_exceeded,
          ) {
          cont(pos + 1, caps)
        } else {
          false
        }
      } else if pos > 0 &&
        ecma_match_class_charged(
          negated,
          ranges,
          extras,
          text[pos - 1].to_int(),
          steps,
          budget_exceeded,
        ) {
        cont(pos - 1, caps)
      } else {
        false
      }
    EUnicodeProp(negated, prop) =>
      if dir == 1 {
        if pos < text.length() {
          let m = ecma_match_unicode_prop(prop, text[pos].to_int())
          if (if negated { !m } else { m }) {
            cont(pos + 1, caps)
          } else {
            false
          }
        } else {
          false
        }
      } else if pos > 0 {
        let m = ecma_match_unicode_prop(prop, text[pos - 1].to_int())
        if (if negated { !m } else { m }) {
          cont(pos - 1, caps)
        } else {
          false
        }
      } else {
        false
      }
    EStartAnchor => if pos == 0 { cont(pos, caps) } else { false }
    EEndAnchor => if pos == text.length() { cont(pos, caps) } else { false }
    EWordBoundary(positive) => {
      let left_w = pos > 0 && ecma_is_word(text[pos - 1].to_int())
      let right_w = pos < text.length() && ecma_is_word(text[pos].to_int())
      let is_b = left_w != right_w
      if (if positive { is_b } else { !is_b }) {
        cont(pos, caps)
      } else {
        false
      }
    }
    ESeq(items) => {
      let start_idx = if dir == 1 { 0 } else { items.length() - 1 }
      ecma_match_seq_from(
        items, start_idx, text, pos, dir, caps, steps, budget_exceeded, live_frames,
        cont,
      )
    }
    EAlt(branches, _, has_caps) =>
      if !has_caps || caps.length() == 0 {
        let mut matched_br = false
        for br in branches {
          if ecma_match_node(
              br, text, pos, dir, caps, steps, budget_exceeded, live_frames, cont,
            ) {
            matched_br = true
            break
          }
          if budget_exceeded.val {
            break
          }
        }
        matched_br
      } else {
        let saved = ecma_clone_caps_charged(caps, steps, budget_exceeded)
        if budget_exceeded.val {
          false
        } else {
          let mut matched_br = false
          for br in branches {
            if ecma_match_node(
                br, text, pos, dir, caps, steps, budget_exceeded, live_frames, cont,
              ) {
              matched_br = true
              break
            }
            if budget_exceeded.val {
              ecma_restore_caps_charged(caps, saved, steps, budget_exceeded)
              break
            }
            ecma_restore_caps_charged(caps, saved, steps, budget_exceeded)
            if budget_exceeded.val {
              break
            }
          }
          matched_br
        }
      }
    EGroup(gid, inner) =>
      if gid == 0 {
        ecma_match_node(
          inner, text, pos, dir, caps, steps, budget_exceeded, live_frames, cont,
        )
      } else {
        let saved_entry = caps[gid - 1]
        let ok = ecma_match_node(
          inner,
          text,
          pos,
          dir,
          caps,
          steps,
          budget_exceeded,
          live_frames,
          fn(end_pos, c2) {
            let lo = if dir == 1 { pos } else { end_pos }
            let hi = if dir == 1 { end_pos } else { pos }
            let prev = c2[gid - 1]
            c2[gid - 1] = Some((lo, hi))
            if cont(end_pos, c2) {
              true
            } else {
              c2[gid - 1] = prev
              false
            }
          },
        )
        if !ok {
          caps[gid - 1] = saved_entry
        }
        ok
      }
    ERepeat(body, min_v, max_v, greedy, g_lo, g_hi, unique_body) =>
      ecma_match_repeat(
        body, min_v, max_v, greedy, g_lo, g_hi, unique_body, text, pos, 0, dir, caps,
        steps, budget_exceeded, live_frames, cont,
      )
    ELookahead(positive, sub, has_caps) =>
      if !has_caps || caps.length() == 0 {
        let matched = ecma_match_node(
          sub,
          text,
          pos,
          1,
          caps,
          steps,
          budget_exceeded,
          live_frames,
          fn(_, _) { true },
        )
        if budget_exceeded.val {
          false
        } else if positive {
          matched && cont(pos, caps)
        } else if matched {
          false
        } else {
          cont(pos, caps)
        }
      } else {
        let saved = ecma_clone_caps_charged(caps, steps, budget_exceeded)
        if budget_exceeded.val {
          false
        } else {
          let matched = ecma_match_node(
            sub,
            text,
            pos,
            1,
            caps,
            steps,
            budget_exceeded,
            live_frames,
            fn(_, _) { true },
          )
          if budget_exceeded.val {
            ecma_restore_caps_charged(caps, saved, steps, budget_exceeded)
            false
          } else if positive {
            if !matched {
              ecma_restore_caps_charged(caps, saved, steps, budget_exceeded)
              false
            } else if cont(pos, caps) {
              true
            } else {
              ecma_restore_caps_charged(caps, saved, steps, budget_exceeded)
              false
            }
          } else {
            ecma_restore_caps_charged(caps, saved, steps, budget_exceeded)
            if budget_exceeded.val || matched {
              false
            } else {
              cont(pos, caps)
            }
          }
        }
      }
    ELookbehind(positive, sub, has_caps) =>
      if !has_caps || caps.length() == 0 {
        let matched = ecma_match_node(
          sub,
          text,
          pos,
          -1,
          caps,
          steps,
          budget_exceeded,
          live_frames,
          fn(_, _) { true },
        )
        if budget_exceeded.val {
          false
        } else if positive {
          matched && cont(pos, caps)
        } else if matched {
          false
        } else {
          cont(pos, caps)
        }
      } else {
        let saved = ecma_clone_caps_charged(caps, steps, budget_exceeded)
        if budget_exceeded.val {
          false
        } else {
          let matched = ecma_match_node(
            sub,
            text,
            pos,
            -1,
            caps,
            steps,
            budget_exceeded,
            live_frames,
            fn(_, _) { true },
          )
          if budget_exceeded.val {
            ecma_restore_caps_charged(caps, saved, steps, budget_exceeded)
            false
          } else if positive {
            if !matched {
              ecma_restore_caps_charged(caps, saved, steps, budget_exceeded)
              false
            } else if cont(pos, caps) {
              true
            } else {
              ecma_restore_caps_charged(caps, saved, steps, budget_exceeded)
              false
            }
          } else {
            ecma_restore_caps_charged(caps, saved, steps, budget_exceeded)
            if budget_exceeded.val || matched {
              false
            } else {
              cont(pos, caps)
            }
          }
        }
      }
    EBackref(gid) =>
      match caps[gid - 1] {
        None => cont(pos, caps)
        Some((lo, hi)) => {
          let slen = hi - lo
          if dir == 1 {
            if pos + slen > text.length() {
              false
            } else {
              let mut eq = true
              for k = 0; k < slen; k = k + 1 {
                steps.val += 1
                if steps.val > ecma_max_steps {
                  budget_exceeded.val = true
                  eq = false
                  break
                }
                if text[pos + k] != text[lo + k] {
                  eq = false
                  break
                }
              }
              if eq {
                cont(pos + slen, caps)
              } else {
                false
              }
            }
          } else if pos - slen < 0 {
            false
          } else {
            let mut eq = true
            for k = 0; k < slen; k = k + 1 {
              steps.val += 1
              if steps.val > ecma_max_steps {
                budget_exceeded.val = true
                eq = false
                break
              }
              if text[pos - slen + k] != text[lo + k] {
                eq = false
                break
              }
            }
            if eq {
              cont(pos - slen, caps)
            } else {
              false
            }
          }
        }
      }
    ENamedBackref(_) => false
  }
  live_frames.val -= 1
  res
}

///|
/// Return `true` iff `pattern` is syntactically valid under ECMA-262 Unicode mode.
pub fn ecma_regex_is_valid(pattern : String) -> Bool {
  match ecma_compile_regex(pattern) {
    Ok(_) => true
    Err(_) => false
  }
}

///|
/// Internal regex outcome distinguishing syntax errors from runtime resource-budget exhaustion.
priv enum EcmaEvalOutcome {
  EcmaMatched
  EcmaNoMatch
  EcmaSyntaxError(String)
  EcmaBudgetExceeded(String)
}

///|
fn ecma_regex_eval_compiled_chars_budgeted(
  compiled : EcmaRegex,
  pattern : String,
  chars : Array[Char],
  max_steps : Int32,
) -> (EcmaEvalOutcome, Int32) {
  let cap = if max_steps < 1 {
    1
  } else if max_steps > ecma_max_steps {
    ecma_max_steps
  } else {
    max_steps
  }
  let offset = ecma_max_steps - cap
  let max_start = if compiled.anchored_start { 0 } else { chars.length() }
  let steps : Ref[Int32] = { val: offset, }
  let budget_exceeded : Ref[Bool] = { val: false, }
  let live_frames : Ref[Int32] = { val: 0, }
  // Allocate and charge capture storage ONCE across all start positions;
  // every failing `ecma_match_node` call restores all mutated capture slots.
  ecma_charge_caps_work(compiled.num_groups, steps, budget_exceeded)
  if budget_exceeded.val {
    let raw_used = steps.val - offset
    let used = if raw_used > cap { cap } else { raw_used }
    return (
      EcmaBudgetExceeded(
        "regex evaluation step/depth limit exceeded for pattern '\{pattern}'",
      ),
      used,
    )
  }
  let caps : Array[(Int32, Int32)?] = Array::make(compiled.num_groups, None)
  for start = 0; start <= max_start; start = start + 1 {
    if ecma_match_node(
        compiled.root,
        chars,
        start,
        1,
        caps,
        steps,
        budget_exceeded,
        live_frames,
        fn(_, _) { true },
      ) {
      let raw_used = steps.val - offset
      let used = if raw_used > cap { cap } else { raw_used }
      return (EcmaMatched, used)
    }
    if budget_exceeded.val {
      let raw_used = steps.val - offset
      let used = if raw_used > cap { cap } else { raw_used }
      return (
        EcmaBudgetExceeded(
          "regex evaluation step/depth limit exceeded for pattern '\{pattern}'",
        ),
        used,
      )
    }
  }
  let raw_used = steps.val - offset
  let used = if raw_used > cap { cap } else { raw_used }
  (EcmaNoMatch, used)
}

///|
fn ecma_regex_eval_compiled_budgeted(
  compiled : EcmaRegex,
  pattern : String,
  text : String,
  max_steps : Int32,
) -> (EcmaEvalOutcome, Int32) {
  ecma_regex_eval_compiled_chars_budgeted(
    compiled,
    pattern,
    text.to_array(),
    max_steps,
  )
}

///|
fn ecma_regex_eval_compiled(
  compiled : EcmaRegex,
  pattern : String,
  text : String,
) -> EcmaEvalOutcome {
  ecma_regex_eval_compiled_budgeted(compiled, pattern, text, ecma_max_steps).0
}

///|
fn ecma_regex_eval(pattern : String, text : String) -> EcmaEvalOutcome {
  let compiled = match ecma_compile_regex(pattern) {
    Ok(r) => r
    Err(e) => return EcmaSyntaxError(e)
  }
  ecma_regex_eval_compiled(compiled, pattern, text)
}

///|
/// Match `pattern` (ECMA-262 Unicode mode, unanchored substring search) against `text`.
/// Returns `Err(...)` if `pattern` is invalid or hits the evaluation step/depth budget.
pub fn ecma_regex_matches(
  pattern : String,
  text : String,
) -> Result[Bool, String] {
  match ecma_regex_eval(pattern, text) {
    EcmaMatched => Ok(true)
    EcmaNoMatch => Ok(false)
    EcmaSyntaxError(msg) => Err(msg)
    EcmaBudgetExceeded(msg) => Err(msg)
  }
}
