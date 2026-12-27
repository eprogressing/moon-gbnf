// Copyright 2026 eprogressing
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
test "parse_cli_args defaults and basic subcommands" {
  assert_eq(parse_cli_args([]), Ok(Demo))
  assert_eq(parse_cli_args(["demo"]), Ok(Demo))
  assert_eq(parse_cli_args(["help"]), Ok(Help))
  assert_eq(parse_cli_args(["--help"]), Ok(Help))
  assert_eq(parse_cli_args(["-h"]), Ok(Help))
  assert_eq(parse_cli_args(["bench"]), Ok(Bench))
  assert_eq(
    parse_cli_args(["validate", "root ::= \"ok\""]),
    Ok(Validate("root ::= \"ok\"")),
  )
  assert_eq(
    parse_cli_args(["validate", "--gbnf", "root ::= \"ok\""]),
    Ok(Validate("root ::= \"ok\"")),
  )
  assert_eq(
    parse_cli_args(["schema", "{\"type\":\"integer\"}"]),
    Ok(Schema("{\"type\":\"integer\"}")),
  )
  assert_eq(
    parse_cli_args(["schema", "--schema", "{\"type\":\"string\"}"]),
    Ok(Schema("{\"type\":\"string\"}")),
  )
}

///|
test "parse_cli_args decode and mask including leading-dash text" {
  assert_eq(
    parse_cli_args(["decode", "root ::= \"-\" [0-9]+", "-1"]),
    Ok(Decode("root ::= \"-\" [0-9]+", "-1", false, false, false)),
  )
  assert_eq(
    parse_cli_args(["decode", "--schema", "{\"type\":\"integer\"}", "-42"]),
    Ok(Decode("{\"type\":\"integer\"}", "-42", true, false, false)),
  )
  assert_eq(
    parse_cli_args(["decode", "root ::= \"a\"?", ""]),
    Ok(Decode("root ::= \"a\"?", "", false, false, false)),
  )
  assert_eq(
    parse_cli_args([
      "mask", "root ::= \"ab\"", "a", "[\"<eos>\",\"a\",\"b\"]", "--eos", "0",
    ]),
    Ok(
      Mask(
        "root ::= \"ab\"",
        "a",
        "[\"<eos>\",\"a\",\"b\"]",
        Some(0),
        false,
        false,
        false,
      ),
    ),
  )
}

///|
test "parse_cli_args rejects unknown subcommands, missing args, and --file" {
  assert_true(parse_cli_args(["unknown_cmd"]) is Err(_))
  assert_true(parse_cli_args(["validate"]) is Err(_))
  assert_true(parse_cli_args(["schema"]) is Err(_))
  assert_true(parse_cli_args(["decode", "root ::= \"a\""]) is Err(_))
  assert_true(parse_cli_args(["mask", "root ::= \"a\"", "a"]) is Err(_))
  assert_true(parse_cli_args(["--file", "grammar.gbnf"]) is Err(_))
  assert_true(parse_cli_args(["validate", "--file", "grammar.gbnf"]) is Err(_))
  assert_true(parse_cli_args(["schema", "--file", "schema.json"]) is Err(_))
  assert_true(
    parse_cli_args(["decode", "--file", "grammar.gbnf", "hi"]) is Err(_),
  )
}

///|
test "execute_cli demo and help output contracts" {
  let demo_res = execute_cli(Demo)
  assert_eq(demo_res.exit_code, 0)
  assert_true(
    demo_res.stdout.contains(
      "=== moon-gbnf Demo: JSON Schema -> GBNF -> Constrained Decoding ===",
    ),
  )
  assert_true(demo_res.stdout.contains("[ACCEPT]"))
  assert_true(demo_res.stdout.contains("[REJECT]"))
  assert_true(demo_res.stdout.contains("allowed token IDs"))

  let help_res = execute_cli(Help)
  assert_eq(help_res.exit_code, 0)
  assert_true(!help_res.stdout.contains("=== moon-gbnf Demo"))
  assert_true(help_res.stdout.contains("demo"))
  assert_true(help_res.stdout.contains("validate"))
  assert_true(help_res.stdout.contains("validate-json"))
  assert_true(help_res.stdout.contains("schema"))
  assert_true(help_res.stdout.contains("decode"))
  assert_true(help_res.stdout.contains("mask"))
  assert_true(help_res.stdout.contains("bench"))
  assert_true(help_res.stdout.contains("--layer2"))
  assert_true(help_res.stdout.contains("--format-assertion"))
  assert_true(help_res.stdout.contains("$(cat"))
}

