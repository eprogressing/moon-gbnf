///|
/// Single activation frame in the incremental grammar automaton.
priv struct StackFrame {
  rule_id : Int32
  alt_idx : Int32
  elem_idx : Int32
}

///|
/// Shared empty-stack sentinel stored in unused `StackSet` slots to avoid `Option` boxing.
let empty_stack_sentinel : Array[StackFrame] = []

///|
/// Reusable open-addressed hash set of `Array[StackFrame]` with O(1) generation clearing.
priv struct StackSet {
  mut capacity : Int32
  mut mask : Int32
  mut size : Int32
  mut grow_at : Int32
  mut cur_gen : Int32
  mut gen : FixedArray[Int32]
  mut hashes : FixedArray[Int32]
  mut keys : FixedArray[Array[StackFrame]]
}

///|
/// Maximum active parse stacks retained in a single decoding step to prevent
/// exponential memory exhaustion on highly ambiguous grammars.
let max_active_stacks : Int32 = 4096

///|
/// Reusable scratch buffers for `expand_work` / `step_stacks_with` across multiple steps.
priv struct ExpandScratch {
  work : Array[Array[StackFrame]]
  seen : StackSet
  mut overflowed : Bool
}

///|
/// Incremental stack-based constrained decoding state machine.
pub struct GrammarState {
  grammar : CompiledGrammar
  priv mut stacks : Array[Array[StackFrame]]
  priv mut cached_allowed : Array[CharRange]?
  priv mut cached_ascii_map : FixedArray[Bool]?
  priv mut limit_exceeded : Bool
  priv scratch : ExpandScratch
}

///|
/// Compute a fast, allocation-free 32-bit FNV-1a + Murmur3 avalanche hash of a parse stack.
fn hash_stack(stack : Array[StackFrame]) -> Int32 {
  let mut h : UInt32 = 2166136261U
  let len = stack.length()
  for i = 0; i < len; i = i + 1 {
    let f = stack[i]
    h = (h ^ f.rule_id.reinterpret_as_uint()) * 16777619U
    h = (h ^ f.alt_idx.reinterpret_as_uint()) * 16777619U
    h = (h ^ f.elem_idx.reinterpret_as_uint()) * 16777619U
  }
  h = h ^ (h >> 16)
  h = h * 0x85EBCA6BU
  h = h ^ (h >> 13)
  h = h * 0xC2B2AE35U
  h = h ^ (h >> 16)
  h.reinterpret_as_int()
}

///|
/// Structural equality on two `Array[StackFrame]` without virtual dispatch.
fn stack_frames_equal(a : Array[StackFrame], b : Array[StackFrame]) -> Bool {
  let len = a.length()
  if len != b.length() {
    return false
  }
  for i = 0; i < len; i = i + 1 {
    let fa = a[i]
    let fb = b[i]
    if fa.rule_id != fb.rule_id ||
      fa.alt_idx != fb.alt_idx ||
      fa.elem_idx != fb.elem_idx {
      return false
    }
  }
  true
}

///|
/// Compute an allocation-free 32-bit hash of a deterministic list of active stacks.
fn hash_stack_list(stacks : Array[Array[StackFrame]]) -> Int32 {
  let mut h : UInt32 = 2166136261U
  let len = stacks.length()
  h = (h ^ len.reinterpret_as_uint()) * 16777619U
  for i = 0; i < len; i = i + 1 {
    let sh = hash_stack(stacks[i]).reinterpret_as_uint()
    h = (h ^ sh) * 16777619U
  }
  h = h ^ (h >> 16)
  h = h * 0x85EBCA6BU
  h = h ^ (h >> 13)
  h = h * 0xC2B2AE35U
  h = h ^ (h >> 16)
  h.reinterpret_as_int()
}

///|
/// Structural equality on two active stack lists.
fn stack_lists_equal(
  a : Array[Array[StackFrame]],
  b : Array[Array[StackFrame]],
) -> Bool {
  let len = a.length()
  if len != b.length() {
    return false
  }
  for i = 0; i < len; i = i + 1 {
    if !stack_frames_equal(a[i], b[i]) {
      return false
    }
  }
  true
}

///|
fn StackSet::new(initial_cap~ : Int32 = 16) -> StackSet {
  let cap = if initial_cap < 16 { 16 } else { initial_cap }
  {
    capacity: cap,
    mask: cap - 1,
    size: 0,
    grow_at: cap / 2,
    cur_gen: 1,
    gen: FixedArray::make(cap, 0),
    hashes: FixedArray::make(cap, 0),
    keys: FixedArray::make(cap, empty_stack_sentinel),
  }
}

///|
fn StackSet::clear(self : StackSet) -> Unit {
  if self.size == 0 {
    return
  }
  self.size = 0
  if self.capacity > 256 {
    let cap = 64
    self.capacity = cap
    self.mask = cap - 1
    self.grow_at = cap / 2
    self.cur_gen = 1
    self.gen = FixedArray::make(cap, 0)
    self.hashes = FixedArray::make(cap, 0)
    self.keys = FixedArray::make(cap, empty_stack_sentinel)
  } else if self.cur_gen >= 0x7FFF_FFFE {
    self.gen.fill(0)
    self.keys.fill(empty_stack_sentinel)
    self.cur_gen = 1
  } else {
    self.cur_gen += 1
  }
}

///|
fn StackSet::grow(self : StackSet) -> Unit {
  if self.capacity >= 0x4000_0000 {
    return
  }
  let old_cap = self.capacity
  let old_gen = self.gen
  let old_hashes = self.hashes
  let old_keys = self.keys
  let g = self.cur_gen
  let new_cap = old_cap * 2
  let new_mask = new_cap - 1
  let new_gen = FixedArray::make(new_cap, 0)
  let new_hashes = FixedArray::make(new_cap, 0)
  let new_keys = FixedArray::make(new_cap, empty_stack_sentinel)
  for i = 0; i < old_cap; i = i + 1 {
    if old_gen[i] == g {
      let h = old_hashes[i]
      let mut idx = h & new_mask
      while new_gen[idx] == 1 {
        idx = (idx + 1) & new_mask
      }
      new_gen[idx] = 1
      new_hashes[idx] = h
      new_keys[idx] = old_keys[i]
    }
  }
  self.capacity = new_cap
  self.mask = new_mask
  self.grow_at = new_cap / 2
  self.cur_gen = 1
  self.gen = new_gen
  self.hashes = new_hashes
  self.keys = new_keys
}

