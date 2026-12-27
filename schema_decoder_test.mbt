///|
test "schema_decoder: dual-layer auto-routing PureGbnf vs StatefulLayer2" {
  // 1. Provably exact Draft 2020-12 CFG schema -> PureGbnf automatically
  let exact_cfg = "{\"type\":\"string\",\"minLength\":1,\"maxLength\":16}"
  let dec_exact = @moon-gbnf.SchemaDecoder::new(exact_cfg).unwrap()
  assert_eq(dec_exact.mode(), @moon-gbnf.DecoderMode::PureGbnf)
  assert_eq(Show::to_string(dec_exact.mode()), "PureGbnf")
  assert_true(dec_exact.matches("\"alice\""))
  assert_false(dec_exact.matches("\"\""))
  assert_true(dec_exact.active_stack_count() > 0)

  // Object schema defaults to StatefulLayer2 (preserving arbitrary key order & escaped keys),
  // while opt-in `canonical_layer1=true` routes to PureGbnf for canonical LLM tool calling.
  let cfg_schema =
    #|{
    #|  "type": "object",
    #|  "properties": { "name": { "type": "string" } },
    #|  "required": ["name"],
    #|  "additionalProperties": false
    #|}
  let dec_default_obj = @moon-gbnf.SchemaDecoder::new(cfg_schema).unwrap()
  assert_eq(dec_default_obj.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_default_obj.matches("{\"name\":\"alice\"}"))
  assert_true(dec_default_obj.matches("{\"\\u006eame\":\"alice\"}"))
  assert_false(dec_default_obj.matches("{\"name\":123}"))

  let dec_cfg = @moon-gbnf.SchemaDecoder::new(cfg_schema, canonical_layer1=true).unwrap()
  assert_eq(dec_cfg.mode(), @moon-gbnf.DecoderMode::PureGbnf)
  assert_true(dec_cfg.matches("{\"name\":\"alice\"}"))
  assert_false(dec_cfg.matches("{\"name\":123}"))
  assert_true(dec_cfg.active_stack_count() > 0)

  // force_layer2=true forces StatefulLayer2 even for exact CFG schema
  let dec_forced = @moon-gbnf.SchemaDecoder::new(exact_cfg, force_layer2=true).unwrap()
  assert_eq(dec_forced.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_eq(Show::to_string(dec_forced.mode()), "StatefulLayer2")
  assert_true(dec_forced.matches("\"alice\""))
  assert_false(dec_forced.matches("\"\""))

  // 2. Non-CFG schemas automatically upgrade to StatefulLayer2
  let layer2_schemas : Array[String] = [
    "{\"type\":\"array\",\"uniqueItems\":true}", "{\"type\":\"number\",\"multipleOf\":0.25}",
    "{\"oneOf\":[{\"type\":\"integer\",\"multipleOf\":3},{\"type\":\"integer\",\"multipleOf\":5}]}",
    "{\"not\":{\"const\":\"forbidden\"}}", "{\"if\":{\"properties\":{\"kind\":{\"const\":\"a\"}}},\"then\":{\"required\":[\"x\"]},\"else\":{\"required\":[\"y\"]}}",
    "{\"type\":\"object\",\"dependentRequired\":{\"credit_card\":[\"billing_address\"]}}",
    "{\"type\":\"object\",\"properties\":{\"a\":{\"type\":\"integer\"}},\"unevaluatedProperties\":false}",
    "{\"type\":\"string\",\"format\":\"email\",\"minLength\":8}", "false",
  ]
  for s in layer2_schemas {
    let dec = @moon-gbnf.SchemaDecoder::new(s).unwrap()
    assert_eq(dec.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  }

  // 3. Draft 2020-12 `format` is annotation-only when `format_assertion=false`
  //    and enforced when `format_assertion=true` — both route cleanly to StatefulLayer2.
  let date_schema = "{\"type\":\"string\",\"format\":\"date\"}"
  let dec_date_annot = @moon-gbnf.SchemaDecoder::new(date_schema).unwrap()
  assert_eq(dec_date_annot.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_date_annot.matches("\"not-a-date\""))
  let dec_date_l2 = @moon-gbnf.SchemaDecoder::new(
    date_schema,
    format_assertion=true,
  ).unwrap()
  assert_eq(dec_date_l2.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_false(dec_date_l2.matches("\"not-a-date\""))
  assert_true(dec_date_l2.matches("\"2024-02-29\""))
  assert_false(dec_date_l2.matches("\"2023-02-29\""))

  // 4. Property named "format" (not a schema keyword) does NOT block `canonical_layer1=true`
  let prop_named_format =
    #|{
    #|  "type": "object",
    #|  "properties": { "format": { "type": "string" } },
    #|  "required": ["format"],
    #|  "additionalProperties": false
    #|}
  let dec_prop_fmt = @moon-gbnf.SchemaDecoder::new(
    prop_named_format,
    format_assertion=true,
    canonical_layer1=true,
  ).unwrap()
  assert_eq(dec_prop_fmt.mode(), @moon-gbnf.DecoderMode::PureGbnf)

  // 5. Invalid schema JSON / non-schema errors
  match @moon-gbnf.SchemaDecoder::new("{bad json") {
    Err(@moon-gbnf.SchemaError::InvalidJson(_)) => ()
    _ => fail("expected InvalidJson")
  }
  match @moon-gbnf.SchemaDecoder::new("123") {
    Err(@moon-gbnf.SchemaError::UnsupportedSchema(_)) => ()
    _ => fail("expected UnsupportedSchema")
  }
}

///|
test "schema_decoder: mid-stream uniqueItems pruning with exact numeric equality" {
  let schema = "{\"type\":\"array\",\"uniqueItems\":true}"
  let dec = @moon-gbnf.SchemaDecoder::new(schema).unwrap()
  assert_eq(dec.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)

  assert_true(dec.accept_str("[1,"))
  assert_false(dec.is_complete())

  let vocab = [
    "<eos>", // 0
     "1]", // 1 (duplicate 1 -> pruned!)
     "1,", // 2 (duplicate 1 -> pruned!)
     "1.0,", // 3 (exact decimal equality 1 == 1.0 -> pruned!)
     "1e0]", // 4 (exact decimal equality 1 == 1e0 -> pruned!)
     "2]", // 5 (distinct -> allowed!)
     "2,", // 6 (distinct -> allowed!)
     "10]", // 7 (distinct -> allowed!)
  ]
  let mask = dec.mask_vocab(vocab, eos_token_id=0)
  assert_eq(mask, [false, false, false, false, false, true, true, true])
  assert_eq(dec.allowed_token_ids(vocab, eos_token_id=0), [5, 6, 7])

  // Direct accept_str rejects duplicates and records diagnostic without mutating state
  assert_false(dec.accept_str("1]"))
  match dec.last_error() {
    Some(msg) => assert_true(msg.contains("uniqueItems"))
    None => fail("expected uniqueItems last_error")
  }
  assert_false(dec.accept_str("1.0,"))
  // State was NOT corrupted — feeding "2]" still succeeds!
  assert_true(dec.accept_str("2]"))
  assert_eq(dec.last_error(), None)
  assert_true(dec.is_complete())
  // Now EOS is allowed!
  assert_eq(dec.allowed_token_ids(vocab, eos_token_id=0), [0])
}

///|
test "schema_decoder: mid-stream maxProperties, propertyNames, additionalProperties, duplicate keys" {
  // 1. maxProperties: 1 — rejects `,` immediately after the first property value!
  let dec_max = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"object\",\"maxProperties\":1}",
  ).unwrap()
  assert_eq(dec_max.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_max.accept_str("{\"a\":1"))
  assert_false(dec_max.accept_str(","))
  match dec_max.last_error() {
    Some(msg) => assert_true(msg.contains("maxProperties"))
    None => fail("expected maxProperties error")
  }
  assert_false(dec_max.can_accept_str(",\"c\""))
  assert_true(dec_max.accept_str("}"))
  assert_true(dec_max.is_complete())

  // 2. propertyNames: pattern ^[a-z]+$
  let dec_pn = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"object\",\"propertyNames\":{\"pattern\":\"^[a-z]+$\"}}",
  ).unwrap()
  assert_true(dec_pn.accept_str("{"))
  let vocab_pn = ["<eos>", "\"BAD\"", "\"123\"", "\"good\"", "}"]
  assert_eq(dec_pn.allowed_token_ids(vocab_pn, eos_token_id=0), [3, 4])
  assert_false(dec_pn.accept_str("\"BAD\""))
  match dec_pn.last_error() {
    Some(msg) => assert_true(msg.contains("propertyNames"))
    None => fail("expected propertyNames error")
  }
  assert_true(dec_pn.accept_str("\"good\":42}"))
  assert_true(dec_pn.is_complete())

  // 3. additionalProperties: false (forced Layer 2)
  let ap_schema =
    #|{
    #|  "type": "object",
    #|  "properties": { "a": { "type": "integer" }, "b": { "type": "string" } },
    #|  "additionalProperties": false
    #|}
  let dec_ap = @moon-gbnf.SchemaDecoder::new(ap_schema, force_layer2=true).unwrap()
  assert_true(dec_ap.accept_str("{"))
  // Undeclared key "extra" rejected immediately at key close
  assert_false(dec_ap.accept_str("\"extra\""))
  match dec_ap.last_error() {
    Some(msg) => assert_true(msg.contains("additionalProperties"))
    None => fail("expected additionalProperties error")
  }
  // Arbitrary key order: "b" then "a" BOTH accepted!
  assert_true(dec_ap.accept_str("\"b\":\"hi\",\"a\":7}"))
  assert_true(dec_ap.is_complete())
  assert_true(dec_ap.matches("{\"a\":1,\"b\":\"ok\"}"))
  assert_true(dec_ap.matches("{\"b\":\"ok\",\"a\":1}"))

  // 4. Duplicate object key rejected immediately at key close
  let dec_dup = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"object\"}",
    force_layer2=true,
  ).unwrap()
  assert_true(dec_dup.accept_str("{\"x\":1,"))
  assert_false(dec_dup.accept_str("\"x\""))
  match dec_dup.last_error() {
    Some(msg) => assert_true(msg.contains("Duplicate object key"))
    None => fail("expected duplicate key error")
  }
  assert_true(dec_dup.accept_str("\"y\":2}"))
  assert_true(dec_dup.is_complete())
}

