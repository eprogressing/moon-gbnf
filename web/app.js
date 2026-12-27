export const PRESETS = {
  "schema-regex-pattern": {
    mode: "schema",
    vocabPreset: "preset-match",
    source: JSON.stringify(
      {
        type: "object",
        properties: {
          ticket_id: {
            type: "string",
            pattern: "^[A-Z]{2,4}-[0-9]{3,5}$",
          },
          summary: {
            type: "string",
            minLength: 2,
            maxLength: 40,
          },
        },
        required: ["ticket_id", "summary"],
        additionalProperties: false,
      },
      null,
      2,
    ),
    sample: '{"ticket_id":"MB-2026","summary":"Hello"}',
    vocab: {
      tokens: [
        "<eos>",
        "{",
        '"ticket_id":',
        '"MB-2026"',
        '"bad-id"',
        ',',
        '"summary":',
        '"Hello"',
        "}",
      ],
      eos_token_id: 0,
    },
  },
  "schema-allof-bounds": {
    mode: "schema",
    vocabPreset: "preset-match",
    source: JSON.stringify(
      {
        allOf: [
          {
            type: "object",
            properties: {
              name: { type: "string", minLength: 1, maxLength: 20 },
            },
            required: ["name"],
          },
          {
            type: "object",
            properties: {
              port: { type: "integer", minimum: 1, maximum: 65535 },
              score: { type: "integer", minimum: -10, maximum: 100 },
            },
            required: ["port", "score"],
          },
        ],
        properties: {
          name: true,
          port: true,
          score: true,
        },
        additionalProperties: false,
      },
      null,
      2,
    ),
    sample: '{"name":"node-1","port":8080,"score":95}',
    vocab: {
      tokens: [
        "<eos>",
        "{",
        '"name":',
        '"node-1"',
        '"port":',
        "8080",
        "99999",
        '"score":',
        "95",
        "}",
      ],
      eos_token_id: 0,
    },
  },
  "schema-tool-call": {
    mode: "schema",
    vocabPreset: "preset-match",
    source: JSON.stringify(
      {
        type: "object",
        properties: {
          tool: { enum: ["search", "weather"] },
          query: { type: "string", pattern: "^[a-z0-9 ]{2,24}$" },
          date: { type: "string", format: "date" },
        },
        required: ["tool", "query", "date"],
        additionalProperties: false,
      },
      null,
      2,
    ),
    sample: '{"tool":"search","query":"moonbit","date":"2026-12-05"}',
    vocab: {
      tokens: [
        "<eos>",
        "{",
        '"tool":',
        '"search"',
        '"delete"',
        '"query":',
        '"moonbit"',
        '"date":',
        '"2026-12-05"',
        "}",
      ],
      eos_token_id: 0,
    },
  },
  "schema-l2-unique-multiple": {
    mode: "schema",
    vocabPreset: "preset-match",
    source: JSON.stringify(
      {
        type: "array",
        items: {
          type: "number",
          multipleOf: 0.25,
        },
        uniqueItems: true,
        minItems: 2,
        maxItems: 4,
      },
      null,
      2,
    ),
    sample: "[0.25,0.5,1.25]",
    vocab: {
      tokens: [
        "<eos>",
        "[",
        "0.25",
        ",",
        "0.5",
        "1.25",
        "0.25]",
        "0.3]",
        "0.5]",
        "1.25]",
        "]",
      ],
      eos_token_id: 0,
    },
  },
  "schema-l2-overlapping-oneof": {
    mode: "schema",
    vocabPreset: "preset-match",
    source: JSON.stringify(
      {
        type: "integer",
        oneOf: [{ multipleOf: 3 }, { multipleOf: 5 }],
      },
      null,
      2,
    ),
    sample: "9",
    vocab: {
      tokens: ["<eos>", "3", "5", "9", "10", "15", "153", "30"],
      eos_token_id: 0,
    },
  },
  "schema-l2-if-then-unevaluated": {
    mode: "schema",
    vocabPreset: "preset-match",
    source: JSON.stringify(
      {
        type: "object",
        properties: {
          kind: { enum: ["card", "cash"] },
        },
        required: ["kind"],
        if: {
          properties: { kind: { const: "card" } },
          required: ["kind"],
        },
        then: {
          properties: {
            last4: { type: "string", pattern: "^[0-9]{4}$" },
          },
          required: ["last4"],
        },
        else: {
          properties: {
            currency: { enum: ["USD", "EUR"] },
          },
          required: ["currency"],
        },
        unevaluatedProperties: false,
      },
      null,
      2,
    ),
    sample: '{"kind":"card","last4":"4242"}',
    vocab: {
      tokens: [
        "<eos>",
        "{",
        '"kind":',
        '"card"',
        '"cash"',
        ",",
        '"last4":',
        '"4242"',
        '"currency":',
        '"USD"',
        '"extra":1',
        "}",
      ],
      eos_token_id: 0,
    },
  },
  "gbnf-arithmetic": {
    mode: "gbnf",
    vocabPreset: "arithmetic-vocab",
    source: [
      "root ::= expr",
      'expr ::= term (ws ("+" | "-") ws term)*',
      "term ::= number",
      "number ::= [0-9]+",
      "ws ::= [ \\t]*",
    ].join("\n"),
    sample: "12 + 34 - 5",
    vocab: {
      tokens: ["<eos>", "12", " + ", "34", " - ", "5", "abc", "(", ")"],
      eos_token_id: 0,
    },
  },
  "gbnf-left-recursion": {
    mode: "gbnf",
    vocabPreset: "arithmetic-vocab",
    source: [
      "root ::= expr",
      'expr ::= expr "+" term | term',
      "term ::= [0-9]+",
    ].join("\n"),
    sample: "1+2",
    vocab: {
      tokens: ["<eos>", "1", "+", "2"],
      eos_token_id: 0,
    },
  },
  "gbnf-undefined-rule": {
    mode: "gbnf",
    vocabPreset: "preset-match",
    source: [
      'root ::= greeting " " missing_rule',
      'greeting ::= "hello" | "hi"',
    ].join("\n"),
    sample: "hello",
    vocab: {
      tokens: ["<eos>", "hello", "hi", " "],
      eos_token_id: 0,
    },
  },
  "gbnf-unreachable": {
    mode: "gbnf",
    vocabPreset: "preset-match",
    source: ['root ::= "ok" | "done"', 'unused_rule ::= "dead"'].join("\n"),
    sample: "ok",
    vocab: {
      tokens: ["<eos>", "ok", "done", "dead"],
      eos_token_id: 0,
    },
  },
};

