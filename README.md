# moon-gbnf

**纯 MoonBit 实现的 GBNF（GGML BNF）语法编译器与 LLM 结构化受限解码引擎**  
*A pure MoonBit, zero-FFI GBNF grammar compiler, static validator, JSON Schema → GBNF compiler, and incremental constrained decoding engine for LLMs.*

[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

---

## 为什么做 `moon-gbnf`？

在本地大模型推理与 AI Agent 开发中，**结构化输出（Structured Outputs）** 是让 LLM 稳定输出合法 JSON、SQL、函数调用参数或自定义 DSL 的关键技术。由 `llama.cpp` 提出的 **GBNF（GGML BNF）** 已成为开源大模型生态中事实上的语法约束标准。

`moon-gbnf` 使用纯 MoonBit 编写、**零外部 FFI 依赖**，可同时编译至 **Native / WebAssembly (WASM / WASM-GC) / JavaScript** 后端，为 MoonBit AI 生态补齐语法约束与受限解码核心组件。

---

## 核心特性与架构

```text
  JSON Schema ──▶ [JSON Schema Compiler] ──┐
                                           ▼
  GBNF Text   ──▶ [Lexer & Parser] ──▶ [AST & Static Validator]
                                           │
                                           ▼
                                  [Normalized Flat IR]
                                           │
                                           ▼
                       [Incremental Constrained Decoding Engine]
                       ├── accept_codepoint / accept_str (事务式增量校验)
                       ├── allowed_ranges (合法 Unicode 码点区间并集)
                       ├── mask_vocab / allowed_token_ids (词表级 Token 掩码)
                       └── clone (O(1) 尾递归优化 + Beam Search 快照回溯)
```

### 已实现模块

- [x] **词法分析器、AST 与递归下降解析器**（`ast.mbt`, `lexer.mbt`, `parser.mbt`）
  - 支持规则定义 (`::=`)、选择 (`|`)、序列、分组 (`(...)`)、量词 (`*`, `+`, `?`, `{m}`, `{m,}`, `{m,n}`)
  - 支持字符串字面量、字符类 `[a-z]`、否定字符类 `[^...]`、Unicode 转义 (`\xHH`, `\uHHHH`, `\UHHHHHHHH`) 与 `#` 注释
  - 精准行列号诊断错误信息
- [x] **GBNF 规范化格式化打印**（`format.mbt`）：支持最小括号优先级打印与往返一致解析
- [x] **静态语义校验与文法分析**（`validate.mbt`, `analysis.mbt`）
  - 缺失 `root`、重复定义、未定义引用、不可达规则警告
  - 不动点 Nullable 分析、直接/间接左递归检测与零消耗空循环检测
- [x] **Unicode 字符集运算与扁平 IR 编译器**（`charset.mbt`, `ir.mbt`）
  - 区间排序合并、合法 Unicode 标量值补集运算、二分查找
  - 线性可选链与右递归展开，避免指数爆炸与左递归
- [x] **增量受限解码状态机与词表 Token 掩码**（`engine.mbt`, `mask.mbt`）
  - 栈式自动机 + 尾调用优化（长序列恒定栈深）、事务式回滚、`clone()` 状态快照
  - `allowed_ranges()`、`mask_vocab()`、`allowed_token_ids()`（含 EOS 门控）
- [x] **JSON Schema → GBNF 自动编译器**（`json_schema.mbt`）
  - 支持 `object` / `array` / `string` / `number` / `integer` / `boolean` / `null` / `enum` / `const` / `required` / 全可选属性链
  - 支持递归 `$ref`（`#/$defs/...`）、`anyOf` / `oneOf`、联合类型 `type: [...]`、`minLength` / `maxLength`、`minItems` / `maxItems` 及内置 `format`（`date`、`date-time`、`uuid`、`email`）
- [x] **`llama.cpp` 官方标准语法兼容测试与可运行 CLI Demo**（`compat_test.mbt`, `cmd/main.mbt`）

---

## 快速开始

### 环境要求
- [MoonBit 工具链](https://www.moonbitlang.com/download/)

### 运行检查、测试与交互 Demo

```bash
moon check
moon test
moon run cmd
```

### 核心 API 示例

#### 1. 解析、校验并增量解码 GBNF

```moonbit
let gbnf =
  #|root ::= "{\"ok\":" ("true" | "false") "}"

let compiled = @moon-gbnf.compile(gbnf).unwrap()
let state = @moon-gbnf.GrammarState::new(compiled)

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

let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
assert_eq(cg.matches("{\"tool\": \"search\", \"query\": \"moonbit\"}"), true)
assert_eq(cg.matches("{\"tool\": \"delete\", \"query\": \"x\"}"), false)
```

---

## 开源许可与第三方声明（License & Open-Source Attribution）

- **原创代码许可（Apache-2.0）**：`moon-gbnf` 的全部原创 MoonBit 源码与测试代码均基于官方 [Apache License, Version 2.0](LICENSE) 发布（见 [`LICENSE`](LICENSE) 与 [`NOTICE`](NOTICE)）。
- **第三方兼容测试文法（MIT License）**：`compat_test.mbt` 中内嵌/改编的 GBNF 测试文法样例（`json.gbnf`、`arithmetic.gbnf`、`list.gbnf`）衍生自开源项目 [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)（`grammars/` 目录），继续保留其原作者 `The ggml authors` 版权声明（`Copyright (c) 2023-2026 The ggml authors`）及原始 **MIT License** 授权条款。完整的 MIT 许可全文与文件清单请见 [`licenses/LICENSE-llama.cpp-MIT.txt`](licenses/LICENSE-llama.cpp-MIT.txt) 和 [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md)。
