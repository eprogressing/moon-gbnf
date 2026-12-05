// Copyright 2026 eprogressing
//
// Original JavaScript E2E vocabulary generator in this file is licensed under
// the Apache License, Version 2.0 (see LICENSE and NOTICE).

/**
 * Build a deterministic, duplicate-free, representative LLM-like token vocabulary of `size`
 * (e.g. 32768, 65536, 128000) matching `e2e/harness/vocab.mbt` (`build_vocab`) 1:1.
 *
 * @param {number} size
 * @returns {string[]}
 */
export function buildVocab(size) {
  if (!Number.isInteger(size) || size <= 0) {
    return [];
  }
  const vocab = [];
  const seen = new Set();

  const pushUnique = (tok) => {
    if (vocab.length >= size) {
      return;
    }
    if (!seen.has(tok)) {
      seen.add(tok);
      vocab.push(tok);
    }
  };

  // 1. Specials (index 0 is always "<eos>")
  const specials = ["<eos>", "<bos>", "<pad>", "<unk>"];
  for (const tok of specials) {
    pushUnique(tok);
  }

  // 2. Whitespace & escape tokens
  const whitespace = [
    " ",
    "\n",
    "\t",
    "\r",
    "  ",
    "    ",
    "\n  ",
    "\n    ",
    "\\n",
    "\\t",
    "\\\"",
    "\\\\",
  ];
  for (const tok of whitespace) {
    pushUnique(tok);
  }

  // 3. All 95 printable ASCII single characters (32..126)
  for (let cp = 32; cp <= 126; cp += 1) {
    pushUnique(String.fromCharCode(cp));
  }

  // 4. JSON structural & keyword tokens
  const jsonTokens = [
    "{}",
    "[]",
    "{\"",
    "\"}",
    "\"]",
    "\":",
    "\": ",
    "\", \"",
    ", \"",
    "true",
    "false",
    "null",
    "true,",
    "false,",
    "null,",
    "true}",
    "false}",
    "null}",
    "\"id\": ",
    "\"name\": ",
    "\"type\": ",
    "\"value\": ",
    "\"tool\": ",
    "\"query\": ",
    "\"action\": ",
    "\"status\": ",
    "\"items\": ",
    "\"count\": ",
    "\"date\": ",
  ];
  for (const tok of jsonTokens) {
    pushUnique(tok);
  }

  // 5. Numeric tokens ("0".."999" plus common floats/negatives)
  for (let n = 0; n < 1000; n += 1) {
    if (vocab.length >= size) {
      break;
    }
    pushUnique(String(n));
  }
  const extraNums = ["-1", "0.", "3.14", "1e5", "-0.5"];
  for (const tok of extraNums) {
    pushUnique(tok);
  }

  // 6. Common BPE-like stems/prefixes & subwords
  const subwords = [
    "the",
    "The",
    " the",
    "ing",
    "tion",
    "str",
    "int",
    "bool",
    "err",
    "ok",
    "tr",
    "ue}",
    "fal",
    "se",
    " search",
    " weather",
    " return",
    " function",
    " const",
    " let",
    " if",
    " else",
  ];
  for (const tok of subwords) {
    pushUnique(tok);
  }

  // 7. Multi-byte UTF-8 tokens
  const utf8Tokens = [
    "中",
    "文",
    "中文",
    "日本",
    "日本語",
    "あ",
    "い",
    "う",
    "ア",
    "イ",
    "東京",
    "café",
    "naïve",
    "résumé",
    "€",
    "£",
    "¥",
    "🚀",
    "✅",
    "❌",
    "α",
    "β",
    "λ",
  ];
  for (const tok of utf8Tokens) {
    pushUnique(tok);
  }

  // 8. Prefix-shared cross-product
  const prefixes = ["", " ", "\"", "_"];
  const stems = [
    "user",
    "item",
    "tool",
    "json",
    "val",
    "key",
    "data",
    "node",
    "rule",
    "tok",
    "str",
    "num",
    "arr",
    "obj",
    "err",
    "res",
  ];
  const suffixes = [
    "",
    "_",
    "s",
    "Id",
    "Name",
    "Type",
    "Value",
    "List",
    "Map",
    "0",
    "1",
    "2",
    "\": ",
    "\",",
    "}",
  ];
  for (const p of prefixes) {
    if (vocab.length >= size) {
      break;
    }
    for (const s of stems) {
      if (vocab.length >= size) {
        break;
      }
      for (const suf of suffixes) {
        if (vocab.length >= size) {
          break;
        }
        pushUnique(p + s + suf);
      }
    }
  }

  // 9. Deterministic LCG expansion
  const lcgPrefixes = ["", " ", "_", "\"", "中"];
  const alphabet = [
    "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p",
    "q", "r", "s", "t", "u", "v", "w", "x", "y", "z", "0", "1", "2", "3", "4", "5",
    "6", "7", "8", "9", "_", "-", ".", "/",
  ];
  const utf8Tails = ["", "", "", "", "", "", "", "文", "é", "λ"];
  let state = 0x9e3779b9 >>> 0;
  let attempts = 0;

  while (vocab.length < size) {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    const pIdx = state % 5;
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    const len = 3 + (state % 4);
    let candidate = lcgPrefixes[pIdx];
    for (let j = 0; j < len; j += 1) {
      state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
      const cIdx = state % 40;
      candidate += alphabet[cIdx];
    }
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    const tIdx = state % 10;
    candidate += utf8Tails[tIdx];

    const before = vocab.length;
    pushUnique(candidate);
    if (vocab.length === before) {
      attempts += 1;
      if (attempts > 32) {
        pushUnique(`tok_${vocab.length}`);
        attempts = 0;
      }
    } else {
      attempts = 0;
    }
  }

  return vocab;
}

/**
 * Assert size, uniqueness, `<eos>` at index 0, and token-class invariants on `vocab`.
 *
 * @param {string[]} vocab
 * @param {number} expectedSize
 */
export function assertVocabInvariants(vocab, expectedSize) {
  if (!Array.isArray(vocab)) {
    throw new Error("vocab must be an array");
  }
  if (vocab.length !== expectedSize) {
    throw new Error(`expected vocab length ${expectedSize}, got ${vocab.length}`);
  }
  if (expectedSize > 0 && vocab[0] !== "<eos>") {
    throw new Error(`expected vocab[0] to be "<eos>", got ${JSON.stringify(vocab[0])}`);
  }
  const seen = new Set();
  for (let i = 0; i < vocab.length; i += 1) {
    const tok = vocab[i];
    if (typeof tok !== "string" || tok.length === 0) {
      throw new Error(`invalid empty/non-string token at index ${i}`);
    }
    if (seen.has(tok)) {
      throw new Error(`duplicate token at index ${i}: ${JSON.stringify(tok)}`);
    }
    seen.add(tok);
  }
  if (expectedSize >= 2000) {
    for (const required of [" ", "{", "true", "999", "中文", "🚀"]) {
      if (!seen.has(required)) {
        throw new Error(`vocab missing expected token ${JSON.stringify(required)}`);
      }
    }
  }
}
