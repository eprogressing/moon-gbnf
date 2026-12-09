# Changelog

All notable changes to `eprogressing/moon-gbnf` are documented in this file.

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
