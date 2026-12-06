# moon-gbnf

**纯 MoonBit 实现的 GBNF（GGML BNF）语法编译器、JSON Schema 编译器与 LLM 结构化受限解码引擎**  
*A pure MoonBit 1.0, zero-FFI GBNF grammar compiler, static validator, JSON Schema → GBNF compiler, and incremental constrained decoding engine for LLMs.*

[![CI](https://github.com/eprogressing/moon-gbnf/actions/workflows/ci.yml/badge.svg)](https://github.com/eprogressing/moon-gbnf/actions/workflows/ci.yml)
[![mooncakes.io](https://img.shields.io/badge/mooncakes.io-eprogressing%2Fmoon--gbnf-purple.svg)](https://mooncakes.io/docs/eprogressing/moon-gbnf)
[![Playground](https://img.shields.io/badge/Playground-Live%20Demo-brightgreen.svg)](https://eprogressing.github.io/moon-gbnf/)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

- **Online Playground**: <https://eprogressing.github.io/moon-gbnf/>
- **mooncakes.io Package**: <https://mooncakes.io/docs/eprogressing/moon-gbnf> (`moon add eprogressing/moon-gbnf`)
- **Changelog**: [`CHANGELOG.md`](CHANGELOG.md) | **Release Checklist**: [`RELEASE.md`](RELEASE.md)

---

## 为什么做 `moon-gbnf`？

在本地大模型推理与 AI Agent 开发中，**结构化输出（Structured Outputs）** 是让 LLM 稳定输出合法 JSON、SQL、函数调用参数或自定义 DSL 的关键技术。由 `llama.cpp` 提出的 **GBNF（GGML BNF）** 已成为开源大模型生态中事实上的语法约束标准。

`moon-gbnf` 使用纯 MoonBit 1.0 编写、**零外部 FFI 依赖**，可同时编译至 **Native / WebAssembly (WASM / WASM-GC) / JavaScript** 后端，为 MoonBit AI 生态补齐语法约束与受限解码核心组件。

---

## 在线 Playground（GitHub Pages）

- **在线地址**：<https://eprogressing.github.io/moon-gbnf/>
- **技术架构**：基于零 FFI 的 MoonBit ESM 外设桥接包（`playground_bridge/`）与纯静态 Web 应用（`web/`），通过 `.github/workflows/pages.yml` 自动部署到 GitHub Pages。
- **双栏实时交互**：
  - **左侧面板（Grammar / JSON Schema 编译与静态诊断）**：支持 GBNF 与 JSON Schema 实时切换、内置正则 `pattern` / `allOf` / 整数边界 / `additionalProperties` / 错误诊断预设，实时展示语法规则与静态分析报错（高亮左递归 `LeftRecursion`、未定义规则 `UndefinedRule` 及精确 `line:col`）。
  - **右侧面板（逐字符受限解码与词表 Token 掩码）**：支持逐字符推进（`Step +1 char`）、实时显示合法前缀长度、下一合法字符区间（`allowed_ranges`）以及词表 Token 掩码（含 `<eos>` 门控）。
- **本地构建与预览**：
  ```bash
  moon build --target js --release && node web/build.mjs --stage _build/pages
  node web/verify_playground.mjs
  ```

---

## 核心特性与架构

```text
  JSON Schema ──▶ [JSON Schema + Regex Compiler] ──┐
                                                   ▼
  GBNF Text   ──▶ [Lexer & Parser] ──────────▶ [AST & Static Validator]
                                                   │
                                                   ▼
                                          [Normalized Flat IR]
                                                   │
                                                   ▼
                        [Incremental Constrained Decoding Engine]
                        ├── accept_codepoint / accept_str (事务式增量校验)
                        ├── allowed_ranges (合法 Unicode 码点区间并集)
                        ├── mask_vocab / allowed_token_ids (128-entry ASCII 位图 + 前缀缓存)
                        └── clone (O(1) 尾递归优化 + Beam Search 快照回溯)
```

### 已实现模块

- [x] **词法分析器、AST 与递归下降解析器**（`ast.mbt`, `lexer.mbt`, `parser.mbt`）
  - 支持规则定义 (`::=`)、选择 (`|`)、序列、分组 (`(...)`)、量词 (`*`, `+`, `?`, `{m}`, `{m,}`, `{m,n}`)
  - 支持字符串字面量、字符类 `[a-z]`、否定字符类 `[^...]`、Unicode 转义 (`\xHH`, `\uHHHH`, `\UHHHHHHHH`) 与 `#` 注释
  - 精准行列号诊断错误信息
- [x] **GBNF 规范化格式化打印**（`format.mbt`）：支持最小括号优先级打印与往返一致解析
- [x] **静态语义校验与文法分析**（`validate.mbt`, `analysis.mbt`）
  - 缺失 `root`、重复定义、未定义引用、不可达规则警告、`Grammar::issue_span` 行列号定位
  - 不动点 Nullable 分析、直接/间接左递归检测与零消耗空循环检测
- [x] **Unicode 字符集运算与扁平 IR 编译器**（`charset.mbt`, `ir.mbt`）
  - 区间排序合并、合法 Unicode 标量值补集运算、二分查找
  - 线性可选链与右递归展开，避免指数爆炸与左递归
- [x] **Regex `pattern` → GBNF 编译器**（`regex.mbt`）
  - 支持字面量、转义、`\d`/`\D`/`\w`/`\W`/`\s`/`\S`、`.`、`[...]`/`[^...]`、`^`/`$` 锚点、量词 (`*`/`+`/`?`/`{m,n}`)、分组与选择 (`|`)，以及 RFC 8259 JSON 字符串安全转义
  - 对非上下文无关特性（如反向引用 backreferences、环视 lookarounds）返回显式 `RegexError::UnsupportedFeature` 错误
- [x] **JSON Schema → GBNF 自动编译器（对齐 Draft 2020-12）**（`json_schema.mbt`, `json_schema_oneof.mbt`）
  - 支持 `object` / `array` / `string` / `number` / `integer` / `boolean` / `null` / `enum` / `const` / `required` / 全可选属性链
  - 支持递归 `$ref`（`#/$defs/...`、内部 JSON Pointer）、`allOf` 递归合并与冲突检测、整数 `minimum` / `maximum`（及 `exclusiveMinimum` / `exclusiveMaximum`）、`additionalProperties`（`false` / `true` / schema 对象）、`pattern`、`anyOf`、**严格排他语义 `oneOf`**（有限集 XOR、整数区间 XOR、静态两两互斥证明与重叠 Fail-Closed 拒编）、联合类型 `type: [...]`、`minLength` / `maxLength`、`minItems` / `maxItems` 及内置 `format`（`date`、`date-time`、`uuid`、`email`）
- [x] **大词表优化增量受限解码状态机**（`engine.mbt`, `mask.mbt`）
  - 紧凑非字符串 `StackSet` 去重 + 尾调用优化（长序列恒定栈深）、事务式回滚、`clone()` 状态快照、`reset()` 状态复用
  - 128 项 ASCII 位图 + `VocabStepCache` 状态前缀缓存，面向 32k–128k 词表优化 `mask_vocab()` / `allowed_token_ids()`（含 EOS 门控）
- [x] **跨后端 CLI 工具、基准套件与浏览器桥接**（`cmd/`, `bench/`, `playground_bridge/`, `web/`）
  - 实用纯 MoonBit 零 FFI CLI 子命令（`demo`, `validate`, `schema`, `decode`, `mask`, `bench`, `help`）
  - 32k / 64k / 128k 确定性基准测试套件与全套 `llama.cpp` 标准语法兼容测试（`compat_test.mbt`）

---

## JSON Schema Draft 2020-12 规范对齐与兼容矩阵

`moon-gbnf` 的 JSON Schema 编译器以 **[JSON Schema Draft 2020-12](https://json-schema.org/draft/2020-12/schema)** 作为最终对齐标准版本（同时向后兼容 Draft-07 的 `definitions` 与 Draft-04 的布尔型 `exclusiveMinimum` / `exclusiveMaximum`），并坚持 **Fail-Closed（语义精确优先）** 原则：**凡是无法在纯 GBNF 中无损表达的约束，一律返回明确的 `SchemaError::UnsupportedSchema`，绝不静默降级为更宽松的语法放行非法输出。**

| 关键词 / 特性 | 对齐状态 | 语义说明与边界 |
| :--- | :--- | :--- |
| `type`（单类型与联合类型数组）、`const`、`enum`、布尔 Schema（`true`/`false`） | **完全对齐** | 严格区分 `integer` 与 `number`，`const`/`enum` 按精确 JSON 字面量编译 |
| `properties`、`required`、`additionalProperties`（`true`/`false`/Schema） | **完全对齐（规范键序）** | 支持必填+可选组合、全可选无悬空逗号链，以及排除已声明键前缀树（Trie）的 `additionalProperties`；与 `llama.cpp` `json-schema-to-grammar` 一致，对象属性按 Schema 声明顺序生成以保证采样无歧义 |
| `items`、`minItems`、`maxItems` | **完全对齐** | 展开为精确线性重复边界 |
| `minLength`、`maxLength`、`pattern`、`format`（`date`/`date-time`/`uuid`/`email`） | **精确子集 + Fail-Closed** | `pattern` 支持核心正则/CFG 特性；对反向引用、环视等非 CFG 特性显式报 `RegexError::UnsupportedFeature` |
| `minimum`、`maximum`、`exclusiveMinimum`、`exclusiveMaximum` | **整数精确对齐 + Fail-Closed** | 支持 64 位整数任意闭/开/半开区间（含负数与无界端）；浮点 `number` 范围、无类型数值边界或矛盾区间显式报 `UnsupportedSchema` |
| `$defs` / `definitions` + 内部 JSON Pointer `$ref`（含递归引用） | **完全对齐** | 支持递归树/链表 Schema；外部远程 `$ref` 与 `$dynamicRef` 显式报错 |
| `allOf`、`anyOf` | **精确合并 + Fail-Closed** | `allOf` 支持递归交集合并与冲突检测；`anyOf` 编译为并集（若带同级约束显式报错，不静默丢弃同级条件） |
| **`oneOf`（严格排他 / 仅命中 1 个分支）** | **严格排他 + Fail-Closed** | **绝不降级为普通并集**：① 全有限集分支做精确 XOR 过滤；② 纯整数区间分支做精确分段计数（仅保留覆盖数 = 1 的区间）；③ 通用分支做静态两两互斥证明（类型掩码、有限值排除、区间不交、共同必填判别字段 `discriminator`、`required` 与 `additionalProperties: false` 互斥）；无法证明互斥的重叠分支或含同级约束直接报 `UnsupportedSchema` 拒编 |
| `not`、`if`/`then`/`else`、`dependentRequired`、`uniqueItems: true`、`multipleOf`、`prefixItems`、`contains`、`minProperties`/`maxProperties`、`patternProperties`、`propertyNames`、`unevaluatedProperties`/`unevaluatedItems` | **显式 Fail-Closed 拒编** | 编译器在遇到上述任意关键词时直接返回 `SchemaError::UnsupportedSchema`，绝不静默放行 |

---

## 快速开始

### 环境要求
- [MoonBit 工具链](https://www.moonbitlang.com/download/)（已在 `moon 0.1.20261126` / MoonBit 1.0 验证）
- Node.js 22+（仅用于本地构建预览 Playground 与运行 E2E 检查）

### 运行检查与多后端测试

```bash
moon fmt --check
moon check --target all --warn-list "+missing_doc" --deny-warn
moon test --target wasm-gc
moon test --target native
moon test --target js
```

### CLI 实用子命令（`cmd/`）

因核心与 CLI 均保持**零 FFI 跨后端**设计（统一支持 `wasm-gc` / `native` / `js`），所有子命令直接接收内联文法/Schema 字符串，或通过 shell 命令替换读取文件（例如 `"$(cat grammar.gbnf)"`）：

```bash
# 1. 默认交互 Demo（与 demo 子命令等价）
moon run cmd
moon run cmd -- demo

# 2. 查看帮助
moon run cmd -- --help

# 3. 静态校验并编译 GBNF（含 LeftRecursion / UndefinedRule 行列号诊断）
moon run cmd -- validate 'root ::= "ok" ("!" | "?")'
moon run cmd -- validate "$(cat grammar.gbnf)"

# 4. 将 JSON Schema 编译为原始 GBNF 文本
moon run cmd -- schema '{"type":"object","properties":{"code":{"type":"string","pattern":"^[A-Z]{2}$"},"n":{"type":"integer","minimum":1,"maximum":9}},"required":["code","n"],"additionalProperties":false}'

# 5. 增量解码校验（支持以 "-" 开头的输入参数及 --schema 模式）
moon run cmd -- decode 'root ::= "-" [0-9]+' "-1"
moon run cmd -- decode --schema '{"type":"integer","minimum":1,"maximum":9}' "7"

# 6. 词表级 Token 掩码与下一合法字符区间查询
moon run cmd -- mask 'root ::= "ab"' "a" '["<eos>","a","b"]' --eos 0

# 7. 运行纯 MoonBit 32k / 64k / 128k 基准测试
moon run cmd -- bench
```

### 核心 API 示例

#### 1. 解析、校验并增量解码 GBNF

```moonbit
let gbnf =
  #|root ::= "{\"ok\":" ("true" | "false") "}"

let compiled = @moon_gbnf.compile(gbnf).unwrap()
let state = @moon_gbnf.GrammarState::new(compiled)

let vocab = ["<eos>", "{\"ok\":", "true", "false", "null", "}"]
let allowed = state.allowed_token_ids(vocab, eos_token_id=0) // [1]
```

#### 2. 直接从 JSON Schema 编译受限解码器

```moonbit
let schema =
  #|{
  #|  "type": "object",
  #|  "properties": {
  #|    "tool": { "enum": ["search", "calc"] },
  #|    "query": { "type": "string", "minLength": 1 }
  #|  },
  #|  "required": ["tool", "query"]
  #|}

let cg = @moon_gbnf.compile_json_schema(schema).unwrap()
assert_eq(cg.matches("{\"tool\": \"search\", \"query\": \"moonbit\"}"), true)
assert_eq(cg.matches("{\"tool\": \"delete\", \"query\": \"x\"}"), false)
```

---

## Benchmarks

All benchmarks run in pure MoonBit (`zero FFI`) with deterministic BPE-style vocabularies (`32,768`, `65,536`, and `128,000` tokens covering ASCII single bytes, JSON punctuation/escapes, whitespace runs, keywords, numeric fragments, shared-prefix subwords, and multi-byte UTF-8 CJK/accented/emoji tokens).

- **Environment**: `Apple M4 / macOS 26.3.1 (arm64)`, `moon 0.1.20261126 (ccd306a 2026-11-26)`, `--target native --release`
- **Reproduce**:
  ```bash
  moon run bench --target native --release
  moon bench --target native --release
  ```

### Summary across 32k / 64k / 128k Vocabularies

| Vocabulary Scale | Compile (`compile` / `compile_json_schema`) | Step Validation (`accept_char` / `accept_str`) | `mask_vocab` Latency (JSON Schema `{`) | `mask_vocab` Throughput (tok/s) |
|---|---:|---:|---:|---:|
| `32,768 (32k)` | 0.06 ms / 0.29 ms | 1.85 µs / 3.46 µs | 0.38 ms | 87,251,378 tok/s |
| `65,536 (64k)` | 0.06 ms / 0.29 ms | 1.85 µs / 3.46 µs | 0.88 ms | 74,291,783 tok/s |
| `128,000 (128k)` | 0.06 ms / 0.29 ms | 1.85 µs / 3.46 µs | 1.68 ms | 76,372,357 tok/s |

### Compilation & Incremental Stepping

| Operation | Workload | Mean Latency |
|---|---|---:|
| `compile` | Arithmetic GBNF | 0.04 ms |
| `compile` | JSON GBNF | 0.06 ms |
| `compile` | C-like GBNF | 0.08 ms |
| `compile_json_schema` | Nested Schema (`$ref` + `allOf` + `pattern` + bounds + `additionalProperties`) | 0.29 ms |
| `accept_char` (per char) | JSON GBNF (69 chars) | 1.85 µs/step |
| `accept_char` (per char) | Nested JSON Schema (75 chars) | 0.60 µs/step |
| `accept_str` (per token) | Nested JSON Schema (12 tokens) | 3.46 µs/step |

### Large-Vocabulary `mask_vocab` (32k / 64k / 128k)

| Grammar & Decoder State | 32,768 tokens (ms/step \| tok/s) | 65,536 tokens (ms/step \| tok/s) | 128,000 tokens (ms/step \| tok/s) |
|---|---:|---:|---:|
| JSON Schema (initial `{`) | 0.38 ms \| 87,251,378 tok/s | 0.88 ms \| 74,291,783 tok/s | 1.68 ms \| 76,372,357 tok/s |
| JSON Schema (mid-value `pattern`) | 0.21 ms \| 157,751,429 tok/s | 0.50 ms \| 130,286,884 tok/s | 1.66 ms \| 76,940,428 tok/s |
| JSON GBNF (initial `{`) | 0.49 ms \| 66,203,640 tok/s | 1.03 ms \| 63,870,542 tok/s | 3.95 ms \| 32,445,933 tok/s |
| JSON GBNF (mid-value `{"key": `) | 2.93 ms \| 11,182,879 tok/s | 5.26 ms \| 12,455,989 tok/s | 9.77 ms \| 13,096,947 tok/s |
| C-like GBNF (mid-body `{ `) | 3.86 ms \| 8,484,536 tok/s | 10.83 ms \| 6,048,704 tok/s | 16.49 ms \| 7,760,048 tok/s |

---

## 打包与发布（`mooncakes.io`）

使用 `moon package --list` 可验证可发布压缩包的纯洁性（`e2e/` 与 `web/` 通过 `.moonignore` 排除）：

```bash
moon package --list
moon package
```

完整的本地预检步骤与人工交互式 `mooncakes.io` 发布清单（严格按 `moon login` → `moon publish --dry-run` → `moon publish` 顺序执行）请参见 [`RELEASE.md`](RELEASE.md)。

---

## 开源许可与第三方声明（License & Open-Source Attribution）

- **原创代码许可（Apache-2.0）**：`moon-gbnf` 的全部原创 MoonBit 源码、CLI、基准测试、Playground 及原创测试代码均基于官方 [Apache License, Version 2.0](LICENSE) 发布（见 [`LICENSE`](LICENSE) 与 [`NOTICE`](NOTICE)）。
- **第三方兼容测试文法（MIT License）**：`compat_test.mbt` 及 `e2e/fixtures/*.gbnf`（含 `e2e/fixtures/LICENSE_ATTRIBUTIONS.md` 所列测试夹具）中内嵌/改编的 8 套标准 GBNF 测试文法样例（`json.gbnf`、`arithmetic.gbnf`、`list.gbnf`、`c.gbnf`、`chess.gbnf`、`english.gbnf`、`japanese.gbnf`、`json_arr.gbnf`）衍生自开源项目 [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)（`grammars/` 目录），继续保留其原作者 `The ggml authors` 版权声明（`Copyright (c) 2023-2026 The ggml authors`）及原始 **MIT License** 授权条款。完整的 MIT 许可全文与文件清单请见 [`licenses/LICENSE-llama.cpp-MIT.txt`](licenses/LICENSE-llama.cpp-MIT.txt) 和 [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md)。
