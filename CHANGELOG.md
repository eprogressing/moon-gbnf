# Changelog

All notable changes to `eprogressing/moon-gbnf` are documented in this file.

## [0.3.0] - 2026-12-28

### Fixed & Hardened — `moonc v1.0.0-rc3` Compliance, 3-Way 2,306/2,306 Conformance & Adversarial Soundness
- **MoonBit `1.0.0-rc3` zero-warning compliance**: fixed `[0102] pub_struct_all_private` on `Draft202012Validator`, `IncJsonState`, and `SchemaDecoder`, regenerated all `.mbti` interface files across root and `e2e/`, and curated the public API surface (`pkg.generated.mbti`) by moving internal plumbing helpers behind package-private visibility and whitebox tests (`*_wbtest.mbt`).
- **3-Way Official Draft 2020-12 Corpus Conformance (`2,306 / 2,306` assertions across all 67 embedded files & all 4 targets, `0` false accepts, `0` false rejects)**:
  - Default `SchemaDecoder::new` routes to Layer 1 `PureGbnf` only on the provably exact CFG fragment and transparently runs Layer 2 `StatefulLayer2` otherwise (subject to the documented RFC 8259 §4 duplicate-key rejection policy and explicit resource bounds), while adding opt-in `canonical_layer1=true` for canonical-JSON Layer 1 tool-calling fast paths.
  - `e2e/draft2020_12/runner_test.mbt` now verifies **all three** execution paths (`Draft202012Validator`, default `SchemaDecoder` + `<eos>` gating, and forced-Layer-2 `SchemaDecoder`) across all 67 official files (`2,306` assertions) on `wasm`, `wasm-gc`, `native`, and `js`.
  - Respects custom `$schema` vocabularies (`root_vocab.validation == false`) in Layer 2 static domain GBNF (`build_layer2_domain_gbnf`).
- **Closed Layer 1 & Layer 2 adversarial soundness & security holes (Rounds 1–6)**:
  - Blocked JSON `\uXXXX`, `\/`, and non-BMP surrogate-pair escape bypasses on `additionalProperties` object key tries (`json_schema.mbt`).
  - Reserved an independent namespace for all built-in GBNF productions (preventing user `$defs` such as `char` from colliding with `need_char()`), enforced strict Draft 2020-12 §10.3.2.3 scoping for `additionalProperties` inside `allOf` and §7.6.1 primitive-type keyword applicability (both contradictory and satisfiable untyped constraints preserve all unconstrained JSON primitive types), replaced error-message heuristics with structural contradiction tracking, made `compile_ref` and speculative branch compilation fully transactional (rolling back failed rules, `$ref` bindings, and newly added primitive rules), and ensured unsupported Draft 2020-12 branches never silently drop (strict Fail-Closed).
  - Fixed `oneOf` integer interval XOR at `Int64::MAX` and eliminated `Int64` subtraction overflow in finite-domain `oneOf` via arbitrary-precision `BigInt` (`json_schema_oneof.mbt`).
  - Preserved exact decimal constants and exact `DecNum` integer/length bounds (`minLength`/`maxLength`/`minItems`/`maxItems`/`ceil`/`floor`) throughout Layer 1 (`json_schema.mbt`, `decimal.mbt`) and upgraded Layer 2 `DecNum` exponents to unbounded `BigInt`.
  - Aligned Unicode scalar handling: allowed raw `U+007F`, counted UTF-16 surrogate pairs atomically as 1 codepoint while rejecting lone surrogates, replaced the 64-element non-BMP cutoff with exact UTF-16 surrogate-pair interval decomposition (`regex.mbt`), and excluded surrogates `U+D800..U+DFFF` from positive GBNF ranges and `accept_codepoint` (`charset.mbt`, `engine.mbt`).
  - Shared RFC 6901 §6 and RFC 3986 §2.3 URI fragment percent-decoding across JSON Pointers, `$anchor`, and `$dynamicAnchor` (`draft2020_uri.mbt`, `draft2020_validator.mbt`).
  - Implemented Draft 2020-12 §9.3.2 embedded `$id` dialect/vocabulary inheritance across direct descent, `$ref`, `$dynamicRef`, static domain narrowing, and mid-stream pruning (`draft2020_uri.mbt`, `draft2020_validator.mbt`, `inc_json.mbt`, `schema_decoder.mbt`).
  - Generated 69 exact Unicode 16.0.0 property range tables (`ecma_unicode_tables.mbt`) covering all 30 General Categories, key binary properties (`White_Space` distinct from `\s`, `ID_Start`, `ID_Continue`, etc.), strict `General_Category=`/`gc=` scoping, `Any`/`Assigned`/`Cs`, and distinct `Script=` / `Script_Extensions=` tables.
  - Fixed IPv4 leading-zero rejection (`RFC 2673`) and strict RFC 3339 §5.7 UTC leap-second validation against the official IERS/NIST announcement table (`draft2020_format.mbt`).
