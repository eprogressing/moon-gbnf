///|
fn format_ids(ids : Array[Int32]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < ids.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(", ")
    }
    buf.write_string("\{ids[i]}")
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn main {
  let schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "tool": { "enum": ["weather", "search"] },
    #|    "city": { "type": "string", "minLength": 2, "maxLength": 20 },
    #|    "date": { "type": "string", "format": "date" }
    #|  },
    #|  "required": ["tool", "city", "date"]
    #|}
  println("=== moon-gbnf Demo: JSON Schema -> GBNF -> Constrained Decoding ===")
  let gbnf_text = match @gbnf.json_schema_to_gbnf(schema) {
    Ok(text) => text
    Err(e) => {
      println("Schema compilation error: \{e}")
      return
    }
  }
  println("\n[1] Generated GBNF Grammar:")
  println(gbnf_text)

  let cg = match @gbnf.compile(gbnf_text) {
    Ok(c) => c
    Err(e) => {
      println("GBNF compile error: \{e}")
      return
    }
  }
  let samples = [
    "{\"tool\": \"weather\", \"city\": \"Shenzhen\", \"date\": \"2026-12-05\"}",
    "{\"tool\": \"delete\", \"city\": \"Shenzhen\", \"date\": \"2026-12-05\"}", "{\"tool\": \"search\", \"city\": \"X\", \"date\": \"2026-12-05\"}",
    "{\"tool\": \"weather\", \"city\": \"Beijing\", \"date\": \"2026-13-99\"}",
  ]
  println("\n[2] Structured Output Validation:")
  for s in samples {
    let ok = cg.matches(s)
    let tag = if ok { "ACCEPT" } else { "REJECT" }
    println("  [\{tag}] \{s}")
  }

  println("\n[3] Token-Level Vocab Masking Demo:")
  let vocab = [
    "<eos>", "{\"tool\": \"", "weather", "invalid_tool", "\", \"city\": \"Shenzhen\", \"date\": \"2026-12-05\"}",
  ]
  let st = @gbnf.GrammarState::new(cg)
  println(
    "  Step 0 allowed token IDs: \{format_ids(st.allowed_token_ids(vocab, eos_token_id=0))}",
  )
  let _ = st.accept_str(vocab[1])
  println(
    "  Step 1 allowed token IDs: \{format_ids(st.allowed_token_ids(vocab, eos_token_id=0))}",
  )
  let _ = st.accept_str(vocab[2])
  println(
    "  Step 2 allowed token IDs: \{format_ids(st.allowed_token_ids(vocab, eos_token_id=0))}",
  )
  let _ = st.accept_str(vocab[4])
  println(
    "  Step 3 complete=\{st.is_complete()}, allowed token IDs: \{format_ids(st.allowed_token_ids(vocab, eos_token_id=0))}",
  )
}
