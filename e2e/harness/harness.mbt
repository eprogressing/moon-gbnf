// Copyright 2026 eprogressing
//
// Original MoonBit E2E test harness code in this file is licensed under the
// Apache License, Version 2.0 (see LICENSE and NOTICE).

///|
/// Outcome of stepping a GBNF or JSON Schema grammar across an explicit token sequence.
#derive(Debug, Eq)
pub(all) struct TrajectoryResult {
  /// True if every token in the sequence was accepted.
  all_accepted : Bool
  /// Number of tokens accepted before completion or first rejection.
  accepted_count : Int32
  /// Zero-based index of the first rejected token, or `None` if all accepted.
  rejected_at : Int32?
  /// Text of the first rejected token, or `None` if all accepted.
  rejected_token : String?
  /// Whether the grammar state is complete (`is_complete()`) at the end of stepping.
  is_complete : Bool
  /// Concatenation of all accepted tokens.
  consumed : String
  /// Per-step `is_complete()` snapshot after each accepted token.
  step_complete : Array[Bool]
  /// Per-step `active_stack_count()` snapshot after each accepted token.
  step_stacks : Array[Int32]
  /// Normalized code point ranges allowed after the final processed step.
  final_allowed_ranges : Array[@gbnf.CharRange]
}

///|
/// Outcome of constrained vocabulary-masked decoding across token IDs.
#derive(Debug, Eq)
pub(all) struct MaskedTrajectoryResult {
  /// True if every step token was allowed by `mask_vocab` and accepted (with EOS terminal semantics).
  all_allowed_and_accepted : Bool
  /// Number of token IDs successfully processed.
  accepted_count : Int32
  /// Zero-based step index where masking or acceptance failed, or `None` on success.
  failed_step : Int32?
  /// Token ID that failed at `failed_step`, or `None` on success.
  failed_token_id : Int32?
  /// Whether `eos_token_id` is allowed by `mask_vocab` at the final state (false if `eos_token_id < 0`).
  eos_allowed_at_end : Bool
  /// Whether the grammar state is complete (`is_complete()`) at the end of decoding.
  is_complete : Bool
  /// Concatenation of all accepted non-EOS tokens.
  consumed : String
  /// Count of allowed tokens reported by `mask_vocab` before each step.
  step_allowed_counts : Array[Int32]
}

///|
/// Compile a GBNF grammar or fail the test with a formatted diagnostic.
#callsite(autofill(loc))
pub fn compile_gbnf_ok(
  gbnf : String,
  loc~ : SourceLoc,
) -> @gbnf.CompiledGrammar raise {
  match @gbnf.compile(gbnf) {
    Ok(cg) => cg
    Err(e) =>
      fail("expected GBNF compilation to succeed, got error: \{e}", loc~)
  }
}

///|
/// Compile a JSON Schema or fail the test with a formatted diagnostic.
#callsite(autofill(loc))
pub fn compile_schema_ok(
  schema : String,
  loc~ : SourceLoc,
) -> @gbnf.CompiledGrammar raise {
  match @gbnf.compile_json_schema(schema) {
    Ok(cg) => cg
    Err(e) =>
      fail("expected JSON Schema compilation to succeed, got error: \{e}", loc~)
  }
}

///|
/// Assert that a compiled grammar accepts `input` completely (`matches(input) == true`).
/// On failure, steps incrementally to report the exact failure character offset or incomplete state.
fn assert_compiled_accepts(
  cg : @gbnf.CompiledGrammar,
  input : String,
  kind : String,
  loc~ : SourceLoc,
) -> Unit raise {
  if cg.matches(input) {
    return
  }
  let st = @gbnf.GrammarState::new(cg)
  let mut idx = 0
  for ch in input {
    if !st.accept_char(ch) {
      let allowed = repr(st.allowed_ranges())
      fail(
        "expected \{kind} to accept input, rejected at char index \{idx} (\{repr(ch)}); allowed_ranges=\{allowed}; input=\{repr(input)}",
        loc~,
      )
    }
    idx += 1
  }
  fail(
    "expected \{kind} to accept input, consumed all \{idx} chars but is_complete() == false; allowed_ranges=\{repr(st.allowed_ranges())}; input=\{repr(input)}",
    loc~,
  )
}