///|
test "schema_decoder: mid-stream nested multipleOf and not pruning" {
  // 1. multipleOf: 0.25 on nested property {"x": ...}
  let mul_schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "x": { "type": "number", "multipleOf": 0.25 },
    #|    "y": { "type": "string", "not": { "const": "forbidden" } }
    #|  }
    #|}
  let dec = @moon-gbnf.SchemaDecoder::new(mul_schema).unwrap()
  assert_eq(dec.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec.accept_str("{\"x\":"))

  // 0.3, is rejected immediately when ',' closes the number!
  assert_false(dec.accept_str("0.3,"))
  match dec.last_error() {
    Some(msg) => assert_true(msg.contains("multipleOf"))
    None => fail("expected multipleOf error")
  }
  // State rolled back -> 0.75, succeeds!
  assert_true(dec.accept_str("0.75,\"y\":"))

  // "forbidden" is rejected immediately at closing quote!
  assert_false(dec.accept_str("\"forbidden\""))
  match dec.last_error() {
    Some(msg) => assert_true(msg.contains("not"))
    None => fail("expected not error")
  }
  // State rolled back -> "allowed" succeeds!
  assert_true(dec.accept_str("\"allowed\"}"))
  assert_true(dec.is_complete())
}

///|
test "schema_decoder: overlapping oneOf with EOS gating and root number validation" {
  let oneof_schema =
    #|{
    #|  "oneOf": [
    #|    { "type": "integer", "multipleOf": 3 },
    #|    { "type": "integer", "multipleOf": 5 }
    #|  ]
    #|}
  let dec = @moon-gbnf.SchemaDecoder::new(oneof_schema).unwrap()
  assert_eq(dec.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)

  assert_true(dec.matches("3"))
  assert_true(dec.matches("5"))
  assert_true(dec.matches("9"))
  assert_true(dec.matches("10"))
  assert_false(dec.matches("15"))
  assert_false(dec.matches("7"))
  assert_true(dec.matches("153"))

  // Incremental EOS gating on root number:
  // "15" is a valid prefix (could become "153"), so accept_str("15") succeeds,
  // but is_complete() is FALSE, so EOS is MASKED OUT and trailing space is REJECTED!
  let vocab = ["<eos>", "3", " ", "0"]
  assert_true(dec.accept_str("15"))
  assert_false(dec.is_complete())
  match dec.validate_current() {
    Some(Ok(res)) => assert_false(res.valid)
    _ => fail("expected Some(Ok(invalid)) for 15")
  }
  // EOS (0) is forbidden; "3" (makes 153 -> valid prefix) allowed; " " (closes 15) forbidden!
  assert_eq(dec.mask_vocab(vocab, eos_token_id=0), [false, true, false, true])
  assert_false(dec.accept_char(' '))

  // Extending "15" with "3" -> "153" (divisible by 3, not 5) -> now complete & EOS allowed!
  assert_true(dec.accept_char('3'))
  assert_true(dec.is_complete())
  assert_eq(dec.mask_vocab(vocab, eos_token_id=0)[0], true)
  match dec.validate_current() {
    Some(Ok(res)) => assert_true(res.valid)
    _ => fail("expected Some(Ok(valid)) for 153")
  }

  // Inside an array container, 15 is rejected immediately at closing delimiter!
  let arr_oneof = "{\"type\":\"array\",\"items\":\{oneof_schema}}"
  let dec_arr = @moon-gbnf.SchemaDecoder::new(arr_oneof).unwrap()
  assert_true(dec_arr.accept_str("[3,"))
  assert_false(dec_arr.accept_str("15]"))
  assert_true(dec_arr.accept_str("5]"))
  assert_true(dec_arr.is_complete())
}

