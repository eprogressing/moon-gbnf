///|
/// Deep-clone the decoding state for Beam Search, backtracking, or speculative decoding.
pub fn GrammarState::clone(self : GrammarState) -> GrammarState {
  let cloned : Array[Array[StackFrame]] = []
  for s in self.stacks {
    cloned.push(clone_stack(s))
  }
  { grammar: self.grammar, stacks: cloned, }
}

///|
/// Compute the normalized union of all Unicode code point ranges legally accepted next.
pub fn GrammarState::allowed_ranges(self : GrammarState) -> Array[CharRange] {
  let raw : Array[CharRange] = []
  for stack in self.stacks {
    if stack.length() == 0 {
      continue
    }
    let top = stack[stack.length() - 1]
    let seq = self.grammar.rules[top.rule_id].alts[top.alt_idx]
    match seq[top.elem_idx] {
      CharRanges(ranges) =>
        for r in ranges {
          raw.push(r)
        }
      RuleRef(_) => ()
    }
  }
  normalize_ranges(raw)
}

///|
/// Non-mutating check whether a single code point can legally be accepted next.
pub fn GrammarState::can_accept_codepoint(
  self : GrammarState,
  cp : Int32,
) -> Bool {
  ranges_contains(self.allowed_ranges(), cp)
}

///|
/// Non-mutating check whether a multi-character token string is legally accepted next.
pub fn GrammarState::can_accept_str(self : GrammarState, s : String) -> Bool {
  if s.length() == 0 {
    return true
  }
  let mut cur = self.stacks
  for c in s {
    let next = step_stacks(self.grammar, cur, c.to_int())
    if next.length() == 0 {
      return false
    }
    cur = next
  }
  true
}

///|
/// Compute a boolean allow-mask over an LLM token vocabulary.
/// If `eos_token_id` is provided, that token is allowed iff `self.is_complete()`.
pub fn GrammarState::mask_vocab(
  self : GrammarState,
  vocab : Array[String],
  eos_token_id~ : Int32 = -1,
) -> Array[Bool] {
  let first_allowed = self.allowed_ranges()
  let complete = self.is_complete()
  let mask : Array[Bool] = []
  for id = 0; id < vocab.length(); id = id + 1 {
    if id == eos_token_id {
      mask.push(complete)
      continue
    }
    let tok = vocab[id]
    if tok.length() == 0 {
      mask.push(false)
      continue
    }
    // Fast-path filter on first Unicode scalar value before stepping full stacks.
    let mut first_cp : Int32 = -1
    let mut count = 0
    for c in tok {
      if count == 0 {
        first_cp = c.to_int()
      }
      count += 1
      if count > 1 {
        break
      }
    }
    if !ranges_contains(first_allowed, first_cp) {
      mask.push(false)
    } else if count == 1 {
      mask.push(true)
    } else {
      mask.push(self.can_accept_str(tok))
    }
  }
  mask
}

///|
/// Return the list of allowed token IDs for an LLM vocabulary at the current state.
pub fn GrammarState::allowed_token_ids(
  self : GrammarState,
  vocab : Array[String],
  eos_token_id~ : Int32 = -1,
) -> Array[Int32] {
  let mask = self.mask_vocab(vocab, eos_token_id~)
  let ids : Array[Int32] = []
  for id = 0; id < mask.length(); id = id + 1 {
    if mask[id] {
      ids.push(id)
    }
  }
  ids
}
