# moon-gbnf

**纯 MoonBit 实现的 GBNF（GGML BNF）语法编译器、完整 JSON Schema Draft 2020-12 校验器与双层 LLM 结构化受限解码引擎**  
*A pure MoonBit 1.0, zero-FFI GBNF grammar compiler, full JSON Schema Draft 2020-12 validator, and unified dual-layer constrained decoding engine for LLMs.*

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
  - **左侧面板（Grammar / JSON Schema 编译与静态诊断）**：支持 GBNF 与 JSON Schema 实时切换、实时展示 **Layer 1 · Pure GBNF** / **Layer 2 · Stateful Draft 2020-12** 层级徽章与静态分析报错（高亮左递归 `LeftRecursion`、未定义规则 `UndefinedRule` 及精确 `line:col`），内置 Layer 1 与 Layer 2 典型预置案例（重叠 `oneOf`、`uniqueItems` + `multipleOf`、`if/then/else` + `unevaluatedProperties`）。
  - **右侧面板（逐字符受限解码与词表 Token 掩码）**：支持逐字符推进（`Step +1 char`）、实时显示合法前缀长度、下一合法字符区间（`allowed_ranges`）、Layer 2 中途语义剪枝诊断以及词表 Token 掩码（含严格 `<eos>` 门控）。
- **本地构建与预览**：
  ```bash
  moon build --target js --release && node web/build.mjs --stage _build/pages
  node web/verify_playground.mjs
  ```

---

## 核心特性与架构