///|
test "schema_decoder: dependentRequired, if/then/else, unevaluatedProperties, maxContains" {
  // 1. dependentRequired
  let dep_schema =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "credit_card": { "type": "string" },
    #|    "billing_address": { "type": "string" }
    #|  },
    #|  "dependentRequired": {
    #|    "credit_card": ["billing_address"]
    #|  }
    #|}
  let dec_dep = @moon-gbnf.SchemaDecoder::new(dep_schema).unwrap()
  assert_true(dec_dep.accept_str("{\"credit_card\":\"1234\""))
  // Closing '}' without billing_address is rejected immediately!
  assert_false(dec_dep.accept_char('}'))
  assert_false(dec_dep.is_complete())
  // Adding billing_address then '}' succeeds!
  assert_true(dec_dep.accept_str(",\"billing_address\":\"NY\"}"))
  assert_true(dec_dep.is_complete())

  // 2. if/then/else
  let ite_schema =
    #|{
    #|  "type": "object",
    #|  "if": { "properties": { "country": { "const": "US" } }, "required": ["country"] },
    #|  "then": { "properties": { "postal": { "pattern": "^[0-9]{5}$" } }, "required": ["postal"] },
    #|  "else": { "properties": { "postal": { "pattern": "^[A-Z0-9 -]+$" } } }
    #|}
  let dec_ite = @moon-gbnf.SchemaDecoder::new(ite_schema).unwrap()
  assert_true(dec_ite.matches("{\"country\":\"US\",\"postal\":\"10001\"}"))
  assert_false(dec_ite.matches("{\"country\":\"US\",\"postal\":\"ABCDE\"}"))
  assert_true(dec_ite.matches("{\"country\":\"CA\",\"postal\":\"K1A 0B1\"}"))

  // 3. unevaluatedProperties: false across allOf branches
  let uneval_schema =
    #|{
    #|  "type": "object",
    #|  "allOf": [
    #|    { "properties": { "a": { "type": "integer" } } },
    #|    { "properties": { "b": { "type": "string" } } }
    #|  ],
    #|  "unevaluatedProperties": false
    #|}
  let dec_uneval = @moon-gbnf.SchemaDecoder::new(uneval_schema).unwrap()
  assert_true(dec_uneval.matches("{\"a\":1,\"b\":\"ok\"}"))
  assert_true(dec_uneval.matches("{\"b\":\"ok\",\"a\":1}"))
  assert_false(dec_uneval.matches("{\"a\":1,\"b\":\"ok\",\"c\":true}"))

  // 4. contains + maxContains mid-stream pruning
  let mc_schema =
    #|{
    #|  "type": "array",
    #|  "contains": { "type": "integer" },
    #|  "minContains": 1,
    #|  "maxContains": 2
    #|}
  let dec_mc = @moon-gbnf.SchemaDecoder::new(mc_schema).unwrap()
  assert_true(dec_mc.accept_str("[1,2,"))
  // Third integer rejected immediately mid-stream!
  assert_false(dec_mc.accept_str("3]"))
  // Non-integer item is still allowed!
  assert_true(dec_mc.accept_str("\"ok\"]"))
  assert_true(dec_mc.is_complete())
}

