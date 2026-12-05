///|
/// Single activation frame in the incremental grammar automaton.
#derive(Debug, Eq)
priv struct StackFrame {
  rule_id : Int32
  alt_idx : Int32
  elem_idx : Int32
}

///|
/// Incremental stack-based constrained decoding state machine.
pub struct GrammarState {
  grammar : CompiledGrammar
  priv mut stacks : Array[Array[StackFrame]]
}

///|
fn clone_stack(stack : Array[StackFrame]) -> Array[StackFrame] {
  let out : Array[StackFrame] = []
  for f in stack {
    out.push(f)
  }
  out
}

///|
fn stack_key(stack : Array[StackFrame]) -> String {
  let buf = StringBuilder()
  for i = 0; i < stack.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(';')
    }
    let f = stack[i]
    buf.write_string("\{f.rule_id}:\{f.alt_idx}:\{f.elem_idx}")
  }
  buf.to_string()
}

///|
/// Expand all non-terminals at the top of `stack` until every resulting stack
/// is either complete (empty) or paused at a terminal `CharRanges` element.
/// Applies tail-call optimization so right-recursive rules run in O(1) stack depth.
fn expand_into(
  grammar : CompiledGrammar,
  initial : Array[StackFrame],
  out : Array[Array[StackFrame]],
  seen_terminal : Map[String, Bool],
  seen_expand : Map[String, Bool],
) -> Unit {
  let work : Array[Array[StackFrame]] = [initial]
  let mut head = 0
  while head < work.length() {
    let cur = work[head]
    head += 1
    // Pop completed frames.
    while cur.length() > 0 {
      let top = cur[cur.length() - 1]
      let seq = grammar.rules[top.rule_id].alts[top.alt_idx]
      if top.elem_idx >= seq.length() {
        let _ = cur.pop()
      } else {
        break
      }
    }
    if cur.length() == 0 {
      if !seen_terminal.contains("") {
        seen_terminal[""] = true
        out.push([])
      }
      continue
    }
    let key = stack_key(cur)
    if seen_expand.contains(key) {
      continue
    }
    seen_expand[key] = true
    let top = cur[cur.length() - 1]
    let seq = grammar.rules[top.rule_id].alts[top.alt_idx]
    match seq[top.elem_idx] {
      CharRanges(_) =>
        if !seen_terminal.contains(key) {
          seen_terminal[key] = true
          out.push(cur)
        }
      RuleRef(target_id) => {
        // Prepare continuation stack with tail-call optimization.
        let cont = clone_stack(cur)
        let next_idx = top.elem_idx + 1
        if next_idx >= seq.length() {
          let _ = cont.pop()
        } else {
          cont[cont.length() - 1] = {
            rule_id: top.rule_id,
            alt_idx: top.alt_idx,
            elem_idx: next_idx,
          }
        }
        let target_alts = grammar.rules[target_id].alts
        for alt_i = 0; alt_i < target_alts.length(); alt_i = alt_i + 1 {
          let branch = clone_stack(cont)
          branch.push({ rule_id: target_id, alt_idx: alt_i, elem_idx: 0, })
          work.push(branch)
        }
      }
    }
  }
}

///|
fn step_stacks(
  grammar : CompiledGrammar,
  stacks : Array[Array[StackFrame]],
  cp : Int32,
) -> Array[Array[StackFrame]] {
  let next_stacks : Array[Array[StackFrame]] = []
  let seen_terminal : Map[String, Bool] = Map([])
  let seen_expand : Map[String, Bool] = Map([])
  for stack in stacks {
    if stack.length() == 0 {
      continue
    }
    let top = stack[stack.length() - 1]
    let seq = grammar.rules[top.rule_id].alts[top.alt_idx]
    match seq[top.elem_idx] {
      CharRanges(ranges) =>
        if ranges_contains(ranges, cp) {
          let advanced = clone_stack(stack)
          let next_idx = top.elem_idx + 1
          if next_idx >= seq.length() {
            let _ = advanced.pop()
          } else {
            advanced[advanced.length() - 1] = {
              rule_id: top.rule_id,
              alt_idx: top.alt_idx,
              elem_idx: next_idx,
            }
          }
          expand_into(
            grammar, advanced, next_stacks, seen_terminal, seen_expand,
          )
        }
      RuleRef(_) => ()
    }
  }
  next_stacks
}

///|
/// Create a fresh incremental decoding state starting from the grammar's `root` rule.
pub fn GrammarState::new(grammar : CompiledGrammar) -> GrammarState {
  let initial_stacks : Array[Array[StackFrame]] = []
  let seen_terminal : Map[String, Bool] = Map([])
  let seen_expand : Map[String, Bool] = Map([])
  let root_alts = grammar.rules[grammar.root_id].alts
  for alt_i = 0; alt_i < root_alts.length(); alt_i = alt_i + 1 {
    expand_into(
      grammar,
      [{ rule_id: grammar.root_id, alt_idx: alt_i, elem_idx: 0, }],
      initial_stacks,
      seen_terminal,
      seen_expand,
    )
  }
  { grammar, stacks: initial_stacks, }
}

///|
/// Return true iff the input consumed so far constitutes a complete valid match.
pub fn GrammarState::is_complete(self : GrammarState) -> Bool {
  for s in self.stacks {
    if s.length() == 0 {
      return true
    }
  }
  false
}

///|
/// Return the number of currently active parse stacks (for diagnostics/debugging).
pub fn GrammarState::active_stack_count(self : GrammarState) -> Int32 {
  self.stacks.length()
}

///|
/// Transactionally feed one Unicode code point.
/// Returns `true` and advances the state if legal; returns `false` leaving state unchanged otherwise.
pub fn GrammarState::accept_codepoint(self : GrammarState, cp : Int32) -> Bool {
  let next = step_stacks(self.grammar, self.stacks, cp)
  if next.length() == 0 {
    false
  } else {
    self.stacks = next
    true
  }
}

///|
/// Transactionally feed one `Char`.
pub fn GrammarState::accept_char(self : GrammarState, c : Char) -> Bool {
  self.accept_codepoint(c.to_int())
}

///|
/// Transactionally feed an entire UTF-8 string (e.g., an LLM token).
/// If any character is illegal, returns `false` and rolls back to the prior state.
pub fn GrammarState::accept_str(self : GrammarState, s : String) -> Bool {
  let mut cur = self.stacks
  for c in s {
    let next = step_stacks(self.grammar, cur, c.to_int())
    if next.length() == 0 {
      return false
    }
    cur = next
  }
  self.stacks = cur
  true
}

///|
/// Return true iff the entire string `s` is a complete valid sentence of this grammar.
pub fn CompiledGrammar::matches(self : CompiledGrammar, s : String) -> Bool {
  let state = GrammarState::new(self)
  if !state.accept_str(s) {
    return false
  }
  state.is_complete()
}
