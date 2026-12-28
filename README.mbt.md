# moon-gbnf

**纯 MoonBit 实现的 GBNF（GGML BNF）语法编译器、完整 JSON Schema Draft 2020-12 校验器与双层 LLM 结构化受限解码引擎**  
*A pure MoonBit (`moonc >= 1.0.0-rc3`), zero-FFI GBNF grammar compiler, full JSON Schema Draft 2020-12 validator, and unified dual-layer constrained decoding engine for LLMs.*

[![CI](https://github.com/eprogressing/moon-gbnf/actions/workflows/ci.yml/badge.svg)](https://github.com/eprogressing/moon-gbnf/actions/workflows/ci.yml)
[![mooncakes.io](https://img.shields.io/badge/mooncakes.io-eprogressing%2Fmoon--gbnf-purple.svg)](https://mooncakes.io/docs/eprogressing/moon-gbnf)
[![Playground](https://img.shields.io/badge/Playground-Live%20Demo-brightgreen.svg)](https://eprogressing.github.io/moon-gbnf/)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

- **Online Playground**: <https://eprogressing.github.io/moon-gbnf/>
- **mooncakes.io Package**: <https://mooncakes.io/docs/eprogressing/moon-gbnf> (`moon add eprogressing/moon-gbnf`)
- **Runnable Examples**: [`examples/`](examples/README.md) | **Changelog**: [`CHANGELOG.md`](CHANGELOG.md) | **Release Checklist**: [`RELEASE.md`](https://github.com/eprogressing/moon-gbnf/blob/main/RELEASE.md)

---

## 为什么做 `moon-gbnf`？

在本地大模型推理与 AI Agent 开发中，**结构化输出（Structured Outputs）** 是让 LLM 稳定输出合法 JSON、SQL、函数调用参数或自定义 DSL 的关键技术。由 `llama.cpp` 提出的 **GBNF（GGML BNF）** 已成为开源大模型生态中事实上的语法约束标准。

`moon-gbnf` 使用纯 MoonBit 编写、**零外部 FFI 依赖**，可同时编译至 **Native / WebAssembly (WASM & WASM-GC) / JavaScript** 全后端，为 MoonBit AI 生态补齐语法约束、完整 JSON Schema Draft 2020-12 语义校验与受限解码核心组件。

---

## 安装（Installation）

将库添加到你的 MoonBit 项目：

```bash
moon add eprogressing/moon-gbnf
```

或从源码克隆并本地运行 CLI / 测试：

```bash
git clone https://github.com/eprogressing/moon-gbnf.git
cd moon-gbnf
moon test --target all
moon run cmd
```

---

## 在线 Playground（GitHub Pages）

- **在线地址**：<https://eprogressing.github.io/moon-gbnf/>
- **技术架构**：基于零 FFI 的 MoonBit ESM 桥接包（`playground_bridge/`）与零 CDN 纯静态 Web 应用（`web/`），通过 `.github/workflows/pages.yml` 自动部署到 GitHub Pages。
- **双栏实时交互**：
  - **左侧面板**：GBNF / JSON Schema 实时编译、静态分析报错（左递归 `LeftRecursion`、未定义规则 `UndefinedRule` 及精确 `line:col`）、**Force Layer 2** 与 **Strict Format** 交互开关，以及 Layer 1 / Layer 2 预置案例。
  - **右侧面板**：逐字符推进（`Step +1 char`）、合法前缀与拒绝位置高亮、下一合法字符区间（`allowed_ranges`）、Layer 2 中途语义剪枝诊断、以及词表 Token 掩码与严格 `<eos>` 门控（拒绝态绝不暴露前缀 `<eos>`）。
- **本地构建与 5 套件自动化校验（含强制无头 Chromium CDP）**：
  ```bash
  moon build --target js --release && node web/build.mjs --no-build --stage _build/pages
  node web/verify_playground.mjs --require-browser
  ```

---

## 核心架构与双层语义保证

```text
  JSON Schema ──▶ [SchemaDecoder::new() — 覆盖官方 67 文件 / 2,306 断言的统一双层解码器]
                    ├── Layer 1 (PureGbnf):    可证明纯 CFG 等价子集（或显式 canonical_layer1=true）
                    │                          ──▶ [GrammarState + 128k VocabStepCache]
                    └── Layer 2 (StatefulL2):  [词表感知静态域 GBNF 过近似] + [IncJsonState 增量解析]
                                               + [中途语义剪枝 + Draft202012Validator <eos> 严格门控]
  GBNF Text   ──▶ [Lexer & Parser] ──────────▶ [AST & Static Validator] ──▶ [Flat IR] ──▶ [GrammarState]
```

### 官方 `JSON-Schema-Test-Suite (draft2020-12)` 三路径 × 四后端实测通过

`e2e/draft2020_12/` 在**离线零 FFI** 条件下，对内置的全部 67 个官方 Draft 2020-12 测试文件（493 组、**2,306 条断言**；覆盖 Core/Applicator/Validation/Unevaluated 全部 39 个必选文件、20 个 Format 文件及 8 个核心 Optional 文件，不含已从 Draft 2020-12 移除的旧版 Draft-07 `dependencies-compatibility` 兼容集）同时验证 **全部三条公开执行路径**（独立校验器 `Draft202012Validator`、默认自动路由 `SchemaDecoder::new` + `<eos>` 门控、以及强制 Layer 2 `SchemaDecoder::new(..., force_layer2=true)`）：

| 官方测试集分组（`e2e/draft2020_12/`） | 文件数 | 测试组 | 断言数 | `Draft202012Validator` | 默认 `SchemaDecoder` + `<eos>` | 强制 Layer 2 `SchemaDecoder` |
|---|---:|---:|---:|:---:|:---:|:---:|
| **Required（Core / Applicator / Validation / Unevaluated）** | 39 | 386 | 1,210 | **1,210/1,210** | **1,210/1,210** | **1,210/1,210** |
| **Format（Annotation + 19 种 Strict Assertion）** | 20 | 61 | 943 | **943/943** | **943/943** | **943/943** |
| **Core Optional（`bignum`, `float-overflow`, `non-bmp-regex`, `ecmascript-regex`, `format-assertion`, `dynamicRef`, `format-time`, `format-regex`）** | 8 | 46 | 153 | **153/153** | **153/153** | **153/153** |
| **合计（`wasm` / `wasm-gc` / `native` / `js` 四后端全绿）** | **67** | **493** | **2,306** | **100% (0 误放 / 0 误拒)** | **100% (0 误放 / 0 误拒)** | **100% (0 误放 / 0 误拒)** |

### 关键安全与工程边界（`v0.3.0` 多轮红蓝对抗加固）

- **严格 Fail-Closed 与防绕过**：
  - Layer 1 `additionalProperties` 键排斥 Trie 严格封堵 `\uXXXX`、`\/` 与非 BMP 代理对转义别名（如 `{"\u0061dmin": true}`、`{"\uD83D\uDE00": true}` 无法绕过对应 `properties`）；
  - `allOf` 严格遵循 Draft 2020-12 §10.3.2.3 作用域（每层 `additionalProperties` 仅见其同级 `properties`，可选属性若对应不可满足子 Schema 如 `"a": false` 则从生成规则剔除并保留在排除集合内，避免误丢可满足的 `{}` 分支），`allOf` + `anyOf` 遇到不支持关键字绝不静默丢弃分支；
  - `oneOf` 整数区间 XOR 与有限域判定均采用任意精度 `BigInt`（杜绝 `Int64::MAX` 边界偏差与有符号减法回绕），Layer 1 全部数值边界与常量比较均复用精确 `DecNum`（杜绝 `1.0000000000000001` / `1e-400` 浮点取整误放），Layer 2 `DecNum` 指数使用无界 `BigInt` 无饱和失真；
  - Unicode 标量值对齐 RFC 8259：允许原始 `U+007F`，UTF-16 代理对 `\uD800-\uDBFF\uDC00-\uDFFF` 原子计为 1 个码点并拒绝孤立代理，非 BMP 正则通过 UTF-16 高低代理区间分解支持任意大小区间（无 64 码点上限），正 GBNF 字符类自动排除代理区 `U+D800..U+DFFF`；
  - 统一 RFC 6901 §6 与 RFC 3986 §2.3 百分号解码（支持 `#/$defs/a~1b`、`#%2F$defs%2Fa` 以及百分号编码的 `$anchor`/`$dynamicAnchor` 如 `#%61`）；
  - 完整遵循 Draft 2020-12 §9.3.2 嵌入式 `$id` 方言继承（未声明 `$schema` 的嵌入式 `$id` 子资源自动继承父资源词表配置，静态域与中途剪枝严格受有效词表门控）；
  - 内置 69 张从 Unicode 16.0.0 自动生成的紧凑区间表（覆盖全部 30 个通用类别、关键二元属性及区分 `Script=` 与 `Script_Extensions=` 的脚本属性，未收录属性严格返回 `InvalidRegex` Fail-Closed）与完整的 Unicode 16.0.0 UAX #15 NFC 规范化表（`unicode_nfc_tables.mbt`，在 `hostname` / `idn-hostname` 的 `xn--` A-label 校验中严格执行 RFC 5891 §5.4 NFC 要求）；严格 `date-time` 按 IERS/NIST 官方公告表校对 UTC 闰秒日期，IPv4 按 RFC 2673 拒绝前导零。
- **资源安全与显式上限（防爆栈 / 防指数放大）**：
  - **ECMA-262 与 Layer 1 正则引擎**：ECMA-262 字符类在解析期以 `O(K log K)` 完成区间合并与去重，运行时采用 `O(log K)` 二分查找，超大 `{min,max}` 量词上下界按精确无前导零十进制串比较校验早错；`EAlt` 单原子属性、子表达式含捕获组标记与唯一匹配体判定（多分支上限 `<= 16`）均在编译期一次预计算，`Draft202012Validator` 与 Layer 2 中途 `patternProperties` 统一复用已编译正则缓存并仅按单键转换一次 `Array[Char]`；捕获组存储跨起始位置复用一次分配，无捕获组的 `EAlt`/环视子树零拷贝零恢复，且每次捕获分配、克隆与恢复均按组数计入 `ecma_max_steps = 200_000` 步数预算（连同字符类二分探测、额外属性检查、单字符/固定序列重复、惰性增量续体探测及正向/反向回溯引用 `\1`，并按 `4:1` 折算计入父级校验与中途剪枝预算），辅以全局活跃调用帧上限（`ecma_max_live_frames = 280`）防爆栈；Layer 1 正则编译器与 GBNF 格式化器对锚点消解、嵌套 `RSeq`/`RAlt`/`RRepeat` 编码、`Expr::to_gbnf` 均采用迭代栈实现（缓存桶级可空性、按字符类区间规模与 BMP/非 BMP 十六进制 Trie 节点计步、BMP 十六进制 Trie 使用单调游标切片避免二次扫描、按高代理 `0xD800..0xDBFF` 分组生成非 BMP 代理对转义 Trie 使任意字符类转义分支不超过 `1,025` 条，并以 `O(N)` 合并字面量与小分支去重），同时实施编译复杂度预算（`max_regex_compile_steps = 100_000`）与单节点分支数上限（`max_regex_alt_branches = 4096`）；预算耗尽返回显式 `Draft202012Error::EvaluationLimit` 或 `RegexError::UnsupportedFeature` 并贯穿 `not` / `(?!...)` / `patternProperties`；
  - **Schema 编译与校验上限**：Layer 1 `SchemaCompiler` 保留独立内置规则命名空间（防止用户 `$defs` 覆盖内置规则），严格仅允许标准 Draft 2020-12 有效方言（拒绝 Draft-04/06/07/2019-09 旧版方言、单词表/自定义 `$schema` 方言及通过根 `$id` + `$vocabulary` 覆盖改变有效词表的文档）与无非根嵌入式 `$id` 子资源的文档（含可达内部 `#...`/`#%2F...` `$ref` 目标，与格式/动态作用域/外部引用预扫共用基于解码路径段前缀树 `ShapePtrTrie` 的单遍去重，先解析目标再按需建节点并将全部节点访问与前缀树分配统一计入 `65_536` Fail-Closed 预算），并在根编译入口统一执行一次关键字、嵌套子 Schema 及非 Schema 位置可达内部 `$ref` 目标的形态校验（基于 `ShapePtrTrie` 做到每段常数次期望哈希查表、仅哈希单段键名而非拼接完整 RFC 6901 指针，且所有后代前缀树节点分配均计入 `max_schema_compile_steps = 10_000` 与 `max_schema_compile_depth = 64` 预算，跳过已由根树遍历覆盖的 Schema 位置路径；直接编译、`$ref` 目标与 `allOf`/`maxItems: 0` 路径诊断一致，兼容宽容空 `allOf: []` 与 Draft-04 布尔 `exclusiveMinimum`/`exclusiveMaximum` 扩展）；对 `enum`/`anyOf`/`oneOf` 及 `allOf` 合并后的单规则分支数实施 `max_layer1_union_alts = 2048` 上限，并在编译完成后以按规则组合分支扇出降序排列的保守静态分析与有界见证探针（基于迭代 `O(V + E)` Kosaraju 强连通分量分解、无环联合的首字符不相交分组、入口扇出 `entry_alts`、重叠循环可空前缀对后继变长/定长规则的并发展开、尾随可空扇出、按首字符分桶的非尾递归倍增检测、区分真实 JSON 转义与可打印 BMP/非 BMP/字符类转义、双哈希 64 位非 ASCII Bloom 位掩码、区分边界首字符与中段重复体的顺序感知变长序列乘数 `var_len_span`/`multi_states` 以及变长体回环自递归检测识别高扇出规则，支持分支感知通道追踪与次级 BFS 续跑，在 `can_exceed_cap` 规则下对候选截断、分支上限、探索视界或未消耗多栈前沿 Fail-Closed，安全阈值 `4032 / 4096` 活跃栈）筛查高风险规则（`has_unexpandable_rule`）；同时 `SchemaDecoder` 对显式 `canonical_layer1=true` 在运行期亦提供事务暂存式 `PureGbnf -> StatefulLayer2` 防御回退（失败完全回滚、`reset()` 恢复初始模式、`mask_vocab` 仅对实际溢出的单个 Token 回退）；`json_deep_equal_budgeted`、`json_canonical_key`、`index_subschema`（严格 Fail-Closed 单文档 `65_536` 节点上限、跨文档 `524_288` 总节点上限与 `250_000` 结构相等比较预算，超限返回 `Draft202012Error::EvaluationLimit` 绝不静默截断）与 `IncJsonState` 深度克隆均采用迭代栈完成；`Draft202012Validator` 采用**基于真实注册表构建的精确不动点词表验证循环**（首遍内置 9 份标准元 Schema 标志，未知自定义 `$schema` 从最小 Core-only `(false, false, false)` 起步且 `$defs` 始终优先于非 Core 关键字处理，杜绝非活跃关键字污染嵌入式元 Schema 发现；每遍结束后逐一核对全部被查询的 `$schema`（含带 `$anchor`/`$dynamicAnchor` 片段如 `#d`、`#%64`、`#meta` 或 JSON Pointer 的元 Schema URI）与 `SchemaRegistry::lookup_vocab_flags` 实时资源胜者标志完全一致，未收敛则按精确派生标志重跑，最多 8 遍未收敛即返回 `EvaluationLimit` Fail-Closed；每遍内部先按两阶段冻结快照顺序索引内置元 Schema、显式 `$schema` 远端与根 Schema 并冻结无冲突规范快照 `phase1_eligible`，再经 2a 只读匹配裸远端别名、2b 索引其余独立裸远端，确保索引、JSON Pointer 遍历、`enum` 预索引与运行期词表判定零分歧），将嵌入式 `$id` 子资源存储于父 `SchemaResource` 专属段级前缀树 `embedded_trie`（绝不跨文档改写嵌入槽，杜绝重复/空 `$id` 串扰）、对默认 Draft 2020-12 方言统一按 Validation Appendix A 兼容 `definitions` 且 `$defs` 始终优先、通过不可变 `SchemaResource` 与 `peer_trie` 嵌套子树相等复用实现线性初始化，并无条件对所有规范 URI 与检索别名记录 `seen_dialects_by_uri`，使跨冲突方言的歧义 `$ref`/`$dynamicRef`（含检索别名）严格返回 `InvalidSchema` Fail-Closed；对 `$anchor`/`$dynamicAnchor` 采用惰性 `PtrNode` 存储，并在 `format-assertion` 词表生效时按 Validation §7.2.3 将未知 `format` 作为不可被 `not`/`anyOf`/`oneOf` 吸收的 `InvalidSchema` 错误传播；初始化期仅遍历注册表中无冲突规范资源自身的 `res.schema` 预构建只读大型 `enum` 哈希索引（杜绝跨文档缓存污染，上限 16,384 节点 / 512 表 / 100,000 总项，且在构造指针字符串前严格检查剩余 `500,000` 字符预算），并实施 `draft2020_max_eval_depth = 80` 与 `draft2020_max_eval_steps = 50_000` 上限；
  - **GBNF 解析与解码上限**：GBNF 词法与解析器强制校验重复量词上限（`max_gbnf_quantifier = 10_000`）、Unicode 标量值范围、括号与后缀重复联合嵌套深度上限（`max_parse_depth = 256`），以及 `GrammarState` 活跃栈上限（`max_active_stacks = 4096`，且 `mask_vocab`、`can_accept_codepoint` 与 `accept_str` 在栈上限边界完全一致）；
  - **快照隔离与增量可逆剪枝**：公开 `IncJsonState::new()` 对所有事件负载与 `clone()` / `current_root_json()` 返回基于迭代栈的隔离深拷贝快照；`SchemaDecoder` 内部只读通道采用 `O(1)` 检查点创建与按变更数 `O(k)` 回滚的可逆操作日志（`begin_tx` / `commit_tx` / `rollback_tx`，含显式嵌套事务深度 `tx_depth`）、零克隆事务式 `step_stacks_with` / `step_str_stacks` 与正常字符串体 `O(1)` 恒等快路径，结合支持增量延续（`last_mh_trie_id`；深度 `> 512` 时仍需 `O(depth)` 前缀段比较但实现零额外 Trie 查表）的整数路径前缀树（`PathTrieNode`，严格硬上限 `<= 512` 非根节点并在淘汰时保留活跃祖先链）的 `must_hold` 缓存（命中时按原逻辑开销计费、探针禁用写入、`clone()` 独立深拷贝、`reset()` 清空）、按单键依赖表长度 `O(|deps|)` 基于 `seen_keys` 的 `dependentRequired` 检查、`O(1)` 增量字符串码点计数（含 UTF-16 代理对）、数组帧内可逆增量 `maxContains` / `uniqueItems` 跟踪，以及严格不超限的累计中途子 Schema 剪枝步数上限（`max_layer2_prune_steps = 100_000`，耗尽时安全延后至终态 `RootClosed` 全量校验与 `<eos>` 门控）。
- **透明语义与输入模型说明**：
  - 默认 `SchemaDecoder::new(schema)` 仅对可证明纯 CFG 等价子集走 Layer 1 `PureGbnf`，其余自动使用 Layer 2 `StatefulLayer2`（接受任意键序、转义键、`1.0`/`1e2` 整数、注解态 `format`、嵌入式 `$id` 方言继承等），在全部内置的 67 份官方 Draft 2020-12 测试文件（2,306 条断言）及对抗回归集上与 `Draft202012Validator` 严格一致；需注意 `PureGbnf` 路径纯靠文法状态机推进，不触发 `Draft202012Validator` 的 `50_000` 求值步数上限（如希望纯 CFG Schema 也应用相同求值步数预算，可传入 `force_layer2=true`）；
  - **重复对象键策略（RFC 8259 §4 I-JSON）**：Layer 2 `IncJsonState` 为大模型结构化输出安全有意拒绝重复对象键（如 `{"a":1,"a":2}`），而纯 CFG Layer 1（`true`/`{}`/`compile_json_schema`）与独立 `Draft202012Validator` 不做对象键去重；
  - 当 LLM 仅需输出规范化 JSON（声明键序、标准整数）以获得极致 128k 词表吞吐时，可显式传入 `canonical_layer1=true` 或直接调用 Layer 1 `compile_json_schema(schema)`；
  - `allowed_ranges()` 返回下一合法字符区间（Layer 2 会结合无条件 `type`/`const`/`enum`/`maxItems`/`maxProperties` 做安全首字符收窄），最终语义与完成门控由 `mask_vocab()` / `allowed_token_ids()` / `accept_str()` 统一执行。

---

## 可执行 API 示例（由 `moon test` 直接编译并断言验证）

### 1. 解析、静态校验与 GBNF 增量 Token 掩码

```mbt check
///|
test "readme: compile GBNF and compute constrained token mask" {
  let gbnf =
    #|root ::= "{\"ok\":" ("true" | "false") "}"
  let compiled = @moon-gbnf.compile(gbnf).unwrap()
  let state = @moon-gbnf.GrammarState::new(compiled)

  let vocab = ["<eos>", "{\"ok\":", "true", "false", "null", "}"]
  assert_eq(state.allowed_token_ids(vocab, eos_token_id=0), [1])
  assert_true(state.accept_str("{\"ok\":"))
  assert_eq(state.allowed_token_ids(vocab, eos_token_id=0), [2, 3])
  assert_true(state.accept_str("true}"))
  assert_true(state.is_complete())
  assert_eq(state.allowed_token_ids(vocab, eos_token_id=0), [0])
}
```

### 2. Layer 1 纯 GBNF JSON Schema 编译（严格 Fail-Closed）

```mbt check
///|
test "readme: Layer 1 compile_json_schema for tool calling" {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "tool": { "enum": ["search", "calc"] },
    #|    "query": { "type": "string", "minLength": 1 }
    #|  },
    #|  "required": ["tool", "query"],
    #|  "additionalProperties": false
    #|}
  let cg = @moon-gbnf.compile_json_schema(schema).unwrap()
  assert_true(cg.matches("{\"tool\": \"search\", \"query\": \"moonbit\"}"))
  assert_false(cg.matches("{\"tool\": \"delete\", \"query\": \"x\"}"))
}
```

### 3. Layer 2 完整 Draft 2020-12 校验与统一双层 `SchemaDecoder`

```mbt check
///|
test "readme: Layer 2 Draft 2020-12 validation and mid-stream semantic pruning" {
  // 1. 严格 RFC 3339 历法闰年校验（format_assertion=true）
  let bad_leap = @moon-gbnf.validate_draft2020_12(
    "{\"type\":\"string\",\"format\":\"date\"}",
    "\"2023-02-29\"",
    format_assertion=true,
  ).unwrap()
  assert_false(bad_leap.valid)

  let ok_leap = @moon-gbnf.validate_draft2020_12(
    "{\"type\":\"string\",\"format\":\"date\"}",
    "\"2024-02-29\"",
    format_assertion=true,
  ).unwrap()
  assert_true(ok_leap.valid)

  // 2. 统一双层 SchemaDecoder：uniqueItems + maxItems 中途即时剪枝与 <eos> 门控
  let dec = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"array\",\"items\":{\"type\":\"integer\"},\"uniqueItems\":true,\"maxItems\":2}",
  ).unwrap()
  assert_eq(dec.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec.accept_str("[1,"))
  // 重复元素 `1]` 与未完成 `<eos>` 被即时屏蔽，仅放行 `2]`
  assert_eq(dec.allowed_token_ids(["<eos>", "1]", "2]"], eos_token_id=0), [2])
  assert_true(dec.accept_str("2]"))
  assert_true(dec.is_complete())
  assert_eq(dec.allowed_token_ids(["<eos>", "1]", "2]"], eos_token_id=0), [0])
}
```

---

## 快速开始与 CLI / 示例（`cmd/` & `examples/`）

### 环境要求
- [MoonBit 工具链](https://www.moonbitlang.com/download/)（已在 `moonc v1.0.0-rc3+59b6157b9` / `moon 0.1.20261218` 验证）
- Node.js 22+（仅用于本地构建预览 Playground 与运行 JS E2E 测试套件）

### 全量检查与多后端测试

```bash
moon version --all
moon fmt --check
moon check --target all --warn-list "+missing_doc" --deny-warn
moon test --target all
moon test --target all --release

# 官方 JSON-Schema-Test-Suite (draft2020-12) 三路径全量零 FFI 测试（67 文件 / 2,306 断言 × 4 后端）
cd e2e
moon check --target all --deny-warn
moon test draft2020_12 --target wasm
moon test draft2020_12 --target wasm-gc
moon test draft2020_12 --target native
moon test draft2020_12 --target js
moon test core platform scenarios harness --target native
```

### CLI 与 `examples/` 可运行示例

仓库内置 [`examples/`](examples/README.md) 目录（包含 `examples/grammar.gbnf`、`examples/tool_calling.schema.json`、`examples/draft2020_unique_array.schema.json`、`examples/draft2020_conditional_unevaluated.schema.json`），错误诊断通过 `eprintln` 在 `native` / `js` / `wasm` 后端输出至标准错误流 `stderr`（注：当前 `moonc 1.0.0-rc3` 标准库 `wasm-gc` 的 `eprintln` 会回退输出至 `stdout`）：

```bash
# 1. 默认交互 Demo 与帮助
moon run cmd
moon run cmd -- --help

# 2. 使用 examples/grammar.gbnf 进行静态校验、解码与词表掩码
moon run cmd -- validate "$(cat examples/grammar.gbnf)"
moon run cmd -- decode "$(cat examples/grammar.gbnf)" '{"status":"ok","code":200}'
moon run cmd -- mask "$(cat examples/grammar.gbnf)" '{"status":' '["<eos>","\"ok\"","\"bad\""]' --eos 0

# 3. 将 AI Agent 工具调用 Schema 编译为 Layer 1 GBNF 或运行完整 Draft 2020-12 校验
moon run cmd -- schema "$(cat examples/tool_calling.schema.json)"
moon run cmd -- validate-json "$(cat examples/tool_calling.schema.json)" \
  '{"tool":"search","query":"moonbit","max_results":5,"date":"2024-02-29"}' --format-assertion

# 4. 任意键序双层受限解码与 Layer 2 uniqueItems + multipleOf 中途掩码剪枝
moon run cmd -- decode --schema "$(cat examples/tool_calling.schema.json)" '{"query":"moonbit","tool":"search"}'
moon run cmd -- mask --schema "$(cat examples/draft2020_unique_array.schema.json)" \
  '[0.25,' '["<eos>","0.25]","0.3]","0.5]","1.25]"]' --eos 0

# 5. 运行纯 MoonBit 32k / 64k / 128k 基准测试
moon run bench --target native --release
```

---

## Benchmarks（`moonc v1.0.0-rc3` 实测）

所有基准均在纯 MoonBit（零 FFI）环境下使用确定性 BPE 风格词表（`32,768` / `65,536` / `128,000` tokens）实测；所有测试 Schema 均在计时前通过 `Draft202012Validator::is_valid` 与前缀推进断言校验，并同时公布 **Layer 1 纯 GBNF** 与 **Layer 2 有状态 `SchemaDecoder`** 实测耗时。

- **测试环境**：`Apple M4 / macOS (arm64)`，`moonc v1.0.0-rc3+59b6157b9` / `moon 0.1.20261218`，`--target native --release`
- **复现命令**：
  ```bash
  moon run bench --target native --release
  moon bench --target native --release
  ```

### Large-Vocabulary `mask_vocab` — Layer 1 & Layer 2 (32k / 64k / 128k)

| Vocab Size | Workload | Layer | Mask Latency | Throughput |
|---|---|---|---:|---:|
| 32,768 (32k) | JSON Schema (mid-value `pattern`) | Layer 1 (`PureGbnf`) | 0.33 ms | 98,656,756 tok/s |
| 65,536 (64k) | JSON Schema (mid-value `pattern`) | Layer 1 (`PureGbnf`) | 0.96 ms | 68,299,711 tok/s |
| 128,000 (128k) | JSON Schema (mid-value `pattern`) | Layer 1 (`PureGbnf`) | 1.69 ms | 75,780,992 tok/s |
| 32,768 (32k) | JSON Schema (initial unstepped) | Layer 1 (`PureGbnf`) | 0.68 ms | 48,321,216 tok/s |
| 65,536 (64k) | JSON Schema (initial unstepped) | Layer 1 (`PureGbnf`) | 1.44 ms | 45,448,224 tok/s |
| 128,000 (128k) | JSON Schema (initial unstepped) | Layer 1 (`PureGbnf`) | 3.42 ms | 37,469,328 tok/s |
| 32,768 (32k) | JSON GBNF (initial unstepped) | Layer 1 (`PureGbnf`) | 0.27 ms | 122,808,366 tok/s |
| 65,536 (64k) | JSON GBNF (initial unstepped) | Layer 1 (`PureGbnf`) | 0.54 ms | 120,625,778 tok/s |
| 128,000 (128k) | JSON GBNF (initial unstepped) | Layer 1 (`PureGbnf`) | 1.54 ms | 83,338,992 tok/s |
| 128,000 (128k) | JSON GBNF (mid-value `{"key": `) | Layer 1 (`PureGbnf`) | 11.85 ms | 10,797,444 tok/s |
| 128,000 (128k) | C-like GBNF (mid-body `{ `) | Layer 1 (`PureGbnf`) | 19.81 ms | 6,461,520 tok/s |
| 32,768 (32k) | `SchemaDecoder` mid-array `uniqueItems` `[1,` | Layer 2 (`StatefulLayer2`) | 2.68 ms | 12,239,950 tok/s |
| 65,536 (64k) | `SchemaDecoder` mid-array `uniqueItems` `[1,` | Layer 2 (`StatefulLayer2`) | 3.32 ms | 19,768,877 tok/s |
| 128,000 (128k) | `SchemaDecoder` mid-array `uniqueItems` `[1,` | Layer 2 (`StatefulLayer2`) | 3.13 ms | 40,880,918 tok/s |
| 32,768 (32k) | `SchemaDecoder` mid-string 128B `not` (BPE vocab) | Layer 2 (`StatefulLayer2`) | 7.99 ms | 4,100,272 tok/s |
| 65,536 (64k) | `SchemaDecoder` mid-string 128B `not` (BPE vocab) | Layer 2 (`StatefulLayer2`) | 16.59 ms | 3,951,129 tok/s |
| 128,000 (128k) | `SchemaDecoder` mid-string 128B `not` (BPE vocab) | Layer 2 (`StatefulLayer2`) | 32.62 ms | 3,924,282 tok/s |
| 32,768 (32k) | `SchemaDecoder` mid-string 128B `not` (escaped `\u0071` vocab) | Layer 2 (`StatefulLayer2`) | 4.89 ms | 6,706,231 tok/s |
| 65,536 (64k) | `SchemaDecoder` mid-string 128B `not` (escaped `\u0071` vocab) | Layer 2 (`StatefulLayer2`) | 9.15 ms | 7,159,884 tok/s |
| 128,000 (128k) | `SchemaDecoder` mid-string 128B `not` (escaped `\u0071` vocab) | Layer 2 (`StatefulLayer2`) | 18.11 ms | 7,069,704 tok/s |

### Compilation & Incremental Stepping

| Operation | Workload | Mean Latency |
|---|---|---:|
| `compile` | Arithmetic GBNF | 0.07 ms |
| `compile` | JSON GBNF | 0.08 ms |
| `compile` | C-like GBNF | 0.10 ms |
| `compile_json_schema` | Nested Schema (`$ref` + `allOf` + `pattern` + bounds + `additionalProperties`) | 0.37 ms |
| `accept_char` (per char) | JSON GBNF (69 chars) | 2.07 µs/step |
| `accept_char` (per char) | Nested JSON Schema (75 chars) | 0.80 µs/step |
| `accept_str` (per token) | Nested JSON Schema (12 tokens) | 4.77 µs/step |

---

## 打包与发布（`mooncakes.io`）

根目录 `.moonignore` 精确排除 `e2e/`、`web/`、`bench/`、`playground_bridge/` 与 `RELEASE.md`，确保发布到 `mooncakes.io` 的库归档干净精简：

```bash
moon package --list
moon package
```

完整的本地预检与人工交互式发布清单请参见 [`RELEASE.md`](https://github.com/eprogressing/moon-gbnf/blob/main/RELEASE.md)。

---

## 开源许可与第三方声明（License & Open-Source Attribution）

- **原创代码许可（Apache-2.0）**：`moon-gbnf` 全部原创 MoonBit 源码、CLI、基准测试、Playground 及原创测试代码均基于官方 [Apache License, Version 2.0](LICENSE) 发布（见 [`LICENSE`](LICENSE) 与 [`NOTICE`](NOTICE)）。
- **第三方兼容测试文法（`ggml-org/llama.cpp`, MIT License）**：`compat_test.mbt` 及 `e2e/fixtures/*.gbnf` 中的 8 套标准 GBNF 测试文法样例源自 [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)，保留原版 MIT 许可全文于 [`licenses/LICENSE-llama.cpp-MIT.txt`](licenses/LICENSE-llama.cpp-MIT.txt)。
- **第三方官方一致性测试集（`json-schema-org/JSON-Schema-Test-Suite`, MIT License）**：`e2e/draft2020_12/` 中的 Draft 2020-12 测试用例数据（经 `.moonignore` 排除在库归档之外）源自 [json-schema-org/JSON-Schema-Test-Suite](https://github.com/json-schema-org/JSON-Schema-Test-Suite)，保留原版 MIT 许可全文于 [`licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt`](licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt)。
- **第三方标准元 Schema 文档（`json-schema-org/json-schema-spec`, BSD-3-Clause）**：`draft2020_uri.mbt` 中为离线零 FFI `$schema`/`$vocabulary` 解析内嵌的 9 份官方 Draft 2020-12 标准元 Schema 文档源自 [json-schema-org/json-schema-spec](https://github.com/json-schema-org/json-schema-spec)（8 份单词表元 Schema 保持上游无 `$vocabulary` 原貌，实现侧单词表策略单独维护于 MoonBit 代码中），依据其双许可条款选用 **BSD-3-Clause** 分发，完整保留上游原版许可全文于 [`licenses/LICENSE-json-schema-spec-BSD3.txt`](licenses/LICENSE-json-schema-spec-BSD3.txt) 并在 [`NOTICE`](NOTICE) 与 [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md) 登记完整出处。
- **第三方 Unicode 16.0.0 数据表（Unicode Character Database 16.0.0, Unicode License v3 / `Unicode-3.0`）**：`ecma_unicode_tables.mbt`（69 张 ECMAScript `/u` 属性区间表）与 `unicode_nfc_tables.mbt`（UAX #15 NFC 规范化表及 RFC 5892 §3 IDNA2008 派生类别表）源自 [Unicode Character Database 16.0.0](https://www.unicode.org/Public/16.0.0/ucd/)，依据 OSI 认可的 **Unicode License v3** 分发，完整保留许可全文于 [`licenses/LICENSE-unicode-v3.txt`](licenses/LICENSE-unicode-v3.txt) 并在 [`NOTICE`](NOTICE) 与 [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md) 登记完整出处。
