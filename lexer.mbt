///|
/// Internal token kinds produced by the GBNF lexer.
#derive(Eq)
priv enum TokenKind {
  Ident(String)
  Define // ::=
  Pipe // |
  LParen // (
  RParen // )
  Star // *
  Plus // +
  Question // ?
  Dot // .
  Quant(Int32, Int32?) // {m}, {m,}, {m,n}
  StrLit(Array[Int32])
  CharCls(Array[CharRange], Bool)
  Newline
  Eof
}

///|
fn TokenKind::describe(self : TokenKind) -> String {
  match self {
    Ident(s) => "identifier '\{s}'"
    Define => "'::='"
    Pipe => "'|'"
    LParen => "'('"
    RParen => "')'"
    Star => "'*'"
    Plus => "'+'"
    Question => "'?'"
    Dot => "'.'"
    Quant(min_v, Some(max_v)) => "{\{min_v},\{max_v}}"
    Quant(min_v, None) => "{\{min_v},}"
    StrLit(_) => "string literal"
    CharCls(_, _) => "character class"
    Newline => "newline"
    Eof => "end of input"
  }
}

///|
/// Token paired with its starting source span.
priv struct Token {
  kind : TokenKind
  span : Span
}

///|
/// Lexer state operating over an array of Unicode characters.
priv struct Lexer {
  chars : Array[Char]
  mut pos : Int32
  mut line : Int32
  mut col : Int32
}

///|
fn Lexer::new(src : String) -> Lexer {
  let chars : Array[Char] = []
  for c in src {
    chars.push(c)
  }
  { chars, pos: 0, line: 1, col: 1, }
}

///|
fn Lexer::span(self : Lexer) -> Span {
  { line: self.line, col: self.col, offset: self.pos, }
}

///|
fn Lexer::peek(self : Lexer) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn Lexer::peek_at(self : Lexer, delta : Int32) -> Char? {
  let idx = self.pos + delta
  if idx >= 0 && idx < self.chars.length() {
    Some(self.chars[idx])
  } else {
    None
  }
}

///|
fn Lexer::advance(self : Lexer) -> Char? {
  if self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    self.pos += 1
    if c == '\n' {
      self.line += 1
      self.col = 1
    } else {
      self.col += 1
    }
    Some(c)
  } else {
    None
  }
}

///|
fn is_ident_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn is_ident_continue(c : Char) -> Bool {
  is_ident_start(c) || (c >= '0' && c <= '9') || c == '-'
}