///|
test "execute_cli validate positive and negative diagnostics" {
  let ok_res = execute_cli(Validate("root ::= \"ok\" (\"!\" | \"?\")"))
  assert_eq(ok_res.exit_code, 0)
  assert_true(ok_res.stdout.contains("VALID"))
  assert_true(!ok_res.stdout.contains("error"))
  assert_true(!ok_res.stdout.contains("fail"))
  assert_true(!ok_res.stdout.contains("invalid"))

  let lr_res = execute_cli(Validate("root ::= root \"a\" | \"b\""))
  assert_eq(lr_res.exit_code, 1)
  assert_true(lr_res.stderr.contains("LeftRecursion"))
  assert_true(lr_res.stderr.contains("line 1"))

  let undef_res = execute_cli(Validate("root ::= missing_rule"))
  assert_eq(undef_res.exit_code, 1)
  assert_true(undef_res.stderr.contains("UndefinedRule"))
  assert_true(undef_res.stderr.contains("missing_rule"))

  let parse_res = execute_cli(Validate("root ::= \"unterminated"))
  assert_eq(parse_res.exit_code, 1)
  assert_true(parse_res.stderr.contains("ParseError"))
}

///|
test "execute_cli schema raw gbnf and error cases" {
  let schema =
    #|{
    #|  "allOf": [
    #|    { "type": "object", "properties": { "code": { "type": "string", "pattern": "^[A-Z]{2}$" } }, "required": ["code"] },
    #|    { "type": "object", "properties": { "n": { "type": "integer", "minimum": 1, "maximum": 9 } }, "required": ["n"] }
    #|  ],
    #|  "properties": { "code": true, "n": true },
    #|  "additionalProperties": false
    #|}
  let ok_res = execute_cli(Schema(schema))
  assert_eq(ok_res.exit_code, 0)
  assert_true(ok_res.stdout.contains("root ::="))
  assert_true(!ok_res.stdout.contains("Demo"))

  // Raw GBNF output must be directly validatable and decodable
  let val_res = execute_cli(Validate(ok_res.stdout))
  assert_eq(val_res.exit_code, 0)
  let dec_res = execute_cli(
    Decode(ok_res.stdout, "{\"code\":\"AB\",\"n\":5}", false, false, false),
  )
  assert_eq(dec_res.exit_code, 0)

  let bad_json = execute_cli(Schema("{bad-json"))
  assert_eq(bad_json.exit_code, 1)
  assert_true(bad_json.stderr.contains("SchemaError"))

  let backref = execute_cli(
    Schema("{\"type\":\"string\",\"pattern\":\"(a)\\\\1\"}"),
  )
  assert_eq(backref.exit_code, 1)
  assert_true(backref.stderr.contains("SchemaError"))
}

