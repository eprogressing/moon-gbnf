# `moon-gbnf` Examples

Runnable GBNF grammars and JSON Schema Draft 2020-12 files you can pass directly to the `moon-gbnf` CLI or load from MoonBit tests.

## 1. Validate & Decode a GBNF Grammar (`examples/grammar.gbnf`)

```bash
moon run cmd -- validate "$(cat examples/grammar.gbnf)"
moon run cmd -- decode "$(cat examples/grammar.gbnf)" '{"status":"ok","code":200}'
moon run cmd -- mask "$(cat examples/grammar.gbnf)" '{"status":' '["<eos>","\"ok\"","\"bad\""]' --eos 0
```

## 2. Compile & Constrained-Decode an AI Agent Tool Call (`examples/tool_calling.schema.json`)

```bash
# Compile to canonical Layer 1 GBNF
moon run cmd -- schema "$(cat examples/tool_calling.schema.json)"

# Validate with strict RFC 3339 calendar format checking (rejects 2023-02-29, accepts 2024-02-29)
moon run cmd -- validate-json "$(cat examples/tool_calling.schema.json)" \
  '{"tool":"search","query":"moonbit","max_results":5,"date":"2024-02-29"}' --format-assertion

# Dual-layer constrained decoding (accepts arbitrary key order & escaped keys)
moon run cmd -- decode --schema "$(cat examples/tool_calling.schema.json)" \
  '{"query":"moonbit","tool":"search"}'
```

## 3. Layer 2 Stateful Mid-Stream Pruning (`examples/draft2020_unique_array.schema.json`)

```bash
# Duplicate `0.25]` and non-multiple `0.3]` are masked out mid-stream before generation!
moon run cmd -- mask --schema "$(cat examples/draft2020_unique_array.schema.json)" \
  '[0.25,' '["<eos>","0.25]","0.3]","0.5]","1.25]"]' --eos 0
```

## 4. Layer 2 Conditional `if/then/else` + `unevaluatedProperties` (`examples/draft2020_conditional_unevaluated.schema.json`)

```bash
moon run cmd -- validate-json "$(cat examples/draft2020_conditional_unevaluated.schema.json)" \
  '{"kind":"email","address":"dev@moonbitlang.com"}' --format-assertion

# Extra property `phone` is rejected by `unevaluatedProperties: false` when `kind == "email"`
moon run cmd -- validate-json "$(cat examples/draft2020_conditional_unevaluated.schema.json)" \
  '{"kind":"email","address":"dev@moonbitlang.com","phone":"+123456789"}' --format-assertion
```