///|
fn hex_value(c : Char) -> Int32? {
  if c >= '0' && c <= '9' {
    Some(c.to_int() - '0'.to_int())
  } else if c >= 'a' && c <= 'f' {
    Some(c.to_int() - 'a'.to_int() + 10)
  } else if c >= 'A' && c <= 'F' {
    Some(c.to_int() - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|

///|
let max_gbnf_quantifier : Int32 = 10_000

///|
fn is_valid_gbnf_scalar(cp : Int32) -> Bool {
  cp >= 0 && cp <= 0x10FFFF && !(cp >= 0xD800 && cp <= 0xDFFF)
}

///|
fn Lexer::read_hex(
  self : Lexer,
  digits : Int32,
  err_span : Span,
) -> Result[Int32, ParseError] {
  let mut val : Int64 = 0L
  for i = 0; i < digits; i = i + 1 {
    match self.advance() {
      Some(c) =>
        match hex_value(c) {
          Some(d) => val = val * 16L + d.to_int64()
          None =>
            return Err({
              message: "Invalid hex digit '\{c}' in escape sequence",
              span: err_span,
            })
        }
      None =>
        return Err({
          message: "Unexpected end of input in hex escape sequence",
          span: err_span,
        })
    }
  }
  if val < 0L || val > 0x10FFFFL || !is_valid_gbnf_scalar(val.to_int()) {
    return Err({
      message: "Invalid Unicode scalar value U+\{val} in escape sequence (surrogates and values > U+10FFFF are forbidden)",
      span: err_span,
    })
  }
  Ok(val.to_int())
}

///|
fn Lexer::read_escape(
  self : Lexer,
  err_span : Span,
) -> Result[Int32, ParseError] {
  match self.advance() {
    Some('n') => Ok('\n'.to_int())
    Some('r') => Ok('\r'.to_int())
    Some('t') => Ok('\t'.to_int())
    Some('"') => Ok('"'.to_int())
    Some('\\') => Ok('\\'.to_int())
    Some(']') => Ok(']'.to_int())
    Some('[') => Ok('['.to_int())
    Some('-') => Ok('-'.to_int())
    Some('x') => self.read_hex(2, err_span)
    Some('u') => self.read_hex(4, err_span)
    Some('U') => self.read_hex(8, err_span)
    Some(c) => Ok(c.to_int())
    None => Err({ message: "Unterminated escape sequence", span: err_span, })
  }
}

///|
fn Lexer::read_string(
  self : Lexer,
  start_span : Span,
) -> Result[Token, ParseError] {
  let _ = self.advance() // consume opening '"'
  let codes : Array[Int32] = []
  while true {
    match self.advance() {
      None =>
        return Err({ message: "Unterminated string literal", span: start_span, })
      Some('"') => return Ok({ kind: StrLit(codes), span: start_span, })
      Some('\n') =>
        return Err({
          message: "Unescaped newline in string literal",
          span: start_span,
        })
      Some('\\') =>
        match self.read_escape(self.span()) {
          Ok(cp) => codes.push(cp)
          Err(e) => return Err(e)
        }
      Some(c) => codes.push(c.to_int())
    }
  }
  Err({ message: "Unterminated string literal", span: start_span, })
}

///|
fn Lexer::read_char_class_atom(
  self : Lexer,
  err_span : Span,
) -> Result[Int32, ParseError] {
  match self.advance() {
    None => Err({ message: "Unterminated character class", span: err_span, })
    Some('\\') => self.read_escape(self.span())
    Some(c) => Ok(c.to_int())
  }
}

///|
fn Lexer::read_char_class(
  self : Lexer,
  start_span : Span,
) -> Result[Token, ParseError] {
  let _ = self.advance() // consume '['
  let negated = match self.peek() {
    Some('^') => {
      let _ = self.advance()
      true
    }
    _ => false
  }
  let ranges : Array[CharRange] = []
  let mut first = true
  while true {
    match self.peek() {
      None =>
        return Err({
          message: "Unterminated character class",
          span: start_span,
        })
      Some(']') if !first => {
        let _ = self.advance()
        return Ok({ kind: CharCls(ranges, negated), span: start_span, })
      }
      _ => {
        first = false
        let start_cp = match self.read_char_class_atom(start_span) {
          Ok(cp) => cp
          Err(e) => return Err(e)
        }
        // Check for range `a-z` (only when '-' is followed by a char other than ']')
        let is_range = match (self.peek(), self.peek_at(1)) {
          (Some('-'), Some(next_c)) => next_c != ']'
          _ => false
        }
        if is_range {
          let _ = self.advance() // consume '-'
          let end_cp = match self.read_char_class_atom(start_span) {
            Ok(cp) => cp
            Err(e) => return Err(e)
          }
          if end_cp < start_cp {
            return Err({
              message: "Invalid character range: end code point precedes start",
              span: start_span,
            })
          }
          ranges.push({ start: start_cp, end: end_cp, })
        } else {
          ranges.push({ start: start_cp, end: start_cp, })
        }
      }
    }
  }
  Err({ message: "Unterminated character class", span: start_span, })
}

///|
fn Lexer::read_uint(
  self : Lexer,
  start_span : Span,
) -> Result[Int32?, ParseError] {
  let mut has_digit = false
  let mut val : Int64 = 0L
  let limit = max_gbnf_quantifier.to_int64()
  while true {
    match self.peek() {
      Some(c) if c >= '0' && c <= '9' => {
        has_digit = true
        val = val * 10L + (c.to_int() - '0'.to_int()).to_int64()
        let _ = self.advance()
        if val > limit {
          // Consume remaining digits so error position is clear
          while true {
            match self.peek() {
              Some(d) if d >= '0' && d <= '9' => {
                let _ = self.advance()
              }
              _ => break
            }
          }
          return Err({
            message: "Repetition quantifier exceeds maximum supported bound (\{max_gbnf_quantifier})",
            span: start_span,
          })
        }
      }
      _ => break
    }
  }
  if has_digit {
    Ok(Some(val.to_int()))
  } else {
    Ok(None)
  }
}

///|
fn Lexer::read_quantifier(
  self : Lexer,
  start_span : Span,
) -> Result[Token, ParseError] {
  let _ = self.advance() // consume '{'
  let min_val = match self.read_uint(start_span) {
    Ok(Some(n)) => n
    Ok(None) =>
      return Err({
        message: "Expected non-negative integer in repetition quantifier",
        span: start_span,
      })
    Err(e) => return Err(e)
  }
  match self.peek() {
    Some('}') => {
      let _ = self.advance()
      Ok({ kind: Quant(min_val, Some(min_val)), span: start_span, })
    }
    Some(',') => {
      let _ = self.advance()
      match self.peek() {
        Some('}') => {
          let _ = self.advance()
          Ok({ kind: Quant(min_val, None), span: start_span, })
        }
        _ =>
          match self.read_uint(start_span) {
            Ok(Some(max_val)) => {
              if max_val < min_val {
                return Err({
                  message: "Repetition max cannot be smaller than min",
                  span: start_span,
                })
              }
              match self.peek() {
                Some('}') => {
                  let _ = self.advance()
                  Ok({ kind: Quant(min_val, Some(max_val)), span: start_span, })
                }
                _ =>
                  Err({
                    message: "Expected '}' to close repetition quantifier",
                    span: start_span,
                  })
              }
            }
            Ok(None) =>
              Err({
                message: "Expected integer or '}' after ',' in quantifier",
                span: start_span,
              })
            Err(e) => Err(e)
          }
      }
    }
    _ =>
      Err({
        message: "Expected ',' or '}' in repetition quantifier",
        span: start_span,
      })
  }
}

///|
fn tokenize(src : String) -> Result[Array[Token], ParseError] {
  let lex = Lexer::new(src)
  let tokens : Array[Token] = []
  while true {
    match lex.peek() {
      None => {
        tokens.push({ kind: Eof, span: lex.span(), })
        return Ok(tokens)
      }
      Some(' ') | Some('\t') | Some('\r') => {
        let _ = lex.advance()
      }
      Some('#') =>
        while true {
          match lex.peek() {
            None | Some('\n') => break
            Some(_) => {
              let _ = lex.advance()
            }
          }
        }
      Some('\n') => {
        let sp = lex.span()
        let _ = lex.advance()
        tokens.push({ kind: Newline, span: sp, })
      }
      Some(':') => {
        let sp = lex.span()
        if lex.peek_at(1) == Some(':') && lex.peek_at(2) == Some('=') {
          let _ = lex.advance()
          let _ = lex.advance()
          let _ = lex.advance()
          tokens.push({ kind: Define, span: sp, })
        } else {
          return Err({ message: "Expected '::='", span: sp, })
        }
      }
      Some('|') => {
        let sp = lex.span()
        let _ = lex.advance()
        tokens.push({ kind: Pipe, span: sp, })
      }
      Some('(') => {
        let sp = lex.span()
        let _ = lex.advance()
        tokens.push({ kind: LParen, span: sp, })
      }
      Some(')') => {
        let sp = lex.span()
        let _ = lex.advance()
        tokens.push({ kind: RParen, span: sp, })
      }
      Some('*') => {
        let sp = lex.span()
        let _ = lex.advance()
        tokens.push({ kind: Star, span: sp, })
      }
      Some('+') => {
        let sp = lex.span()
        let _ = lex.advance()
        tokens.push({ kind: Plus, span: sp, })
      }
      Some('?') => {
        let sp = lex.span()
        let _ = lex.advance()
        tokens.push({ kind: Question, span: sp, })
      }
      Some('.') => {
        let sp = lex.span()
        let _ = lex.advance()
        tokens.push({ kind: Dot, span: sp, })
      }
      Some('"') => {
        let sp = lex.span()
        match lex.read_string(sp) {
          Ok(tok) => tokens.push(tok)
          Err(e) => return Err(e)
        }
      }
      Some('[') => {
        let sp = lex.span()
        match lex.read_char_class(sp) {
          Ok(tok) => tokens.push(tok)
          Err(e) => return Err(e)
        }
      }
      Some('{') => {
        let sp = lex.span()
        match lex.read_quantifier(sp) {
          Ok(tok) => tokens.push(tok)
          Err(e) => return Err(e)
        }
      }
      Some(c) if is_ident_start(c) => {
        let sp = lex.span()
        let buf = StringBuilder()
        while true {
          match lex.peek() {
            Some(ch) if is_ident_continue(ch) => {
              buf.write_char(ch)
              let _ = lex.advance()
            }
            _ => break
          }
        }
        tokens.push({ kind: Ident(buf.to_string()), span: sp, })
      }
      Some(c) =>
        return Err({ message: "Unexpected character '\{c}'", span: lex.span(), })
    }
  }
  Ok(tokens)
}