///|
test "execute_cli decode accept, reject, incomplete, and mask eos" {
  let gbnf = "root ::= \"-\" [0-9]+"
  let ok_res = execute_cli(Decode(gbnf, "-12", false, false, false))
  assert_eq(ok_res.exit_code, 0)
  assert_true(ok_res.stdout.contains("ACCEPT"))
  assert_true(!ok_res.stdout.contains("-12"))

  let inc_res = execute_cli(Decode(gbnf, "-", false, false, false))
  assert_eq(inc_res.exit_code, 1)
  assert_true(inc_res.stderr.contains("incomplete"))

  let rej_res = execute_cli(Decode(gbnf, "-x", false, false, false))
  assert_eq(rej_res.exit_code, 1)
  assert_true(rej_res.stderr.contains("REJECT"))

  let mask_mid = execute_cli(
    Mask(
      "root ::= \"ab\"",
      "a",
      "[\"<eos>\",\"a\",\"b\",\"ab\"]",
      None,
      false,
      false,
      false,
    ),
  )
  assert_eq(mask_mid.exit_code, 0)
  assert_true(mask_mid.stdout.contains("complete=false"))
  assert_true(mask_mid.stdout.contains("[2]"))

  let mask_done = execute_cli(
    Mask(
      "root ::= \"ab\"",
      "ab",
      "[\"<eos>\",\"a\",\"b\",\"ab\"]",
      None,
      false,
      false,
      false,
    ),
  )
  assert_eq(mask_done.exit_code, 0)
  assert_true(mask_done.stdout.contains("complete=true"))
  assert_true(mask_done.stdout.contains("[0]"))
}