export const VOCAB_PRESETS = {
  "json-vocab": {
    tokens: ["<eos>", "{", "}", "[", "]", ":", ",", '"', "true", "false", "null", "0", "1"],
    eos_token_id: 0,
  },
  "arithmetic-vocab": {
    tokens: ["<eos>", "0", "1", "12", "34", "5", "+", "-", " + ", " - ", "x"],
    eos_token_id: 0,
  },
  "ascii-vocab": {
    tokens: ["<eos>", " ", "{", "}", "[", "]", '"', ":", ",", "0", "1", "a", "A", "-", "_"],
    eos_token_id: 0,
  },
};

export function formatCodepoint(cp) {
  if (cp === 9) return "\\t";
  if (cp === 10) return "\\n";
  if (cp === 13) return "\\r";
  if (cp === 32) return "SPACE";
  if (cp >= 33 && cp <= 126) return `'${String.fromCodePoint(cp)}'`;
  return `U+${cp.toString(16).toUpperCase().padStart(4, "0")}`;
}

export function formatAllowedRanges(ranges, isComplete) {
  const parts = [];
  const limit = Math.min(ranges.length, 16);
  for (let i = 0; i < limit; i += 1) {
    const r = ranges[i];
    if (r.start === r.end) {
      parts.push(formatCodepoint(r.start));
    } else {
      parts.push(`${formatCodepoint(r.start)}..${formatCodepoint(r.end)}`);
    }
  }
  if (ranges.length > 16) {
    parts.push(`... (+${ranges.length - 16} more)`);
  }
  if (isComplete) {
    parts.push("EOS");
  }
  return parts.length > 0 ? parts.join(", ") : "none";
}

export function parseVocabInput(raw) {
  const trimmed = String(raw || "").trim();
  if (!trimmed) {
    return "";
  }
  if (trimmed.startsWith("[") || trimmed.startsWith("{")) {
    try {
      JSON.parse(trimmed);
      // Preserve raw JSON lexemes verbatim so playground_bridge validates exact
      // numeric representations (e.g., rejecting 1e-999 or 1.00000000000000001).
      return trimmed;
    } catch {
      if (trimmed.includes("\n")) {
        const lines = trimmed
          .split(/\r?\n/)
          .map((s) => s.trim())
          .filter((s) => s.length > 0);
        const looksLikeJsonLine = (s) =>
          /"(?:[^"\\]|\\.)*"/.test(s) ||
          (s !== "," && /,$/.test(s)) ||
          (s.startsWith("{") && s.endsWith("}")) ||
          (s.startsWith("[") && s.endsWith("]"));
        if ((lines[0] !== "{" && lines[0] !== "[") || lines.some(looksLikeJsonLine)) {
          return trimmed;
        }
      } else if (trimmed.includes(",")) {
        const parts = trimmed.split(",").map((s) => s.trim());
        const looksLikeJsonPart = (s) =>
          /"(?:[^"\\]|\\.)*"/.test(s) ||
          (s.startsWith("{") && s.endsWith("}")) ||
          (s.startsWith("[") && s.endsWith("]"));
        if ((parts[0] !== "{" && parts[0] !== "[") || parts.some(looksLikeJsonPart)) {
          return trimmed;
        }
      } else {
        return trimmed;
      }
    }
  }
  const sep = trimmed.includes("\n") ? /\r?\n/ : /,/;
  const list = trimmed
    .split(sep)
    .map((item) => item.trim())
    .filter((item) => item.length > 0);
  return JSON.stringify(list);
}

function escapeVisibleToken(tok) {
  return String(tok)
    .replaceAll("\\", "\\\\")
    .replaceAll("\n", "\\n")
    .replaceAll("\r", "\\r")
    .replaceAll("\t", "\\t");
}

function clearElement(el) {
  if (!el) return;
  if (typeof el.replaceChildren === "function") {
    el.replaceChildren();
    return;
  }
  while (el.firstChild) {
    el.removeChild(el.firstChild);
  }
}