```text
  JSON Schema ──▶ [SchemaDecoder::new() 双层自动路由]
                    ├── Layer 1 (PureGbnf):    [JSON Schema + Regex → GBNF] ──▶ [GrammarState + 128k VocabStepCache]
                    └── Layer 2 (StatefulL2):  [静态域 GBNF 过近似] + [IncJsonState 增量解析 & 中途语义剪枝]
                                               + [Draft202012Validator (完整 Draft 2020-12 & <eos> 严格门控)]
  GBNF Text   ──▶ [Lexer & Parser] ──────────▶ [AST & Static Validator] ──▶ [Normalized Flat IR] ──▶ [GrammarState]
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
- [x] **Layer 2 完整 JSON Schema Draft 2020-12 校验器与基础引擎**（`decimal.mbt`, `ecma_regex.mbt`, `draft2020_format.mbt`, `draft2020_uri.mbt`, `draft2020_validator.mbt`）
  - 纯 MoonBit 任意精度十进制 `DecNum`（无浮点误差，支持 `bignum`、`1e309` 溢出、`multipleOf: 0.0001`）、零 FFI ECMA-262 Unicode 正则引擎（支持非 BMP、前后瞻、反向引用、Unicode 属性类）、19 种严格 RFC `format` 校验（含闰年历法、UTC 闰秒、Punycode/IDNA2008、RFC 6570）
  - RFC 3986 URI 解析、JSON Pointer、嵌套 `$id` / `$anchor` / `$dynamicAnchor` 动态作用域栈（含 §8.2.3.2 bookend 规则）与 9 份离线内置 Draft 2020-12 标准元 Schema
  - 完整 Core + Applicator + Validation + Unevaluated（精确注解传播与失败分支丢弃），**100% 离线通过官方 `JSON-Schema-Test-Suite (draft2020-12)` 全量 67 文件 / 493 组 / 2,306 条断言（`wasm-gc`/`native`/`js` 三后端全绿）**
- [x] **统一双层受限解码器 `SchemaDecoder`**（`inc_json.mbt`, `schema_decoder.mbt`）
  - 自动路由：纯 CFG 子集直通 Layer 1 `PureGbnf`（享 128k 词表 1.68 ms/step 加速）；遇到非 CFG / 注解依赖 / 远程 `$ref` / 严格 `format_assertion` 或 `--layer2` 时自动切换 Layer 2 `StatefulLayer2`
  - 静态域 GBNF 过近似 + 可克隆增量 JSON 解析器 `IncJsonState` + 键名/属性值/数组元素/容器闭合边界即时语义剪枝 + `<eos>` 严格门控（零违规放行）
- [x] **跨后端 CLI 工具、基准套件与浏览器桥接**（`cmd/`, `bench/`, `playground_bridge/`, `web/`）
  - 实用纯 MoonBit 零 FFI CLI 子命令（`demo`, `validate`, `schema`, `validate-json`, `decode`, `mask`, `bench`, `help`），`decode`/`mask --schema` 支持双层自动路由、`--layer2` 与 `--format-assertion`
  - 32k / 64k / 128k 确定性基准测试套件、`llama.cpp` 标准语法兼容测试（`compat_test.mbt`）与官方 Draft 2020-12 零 FFI E2E 测试包（`e2e/draft2020_12/`）

---

## JSON Schema Draft 2020-12 完整标准终点、组合约束语义与输入输出案例

### 完整标准终点（`v0.2.0` 双层无损架构已全面落地）

`moon-gbnf` 完整对齐 **[JSON Schema Draft 2020-12](https://json-schema.org/draft/2020-12/schema)（Core + Applicator + Validation + Unevaluated 全部必选语义）**，并已 **100% 离线零 FFI 通过官方 `JSON-Schema-Test-Suite (draft2020-12)`**（`wasm-gc` / `native` / `js` 三后端全绿）：

| 官方测试集分组（`e2e/draft2020_12/`） | 测试文件数 | 测试组数 | 断言总数 | `wasm-gc` | `native` | `js` |
|---|---:|---:|---:|:---:|:---:|:---:|
| **Required（Core / Applicator / Validation / Unevaluated）** | 39 | 386 | 1,210 | **100%** | **100%** | **100%** |
| **Format（Annotation + 全部 19 种 Strict Assertion）** | 20 | 61 | 943 | **100%** | **100%** | **100%** |
| **Core Optional（`bignum`, `float-overflow`, `non-bmp-regex`, `ecmascript-regex`, `format-assertion`, `dynamicRef`, `format-time`, `format-regex`）** | 8 | 46 | 153 | **100%** | **100%** | **100%** |
| **合计（Official Draft 2020-12 Suite）** | **67** | **493** | **2,306** | **67/67** | **67/67** | **67/67** |

双层无损架构分工明确且保持 **100% 向后兼容**：

1. **Layer 1 — 纯 GBNF 上下文无关编译层（`compile_json_schema` / `json_schema_to_gbnf`，严格 Fail-Closed）**：将所有上下文无关可无损表达的 Draft 2020-12 约束直接编译为纯 GBNF 状态机与 128k 词表 Token 掩码；遇到超出纯 CFG 无损表达范围的关键词与组合一律显式返回 `SchemaError::UnsupportedSchema`（绝不静默丢弃或降级放行）。
2. **Layer 2 — 完整 Draft 2020-12 语义校验与统一双层有状态解码层（`Draft202012Validator` / `validate_draft2020_12` / `SchemaDecoder`，`v0.2.0` 已落地）**：完整覆盖全部非 CFG 与跨分支注解依赖的 Draft 2020-12 必选行为（对象任意键序、`prefixItems`、`contains`/`minContains`/`maxContains`、`uniqueItems`、`minProperties`/`maxProperties`、`patternProperties`、`propertyNames`、`dependentRequired`/`dependentSchemas`、`unevaluatedProperties`/`unevaluatedItems`、任意精度浮点范围与 `multipleOf`、19 种严格 `format` 历法/闰秒/IDNA2008、完整 ECMA-262 正则与 Unicode 代理对码点长度、以及通用 `not`/`if-then-else`/任意重叠 `oneOf`/`$dynamicRef`）。调用 `SchemaDecoder::new(schema)` 时自动优先路由 Layer 1，并在需要时无感升级至 Layer 2 有状态增量剪枝与 `<eos>` 严格门控。

### 组合约束实际语义与双层支持矩阵

| 关键词 / 特性 | Layer 1（`compile_json_schema` 纯 GBNF） | Layer 2（`Draft202012Validator` & `SchemaDecoder`） | 实际语义说明 |
| :--- | :--- | :--- | :--- |
| `type`（单类型与联合类型）、`const`、`enum`、布尔 Schema | **已实现（精确对齐）** | **100% 完整对齐** | 严格区分 `integer` 与 `number`（Layer 2 中 `1.0`、`1e2` 等按 Draft 2020-12 视为 `integer`）；`const`/`enum` 采用精确结构与十进制数值等价 |
| **`$defs` + `$ref` + `$dynamicRef` / `$dynamicAnchor` + `$id` + `$vocabulary`** | **已实现（本地 `$ref`+同级合取）** | **100% 完整对齐（含动态作用域与外部 `remotes`）** | **`$ref` 绝不丢弃同级关键字**；Layer 2 完整实现 RFC 3986 URI 解析、嵌套 `$id` 资源边界、§8.2.3.2 `$dynamicRef` bookend 动态作用域栈与 9 份离线标准元 Schema |
| **`allOf` / `anyOf` / `oneOf` / `not` / `if`-`then`-`else`** | **已实现（`allOf`/`anyOf`/严格 XOR `oneOf`，其余 Fail-Closed）** | **100% 完整对齐（任意重叠精确计数与注解隔离）** | `oneOf` 严格要求恰命中 1 个分支；失败分支与 `not` 内部注解严格丢弃，不向 `unevaluated*` 泄漏 |
| `properties`、`patternProperties`、`additionalProperties`、`propertyNames`、`required`、`minProperties`/`maxProperties`、`dependentRequired`/`dependentSchemas`、`unevaluatedProperties` | **已实现（声明键序基础子集，其余 Fail-Closed）** | **100% 完整对齐（支持任意键序 + 键名闭合即时剪枝）** | Layer 1 按声明键序生成高效无歧义 GBNF；Layer 2 支持任意键序，在键名闭合时即时剪枝重复键、`maxProperties`、`propertyNames` 与 `additionalProperties: false`，在对象闭合时校验 `dependentRequired`/`unevaluatedProperties` |
| `prefixItems`、`items`、`contains`/`minContains`/`maxContains`、`minItems`/`maxItems`、`uniqueItems`、`unevaluatedItems` | **已实现（`items`/`minItems`/`maxItems`，其余 Fail-Closed）** | **100% 完整对齐（含 `uniqueItems` 与 `maxItems` 实时剪枝）** | Layer 2 在数组元素闭合时即时拦截 `uniqueItems` 重复元素（含 `1 == 1.0`）、`maxItems` 与 `maxContains` 越界，并严格传递 `contains` 注解给 `unevaluatedItems` |
| **`format` 与 `minLength`/`maxLength`/`pattern` 组合** | **已实现（无损边界 + Fail-Closed）** | **100% 完整对齐（19 种严格 `format` + ECMA-262 正则 + 代理对码点长度）** | Layer 1 绝不静默丢弃长度约束（`date`/`uuid`/`date-time` 无损定长或精确展开，`email`+长度 Fail-Closed）；Layer 2 完整支持闰年历法、UTC 闰秒、IDNA2008、非 BMP 正则、UTF-16 代理对单码点长度及任意格式与长度交集 |
| 任意精度 `number` / `integer` 边界与 `multipleOf` | **已实现（64 位整数边界，浮点与 `multipleOf` Fail-Closed）** | **100% 完整对齐（`DecNum` 任意精度零误差）** | Layer 2 基于 `BigInt` 任意精度十进制实现 `multipleOf`（含 `0.0001`、`1e308`、`1e309`）与 `bignum` 精确比较，零 IEEE-754 精度丢失 |

> **Layer 1 纯 CFG 边界不变性保证**：`v0.2.0` 保持 `compile_json_schema` 与 `json_schema_to_gbnf` 100% 向后兼容与严格 Fail-Closed；需完整 Draft 2020-12 能力（任意键序、非 CFG 关键词、严格历法 `format_assertion`、远程 `$ref`）时直接使用统一入口 `SchemaDecoder::new` 或 `Draft202012Validator::new`。

### 实测输入输出案例（均由 `moon test` 直接断言验证）

1. **`format` + 长度约束组合（无损编译、词表掩码与 Fail-Closed 拒编）**：
   - **案例 1a — `date-time` + `maxLength: 20`（精确无损 + Token 掩码拦截超长后缀）**：
     - 输入 Schema：`{"type":"object","properties":{"ts":{"type":"string","format":"date-time","maxLength":20}},"required":["ts"],"additionalProperties":false}`
     - 完整匹配校验：`matches("{\"ts\": \"2026-12-09T19:10:33Z\"}") == true`（长度 20）；**`matches("{\"ts\": \"2026-12-09T19:10:33+08:00\"}") == false`**（长度 25）、**`matches("{\"ts\": \"2026-12-09T19:10:33.1Z\"}") == false`**（长度 22）。
     - 词表掩码实测（词表 `["<eos>", "{\"ts\": \"2026-12-09T19:10:33", "Z\"", "+08:00\"", ".123Z\"", "}"]`）：接收前缀 `"{\"ts\": \"2026-12-09T19:10:33"` 后，`allowed_token_ids` → **`[2]`**（仅放行 `"Z\""`，直接屏蔽超长 `"+08:00\""` 与 `".123Z\""`）；接收 `"Z\"}"` 后 `is_complete() == true`，仅放行 `[0]`（`<eos>`）。
   - **案例 1b — `date-time` 精确长度 `[25, 25]` 与不可满足 `[21, 21]`**：
     - 输入 Schema：`{"type":"string","format":"date-time","minLength":25,"maxLength":25}` → `matches("\"2026-12-09T19:10:33+08:00\"") == true`、`matches("\"2026-12-09T19:10:33.1234Z\"") == true`；`matches("\"2026-12-09T19:10:33Z\"") == false`、`matches("\"2026-12-09T19:10:33.1+08:00\"") == false`。
     - 输入 Schema：`{"type":"string","format":"date-time","minLength":21,"maxLength":21}`（RFC 3339 不存在长度 21）→ 返回 `Err(UnsupportedSchema("unsatisfiable: format 'date-time' has no valid value matching minLength/maxLength"))`。
   - **案例 1c — `date`/`uuid` 定长校验与 `email` + 长度 Fail-Closed（含 `$ref`/`allOf`）**：
     - `{"type":"string","format":"date","minLength":10,"maxLength":10}` → 编译通过且精确匹配 10 位日期；`{"type":"string","format":"date","minLength":11}` 或 `maxLength: 9` → `Err(UnsupportedSchema(...))`。
     - `{"type":"string","format":"email","maxLength":12}`、`{"$defs":{"Email":{"type":"string","format":"email"}},"$ref":"#/$defs/Email","maxLength":12}`、`{"allOf":[{"type":"string","format":"email"},{"maxLength":12}]}` → 均显式返回 **`Err(UnsupportedSchema("combining 'format' 'email' with 'minLength'/'maxLength' cannot be compiled losslessly to pure GBNF (fail-closed)"))`**，绝不静默放行超长邮箱。
     - 有限枚举 `{"type":"string","format":"email","maxLength":10,"enum":["a@b.co","alice@example.com"]}` → 精确过滤为仅接受 `"a@b.co"`，拒绝 `"alice@example.com"`。
2. **`$ref` + 同级约束合取（不再丢弃同级关键字）**：
   - 输入 Schema：`{"$defs":{"PositiveInt":{"type":"integer","minimum":1}},"$ref":"#/$defs/PositiveInt","maximum":10}`
   - 编译并校验输出：`matches("1") == true`、`matches("7") == true`、`matches("10") == true`；**`matches("0") == false`**、**`matches("11") == false`**、**`matches("\"7\"") == false`**。
   - 若同级含未支持约束（如 `"multipleOf": 2`）或冲突区间（`"maximum": 0`），`compile_json_schema` 返回 `Err(UnsupportedSchema(...))`。
3. **对象 `$ref` + 同级 `required` / `properties` 合取**：
   - 输入 Schema：`{"$defs":{"UserBase":{"type":"object","properties":{"name":{"type":"string","minLength":1}}}},"$ref":"#/$defs/UserBase","properties":{"role":{"enum":["admin","member"]}},"required":["name","role"]}`
   - 校验输出：`matches("{\"name\": \"alice\", \"role\": \"admin\"}") == true`；**`matches("{}") == false`**、**`matches("{\"name\": \"alice\"}") == false`**、**`matches("{\"name\": \"alice\", \"role\": \"guest\"}") == false`**。
4. **`oneOf` 严格排他（XOR）语义（含 `$ref`+同级分支）**：
   - 输入 Schema：`{"$defs":{"PositiveInt":{"type":"integer","minimum":1}},"oneOf":[{"$ref":"#/$defs/PositiveInt","maximum":10},{"type":"integer","minimum":5,"maximum":15}]}`
   - 校验输出：仅命中左分支 `matches("3") == true`，仅命中右分支 `matches("12") == true`；**重叠区 `[5,10]` 命中两分支故 `matches("7") == false`**，越界 `matches("16") == false`。
   - 若两个开放对象分支存在重叠可能（如 `required: ["a"]` 与 `required: ["b"]` 且未设 `additionalProperties: false`），`compile_json_schema` 拒绝降级为并集，直接返回 `Err(UnsupportedSchema("oneOf branches 0 and 1 may overlap ..."))`。
5. **词表级受限解码 Token 掩码输出（Layer 1）**：
   - 输入 Schema：`{"type":"object","properties":{"code":{"type":"string","pattern":"^[A-Z]{2}[0-9]$"},"count":{"type":"integer","minimum":1,"maximum":12}},"required":["code","count"],"additionalProperties":false}`
   - 词表 `["<eos>", "{\"code\": \"", "AZ9", "az9", "\", \"count\": ", "12", "13", "}"]`：
     - 初始状态 `allowed_token_ids` → **`[1]`**；
     - 输入 `"{\"code\": \""` 后 → **`[2]`**（非法小写 `"az9"` 被掩码屏蔽）；
     - 输入 `"AZ9\", \"count\": "` 后 → **`[5]`**（越界 `"13"` 被掩码屏蔽）；
     - 输入 `"12}"` 后 `is_complete() == true`，`allowed_token_ids` → **`[0]`**（仅放行 `<eos>`）。
6. **Layer 2 统一双层 `SchemaDecoder` 中途语义剪枝与 `<eos>` 严格门控**：
   - **`uniqueItems: true` 实时去重剪枝**：输入 Schema `{"type":"array","uniqueItems":true}` 自动路由至 `DecoderMode::StatefulLayer2`；接收前缀 `"[1,"` 后，对词表 `["<eos>", "1]", "2]"]` 调用 `allowed_token_ids(vocab, eos_token_id=0)` → **`[2]`**（重复元素 `"1]"` 与未完成 `<eos>` 被即时屏蔽，仅放行 `"2]"`）。
   - **任意重叠 `oneOf` 精确计数 `<eos>` 门控**：输入 Schema `{"oneOf":[{"type":"integer","multipleOf":3},{"type":"integer","multipleOf":5}]}` → `matches("9") == true`、`matches("10") == true`、**`matches("15") == false`**（输入 `"15"` 后 `is_complete() == false`，`<eos>` 严格被掩码屏蔽）。
   - **严格 RFC 3339 历法闰年 `format_assertion=true`**：输入 Schema `{"type":"string","format":"date"}` 配合 `format_assertion=true` → `matches("\"2024-02-29\"") == true`、**`matches("\"2023-02-29\"") == false`**。
   - **任意键序 + `if`/`then`/`else` + `unevaluatedProperties: false`**：支持对象任意键序输入，并在容器闭合阶段精确执行跨分支注解校验。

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
# 运行官方 JSON-Schema-Test-Suite (draft2020-12) 全量零 FFI 测试（67 文件 / 2,306 断言）
cd e2e && moon test draft2020_12 --target wasm-gc && moon test draft2020_12 --target native && moon test draft2020_12 --target js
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

# 4. 将 JSON Schema 编译为原始 GBNF 文本（Layer 1）
moon run cmd -- schema '{"type":"object","properties":{"code":{"type":"string","pattern":"^[A-Z]{2}$"},"n":{"type":"integer","minimum":1,"maximum":9}},"required":["code","n"],"additionalProperties":false}'

# 5. 完整 JSON Schema Draft 2020-12 实例校验（Layer 2，支持 --format-assertion）
moon run cmd -- validate-json '{"type":"array","uniqueItems":true}' '[1,2,3]'
moon run cmd -- validate-json '{"type":"string","format":"date"}' '"2023-02-29"' --format-assertion

# 6. 增量解码校验（--schema 自动双层路由，支持 --layer2 / --format-assertion）
moon run cmd -- decode 'root ::= "-" [0-9]+' "-1"
moon run cmd -- decode --schema '{"type":"array","uniqueItems":true}' '[1,2,3]'
moon run cmd -- decode --schema '{"type":"object","properties":{"a":{"type":"integer"},"b":{"type":"integer"}}}' '{"b":2,"a":1}' --layer2

# 7. 词表级 Token 掩码与下一合法字符区间查询（支持 Layer 2 中途语义剪枝）
moon run cmd -- mask 'root ::= "ab"' "a" '["<eos>","a","b"]' --eos 0
moon run cmd -- mask --schema '{"type":"array","uniqueItems":true}' '[1,' '["<eos>","1]","2]"]'

# 8. 运行纯 MoonBit 32k / 64k / 128k 基准测试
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

#### 2. Layer 1 纯 GBNF JSON Schema 编译（严格 Fail-Closed）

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

#### 3. Layer 2 完整 Draft 2020-12 校验与统一双层 `SchemaDecoder`

```moonbit
// 1. 完整 Draft 2020-12 校验（支持 format_assertion 与外部 remotes）
let res = @moon_gbnf.validate_draft2020_12(
  "{\"type\":\"string\",\"format\":\"date\"}",
  "\"2023-02-29\"",
  format_assertion=true,
).unwrap()
assert_eq(res.valid, false)

