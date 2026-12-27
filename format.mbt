///|
/// Write an escaped code point inside a GBNF string literal.
fn write_escaped_string_cp(buf : StringBuilder, cp : Int32) -> Unit {
  if cp == 10 {
    buf.write_string("\\n")
  } else if cp == 13 {
    buf.write_string("\\r")
  } else if cp == 9 {
    buf.write_string("\\t")
  } else if cp == 34 {
    buf.write_string("\\\"")
  } else if cp == 92 {
    buf.write_string("\\\\")
  } else if cp >= 32 && cp <= 126 {
    buf.write_char(cp.unsafe_to_char())
  } else if cp >= 0 && cp <= 0xFF {
    buf.write_string("\\x")
    write_hex_padded(buf, cp, 2)
  } else if cp >= 0 && cp <= 0xFFFF {
    buf.write_string("\\u")
    write_hex_padded(buf, cp, 4)
  } else {
    buf.write_string("\\U")
    write_hex_padded(buf, cp, 8)
  }
}

///|
/// Write an escaped code point inside a GBNF character class `[...]`.
fn write_escaped_class_cp(buf : StringBuilder, cp : Int32) -> Unit {
  if cp == 10 {
    buf.write_string("\\n")
  } else if cp == 13 {
    buf.write_string("\\r")
  } else if cp == 9 {
    buf.write_string("\\t")
  } else if cp == 92 {
    buf.write_string("\\\\")
  } else if cp == 93 {
    buf.write_string("\\]")
  } else if cp == 91 {
    buf.write_string("\\[")
  } else if cp == 45 {
    buf.write_string("\\-")
  } else if cp == 94 {
    buf.write_string("\\^")
  } else if cp >= 32 && cp <= 126 {
    buf.write_char(cp.unsafe_to_char())
  } else if cp >= 0 && cp <= 0xFF {
    buf.write_string("\\x")
    write_hex_padded(buf, cp, 2)
  } else if cp >= 0 && cp <= 0xFFFF {
    buf.write_string("\\u")
    write_hex_padded(buf, cp, 4)
  } else {
    buf.write_string("\\U")
    write_hex_padded(buf, cp, 8)
  }
}

///|
/// Write a non-negative integer as uppercase fixed-width hexadecimal.
fn write_hex_padded(buf : StringBuilder, val : Int32, width : Int32) -> Unit {
  let digits = "0123456789ABCDEF"
  let out : Array[Char] = []
  let mut v = val
  for i = 0; i < width; i = i + 1 {
    let nibble = v & 0xF
    let ch = digits.get_char(nibble).unwrap_or('0')
    out.push(ch)
    v = v >> 4
  }
  for i = width - 1; i >= 0; i = i - 1 {
    buf.write_char(out[i])
  }
}

///|
/// Precedence levels for minimal parenthesization during formatting.
/// 0 = Alt, 1 = Seq, 2 = Repeat, 3 = Atom
fn expr_prec(expr : Expr) -> Int32 {
  match expr {
    Alt(_) => 0
    Seq(_) => 1
    Repeat(_, _, _) => 2
    Literal(_) | CharClass(_, _) | RuleRef(_) | AnyChar => 3
  }
}

///|
priv enum WriteExprOp {
  WriteNode(Expr, Int32)
  WriteText(String)
}

///|
/// Iteratively format an `Expr` into `buf` with minimal parenthesization (O(1) call stack).
fn write_expr(
  buf : StringBuilder,
  root : Expr,
  root_parent_prec : Int32,
) -> Unit {
  let ops : Array[WriteExprOp] = [WriteNode(root, root_parent_prec)]
  while ops.length() > 0 {
    match ops.pop() {
      None => break
      Some(WriteText(s)) => buf.write_string(s)
      Some(WriteNode(expr, parent_prec)) => {
        let prec = expr_prec(expr)
        let needs_parens = prec < parent_prec
        if needs_parens {
          buf.write_char('(')
          ops.push(WriteText(")"))
        }
        match expr {
          Literal(codes) => {
            buf.write_char('"')
            for cp in codes {
              write_escaped_string_cp(buf, cp)
            }
            buf.write_char('"')
          }
          CharClass(ranges, negated) => {
            buf.write_char('[')
            if negated {
              buf.write_char('^')
            }
            for r in ranges {
              write_escaped_class_cp(buf, r.start)
              if r.end != r.start {
                buf.write_char('-')
                write_escaped_class_cp(buf, r.end)
              }
            }
            buf.write_char(']')
          }
          RuleRef(name) => buf.write_string(name)
          AnyChar => buf.write_char('.')
          Seq(items) =>
            for i = items.length() - 1; i >= 0; i = i - 1 {
              ops.push(WriteNode(items[i], 1))
              if i > 0 {
                ops.push(WriteText(" "))
              }
            }
          Alt(branches) =>
            for i = branches.length() - 1; i >= 0; i = i - 1 {
              ops.push(WriteNode(branches[i], 0))
              if i > 0 {
                ops.push(WriteText(" | "))
              }
            }
          Repeat(inner, min_v, max_v) => {
            let suffix = match (min_v, max_v) {
              (0, None) => "*"
              (1, None) => "+"
              (0, Some(1)) => "?"
              (m, Some(n)) if m == n => "{\{m}}"
              (m, Some(n)) => "{\{m},\{n}}"
              (m, None) => "{\{m},}"
            }
            ops.push(WriteText(suffix))
            ops.push(WriteNode(inner, 3))
          }
        }
      }
    }
  }
}

///|
/// Format an expression back into canonical GBNF syntax.
pub fn Expr::to_gbnf(self : Expr) -> String {
  let buf = StringBuilder()
  write_expr(buf, self, 0)
  buf.to_string()
}

///|
/// Format a single rule into canonical GBNF syntax (`name ::= expr`).
pub fn Rule::to_gbnf(self : Rule) -> String {
  let buf = StringBuilder()
  buf.write_string(self.name)
  buf.write_string(" ::= ")
  write_expr(buf, self.expr, 0)
  buf.to_string()
}

///|
/// Format a full grammar into canonical GBNF text.
pub fn Grammar::to_gbnf(self : Grammar) -> String {
  let buf = StringBuilder()
  for i = 0; i < self.rules.length(); i = i + 1 {
    if i > 0 {
      buf.write_char('\n')
    }
    buf.write_string(self.rules[i].to_gbnf())
  }
  buf.to_string()
}