///|
/// Assert that `gbnf` compiles cleanly and accepts `input` completely (`matches(input) == true`).
/// On failure, steps incrementally to report the exact failure character index or incomplete state.
#callsite(autofill(loc))
pub fn assert_gbnf_accepts(
  gbnf : String,
  input : String,
  loc~ : SourceLoc,
) -> Unit raise {
  let cg = compile_gbnf_ok(gbnf, loc~)
  assert_compiled_accepts(cg, input, "GBNF grammar", loc~)
}

///|
/// Assert that `gbnf` compiles cleanly and rejects `input` (`matches(input) == false`).
#callsite(autofill(loc))
pub fn assert_gbnf_rejects(
  gbnf : String,
  input : String,
  loc~ : SourceLoc,
) -> Unit raise {
  let cg = compile_gbnf_ok(gbnf, loc~)
  if cg.matches(input) {
    fail("expected GBNF grammar to reject input: \{repr(input)}", loc~)
  }
}

///|
/// Assert that `gbnf` fails to compile and return the `CompileError`.
#callsite(autofill(loc))
pub fn assert_gbnf_compile_error(
  gbnf : String,
  loc~ : SourceLoc,
) -> @gbnf.CompileError raise {
  match @gbnf.compile(gbnf) {
    Ok(_) =>
      fail(
        "expected GBNF compilation to fail, but it succeeded for grammar: \{repr(gbnf)}",
        loc~,
      )
    Err(e) => e
  }
}

///|
/// Assert that `schema` compiles cleanly and accepts `input` completely (`matches(input) == true`).
#callsite(autofill(loc))
pub fn assert_schema_accepts(
  schema : String,
  input : String,
  loc~ : SourceLoc,
) -> Unit raise {
  let cg = compile_schema_ok(schema, loc~)
  assert_compiled_accepts(cg, input, "JSON Schema", loc~)
}

///|
/// Assert that `schema` compiles cleanly and rejects `input` (`matches(input) == false`).
#callsite(autofill(loc))
pub fn assert_schema_rejects(
  schema : String,
  input : String,
  loc~ : SourceLoc,
) -> Unit raise {
  let cg = compile_schema_ok(schema, loc~)
  if cg.matches(input) {
    fail("expected JSON Schema to reject input: \{repr(input)}", loc~)
  }
}

///|
/// Assert that `schema` fails to compile and return the `SchemaError`.
#callsite(autofill(loc))
pub fn assert_schema_error(
  schema : String,
  loc~ : SourceLoc,
) -> @gbnf.SchemaError raise {
  match @gbnf.compile_json_schema(schema) {
    Ok(_) =>
      fail(
        "expected JSON Schema compilation to fail, but it succeeded for schema: \{repr(schema)}",
        loc~,
      )
    Err(e) => e
  }
}

///|
fn step_compiled_trajectory(
  cg : @gbnf.CompiledGrammar,
  tokens : Array[String],
) -> TrajectoryResult {
  let st = @gbnf.GrammarState::new(cg)
  let buf = StringBuilder()
  let step_complete : Array[Bool] = []
  let step_stacks : Array[Int32] = []
  for i = 0; i < tokens.length(); i = i + 1 {
    let tok = tokens[i]
    if !st.accept_str(tok) {
      return {
        all_accepted: false,
        accepted_count: i,
        rejected_at: Some(i),
        rejected_token: Some(tok),
        is_complete: st.is_complete(),
        consumed: buf.to_string(),
        step_complete,
        step_stacks,
        final_allowed_ranges: st.allowed_ranges(),
      }
    }
    buf.write_string(tok)
    step_complete.push(st.is_complete())
    step_stacks.push(st.active_stack_count())
  }
  {
    all_accepted: true,
    accepted_count: tokens.length(),
    rejected_at: None,
    rejected_token: None,
    is_complete: st.is_complete(),
    consumed: buf.to_string(),
    step_complete,
    step_stacks,
    final_allowed_ranges: st.allowed_ranges(),
  }
}

