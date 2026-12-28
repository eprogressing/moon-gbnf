# Third-Party Licenses

`moon-gbnf` original MoonBit library source code, test harness code, CLI code, and documentation are licensed under the **Apache License, Version 2.0** (see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE)).

Certain test files embed and/or adapt third-party test fixtures (GBNF grammar fixtures and JSON Schema validation test cases) for compatibility and compliance testing. Those third-party test fixtures remain governed by their respective original **MIT Licenses**, which coexist with the Apache-2.0 license of the original `moon-gbnf` code.

---

## `ggml-org/llama.cpp` GBNF Grammar Test Fixtures

- **Component**: `llama.cpp` GBNF grammar test fixtures (`json.gbnf`, `arithmetic.gbnf`, `list.gbnf`, `c.gbnf`, `chess.gbnf`, `english.gbnf`, `japanese.gbnf`, `json_arr.gbnf`)
- **Upstream Repository**: <https://github.com/ggml-org/llama.cpp> (`grammars/` directory)
- **License**: MIT License (full verbatim copy also distributed at [`licenses/LICENSE-llama.cpp-MIT.txt`](licenses/LICENSE-llama.cpp-MIT.txt))
- **Files in `moon-gbnf` embedding/adapting these fixtures**:
  - `compat_test.mbt` (`json.gbnf`, `arithmetic.gbnf`, `list.gbnf`, `c.gbnf`, `chess.gbnf`, `english.gbnf`, `japanese.gbnf`, `json_arr.gbnf`)
  - E2E test suite (`e2e/`, excluded from `mooncakes.io` package archive via `e2e/.moonignore`; inventory also maintained in [`e2e/fixtures/LICENSE_ATTRIBUTIONS.md`](e2e/fixtures/LICENSE_ATTRIBUTIONS.md)):
    - `e2e/fixtures/arithmetic.gbnf`
    - `e2e/fixtures/c.gbnf`
    - `e2e/fixtures/chess.gbnf`
    - `e2e/fixtures/english.gbnf`
    - `e2e/fixtures/japanese.gbnf`
    - `e2e/fixtures/json.gbnf`
    - `e2e/fixtures/json_arr.gbnf`
    - `e2e/fixtures/list.gbnf`
    - `e2e/fixtures/LICENSE_ATTRIBUTIONS.md`
    - `e2e/harness/fixtures.mbt`
    - `e2e/harness/harness_test.mbt`
    - `e2e/core/f5_llama_compat_test.mbt`
    - `e2e/scenarios/tier3_pairwise_test.mbt`
    - `e2e/scenarios/tier4_realworld_test.mbt`
    - `e2e/tests/scenarios_e2e.mjs`
- **Scope Note**: Only the embedded/adapted GBNF grammar text fixtures listed above originate from `ggml-org/llama.cpp` and are subject to the MIT License below. All MoonBit and JavaScript test harness code in `compat_test.mbt` and `e2e/` and all `moon-gbnf` library source code are original works licensed under the Apache License, Version 2.0 (`LICENSE` and `NOTICE`).

### Verbatim Upstream Copyright Notice and License Text (`llama.cpp`)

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

---

## `json-schema-org/JSON-Schema-Test-Suite` Draft 2020-12 Validation Test Cases

- **Component**: Official JSON Schema Draft 2020-12 validation test suite (`validation/tests/*.json` and `validation/tests/optional/*.json` filtered for Draft 2020-12 compatibility)
- **Upstream Repository**: <https://github.com/json-schema-org/JSON-Schema-Test-Suite>
- **License**: MIT License (full verbatim copy also distributed at [`licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt`](licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt))
- **Files in `moon-gbnf` embedding these test cases** (E2E test suite under `e2e/`, excluded from `mooncakes.io` package archive via `e2e/.moonignore`):
  - `e2e/draft2020_12/required_core_test.mbt`
  - `e2e/draft2020_12/required_applicator_test.mbt`
  - `e2e/draft2020_12/required_validation_test.mbt`
  - `e2e/draft2020_12/required_unevaluated_test.mbt`
  - `e2e/draft2020_12/format_core_test.mbt`
  - `e2e/draft2020_12/format_extra_test.mbt`
  - `e2e/draft2020_12/optional_core_test.mbt`
- **Scope Note**: Only the embedded JSON Schema validation test cases (descriptions, schemas, external schemas, instance data, and expected validity booleans) in the files listed above originate from `json-schema-org/JSON-Schema-Test-Suite` and are subject to the MIT License below. The `e2e/` directory is excluded from `mooncakes.io` package archives via `e2e/.moonignore`. All original MoonBit test runner/harness code (including `e2e/draft2020_12/runner_test.mbt` and `e2e/draft2020_12/moon.pkg`) and all `moon-gbnf` library source code remain original works licensed under the Apache License, Version 2.0 (`LICENSE` and `NOTICE`).

### Verbatim Upstream Copyright Notice and License Text (`JSON-Schema-Test-Suite`)

```text
Copyright (c) 2012 Julian Berman

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

---

## `json-schema-org/json-schema-spec` Draft 2020-12 Meta-Schema Documents

- **Component**: Nine official JSON Schema Draft 2020-12 standard meta-schema documents embedded for offline zero-FFI `$schema` and `$vocabulary` resolution (without injected `$vocabulary` fields on the eight individual vocabulary meta-schemas; implementation-specific single-vocabulary policy is kept separate in MoonBit code):
  1. `https://json-schema.org/draft/2020-12/schema`
  2. `https://json-schema.org/draft/2020-12/meta/core`
  3. `https://json-schema.org/draft/2020-12/meta/applicator`
  4. `https://json-schema.org/draft/2020-12/meta/unevaluated`
  5. `https://json-schema.org/draft/2020-12/meta/validation`
  6. `https://json-schema.org/draft/2020-12/meta/meta-data`
  7. `https://json-schema.org/draft/2020-12/meta/format-annotation`
  8. `https://json-schema.org/draft/2020-12/meta/format-assertion`
  9. `https://json-schema.org/draft/2020-12/meta/content`
