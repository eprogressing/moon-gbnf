# E2E Fixture License Attributions

Original E2E test harness code (`e2e/harness/`), vocabulary generators (`e2e/lib/vocab.mjs`), runners (`e2e/run_e2e.mjs`, `e2e/lib/runner.mjs`), manifests (`e2e/manifests/*.json`), and MoonBit/JavaScript E2E test code (`e2e/`) are original works (`Copyright 2026 eprogressing`) licensed under the **Apache License, Version 2.0** (see [`../../LICENSE`](../../LICENSE) and [`../../NOTICE`](../../NOTICE)).

Third-party GBNF grammar test fixtures in `e2e/fixtures/*.gbnf` — and any `.mbt` or `.mjs` files in `e2e/` that embed or adapt them — are derived from **`ggml-org/llama.cpp`** (`https://github.com/ggml-org/llama.cpp/tree/master/grammars`) under the **MIT License**, retaining `Copyright (c) 2023-2026 The ggml authors`.

The full repository-level MIT license copy and third-party license registry are also distributed at [`../../licenses/LICENSE-llama.cpp-MIT.txt`](../../licenses/LICENSE-llama.cpp-MIT.txt) and [`../../THIRD_PARTY_LICENSES.md`](../../THIRD_PARTY_LICENSES.md).

---

## E2E Third-Party Fixture Inventory

| Local File | Upstream Source | License | Notes |
|---|---|---|---|
| `e2e/fixtures/arithmetic.gbnf` | `ggml-org/llama.cpp` `grammars/arithmetic.gbnf` | MIT | Verbatim upstream grammar rules + `#` MIT attribution header |
| `e2e/fixtures/c.gbnf` | `ggml-org/llama.cpp` `grammars/c.gbnf` | MIT | Verbatim upstream grammar rules + `#` MIT attribution header |
| `e2e/fixtures/chess.gbnf` | `ggml-org/llama.cpp` `grammars/chess.gbnf` | MIT | Verbatim upstream grammar rules + `#` MIT attribution header |
| `e2e/fixtures/english.gbnf` | `ggml-org/llama.cpp` `grammars/english.gbnf` | MIT | Verbatim upstream grammar rules + `#` MIT attribution header |
| `e2e/fixtures/japanese.gbnf` | `ggml-org/llama.cpp` `grammars/japanese.gbnf` | MIT | Verbatim upstream grammar rules + `#` MIT attribution header |
| `e2e/fixtures/json.gbnf` | `ggml-org/llama.cpp` `grammars/json.gbnf` | MIT | Verbatim upstream grammar rules + `#` MIT attribution header |
| `e2e/fixtures/json_arr.gbnf` | `ggml-org/llama.cpp` `grammars/json_arr.gbnf` | MIT | Verbatim upstream grammar rules + `#` MIT attribution header |
| `e2e/fixtures/list.gbnf` | `ggml-org/llama.cpp` `grammars/list.gbnf` | MIT | Verbatim upstream grammar rules + `#` MIT attribution header |
| `e2e/harness/fixtures.mbt` | `ggml-org/llama.cpp` `grammars/*.gbnf` | Apache-2.0 (code) / MIT (fixtures) | Cross-target MoonBit mirror of the 8 verbatim fixtures above |
| `e2e/harness/harness_test.mbt` | `ggml-org/llama.cpp` `grammars/*.gbnf` | Apache-2.0 (code) / MIT (fixtures) | Smoke tests compiling and exercising the 8 fixtures |
| `e2e/core/f5_llama_compat_test.mbt` | `ggml-org/llama.cpp` `grammars/*.gbnf` | Apache-2.0 (code) / MIT (fixtures) | Core compatibility tests exercising all 8 fixtures |
| `e2e/scenarios/tier3_pairwise_test.mbt` | `ggml-org/llama.cpp` `grammars/{c,chess,japanese,json_arr}.gbnf` | Apache-2.0 (code) / MIT (fixtures) | Tier 3 cross-feature pairwise tests using embedded fixtures |
| `e2e/scenarios/tier4_realworld_test.mbt` | `ggml-org/llama.cpp` `grammars/{arithmetic,c,chess,japanese,json_arr}.gbnf` | Apache-2.0 (code) / MIT (fixtures) | Tier 4 real-world scenario tests using embedded fixtures |
| `e2e/tests/scenarios_e2e.mjs` | `ggml-org/llama.cpp` `grammars/{arithmetic,c,chess,japanese}.gbnf` | Apache-2.0 (code) / MIT (fixtures) | Node.js Tier 3/4 E2E runner invoking fixture-backed CLI & Playground tests |

> **Downstream Author Note (E2/E4)**: Any future `.mbt` or `.mjs` file under `e2e/core/`, `e2e/scenarios/`, or `e2e/tests/` that embeds or adapts any `llama.cpp` grammar MUST include the `Copyright (c) 2023-2026 The ggml authors` MIT attribution header comment at the top of that file and be listed in this inventory.

---

## Verbatim Upstream MIT License (`ggml-org/llama.cpp`)

```text
MIT License

Copyright (c) 2023-2026 The ggml authors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
