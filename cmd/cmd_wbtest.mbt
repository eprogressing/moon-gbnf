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
    Ok(Decode("root ::= \"-\" [0-9]+", "-1", false)),
  )
  assert_eq(
    parse_cli_args(["decode", "--schema", "{\"type\":\"integer\"}", "-42"]),
    Ok(Decode("{\"type\":\"integer\"}", "-42", true)),
  )
  assert_eq(
    parse_cli_args(["decode", "root ::= \"a\"?", ""]),
    Ok(Decode("root ::= \"a\"?", "", false)),
  )
  assert_eq(
    parse_cli_args([
      "mask", "root ::= \"ab\"", "a", "[\"<eos>\",\"a\",\"b\"]", "--eos", "0",
    ]),
    Ok(Mask("root ::= \"ab\"", "a", "[\"<eos>\",\"a\",\"b\"]", Some(0), false)),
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
  assert_true(help_res.stdout.contains("schema"))
  assert_true(help_res.stdout.contains("decode"))
  assert_true(help_res.stdout.contains("mask"))
  assert_true(help_res.stdout.contains("bench"))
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
    Decode(ok_res.stdout, "{\"code\":\"AB\",\"n\":5}", false),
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
  let ok_res = execute_cli(Decode(gbnf, "-12", false))
  assert_eq(ok_res.exit_code, 0)
  assert_true(ok_res.stdout.contains("ACCEPT"))
  assert_true(!ok_res.stdout.contains("-12"))

  let inc_res = execute_cli(Decode(gbnf, "-", false))
  assert_eq(inc_res.exit_code, 1)
  assert_true(inc_res.stderr.contains("incomplete"))

  let rej_res = execute_cli(Decode(gbnf, "-x", false))
  assert_eq(rej_res.exit_code, 1)
  assert_true(rej_res.stderr.contains("REJECT"))

  let mask_mid = execute_cli(
    Mask("root ::= \"ab\"", "a", "[\"<eos>\",\"a\",\"b\",\"ab\"]", None, false),
  )
  assert_eq(mask_mid.exit_code, 0)
  assert_true(mask_mid.stdout.contains("complete=false"))
  assert_true(mask_mid.stdout.contains("[2]"))

  let mask_done = execute_cli(
    Mask("root ::= \"ab\"", "ab", "[\"<eos>\",\"a\",\"b\",\"ab\"]", None, false),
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
  assert_eq(d1_cmd, Ok(Decode("root ::= \"-\" [0-9]+", "-1", false)))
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
  assert_eq(d2_cmd, Ok(Decode("root ::= \"--\"", "--", false)))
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
  assert_eq(d3_cmd, Ok(Decode("root ::= \"--\"", "--", false)))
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
  assert_eq(d4_cmd, Ok(Decode("{\"type\":\"integer\"}", "-42", true)))
  match d4_cmd {
    Ok(cmd) => {
      let res = execute_cli(cmd)
      assert_eq(res.exit_code, 0)
      assert_true(res.stdout.contains("ACCEPT"))
    }
    Err(_) => fail("expected Ok")
  }

  // 5. mask 'root ::= "--x"' -- '["<eos>","x"]' --eos 0
  let m1_cmd = parse_cli_args([
    "mask", "root ::= \"--x\"", "--", "[\"<eos>\",\"x\"]", "--eos", "0",
  ])
  assert_eq(
    m1_cmd,
    Ok(Mask("root ::= \"--x\"", "--", "[\"<eos>\",\"x\"]", Some(0), false)),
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
    Ok(Mask("root ::= \"-h\"", "-h", "[\"<eos>\",\"-h\"]", None, false)),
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
    Ok(Mask("root ::= \"-f\"", "-f", "[\"<eos>\",\"-f\"]", None, false)),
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
      Mask("root ::= \"--eos\"", "--eos", "[\"<eos>\",\"--eos\"]", None, false),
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
    Ok(Mask("root ::= \"--\"", "--", "[\"<eos>\",\"--\"]", Some(0), false)),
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
