# Release & `mooncakes.io` Publish Checklist

This document describes the pre-release verification steps and manual publishing workflow for `eprogressing/moon-gbnf` (`v0.3.0`) on `mooncakes.io`.

---

## 1. Pre-Release Local Verification Checklist

Run every check below from the repository root with `moonc >= 1.0.0-rc3` before packaging or publishing:

1. **Toolchain, Formatting, Strict Static Check & `.mbti` Parity (0 warnings, 0 errors, complete `///` docs)**:
   ```bash
   moon version --all
   moon fmt --check
   moon check --target all --warn-list "+missing_doc" --deny-warn
   moon info && git diff --exit-code -- '*.mbti'
   ```
2. **Multi-Target Debug & Release Unit + Executable README Doc Tests (`wasm`, `wasm-gc`, `js`, `native`)**:
   ```bash
   moon test --target all
   moon test --target all --release
   ```
3. **Official JSON-Schema-Test-Suite (Draft 2020-12, 3-Way Validator + Default & Forced-L2 `SchemaDecoder`, 67/67 Files, 2,306/2,306 Assertions) & Full E2E Suite**:
   ```bash
   cd e2e
   moon check --target all --deny-warn
   moon test draft2020_12 --target wasm
   moon test draft2020_12 --target wasm-gc
   moon test draft2020_12 --target native
   moon test draft2020_12 --target js
   moon test core platform scenarios harness --target wasm-gc
   moon test core platform scenarios harness --target native
   moon test core platform scenarios harness --target js
   cd ..
   node e2e/run_e2e.mjs --target native
   ```
4. **JS/ESM Playground Build & 5-Suite Verification (including Mandatory Headless Chromium CDP)**:
   ```bash
   moon build --target js --release
   node web/build.mjs --no-build --stage _build/pages
   node web/verify_playground.mjs --require-browser
   ```
5. **Package Listing & Archive Integrity Verification**:
   - Inspect the exact file list included in the `mooncakes.io` archive (root `.moonignore` excludes `e2e/`, `web/`, `bench/`, `playground_bridge/`, `RELEASE.md`, `_build/`, `.arena/`, etc.):
     ```bash
     moon package --list
     ```
   - Build and integrity-test the `.zip` archive (`_build/publish/eprogressing-moon-gbnf-0.3.0.zip`):
     ```bash
     moon package
     unzip -l _build/publish/eprogressing-moon-gbnf-0.3.0.zip
     unzip -t _build/publish/eprogressing-moon-gbnf-0.3.0.zip
     ```
   - Confirm `moon.mod` version (`0.3.0`), `license = "Apache-2.0"`, `readme = "README.mbt.md"`, `repository`, and `description` are accurate, and no secrets, `.env*`, or build artifacts appear in the archive.
6. **License & Open-Source Attribution Audit**:
   - Confirm [`LICENSE`](LICENSE) (verbatim Apache License 2.0), [`NOTICE`](NOTICE), [`licenses/LICENSE-llama.cpp-MIT.txt`](licenses/LICENSE-llama.cpp-MIT.txt), [`licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt`](licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt), [`licenses/LICENSE-json-schema-spec-BSD3.txt`](licenses/LICENSE-json-schema-spec-BSD3.txt), [`licenses/LICENSE-unicode-v3.txt`](licenses/LICENSE-unicode-v3.txt), [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md), and [`e2e/fixtures/LICENSE_ATTRIBUTIONS.md`](e2e/fixtures/LICENSE_ATTRIBUTIONS.md) are intact and synchronized.

---

## 2. Manual `mooncakes.io` Publish Workflow (Strict Order)

> **Security & Auth Policy**: `mooncakes.io` authentication is strictly interactive and user-only. Never store credentials, API keys, or automated login workarounds in source files, scripts, or CI workflows.

Execute these steps **in strict order**:

1. **Authenticate interactively as the package maintainer**:
   ```bash
   moon login
   ```
2. **Run a dry-run publish check**:
   > Note: Running `moon publish --dry-run` **before** `moon login` fails as expected with exit code `255` (`Registry login is required; run \`moon login\``). Always authenticate with `moon login` first.
   ```bash
   moon publish --dry-run
   ```
3. **Publish to `mooncakes.io`** (only after `--dry-run` succeeds cleanly):
   ```bash
   moon publish
   ```

---

## 3. Post-Publish Verification

- Verify the published module version (`eprogressing/moon-gbnf@0.3.0`) and rendered `README.mbt.md` / API docs on `mooncakes.io`.
- Tag the release commit on GitHub (`git tag v0.3.0 && git push origin v0.3.0`) and confirm GitHub Actions CI & GitHub Pages (`https://eprogressing.github.io/moon-gbnf/`) remain green across all platforms.