function pickNextCharFromRanges(ranges) {
  if (!Array.isArray(ranges) || ranges.length === 0) {
    return null;
  }
  for (const r of ranges) {
    const lo = Math.max(r.start, 33);
    const hi = Math.min(r.end, 126);
    if (lo <= hi) {
      return String.fromCodePoint(lo);
    }
  }
  for (const r of ranges) {
    const lo = Math.max(r.start, 32);
    const hi = Math.min(r.end, 126);
    if (lo <= hi) {
      return String.fromCodePoint(lo);
    }
  }
  return String.fromCodePoint(ranges[0].start);
}

function resolveEosTokenId(res, rawVocabInput) {
  if (res && typeof res.eos_token_id === "number" && Number.isInteger(res.eos_token_id)) {
    return res.eos_token_id;
  }
  if (rawVocabInput) {
    try {
      const parsed = JSON.parse(parseVocabInput(rawVocabInput));
      if (
        parsed &&
        typeof parsed === "object" &&
        !Array.isArray(parsed) &&
        typeof parsed.eos_token_id === "number" &&
        Number.isInteger(parsed.eos_token_id)
      ) {
        return parsed.eos_token_id;
      }
    } catch {
      // Ignore malformed vocab fallback
    }
  }
  return -1;
}

export async function loadPlaygroundBridge() {
  const candidates = [
    "./vendor/playground_bridge.js",
    "../_build/js/release/build/playground_bridge/playground_bridge.js",
    "../_build/js/debug/build/playground_bridge/playground_bridge.js",
  ];
  let lastError = null;
  for (const url of candidates) {
    try {
      const mod = await import(url);
      if (
        typeof mod.compile_gbnf_playground === "function" &&
        typeof mod.compile_schema_playground === "function" &&
        typeof mod.step_decode_playground === "function"
      ) {
        return mod;
      }
    } catch (err) {
      lastError = err;
    }
  }
  throw new Error(
    `Unable to load MoonBit ESM bridge: ${lastError ? lastError.message : "unknown error"}`,
  );
}