///|
test "schema_decoder: format_assertion leap-year date and remote $ref" {
  // 1. Strict RFC 3339 leap-year date validation
  let date_schema = "{\"type\":\"string\",\"format\":\"date\"}"
  let dec_date = @moon-gbnf.SchemaDecoder::new(
    date_schema,
    format_assertion=true,
  ).unwrap()
  assert_eq(dec_date.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_date.matches("\"2024-02-29\""))
  assert_false(dec_date.matches("\"2023-02-29\""))
  assert_false(dec_date.matches("\"2024-04-31\""))

  // Nested property with format_assertion rejects invalid leap day mid-stream!
  let obj_date_schema =
    #|{
    #|  "type": "object",
    #|  "properties": { "birthday": { "type": "string", "format": "date" } }
    #|}
  let dec_obj_date = @moon-gbnf.SchemaDecoder::new(
    obj_date_schema,
    format_assertion=true,
  ).unwrap()
  assert_true(dec_obj_date.accept_str("{\"birthday\":"))
  assert_false(dec_obj_date.accept_str("\"2023-02-29\""))
  assert_true(dec_obj_date.accept_str("\"2024-02-29\"}"))
  assert_true(dec_obj_date.is_complete())

  // 2. Remote schema $ref resolution
  let remotes : Map[String, String] = Map([])
  remotes["https://example.com/pos-int.json"] = "{\"type\":\"integer\",\"minimum\":1}"
  let root_remote = "{\"type\":\"object\",\"properties\":{\"count\":{\"$ref\":\"https://example.com/pos-int.json\"}},\"required\":[\"count\"]}"
  let dec_rem = @moon-gbnf.SchemaDecoder::new(root_remote, remotes~).unwrap()
  assert_eq(dec_rem.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_true(dec_rem.matches("{\"count\":5}"))
  assert_false(dec_rem.matches("{\"count\":0}"))
}

///|
test "schema_decoder: false schema, transactional rollback, clone, reset, PureGbnf parity" {
  // 1. Boolean false schema rejects every token and EOS
  let dec_false = @moon-gbnf.SchemaDecoder::new("false").unwrap()
  assert_eq(dec_false.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  assert_false(dec_false.is_complete())
  assert_eq(dec_false.allowed_ranges(), [])
  assert_eq(dec_false.active_stack_count(), 0)
  assert_false(dec_false.accept_char('{'))
  assert_false(dec_false.accept_codepoint('1'.to_int()))
  assert_false(dec_false.accept_str("null"))
  assert_false(dec_false.can_accept_codepoint('1'.to_int()))
  assert_false(dec_false.can_accept_str("true"))
  assert_false(dec_false.matches("null"))
  assert_eq(dec_false.validate_current(), None)
  let vocab = ["<eos>", "null", "1", "{}"]
  assert_eq(dec_false.mask_vocab(vocab, eos_token_id=0), [
    false, false, false, false,
  ])
  assert_eq(dec_false.allowed_token_ids(vocab, eos_token_id=0), [])
  // Resetting false schema keeps it dead!
  dec_false.reset()
  assert_false(dec_false.accept_str("1"))
  assert_false(dec_false.is_complete())

  // 2. Transactional rollback & clone divergence in StatefulLayer2
  let dec = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"array\",\"uniqueItems\":true,\"maxItems\":2}",
  ).unwrap()
  assert_true(dec.accept_str("[1,"))
  let branch_a = dec.clone()
  let branch_b = dec.clone()

  // Branch A hits failed accept_str ("1]") and rolls back cleanly, then accepts "2]"
  assert_false(branch_a.accept_str("1]"))
  assert_true(branch_a.accept_str("2]"))
  assert_true(branch_a.is_complete())

  // Branch B independently accepts "3]"
  assert_true(branch_b.accept_str("3]"))
  assert_true(branch_b.is_complete())

  // Original decoder is untouched at "[1," and can be reset
  assert_false(dec.is_complete())
  assert_true(dec.can_accept_codepoint('2'.to_int()))
  assert_false(dec.can_accept_codepoint(-1))
  assert_false(dec.accept_codepoint(0xD800))
  dec.reset()
  assert_true(dec.accept_str("[9]"))
  assert_true(dec.is_complete())

  // 3. PureGbnf mode full method coverage (accept_codepoint, mask_vocab, eos_token_id, validate_current, clone, reset)
  let dec_l1 = @moon-gbnf.SchemaDecoder::new("{\"type\":\"boolean\"}").unwrap()
  assert_eq(dec_l1.mode(), @moon-gbnf.DecoderMode::PureGbnf)
  let vocab_bool = ["<eos>", "true", "false", "null", "tr", "ue"]
  assert_eq(dec_l1.allowed_token_ids(vocab_bool, eos_token_id=0), [1, 2, 4])
  assert_eq(dec_l1.validate_current(), None)
  let dec_l1_copy = dec_l1.clone()
  assert_true(dec_l1.accept_codepoint('t'.to_int()))
  assert_true(dec_l1.accept_char('r'))
  assert_false(dec_l1.accept_str("xx"))
  assert_true(dec_l1.accept_str("ue"))
  assert_true(dec_l1.is_complete())
  assert_eq(dec_l1.allowed_token_ids(vocab_bool, eos_token_id=0), [0])
  match dec_l1.validate_current() {
    Some(Ok(res)) => assert_true(res.valid)
    _ => fail("expected Some(Ok(valid)) in PureGbnf validate_current")
  }
  assert_false(dec_l1_copy.is_complete())
  assert_true(dec_l1_copy.accept_str("false"))
  assert_true(dec_l1_copy.is_complete())
  dec_l1.reset()
  assert_false(dec_l1.is_complete())
  assert_true(dec_l1.allowed_ranges().length() > 0)
}

///|
test "schema_decoder: prefixItems, patternProperties, allOf/$ref, dynamicRef, and non-mutating queries" {
  // 1. prefixItems + items tuple mid-stream pruning
  let tuple_schema =
    #|{
    #|  "type": "array",
    #|  "prefixItems": [
    #|    { "type": "string" },
    #|    { "type": "integer", "minimum": 10 }
    #|  ],
    #|  "items": { "type": "boolean" },
    #|  "maxItems": 3
    #|}
  let dec_tup = @moon-gbnf.SchemaDecoder::new(tuple_schema).unwrap()
  assert_eq(dec_tup.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  // Root domain GBNF allows '[' (and whitespace), not '{'
  assert_true(dec_tup.can_accept_codepoint('['.to_int()))
  assert_false(dec_tup.can_accept_codepoint('{'.to_int()))
  assert_true(dec_tup.accept_str("["))
  // Index 0 must be string: integer 5 rejected mid-stream at ','
  assert_false(dec_tup.accept_str("5,"))
  assert_true(dec_tup.accept_str("\"ok\","))
  // Index 1 must be integer >= 10: 5 rejected mid-stream at ','
  assert_false(dec_tup.accept_str("5,"))
  assert_true(dec_tup.accept_str("12,"))
  // Index 2 must match items (boolean): string rejected mid-stream!
  assert_false(dec_tup.accept_str("\"no\"]"))
  // Index 2 valid boolean accepted, but index 3 exceeds maxItems: 3!
  assert_true(dec_tup.accept_str("true"))
  assert_false(dec_tup.accept_str(",false]"))
  assert_true(dec_tup.accept_char(']'))
  assert_true(dec_tup.is_complete())

  // 2. patternProperties mid-stream key & value pruning
  let pat_schema =
    #|{
    #|  "type": "object",
    #|  "patternProperties": {
    #|    "^num_": { "type": "integer" },
    #|    "^ban_": false
    #|  },
    #|  "additionalProperties": { "type": "string" }
    #|}
  let dec_pat = @moon-gbnf.SchemaDecoder::new(pat_schema).unwrap()
  assert_true(dec_pat.accept_str("{"))
  // "^ban_": false rejects key immediately at key close!
  assert_false(dec_pat.accept_str("\"ban_x\""))
  // "^num_" requires integer value
  assert_true(dec_pat.accept_str("\"num_a\":"))
  assert_false(dec_pat.accept_str("\"not_int\""))
  assert_true(dec_pat.accept_str("42,"))
  // Non-matching key falls through to additionalProperties: string
  assert_true(dec_pat.accept_str("\"other\":"))
  assert_false(dec_pat.accept_str("99}"))
  assert_true(dec_pat.accept_str("\"hello\"}"))
  assert_true(dec_pat.is_complete())

  // 3. $dynamicAnchor / $dynamicRef soundness (zero false rejections when outer overrides inner!)
  let dyn_inner =
    #|{
    #|  "$id": "https://example.com/inner",
    #|  "$defs": {
    #|    "default_item": { "$dynamicAnchor": "item", "type": "string" }
    #|  },
    #|  "type": "object",
    #|  "properties": {
    #|    "val": { "$dynamicRef": "#item" }
    #|  }
    #|}
  let dyn_outer =
    #|{
    #|  "$id": "https://example.com/outer",
    #|  "$defs": {
    #|    "override_item": { "$dynamicAnchor": "item", "type": "integer" }
    #|  },
    #|  "$ref": "https://example.com/inner"
    #|}
  let remotes : Map[String, String] = Map([])
  remotes["https://example.com/inner"] = dyn_inner
  let dec_dyn = @moon-gbnf.SchemaDecoder::new(dyn_outer, remotes~).unwrap()
  assert_eq(dec_dyn.mode(), @moon-gbnf.DecoderMode::StatefulLayer2)
  // Outer overrides #item to integer: {"val":42} MUST be accepted, {"val":"hi"} MUST be rejected!
  assert_true(dec_dyn.matches("{\"val\":42}"))
  assert_false(dec_dyn.matches("{\"val\":\"hi\"}"))

  // 4. Non-mutating queries do NOT overwrite last_error or state
  let dec_nm = @moon-gbnf.SchemaDecoder::new(
    "{\"type\":\"array\",\"uniqueItems\":true}",
  ).unwrap()
  assert_true(dec_nm.accept_str("[1,"))
  assert_false(dec_nm.accept_str("1]"))
  let err_before = dec_nm.last_error()
  assert_true(err_before is Some(_))
  // Calling non-mutating queries must preserve last_error and state
  assert_true(dec_nm.can_accept_str("2]"))
  assert_false(dec_nm.can_accept_str("1]"))
  assert_true(dec_nm.matches("[7,8]"))
  assert_eq(dec_nm.last_error(), err_before)
  assert_true(dec_nm.accept_str("2]"))
  assert_eq(dec_nm.last_error(), None)
  assert_true(dec_nm.is_complete())
}
