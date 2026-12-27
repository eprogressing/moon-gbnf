///|
/// Maximum group nesting depth permitted by the GBNF parser to prevent stack overflow.
let max_parse_depth : Int32 = 256

///|
/// Recursive-descent parser for GBNF grammars.
priv struct Parser {
  tokens : Array[Token]
  mut pos : Int32
  mut depth : Int32
}

///|
fn Parser::new(tokens : Array[Token]) -> Parser {
  { tokens, pos: 0, depth: 0, }
}

///|
fn Parser::peek(self : Parser) -> Token {
  if self.pos < self.tokens.length() {
    self.tokens[self.pos]
  } else {
    self.tokens[self.tokens.length() - 1]
  }
}

///|
fn Parser::peek_at(self : Parser, delta : Int32) -> Token {
  let idx = self.pos + delta
  if idx >= 0 && idx < self.tokens.length() {
    self.tokens[idx]
  } else {
    self.tokens[self.tokens.length() - 1]
  }
}

///|
fn Parser::advance(self : Parser) -> Token {
  let tok = self.peek()
  if self.pos < self.tokens.length() - 1 {
    self.pos += 1
  }
  tok
}

///|
fn Parser::skip_newlines(self : Parser) -> Unit {
  while true {
    match self.peek().kind {
      Newline => {
        let _ = self.advance()
      }
      _ => break
    }
  }
}

///|
/// Check if the next non-newline tokens start a new rule (`Ident "::="`).
fn Parser::starts_new_rule_after_newlines(self : Parser) -> Bool {
  let mut i = self.pos
  while i < self.tokens.length() && self.tokens[i].kind == Newline {
    i += 1
  }
  if i + 1 < self.tokens.length() {
    match (self.tokens[i].kind, self.tokens[i + 1].kind) {
      (Ident(_), Define) => true
      _ => false
    }
  } else {
    false
  }
}

///|
/// Check if current position (after optional newlines) is a Pipe `|`.
fn Parser::next_non_newline_is_pipe(self : Parser) -> Bool {
  let mut i = self.pos
  while i < self.tokens.length() && self.tokens[i].kind == Newline {
    i += 1
  }
  i < self.tokens.length() && self.tokens[i].kind == Pipe
}

///|
fn Parser::parse_grammar(self : Parser) -> Result[Grammar, ParseError] {
  let rules : Array[Rule] = []
  self.skip_newlines()
  while self.peek().kind != Eof {
    match self.parse_rule() {
      Ok(rule) => rules.push(rule)
      Err(e) => return Err(e)
    }
    self.skip_newlines()
  }
  Ok({ rules, })
}

///|
fn Parser::parse_rule(self : Parser) -> Result[Rule, ParseError] {
  let name_tok = self.peek()
  let name = match name_tok.kind {
    Ident(n) => {
      let _ = self.advance()
      n
    }
    _ =>
      return Err({
        message: "Expected rule name identifier",
        span: name_tok.span,
      })
  }
  match self.peek().kind {
    Define => {
      let _ = self.advance()
    }
    _ =>
      return Err({
        message: "Expected '::=' after rule name '\{name}'",
        span: self.peek().span,
      })
  }
  self.skip_newlines()
  match self.parse_alt(false) {
    Ok((expr, _)) => Ok({ name, expr, span: name_tok.span, })
    Err(e) => Err(e)
  }
}

///|
fn Parser::parse_alt(
  self : Parser,
  in_group : Bool,
) -> Result[(Expr, Int32), ParseError] {
  let branches : Array[Expr] = []
  let mut max_h : Int32 = 1
  match self.parse_seq(in_group) {
    Ok((first, h)) => {
      branches.push(first)
      if h > max_h {
        max_h = h
      }
    }
    Err(e) => return Err(e)
  }
  while true {
    if in_group {
      self.skip_newlines()
      if self.peek().kind == Pipe {
        let _ = self.advance()
        self.skip_newlines()
        match self.parse_seq(in_group) {
          Ok((branch, h)) => {
            branches.push(branch)
            if h > max_h {
              max_h = h
            }
          }
          Err(e) => return Err(e)
        }
      } else {
        break
      }
    } else if self.peek().kind == Pipe {
      let _ = self.advance()
      self.skip_newlines()
      match self.parse_seq(in_group) {
        Ok((branch, h)) => {
          branches.push(branch)
          if h > max_h {
            max_h = h
          }
        }
        Err(e) => return Err(e)
      }
    } else if self.peek().kind == Newline && self.next_non_newline_is_pipe() {
      self.skip_newlines()
      let _ = self.advance() // consume '|'
      self.skip_newlines()
      match self.parse_seq(in_group) {
        Ok((branch, h)) => {
          branches.push(branch)
          if h > max_h {
            max_h = h
          }
        }
        Err(e) => return Err(e)
      }
    } else {
      break
    }
  }
  if branches.length() == 1 {
    Ok((branches[0], max_h))
  } else {
    let total_h = max_h + 1
    if self.depth + total_h > max_parse_depth {
      return Err({
        message: "Maximum expression nesting depth (\{max_parse_depth}) exceeded",
        span: self.peek().span,
      })
    }
    Ok((Alt(branches), total_h))
  }
}

