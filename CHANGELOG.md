# Changelog

All notable changes to `eprogressing/moon-gbnf` are documented in this file.

## [0.2.0] - 2026-12-13

### Added — Layer 2: Complete JSON Schema Draft 2020-12 Engine & Unified Dual-Layer `SchemaDecoder`
- **Pure MoonBit arbitrary-precision decimals, ECMA-262 regex & strict RFC format engine (`decimal.mbt`, `ecma_regex.mbt`, `draft2020_format.mbt`)**:
  - `DecNum`: zero-FFI arbitrary-precision decimal arithmetic over `moonbitlang/core/bigint` with exact JSON raw number preservation (`parse_json_exact`), `O(1)` `is_integer`, and `O(log d)` exact `is_multiple_of` (handling `0.0001`, `1e308`, `1e309`, and `bignum` with zero floating-point drift or OOM).
  - Pure MoonBit zero-FFI ECMA-262 Unicode-mode (`/u`) regex engine (`ecma_regex_is_valid`, `ecma_regex_matches`) supporting non-BMP scalar values, surrogate pair escapes, Unicode property escapes `\p{...}`, lookahead/lookbehind, named groups, backreferences, and step-budget protection (`78/78` official `pattern` + `ecmascript-regex` + `non-bmp-regex` tests pass).
  - Strict `validate_format_value` covering all 19 Draft 2020-12 formats including RFC 3339 calendar leap-year `date`, UTC-adjusted leap-second `time` / `date-time`, `duration`, `uuid`, `email`, `idn-email`, `ipv4`, `ipv6`, `hostname` / `idn-hostname` (RFC 3492 Punycode + IDNA2008), `uri` / `uri-reference` / `iri` / `iri-reference`, `uri-template` (RFC 6570), `json-pointer`, `relative-json-pointer`, and `regex` (`829/829` official format assertion cases pass), plus `unicode_codepoint_len`.
- **RFC 3986 URI resolver, `$id`/`$anchor`/`$dynamicAnchor` resource registry & offline metaschemas (`draft2020_uri.mbt`)**:
  - Full RFC 3986 §5.2 resolution, UTF-8 percent-decoding, RFC 6901 JSON Pointer (`resolve_rfc6901_pointer`), nested `$id` resource boundaries, and all 9 embedded Draft 2020-12 standard metaschemas (`https://json-schema.org/draft/2020-12/schema` and meta vocabularies) for 100% offline zero-FFI validation.
- **Full JSON Schema Draft 2020-12 Validator (`draft2020_validator.mbt`)**:
  - Public API: `Draft202012Error`, `ValidationDetail`, `Draft202012Result`, `Draft202012Validator` (`new`, `validate`, `validate_json`, `is_valid`), and `validate_draft2020_12`.
  - Complete Core + Applicator + Validation + Unevaluated semantics including `$ref`, `$dynamicRef` / `$dynamicAnchor` dynamic scope stack (with §8.2.3.2 bookend rule), `$vocabulary`, arbitrary-overlap `oneOf`, `not`, `if`/`then`/`else`, `dependentRequired`/`dependentSchemas`, `patternProperties`, `propertyNames`, `prefixItems`, `contains`/`minContains`/`maxContains`, `uniqueItems`, `multipleOf`, and annotation-scoped `unevaluatedProperties` / `unevaluatedItems` (properly discarding annotations on failing branches and `not`).
- **Official `JSON-Schema-Test-Suite (draft2020-12)` Zero-FFI Integration (`e2e/draft2020_12/`, MIT attribution in `licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt` & `THIRD_PARTY_LICENSES.md`)**:
  - **67/67 official suite files (493 groups, 2,306/2,306 assertions — 100% PASS)** across `wasm-gc`, `native`, and `js`: all 39 required Draft 2020-12 files (1,210 cases), all 20 format annotation/assertion files (943 cases), and 8 core optional files (`bignum`, `float-overflow`, `non-bmp-regex`, `ecmascript-regex`, `format-assertion`, `dynamicRef`, `format-time`, `format-regex`; 153 cases).