///|
/// Step a fresh `GrammarState` compiled from `gbnf` through `tokens`, recording per-step
/// acceptance, completeness, active stack depth, and final allowed ranges.
#callsite(autofill(loc))
pub fn decode_trajectory(
  gbnf : String,
  tokens : Array[String],
  loc~ : SourceLoc,
) -> TrajectoryResult raise {
  let cg = compile_gbnf_ok(gbnf, loc~)
  step_compiled_trajectory(cg, tokens)
}

///|
/// Step a fresh `GrammarState` compiled from JSON `schema` through `tokens`.
#callsite(autofill(loc))
pub fn decode_schema_trajectory(
  schema : String,
  tokens : Array[String],
  loc~ : SourceLoc,
) -> TrajectoryResult raise {
  let cg = compile_schema_ok(schema, loc~)
  step_compiled_trajectory(cg, tokens)
}

///|
/// Simulate constrained LLM decoding over `vocab`: at each step, verifies `mask_vocab`
/// allows `token_ids[i]` (and treats `eos_token_id` as terminal stop token) before stepping.
#callsite(autofill(loc))
pub fn decode_masked_trajectory(
  gbnf : String,
  vocab : Array[String],
  token_ids : Array[Int32],
  eos_token_id~ : Int32 = -1,
  loc~ : SourceLoc,
) -> MaskedTrajectoryResult raise {
  let cg = compile_gbnf_ok(gbnf, loc~)
  let st = @gbnf.GrammarState::new(cg)
  let buf = StringBuilder()
  let step_allowed_counts : Array[Int32] = []
  let mut ended_by_eos = false
  for i = 0; i < token_ids.length(); i = i + 1 {
    let tid = token_ids[i]
    if ended_by_eos {
      let eos_ok = if eos_token_id >= 0 && eos_token_id < vocab.length() {
        let m = st.mask_vocab(vocab, eos_token_id~)
        m[eos_token_id]
      } else {
        false
      }
      return {
        all_allowed_and_accepted: false,
        accepted_count: i,
        failed_step: Some(i),
        failed_token_id: Some(tid),
        eos_allowed_at_end: eos_ok,
        is_complete: st.is_complete(),
        consumed: buf.to_string(),
        step_allowed_counts,
      }
    }
    let mask = st.mask_vocab(vocab, eos_token_id~)
    let mut allowed_cnt = 0
    for allowed in mask {
      if allowed {
        allowed_cnt += 1
      }
    }
    step_allowed_counts.push(allowed_cnt)
    let eos_allowed = if eos_token_id >= 0 && eos_token_id < mask.length() {
      mask[eos_token_id]
    } else {
      false
    }
    if tid < 0 || tid >= vocab.length() || !mask[tid] {
      return {
        all_allowed_and_accepted: false,
        accepted_count: i,
        failed_step: Some(i),
        failed_token_id: Some(tid),
        eos_allowed_at_end: eos_allowed,
        is_complete: st.is_complete(),
        consumed: buf.to_string(),
        step_allowed_counts,
      }
    }
    if tid == eos_token_id {
      ended_by_eos = true
    } else {
      if !st.accept_str(vocab[tid]) {
        return {
          all_allowed_and_accepted: false,
          accepted_count: i,
          failed_step: Some(i),
          failed_token_id: Some(tid),
          eos_allowed_at_end: eos_allowed,
          is_complete: st.is_complete(),
          consumed: buf.to_string(),
          step_allowed_counts,
        }
      }
      buf.write_string(vocab[tid])
    }
  }
  let final_eos_allowed = if eos_token_id >= 0 && eos_token_id < vocab.length() {
    let final_mask = st.mask_vocab(vocab, eos_token_id~)
    final_mask[eos_token_id]
  } else {
    false
  }
  {
    all_allowed_and_accepted: true,
    accepted_count: token_ids.length(),
    failed_step: None,
    failed_token_id: None,
    eos_allowed_at_end: final_eos_allowed,
    is_complete: st.is_complete(),
    consumed: buf.to_string(),
    step_allowed_counts,
  }
}