// 2. 统一双层受限解码器（纯 CFG 自动走 Layer 1，非 CFG 自动升级 Layer 2）
let dec = @moon_gbnf.SchemaDecoder::new(
  "{\"type\":\"array\",\"uniqueItems\":true}",
).unwrap()
assert_eq(dec.mode(), @moon_gbnf.DecoderMode::StatefulLayer2)
assert_eq(dec.accept_str("[1,"), true)
let allowed = dec.allowed_token_ids(["<eos>", "1]", "2]"], eos_token_id=0) // [2]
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
- **第三方兼容测试文法（`llama.cpp`, MIT License）**：`compat_test.mbt` 及 `e2e/fixtures/*.gbnf`（含 `e2e/fixtures/LICENSE_ATTRIBUTIONS.md` 所列测试夹具）中内嵌/改编的 8 套标准 GBNF 测试文法样例衍生自开源项目 [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)（`grammars/` 目录），保留其原始版权与 **MIT License**（[`licenses/LICENSE-llama.cpp-MIT.txt`](licenses/LICENSE-llama.cpp-MIT.txt)）。
- **第三方 JSON Schema 官方一致性测试集（`JSON-Schema-Test-Suite`, MIT License）**：`e2e/draft2020_12/` 中的 Draft 2020-12 一致性测试数据（`e2e/` 通过 `.moonignore` 不打包进 `mooncakes.io` 库归档）源自 [json-schema-org/JSON-Schema-Test-Suite](https://github.com/json-schema-org/JSON-Schema-Test-Suite)，完整保留其原始 **MIT License** 全文于 [`licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt`](licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt) 并在 [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md) 登记完整文件清单。