///|
fn StackSet::insert_with_hash(
  self : StackSet,
  key : Array[StackFrame],
  h : Int32,
) -> Bool {
  if self.size >= self.grow_at {
    self.grow()
  }
  let g = self.cur_gen
  let m = self.mask
  let mut idx = h & m
  while self.gen[idx] == g {
    if self.hashes[idx] == h && stack_frames_equal(self.keys[idx], key) {
      return false
    }
    idx = (idx + 1) & m
  }
  self.gen[idx] = g
  self.hashes[idx] = h
  self.keys[idx] = key
  self.size += 1
  true
}

///|
fn ExpandScratch::new() -> ExpandScratch {
  { work: [], seen: StackSet::new(), overflowed: false, }
}

///|
fn clone_stacks(stacks : Array[Array[StackFrame]]) -> Array[Array[StackFrame]] {
  let out : Array[Array[StackFrame]] = Array(capacity=stacks.length())
  for s in stacks {
    out.push(s.copy())
  }
  out
}

///|
fn copy_with_replaced_top(
  stack : Array[StackFrame],
  frame : StackFrame,
) -> Array[StackFrame] {
  let out = stack.copy()
  out[out.length() - 1] = frame
  out
}

///|
fn copy_pop_top(stack : Array[StackFrame]) -> Array[StackFrame] {
  let len = stack.length()
  if len <= 1 {
    return []
  }
  let out : Array[StackFrame] = Array(capacity=len - 1)
  for i = 0; i < len - 1; i = i + 1 {
    out.push(stack[i])
  }
  out
}

///|
fn copy_and_push(
  stack : Array[StackFrame],
  frame : StackFrame,
) -> Array[StackFrame] {
  let len = stack.length()
  let out : Array[StackFrame] = Array(capacity=len + 1)
  for i = 0; i < len; i = i + 1 {
    out.push(stack[i])
  }
  out.push(frame)
  out
}

