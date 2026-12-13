// Copyright 2026 eprogressing
//
// Original MoonBit E2E test runner code in this file is licensed under the
// Apache License, Version 2.0 (see LICENSE and NOTICE).

///|
struct SuiteCase {
  desc : String
  data : String
  valid : Bool
}

///|
struct SuiteGroup {
  desc : String
  schema : String
  format_assertion : Bool
  remotes : Array[(String, String)]
  cases : Array[SuiteCase]
}

///|
fn run_suite_file(file_name : String, groups : Array[SuiteGroup]) -> Unit raise {
  let failures : Array[String] = []
  let mut total = 0
  for g in groups {
    let rem : Map[String, String] = Map([])
    for pair in g.remotes {
      rem[pair.0] = pair.1
    }
    match
      @gbnf.Draft202012Validator::new(
        g.schema,
        format_assertion=g.format_assertion,
        remotes=rem,
      ) {
      Err(e) =>
        for c in g.cases {
          total += 1
          failures.push(
            "[\{file_name}] \{g.desc} :: \{c.desc} => validator init error: \{e}",
          )
        }
      Ok(validator) =>
        for c in g.cases {
          total += 1
          match validator.validate(c.data) {
            Err(e) =>
              failures.push(
                "[\{file_name}] \{g.desc} :: \{c.desc} => validate error: \{e}",
              )
            Ok(res) =>
              if res.valid != c.valid {
                failures.push(
                  "[\{file_name}] \{g.desc} :: \{c.desc} => expected \{c.valid}, got \{res.valid}",
                )
              }
          }
        }
    }
  }
  if failures.length() > 0 {
    let buf = StringBuilder()
    let limit = if failures.length() > 10 { 10 } else { failures.length() }
    for i = 0; i < limit; i = i + 1 {
      if i > 0 {
        buf.write_string("\n")
      }
      buf.write_string(failures[i])
    }
    if failures.length() > 10 {
      buf.write_string("\n... and \{failures.length() - 10} more")
    }
    fail(
      "\{file_name}: \{failures.length()}/\{total} failed:\n\{buf.to_string()}",
    )
  }
}