///|
test "parse_cli_args and execute_cli regression for -- separator and flag-like positionals" {
  // 1. decode --gbnf 'root ::= "-" [0-9]+' -- -1
  let d1_cmd = parse_cli_args([
    "decode", "--gbnf", "root ::= \"-\" [0-9]+", "--", "-1",
  ])
  assert_eq(
    d1_cmd,
    Ok(Decode("root ::= \"-\" [0-9]+", "-1", false, false, false)),
  )
  match d1_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("ACCEPT"))
    }
    Err(_) => fail("expected Ok")
  }

  // 2. decode --gbnf 'root ::= "--"' -- "--"
  let d2_cmd = parse_cli_args([
    "decode", "--gbnf", "root ::= \"--\"", "--", "--",
  ])
  assert_eq(d2_cmd, Ok(Decode("root ::= \"--\"", "--", false, false, false)))
  match d2_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("ACCEPT"))
    }
    Err(_) => fail("expected Ok")
  }

  // 3. decode 'root ::= "--"' "--" (positional without -- separator)
  let d3_cmd = parse_cli_args(["decode", "root ::= \"--\"", "--"])
  assert_eq(d3_cmd, Ok(Decode("root ::= \"--\"", "--", false, false, false)))
  match d3_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("ACCEPT"))
    }
    Err(_) => fail("expected Ok")
  }

  // 4. decode --schema '{"type":"integer"}' -- -42
  let d4_cmd = parse_cli_args([
    "decode", "--schema", "{\"type\":\"integer\"}", "--", "-42",
  ])
  assert_eq(
    d4_cmd,
    Ok(Decode("{\"type\":\"integer\"}", "-42", true, false, false)),
  )
  match d4_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("ACCEPT"))
      assert_true(res.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"))
    }
    Err(_) => fail("expected Ok")
  }

  // 5. mask 'root ::= "--x"' -- '["<eos>","x"]' --eos 0
  let m1_cmd = parse_cli_args([
    "mask", "root ::= \"--x\"", "--", "[\"<eos>\",\"x\"]", "--eos", "0",
  ])
  assert_eq(
    m1_cmd,
    Ok(
      Mask(
        "root ::= \"--x\"",
        "--",
        "[\"<eos>\",\"x\"]",
        Some(0),
        false,
        false,
        false,
      ),
    ),
  )
  match m1_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("MASK:"))
      assert_true(res.stdout.contains("eos_token_id=0"))
      assert_true(res.stdout.contains("allowed_token_ids: [1]"))
    }
    Err(_) => fail("expected Ok")
  }

  // 6. mask 'root ::= "-h"' -h '["<eos>","-h"]'
  let m2_cmd = parse_cli_args([
    "mask", "root ::= \"-h\"", "-h", "[\"<eos>\",\"-h\"]",
  ])
  assert_eq(
    m2_cmd,
    Ok(
      Mask(
        "root ::= \"-h\"",
        "-h",
        "[\"<eos>\",\"-h\"]",
        None,
        false,
        false,
        false,
      ),
    ),
  )
  match m2_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("MASK:"))
      assert_true(res.stdout.contains("complete=true"))
      assert_true(res.stdout.contains("allowed_token_ids: [0]"))
    }
    Err(_) => fail("expected Ok")
  }

  // 7. mask 'root ::= "-f"' -f '["<eos>","-f"]'
  let m3_cmd = parse_cli_args([
    "mask", "root ::= \"-f\"", "-f", "[\"<eos>\",\"-f\"]",
  ])
  assert_eq(
    m3_cmd,
    Ok(
      Mask(
        "root ::= \"-f\"",
        "-f",
        "[\"<eos>\",\"-f\"]",
        None,
        false,
        false,
        false,
      ),
    ),
  )
  match m3_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("MASK:"))
      assert_true(res.stdout.contains("complete=true"))
      assert_true(res.stdout.contains("allowed_token_ids: [0]"))
    }
    Err(_) => fail("expected Ok")
  }

  // 8. mask 'root ::= "--eos"' "--eos" '["<eos>","--eos"]'
  let m4_cmd = parse_cli_args([
    "mask", "root ::= \"--eos\"", "--eos", "[\"<eos>\",\"--eos\"]",
  ])
  assert_eq(
    m4_cmd,
    Ok(
      Mask(
        "root ::= \"--eos\"",
        "--eos",
        "[\"<eos>\",\"--eos\"]",
        None,
        false,
        false,
        false,
      ),
    ),
  )
  match m4_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("MASK:"))
      assert_true(res.stdout.contains("complete=true"))
      assert_true(res.stdout.contains("allowed_token_ids: [0]"))
    }
    Err(_) => fail("expected Ok")
  }

  // 9. mask --gbnf 'root ::= "--"' -- -- '["<eos>","--"]' --eos 0
  let m5_cmd = parse_cli_args([
    "mask", "--gbnf", "root ::= \"--\"", "--", "--", "[\"<eos>\",\"--\"]", "--eos",
    "0",
  ])
  assert_eq(
    m5_cmd,
    Ok(
      Mask(
        "root ::= \"--\"",
        "--",
        "[\"<eos>\",\"--\"]",
        Some(0),
        false,
        false,
        false,
      ),
    ),
  )
  match m5_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("MASK:"))
      assert_true(res.stdout.contains("eos_token_id=0"))
      assert_true(res.stdout.contains("complete=true"))
      assert_true(res.stdout.contains("allowed_token_ids: [0]"))
    }
    Err(_) => fail("expected Ok")
  }

  // 10. mask -- 'root ::= "--eos"' "--eos" '["<eos>","--eos"]' --eos 0
  let m6_cmd = parse_cli_args([
    "mask", "--", "root ::= \"--eos\"", "--eos", "[\"<eos>\",\"--eos\"]", "--eos",
    "0",
  ])
  assert_eq(
    m6_cmd,
    Ok(
      Mask(
        "root ::= \"--eos\"",
        "--eos",
        "[\"<eos>\",\"--eos\"]",
        Some(0),
        false,
        false,
        false,
      ),
    ),
  )
  match m6_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("MASK:"))
      assert_true(res.stdout.contains("eos_token_id=0"))
      assert_true(res.stdout.contains("complete=true"))
    }
    Err(_) => fail("expected Ok")
  }
}