- **Resource-safety, stack-safety & Layer 2 performance**:
  - Upgraded `charset.mbt:normalize_ranges` to `O(K log K)` sorting, normalized ECMA-262 regex character classes at parse time (sorted disjoint ranges + deduplicated extras) with `O(log K)` binary-search matching, precomputed both `EAlt` single-atom status and repeat unique-body eligibility (`<= 16` branches) once at compile time, cached compiled regexes in `Draft202012Validator`, charged character-class probes, single-atom/fixed-sequence/lazy repeats, and forward/reverse backreferences (`\1`) against `ecma_max_steps = 200_000`, and enforced `ecma_max_live_frames = 280`, propagating `Draft202012Error::EvaluationLimit` through `not`, lookarounds, and `patternProperties` (`charset.mbt`, `ecma_regex.mbt`, `draft2020_validator.mbt`, `schema_decoder.mbt`).
  - Shared Layer 1 compilation depth (`max_schema_compile_depth = 64`), key-trie depth (`max_key_trie_depth = 128`), and cumulative step budget (`max_schema_compile_steps = 10_000`) across `compile_node`, `flatten_allof`, `json_value_to_gbnf`, `validate_json_against_schema`, nested `verify_merged_compiles`, and `oneOf` disjointness/finite-set analysis (`json_schema.mbt`, `json_schema_oneof.mbt`); converted `json_deep_equal`, `index_subschema`, `clone_json_deep`, and `schema_decoder.mbt` tree walkers to heap-backed iterative loops (`decimal.mbt`, `draft2020_uri.mbt`, `inc_json.mbt`, `schema_decoder.mbt`); and enforced `draft2020_max_eval_depth = 80` and `draft2020_max_eval_steps = 50_000` in `Draft202012Validator` (`draft2020_validator.mbt`).
  - Added cumulative group + postfix repetition AST height guard (`max_parse_depth = 256`), checked quantifier bounds (`max_gbnf_quantifier = 10_000`), Unicode scalar validation in GBNF escapes (`lexer.mbt`, `parser.mbt`, `validate.mbt`), and bounded active parse stacks (`max_active_stacks = 4096`) with 100% `mask_vocab` / `can_accept_codepoint` / `accept_str` parity (`engine.mbt`, `mask.mbt`).
  - Preserved iterative deep-cloned event snapshots on public `IncJsonState::new()` while using a read-only internal path (`IncJsonState::new_internal()`) inside `SchemaDecoder` to eliminate `O(N^2)` prefix cloning on large arrays/objects; added mid-stream early pruning (`maxItems`, `maxProperties`, `dependentRequired`, `maxLength`, unconditional value-start `type`/`const`/`enum`), and zero-allocation fast paths for plain strings, escaped strings (`\uXXXX`), and incomplete number tokens (`inc_json.mbt`, `schema_decoder.mbt`).
- **CLI, Playground, Executable Docs, Examples, CI & Complete Third-Party Attribution**:
  - CLI routes errors via `eprintln` (`stderr` on `native`/`js`/`wasm`), surfaces `Draft202012Error` (e.g. `EvaluationLimit`) on `decode --schema` incomplete failures, enforces exact integer `--eos` / `eos_token_id` parsing and range bounds (shared with `playground_bridge`), and rejects `--layer2`/`--format-assertion` without `--schema` (`cmd/main.mbt`, `playground_bridge/bridge.mbt`).
  - Playground preserves raw JSON vocab numeric lexemes verbatim so invalid `eos_token_id` values (`1e-999`, `1.00000000000000001`) are strictly rejected by `playground_bridge`, surfaces `Draft202012Error` (`EvaluationLimit`) in `layer2_error`/`eos_block_reason`, wraps all compile/decode/step bridge calls in defensive `try/catch` with dedicated `Runtime Error` status, never exposes `<eos>` on rejected full input (`prefix_is_complete` reported separately), adds interactive **Force Layer 2** and **Strict Format** UI toggles, prevents duplicate toggle listener registration, keeps compile/decode badges synced, and enforces mandatory `--require-browser` Chromium CDP verification in both `ci.yml` and `pages.yml` (`playground_bridge/`, `web/`, `.github/workflows/pages.yml`).
  - Upgraded to executable `README.mbt.md` (`README.md -> README.mbt.md`) with verified `mbt check` doc-tests, added dedicated `examples/` directory, added root `.moonignore`, fixed `e2e/run_e2e.mjs` piped JSON truncation via `process.exitCode`, upgraded CI to 3-OS (`ubuntu-latest`/`macos-latest`/`windows-latest`) debug + release + all-4-target Draft 2020-12 + full 161-case E2E + mandatory Chromium CDP + archive hygiene assertions, and distributed verbatim `licenses/LICENSE-json-schema-spec-BSD3.txt` with full attribution in `NOTICE`, `THIRD_PARTY_LICENSES.md`, and `draft2020_uri.mbt` for the 9 embedded Draft 2020-12 meta-schemas.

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
