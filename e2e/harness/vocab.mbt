// Copyright 2026 eprogressing
//
// Original MoonBit E2E test harness code in this file is licensed under the
// Apache License, Version 2.0 (see LICENSE and NOTICE).

///|
fn push_unique_token(
  vocab : Array[String],
  seen : Map[String, Bool],
  size : Int32,
  tok : String,
) -> Unit {
  if vocab.length() >= size {
    return
  }
  if !seen.contains(tok) {
    seen[tok] = true
    vocab.push(tok)
  }
}

///|
/// Build a deterministic, duplicate-free, representative LLM-like token vocabulary of `size`
/// (e.g. 32768, 65536, 128000) containing special tokens (`<eos>` at index 0), single ASCII
/// characters, whitespace, JSON structural/key tokens, numbers, shared prefixes, and UTF-8 tokens.
/// Matches `e2e/lib/vocab.mjs` (`buildVocab`) 1:1.
pub fn build_vocab(size : Int32) -> Array[String] {
  if size <= 0 {
    return []
  }
  let vocab : Array[String] = []
  let seen : Map[String, Bool] = Map([])

  // 1. Specials (index 0 is always "<eos>")
  let specials = ["<eos>", "<bos>", "<pad>", "<unk>"]
  for tok in specials {
    push_unique_token(vocab, seen, size, tok)
  }

  // 2. Whitespace & escape tokens
  let whitespace = [
    " ", "\n", "\t", "\r", "  ", "    ", "\n  ", "\n    ", "\\n", "\\t", "\\\"",
    "\\\\",
  ]
  for tok in whitespace {
    push_unique_token(vocab, seen, size, tok)
  }

  // 3. All 95 printable ASCII single characters (32..126)
  for cp = 32; cp <= 126; cp = cp + 1 {
    push_unique_token(vocab, seen, size, Int32::unsafe_to_char(cp).to_string())
  }

  // 4. JSON structural & keyword tokens
  let json_tokens = [
    "{}", "[]", "{\"", "\"}", "\"]", "\":", "\": ", "\", \"", ", \"", "true", "false",
    "null", "true,", "false,", "null,", "true}", "false}", "null}", "\"id\": ", "\"name\": ",
    "\"type\": ", "\"value\": ", "\"tool\": ", "\"query\": ", "\"action\": ", "\"status\": ",
    "\"items\": ", "\"count\": ", "\"date\": ",
  ]
  for tok in json_tokens {
    push_unique_token(vocab, seen, size, tok)
  }

  // 5. Numeric tokens ("0".."999" plus common floats/negatives)
  for n = 0; n < 1000; n = n + 1 {
    if vocab.length() >= size {
      break
    }
    push_unique_token(vocab, seen, size, n.to_string())
  }
  let extra_nums = ["-1", "0.", "3.14", "1e5", "-0.5"]
  for tok in extra_nums {
    push_unique_token(vocab, seen, size, tok)
  }

  // 6. Common BPE-like stems/prefixes & subwords
  let subwords = [
    "the", "The", " the", "ing", "tion", "str", "int", "bool", "err", "ok", "tr",
    "ue}", "fal", "se", " search", " weather", " return", " function", " const",
    " let", " if", " else",
  ]
  for tok in subwords {
    push_unique_token(vocab, seen, size, tok)
  }

  // 7. Multi-byte UTF-8 tokens
  let utf8_tokens = [
    "中", "文", "中文", "日本", "日本語", "あ", "い", "う", "ア", "イ",
    "東京", "café", "naïve", "résumé", "€", "£", "¥", "🚀", "✅", "❌",
    "α", "β", "λ",
  ]
  for tok in utf8_tokens {
    push_unique_token(vocab, seen, size, tok)
  }

  // 8. Prefix-shared cross-product
  let prefixes = ["", " ", "\"", "_"]
  let stems = [
    "user", "item", "tool", "json", "val", "key", "data", "node", "rule", "tok",
    "str", "num", "arr", "obj", "err", "res",
  ]
  let suffixes = [
    "", "_", "s", "Id", "Name", "Type", "Value", "List", "Map", "0", "1", "2", "\": ",
    "\",", "}",
  ]
  for p in prefixes {
    if vocab.length() >= size {
      break
    }
    for s in stems {
      if vocab.length() >= size {
        break
      }
      for suf in suffixes {
        if vocab.length() >= size {
          break
        }
        push_unique_token(vocab, seen, size, p + s + suf)
      }
    }
  }

  // 9. Deterministic LCG expansion
  let lcg_prefixes = ["", " ", "_", "\"", "中"]
  let alphabet = [
    "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p",
    "q", "r", "s", "t", "u", "v", "w", "x", "y", "z", "0", "1", "2", "3", "4", "5",
    "6", "7", "8", "9", "_", "-", ".", "/",
  ]
  let utf8_tails = ["", "", "", "", "", "", "", "文", "é", "λ"]
  let mut state : UInt32 = 0x9E3779B9U
  let mut attempts = 0
  while vocab.length() < size {
    state = state * 1664525U + 1013904223U
    let p_idx = (state % 5U).reinterpret_as_int()
    state = state * 1664525U + 1013904223U
    let len = 3 + (state % 4U).reinterpret_as_int()
    let buf = StringBuilder()
    buf.write_string(lcg_prefixes[p_idx])
    for j = 0; j < len; j = j + 1 {
      state = state * 1664525U + 1013904223U
      let c_idx = (state % 40U).reinterpret_as_int()
      buf.write_string(alphabet[c_idx])
    }
    state = state * 1664525U + 1013904223U
    let t_idx = (state % 10U).reinterpret_as_int()
    buf.write_string(utf8_tails[t_idx])
    let candidate = buf.to_string()
    let before = vocab.length()
    push_unique_token(vocab, seen, size, candidate)
    if vocab.length() == before {
      attempts += 1
      if attempts > 32 {
        push_unique_token(vocab, seen, size, "tok_\{vocab.length()}")
        attempts = 0
      }
    } else {
      attempts = 0
    }
  }
  vocab
}