export function initPlayground({ document, bridge }) {
  const els = {
    engineStatus: document.getElementById("engine-status"),
    modeSchema: document.getElementById("mode-schema"),
    modeGbnf: document.getElementById("mode-gbnf"),
    presetSelect: document.getElementById("preset-select"),
    sourceGutter: document.getElementById("source-gutter"),
    sourceInput: document.getElementById("source-input"),
    toggleForceLayer2: document.getElementById("toggle-force-layer2"),
    toggleFormatAssertion: document.getElementById("toggle-format-assertion"),
    decoderTierBadge: document.getElementById("decoder-tier-badge"),
    compileStatus: document.getElementById("compile-status"),
    diagnosticsList: document.getElementById("diagnostics-list"),
    rulesList: document.getElementById("rules-list"),
    compiledGbnfPreview: document.getElementById("compiled-gbnf-preview"),
    decodeStatusBadge: document.getElementById("decode-status-badge"),
    activeStacksCount: document.getElementById("active-stacks-count"),
    btnStepChar: document.getElementById("btn-step-char"),
    btnLoadSample: document.getElementById("btn-load-sample"),
    btnResetDecode: document.getElementById("btn-reset-decode"),
    decodeStepError: document.getElementById("decode-step-error"),
    decodeInput: document.getElementById("decode-input"),
    decodePrefixView: document.getElementById("decode-prefix-view"),
    nextCharsSummary: document.getElementById("next-chars-summary"),
    nextRangesChips: document.getElementById("next-ranges-chips"),
    vocabPresetSelect: document.getElementById("vocab-preset-select"),
    maskSummary: document.getElementById("mask-summary"),
    vocabInput: document.getElementById("vocab-input"),
    maskResultsList: document.getElementById("mask-results-list"),
  };

  let state = {
    mode: "schema",
    presetId: "schema-regex-pattern",
    compileOk: false,
    decoderTier: "layer2_stateful",
    forceLayer2: false,
    formatAssertion: false,
    eosTokenId: -1,
    lastCompile: null,
    lastDecode: null,
  };

  function renderDecoderTier(tier) {
    state.decoderTier = tier || "invalid";
    if (!els.decoderTierBadge) return;
    els.decoderTierBadge.setAttribute("data-tier", state.decoderTier);
    if (state.decoderTier === "layer1_pure_gbnf") {
      els.decoderTierBadge.textContent = "Layer 1 · Pure GBNF";
    } else if (state.decoderTier === "layer2_stateful") {
      els.decoderTierBadge.textContent = "Layer 2 · Stateful Draft 2020-12";
    } else if (state.decoderTier === "gbnf") {
      els.decoderTierBadge.textContent = "GBNF · Direct";
    } else {
      els.decoderTierBadge.textContent = "Invalid Definition";
    }
  }

  function setEngineReady() {
    if (els.engineStatus) {
      els.engineStatus.setAttribute("data-state", "ready");
      els.engineStatus.textContent = "ESM Bridge Ready";
    }
  }

  function renderModeButtons() {
    const isSchema = state.mode === "schema";
    if (els.modeSchema) {
      els.modeSchema.setAttribute("aria-pressed", String(isSchema));
      els.modeSchema.classList.toggle("is-active", isSchema);
    }
    if (els.modeGbnf) {
      els.modeGbnf.setAttribute("aria-pressed", String(!isSchema));
      els.modeGbnf.classList.toggle("is-active", !isSchema);
    }
  }

  function focusSourceLine(lineNumber) {
    if (!els.sourceInput || !lineNumber || lineNumber < 1) return;
    const lines = els.sourceInput.value.split("\n");
    let offset = 0;
    for (let i = 0; i < lineNumber - 1 && i < lines.length; i += 1) {
      offset += lines[i].length + 1;
    }
    const lineLen = (lines[lineNumber - 1] || "").length;
    if (typeof els.sourceInput.focus === "function") {
      els.sourceInput.focus();
    }
    if (typeof els.sourceInput.setSelectionRange === "function") {
      els.sourceInput.setSelectionRange(offset, offset + lineLen);
    }
  }

  function renderGutter(sourceText, issues) {
    if (!els.sourceGutter) return;
    const lineMap = new Map();
    for (const issue of issues) {
      if (!issue.line || issue.line < 1) continue;
      const prev = lineMap.get(issue.line);
      if (issue.severity === "error" || !prev) {
        lineMap.set(issue.line, issue.severity);
      }
    }
    const lines = String(sourceText || "").split("\n");
    clearElement(els.sourceGutter);
    for (let i = 0; i < lines.length; i += 1) {
      const lineNo = i + 1;
      const row = document.createElement("div");
      row.className = "gutter-line";
      row.setAttribute("data-line", String(lineNo));
      const sev = lineMap.get(lineNo);
      if (sev === "error") {
        row.classList.add("has-error");
      } else if (sev === "warning") {
        row.classList.add("has-warning");
      }
      row.textContent = String(lineNo);
      els.sourceGutter.appendChild(row);
    }
  }

  function renderDiagnostics(issues) {
    if (!els.diagnosticsList) return;
    clearElement(els.diagnosticsList);
    if (!issues || issues.length === 0) {
      const okMsg = document.createElement("div");
      okMsg.className = "diagnostic-empty";
      okMsg.textContent = "No static errors or warnings.";
      els.diagnosticsList.appendChild(okMsg);
      return;
    }
    for (const issue of issues) {
      const card = document.createElement("button");
      card.type = "button";
      card.className = "diagnostic-card";
      card.setAttribute("data-code", issue.code || "Unknown");
      card.setAttribute("data-severity", issue.severity || "error");
      card.setAttribute("data-rule", issue.rule || "");
      card.setAttribute("data-line", String(issue.line || 0));

      const meta = document.createElement("div");
      meta.className = "diagnostic-meta";

      const sevBadge = document.createElement("span");
      sevBadge.className =
        issue.severity === "info"
          ? "diag-badge diag-badge-info"
          : issue.severity === "warning"
            ? "diag-badge diag-badge-warning"
            : "diag-badge diag-badge-error";
      sevBadge.textContent =
        issue.severity === "info"
          ? "INFO"
          : issue.severity === "warning"
            ? "WARNING"
            : "ERROR";
      meta.appendChild(sevBadge);

      const codeBadge = document.createElement("span");
      codeBadge.className = "diag-badge";
      codeBadge.textContent = issue.code || "Error";
      meta.appendChild(codeBadge);

      if (issue.rule) {
        const ruleSpan = document.createElement("span");
        ruleSpan.className = "diag-rule";
        ruleSpan.textContent = `rule: ${issue.rule}`;
        meta.appendChild(ruleSpan);
      }

      if (issue.line && issue.line > 0) {
        const locSpan = document.createElement("span");
        locSpan.className = "diag-loc";
        locSpan.textContent = `line ${issue.line}:${issue.col || 1}`;
        meta.appendChild(locSpan);
      }

      const msg = document.createElement("div");
      msg.className = "diag-message";
      msg.textContent = issue.message || "";

      card.appendChild(meta);
      card.appendChild(msg);
      card.addEventListener("click", () => {
        focusSourceLine(issue.line);
      });
      els.diagnosticsList.appendChild(card);
    }
  }

  function renderRules(rules, issues) {
    if (!els.rulesList) return;
    const ruleSev = new Map();
    for (const issue of issues || []) {
      if (!issue.rule) continue;
      const prev = ruleSev.get(issue.rule);
      if (issue.severity === "error" || !prev) {
        ruleSev.set(issue.rule, issue.severity);
      }
    }
    clearElement(els.rulesList);
    for (const ruleName of rules || []) {
      const chip = document.createElement("span");
      chip.className = "rule-chip";
      chip.setAttribute("data-rule", ruleName);
      const sev = ruleSev.get(ruleName);
      if (sev === "error") {
        chip.classList.add("has-error");
      } else if (sev === "warning") {
        chip.classList.add("has-warning");
      }
      chip.textContent = ruleName;
      els.rulesList.appendChild(chip);
    }
  }

  function renderDecodeResult(res, text) {
    state.lastDecode = res;
    const eosId = resolveEosTokenId(res, els.vocabInput ? els.vocabInput.value : "");
    state.eosTokenId = eosId;
    if (!state.compileOk || !res || !res.ok) {
      const isRuntimeError = Boolean(res && res.runtime_error);
      const isVocabError = Boolean(state.compileOk && res && !res.ok && !isRuntimeError);
      if (els.decodeStatusBadge) {
        els.decodeStatusBadge.setAttribute(
          "data-status",
          isRuntimeError
            ? "runtime-error"
            : isVocabError
              ? "vocab-invalid"
              : "invalid-grammar",
        );
        els.decodeStatusBadge.textContent = isRuntimeError
          ? "Runtime Error"
          : isVocabError
            ? "Vocab Invalid"
            : "Grammar Invalid";
      }
      if (els.activeStacksCount) {
        els.activeStacksCount.setAttribute("data-count", "0");
        els.activeStacksCount.textContent = "Active Stacks: 0";
      }
      if (els.decodeStepError) {
        els.decodeStepError.setAttribute("data-kind", "error");
        els.decodeStepError.textContent =
          (res && res.error) || "Fix compilation errors to decode.";
      }
      if (els.decodePrefixView) {
        clearElement(els.decodePrefixView);
        const span = document.createElement("span");
        span.className = "prefix-empty";
        span.textContent = text || "(empty)";
        els.decodePrefixView.appendChild(span);
      }
      if (els.nextCharsSummary) {
        els.nextCharsSummary.textContent = "none";
      }
      if (els.nextRangesChips) {
        clearElement(els.nextRangesChips);
      }
      if (els.maskSummary) {
        els.maskSummary.setAttribute("data-allowed", "0");
        els.maskSummary.setAttribute("data-total", "0");
        els.maskSummary.setAttribute("data-truncated", "false");
        els.maskSummary.textContent = "0 / 0 allowed";
      }
      if (els.maskResultsList) {
        clearElement(els.maskResultsList);
      }
      return;
    }

    if (res.decoder_mode) {
      renderDecoderTier(res.decoder_mode);
    }

    if (els.decodeStatusBadge) {
      if (!res.accepted) {
        els.decodeStatusBadge.setAttribute("data-status", "rejected");
        els.decodeStatusBadge.textContent = `Rejected at index ${res.valid_prefix_len}`;
      } else if (res.is_complete) {
        els.decodeStatusBadge.setAttribute("data-status", "complete");
        els.decodeStatusBadge.textContent = "Complete";
      } else {
        els.decodeStatusBadge.setAttribute("data-status", "valid-prefix");
        els.decodeStatusBadge.textContent = "Valid Prefix";
      }
    }

    if (els.activeStacksCount) {
      els.activeStacksCount.setAttribute("data-count", String(res.active_stacks));
      els.activeStacksCount.textContent = `Active Stacks: ${res.active_stacks}`;
    }

    if (els.decodeStepError) {
      if (res.error) {
        els.decodeStepError.setAttribute("data-kind", "error");
        els.decodeStepError.textContent = String(res.error);
      } else if (res.eos_block_reason) {
        els.decodeStepError.setAttribute("data-kind", "eos-gate");
        els.decodeStepError.textContent = `EOS gated: ${res.eos_block_reason}`;
      } else {
        els.decodeStepError.setAttribute("data-kind", "");
        els.decodeStepError.textContent = "";
      }
    }

    if (els.decodePrefixView) {
      clearElement(els.decodePrefixView);
      const chars = [...String(text || "")];
      if (chars.length === 0) {
        const empty = document.createElement("span");
        empty.className = "prefix-empty";
        empty.textContent = "(empty input)";
        els.decodePrefixView.appendChild(empty);
      } else {
        const okPart = chars.slice(0, res.valid_prefix_len).join("");
        const errPart = chars.slice(res.valid_prefix_len).join("");
        if (okPart.length > 0) {
          const okEl = document.createElement("span");
          okEl.className = "prefix-ok";
          okEl.textContent = okPart;
          els.decodePrefixView.appendChild(okEl);
        }
        if (errPart.length > 0) {
          const errEl = document.createElement("span");
          errEl.className = "prefix-err";
          errEl.textContent = errPart;
          els.decodePrefixView.appendChild(errEl);
        }
      }
    }

    const ranges = Array.isArray(res.allowed_ranges) ? res.allowed_ranges : [];
    if (els.nextCharsSummary) {
      const humanSummary = formatAllowedRanges(ranges, Boolean(res.is_complete));
      els.nextCharsSummary.textContent =
        res.next_chars_preview && res.next_chars_preview.length > 0
          ? `${res.next_chars_preview}${res.is_complete ? " · EOS allowed" : ""}`
          : humanSummary;
    }

    if (els.nextRangesChips) {
      clearElement(els.nextRangesChips);
      for (const r of ranges) {
        const chip = document.createElement("span");
        chip.className = "range-chip";
        chip.setAttribute("data-start", String(r.start));
        chip.setAttribute("data-end", String(r.end));
        chip.textContent =
          r.start === r.end
            ? formatCodepoint(r.start)
            : `${formatCodepoint(r.start)}..${formatCodepoint(r.end)}`;
        els.nextRangesChips.appendChild(chip);
      }
      if (res.is_complete) {
        const eosChip = document.createElement("span");
        eosChip.className = "range-chip eos-chip";
        eosChip.textContent = "EOS allowed";
        els.nextRangesChips.appendChild(eosChip);
      }
    }

    const masked = Array.isArray(res.masked_tokens) ? res.masked_tokens : [];
    const allowedCount = masked.filter((t) => t.allowed).length;
    const maxChips = 256;
    const isTruncated = masked.length > maxChips;
    if (els.maskSummary) {
      els.maskSummary.setAttribute("data-allowed", String(allowedCount));
      els.maskSummary.setAttribute("data-total", String(masked.length));
      els.maskSummary.setAttribute("data-truncated", String(isTruncated));
      els.maskSummary.textContent = isTruncated
        ? `${allowedCount} / ${masked.length} allowed (showing ${maxChips} of ${masked.length} chips, allowed prioritized)`
        : `${allowedCount} / ${masked.length} allowed`;
    }

    if (els.maskResultsList) {
      clearElement(els.maskResultsList);
      let toRender;
      if (isTruncated) {
        const allowedTokens = [];
        const disallowedTokens = [];
        for (const entry of masked) {
          if (entry.allowed) {
            allowedTokens.push(entry);
          } else {
            disallowedTokens.push(entry);
          }
        }
        toRender = allowedTokens.concat(disallowedTokens).slice(0, maxChips);
      } else {
        toRender = masked;
      }
      for (const entry of toRender) {
        const isEos = eosId >= 0 && entry.id === eosId;
        const chip = document.createElement("button");
        chip.type = "button";
        chip.className = "token-chip";
        chip.setAttribute("data-id", String(entry.id));
        chip.setAttribute("data-allowed", String(Boolean(entry.allowed)));
        if (isEos) {
          chip.setAttribute("data-eos", "true");
        }

        const idSpan = document.createElement("span");
        idSpan.className = "token-id";
        idSpan.textContent = `#${entry.id}`;

        const tokSpan = document.createElement("span");
        tokSpan.textContent = escapeVisibleToken(entry.token);

        chip.appendChild(idSpan);
        chip.appendChild(tokSpan);

        if (entry.allowed && !isEos && res.accepted) {
          chip.addEventListener("click", () => {
            if (!els.decodeInput) return;
            els.decodeInput.value = `${els.decodeInput.value}${entry.token}`;
            evaluateDecode();
          });
        } else if (!res.accepted && !isEos) {
          chip.classList.add("is-disabled");
          chip.setAttribute("aria-disabled", "true");
        }
        els.maskResultsList.appendChild(chip);
      }
    }
  }

  function resolveStepMode() {
    if (state.mode !== "schema") {
      return state.mode;
    }
    if (state.forceLayer2 && state.formatAssertion) {
      return "schema_layer2_strict";
    }
    if (state.formatAssertion) {
      return "schema_strict_format";
    }
    if (state.forceLayer2) {
      return "schema_layer2";
    }
    return "schema";
  }

  function evaluateDecode() {
    if (!els.sourceInput || !els.decodeInput) return;
    const source = els.sourceInput.value;
    const text = els.decodeInput.value;
    const vocabJson = parseVocabInput(els.vocabInput ? els.vocabInput.value : "");
    if (!state.compileOk) {
      if (state.lastCompile && state.lastCompile.runtime_error) {
        const msg =
          Array.isArray(state.lastCompile.errors) && state.lastCompile.errors[0]
            ? state.lastCompile.errors[0].message
            : "Compiler runtime error";
        renderDecodeResult(
          {
            ok: false,
            accepted: false,
            runtime_error: true,
            error: `Compiler runtime error: ${msg}`,
          },
          text,
        );
      } else {
        renderDecodeResult(null, text);
      }
      return;
    }
    const stepMode = resolveStepMode();
    let parsed;
    try {
      const raw = bridge.step_decode_playground(source, stepMode, text, vocabJson);
      parsed = JSON.parse(raw);
    } catch (err) {
      parsed = {
        ok: false,
        accepted: false,
        runtime_error: true,
        error: `Decoder runtime error: ${err instanceof Error ? err.message : String(err)}`,
      };
    }
    if (parsed && parsed.ok && parsed.decoder_mode) {
      renderDecoderTier(parsed.decoder_mode);
      if (els.compileStatus && state.mode === "schema") {
        const isL2 = parsed.decoder_mode === "layer2_stateful";
        els.compileStatus.setAttribute("data-layer", isL2 ? "layer2" : "layer1");
        if (isL2) {
          els.compileStatus.textContent = state.formatAssertion
            ? "Layer 2 Active · Draft 2020-12 (Strict Format)"
            : "Layer 2 Active · Draft 2020-12";
        } else if (state.lastCompile && state.lastCompile.ok) {
          const ruleCount = Array.isArray(state.lastCompile.rules)
            ? state.lastCompile.rules.length
            : 0;
          els.compileStatus.textContent = `Compiled OK · ${ruleCount} rules`;
        }
      }
    }
    renderDecodeResult(parsed, text);
  }

  function compileAndRender() {
    if (!els.sourceInput) return;
    const source = els.sourceInput.value;
    let result;
    try {
      const raw =
        state.mode === "schema"
          ? bridge.compile_schema_playground(source)
          : bridge.compile_gbnf_playground(source);
      result = JSON.parse(raw);
    } catch (err) {
      result = {
        ok: false,
        runtime_error: true,
        layer2_supported: false,
        decoder_mode: "invalid",
        errors: [
          {
            severity: "error",
            code: "RuntimeError",
            rule: "",
            line: 0,
            col: 0,
            message: err instanceof Error ? err.message : String(err),
          },
        ],
        rules: [],
        gbnf: "",
        formatted: "",
      };
    }
    state.lastCompile = result;

    const isSchemaMode = state.mode === "schema";
    const layer2Upgraded = Boolean(
      isSchemaMode &&
        !result.ok &&
        result.layer2_supported &&
        result.decoder_mode === "layer2_stateful",
    );
    const layer2Active = Boolean(
      isSchemaMode && result.decoder_mode === "layer2_stateful",
    );
    state.compileOk = Boolean(result.ok || layer2Upgraded);

    const tier = isSchemaMode
      ? result.decoder_mode || (result.ok ? "layer1_pure_gbnf" : "invalid")
      : result.ok
        ? "gbnf"
        : "invalid";
    renderDecoderTier(tier);

    const issues = Array.isArray(result.errors) ? result.errors : [];
    const errCount = issues.filter((i) => i.severity !== "warning").length;
    const warnCount = issues.filter((i) => i.severity === "warning").length;

    if (els.compileStatus) {
      els.compileStatus.setAttribute("data-ok", String(state.compileOk));
      els.compileStatus.setAttribute("data-layer", layer2Active ? "layer2" : "layer1");
      if (result.runtime_error) {
        els.compileStatus.setAttribute("data-status", "runtime-error");
        els.compileStatus.textContent = "Runtime Error";
      } else if (layer2Active) {
        els.compileStatus.setAttribute("data-status", "");
        els.compileStatus.textContent = "Layer 2 Active · Draft 2020-12";
      } else if (state.compileOk) {
        els.compileStatus.setAttribute("data-status", "");
        const ruleCount = Array.isArray(result.rules) ? result.rules.length : 0;
        els.compileStatus.textContent =
          warnCount > 0
            ? `Compiled OK · ${ruleCount} rules (${warnCount} warning)`
            : `Compiled OK · ${ruleCount} rules`;
      } else {
        els.compileStatus.setAttribute("data-status", "");
        els.compileStatus.textContent = `Compile Failed · ${errCount} error(s)`;
      }
    }

    if (layer2Upgraded) {
      const l1Reason =
        issues.length > 0 && issues[0].message
          ? ` (Layer 1: ${issues[0].message})`
          : "";
      renderGutter(source, []);
      renderDiagnostics([
        {
          severity: "info",
          code: "Layer2Upgrade",
          rule: "",
          line: 0,
          col: 0,
          message: `Automatically upgraded to Layer 2 (Stateful Draft 2020-12 + Mid-Stream Pruning + <eos> gate)${l1Reason}`,
        },
      ]);
      if (els.rulesList) {
        clearElement(els.rulesList);
        for (const label of ["Layer 2 · Draft 2020-12", "Static Domain GBNF", "Mid-Stream Pruning"]) {
          const chip = document.createElement("span");
          chip.className = "rule-chip is-layer2";
          chip.textContent = label;
          els.rulesList.appendChild(chip);
        }
      }
      if (els.compiledGbnfPreview) {
        const domainText =
          result.domain_gbnf && result.domain_gbnf.length > 0
            ? result.domain_gbnf
            : "";
        els.compiledGbnfPreview.textContent = [
          "# Automatically upgraded to Layer 2 (Stateful Draft 2020-12 + Mid-Stream Pruning)",
          "# Static JSON domain over-approximation GBNF paired with incremental JSON parser,",
          "# sound mid-stream semantic pruning, and Draft 2020-12 <eos> completion gate:",
          "",
          domainText,
        ].join("\n");
      }
    } else {
      renderGutter(source, issues);
      renderDiagnostics(issues);
      renderRules(result.rules || [], issues);

      if (els.compiledGbnfPreview) {
        els.compiledGbnfPreview.textContent = isSchemaMode
          ? result.gbnf || ""
          : result.formatted || "";
      }
    }

    if (els.btnLoadSample) {
      const preset = PRESETS[state.presetId];
      const matchesPreset = Boolean(
        preset && state.mode === preset.mode && els.sourceInput.value === preset.source,
      );
      els.btnLoadSample.disabled = !matchesPreset;
    }

    evaluateDecode();
  }

  function applyPreset(presetId) {
    const preset = PRESETS[presetId];
    if (!preset) return;
    state.presetId = presetId;
    state.mode = preset.mode;
    renderModeButtons();
    if (els.presetSelect) {
      els.presetSelect.value = presetId;
    }
    if (els.sourceInput) {
      els.sourceInput.value = preset.source;
    }
    if (els.decodeInput) {
      els.decodeInput.value = "";
    }
    if (els.vocabPresetSelect && preset.vocabPreset) {
      els.vocabPresetSelect.value = preset.vocabPreset;
    }
    if (els.vocabInput) {
      els.vocabInput.value = JSON.stringify(preset.vocab);
    }
    compileAndRender();
  }

  if (els.modeSchema) {
    els.modeSchema.addEventListener("click", () => {
      if (state.mode !== "schema") {
        state.mode = "schema";
        renderModeButtons();
        compileAndRender();
      }
    });
  }

  if (els.modeGbnf) {
    els.modeGbnf.addEventListener("click", () => {
      if (state.mode !== "gbnf") {
        state.mode = "gbnf";
        renderModeButtons();
        compileAndRender();
      }
    });
  }

  if (els.toggleForceLayer2) {
    els.toggleForceLayer2.addEventListener("change", () => {
      state.forceLayer2 = Boolean(els.toggleForceLayer2.checked);
      evaluateDecode();
    });
  }

  if (els.toggleFormatAssertion) {
    els.toggleFormatAssertion.addEventListener("change", () => {
      state.formatAssertion = Boolean(els.toggleFormatAssertion.checked);
      evaluateDecode();
    });
  }

  if (els.presetSelect) {
    els.presetSelect.addEventListener("change", () => {
      applyPreset(els.presetSelect.value);
    });
  }

  if (els.sourceInput) {
    els.sourceInput.addEventListener("input", () => {
      compileAndRender();
    });
    els.sourceInput.addEventListener("scroll", () => {
      if (els.sourceGutter) {
        els.sourceGutter.scrollTop = els.sourceInput.scrollTop;
      }
    });
  }

  if (els.decodeInput) {
    els.decodeInput.addEventListener("input", () => {
      evaluateDecode();
    });
  }

  if (els.vocabPresetSelect) {
    els.vocabPresetSelect.addEventListener("change", () => {
      const key = els.vocabPresetSelect.value;
      const preset = PRESETS[state.presetId];
      const vocabObj =
        key === "preset-match" && preset
          ? preset.vocab
          : VOCAB_PRESETS[key] || VOCAB_PRESETS["json-vocab"];
      if (els.vocabInput) {
        els.vocabInput.value = JSON.stringify(vocabObj);
      }
      evaluateDecode();
    });
  }

  if (els.vocabInput) {
    els.vocabInput.addEventListener("input", () => {
      evaluateDecode();
    });
  }

  if (els.btnStepChar) {
    els.btnStepChar.addEventListener("click", () => {
      if (!els.decodeInput) return;
      const curChars = [...els.decodeInput.value];
      const preset = PRESETS[state.presetId];
      const matchesPreset = Boolean(
        preset &&
          state.mode === preset.mode &&
          els.sourceInput &&
          els.sourceInput.value === preset.source,
      );
      if (matchesPreset && preset.sample) {
        const sampleChars = [...preset.sample];
        if (
          curChars.length < sampleChars.length &&
          sampleChars.slice(0, curChars.length).join("") === curChars.join("")
        ) {
          els.decodeInput.value = `${els.decodeInput.value}${sampleChars[curChars.length]}`;
          evaluateDecode();
          return;
        }
      }
      if (state.lastDecode && !state.lastDecode.accepted) {
        return;
      }
      const ranges =
        state.lastDecode && Array.isArray(state.lastDecode.allowed_ranges)
          ? state.lastDecode.allowed_ranges
          : [];
      const curText = els.decodeInput.value;
      const source = els.sourceInput ? els.sourceInput.value : "";
      const stepMode = resolveStepMode();
      const candidates = [];
      const firstPick = pickNextCharFromRanges(ranges);
      if (firstPick !== null && firstPick > " ") {
        candidates.push(firstPick);
      }
      // Prefer printable non-whitespace ASCII structural delimiters before whitespace fallback
      for (const r of ranges) {
        const lo = Math.max(r.start, 0x21);
        const hi = Math.min(r.end, 0x7e);
        for (let cp = lo; cp <= hi && candidates.length < 32; cp += 1) {
          const ch = String.fromCodePoint(cp);
          if (!candidates.includes(ch)) {
            candidates.push(ch);
          }
        }
      }
      if (firstPick !== null && !candidates.includes(firstPick)) {
        candidates.push(firstPick);
      }
      for (const r of ranges) {
        for (let cp = r.start; cp <= r.end && candidates.length < 40; cp += 1) {
          const ch = String.fromCodePoint(cp);
          if (!candidates.includes(ch)) {
            candidates.push(ch);
          }
        }
      }
      for (const ch of candidates) {
        let probe;
        try {
          const probeRaw = bridge.step_decode_playground(
            source,
            stepMode,
            `${curText}${ch}`,
            "[]",
          );
          probe = JSON.parse(probeRaw);
        } catch (err) {
          renderDecodeResult(
            {
              ok: false,
              accepted: false,
              runtime_error: true,
              error: `Decoder runtime error: ${err instanceof Error ? err.message : String(err)}`,
            },
            curText,
          );
          return;
        }
        if (probe && probe.ok && probe.accepted) {
          els.decodeInput.value = `${curText}${ch}`;
          evaluateDecode();
          return;
        }
      }
    });
  }

  if (els.btnLoadSample) {
    els.btnLoadSample.addEventListener("click", () => {
      const preset = PRESETS[state.presetId];
      const matchesPreset = Boolean(
        preset &&
          state.mode === preset.mode &&
          els.sourceInput &&
          els.sourceInput.value === preset.source,
      );
      if (els.decodeInput && matchesPreset) {
        els.decodeInput.value = preset.sample || "";
        evaluateDecode();
      }
    });
  }

  if (els.btnResetDecode) {
    els.btnResetDecode.addEventListener("click", () => {
      if (els.decodeInput) {
        els.decodeInput.value = "";
        evaluateDecode();
      }
    });
  }

  setEngineReady();
  applyPreset("schema-regex-pattern");

  return {
    getState: () => ({ ...state }),
    applyPreset,
    compileAndRender,
    evaluateDecode,
  };
}

async function boot() {
  const statusEl = document.getElementById("engine-status");
  try {
    const bridge = await loadPlaygroundBridge();
    initPlayground({ document, bridge });
  } catch (err) {
    if (statusEl) {
      statusEl.setAttribute("data-state", "error");
      statusEl.textContent = `Bridge Load Failed: ${err.message}`;
    }
    throw err;
  }
}

if (typeof document !== "undefined" && !globalThis.__MOON_GBNF_MANUAL_INIT__) {
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", () => {
      void boot();
    });
  } else {
    void boot();
  }
}
