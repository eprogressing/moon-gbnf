# moon-gbnf

**纯 MoonBit 实现的 GBNF（GGML BNF）语法编译器与 LLM 结构化受限解码引擎**  
*A pure MoonBit, zero-FFI GBNF grammar compiler, static validator, JSON Schema → GBNF compiler, and incremental constrained decoding engine for LLMs.*

[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

---

## 为什么做 `moon-gbnf`？

在本地大模型推理与 AI Agent 开发中，**结构化输出（Structured Outputs）** 是让 LLM 稳定输出合法 JSON、SQL、函数调用参数或自定义 DSL 的关键技术。由 `llama.cpp` 提出的 **GBNF（GGML BNF）** 已成为开源大模型生态中事实上的语法约束标准。

`moon-gbnf` 使用纯 MoonBit 编写、**零外部 FFI 依赖**，可同时编译至 **Native / WebAssembly (WASM / WASM-GC) / JavaScript** 后端，为 MoonBit AI 生态补齐语法约束与受限解码基础组件。

---

## 核心特性与架构

```text
  JSON Schema ──▶ [JSON Schema Compiler] ──┐
                                           ▼
  GBNF Text   ──▶ [Lexer & Parser] ──▶ [AST & Static Validator]
                                           │
                                           ▼
                                  [Normalized IR / Rules]
                                           │
                                           ▼
                       [Incremental Constrained Decoding Engine]
                       ├── accept_char / accept_str (增量校验)
                       ├── allowed_chars / token_mask (词表掩码)
                       └── clone / backtrack (快照与 Beam Search)
```

### 开发路线图（2026 年 12 月赛程）

- [x] **Milestone 1：GBNF 词法分析器、AST 与递归下降解析器**
  - 完整支持规则定义 (`::=`)、选择 (`|`)、序列、分组 (`(...)`)、量词 (`*`, `+`, `?`, `{m}`, `{m,}`, `{m,n}`)
  - 支持字符串字面量、字符类 `[a-z]`、否定字符类 `[^...]`、Unicode 转义 (`\xHH`, `\uHHHH`, `\UHHHHHHHH`) 与 `#` 注释
  - 精准行列号诊断错误信息
- [ ] **Milestone 2：静态分析与文法校验器**
  - 缺失 `root` 规则检测、未定义引用检测、重复规则检测
  - 直接/间接左递归检测与无限空循环检测
  - 文法规范化（展开嵌套分组与量词为标准扁平规则 IR）
- [ ] **Milestone 3：增量受限解码状态机（Constrained Decoding Engine）**
  - 字符级/UTF-8 增量推进与合法性判定（兼容 `llama.cpp` 栈式状态机语义）
  - 词表级 Token 掩码生成（可直接接入本地/云端推理采样层）
  - 状态快照与回溯支持
- [ ] **Milestone 4：JSON Schema → GBNF 自动编译器**
  - 支持 `object` / `array` / `string` / `number` / `integer` / `boolean` / `null` / `enum` / `const` / `$ref` / `anyOf` / `oneOf` / `required` / `minLength` / `maxLength` / `minItems` / `maxItems`
- [ ] **Milestone 5：兼容测试套件、CLI 与性能基准**
  - 对齐 `llama.cpp` 官方标准 `.gbnf` 文法库（JSON、Arithmetic、C、List 等）
  - 提供 CLI 校验/模拟工具与性能 Benchmark

---

## 快速开始

### 环境要求
- [MoonBit 工具链](https://www.moonbitlang.com/download/)

### 运行检查与测试

```bash
moon check
moon test
```

### 使用示例

```moonbit
let src =
  #|root   ::= object
  #|object ::= "{" ws pair ("," ws pair)* "}" ws
  #|pair   ::= string ":" ws value
  #|string ::= "\"" [^"\\]* "\"" ws
  #|value  ::= string | number
  #|number ::= [0-9]+ ws
  #|ws     ::= [ \t\n]*

match @moon-gbnf.parse(src) {
  Ok(grammar) => println("Parsed rules: \{grammar.rules.length()}")
  Err(err) => println("Syntax error: \{err}")
}
```

---

## 开源合规与参考来源

- 本项目遵循 [Apache-2.0](LICENSE) 开源协议，全部代码由纯 MoonBit 原创实现。
- GBNF 语法规范参考开源项目 [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp) 的 `grammars/README.md` 规范说明（MIT License）。