- **Upstream Repository**: <https://github.com/json-schema-org/json-schema-spec> (Draft 2020-12 published meta-schemas)
- **License**: **BSD-3-Clause** (elected from upstream BSD-3-Clause / AFL-3.0 dual license; complete verbatim upstream `LICENSE` text distributed at [`licenses/LICENSE-json-schema-spec-BSD3.txt`](licenses/LICENSE-json-schema-spec-BSD3.txt))
- **File in `moon-gbnf` embedding these documents**:
  - `draft2020_uri.mbt` (`builtin_draft2020_12_metaschemas()`)
- **Scope Note**: Only the nine embedded JSON meta-schema string literals in `draft2020_uri.mbt` originate from `json-schema-org/json-schema-spec` and are redistributed under the BSD-3-Clause license below. All surrounding MoonBit URI, JSON Pointer, and registry implementation code is original work licensed under the Apache License, Version 2.0 (`LICENSE` and `NOTICE`).

### Verbatim Upstream Copyright Notice and BSD-3-Clause License Text (`json-schema-spec`)

```text
Copyright (c) 2022 JSON Schema Specification Authors

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are
met:

1. Redistributions of source code must retain the above copyright
notice, this list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright
notice, this list of conditions and the following disclaimer in the
documentation and/or other materials provided with the distribution.

3. Neither the name of the copyright holder nor the names of its
contributors may be used to endorse or promote products derived from
this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED
TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

---

## Unicode Character Database (UCD) 16.0.0 Property Range, NFC & IDNA2008 Tables

- **Component**: 69 compact inclusive `[start, end]` Unicode scalar value range tables derived from the Unicode Character Database 16.0.0 (`General_Category` 30 categories, key binary properties such as `White_Space`/`ASCII_Hex_Digit`/`ID_Start`/`ID_Continue`/`Alphabetic`/`Uppercase`/`Lowercase`/`Default_Ignorable_Code_Point`/`Noncharacter_Code_Point`/`Emoji`, and distinct `Script` / `Script_Extensions` tables) for offline zero-FFI ECMAScript RegExp Unicode (`/u`) property escapes `\p{...}` / `\P{...}`, plus exact Unicode 16.0.0 UAX #15 canonical decomposition/CCC/composition tables and RFC 5892 §3 IDNA2008 `PVALID`/`CONTEXTJ`/`CONTEXTO` derived-category tables for offline zero-FFI RFC 5891/5892 IDNA validation
- **Upstream Source**: <https://www.unicode.org/Public/16.0.0/ucd/> (`UnicodeData.txt`, `CompositionExclusions.txt`, `PropList.txt`, `DerivedCoreProperties.txt`, `Scripts.txt`, `ScriptExtensions.txt`, `emoji/emoji-data.txt`)
- **License**: **Unicode License v3** (OSI-approved `Unicode-3.0`; verbatim copy distributed at [`licenses/LICENSE-unicode-v3.txt`](licenses/LICENSE-unicode-v3.txt))
- **Files in `moon-gbnf` containing derived tables**:
  - `ecma_unicode_tables.mbt`
  - `unicode_nfc_tables.mbt`
- **Scope Note**: The numeric code-point range and canonical normalization data arrays in `ecma_unicode_tables.mbt` and `unicode_nfc_tables.mbt` are derived from Unicode Character Database 16.0.0 Data Files and are distributed under the Unicode License v3 notice below. All surrounding MoonBit binary-search, normalization, and regex engine code is original work licensed under the Apache License, Version 2.0 (`LICENSE` and `NOTICE`).

### Verbatim Upstream Copyright Notice and Unicode License v3 Text

```text
UNICODE LICENSE V3

COPYRIGHT AND PERMISSION NOTICE

Copyright © 1991-2026 Unicode, Inc.

NOTICE TO USER: Carefully read the following legal agreement. BY
DOWNLOADING, INSTALLING, COPYING OR OTHERWISE USING DATA FILES, AND/OR
SOFTWARE, YOU UNEQUIVOCALLY ACCEPT, AND AGREE TO BE BOUND BY, ALL OF THE
TERMS AND CONDITIONS OF THIS AGREEMENT. IF YOU DO NOT AGREE, DO NOT
DOWNLOAD, INSTALL, COPY, DISTRIBUTE OR USE THE DATA FILES OR SOFTWARE.

Permission is hereby granted, free of charge, to any person obtaining a
copy of data files and any associated documentation (the "Data Files") or
software and any associated documentation (the "Software") to deal in the
Data Files or Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, and/or sell
copies of the Data Files or Software, and to permit persons to whom the
Data Files or Software are furnished to do so, provided that either (a)
this copyright and permission notice appear with all copies of the Data
Files or Software, or (b) this copyright and permission notice appear in
associated Documentation.

THE DATA FILES AND SOFTWARE ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY
KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF
THIRD PARTY RIGHTS.

IN NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS INCLUDED IN THIS NOTICE
BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL INDIRECT OR CONSEQUENTIAL DAMAGES,
OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS,
WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION,
ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THE
DATA FILES OR SOFTWARE.

Except as contained in this notice, the name of a copyright holder shall
not be used in advertising or otherwise to promote the sale, use or other
dealings in these Data Files or Software without prior written
authorization of the copyright holder.
```