- **Unified Dual-Layer Constrained Decoder (`inc_json.mbt`, `schema_decoder.mbt`)**:
  - Public API: `DecoderMode` (`PureGbnf | StatefulLayer2`) and `SchemaDecoder` (`new`, `mode`, `accept_char`, `accept_codepoint`, `accept_str`, `can_accept_codepoint`, `can_accept_str`, `is_complete`, `allowed_ranges`, `active_stack_count`, `mask_vocab`, `allowed_token_ids`, `clone`, `reset`, `matches`, `validate_current`, `last_error`).
  - Automatically routes pure-CFG schemas to Layer 1 (`PureGbnf`) and transparently upgrades non-CFG / annotation-dependent schemas (or `force_layer2=true` / `remotes` / strict `format_assertion`) to Layer 2 (`StatefulLayer2`) with static-domain GBNF over-approximation, cloneable incremental JSON parser (`IncJsonState`), sound mid-stream semantic pruning (`uniqueItems`, `maxProperties`, `propertyNames`, `additionalProperties: false`, `multipleOf`, `not`, `dependentRequired`, `oneOf`, `if`/`then`/`else`, `unevaluatedProperties`), and strict `<eos>` validation gating.
  - Preserves **100% backward compatibility** for Layer 1 `compile_json_schema` and `json_schema_to_gbnf` (all existing 190 unit tests + 288 E2E tests unchanged and green).
- **CLI & Browser Playground Upgrades (`cmd/`, `playground_bridge/`, `web/`)**:
  - CLI adds `validate-json <schema> <instance> [--format-assertion]` and upgrades `decode --schema` / `mask --schema` to dual-layer `SchemaDecoder` (with `--layer2` and `--format-assertion` flags and clear `MODE:` banner).
  - Playground exposes `validate_draft2020_playground`, upgrades `step_decode_playground` to `SchemaDecoder`, adds a live `Layer 1 · Pure GBNF` / `Layer 2 · Stateful Draft 2020-12` tier badge, static domain GBNF display, and 3 Layer 2 interactive presets verified across all 5 suites including headless Chromium CDP.

## [0.1.5] - 2026-12-09

### Fixed & Hardened
- **Strict lossless & fail-closed enforcement for `format` + `minLength`/`maxLength` combinations (`json_schema.mbt`)**:
  - `format: "date"` (fixed length `10`) and `format: "uuid"` (fixed length `36`) now verify `[minLength, maxLength]` compatibility and fail closed with `SchemaError::UnsupportedSchema` whenever length bounds are unsatisfiable (e.g., `date` with `minLength: 11` or `maxLength: 9`), instead of silently ignoring length keywords.
  - `format: "date-time"` + `minLength`/`maxLength` now compiles **losslessly** to exact length-bounded RFC 3339 GBNF (`compile_datetime_with_length`), accurately distinguishing `Z` (`20` / `21+f`) vs `±HH:MM` (`25` / `26+f`) lengths and rejecting unsatisfiable ranges (`maxLength < 20` or `[21, 21]`).
  - `format: "email"` (minimum length `6`) now accepts only vacuous `minLength <= 6` without `maxLength`, rejects unsatisfiable `maxLength < 6`, and **fails closed** (`SchemaError::UnsupportedSchema`) on any nontrivial `minLength > 6` or `maxLength` bound (both directly and via `$ref`/`allOf`), ensuring token masks never leak overlong emails.
- **Exact code-point string validation for finite `const`/`enum` (`validate_json_against_schema`)**: checks Unicode code-point `minLength`/`maxLength`, enforced `format`, and `pattern` independently so finite `const`/`enum` schemas filter accurately without silently ignoring length.
- **Additional fail-closed guards**: untyped schemas mixing constraints across multiple JSON type families (e.g., `properties` + `minLength` without `type`) and legacy Draft-07 `additionalItems` now explicitly return `SchemaError::UnsupportedSchema`.
- **Rebuilt Playground bridge & expanded tests**: refreshed `web/vendor/playground_bridge.js` and added unit + token-mask tests covering all `format` + length combinations (`190` unit tests across `wasm-gc`/`native`/`js`).

## [0.1.4] - 2026-12-07

### Fixed & Improved
- **Draft 2020-12 `$ref` + sibling keyword conjunction (`json_schema.mbt`, `json_schema_oneof.mbt`)**: `$ref` nodes with non-metadata sibling constraints (e.g., `maximum`, `required`, `properties`, `const`, `enum`) are now compiled as an intersection with the referenced target instead of silently discarding siblings; recursive `$ref` with root-level sibling `required` is also supported.
- **Preserved `$ref` siblings during `oneOf` analysis**: `resolve_schema_node`, `extract_pure_int_interval`, `infer_possible_type_mask`, and `schemas_provably_disjoint` now preserve and intersect `$ref` targets with sibling keywords instead of stripping them.
- **Hardened fail-closed guards in combinator flattening & value validation**: `flatten_allof`, `collect_allof_declared_inner`, and `validate_json_against_schema` now call `reject_unsupported_keywords`, preventing unsupported keywords inside `allOf` or alongside `$ref` from ever being silently dropped.
- **Clarified complete Draft 2020-12 two-layer endpoint & combinator semantics**: documented the full Draft 2020-12 Core + Applicator + Validation target (Layer 1 pure CFG/GBNF fail-closed compiler + Layer 2 planned stateful semantic guard & complete `JSON-Schema-Test-Suite draft2020-12` validator) along with concrete verified Input/Output examples in `README.md`.