///|
fn Parser::parse_seq(
  self : Parser,
  in_group : Bool,
) -> Result[(Expr, Int32), ParseError] {
  let items : Array[Expr] = []
  let mut max_h : Int32 = 1
  while true {
    if in_group {
      self.skip_newlines()
    } else if self.peek().kind == Newline {
      if self.starts_new_rule_after_newlines() ||
        self.next_non_newline_is_pipe() {
        break
      }
      // At top level, a newline ends the current rule unless continuation starts with '|'
      break
    }
    match self.peek().kind {
      Eof | Pipe | RParen => break
      Ident(_) =>
        // Guard against adjacent rule without newline
        if !in_group && self.peek_at(1).kind == Define {
          break
        } else {
          match self.parse_quantified() {
            Ok((item, h)) => {
              items.push(item)
              if h > max_h {
                max_h = h
              }
            }
            Err(e) => return Err(e)
          }
        }
      _ =>
        match self.parse_quantified() {
          Ok((item, h)) => {
            items.push(item)
            if h > max_h {
              max_h = h
            }
          }
          Err(e) => return Err(e)
        }
    }
  }
  if items.length() == 0 {
    Ok((Seq([]), 1))
  } else if items.length() == 1 {
    Ok((items[0], max_h))
  } else {
    let total_h = max_h + 1
    if self.depth + total_h > max_parse_depth {
      return Err({
        message: "Maximum expression nesting depth (\{max_parse_depth}) exceeded",
        span: self.peek().span,
      })
    }
    Ok((Seq(items), total_h))
  }
}

///|
fn Parser::parse_quantified(self : Parser) -> Result[(Expr, Int32), ParseError] {
  let (init_expr, init_h) = match self.parse_atom() {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let mut expr = init_expr
  let mut ast_h = init_h
  while true {
    let tok = self.peek()
    match tok.kind {
      Star => {
        ast_h += 1
        if self.depth + ast_h > max_parse_depth {
          return Err({
            message: "Maximum expression nesting depth (\{max_parse_depth}) exceeded",
            span: tok.span,
          })
        }
        let _ = self.advance()
        expr = Repeat(expr, 0, None)
      }
      Plus => {
        ast_h += 1
        if self.depth + ast_h > max_parse_depth {
          return Err({
            message: "Maximum expression nesting depth (\{max_parse_depth}) exceeded",
            span: tok.span,
          })
        }
        let _ = self.advance()
        expr = Repeat(expr, 1, None)
      }
      Question => {
        ast_h += 1
        if self.depth + ast_h > max_parse_depth {
          return Err({
            message: "Maximum expression nesting depth (\{max_parse_depth}) exceeded",
            span: tok.span,
          })
        }
        let _ = self.advance()
        expr = Repeat(expr, 0, Some(1))
      }
      Quant(min_v, max_v) => {
        ast_h += 1
        if self.depth + ast_h > max_parse_depth {
          return Err({
            message: "Maximum expression nesting depth (\{max_parse_depth}) exceeded",
            span: tok.span,
          })
        }
        let _ = self.advance()
        expr = Repeat(expr, min_v, max_v)
      }
      _ => break
    }
  }
  Ok((expr, ast_h))
}

///|
fn Parser::parse_atom(self : Parser) -> Result[(Expr, Int32), ParseError] {
  let tok = self.peek()
  match tok.kind {
    StrLit(codes) => {
      let _ = self.advance()
      Ok((Literal(codes), 1))
    }
    CharCls(ranges, negated) => {
      let _ = self.advance()
      Ok((CharClass(ranges, negated), 1))
    }
    Ident(name) => {
      let _ = self.advance()
      Ok((RuleRef(name), 1))
    }
    Dot => {
      let _ = self.advance()
      Ok((AnyChar, 1))
    }
    LParen => {
      if self.depth >= max_parse_depth {
        return Err({
          message: "Maximum group nesting depth (\{max_parse_depth}) exceeded",
          span: tok.span,
        })
      }
      let _ = self.advance()
      self.depth += 1
      self.skip_newlines()
      let (inner, inner_h) = match self.parse_alt(true) {
        Ok(pair) => {
          self.depth -= 1
          pair
        }
        Err(e) => {
          self.depth -= 1
          return Err(e)
        }
      }
      self.skip_newlines()
      match self.peek().kind {
        RParen => {
          let _ = self.advance()
          if self.depth + inner_h > max_parse_depth {
            return Err({
              message: "Maximum expression nesting depth (\{max_parse_depth}) exceeded",
              span: tok.span,
            })
          }
          Ok((inner, inner_h))
        }
        _ =>
          Err({
            message: "Expected ')' to close group",
            span: self.peek().span,
          })
      }
    }
    _ =>
      Err({
        message: "Unexpected token in expression: \{tok.kind.describe()}",
        span: tok.span,
      })
  }
}

///|
/// Parse a GBNF source string into a structured `Grammar` AST.
pub fn parse(src : String) -> Result[Grammar, ParseError] {
  let tokens = match tokenize(src) {
    Ok(ts) => ts
    Err(e) => return Err(e)
  }
  let parser = Parser::new(tokens)
  parser.parse_grammar()
}