///|
/// Fast membership check on a normalized `Array[CharRange]` avoiding binary search setup for 0/1-element lists.
fn fast_ranges_contains(ranges : Array[CharRange], cp : Int32) -> Bool {
  let len = ranges.length()
  if len == 0 {
    return false
  }
  if len == 1 {
    let r = ranges[0]
    return cp >= r.start && cp <= r.end
  }
  let mut lo : Int32 = 0
  let mut hi : Int32 = len - 1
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
/// Check whether the top terminal element of `stack` matches `cp`.
fn stack_top_matches(
  grammar : CompiledGrammar,
  stack : Array[StackFrame],
  cp : Int32,
) -> Bool {
  if stack.length() == 0 {
    return false
  }
  let top = stack[stack.length() - 1]
  let seq = grammar.rules[top.rule_id].alts[top.alt_idx]
  match seq[top.elem_idx] {
    CharRanges(ranges) => fast_ranges_contains(ranges, cp)
    RuleRef(_) => false
  }
}

///|
/// Decode one Unicode scalar value (or unpaired UTF-16 code unit) at `idx`,
/// matching `String::iter()` / `for c in s` semantics bit-for-bit.
fn decode_cp_at(s : String, idx : Int32, len : Int32) -> (Int32, Int32) {
  let cu1 = s[idx]
  let u1 = cu1.to_int()
  if u1 < 0x80 {
    return (u1, idx + 1)
  }
  if cu1.is_leading_surrogate() && idx + 1 < len {
    let cu2 = s[idx + 1]
    if cu2.is_trailing_surrogate() {
      let cp = ((u1 - 0xD800) << 10) + (cu2.to_int() - 0xDC00) + 0x10000
      return (cp, idx + 2)
    }
  }
  (u1, idx + 1)
}

///|
/// Build a 128-entry ASCII lookup bitmap from a sorted, normalized `Array[CharRange]`.
fn build_ascii_bitmap(ranges : Array[CharRange]) -> FixedArray[Bool] {
  let map = FixedArray::make(128, false)
  for r in ranges {
    if r.start > 127 {
      break
    }
    let s = if r.start < 0 { 0 } else { r.start }
    let e = if r.end > 127 { 127 } else { r.end }
    for cp = s; cp <= e; cp = cp + 1 {
      map[cp] = true
    }
  }
  map
}

///|
/// Compute the normalized union of allowed `CharRange`s across `stacks`.
fn stacks_allowed_ranges(
  grammar : CompiledGrammar,
  stacks : Array[Array[StackFrame]],
) -> Array[CharRange] {
  let len = stacks.length()
  if len == 0 {
    return []
  }
  if len == 1 {
    let stack = stacks[0]
    if stack.length() == 0 {
      return []
    }
    let top = stack[stack.length() - 1]
    let seq = grammar.rules[top.rule_id].alts[top.alt_idx]
    match seq[top.elem_idx] {
      CharRanges(ranges) =>
        if ranges.length() == 1 {
          let r = ranges[0]
          if r.start >= 0 && r.end <= 0x10FFFF && r.start <= r.end {
            return ranges.copy()
          }
          return normalize_ranges(ranges)
        } else {
          return normalize_ranges(ranges)
        }
      RuleRef(_) => return []
    }
  }
  let raw : Array[CharRange] = []
  for stack in stacks {
    if stack.length() == 0 {
      continue
    }
    let top = stack[stack.length() - 1]
    let seq = grammar.rules[top.rule_id].alts[top.alt_idx]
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
/// Expand all non-terminals in `scratch.work` until every resulting stack
/// is either complete (empty) or paused at a terminal `CharRanges` element.
/// Applies tail-call optimization so right-recursive rules run in O(1) stack depth.
fn expand_work(
  grammar : CompiledGrammar,
  scratch : ExpandScratch,
) -> Array[Array[StackFrame]] {
  let work = scratch.work
  let seen = scratch.seen
  seen.clear()
  scratch.overflowed = false
  let out : Array[Array[StackFrame]] = []
  let mut has_empty = false
  let mut head = 0
  let max_work_items = max_active_stacks * 8
  while head < work.length() {
    if out.length() >= max_active_stacks || work.length() > max_work_items {
      scratch.overflowed = true
      work.clear()
      return []
    }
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
      if !has_empty {
        has_empty = true
        out.push([])
      }
      continue
    }
    let h = hash_stack(cur)
    if !seen.insert_with_hash(cur, h) {
      continue
    }
    let top = cur[cur.length() - 1]
    let seq = grammar.rules[top.rule_id].alts[top.alt_idx]
    match seq[top.elem_idx] {
      CharRanges(_) => out.push(cur)
      RuleRef(target_id) => {
        // Prepare continuation stack with tail-call optimization.
        let next_idx = top.elem_idx + 1
        let cont = if next_idx >= seq.length() {
          copy_pop_top(cur)
        } else {
          copy_with_replaced_top(cur, {
            rule_id: top.rule_id,
            alt_idx: top.alt_idx,
            elem_idx: next_idx,
          })
        }
        let target_alts = grammar.rules[target_id].alts
        let n_alts = target_alts.length()
        for alt_i = 0; alt_i < n_alts; alt_i = alt_i + 1 {
          let is_last = alt_i == n_alts - 1
          if target_alts[alt_i].length() == 0 {
            if cont.length() == 0 {
              if !has_empty {
                has_empty = true
                out.push([])
              }
            } else if is_last {
              work.push(cont)
            } else {
              work.push(cont.copy())
            }
          } else {
            let frame : StackFrame = {
              rule_id: target_id,
              alt_idx: alt_i,
              elem_idx: 0,
            }
            if is_last {
              cont.push(frame)
              work.push(cont)
            } else {
              work.push(copy_and_push(cont, frame))
            }
          }
        }
      }
    }
  }
  work.clear()
  out
}

///|
/// Advance `stacks` by one code point `cp` using reusable `scratch`.
fn step_stacks_with(
  grammar : CompiledGrammar,
  stacks : Array[Array[StackFrame]],
  cp : Int32,
  scratch : ExpandScratch,
) -> Array[Array[StackFrame]] {
  scratch.overflowed = false
  let len = stacks.length()
  if len == 0 {
    return []
  }
  if len == 1 {
    let stack = stacks[0]
    if stack.length() == 0 {
      return []
    }
    let top = stack[stack.length() - 1]
    let seq = grammar.rules[top.rule_id].alts[top.alt_idx]
    match seq[top.elem_idx] {
      CharRanges(ranges) => {
        if !fast_ranges_contains(ranges, cp) {
          return []
        }
        let next_idx = top.elem_idx + 1
        if next_idx < seq.length() {
          match seq[next_idx] {
            CharRanges(_) =>
              return [
                copy_with_replaced_top(stack, {
                  rule_id: top.rule_id,
                  alt_idx: top.alt_idx,
                  elem_idx: next_idx,
                }),
              ]
            RuleRef(_) => ()
          }
        }
        scratch.work.clear()
        let advanced = if next_idx >= seq.length() {
          copy_pop_top(stack)
        } else {
          copy_with_replaced_top(stack, {
            rule_id: top.rule_id,
            alt_idx: top.alt_idx,
            elem_idx: next_idx,
          })
        }
        scratch.work.push(advanced)
        return expand_work(grammar, scratch)
      }
      RuleRef(_) => return []
    }
  }
  scratch.work.clear()
  for stack in stacks {
    if stack.length() == 0 {
      continue
    }
    let top = stack[stack.length() - 1]
    let seq = grammar.rules[top.rule_id].alts[top.alt_idx]
    match seq[top.elem_idx] {
      CharRanges(ranges) =>
        if fast_ranges_contains(ranges, cp) {
          let next_idx = top.elem_idx + 1
          let advanced = if next_idx >= seq.length() {
            copy_pop_top(stack)
          } else {
            copy_with_replaced_top(stack, {
              rule_id: top.rule_id,
              alt_idx: top.alt_idx,
              elem_idx: next_idx,
            })
          }
          scratch.work.push(advanced)
        }
      RuleRef(_) => ()
    }
  }
  if scratch.work.length() == 0 {
    return []
  }
  expand_work(grammar, scratch)
}

///|
/// Step `start` stacks through UTF-16 string `s` starting at code-unit index `from_cu`.
fn step_str_stacks(
  grammar : CompiledGrammar,
  start : Array[Array[StackFrame]],
  s : String,
  from_cu~ : Int32 = 0,
  scratch~ : ExpandScratch,
) -> Array[Array[StackFrame]]? {
  let len = s.length()
  let mut cur = start
  let mut idx = from_cu
  while idx < len {
    let (cp, next_idx) = decode_cp_at(s, idx, len)
    let next = step_stacks_with(grammar, cur, cp, scratch)
    if next.length() == 0 {
      return None
    }
    cur = next
    idx = next_idx
  }
  Some(cur)
}

///|
fn GrammarState::invalidate_cache(self : GrammarState) -> Unit {
  self.cached_allowed = None
  self.cached_ascii_map = None
}

///|
fn GrammarState::ensure_allowed_ranges(self : GrammarState) -> Array[CharRange] {
  match self.cached_allowed {
    Some(r) => r
    None => {
      let computed = stacks_allowed_ranges(self.grammar, self.stacks)
      self.cached_allowed = Some(computed)
      computed
    }
  }
}

///|
fn GrammarState::ensure_ascii_bitmap(self : GrammarState) -> FixedArray[Bool] {
  match self.cached_ascii_map {
    Some(m) => m
    None => {
      let m = build_ascii_bitmap(self.ensure_allowed_ranges())
      self.cached_ascii_map = Some(m)
      m
    }
  }
}

///|
/// Create a fresh incremental decoding state starting from the grammar's `root` rule.
pub fn GrammarState::new(grammar : CompiledGrammar) -> GrammarState {
  let scratch = ExpandScratch::new()
  let root_alts = grammar.rules[grammar.root_id].alts
  for alt_i = 0; alt_i < root_alts.length(); alt_i = alt_i + 1 {
    if root_alts[alt_i].length() == 0 {
      scratch.work.push([])
    } else {
      scratch.work.push([
        { rule_id: grammar.root_id, alt_idx: alt_i, elem_idx: 0, },
      ])
    }
  }
  let initial_stacks = expand_work(grammar, scratch)
  {
    grammar,
    stacks: initial_stacks,
    cached_allowed: None,
    cached_ascii_map: None,
    limit_exceeded: scratch.overflowed,
    scratch,
  }
}

///|
/// Return `true` iff the most recent expansion exceeded the active-stack resource budget.
pub fn GrammarState::stack_limit_exceeded(self : GrammarState) -> Bool {
  self.limit_exceeded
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
  if cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF) {
    return false
  }
  let next = step_stacks_with(self.grammar, self.stacks, cp, self.scratch)
  self.limit_exceeded = self.scratch.overflowed
  if next.length() == 0 {
    false
  } else {
    self.stacks = next
    self.invalidate_cache()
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
  if s.length() == 0 {
    return true
  }
  match step_str_stacks(self.grammar, self.stacks, s, scratch=self.scratch) {
    Some(next) => {
      self.stacks = next
      self.limit_exceeded = false
      self.invalidate_cache()
      true
    }
    None => {
      self.limit_exceeded = self.scratch.overflowed
      false
    }
  }
}

///|
/// Reset this decoding state back to the initial `root` state, reusing internal scratch buffers.
pub fn GrammarState::reset(self : GrammarState) -> Unit {
  self.scratch.work.clear()
  let root_alts = self.grammar.rules[self.grammar.root_id].alts
  for alt_i = 0; alt_i < root_alts.length(); alt_i = alt_i + 1 {
    if root_alts[alt_i].length() == 0 {
      self.scratch.work.push([])
    } else {
      self.scratch.work.push([
        { rule_id: self.grammar.root_id, alt_idx: alt_i, elem_idx: 0, },
      ])
    }
  }
  self.stacks = expand_work(self.grammar, self.scratch)
  self.limit_exceeded = self.scratch.overflowed
  self.invalidate_cache()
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

///|
/// Checked whole-string matcher returning `Err(())` whenever active-stack expansion
/// exceeds `max_active_stacks` (preventing Layer 1 candidate matching from misinterpreting
/// stack-limit exhaustion as a negative match).
fn CompiledGrammar::matches_checked(
  self : CompiledGrammar,
  s : String,
) -> Result[Bool, Unit] {
  let state = GrammarState::new(self)
  if state.stack_limit_exceeded() {
    return Err(())
  }
  if !state.accept_str(s) {
    return if state.stack_limit_exceeded() { Err(()) } else { Ok(false) }
  }
  Ok(state.is_complete())
}

///|
/// Return representative code points accepted by at least `min_overlap` active
/// stacks in `stacks`, together with a `truncated` flag indicating whether any
/// additional shared-literal candidates (or event sweep points) were dropped by
/// the `max_candidates` / `max_events` caps.
fn top_overlapping_codepoints_checked(
  grammar : CompiledGrammar,
  stacks : Array[Array[StackFrame]],
  max_candidates : Int32,
  min_overlap~ : Int32 = 2,
  keep_all_ranges~ : Bool = false,
) -> (Array[Int32], Bool) {
  let events : Array[(Int32, Int32)] = []
  let literal_counts : Map[Int32, Int32] = Map([])
  let max_events : Int32 = 8192
  let mut truncated = false
  for stack in stacks {
    if stack.length() == 0 {
      continue
    }
    let top = stack[stack.length() - 1]
    let seq = grammar.rules[top.rule_id].alts[top.alt_idx]
    match seq[top.elem_idx] {
      CharRanges(ranges) =>
        for r in ranges {
          if events.length() >= max_events {
            truncated = true
            break
          }
          if r.start == r.end {
            literal_counts[r.start] = literal_counts.get(r.start).unwrap_or(0) +
              1
          }
          events.push((r.start, 1))
          if r.end < 0x10FFFF {
            events.push((r.end + 1, -1))
          }
        }
      RuleRef(_) => ()
    }
    if events.length() >= max_events {
      truncated = true
      break
    }
  }
  if events.length() == 0 {
    return ([], truncated)
  }
  events.sort_by(fn(a, b) {
    if a.0 != b.0 {
      a.0.compare(b.0)
    } else {
      a.1.compare(b.1)
    }
  })
  // Tuple: (cp, total_overlap, literal_overlap, is_ws)
  let scored : Array[(Int32, Int32, Int32, Bool)] = []
  let mut cur : Int32 = 0
  let mut idx = 0
  while idx < events.length() {
    let pos = events[idx].0
    while idx < events.length() && events[idx].0 == pos {
      cur += events[idx].1
      idx += 1
    }
    if cur >= min_overlap {
      let is_ws = pos == 32 || pos == 9 || pos == 10 || pos == 13
      let lit_cnt = literal_counts.get(pos).unwrap_or(0)
      scored.push((pos, cur, lit_cnt, is_ws))
    }
  }
  if scored.length() == 0 {
    return ([], truncated)
  }
  scored.sort_by(fn(a, b) {
    if a.3 != b.3 {
      if a.3 {
        1
      } else {
        -1
      }
    } else if a.2 != b.2 {
      b.2.compare(a.2)
    } else if a.1 != b.1 {
      b.1.compare(a.1)
    } else if (a.0 == 92) != (b.0 == 92) {
      if a.0 == 92 {
        1
      } else {
        -1
      }
    } else {
      a.0.compare(b.0)
    }
  })
  let out : Array[Int32] = []
  let mut wildcard_added : Int32 = 0
  for i = 0; i < scored.length(); i = i + 1 {
    let item = scored[i]
    if item.2 == 0 {
      if !keep_all_ranges && wildcard_added >= 2 && out.length() > 0 {
        continue
      }
      if out.length() >= max_candidates {
        truncated = true
        break
      }
      wildcard_added += 1
      out.push(item.0)
    } else {
      if out.length() >= max_candidates {
        truncated = true
        break
      }
      out.push(item.0)
    }
  }
  (out, truncated)
}

///|
/// Witness-based bounded shared-prefix exploration on the real `step_stacks_with`
/// automaton. Under `can_exceed_cap == true`, EVERY incomplete exploration cutoff
/// (high-arity start, candidate truncation, branch-point budget, depth/step horizon,
/// or remaining multi-stack BFS frontier) fails closed (`return true`) so no
/// high-fanout overflowing corridor can slip past an unexplored boundary.
fn CompiledGrammar::probe_shared_prefix_overflow(
  self : CompiledGrammar,
  start_stacks : Array[Array[StackFrame]],
  safe_cap : Int32,
  scratch : ExpandScratch,
  global_steps : Ref[Int32],
  high_arity_start~ : Bool = false,
  can_exceed_cap~ : Bool = false,
) -> Bool {
  let max_global_steps : Int32 = 32_768
  // Branch-aware corridor trace: follows lockstep corridors up to 2,048 steps
  // (wide frontiers up to 256 steps). Under `can_exceed_cap`, explores all
  // overlapping continuations at branch points (up to 64 queued branches) and
  // fails closed on any candidate truncation, branch-limit overflow, or unresolved horizon.
  let run_corridor = fn(
    seed : Array[Array[StackFrame]],
    is_root_start : Bool,
  ) -> Bool {
    let greedy_visited : Map[Int32, Bool] = Map([])
    greedy_visited[hash_stack_list(seed)] = true
    let branch_stack : Array[(Array[Array[StackFrame]], Int32, Int32)] = [
      (seed, 0, 0),
    ]
    let max_lockstep_depth : Int32 = 2048
    let max_wide_depth : Int32 = 256
    let max_branches : Int32 = 64
    let mut branches_used : Int32 = 1
    while branch_stack.length() > 0 {
      let (init_st, init_d, init_w) = match branch_stack.pop() {
        Some(item) => item
        None => break
      }
      let mut g_stacks = init_st
      let mut wide_steps : Int32 = init_w
      let mut resolved_naturally = false
      for d = init_d
          d < max_lockstep_depth &&
         wide_steps < max_wide_depth &&
         global_steps.val < max_global_steps
          d = d + 1 {
        if g_stacks.length() > 16 {
          wide_steps += 1
        }
        let max_cands : Int32 = if can_exceed_cap { 32 } else { 1 }
        let (cands_raw, trunc) = top_overlapping_codepoints_checked(
          self,
          g_stacks,
          max_cands,
          keep_all_ranges=can_exceed_cap,
        )
        if can_exceed_cap && trunc {
          return true
        }
        let had_overlap = cands_raw.length() > 0
        let cands = if had_overlap {
          cands_raw
        } else {
          top_overlapping_codepoints_checked(self, g_stacks, 1, min_overlap=1).0
        }
        if cands.length() == 0 {
          resolved_naturally = true
          break
        }
        // Under `can_exceed_cap`, enqueue every alternative overlapping continuation
        // so competing short branches can never mask a divergent overflowing suffix.
        if can_exceed_cap && cands.length() > 1 {
          for ci = cands.length() - 1; ci >= 1; ci = ci - 1 {
            if global_steps.val >= max_global_steps ||
              branches_used >= max_branches {
              return true
            }
            global_steps.val += 1
            let alt_next = step_stacks_with(self, g_stacks, cands[ci], scratch)
            if scratch.overflowed || alt_next.length() > safe_cap {
              return true
            }
            let mut alt_non_empty : Int32 = 0
            for st in alt_next {
              if st.length() > 0 {
                alt_non_empty += 1
              }
            }
            if alt_non_empty >= 2 {
              let ah = hash_stack_list(alt_next)
              if !greedy_visited.contains(ah) {
                greedy_visited[ah] = true
                branches_used += 1
                branch_stack.push((alt_next, d + 1, wide_steps))
              }
            }
          }
        }
        global_steps.val += 1
        let next_stacks = step_stacks_with(self, g_stacks, cands[0], scratch)
        if scratch.overflowed || next_stacks.length() > safe_cap {
          return true
        }
        // If no character had overlap >= 2 and stepping the fallback character
        // strictly disambiguated a multi-stack union down to a single stack
        // (e.g., disjoint keys `"a"` vs `"b"`), this corridor is resolved.
        if !had_overlap && g_stacks.length() >= 2 && next_stacks.length() <= 1 {
          resolved_naturally = true
          break
        }
        // High-arity (>256) enum/literal rules that cannot exceed `safe_cap` and strictly
        // shrink on step 1 need no deeper walk.
        if !can_exceed_cap &&
          high_arity_start &&
          is_root_start &&
          d == 0 &&
          next_stacks.length() <= g_stacks.length() {
          return false
        }
        let mut non_empty : Int32 = 0
        for st in next_stacks {
          if st.length() > 0 {
            non_empty += 1
          }
        }
        if non_empty == 0 {
          resolved_naturally = true
          break
        }
        if !can_exceed_cap &&
          next_stacks.length() > 64 &&
          wide_steps >= 72 &&
          next_stacks.length() <= g_stacks.length() {
          resolved_naturally = true
          break
        }
        let h = hash_stack_list(next_stacks)
        if greedy_visited.contains(h) {
          resolved_naturally = true
          break
        }
        greedy_visited[h] = true
        g_stacks = next_stacks
      }
      if !resolved_naturally && can_exceed_cap && g_stacks.length() >= 2 {
        return true
      }
    }
    false
  }
  // Pass A: Branch-aware corridor trace from `start_stacks`.
  if run_corridor(start_stacks, true) {
    return true
  }
  if high_arity_start && !can_exceed_cap {
    return false
  }
  // Pass B: BFS across up to 32 shared literal characters (plus up to 2 wildcards).
  // Under `can_exceed_cap`, fails closed on candidate truncation, continues via
  // `run_corridor` at depth 32, and fails closed if multi-stack frontier nodes remain.
  let visited : Map[Int32, Bool] = Map([])
  visited[hash_stack_list(start_stacks)] = true
  let frontier : Array[(Array[Array[StackFrame]], Int32)] = [(start_stacks, 0)]
  let mut head : Int32 = 0
  let mut local_steps : Int32 = 0
  let max_local_steps : Int32 = 160
  let max_depth : Int32 = 32
  while head < frontier.length() &&
        local_steps < max_local_steps &&
        global_steps.val < max_global_steps {
    let (cur_stacks, depth) = frontier[head]
    head += 1
    if depth >= max_depth {
      if can_exceed_cap &&
        cur_stacks.length() >= 2 &&
        run_corridor(cur_stacks, false) {
        return true
      }
      continue
    }
    let (candidates, trunc) = top_overlapping_codepoints_checked(
      self,
      cur_stacks,
      32,
      keep_all_ranges=can_exceed_cap,
    )
    if can_exceed_cap && trunc {
      return true
    }
    for i = 0; i < candidates.length(); i = i + 1 {
      if local_steps >= max_local_steps || global_steps.val >= max_global_steps {
        if can_exceed_cap {
          return true
        }
        break
      }
      local_steps += 1
      global_steps.val += 1
      let next_stacks = step_stacks_with(
        self,
        cur_stacks,
        candidates[i],
        scratch,
      )
      if scratch.overflowed || next_stacks.length() > safe_cap {
        return true
      }
      let mut non_empty : Int32 = 0
      for st in next_stacks {
        if st.length() > 0 {
          non_empty += 1
        }
      }
      if non_empty < 2 {
        continue
      }
      let h = hash_stack_list(next_stacks)
      if !visited.contains(h) {
        visited[h] = true
        frontier.push((next_stacks, depth + 1))
      }
    }
  }
  if can_exceed_cap && head < frontier.length() {
    let mut probed : Int32 = 0
    while head < frontier.length() && probed < 16 {
      let (rem_stacks, _) = frontier[head]
      head += 1
      if rem_stacks.length() >= 2 {
        probed += 1
        if global_steps.val >= max_global_steps ||
          run_corridor(rem_stacks, false) {
          return true
        }
      }
    }
    while head < frontier.length() {
      let (rem_stacks, _) = frontier[head]
      head += 1
      if rem_stacks.length() >= 2 {
        return true
      }
    }
  }
  false
}

///|
/// Verify that every compiled rule, nullable/multi-branch suffix expansion, and
/// shared-prefix multi-alternative continuation in this grammar can expand within
/// `max_active_stacks` with 64-stack headroom (`safe_cap = 4032`) for enclosing
/// container delimiters.
///
/// Uses iterative `O(V + E)` Kosaraju SCC decomposition, nullable-continuation
/// fanout accounting, and non-tail recursive multiplicity detection so high-fanout
/// or potentially multiplying recursive rules are probed first with conservative
/// fail-closed cutoffs while benign disjoint unions and right-recursive helper
/// loops (`ws`, `char*`) compile cleanly.
fn CompiledGrammar::has_unexpandable_rule(self : CompiledGrammar) -> Bool {
  let num_rules = self.rules.length()
  let safe_cap = max_active_stacks - 64
  // 1. Fixed-point nullability (`nullable`, `ends_nullable`), max reachable
  //    alternative count (`max_reach_alts`), iterative O(V + E) Kosaraju SCC
  //    decomposition, and bottom-up SCC combined branch fanout (`branch_sum_alts`)
  //    accounting for concurrent nullable continuations and non-tail recursive
  //    multiplicity while treating tiny right-recursive helper loops (`ws`/`char*`)
  //    as single-stream helpers.
  let nullable : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let ends_nullable : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let max_reach_alts : FixedArray[Int32] = FixedArray::make(num_rules, 1)
  let entry_alts : FixedArray[Int32] = FixedArray::make(num_rules, 1)
  let branch_sum_alts : FixedArray[Int32] = FixedArray::make(num_rules, 1)
  let fanout_cap : Int32 = 100_000
  let adj : Array[Array[Int32]] = Array(capacity=num_rules)
  let rev_adj : Array[Array[Int32]] = Array(capacity=num_rules)
  let has_self_loop : FixedArray[Bool] = FixedArray::make(num_rules, false)
  for r = 0; r < num_rules; r = r + 1 {
    let ac = self.rules[r].alts.length()
    max_reach_alts[r] = if ac > 1 { ac } else { 1 }
    branch_sum_alts[r] = if ac > 1 { ac } else { 1 }
    adj.push([])
    rev_adj.push([])
  }
  for r = 0; r < num_rules; r = r + 1 {
    for alt in self.rules[r].alts {
      for elem in alt {
        match elem {
          RuleRef(t) => {
            if t == r {
              has_self_loop[r] = true
            }
            adj[r].push(t)
            rev_adj[t].push(r)
          }
          _ => ()
        }
      }
    }
  }
  // Iterative Kosaraju Pass 1: finishing order on `adj`.
  let vis1 : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let finish_order : Array[Int32] = Array(capacity=num_rules)
  let dfs_stack : Array[(Int32, Int32)] = []
  for start_r = 0; start_r < num_rules; start_r = start_r + 1 {
    if vis1[start_r] {
      continue
    }
    vis1[start_r] = true
    dfs_stack.push((start_r, 0))
    while dfs_stack.length() > 0 {
      let top_idx = dfs_stack.length() - 1
      let (u, ei) = dfs_stack[top_idx]
      let nbrs = adj[u]
      if ei < nbrs.length() {
        dfs_stack[top_idx] = (u, ei + 1)
        let v = nbrs[ei]
        if !vis1[v] {
          vis1[v] = true
          dfs_stack.push((v, 0))
        }
      } else {
        let _ = dfs_stack.pop()
        finish_order.push(u)
      }
    }
  }
  // Iterative Kosaraju Pass 2: assign topological `scc_id` on `rev_adj`.
  let scc_id : FixedArray[Int32] = FixedArray::make(num_rules, -1)
  let scc_members : Array[Array[Int32]] = []
  let comp_stack : Array[Int32] = []
  for oi = finish_order.length() - 1; oi >= 0; oi = oi - 1 {
    let start_r = finish_order[oi]
    if scc_id[start_r] >= 0 {
      continue
    }
    let sid = scc_members.length()
    let members : Array[Int32] = []
    scc_id[start_r] = sid
    comp_stack.push(start_r)
    while comp_stack.length() > 0 {
      let u = match comp_stack.pop() {
        Some(x) => x
        None => break
      }
      members.push(u)
      for v in rev_adj[u] {
        if scc_id[v] < 0 {
          scc_id[v] = sid
          comp_stack.push(v)
        }
      }
    }
    scc_members.push(members)
  }
  let in_cycle : FixedArray[Bool] = FixedArray::make(num_rules, false)
  for r = 0; r < num_rules; r = r + 1 {
    if has_self_loop[r] || scc_members[scc_id[r]].length() > 1 {
      in_cycle[r] = true
    }
  }
  // Fixed-point nullability, trailing-nullable propagation, and `max_reach_alts`.
  let mut changed = true
  let mut iters = 0
  while changed && iters < 64 {
    changed = false
    iters += 1
    for r = 0; r < num_rules; r = r + 1 {
      for alt in self.rules[r].alts {
        let mut alt_null = true
        for elem in alt {
          match elem {
            CharRanges(_) => alt_null = false
            RuleRef(t) => {
              if !nullable[t] {
                alt_null = false
              }
              if max_reach_alts[t] > max_reach_alts[r] {
                max_reach_alts[r] = max_reach_alts[t]
                changed = true
              }
            }
          }
        }
        if alt_null && !nullable[r] {
          nullable[r] = true
          changed = true
        }
        if alt.length() > 0 {
          match alt[alt.length() - 1] {
            RuleRef(last_t) =>
              if (nullable[last_t] || ends_nullable[last_t]) &&
                !ends_nullable[r] {
                ends_nullable[r] = true
                changed = true
              }
            CharRanges(_) => ()
          }
        }
      }
    }
  }
  // Bottom-up SCC DAG pass (`sid = num_sccs - 1` down to `0`) computing exact
  // `branch_sum_alts` with concurrent nullable-run fanout, non-tail recursive
  // multiplicity (`non_tail_scc_refs >= 2`), and tiny helper-loop normalization
  // (`ws`, `char*`).
  for sid = scc_members.length() - 1; sid >= 0; sid = sid - 1 {
    let members = scc_members[sid]
    let mut scc_sum : Int32 = 0
    let mut scc_entry : Int32 = 0
    let mut non_tail_scc_refs : Int32 = 0
    for r in members {
      for alt in self.rules[r].alts {
        let alen = alt.length()
        // Compute immediate entry fanout along the leading nullable prefix of `alt`.
        let mut alt_entry : Int32 = 0
        let mut hit_non_null_entry = false
        for ei = 0; ei < alen; ei = ei + 1 {
          match alt[ei] {
            CharRanges(_) => {
              alt_entry += 1
              hit_non_null_entry = true
              break
            }
            RuleRef(t) => {
              let e_contrib : Int32 = if scc_id[t] == sid {
                1
              } else if in_cycle[t] &&
                self.rules[t].alts.length() <= 2 &&
                max_reach_alts[t] <= 3 &&
                branch_sum_alts[t] <= 8 {
                1
              } else {
                entry_alts[t]
              }
              alt_entry += e_contrib
              if alt_entry > fanout_cap {
                alt_entry = fanout_cap
              }
              if !nullable[t] {
                hit_non_null_entry = true
                break
              }
            }
          }
        }
        if !hit_non_null_entry && alt_entry == 0 {
          alt_entry = 1
        }
        scc_entry += alt_entry
        if scc_entry > fanout_cap {
          scc_entry = fanout_cap
        }
        let mut alt_peak : Int32 = 1
        let mut run_sum : Int32 = 0
        for ei = 0; ei < alen; ei = ei + 1 {
          match alt[ei] {
            CharRanges(_) => {
              let cur = run_sum + 1
              if cur > alt_peak {
                alt_peak = cur
              }
              run_sum = 0
            }
            RuleRef(t) => {
              let is_same_scc = scc_id[t] == sid
              if is_same_scc {
                let mut has_non_null_tail = false
                for k = ei + 1; k < alen; k = k + 1 {
                  match alt[k] {
                    CharRanges(_) => {
                      has_non_null_tail = true
                      break
                    }
                    RuleRef(u) =>
                      if !nullable[u] {
                        has_non_null_tail = true
                        break
                      }
                  }
                }
                if has_non_null_tail {
                  non_tail_scc_refs += 1
                }
              }
              let is_tiny_helper = !is_same_scc &&
                in_cycle[t] &&
                self.rules[t].alts.length() <= 2 &&
                max_reach_alts[t] <= 3 &&
                branch_sum_alts[t] <= 8
              let contrib : Int32 = if is_same_scc || is_tiny_helper {
                1
              } else {
                branch_sum_alts[t]
              }
              let t_entry : Int32 = if is_same_scc || is_tiny_helper {
                1
              } else {
                entry_alts[t]
              }
              if nullable[t] {
                run_sum += contrib
                if run_sum > fanout_cap {
                  run_sum = fanout_cap
                }
                if run_sum > alt_peak {
                  alt_peak = run_sum
                }
              } else {
                let entry_cur = run_sum + t_entry
                let cur = if entry_cur > contrib { entry_cur } else { contrib }
                if cur > alt_peak {
                  alt_peak = cur
                }
                run_sum = if ends_nullable[t] { 1 } else { 0 }
              }
            }
          }
        }
        if run_sum >= 2 {
          let end_peak = run_sum + 1
          if end_peak > alt_peak {
            alt_peak = end_peak
          }
        }
        scc_sum += alt_peak
        if scc_sum > fanout_cap {
          scc_sum = fanout_cap
        }
      }
    }
    if non_tail_scc_refs >= 2 {
      scc_sum = fanout_cap
    }
    for r in members {
      entry_alts[r] = scc_entry
      branch_sum_alts[r] = scc_sum
    }
  }
  // 2. Order rules by descending `branch_sum_alts` then `max_reach_alts` (tie-breaking
  //    top-down by rule_id) so high-fanout composite rules are ALWAYS probed first.
  let rule_order : Array[Int32] = Array(capacity=num_rules)
  for r = 0; r < num_rules; r = r + 1 {
    rule_order.push(r)
  }
  rule_order.sort_by(fn(a, b) {
    if branch_sum_alts[a] != branch_sum_alts[b] {
      branch_sum_alts[b].compare(branch_sum_alts[a])
    } else if max_reach_alts[a] != max_reach_alts[b] {
      max_reach_alts[b].compare(max_reach_alts[a])
    } else {
      b.compare(a)
    }
  })
  // 3. Exact `expand_work` check on every rule entry, suffix positions, and
  //    witness-based shared-prefix exploration.
  let scratch = ExpandScratch::new()
  let global_steps : Ref[Int32] = { val: 0, }
  for ord_i = 0; ord_i < num_rules; ord_i = ord_i + 1 {
    let rule_id = rule_order[ord_i]
    scratch.work.clear()
    let alts = self.rules[rule_id].alts
    for alt_i = 0; alt_i < alts.length(); alt_i = alt_i + 1 {
      if alts[alt_i].length() == 0 {
        scratch.work.push([])
      } else {
        scratch.work.push([{ rule_id, alt_idx: alt_i, elem_idx: 0, }])
      }
    }
    let stacks = expand_work(self, scratch)
    if scratch.overflowed || stacks.length() > safe_cap {
      return true
    }
    let mut non_empty : Int32 = 0
    for st in stacks {
      if st.length() > 0 {
        non_empty += 1
      }
    }
    // Check whether this single-alt rule repeats the same `RuleRef` (e.g., lowered
    // regex quantifier `(?:a{1,65}?){65}` even when preceded by `^x{80}` or `^x{500}`).
    let mut repeated_ref_start : Int32 = -1
    if alts.length() == 1 && alts[0].length() >= 8 {
      let ref_counts : Map[Int32, Int32] = Map([])
      let ref_first_pos : Map[Int32, Int32] = Map([])
      for elem_i = 0; elem_i < alts[0].length(); elem_i = elem_i + 1 {
        match alts[0][elem_i] {
          RuleRef(t) => {
            let cnt = ref_counts.get(t).unwrap_or(0) + 1
            ref_counts[t] = cnt
            if !ref_first_pos.contains(t) {
              ref_first_pos[t] = elem_i
            }
            if cnt >= 8 && repeated_ref_start < 0 {
              repeated_ref_start = ref_first_pos.get(t).unwrap_or(elem_i)
            }
          }
          _ => ()
        }
      }
    }
    if alts.length() >= 2 && non_empty >= 2 {
      if self.probe_shared_prefix_overflow(
          stacks,
          safe_cap,
          scratch,
          global_steps,
          high_arity_start=alts.length() > 256,
          can_exceed_cap=branch_sum_alts[rule_id] > safe_cap,
        ) {
        return true
      }
    } else if repeated_ref_start >= 0 {
      scratch.work.clear()
      scratch.work.push([{ rule_id, alt_idx: 0, elem_idx: repeated_ref_start, }])
      let rep_stacks = expand_work(self, scratch)
      if scratch.overflowed || rep_stacks.length() > safe_cap {
        return true
      }
      if self.probe_shared_prefix_overflow(
          rep_stacks, safe_cap, scratch, global_steps,
        ) {
        return true
      }
    }
    for alt_i = 0; alt_i < alts.length(); alt_i = alt_i + 1 {
      let alt = alts[alt_i]
      let alen = alt.length()
      for elem_i = 1; elem_i + 1 < alen; elem_i = elem_i + 1 {
        match alt[elem_i] {
          RuleRef(t) if nullable[t] || elem_i == 1 => {
            scratch.work.clear()
            scratch.work.push([{ rule_id, alt_idx: alt_i, elem_idx: elem_i, }])
            let sub_stacks = expand_work(self, scratch)
            if scratch.overflowed || sub_stacks.length() > safe_cap {
              return true
            }
            if elem_i == 1 {
              let mut sub_non_empty : Int32 = 0
              for st in sub_stacks {
                if st.length() > 0 {
                  sub_non_empty += 1
                }
              }
              if sub_non_empty >= 1 &&
                self.probe_shared_prefix_overflow(
                  sub_stacks, safe_cap, scratch, global_steps,
                ) {
                return true
              }
            }
          }
          _ => ()
        }
      }
    }
  }
  false
}
