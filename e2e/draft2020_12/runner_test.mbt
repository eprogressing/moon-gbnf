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
      Ok(validator) => {
        let dec_default = @gbnf.SchemaDecoder::new(
          g.schema,
          format_assertion=g.format_assertion,
          remotes=rem,
        )
        let dec_l2 = @gbnf.SchemaDecoder::new(
          g.schema,
          format_assertion=g.format_assertion,
          remotes=rem,
          force_layer2=true,
        )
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
                  "[\{file_name}] \{g.desc} :: \{c.desc} => validator expected \{c.valid}, got \{res.valid}",
                )
              }
          }
          // Verify default automatic SchemaDecoder matches validator 100% AND gates <eos> identically
          match dec_default {
            Err(e) =>
              failures.push(
                "[\{file_name}] \{g.desc} :: \{c.desc} => default SchemaDecoder init error: \{e}",
              )
            Ok(dec) => {
              let probe = dec.clone()
              probe.reset()
              let accepted = probe.accept_str(c.data)
              let complete = accepted && probe.is_complete()
              if complete != c.valid {
                failures.push(
                  "[\{file_name}] \{g.desc} :: \{c.desc} => default SchemaDecoder (\{probe.mode()}) expected \{c.valid}, got \{complete}",
                )
              }
              let eos_allowed = accepted &&
                probe.allowed_token_ids(["<eos>"], eos_token_id=0).length() == 1
              if eos_allowed != c.valid {
                failures.push(
                  "[\{file_name}] \{g.desc} :: \{c.desc} => default SchemaDecoder EOS expected \{c.valid}, got \{eos_allowed}",
                )
              }
            }
          }
          // Verify forced Layer 2 SchemaDecoder matches validator 100%
          match dec_l2 {
            Err(e) =>
              failures.push(
                "[\{file_name}] \{g.desc} :: \{c.desc} => forced-L2 SchemaDecoder init error: \{e}",
              )
            Ok(dec) => {
              let got = dec.matches(c.data)
              if got != c.valid {
                failures.push(
                  "[\{file_name}] \{g.desc} :: \{c.desc} => forced-L2 SchemaDecoder expected \{c.valid}, got \{got}",
                )
              }
            }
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