///|
test "parse_cli_args validate-json and Layer 2 flags before/after positionals" {
  assert_eq(
    parse_cli_args(["validate-json", "{\"type\":\"integer\"}", "42"]),
    Ok(ValidateJson("{\"type\":\"integer\"}", "42", false)),
  )
  assert_eq(
    parse_cli_args([
      "validate-json", "{\"type\":\"string\",\"format\":\"date\"}", "\"2024-02-29\"",
      "--format-assertion",
    ]),
    Ok(
      ValidateJson(
        "{\"type\":\"string\",\"format\":\"date\"}", "\"2024-02-29\"", true,
      ),
    ),
  )
  assert_eq(
    parse_cli_args([
      "validate-json", "--format-assertion", "{\"type\":\"string\",\"format\":\"date\"}",
      "\"2023-02-29\"",
    ]),
    Ok(
      ValidateJson(
        "{\"type\":\"string\",\"format\":\"date\"}", "\"2023-02-29\"", true,
      ),
    ),
  )
  assert_eq(
    parse_cli_args([
      "validate-json", "{\"type\":\"integer\"}", "--", "-42", "--format-assertion",
    ]),
    Ok(ValidateJson("{\"type\":\"integer\"}", "-42", true)),
  )
  assert_true(
    parse_cli_args(["validate-json", "{\"type\":\"integer\"}"]) is Err(_),
  )
  assert_true(
    parse_cli_args(["validate-json", "--file", "s.json", "{}"]) is Err(_),
  )
  assert_eq(parse_cli_args(["validate-json", "--help"]), Ok(Help))

  // decode flags before, between, and after positionals
  assert_eq(
    parse_cli_args([
      "decode", "--layer2", "--format-assertion", "--schema", "{\"type\":\"integer\"}",
      "7",
    ]),
    Ok(Decode("{\"type\":\"integer\"}", "7", true, true, true)),
  )
  assert_eq(
    parse_cli_args([
      "decode", "--schema", "{\"type\":\"integer\"}", "--layer2", "-7", "--format-assertion",
    ]),
    Ok(Decode("{\"type\":\"integer\"}", "-7", true, true, true)),
  )
  assert_eq(
    parse_cli_args([
      "decode", "--schema", "{\"type\":\"integer\"}", "--", "-7", "--layer2",
    ]),
    Ok(Decode("{\"type\":\"integer\"}", "-7", true, true, false)),
  )

  // mask flags before, between, and after positionals with --eos
  assert_eq(
    parse_cli_args([
      "mask", "--layer2", "--schema", "{\"type\":\"integer\"}", "", "[\"<eos>\",\"1\"]",
      "--eos", "0", "--format-assertion",
    ]),
    Ok(
      Mask(
        "{\"type\":\"integer\"}",
        "",
        "[\"<eos>\",\"1\"]",
        Some(0),
        true,
        true,
        true,
      ),
    ),
  )
  assert_eq(
    parse_cli_args([
      "mask", "--schema", "{\"type\":\"integer\"}", "--format-assertion", "--", "-",
      "[\"<eos>\",\"1\"]", "--layer2", "--eos", "0",
    ]),
    Ok(
      Mask(
        "{\"type\":\"integer\"}",
        "-",
        "[\"<eos>\",\"1\"]",
        Some(0),
        true,
        true,
        true,
      ),
    ),
  )
}