## [0.1.3] - 2026-12-06

### Fixed & Hardened
- **Strict fail-closed enforcement for unsupported Draft 2020-12 keywords**: explicitly reject `not`, `if`/`then`/`else`, `multipleOf`, `uniqueItems: true`, `prefixItems`, `contains`, `minProperties`/`maxProperties`, `patternProperties`, `dependentRequired`/`dependentSchemas`/`dependencies`, `propertyNames`, `unevaluatedProperties`/`unevaluatedItems`, `$dynamicRef`, floating-point `number` range bounds, untyped numeric bounds, `anyOf` with sibling constraints, and `const`/`enum` values violating sibling constraints.
- Documented canonical property declaration order for object schemas (aligned with `llama.cpp` `json-schema-to-grammar`).
- Hardened headless Chrome CDP flags (`--disable-dev-shm-usage`, 30s startup timeout) for GitHub Actions Ubuntu runners.

## [0.1.2] - 2026-12-06

### Fixed & Improved
- **Exact JSON Schema Draft 2020-12 `oneOf` exclusive-or semantics** (`json_schema_oneof.mbt`): replaced union fallback with three sound compilation strategies — exact finite-set XOR, exact integer-interval XOR (handling 2-way, 3-way, and unbounded overlaps), and sound pairwise disjointness proof (types, bounds, finite exclusion, discriminated objects, `required` vs `additionalProperties: false`). Any `oneOf` with potentially overlapping branches that cannot be represented losslessly in pure GBNF now fails closed with `SchemaError::UnsupportedSchema` instead of silently accepting overlapping values.
- Documented explicit **JSON Schema Draft 2020-12** target version and keyword-level compatibility matrix in `README.md`.

## [0.1.1] - 2026-12-05

### Added
- `GrammarState::reset()` to reset an existing constrained decoding state back to `root` while reusing internal scratch buffers and invalidating cached masks.
- `Grammar::rule_names()` helper to retrieve ordered rule names from a parsed `Grammar`.
- `CHANGELOG.md` and live CI / `mooncakes.io` / Playground status badges in `README.md`.

## [0.1.0] - 2026-12-05

### Added
- Pure MoonBit 1.0, zero-FFI GBNF lexer, AST, recursive-descent parser, and canonical pretty-printer (`ast.mbt`, `lexer.mbt`, `parser.mbt`, `format.mbt`).
- Static validator and grammar analysis: missing `root`, duplicate/undefined/unreachable rules, fixed-point nullable rules, direct/indirect left-recursion detection, and empty-cycle detection (`validate.mbt`, `analysis.mbt`).
- Unicode scalar range normalization, complement, binary search, and flat right-recursive IR lowering (`charset.mbt`, `ir.mbt`).
- Tail-call-optimized stack-based incremental constrained decoding engine with transactional stepping, `clone()` snapshots, `allowed_ranges()`, and 128-entry ASCII bitmap + `VocabStepCache` + `StackSet` large-vocabulary masking (34.13x speedup on 32k–128k vocabularies) (`engine.mbt`, `mask.mbt`).
- Regex `pattern` → GBNF compiler (`regex.mbt`) and full JSON Schema → GBNF compiler supporting core types, objects, `additionalProperties`, arrays, `$ref`, `anyOf`/`oneOf`/`allOf`, integer `minimum`/`maximum` (including exclusive bounds), length/item bounds, and built-in formats (`json_schema.mbt`).
- Compatibility suite aligned with 8 `llama.cpp` official `.gbnf` grammars, 32k–128k benchmark runner (`bench/`), CLI subcommands (`cmd/`), zero-backend GitHub Pages browser Playground (`playground_bridge/`, `web/`), and 161-case multi-tier E2E suite (`e2e/`).
- Full verbatim Apache-2.0 (`LICENSE`, `NOTICE`) and upstream `ggml-org/llama.cpp` MIT attribution (`licenses/LICENSE-llama.cpp-MIT.txt`, `THIRD_PARTY_LICENSES.md`).
