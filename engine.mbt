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
  probe_all_starts~ : Bool = false,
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
    let max_branches : Int32 = 256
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
        let use_min_ov : Int32 = if probe_all_starts && d < 3 { 1 } else { 2 }
        let (cands_raw, trunc) = top_overlapping_codepoints_checked(
          self,
          g_stacks,
          max_cands,
          min_overlap=use_min_ov,
          keep_all_ranges=can_exceed_cap,
        )
        if can_exceed_cap && trunc {
          return true
        }
        let had_overlap = cands_raw.length() > 0 && use_min_ov >= 2
        let cands = if cands_raw.length() > 0 {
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
            let should_push = alt_non_empty >= 2 ||
              (
                probe_all_starts &&
                d < 3 &&
                cands.length() <= 8 &&
                alt_non_empty >= 1
              )
            if should_push {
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
  let max_local_steps : Int32 = 1024
  let max_depth : Int32 = 128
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
/// Accumulate non-ASCII Unicode scalars `[ns, ne]` (`ns >= 128`) into a sound
/// 2-hash 64-bit Bloom bitmask `(m1, m2)`. Ranges wider than 63 scalars saturate
/// both masks to `0xFFFFFFFFFFFFFFFFUL` so overlap checks remain 100% sound
/// (zero false negatives) while keeping disjoint multi-character non-ASCII classes
/// (e.g. `[αβ]` vs `[γδ]`, `[😀😁]` vs `[😂😃]`) distinct in O(1) with zero allocation.
fn add_na_range_to_bloom(
  ns : Int32,
  ne : Int32,
  m1 : Ref[UInt64],
  m2 : Ref[UInt64],
) -> Unit {
  if ne - ns >= 64 {
    m1.val = 0xFFFFFFFFFFFFFFFFUL
    m2.val = 0xFFFFFFFFFFFFFFFFUL
  } else {
    for cp = ns; cp <= ne; cp = cp + 1 {
      let b1 = cp & 63
      let b2 = ((cp.reinterpret_as_uint() * 2654435761U) >> 26).reinterpret_as_int() &
        63
      m1.val = m1.val | (1UL << b1)
      m2.val = m2.val | (1UL << b2)
    }
  }
}

///|
/// Accumulate ASCII (`0..127`), non-ASCII (`>= 128`), and sound 2-hash non-ASCII
/// Bloom bitmasks from `ranges` into `(lo, hi, non_ascii, na_m1, na_m2)`.
fn add_ranges_to_first_mask_ext(
  ranges : Array[CharRange],
  lo : Ref[UInt64],
  hi : Ref[UInt64],
  non_ascii : Ref[Bool],
  na_m1 : Ref[UInt64],
  na_m2 : Ref[UInt64],
) -> Unit {
  for r in ranges {
    if r.end >= 128 {
      non_ascii.val = true
      let ns = if r.start >= 128 { r.start } else { 128 }
      add_na_range_to_bloom(ns, r.end, na_m1, na_m2)
    }
    let s = r.start
    let e = if r.end < 127 { r.end } else { 127 }
    if s <= e {
      for cp = s; cp <= e; cp = cp + 1 {
        if cp < 64 {
          lo.val = lo.val | (1UL << cp)
        } else {
          hi.val = hi.val | (1UL << (cp - 64))
        }
      }
    }
  }
}

///|
/// Return `true` iff `ranges` matches only the single code point `cp`.
fn ranges_is_single_cp(ranges : Array[CharRange], cp : Int32) -> Bool {
  ranges.length() == 1 && ranges[0].start == cp && ranges[0].end == cp
}

///|
/// Return `true` iff `ranges` matches only printable unescaped JSON string
/// characters (`>= 0x20`, excluding `"` `0x22` and `\` `0x5C`).
fn ranges_is_printable_unescaped(ranges : Array[CharRange]) -> Bool {
  if ranges.length() == 0 {
    return false
  }
  for r in ranges {
    if r.start < 0x20 ||
      (r.start <= 0x22 && r.end >= 0x22) ||
      (r.start <= 0x5C && r.end >= 0x5C) {
      return false
    }
  }
  true
}

///|
/// Return a 16-bit bitmask of hex nibbles (`0..15`) matched by `ranges`,
/// or `-1` if `ranges` is empty or contains any non-hex character.
fn ranges_hex_nibble_mask(ranges : Array[CharRange]) -> Int32 {
  if ranges.length() == 0 {
    return -1
  }
  let mut mask : Int32 = 0
  for r in ranges {
    if r.start > r.end {
      return -1
    }
    for cp = r.start; cp <= r.end; cp = cp + 1 {
      if cp >= 48 && cp <= 57 {
        mask = mask | (1 << (cp - 48))
      } else if cp >= 65 && cp <= 70 {
        mask = mask | (1 << (cp - 55))
      } else if cp >= 97 && cp <= 102 {
        mask = mask | (1 << (cp - 87))
      } else {
        return -1
      }
    }
  }
  mask
}

///|
/// Return `true` iff every BMP code point expressible by hex nibble masks
/// `(m0, m1, m2, m3)` is printable non-quote non-backslash (`>= 0x20`, `!= 0x22`, `!= 0x5C`).
fn hex_nibbles_are_printable_bmp(
  m0 : Int32,
  m1 : Int32,
  m2 : Int32,
  m3 : Int32,
) -> Bool {
  if m0 <= 0 || m1 <= 0 || m2 <= 0 || m3 <= 0 {
    return false
  }
  if (m0 & 1) != 0 && (m1 & 1) != 0 {
    if (m2 & 3) != 0 {
      return false
    }
    if (m2 & (1 << 2)) != 0 && (m3 & (1 << 2)) != 0 {
      return false
    }
    if (m2 & (1 << 5)) != 0 && (m3 & (1 << 12)) != 0 {
      return false
    }
  }
  true
}

///|
/// Return `true` iff `(m0, m1, m2, m3)` matches only UTF-16 high surrogates (`0xD800..0xDBFF`).
fn hex_nibbles_are_high_surrogate(
  m0 : Int32,
  m1 : Int32,
  m2 : Int32,
  m3 : Int32,
) -> Bool {
  m0 == 1 << 13 && m1 > 0 && (m1 & 0x0F00) == m1 && m2 > 0 && m3 > 0
}

///|
/// Return `true` iff `(m0, m1, m2, m3)` matches only UTF-16 low surrogates (`0xDC00..0xDFFF`).
fn hex_nibbles_are_low_surrogate(
  m0 : Int32,
  m1 : Int32,
  m2 : Int32,
  m3 : Int32,
) -> Bool {
  m0 == 1 << 13 && m1 > 0 && (m1 & 0xF000) == m1 && m2 > 0 && m3 > 0
}

///|
/// Verify that an escaped hex-digit suffix starting after `\\u` (with `pref_count`
/// preceding nibble masks `p0..p3`) matches ONLY printable non-quote non-backslash
/// BMP `\uXXXX` or valid non-BMP UTF-16 surrogate-pair `\uD8xx\uDCxx` sequences.
fn is_printable_u_hex_suffix(
  rules : Array[IrRule],
  elems : Array[IrElement],
  start_idx : Int32,
  pref_count : Int32,
  p0 : Int32,
  p1 : Int32,
  p2 : Int32,
  depth : Int32,
) -> Bool {
  if depth > 8 {
    return false
  }
  let mut idx = start_idx
  let mut cnt = pref_count
  let mut m0 = p0
  let mut m1 = p1
  let mut m2 = p2
  let mut m3 : Int32 = 0
  while idx < elems.length() && cnt < 4 {
    match elems[idx] {
      CharRanges(rs) => {
        let m = ranges_hex_nibble_mask(rs)
        if m <= 0 {
          return false
        }
        if cnt == 0 {
          m0 = m
        } else if cnt == 1 {
          m1 = m
        } else if cnt == 2 {
          m2 = m
        } else {
          m3 = m
        }
        cnt += 1
        idx += 1
      }
      RuleRef(sub) =>
        // Only handle factored hex trie at the tail of the 4-nibble BMP group
        // or at a high-surrogate prefix followed by `\\u` + low surrogate.
        if idx + 1 == elems.length() {
          let sub_alts = rules[sub].alts
          if sub_alts.length() == 0 {
            return false
          }
          for sa in sub_alts {
            if !is_printable_u_hex_suffix(
                rules,
                sa,
                0,
                cnt,
                m0,
                m1,
                m2,
                depth + 1,
              ) {
              return false
            }
          }
          return true
        } else {
          return false
        }
    }
  }
  if cnt != 4 {
    return false
  }
  if idx == elems.length() {
    hex_nibbles_are_printable_bmp(m0, m1, m2, m3)
  } else {
    // Remaining elements must be `\\u` + 4 low-surrogate hex nibbles (or trie).
    if !hex_nibbles_are_high_surrogate(m0, m1, m2, m3) {
      return false
    }
    if idx + 2 > elems.length() {
      return false
    }
    match (elems[idx], elems[idx + 1]) {
      (CharRanges(r_bs), CharRanges(r_u)) if ranges_is_single_cp(r_bs, 0x5C) &&
        ranges_is_single_cp(r_u, 0x75) =>
        is_low_surrogate_hex_suffix(
          rules,
          elems,
          idx + 2,
          0,
          0,
          0,
          0,
          depth + 1,
        )
      _ => false
    }
  }
}

///|
fn is_low_surrogate_hex_suffix(
  rules : Array[IrRule],
  elems : Array[IrElement],
  start_idx : Int32,
  pref_count : Int32,
  p0 : Int32,
  p1 : Int32,
  p2 : Int32,
  depth : Int32,
) -> Bool {
  if depth > 8 {
    return false
  }
  let mut idx = start_idx
  let mut cnt = pref_count
  let mut m0 = p0
  let mut m1 = p1
  let mut m2 = p2
  let mut m3 : Int32 = 0
  while idx < elems.length() && cnt < 4 {
    match elems[idx] {
      CharRanges(rs) => {
        let m = ranges_hex_nibble_mask(rs)
        if m <= 0 {
          return false
        }
        if cnt == 0 {
          m0 = m
        } else if cnt == 1 {
          m1 = m
        } else if cnt == 2 {
          m2 = m
        } else {
          m3 = m
        }
        cnt += 1
        idx += 1
      }
      RuleRef(sub) =>
        if idx + 1 == elems.length() {
          let sub_alts = rules[sub].alts
          if sub_alts.length() == 0 {
            return false
          }
          for sa in sub_alts {
            if !is_low_surrogate_hex_suffix(
                rules,
                sa,
                0,
                cnt,
                m0,
                m1,
                m2,
                depth + 1,
              ) {
              return false
            }
          }
          return true
        } else {
          return false
        }
    }
  }
  cnt == 4 &&
  idx == elems.length() &&
  hex_nibbles_are_low_surrogate(m0, m1, m2, m3)
}

///|
/// Verify that an escape suffix following a leading `\\` matches ONLY printable
/// non-quote non-backslash JSON escapes (`\\uXXXX`, `\\uD8xx\\uDCxx`, or `\\/`
/// when `/` is also in the unescaped literal set).
fn is_printable_escape_suffix(
  rules : Array[IrRule],
  elems : Array[IrElement],
  start_idx : Int32,
  lit_has_slash : Bool,
  depth : Int32,
) -> Bool {
  if depth > 8 || start_idx >= elems.length() {
    return false
  }
  let rem = elems.length() - start_idx
  if rem == 1 {
    match elems[start_idx] {
      CharRanges(rs) => lit_has_slash && ranges_is_single_cp(rs, 0x2F)
      RuleRef(sub) => {
        let sub_alts = rules[sub].alts
        if sub_alts.length() == 0 {
          return false
        }
        for sa in sub_alts {
          if !is_printable_escape_suffix(rules, sa, 0, lit_has_slash, depth + 1) {
            return false
          }
        }
        true
      }
    }
  } else {
    match elems[start_idx] {
      CharRanges(r_u) if ranges_is_single_cp(r_u, 0x75) =>
        is_printable_u_hex_suffix(
          rules,
          elems,
          start_idx + 1,
          0,
          0,
          0,
          0,
          depth + 1,
        )
      _ => false
    }
  }
}

///|
/// Return `true` iff `rules[rule_id]` is strictly a JSON-string character-set
/// encoding of printable non-quote non-backslash character(s) — e.g. single BMP
/// chars (`a`, `α`), printable classes (`[ab]`, `[cd]`, `[a-z]`), or non-BMP
/// surrogate-pair chars (`😀`, `😁`). Any rule that can match real JSON escapes
/// (`\\`, `\"`, `\n`, `\t`, `\r`, `\b`, `\f`, `\u0000..\u001F`) returns `false`.
fn is_pure_printable_json_escape_rule(
  rules : Array[IrRule],
  rule_id : Int32,
) -> Bool {
  let rule = rules[rule_id]
  if rule.alts.length() < 2 {
    return false
  }
  let mut has_lit = false
  let mut has_esc = false
  let mut lit_has_slash = false
  for alt in rule.alts {
    if alt.length() == 1 {
      match alt[0] {
        CharRanges(rs) if ranges_is_printable_unescaped(rs) => {
          has_lit = true
          for cr in rs {
            if cr.start <= 0x2F && cr.end >= 0x2F {
              lit_has_slash = true
            }
          }
        }
        _ => return false
      }
    } else if alt.length() >= 2 {
      match alt[0] {
        CharRanges(r0) if ranges_is_single_cp(r0, 0x5C) => has_esc = true
        _ => return false
      }
    } else {
      return false
    }
  }
  if !has_lit || !has_esc {
    return false
  }
  for alt in rule.alts {
    if alt.length() >= 2 {
      if !is_printable_escape_suffix(rules, alt, 1, lit_has_slash, 0) {
        return false
      }
    }
  }
  true
}

///|
/// Conservative static and bounded-witness feasibility check verifying that
/// compiled rules, nullable/multi-branch suffix expansions, variable-length
/// repetition chains, and shared-prefix multi-alternative continuations remain
/// within `max_active_stacks` with 64-stack headroom (`safe_cap = 4032`).
///
/// Uses iterative `O(V + E)` Kosaraju SCC decomposition, 129-bit first-terminal
/// disjoint union grouping, exact `entry_alts`, overlapping cyclic-nullable
/// persistence, trailing-nullable fanout (`tail_entry`/`tail_peak`), non-tail
/// recursive multiplicity detection, and variable-length sequence multiplicity
/// (`var_len_span` / `multi_states`) to trigger conservative fail-closed witness
/// probing (`can_exceed_cap`) without inflating disjoint unions (`object |
/// string | number | integer | boolean`) or small benign bounded repetitions.
/// Any runtime stack overflow on exported grammars in `SchemaDecoder` is
/// additionally protected by transactional `PureGbnf -> StatefulLayer2` recovery.
fn CompiledGrammar::has_unexpandable_rule(self : CompiledGrammar) -> Bool {
  let num_rules = self.rules.length()
  let safe_cap = max_active_stacks - 64
  // 1. Fixed-point nullability (`nullable`, `ends_nullable`), first-terminal
  //    bitmasks (`first_lo`, `first_hi`, `first_non_ascii`), max reachable
  //    alternative count (`max_reach_alts`), iterative O(V + E) Kosaraju SCC
  //    decomposition, and bottom-up SCC DAG analysis computing `entry_alts`,
  //    `branch_sum_alts`, `min_len`, `var_len_span`, `multi_states`, and
  //    trailing-nullable fanout (`tail_entry`, `tail_peak`, `tail_lo/hi/na`,
  //    `tail_cyclic`).
  let nullable : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let ends_nullable : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let first_lo : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let first_hi : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let first_non_ascii : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let first_na_m1 : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let first_na_m2 : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let has_real_bs_escape : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let all_lo : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let all_hi : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let all_non_ascii : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let all_na_m1 : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let all_na_m2 : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let all_real_bs_escape : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let pure_printable_esc : FixedArray[Bool] = FixedArray::make(num_rules, false)
  for r = 0; r < num_rules; r = r + 1 {
    pure_printable_esc[r] = is_pure_printable_json_escape_rule(self.rules, r)
  }
  let max_reach_alts : FixedArray[Int32] = FixedArray::make(num_rules, 1)
  let entry_alts : FixedArray[Int32] = FixedArray::make(num_rules, 1)
  let branch_sum_alts : FixedArray[Int32] = FixedArray::make(num_rules, 1)
  let min_len : FixedArray[Int32] = FixedArray::make(num_rules, 0)
  let var_len_span : FixedArray[Int32] = FixedArray::make(num_rules, 0)
  let multi_states : FixedArray[Int32] = FixedArray::make(num_rules, 1)
  let has_var_chain : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let alt_has_peak_exceed : FixedArray[Bool] = FixedArray::make(
    num_rules, false,
  )
  let tail_entry : FixedArray[Int32] = FixedArray::make(num_rules, 0)
  let tail_peak : FixedArray[Int32] = FixedArray::make(num_rules, 0)
  let tail_lo : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let tail_hi : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let tail_na : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let tail_cyclic : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let var_tail_lo : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let var_tail_hi : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let var_tail_na : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let var_tail_na_m1 : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let var_tail_na_m2 : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let var_tail_real_bs : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let var_body_lo : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let var_body_hi : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let var_body_na : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let var_body_na_m1 : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let var_body_na_m2 : FixedArray[UInt64] = FixedArray::make(num_rules, 0UL)
  let var_body_real_bs : FixedArray[Bool] = FixedArray::make(num_rules, false)
  let is_finite_acyclic : FixedArray[Bool] = FixedArray::make(num_rules, false)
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
  // Fixed-point nullability, trailing-nullable, first-terminal masks (including
  // exact single non-ASCII code point & real-backslash-escape flags), and `max_reach_alts`.
  let mut changed = true
  let mut iters = 0
  let bs_bit : UInt64 = 1UL << 28
  let tmp_lo : Ref[UInt64] = { val: 0UL, }
  let tmp_hi : Ref[UInt64] = { val: 0UL, }
  let tmp_na : Ref[Bool] = { val: false, }
  let tmp_na_m1 : Ref[UInt64] = { val: 0UL, }
  let tmp_na_m2 : Ref[UInt64] = { val: 0UL, }
  let tmp_all_lo : Ref[UInt64] = { val: 0UL, }
  let tmp_all_hi : Ref[UInt64] = { val: 0UL, }
  let tmp_all_na : Ref[Bool] = { val: false, }
  let tmp_all_na_m1 : Ref[UInt64] = { val: 0UL, }
  let tmp_all_na_m2 : Ref[UInt64] = { val: 0UL, }
  while changed && iters < 64 {
    changed = false
    iters += 1
    for r = 0; r < num_rules; r = r + 1 {
      let prev_lo = first_lo[r]
      let prev_hi = first_hi[r]
      let prev_na = first_non_ascii[r]
      let prev_na_m1 = first_na_m1[r]
      let prev_na_m2 = first_na_m2[r]
      let prev_rbs = has_real_bs_escape[r]
      let prev_all_lo = all_lo[r]
      let prev_all_hi = all_hi[r]
      let prev_all_na = all_non_ascii[r]
      let prev_all_na_m1 = all_na_m1[r]
      let prev_all_na_m2 = all_na_m2[r]
      let prev_all_rbs = all_real_bs_escape[r]
      tmp_lo.val = prev_lo
      tmp_hi.val = prev_hi
      tmp_na.val = prev_na
      tmp_na_m1.val = prev_na_m1
      tmp_na_m2.val = prev_na_m2
      let mut rbs = prev_rbs
      tmp_all_lo.val = prev_all_lo
      tmp_all_hi.val = prev_all_hi
      tmp_all_na.val = prev_all_na
      tmp_all_na_m1.val = prev_all_na_m1
      tmp_all_na_m2.val = prev_all_na_m2
      let mut all_rbs = prev_all_rbs
      let is_pure_esc = pure_printable_esc[r]
      for alt in self.rules[r].alts {
        let mut alt_null = true
        for elem in alt {
          match elem {
            CharRanges(ranges) => {
              if !is_pure_esc {
                add_ranges_to_first_mask_ext(
                  ranges, tmp_all_lo, tmp_all_hi, tmp_all_na, tmp_all_na_m1, tmp_all_na_m2,
                )
                for cr in ranges {
                  if cr.start <= 0x5C && cr.end >= 0x5C {
                    all_rbs = true
                    break
                  }
                }
              }
              if alt_null {
                let before_hi = tmp_hi.val
                add_ranges_to_first_mask_ext(
                  ranges, tmp_lo, tmp_hi, tmp_na, tmp_na_m1, tmp_na_m2,
                )
                if !is_pure_esc &&
                  ((tmp_hi.val & bs_bit) != 0UL || (before_hi & bs_bit) != 0UL) {
                  for cr in ranges {
                    if cr.start <= 0x5C && cr.end >= 0x5C {
                      rbs = true
                      break
                    }
                  }
                }
              }
              alt_null = false
            }
            RuleRef(t) => {
              if !is_pure_esc {
                tmp_all_lo.val = tmp_all_lo.val | all_lo[t]
                tmp_all_hi.val = tmp_all_hi.val | all_hi[t]
                if all_non_ascii[t] {
                  tmp_all_na.val = true
                  tmp_all_na_m1.val = tmp_all_na_m1.val | all_na_m1[t]
                  tmp_all_na_m2.val = tmp_all_na_m2.val | all_na_m2[t]
                }
                if all_real_bs_escape[t] {
                  all_rbs = true
                }
              }
              if alt_null {
                tmp_lo.val = tmp_lo.val | first_lo[t]
                tmp_hi.val = tmp_hi.val | first_hi[t]
                if first_non_ascii[t] {
                  tmp_na.val = true
                  tmp_na_m1.val = tmp_na_m1.val | first_na_m1[t]
                  tmp_na_m2.val = tmp_na_m2.val | first_na_m2[t]
                }
                if has_real_bs_escape[t] {
                  rbs = true
                }
              }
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
      // For pure printable JSON escape rules (`"c" | "\\uXXXX"`), the logical
      // character set excludes the synthetic `\uXXXX` hex digits (`u`, `0-9`,
      // `a-f`) so multi-char `all_*` masks never falsely overlap hex delimiters.
      if is_pure_esc {
        tmp_all_lo.val = tmp_lo.val
        tmp_all_hi.val = tmp_hi.val
        tmp_all_na.val = tmp_na.val
        tmp_all_na_m1.val = tmp_na_m1.val
        tmp_all_na_m2.val = tmp_na_m2.val
        all_rbs = false
      }
      if tmp_lo.val != prev_lo ||
        tmp_hi.val != prev_hi ||
        tmp_na.val != prev_na ||
        tmp_na_m1.val != prev_na_m1 ||
        tmp_na_m2.val != prev_na_m2 ||
        rbs != prev_rbs ||
        tmp_all_lo.val != prev_all_lo ||
        tmp_all_hi.val != prev_all_hi ||
        tmp_all_na.val != prev_all_na ||
        tmp_all_na_m1.val != prev_all_na_m1 ||
        tmp_all_na_m2.val != prev_all_na_m2 ||
        all_rbs != prev_all_rbs {
        first_lo[r] = tmp_lo.val
        first_hi[r] = tmp_hi.val
        first_non_ascii[r] = tmp_na.val
        first_na_m1[r] = tmp_na_m1.val
        first_na_m2[r] = tmp_na_m2.val
        has_real_bs_escape[r] = rbs
        all_lo[r] = tmp_all_lo.val
        all_hi[r] = tmp_all_hi.val
        all_non_ascii[r] = tmp_all_na.val
        all_na_m1[r] = tmp_all_na_m1.val
        all_na_m2[r] = tmp_all_na_m2.val
        all_real_bs_escape[r] = all_rbs
        changed = true
      }
    }
  }
  // Bottom-up SCC DAG pass (`sid = num_sccs - 1` down to `0`) computing exact
  // `entry_alts`, first-terminal-disjoint `branch_sum_alts`, non-tail recursive
  // multiplicity, overlapping-nullable persistence, trailing-nullable fanout,
  // and variable-length sequence multiplicity (`var_len_span` & `multi_states`).
  let bucket_sum : FixedArray[Int32] = FixedArray::make(129, 0)
  let bucket_multi : FixedArray[Int32] = FixedArray::make(129, 0)
  let bucket_min_len : FixedArray[Int32] = FixedArray::make(129, -1)
  let bucket_max_len : FixedArray[Int32] = FixedArray::make(129, 0)
  let bucket_tail_entry : FixedArray[Int32] = FixedArray::make(129, 0)
  let bucket_tail_peak : FixedArray[Int32] = FixedArray::make(129, 0)
  let bucket_non_tail : FixedArray[Int32] = FixedArray::make(129, 0)
  let bucket_count : FixedArray[Int32] = FixedArray::make(129, 0)
  let bucket_all_lo : FixedArray[UInt64] = FixedArray::make(129, 0UL)
  let bucket_all_hi : FixedArray[UInt64] = FixedArray::make(129, 0UL)
  let bucket_all_na : FixedArray[Bool] = FixedArray::make(129, false)
  let bucket_all_na_m1 : FixedArray[UInt64] = FixedArray::make(129, 0UL)
  let bucket_all_na_m2 : FixedArray[UInt64] = FixedArray::make(129, 0UL)
  let bucket_all_rbs : FixedArray[Bool] = FixedArray::make(129, false)
  let clamp_cap = fn(v : Int32) -> Int32 {
    if v > fanout_cap {
      fanout_cap
    } else {
      v
    }
  }
  // When comparing two character masks for variable-length synchronization:
  // 1. Ignore the synthetic JSON escape backslash (`'\\'`, ASCII 92 = bit 28 of
  //    `hi`) ONLY when at least one side has `real_bs == false` (pure printable
  //    JSON `\uXXXX` escapes), while preserving `'\\'` whenever both sides match
  //    real JSON escapes (`\\`, `\"`, `\n`, `\t`, `\r`, `\b`, `\f`, `\u0000..\u001F`).
  // 2. Use sound 2-hash 64-bit Bloom masks `(na_m1, na_m2)` to distinguish
  //    disjoint non-ASCII sets (`[αβ]` vs `[γδ]`, `[😀😁]` vs `[😂😃]`) with zero
  //    false negatives.
  let masks_overlap_var_sync = fn(
    a_lo : UInt64,
    a_hi : UInt64,
    a_na : Bool,
    a_na_m1 : UInt64,
    a_na_m2 : UInt64,
    a_real_bs : Bool,
    b_lo : UInt64,
    b_hi : UInt64,
    b_na : Bool,
    b_na_m1 : UInt64,
    b_na_m2 : UInt64,
    b_real_bs : Bool,
  ) -> Bool {
    let strip_bs = !(a_real_bs && b_real_bs)
    let a_hi_nb = a_hi & bs_bit.lnot()
    let b_hi_nb = b_hi & bs_bit.lnot()
    let a_has_nb = a_lo != 0UL || a_hi_nb != 0UL || a_na
    let b_has_nb = b_lo != 0UL || b_hi_nb != 0UL || b_na
    let eff_a_hi = if strip_bs && a_has_nb && b_has_nb { a_hi_nb } else { a_hi }
    let eff_b_hi = if strip_bs && a_has_nb && b_has_nb { b_hi_nb } else { b_hi }
    let na_ov = a_na &&
      b_na &&
      (a_na_m1 & b_na_m1) != 0UL &&
      (a_na_m2 & b_na_m2) != 0UL
    (a_lo & b_lo) != 0UL || (eff_a_hi & eff_b_hi) != 0UL || na_ov
  }
  for sid = scc_members.length() - 1; sid >= 0; sid = sid - 1 {
    let members = scc_members[sid]
    let is_acyclic_single = members.length() == 1 && !in_cycle[members[0]]
    let use_buckets = is_acyclic_single &&
      self.rules[members[0]].alts.length() >= 2
    let mut scc_sum : Int32 = 0
    let mut scc_entry : Int32 = 0
    let mut scc_span : Int32 = 0
    let mut scc_multi : Int32 = 0
    let mut scc_has_var_chain = false
    let mut scc_alt_peak_exceed = false
    let mut scc_min_len : Int32 = fanout_cap
    let mut scc_has_empty = false
    let mut scc_max_eff_len : Int32 = 0
    let mut scc_tail_entry : Int32 = 0
    let mut scc_tail_peak : Int32 = 0
    let mut scc_tail_lo : UInt64 = 0UL
    let mut scc_tail_hi : UInt64 = 0UL
    let mut scc_tail_na = false
    let mut scc_tail_cyclic = false
    let mut scc_vt_lo : UInt64 = 0UL
    let mut scc_vt_hi : UInt64 = 0UL
    let mut scc_vt_na = false
    let mut scc_vt_na_m1 : UInt64 = 0UL
    let mut scc_vt_na_m2 : UInt64 = 0UL
    let mut scc_vt_real_bs = false
    let mut scc_vb_lo : UInt64 = 0UL
    let mut scc_vb_hi : UInt64 = 0UL
    let mut scc_vb_na = false
    let mut scc_vb_na_m1 : UInt64 = 0UL
    let mut scc_vb_na_m2 : UInt64 = 0UL
    let mut scc_vb_real_bs = false
    let mut bucket_first_na_m1 : UInt64 = 0UL
    let mut bucket_first_na_m2 : UInt64 = 0UL
    let mut has_recursive_mult = false
    let mut null_peak_sum : Int32 = 0
    let mut null_multi_sum : Int32 = 0
    let mut max_bucket_sum : Int32 = 0
    let mut max_bucket_multi : Int32 = 0
    let mut max_bucket_tail_entry : Int32 = 0
    let mut max_bucket_tail_peak : Int32 = 0
    let mut scc_finite_acyclic = !in_cycle[members[0]]
    if scc_finite_acyclic {
      for r in members {
        for alt in self.rules[r].alts {
          for elem in alt {
            match elem {
              RuleRef(t) =>
                if !is_finite_acyclic[t] {
                  scc_finite_acyclic = false
                }
              CharRanges(_) => ()
            }
          }
        }
      }
    }
    let mut uniform_unit : Int32 = -1
    let mut is_uniform_rep = scc_finite_acyclic && is_acyclic_single
    if is_uniform_rep {
      for alt in self.rules[members[0]].alts {
        for elem in alt {
          match elem {
            RuleRef(t) if var_len_span[t] == 0 && !nullable[t] =>
              if uniform_unit < 0 {
                uniform_unit = t
              } else if uniform_unit != t {
                is_uniform_rep = false
              }
            _ => is_uniform_rep = false
          }
        }
      }
      if uniform_unit < 0 {
        is_uniform_rep = false
      }
    }
    if use_buckets {
      for b = 0; b < 129; b = b + 1 {
        bucket_sum[b] = 0
        bucket_multi[b] = 0
        bucket_min_len[b] = -1
        bucket_max_len[b] = 0
        bucket_tail_entry[b] = 0
        bucket_tail_peak[b] = 0
        bucket_count[b] = 0
        bucket_all_lo[b] = 0UL
        bucket_all_hi[b] = 0UL
        bucket_all_na[b] = false
        bucket_all_na_m1[b] = 0UL
        bucket_all_na_m2[b] = 0UL
        bucket_all_rbs[b] = false
      }
    }
    if in_cycle[members[0]] {
      for b = 0; b < 129; b = b + 1 {
        bucket_non_tail[b] = 0
      }
    }
    for r in members {
      for alt in self.rules[r].alts {
        let alen = alt.length()
        if alen == 0 {
          scc_has_empty = true
          scc_min_len = 0
          continue
        }
        // Compute immediate entry fanout & first-terminal mask along the leading nullable prefix.
        let mut alt_entry : Int32 = 0
        let mut alt_is_null = true
        tmp_lo.val = 0UL
        tmp_hi.val = 0UL
        tmp_na.val = false
        tmp_na_m1.val = 0UL
        tmp_na_m2.val = 0UL
        for ei = 0; ei < alen; ei = ei + 1 {
          match alt[ei] {
            CharRanges(ranges) => {
              add_ranges_to_first_mask_ext(
                ranges, tmp_lo, tmp_hi, tmp_na, tmp_na_m1, tmp_na_m2,
              )
              alt_entry += 1
              alt_is_null = false
              break
            }
            RuleRef(t) => {
              tmp_lo.val = tmp_lo.val | first_lo[t]
              tmp_hi.val = tmp_hi.val | first_hi[t]
              if first_non_ascii[t] {
                tmp_na.val = true
                tmp_na_m1.val = tmp_na_m1.val | first_na_m1[t]
                tmp_na_m2.val = tmp_na_m2.val | first_na_m2[t]
              }
              let e_contrib : Int32 = if scc_id[t] == sid {
                1
              } else {
                entry_alts[t]
              }
              alt_entry = clamp_cap(alt_entry + e_contrib)
              if !nullable[t] {
                alt_is_null = false
                break
              }
            }
          }
        }
        if alt_entry == 0 {
          alt_entry = 1
        }
        scc_entry = clamp_cap(scc_entry + alt_entry)
        if alt_is_null {
          scc_has_empty = true
          scc_min_len = 0
        }
        // Compute peak concurrent stack count, trailing nullable fanout, and
        // variable-length sequence multiplicity across `alt`.
        let mut alt_peak : Int32 = 1
        let mut entry_run : Int32 = 0
        let mut peak_run : Int32 = 0
        let mut run_cyclic = false
        let run_lo : Ref[UInt64] = { val: 0UL, }
        let run_hi : Ref[UInt64] = { val: 0UL, }
        let run_na : Ref[Bool] = { val: false, }
        let elem_lo : Ref[UInt64] = { val: 0UL, }
        let elem_hi : Ref[UInt64] = { val: 0UL, }
        let elem_na : Ref[Bool] = { val: false, }
        let elem_na_m1 : Ref[UInt64] = { val: 0UL, }
        let elem_na_m2 : Ref[UInt64] = { val: 0UL, }
        let mut alt_min_len : Int32 = 0
        let mut alt_multi : Int32 = 0
        let mut alt_has_ref = false
        let mut alt_non_tail_refs : Int32 = 0
        let mut lit_first_lo : UInt64 = 0UL
        let mut lit_first_hi : UInt64 = 0UL
        let mut lit_first_na = false
        let mut lit_self_overlap = false
        let mut prefix_span : Int32 = 0
        let mut var_chain_peak : Int32 = 0
        let mut vt_lo : UInt64 = 0UL
        let mut vt_hi : UInt64 = 0UL
        let mut vt_na = false
        let mut vt_na_m1 : UInt64 = 0UL
        let mut vt_na_m2 : UInt64 = 0UL
        let mut vt_real_bs = false
        let mut vb_lo : UInt64 = 0UL
        let mut vb_hi : UInt64 = 0UL
        let mut vb_na = false
        let mut vb_na_m1 : UInt64 = 0UL
        let mut vb_na_m2 : UInt64 = 0UL
        let mut vb_real_bs = false
        let mut vt_in_body = false
        let mut alt_all_lo : UInt64 = if pure_printable_esc[r] {
          first_lo[r]
        } else {
          0UL
        }
        let mut alt_all_hi : UInt64 = if pure_printable_esc[r] {
          first_hi[r]
        } else {
          0UL
        }
        let mut alt_all_na = if pure_printable_esc[r] {
          first_non_ascii[r]
        } else {
          false
        }
        let mut alt_all_na_m1 : UInt64 = if pure_printable_esc[r] {
          first_na_m1[r]
        } else {
          0UL
        }
        let mut alt_all_na_m2 : UInt64 = if pure_printable_esc[r] {
          first_na_m2[r]
        } else {
          0UL
        }
        let mut alt_all_rbs = false
        for ei = 0; ei < alen; ei = ei + 1 {
          match alt[ei] {
            CharRanges(ranges) => {
              alt_min_len = clamp_cap(alt_min_len + 1)
              alt_multi = clamp_cap(alt_multi + 1)
              elem_lo.val = 0UL
              elem_hi.val = 0UL
              elem_na.val = false
              elem_na_m1.val = 0UL
              elem_na_m2.val = 0UL
              add_ranges_to_first_mask_ext(
                ranges, elem_lo, elem_hi, elem_na, elem_na_m1, elem_na_m2,
              )
              let elem_rbs = !pure_printable_esc[r] &&
                (elem_hi.val & bs_bit) != 0UL
              if !pure_printable_esc[r] {
                alt_all_lo = alt_all_lo | elem_lo.val
                alt_all_hi = alt_all_hi | elem_hi.val
                if elem_na.val {
                  alt_all_na = true
                  alt_all_na_m1 = alt_all_na_m1 | elem_na_m1.val
                  alt_all_na_m2 = alt_all_na_m2 | elem_na_m2.val
                }
                if elem_rbs {
                  alt_all_rbs = true
                }
              }
              if ei == 0 {
                lit_first_lo = elem_lo.val
                lit_first_hi = elem_hi.val
                lit_first_na = elem_na.val
              } else if (elem_lo.val & lit_first_lo) != 0UL ||
                (elem_hi.val & lit_first_hi) != 0UL ||
                (elem_na.val && lit_first_na) {
                lit_self_overlap = true
              }
              let entry_cur = entry_run + 1
              let mut cur = if entry_cur > peak_run {
                entry_cur
              } else {
                peak_run
              }
              let overlaps = peak_run > 0 &&
                (
                  (elem_lo.val & run_lo.val) != 0UL ||
                  (elem_hi.val & run_hi.val) != 0UL ||
                  (elem_na.val && run_na.val)
                )
              if overlaps {
                let ov = clamp_cap(peak_run + 1)
                if ov > cur {
                  cur = ov
                }
              }
              if cur > alt_peak {
                alt_peak = cur
              }
              if overlaps && run_cyclic {
                entry_run = clamp_cap(entry_run + 1)
                peak_run = clamp_cap(peak_run + 1)
              } else {
                entry_run = 0
                peak_run = 0
                run_cyclic = false
                run_lo.val = 0UL
                run_hi.val = 0UL
                run_na.val = false
              }
              if prefix_span > 0 {
                let chk_lo = if vt_in_body { vb_lo } else { vt_lo }
                let chk_hi = if vt_in_body { vb_hi } else { vt_hi }
                let chk_na = if vt_in_body { vb_na } else { vt_na }
                let chk_m1 = if vt_in_body { vb_na_m1 } else { vt_na_m1 }
                let chk_m2 = if vt_in_body { vb_na_m2 } else { vt_na_m2 }
                let chk_rbs = if vt_in_body { vb_real_bs } else { vt_real_bs }
                let vt_ov = masks_overlap_var_sync(
                  elem_lo.val,
                  elem_hi.val,
                  elem_na.val,
                  elem_na_m1.val,
                  elem_na_m2.val,
                  elem_rbs,
                  chk_lo,
                  chk_hi,
                  chk_na,
                  chk_m1,
                  chk_m2,
                  chk_rbs,
                )
                if vt_ov {
                  vt_in_body = true
                  var_chain_peak = clamp_cap(var_chain_peak + 1)
                  if var_chain_peak > alt_peak {
                    alt_peak = var_chain_peak
                  }
                } else {
                  // Disjoint mandatory literal delimiter synchronizes preceding variable-length spans.
                  prefix_span = 0
                  var_chain_peak = 0
                  vt_lo = 0UL
                  vt_hi = 0UL
                  vt_na = false
                  vt_na_m1 = 0UL
                  vt_na_m2 = 0UL
                  vt_real_bs = false
                  vb_lo = 0UL
                  vb_hi = 0UL
                  vb_na = false
                  vb_na_m1 = 0UL
                  vb_na_m2 = 0UL
                  vb_real_bs = false
                  vt_in_body = false
                }
              }
            }
            RuleRef(t) => {
              alt_has_ref = true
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
                  alt_non_tail_refs += 1
                }
              }
              let contrib : Int32 = if is_same_scc {
                1
              } else {
                branch_sum_alts[t]
              }
              let t_entry : Int32 = if is_same_scc { 1 } else { entry_alts[t] }
              let t_min : Int32 = if is_same_scc { 0 } else { min_len[t] }
              let t_span : Int32 = if is_same_scc { 0 } else { var_len_span[t] }
              let t_ms : Int32 = if is_same_scc { 1 } else { multi_states[t] }
              if !pure_printable_esc[r] {
                alt_all_lo = alt_all_lo | all_lo[t]
                alt_all_hi = alt_all_hi | all_hi[t]
                if all_non_ascii[t] {
                  alt_all_na = true
                  alt_all_na_m1 = alt_all_na_m1 | all_na_m1[t]
                  alt_all_na_m2 = alt_all_na_m2 | all_na_m2[t]
                }
                if all_real_bs_escape[t] {
                  alt_all_rbs = true
                }
              }
              alt_min_len = clamp_cap(alt_min_len + t_min)
              alt_multi = clamp_cap(alt_multi + t_ms)
              if nullable[t] {
                let null_overlaps_cyclic = run_cyclic &&
                  peak_run > 0 &&
                  !is_same_scc &&
                  (
                    (first_lo[t] & run_lo.val) != 0UL ||
                    (first_hi[t] & run_hi.val) != 0UL ||
                    (first_non_ascii[t] && run_na.val)
                  )
                entry_run = clamp_cap(entry_run + t_entry)
                peak_run = clamp_cap(
                  peak_run + (if null_overlaps_cyclic { t_ms } else { contrib }),
                )
                if is_same_scc || in_cycle[t] || tail_cyclic[t] {
                  run_cyclic = true
                }
                run_lo.val = run_lo.val | first_lo[t]
                run_hi.val = run_hi.val | first_hi[t]
                if first_non_ascii[t] {
                  run_na.val = true
                }
                if !is_same_scc {
                  run_lo.val = run_lo.val | tail_lo[t]
                  run_hi.val = run_hi.val | tail_hi[t]
                  if tail_na[t] {
                    run_na.val = true
                  }
                }
                if peak_run > alt_peak {
                  alt_peak = peak_run
                }
              } else {
                let entry_cur = clamp_cap(entry_run + t_entry)
                let mut cur = if entry_cur > contrib {
                  entry_cur
                } else {
                  contrib
                }
                if peak_run > cur {
                  cur = peak_run
                }
                let overlaps = peak_run > 0 &&
                  (
                    (first_lo[t] & run_lo.val) != 0UL ||
                    (first_hi[t] & run_hi.val) != 0UL ||
                    (first_non_ascii[t] && run_na.val)
                  )
                if overlaps {
                  let ov = clamp_cap(peak_run + contrib)
                  if ov > cur {
                    cur = ov
                  }
                }
                if cur > alt_peak {
                  alt_peak = cur
                }
                if overlaps && run_cyclic {
                  let add_te = if is_same_scc { 0 } else { tail_entry[t] }
                  let add_tp = if is_same_scc { 0 } else { tail_peak[t] }
                  let add_ms = if is_same_scc { 1 } else { t_ms }
                  let next_peak = clamp_cap(peak_run + add_ms + add_tp)
                  if next_peak > alt_peak {
                    alt_peak = next_peak
                  }
                  entry_run = clamp_cap(entry_run + t_entry + add_te)
                  peak_run = next_peak
                  if !is_same_scc {
                    run_lo.val = run_lo.val | tail_lo[t]
                    run_hi.val = run_hi.val | tail_hi[t]
                    if tail_na[t] {
                      run_na.val = true
                    }
                  }
                } else if !is_same_scc && tail_entry[t] > 0 {
                  entry_run = tail_entry[t]
                  peak_run = tail_peak[t]
                  run_lo.val = tail_lo[t]
                  run_hi.val = tail_hi[t]
                  run_na.val = tail_na[t]
                  run_cyclic = tail_cyclic[t]
                } else if is_same_scc && ends_nullable[t] {
                  entry_run = 1
                  peak_run = 1
                  run_lo.val = first_lo[t]
                  run_hi.val = first_hi[t]
                  run_na.val = first_non_ascii[t]
                  run_cyclic = true
                } else {
                  entry_run = 0
                  peak_run = 0
                  run_cyclic = false
                  run_lo.val = 0UL
                  run_hi.val = 0UL
                  run_na.val = false
                }
              }
              if is_same_scc {
                // A variable-length body (`prefix_span > 0`) feeding into a cyclic
                // self/mutual-SCC call whose entry overlaps its tail can iterate
                // unboundedly (e.g. `^(?:(?:a|b|c){1,690})+$`) and must trigger
                // exact witness probing.
                if prefix_span > 0 {
                  let chk_lo = if vt_in_body { vb_lo } else { vt_lo }
                  let chk_hi = if vt_in_body { vb_hi } else { vt_hi }
                  let chk_na = if vt_in_body { vb_na } else { vt_na }
                  let chk_m1 = if vt_in_body { vb_na_m1 } else { vt_na_m1 }
                  let chk_m2 = if vt_in_body { vb_na_m2 } else { vt_na_m2 }
                  let chk_rbs = if vt_in_body { vb_real_bs } else { vt_real_bs }
                  if masks_overlap_var_sync(
                      first_lo[t],
                      first_hi[t],
                      first_non_ascii[t],
                      first_na_m1[t],
                      first_na_m2[t],
                      has_real_bs_escape[t],
                      chk_lo,
                      chk_hi,
                      chk_na,
                      chk_m1,
                      chk_m2,
                      chk_rbs,
                    ) {
                    let eff_vc = if var_chain_peak > 1 + prefix_span {
                      var_chain_peak
                    } else {
                      1 + prefix_span
                    }
                    let cyc_bound64 = (1 + prefix_span).to_int64() *
                      eff_vc.to_int64()
                    let cyc_bound : Int32 = if cyc_bound64 >
                      fanout_cap.to_int64() {
                      fanout_cap
                    } else {
                      cyc_bound64.to_int()
                    }
                    if cyc_bound > safe_cap {
                      var_chain_peak = clamp_cap(var_chain_peak + cyc_bound)
                      if var_chain_peak > alt_peak {
                        alt_peak = var_chain_peak
                      }
                      scc_has_var_chain = true
                      scc_alt_peak_exceed = true
                    }
                  }
                }
              } else {
                let t_has_vt = var_tail_lo[t] != 0UL ||
                  var_tail_hi[t] != 0UL ||
                  var_tail_na[t]
                let t_vt_lo = if t_has_vt {
                  var_tail_lo[t]
                } else {
                  first_lo[t]
                }
                let t_vt_hi = if t_has_vt {
                  var_tail_hi[t]
                } else {
                  first_hi[t]
                }
                let t_vt_na = if t_has_vt {
                  var_tail_na[t]
                } else {
                  first_non_ascii[t]
                }
                let t_vt_na_m1 = if t_has_vt {
                  var_tail_na_m1[t]
                } else {
                  first_na_m1[t]
                }
                let t_vt_na_m2 = if t_has_vt {
                  var_tail_na_m2[t]
                } else {
                  first_na_m2[t]
                }
                let t_vt_real_bs = if t_has_vt {
                  var_tail_real_bs[t]
                } else {
                  has_real_bs_escape[t]
                }
                let t_has_vb = var_body_lo[t] != 0UL ||
                  var_body_hi[t] != 0UL ||
                  var_body_na[t]
                let t_vb_lo = if t_has_vb {
                  var_body_lo[t]
                } else if is_finite_acyclic[t] {
                  all_lo[t]
                } else {
                  first_lo[t]
                }
                let t_vb_hi = if t_has_vb {
                  var_body_hi[t]
                } else if is_finite_acyclic[t] {
                  all_hi[t]
                } else {
                  first_hi[t]
                }
                let t_vb_na = if t_has_vb {
                  var_body_na[t]
                } else if is_finite_acyclic[t] {
                  all_non_ascii[t]
                } else {
                  first_non_ascii[t]
                }
                let t_vb_na_m1 = if t_has_vb {
                  var_body_na_m1[t]
                } else if is_finite_acyclic[t] {
                  all_na_m1[t]
                } else {
                  first_na_m1[t]
                }
                let t_vb_na_m2 = if t_has_vb {
                  var_body_na_m2[t]
                } else if is_finite_acyclic[t] {
                  all_na_m2[t]
                } else {
                  first_na_m2[t]
                }
                let t_vb_real_bs = if t_has_vb {
                  var_body_real_bs[t]
                } else if is_finite_acyclic[t] {
                  all_real_bs_escape[t]
                } else {
                  has_real_bs_escape[t]
                }
                if prefix_span > 0 {
                  let chk_lo = if vt_in_body { vb_lo } else { vt_lo }
                  let chk_hi = if vt_in_body { vb_hi } else { vt_hi }
                  let chk_na = if vt_in_body { vb_na } else { vt_na }
                  let chk_m1 = if vt_in_body { vb_na_m1 } else { vt_na_m1 }
                  let chk_m2 = if vt_in_body { vb_na_m2 } else { vt_na_m2 }
                  let chk_rbs = if vt_in_body { vb_real_bs } else { vt_real_bs }
                  let vt_ov = masks_overlap_var_sync(
                    first_lo[t],
                    first_hi[t],
                    first_non_ascii[t],
                    first_na_m1[t],
                    first_na_m2[t],
                    has_real_bs_escape[t],
                    chk_lo,
                    chk_hi,
                    chk_na,
                    chk_m1,
                    chk_m2,
                    chk_rbs,
                  )
                  if vt_ov {
                    let mult64 = (1 + prefix_span).to_int64() *
                      contrib.to_int64()
                    let mult_bound : Int32 = if mult64 > fanout_cap.to_int64() {
                      fanout_cap
                    } else {
                      mult64.to_int()
                    }
                    let add_vc = if t_span > 0 {
                      mult_bound
                    } else if mult_bound < t_ms {
                      mult_bound
                    } else {
                      t_ms
                    }
                    var_chain_peak = clamp_cap(var_chain_peak + add_vc)
                    if var_chain_peak > alt_peak {
                      alt_peak = var_chain_peak
                    }
                    if var_chain_peak > safe_cap {
                      scc_has_var_chain = true
                    }
                    let same_rep_unit = t_span > 0 &&
                      t_vt_lo == vt_lo &&
                      t_vt_hi == vt_hi &&
                      t_vt_na == vt_na &&
                      t_vt_na_m1 == vt_na_m1 &&
                      t_vt_na_m2 == vt_na_m2 &&
                      t_vb_lo == vb_lo &&
                      t_vb_hi == vb_hi &&
                      t_vb_na == vb_na &&
                      t_vb_na_m1 == vb_na_m1 &&
                      t_vb_na_m2 == vb_na_m2
                    if !same_rep_unit {
                      vt_in_body = true
                    }
                    prefix_span = clamp_cap(prefix_span + t_span)
                    if t_span > 0 || nullable[t] {
                      vt_lo = vt_lo | t_vt_lo
                      vt_hi = vt_hi | t_vt_hi
                      if t_vt_na {
                        vt_na = true
                        vt_na_m1 = vt_na_m1 | t_vt_na_m1
                        vt_na_m2 = vt_na_m2 | t_vt_na_m2
                      }
                      if t_vt_real_bs {
                        vt_real_bs = true
                      }
                      vb_lo = vb_lo | t_vb_lo
                      vb_hi = vb_hi | t_vb_hi
                      if t_vb_na {
                        vb_na = true
                        vb_na_m1 = vb_na_m1 | t_vb_na_m1
                        vb_na_m2 = vb_na_m2 | t_vb_na_m2
                      }
                      if t_vb_real_bs {
                        vb_real_bs = true
                      }
                    }
                  } else if nullable[t] {
                    // A nullable element (e.g. `b?`, `(?:bc)?`, `b{0,3}`) can match
                    // empty string and therefore NEVER synchronizes/resets `prefix_span`.
                    prefix_span = clamp_cap(prefix_span + t_span)
                    if contrib > var_chain_peak {
                      var_chain_peak = contrib
                    }
                    vt_lo = vt_lo | t_vt_lo
                    vt_hi = vt_hi | t_vt_hi
                    if t_vt_na {
                      vt_na = true
                      vt_na_m1 = vt_na_m1 | t_vt_na_m1
                      vt_na_m2 = vt_na_m2 | t_vt_na_m2
                    }
                    if t_vt_real_bs {
                      vt_real_bs = true
                    }
                    vb_lo = vb_lo | t_vb_lo
                    vb_hi = vb_hi | t_vb_hi
                    if t_vb_na {
                      vb_na = true
                      vb_na_m1 = vb_na_m1 | t_vb_na_m1
                      vb_na_m2 = vb_na_m2 | t_vb_na_m2
                    }
                    if t_vb_real_bs {
                      vb_real_bs = true
                    }
                  } else if t_span > 0 {
                    prefix_span = t_span
                    var_chain_peak = contrib
                    vt_lo = t_vt_lo
                    vt_hi = t_vt_hi
                    vt_na = t_vt_na
                    vt_na_m1 = t_vt_na_m1
                    vt_na_m2 = t_vt_na_m2
                    vt_real_bs = t_vt_real_bs
                    vb_lo = t_vb_lo
                    vb_hi = t_vb_hi
                    vb_na = t_vb_na
                    vb_na_m1 = t_vb_na_m1
                    vb_na_m2 = t_vb_na_m2
                    vb_real_bs = t_vb_real_bs
                    vt_in_body = false
                  } else {
                    prefix_span = 0
                    var_chain_peak = 0
                    vt_lo = 0UL
                    vt_hi = 0UL
                    vt_na = false
                    vt_na_m1 = 0UL
                    vt_na_m2 = 0UL
                    vt_real_bs = false
                    vb_lo = 0UL
                    vb_hi = 0UL
                    vb_na = false
                    vb_na_m1 = 0UL
                    vb_na_m2 = 0UL
                    vb_real_bs = false
                    vt_in_body = false
                  }
                } else if t_span > 0 {
                  prefix_span = t_span
                  var_chain_peak = contrib
                  vt_lo = t_vt_lo
                  vt_hi = t_vt_hi
                  vt_na = t_vt_na
                  vt_na_m1 = t_vt_na_m1
                  vt_na_m2 = t_vt_na_m2
                  vt_real_bs = t_vt_real_bs
                  vb_lo = t_vb_lo
                  vb_hi = t_vb_hi
                  vb_na = t_vb_na
                  vb_na_m1 = t_vb_na_m1
                  vb_na_m2 = t_vb_na_m2
                  vb_real_bs = t_vb_real_bs
                  vt_in_body = false
                }
              }
            }
          }
        }
        let alt_span = prefix_span
        if alt_span > 0 {
          if vt_in_body {
            scc_vt_lo = scc_vt_lo | vb_lo
            scc_vt_hi = scc_vt_hi | vb_hi
            if vb_na {
              scc_vt_na = true
              scc_vt_na_m1 = scc_vt_na_m1 | vb_na_m1
              scc_vt_na_m2 = scc_vt_na_m2 | vb_na_m2
            }
            if vb_real_bs {
              scc_vt_real_bs = true
            }
          } else {
            scc_vt_lo = scc_vt_lo | vt_lo
            scc_vt_hi = scc_vt_hi | vt_hi
            if vt_na {
              scc_vt_na = true
              scc_vt_na_m1 = scc_vt_na_m1 | vt_na_m1
              scc_vt_na_m2 = scc_vt_na_m2 | vt_na_m2
            }
            if vt_real_bs {
              scc_vt_real_bs = true
            }
          }
          scc_vb_lo = scc_vb_lo | vb_lo
          scc_vb_hi = scc_vb_hi | vb_hi
          if vb_na {
            scc_vb_na = true
            scc_vb_na_m1 = scc_vb_na_m1 | vb_na_m1
            scc_vb_na_m2 = scc_vb_na_m2 | vb_na_m2
          }
          if vb_real_bs {
            scc_vb_real_bs = true
          }
        }
        if alt_non_tail_refs >= 2 {
          has_recursive_mult = true
        } else if alt_non_tail_refs == 1 && in_cycle[members[0]] {
          if alt_is_null {
            has_recursive_mult = true
          }
          let mut nt_lo = tmp_lo.val
          let mut b_idx = 0
          while nt_lo != 0UL {
            if (nt_lo & 1UL) != 0UL {
              bucket_non_tail[b_idx] += 1
              if bucket_non_tail[b_idx] >= 2 {
                has_recursive_mult = true
              }
            }
            nt_lo = nt_lo >> 1
            b_idx += 1
          }
          let mut nt_hi = tmp_hi.val
          b_idx = 64
          while nt_hi != 0UL {
            if (nt_hi & 1UL) != 0UL {
              bucket_non_tail[b_idx] += 1
              if bucket_non_tail[b_idx] >= 2 {
                has_recursive_mult = true
              }
            }
            nt_hi = nt_hi >> 1
            b_idx += 1
          }
          if tmp_na.val {
            bucket_non_tail[128] += 1
            if bucket_non_tail[128] >= 2 {
              has_recursive_mult = true
            }
          }
        }
        if entry_run >= 2 {
          let end_peak = clamp_cap(entry_run + 1)
          if end_peak > alt_peak {
            alt_peak = end_peak
          }
        }
        if alt_peak > safe_cap {
          scc_alt_peak_exceed = true
        }
        if !alt_has_ref && !lit_self_overlap {
          alt_multi = 1
        }
        if alt_multi < alt_peak {
          alt_multi = alt_peak
        }
        if alt_min_len < scc_min_len {
          scc_min_len = alt_min_len
        }
        let alt_eff_len = clamp_cap(alt_min_len + alt_span)
        if alt_eff_len > scc_max_eff_len {
          scc_max_eff_len = alt_eff_len
        }
        if alt_span > scc_span {
          scc_span = alt_span
        }
        if entry_run > 0 {
          scc_tail_lo = scc_tail_lo | run_lo.val
          scc_tail_hi = scc_tail_hi | run_hi.val
          if run_na.val {
            scc_tail_na = true
          }
          if run_cyclic {
            scc_tail_cyclic = true
          }
        }
        if use_buckets {
          if alt_is_null {
            null_peak_sum = clamp_cap(null_peak_sum + alt_peak)
            null_multi_sum = clamp_cap(null_multi_sum + alt_multi)
          }
          let update_bucket = fn(b : Int32) {
            bucket_count[b] += 1
            let nv = clamp_cap(bucket_sum[b] + alt_peak)
            bucket_sum[b] = nv
            if nv > max_bucket_sum {
              max_bucket_sum = nv
            }
            let mv = clamp_cap(bucket_multi[b] + alt_multi)
            bucket_multi[b] = mv
            if mv > max_bucket_multi {
              max_bucket_multi = mv
            }
            if bucket_min_len[b] < 0 || alt_min_len < bucket_min_len[b] {
              bucket_min_len[b] = alt_min_len
            }
            if alt_eff_len > bucket_max_len[b] {
              bucket_max_len[b] = alt_eff_len
            }
            bucket_all_lo[b] = bucket_all_lo[b] | alt_all_lo
            bucket_all_hi[b] = bucket_all_hi[b] | alt_all_hi
            if alt_all_na {
              bucket_all_na[b] = true
              bucket_all_na_m1[b] = bucket_all_na_m1[b] | alt_all_na_m1
              bucket_all_na_m2[b] = bucket_all_na_m2[b] | alt_all_na_m2
            }
            if alt_all_rbs {
              bucket_all_rbs[b] = true
            }
            if entry_run > 0 {
              let te = clamp_cap(bucket_tail_entry[b] + entry_run)
              bucket_tail_entry[b] = te
              if te > max_bucket_tail_entry {
                max_bucket_tail_entry = te
              }
              let tp = clamp_cap(bucket_tail_peak[b] + peak_run)
              bucket_tail_peak[b] = tp
              if tp > max_bucket_tail_peak {
                max_bucket_tail_peak = tp
              }
            }
          }
          let mut m_lo = tmp_lo.val
          let mut bit_idx = 0
          while m_lo != 0UL {
            if (m_lo & 1UL) != 0UL {
              update_bucket(bit_idx)
            }
            m_lo = m_lo >> 1
            bit_idx += 1
          }
          let mut m_hi = tmp_hi.val
          bit_idx = 64
          while m_hi != 0UL {
            if (m_hi & 1UL) != 0UL {
              update_bucket(bit_idx)
            }
            m_hi = m_hi >> 1
            bit_idx += 1
          }
          if tmp_na.val {
            bucket_first_na_m1 = bucket_first_na_m1 | tmp_na_m1.val
            bucket_first_na_m2 = bucket_first_na_m2 | tmp_na_m2.val
            update_bucket(128)
          }
        } else {
          scc_sum = clamp_cap(scc_sum + alt_peak)
          scc_multi = clamp_cap(scc_multi + alt_multi)
          scc_tail_entry = clamp_cap(scc_tail_entry + entry_run)
          scc_tail_peak = clamp_cap(scc_tail_peak + peak_run)
        }
      }
    }
    if scc_entry == 0 {
      scc_entry = 1
    }
    if scc_min_len == fanout_cap {
      scc_min_len = 0
    }
    if use_buckets {
      let grouped = clamp_cap(max_bucket_sum + null_peak_sum)
      scc_sum = if scc_entry > grouped { scc_entry } else { grouped }
      let grouped_m = clamp_cap(max_bucket_multi + null_multi_sum)
      scc_multi = if scc_sum > grouped_m { scc_sum } else { grouped_m }
      scc_tail_entry = max_bucket_tail_entry
      scc_tail_peak = max_bucket_tail_peak
      for b = 0; b < 129; b = b + 1 {
        if bucket_count[b] >= 2 &&
          bucket_min_len[b] >= 0 &&
          bucket_max_len[b] > bucket_min_len[b] {
          let bspan = bucket_max_len[b] - bucket_min_len[b]
          if bspan > scc_span {
            scc_span = bspan
          }
          // Uniform repetition of one fixed-length unit (`u | u u | ...`) stays
          // phase-synchronized at unit boundaries (`scc_vt` = entry char `b`,
          // `scc_vb` = full unit chars). Any non-uniform variable-length bucket
          // (`a|ab`, `ab|abc`, `α|αβ`) is non-prefix-free and merges full bucket
          // characters into BOTH `scc_vt_*` and `scc_vb_*`.
          if is_uniform_rep {
            if b < 64 {
              scc_vt_lo = scc_vt_lo | (1UL << b)
            } else if b < 128 {
              scc_vt_hi = scc_vt_hi | (1UL << (b - 64))
            } else {
              scc_vt_na = true
              scc_vt_na_m1 = scc_vt_na_m1 | bucket_first_na_m1
              scc_vt_na_m2 = scc_vt_na_m2 | bucket_first_na_m2
            }
            scc_vb_lo = scc_vb_lo | bucket_all_lo[b]
            scc_vb_hi = scc_vb_hi | bucket_all_hi[b]
            if bucket_all_na[b] {
              scc_vb_na = true
              scc_vb_na_m1 = scc_vb_na_m1 | bucket_all_na_m1[b]
              scc_vb_na_m2 = scc_vb_na_m2 | bucket_all_na_m2[b]
            }
            if bucket_all_rbs[b] {
              scc_vb_real_bs = true
              scc_vt_real_bs = true
            }
          } else if scc_finite_acyclic {
            scc_vt_lo = scc_vt_lo | bucket_all_lo[b]
            scc_vt_hi = scc_vt_hi | bucket_all_hi[b]
            if bucket_all_na[b] {
              scc_vt_na = true
              scc_vt_na_m1 = scc_vt_na_m1 | bucket_all_na_m1[b]
              scc_vt_na_m2 = scc_vt_na_m2 | bucket_all_na_m2[b]
            }
            scc_vb_lo = scc_vb_lo | bucket_all_lo[b]
            scc_vb_hi = scc_vb_hi | bucket_all_hi[b]
            if bucket_all_na[b] {
              scc_vb_na = true
              scc_vb_na_m1 = scc_vb_na_m1 | bucket_all_na_m1[b]
              scc_vb_na_m2 = scc_vb_na_m2 | bucket_all_na_m2[b]
            }
            if bucket_all_rbs[b] {
              scc_vb_real_bs = true
              scc_vt_real_bs = true
            }
          } else if b < 64 {
            scc_vt_lo = scc_vt_lo | (1UL << b)
            scc_vb_lo = scc_vb_lo | (1UL << b)
          } else if b < 128 {
            scc_vt_hi = scc_vt_hi | (1UL << (b - 64))
            scc_vb_hi = scc_vb_hi | (1UL << (b - 64))
          } else {
            scc_vt_na = true
            scc_vt_na_m1 = scc_vt_na_m1 | bucket_first_na_m1
            scc_vt_na_m2 = scc_vt_na_m2 | bucket_first_na_m2
            scc_vb_na = true
            scc_vb_na_m1 = scc_vb_na_m1 | bucket_first_na_m1
            scc_vb_na_m2 = scc_vb_na_m2 | bucket_first_na_m2
          }
        }
      }
    } else {
      if scc_sum == 0 {
        scc_sum = 1
      }
      if scc_multi < scc_sum {
        scc_multi = scc_sum
      }
    }
    if in_cycle[members[0]] {
      scc_span = 0
      scc_multi = scc_sum
      if nullable[members[0]] {
        scc_tail_cyclic = true
      }
    } else if scc_has_empty && scc_max_eff_len > 0 {
      if scc_max_eff_len > scc_span {
        scc_span = scc_max_eff_len
      }
      for r in members {
        scc_vt_lo = scc_vt_lo | first_lo[r]
        scc_vt_hi = scc_vt_hi | first_hi[r]
        if first_non_ascii[r] {
          scc_vt_na = true
          scc_vt_na_m1 = scc_vt_na_m1 | first_na_m1[r]
          scc_vt_na_m2 = scc_vt_na_m2 | first_na_m2[r]
        }
        if has_real_bs_escape[r] {
          scc_vt_real_bs = true
        }
        if scc_finite_acyclic {
          scc_vb_lo = scc_vb_lo | all_lo[r]
          scc_vb_hi = scc_vb_hi | all_hi[r]
          if all_non_ascii[r] {
            scc_vb_na = true
            scc_vb_na_m1 = scc_vb_na_m1 | all_na_m1[r]
            scc_vb_na_m2 = scc_vb_na_m2 | all_na_m2[r]
          }
          if all_real_bs_escape[r] {
            scc_vb_real_bs = true
          }
        } else {
          scc_vb_lo = scc_vb_lo | first_lo[r]
          scc_vb_hi = scc_vb_hi | first_hi[r]
          if first_non_ascii[r] {
            scc_vb_na = true
            scc_vb_na_m1 = scc_vb_na_m1 | first_na_m1[r]
            scc_vb_na_m2 = scc_vb_na_m2 | first_na_m2[r]
          }
          if has_real_bs_escape[r] {
            scc_vb_real_bs = true
          }
        }
      }
    }
    if scc_span > 0 && scc_vt_lo == 0UL && scc_vt_hi == 0UL && !scc_vt_na {
      for r in members {
        scc_vt_lo = scc_vt_lo | first_lo[r]
        scc_vt_hi = scc_vt_hi | first_hi[r]
        if first_non_ascii[r] {
          scc_vt_na = true
          scc_vt_na_m1 = scc_vt_na_m1 | first_na_m1[r]
          scc_vt_na_m2 = scc_vt_na_m2 | first_na_m2[r]
        }
        if has_real_bs_escape[r] {
          scc_vt_real_bs = true
        }
        if scc_finite_acyclic {
          scc_vb_lo = scc_vb_lo | all_lo[r]
          scc_vb_hi = scc_vb_hi | all_hi[r]
          if all_non_ascii[r] {
            scc_vb_na = true
            scc_vb_na_m1 = scc_vb_na_m1 | all_na_m1[r]
            scc_vb_na_m2 = scc_vb_na_m2 | all_na_m2[r]
          }
          if all_real_bs_escape[r] {
            scc_vb_real_bs = true
          }
        } else {
          scc_vb_lo = scc_vb_lo | first_lo[r]
          scc_vb_hi = scc_vb_hi | first_hi[r]
          if first_non_ascii[r] {
            scc_vb_na = true
            scc_vb_na_m1 = scc_vb_na_m1 | first_na_m1[r]
            scc_vb_na_m2 = scc_vb_na_m2 | first_na_m2[r]
          }
          if has_real_bs_escape[r] {
            scc_vb_real_bs = true
          }
        }
      }
    }
    if has_recursive_mult {
      scc_sum = fanout_cap
      scc_multi = fanout_cap
    }
    for r in members {
      is_finite_acyclic[r] = scc_finite_acyclic
      entry_alts[r] = scc_entry
      branch_sum_alts[r] = scc_sum
      min_len[r] = scc_min_len
      var_len_span[r] = scc_span
      multi_states[r] = scc_multi
      has_var_chain[r] = scc_has_var_chain
      alt_has_peak_exceed[r] = scc_alt_peak_exceed
      tail_entry[r] = scc_tail_entry
      tail_peak[r] = scc_tail_peak
      tail_lo[r] = scc_tail_lo
      tail_hi[r] = scc_tail_hi
      tail_na[r] = scc_tail_na
      tail_cyclic[r] = scc_tail_cyclic
      var_tail_lo[r] = scc_vt_lo
      var_tail_hi[r] = scc_vt_hi
      var_tail_na[r] = scc_vt_na
      var_tail_na_m1[r] = scc_vt_na_m1
      var_tail_na_m2[r] = scc_vt_na_m2
      var_tail_real_bs[r] = scc_vt_real_bs
      var_body_lo[r] = scc_vb_lo
      var_body_hi[r] = scc_vb_hi
      var_body_na[r] = scc_vb_na
      var_body_na_m1[r] = scc_vb_na_m1
      var_body_na_m2[r] = scc_vb_na_m2
      var_body_real_bs[r] = scc_vb_real_bs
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
    let rule_can_exceed = branch_sum_alts[rule_id] > safe_cap
    if alts.length() >= 2 && non_empty >= 2 {
      if self.probe_shared_prefix_overflow(
          stacks,
          safe_cap,
          scratch,
          global_steps,
          high_arity_start=alts.length() > 256,
          can_exceed_cap=rule_can_exceed,
          probe_all_starts=has_var_chain[rule_id],
        ) {
        return true
      }
    }
    if rule_can_exceed &&
      (
        has_var_chain[rule_id] ||
        alt_has_peak_exceed[rule_id] ||
        (alts.length() == 1 && alts[0].length() >= 2)
      ) {
      for alt_i = 0; alt_i < alts.length(); alt_i = alt_i + 1 {
        let alt = alts[alt_i]
        if alt.length() < 2 {
          continue
        }
        // Priority 1: skip fixed single-char escapes (e.g. `\n`, `\t`) and start
        // directly at the first variable-length, trailing-nullable, cyclic-nullable,
        // or high-fanout element in `alt`.
        let mut start_pos : Int32 = -1
        let mut start_is_var_or_tail = false
        for elem_i = 0; elem_i < alt.length(); elem_i = elem_i + 1 {
          match alt[elem_i] {
            RuleRef(t) if var_len_span[t] > 0 ||
              tail_entry[t] > 1 ||
              branch_sum_alts[t] > safe_cap ||
              has_var_chain[t] ||
              (nullable[t] && in_cycle[t] && branch_sum_alts[t] >= 2) => {
              start_pos = elem_i
              start_is_var_or_tail = has_var_chain[t] ||
                (!nullable[t] && tail_entry[t] > 1)
              break
            }
            _ => ()
          }
        }
        if start_pos < 0 {
          for elem_i = 0; elem_i < alt.length(); elem_i = elem_i + 1 {
            match alt[elem_i] {
              RuleRef(t) if branch_sum_alts[t] > 1 || nullable[t] => {
                start_pos = elem_i
                break
              }
              _ => ()
            }
          }
        }
        if start_pos < 0 {
          if alts.length() == 1 {
            start_pos = 0
          } else {
            continue
          }
        }
        scratch.work.clear()
        scratch.work.push([{ rule_id, alt_idx: alt_i, elem_idx: start_pos, }])
        let rep_stacks = expand_work(self, scratch)
        if scratch.overflowed || rep_stacks.length() > safe_cap {
          return true
        }
        if self.probe_shared_prefix_overflow(
            rep_stacks,
            safe_cap,
            scratch,
            global_steps,
            can_exceed_cap=true,
            probe_all_starts=has_var_chain[rule_id] || start_is_var_or_tail,
          ) {
          return true
        }
      }
    }
    for alt_i = 0; alt_i < alts.length(); alt_i = alt_i + 1 {
      let alt = alts[alt_i]
      let alen = alt.length()
      for elem_i = 1; elem_i + 1 < alen; elem_i = elem_i + 1 {
        match alt[elem_i] {
          RuleRef(t) if nullable[t] ||
            elem_i == 1 ||
            branch_sum_alts[t] > safe_cap ||
            (
              rule_can_exceed &&
              (
                tail_entry[t] > 1 ||
                var_len_span[t] > 0 ||
                (nullable[t] && in_cycle[t] && branch_sum_alts[t] >= 2)
              )
            ) => {
            scratch.work.clear()
            scratch.work.push([{ rule_id, alt_idx: alt_i, elem_idx: elem_i, }])
            let sub_stacks = expand_work(self, scratch)
            if scratch.overflowed || sub_stacks.length() > safe_cap {
              return true
            }
            let sub_can_exceed = branch_sum_alts[t] > safe_cap ||
              (
                rule_can_exceed &&
                (
                  tail_entry[t] > 1 ||
                  var_len_span[t] > 0 ||
                  (nullable[t] && in_cycle[t] && branch_sum_alts[t] >= 2)
                )
              )
            if elem_i == 1 || sub_can_exceed {
              let mut sub_non_empty : Int32 = 0
              for st in sub_stacks {
                if st.length() > 0 {
                  sub_non_empty += 1
                }
              }
              if sub_non_empty >= 1 &&
                self.probe_shared_prefix_overflow(
                  sub_stacks,
                  safe_cap,
                  scratch,
                  global_steps,
                  can_exceed_cap=sub_can_exceed,
                  probe_all_starts=rule_can_exceed &&
                    (
                      has_var_chain[rule_id] ||
                      (!nullable[t] && tail_entry[t] > 1)
                    ),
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