///|
test "execute_cli validate-json Draft 2020-12 valid, invalid, format-assertion, and errors" {
  // 1. Overlapping oneOf
  let oneof_schema =
    #|{
    #|  "oneOf": [
    #|    { "type": "integer", "multipleOf": 3 },
    #|    { "type": "integer", "multipleOf": 5 }
    #|  ]
    #|}
  let oneof_ok = execute_cli(ValidateJson(oneof_schema, "9", false))
  assert_eq(oneof_ok.exit_code, 0)
  assert_true(oneof_ok.stdout.contains("VALID"))
  assert_true(oneof_ok.stdout.contains("Draft 2020-12"))

  let oneof_bad = execute_cli(ValidateJson(oneof_schema, "15", false))
  assert_eq(oneof_bad.exit_code, 1)
  assert_true(oneof_bad.stderr.contains("INVALID"))
  assert_true(oneof_bad.stderr.contains("oneOf"))
  assert_true(oneof_bad.stderr.contains("instance_path="))
  assert_true(oneof_bad.stderr.contains("schema_path="))

  // 2. unevaluatedProperties across allOf
  let uneval_schema =
    #|{
    #|  "type": "object",
    #|  "allOf": [
    #|    { "properties": { "a": { "type": "integer" } } },
    #|    { "properties": { "b": { "type": "string" } } }
    #|  ],
    #|  "unevaluatedProperties": false
    #|}
  let uneval_ok = execute_cli(
    ValidateJson(uneval_schema, "{\"b\":\"ok\",\"a\":1}", false),
  )
  assert_eq(uneval_ok.exit_code, 0)
  assert_true(uneval_ok.stdout.contains("VALID"))

  let uneval_bad = execute_cli(
    ValidateJson(uneval_schema, "{\"a\":1,\"b\":\"ok\",\"extra\":true}", false),
  )
  assert_eq(uneval_bad.exit_code, 1)
  assert_true(uneval_bad.stderr.contains("INVALID"))
  assert_true(uneval_bad.stderr.contains("unevaluatedProperties"))

  // 3. uniqueItems
  let uniq_schema = "{\"type\":\"array\",\"uniqueItems\":true}"
  let uniq_ok = execute_cli(ValidateJson(uniq_schema, "[1,2,3]", false))
  assert_eq(uniq_ok.exit_code, 0)
  assert_true(uniq_ok.stdout.contains("VALID"))

  let uniq_bad = execute_cli(ValidateJson(uniq_schema, "[1,2,1]", false))
  assert_eq(uniq_bad.exit_code, 1)
  assert_true(uniq_bad.stderr.contains("INVALID"))
  assert_true(uniq_bad.stderr.contains("uniqueItems"))

  // 4. --format-assertion leap-year date validation
  let date_schema = "{\"type\":\"string\",\"format\":\"date\"}"
  let date_ann_only = execute_cli(
    ValidateJson(date_schema, "\"2023-02-29\"", false),
  )
  assert_eq(date_ann_only.exit_code, 0)
  assert_true(date_ann_only.stdout.contains("VALID"))
  assert_true(date_ann_only.stdout.contains("format_assertion=false"))

  let date_assert_bad = execute_cli(
    ValidateJson(date_schema, "\"2023-02-29\"", true),
  )
  assert_eq(date_assert_bad.exit_code, 1)
  assert_true(date_assert_bad.stderr.contains("INVALID"))
  assert_true(date_assert_bad.stderr.contains("format"))

  let date_assert_ok = execute_cli(
    ValidateJson(date_schema, "\"2024-02-29\"", true),
  )
  assert_eq(date_assert_ok.exit_code, 0)
  assert_true(date_assert_ok.stdout.contains("VALID"))
  assert_true(date_assert_ok.stdout.contains("format_assertion=true"))

  // 5. Invalid JSON -> Draft202012Error
  let bad_json = execute_cli(ValidateJson("{bad", "{}", false))
  assert_eq(bad_json.exit_code, 1)
  assert_true(bad_json.stderr.contains("Draft202012Error:"))
}

///|
test "execute_cli decode --schema dual-layer routing, --layer2 key order, and --format-assertion" {
  // 1. Exact Draft 2020-12 pure-CFG schema auto-routes to Layer 1 (Pure GBNF)
  let exact_str = "{\"type\":\"string\",\"minLength\":1,\"maxLength\":8}"
  let l1_exact = execute_cli(Decode(exact_str, "\"hi\"", true, false, false))
  assert_eq(l1_exact.exit_code, 0)
  assert_true(l1_exact.stdout.contains("MODE: Layer 1 (Pure GBNF)"))
  assert_true(l1_exact.stdout.contains("ACCEPT"))

  // Object schema defaults to Layer 2 (preserving arbitrary key order & escaped keys)
  let simple_obj =
    #|{
    #|  "type": "object",
    #|  "properties": {
    #|    "a": { "type": "integer" },
    #|    "b": { "type": "string" }
    #|  },
    #|  "required": ["a", "b"],
    #|  "additionalProperties": false
    #|}
  let l1_ok = execute_cli(
    Decode(simple_obj, "{\"a\":1,\"b\":\"hi\"}", true, false, false),
  )
  assert_eq(l1_ok.exit_code, 0)
  assert_true(l1_ok.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"))
  assert_true(l1_ok.stdout.contains("ACCEPT"))

  // 2. --layer2 forces Layer 2 and allows arbitrary key order ("b" before "a")
  let l2_forced = execute_cli(
    Decode(simple_obj, "{\"b\":\"hi\",\"a\":1}", true, true, false),
  )
  assert_eq(l2_forced.exit_code, 0)
  assert_true(
    l2_forced.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"),
  )
  assert_true(l2_forced.stdout.contains("ACCEPT"))

  // 3. uniqueItems auto-upgrades to Layer 2
  let uniq_schema = "{\"type\":\"array\",\"uniqueItems\":true}"
  let uniq_ok = execute_cli(Decode(uniq_schema, "[1,2,3]", true, false, false))
  assert_eq(uniq_ok.exit_code, 0)
  assert_true(uniq_ok.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"))
  assert_true(uniq_ok.stdout.contains("ACCEPT"))

  let uniq_bad = execute_cli(Decode(uniq_schema, "[1,2,1]", true, false, false))
  assert_eq(uniq_bad.exit_code, 1)
  assert_true(
    uniq_bad.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"),
  )
  assert_true(uniq_bad.stderr.contains("REJECT"))
  assert_true(uniq_bad.stderr.contains("uniqueItems"))

  // 4. Overlapping oneOf auto-upgrades to Layer 2
  let oneof_schema =
    #|{
    #|  "oneOf": [
    #|    { "type": "integer", "multipleOf": 3 },
    #|    { "type": "integer", "multipleOf": 5 }
    #|  ]
    #|}
  let oneof_ok = execute_cli(Decode(oneof_schema, "9", true, false, false))
  assert_eq(oneof_ok.exit_code, 0)
  assert_true(
    oneof_ok.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"),
  )
  assert_true(oneof_ok.stdout.contains("ACCEPT"))

  let oneof_bad = execute_cli(Decode(oneof_schema, "15", true, false, false))
  assert_eq(oneof_bad.exit_code, 1)
  assert_true(
    oneof_bad.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"),
  )
  assert_true(oneof_bad.stderr.contains("REJECT"))

  // 5. multipleOf auto-upgrades to Layer 2
  let mul_schema = "{\"type\":\"number\",\"multipleOf\":0.25}"
  let mul_ok = execute_cli(Decode(mul_schema, "0.75", true, false, false))
  assert_eq(mul_ok.exit_code, 0)
  assert_true(mul_ok.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"))
  assert_true(mul_ok.stdout.contains("ACCEPT"))

  let mul_bad = execute_cli(Decode(mul_schema, "0.3", true, false, false))
  assert_eq(mul_bad.exit_code, 1)
  assert_true(mul_bad.stderr.contains("REJECT"))

  // 6. --format-assertion on date schema rejects 2023-02-29 and accepts 2024-02-29
  let date_schema = "{\"type\":\"string\",\"format\":\"date\"}"
  let date_bad = execute_cli(
    Decode(date_schema, "\"2023-02-29\"", true, false, true),
  )
  assert_eq(date_bad.exit_code, 1)
  assert_true(
    date_bad.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"),
  )
  assert_true(date_bad.stderr.contains("REJECT"))

  let date_ok = execute_cli(
    Decode(date_schema, "\"2024-02-29\"", true, false, true),
  )
  assert_eq(date_ok.exit_code, 0)
  assert_true(date_ok.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"))
  assert_true(date_ok.stdout.contains("ACCEPT"))
}

///|
test "execute_cli mask --schema mid-stream semantic pruning and EOS gating" {
  let uniq_schema = "{\"type\":\"array\",\"uniqueItems\":true}"

  // 1. After [1,, closed duplicate tokens "1]" and "1," are pruned while "2]" and "2," are allowed, and <eos> is gated off
  let m_num_mid = execute_cli(
    Mask(
      uniq_schema,
      "[1,",
      "[\"<eos>\",\"1]\",\"1,\",\"2]\",\"2,\"]",
      None,
      true,
      false,
      false,
    ),
  )
  assert_eq(m_num_mid.exit_code, 0)
  assert_true(
    m_num_mid.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"),
  )
  assert_true(m_num_mid.stdout.contains("complete=false"))
  assert_true(m_num_mid.stdout.contains("allowed_token_ids: [3, 4]"))

  // 2. String elements close immediately on closing quote: after ["a",, "\"a\"" is pruned while "\"b\"" is allowed
  let m_str_mid = execute_cli(
    Mask(
      uniq_schema,
      "[\"a\",",
      "[\"<eos>\",\"\\\"a\\\"\",\"\\\"b\\\"\"]",
      None,
      true,
      false,
      false,
    ),
  )
  assert_eq(m_str_mid.exit_code, 0)
  assert_true(
    m_str_mid.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"),
  )
  assert_true(m_str_mid.stdout.contains("complete=false"))
  assert_true(m_str_mid.stdout.contains("allowed_token_ids: [2]"))

  // 3. Complete array [1,2] enables <eos> (token 0)
  let m_done = execute_cli(
    Mask(
      uniq_schema,
      "[1,2]",
      "[\"<eos>\",\"1]\",\"2]\"]",
      None,
      true,
      false,
      false,
    ),
  )
  assert_eq(m_done.exit_code, 0)
  assert_true(m_done.stdout.contains("complete=true"))
  assert_true(m_done.stdout.contains("allowed_token_ids: [0]"))

  // 4. Exact pure-CFG string schema masks in Layer 1 by default; integer bounds use Layer 2 (allowing 1.0/1e0)
  let exact_str = "{\"type\":\"string\",\"minLength\":1,\"maxLength\":4}"
  let m_l1 = execute_cli(
    Mask(
      exact_str,
      "",
      "[\"<eos>\",\"\\\"hi\\\"\",\"123\"]",
      None,
      true,
      false,
      false,
    ),
  )
  assert_eq(m_l1.exit_code, 0)
  assert_true(m_l1.stdout.contains("MODE: Layer 1 (Pure GBNF)"))
  assert_true(m_l1.stdout.contains("allowed_token_ids: [1]"))

  let simple_schema = "{\"type\":\"integer\",\"minimum\":1,\"maximum\":9}"
  let m_l2 = execute_cli(
    Mask(
      simple_schema,
      "5",
      "[\"<eos>\",\"0 \",\"x\"]",
      None,
      true,
      true,
      false,
    ),
  )
  assert_eq(m_l2.exit_code, 0)
  assert_true(m_l2.stdout.contains("MODE: Layer 2 (Stateful Draft 2020-12)"))
  assert_true(m_l2.stdout.contains("complete=true"))
  assert_true(m_l2.stdout.contains("allowed_token_ids: [0]"))

  // 5. Out-of-range --eos and --layer2/--format-assertion without --schema are rejected
  let bad_eos = execute_cli(
    Mask(
      "root ::= \"a\"",
      "",
      "[\"<eos>\",\"a\"]",
      Some(9),
      false,
      false,
      false,
    ),
  )
  assert_eq(bad_eos.exit_code, 1)
  assert_true(bad_eos.stderr.contains("Invalid --eos"))

  assert_true(
    parse_cli_args(["decode", "root ::= \"a\"", "a", "--layer2"]) is Err(_),
  )
  assert_true(
    parse_cli_args([
      "mask", "root ::= \"a\"", "", "[\"a\"]", "--format-assertion",
    ])
    is Err(_),
  )
}
