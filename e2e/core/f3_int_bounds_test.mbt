// Copyright 2026 eprogressing
//
// Original MoonBit E2E test code in this file is licensed under the Apache
// License, Version 2.0 (see LICENSE and NOTICE).

///|
fn assert_int_schema_unsupported(schema : String) -> Unit raise {
  let err = @harness.assert_schema_error(schema)
  match err {
    UnsupportedSchema(msg) => assert_true(msg.length() > 0)
    _ => fail("expected UnsupportedSchema error, got: \{err}")
  }
}

///|
test "E2-F3-T1-01 integer positive bounded range 0 to 99" {
  let schema =
    #|{"type": "integer", "minimum": 0, "maximum": 99}
  for ok in ["0", "1", "9", "10", "57", "99"] {
    @harness.assert_schema_accepts(schema, ok)
  }
  for bad in ["-1", "100", "0.0", "1.5", "\"5\""] {
    @harness.assert_schema_rejects(schema, bad)
  }
}

///|
test "E2-F3-T1-02 integer negative to positive range -5 to 5" {
  let schema =
    #|{"type": "integer", "minimum": -5, "maximum": 5}
  for ok in ["-5", "-1", "0", "1", "5"] {
    @harness.assert_schema_accepts(schema, ok)
  }
  for bad in ["-6", "6", "-0", "05", "+5"] {
    @harness.assert_schema_rejects(schema, bad)
  }
}

///|
test "E2-F3-T1-03 integer negative-only range -100 to -1" {
  let schema =
    #|{"type": "integer", "minimum": -100, "maximum": -1}
  for ok in ["-100", "-99", "-10", "-1"] {
    @harness.assert_schema_accepts(schema, ok)
  }
  for bad in ["0", "1", "-101", "-0"] {
    @harness.assert_schema_rejects(schema, bad)
  }
}

///|
test "E2-F3-T1-04 integer one-sided minimum or maximum" {
  let schema_a =
    #|{"type": "integer", "minimum": 10}
  for ok in ["10", "11", "99", "100000"] {
    @harness.assert_schema_accepts(schema_a, ok)
  }
  for bad in ["9", "0", "-10"] {
    @harness.assert_schema_rejects(schema_a, bad)
  }
  let schema_b =
    #|{"type": "integer", "maximum": -10}
  for ok in ["-10", "-11", "-9999"] {
    @harness.assert_schema_accepts(schema_b, ok)
  }
  for bad in ["-9", "0", "10"] {
    @harness.assert_schema_rejects(schema_b, bad)
  }
  let schema_c =
    #|{"type": "integer", "minimum": -3}
  for ok in ["-3", "-1", "0", "42"] {
    @harness.assert_schema_accepts(schema_c, ok)
  }
  for bad in ["-4", "-100"] {
    @harness.assert_schema_rejects(schema_c, bad)
  }
}

///|
test "E2-F3-T1-05 integer numeric exclusiveMinimum and exclusiveMaximum" {
  let schema_a =
    #|{"type": "integer", "exclusiveMinimum": 0, "exclusiveMaximum": 10}
  for ok in ["1", "5", "9"] {
    @harness.assert_schema_accepts(schema_a, ok)
  }
  for bad in ["0", "10", "-1"] {
    @harness.assert_schema_rejects(schema_a, bad)
  }
  let schema_b =
    #|{"type": "integer", "exclusiveMinimum": -10, "exclusiveMaximum": -5}
  for ok in ["-9", "-7", "-6"] {
    @harness.assert_schema_accepts(schema_b, ok)
  }
  for bad in ["-10", "-5", "0"] {
    @harness.assert_schema_rejects(schema_b, bad)
  }
}

///|
test "E2-F3-T1-06 integer mixed inclusive exclusive bounds and trajectory" {
  let schema =
    #|{"type": "integer", "minimum": 10, "exclusiveMaximum": 20}
  @harness.assert_schema_accepts(schema, "10")
  @harness.assert_schema_accepts(schema, "19")
  @harness.assert_schema_rejects(schema, "9")
  @harness.assert_schema_rejects(schema, "20")
  let ok_traj = @harness.decode_schema_trajectory(schema, ["1", "9"])
  assert_eq(ok_traj.all_accepted, true)
  assert_eq(ok_traj.is_complete, true)
  assert_eq(ok_traj.consumed, "19")
  let bad_traj = @harness.decode_schema_trajectory(schema, ["2", "0"])
  assert_eq(bad_traj.all_accepted, false)
  assert_eq(bad_traj.rejected_at, Some(0))
}

///|
test "E2-F3-T2-01 integer exact singleton bounds k to k" {
  let schema_a =
    #|{"type": "integer", "minimum": 0, "maximum": 0}
  @harness.assert_schema_accepts(schema_a, "0")
  for bad in ["1", "-1", "-0", "00"] {
    @harness.assert_schema_rejects(schema_a, bad)
  }
  let schema_b =
    #|{"type": "integer", "minimum": 42, "maximum": 42}
  @harness.assert_schema_accepts(schema_b, "42")
  for bad in ["41", "43", "042"] {
    @harness.assert_schema_rejects(schema_b, bad)
  }
  let schema_c =
    #|{"type": "integer", "minimum": -7, "maximum": -7}
  @harness.assert_schema_accepts(schema_c, "-7")
  for bad in ["-6", "-8", "7"] {
    @harness.assert_schema_rejects(schema_c, bad)
  }
}

///|
test "E2-F3-T2-02 integer fractional bounds rounding ceil and floor" {
  let schema_a =
    #|{"type": "integer", "minimum": 1.5, "maximum": 2.5}
  @harness.assert_schema_accepts(schema_a, "2")
  for bad in ["1", "3", "1.5", "2.5"] {
    @harness.assert_schema_rejects(schema_a, bad)
  }
  let schema_b =
    #|{"type": "integer", "minimum": -2.5, "maximum": -1.5}
  @harness.assert_schema_accepts(schema_b, "-2")
  for bad in ["-3", "-1", "0"] {
    @harness.assert_schema_rejects(schema_b, bad)
  }
  let schema_c =
    #|{"type": "integer", "exclusiveMinimum": 1.5, "exclusiveMaximum": 3.5}
  @harness.assert_schema_accepts(schema_c, "2")
  @harness.assert_schema_accepts(schema_c, "3")
  @harness.assert_schema_rejects(schema_c, "1")
  @harness.assert_schema_rejects(schema_c, "4")
  assert_int_schema_unsupported(
    (
      #|{"type": "integer", "exclusiveMinimum": 1.0, "exclusiveMaximum": 2.0}
    ),
  )
}

///|
test "E2-F3-T2-03 integer unsatisfiable bounds and non-numeric bound errors" {
  let schemas = [
    (
      #|{"type": "integer", "minimum": 5, "maximum": 3}
    ),
    (
      #|{"type": "integer", "exclusiveMinimum": 5, "exclusiveMaximum": 6}
    ),
    (
      #|{"type": "integer", "minimum": 5, "exclusiveMaximum": 5}
    ),
    (
      #|{"type": "integer", "exclusiveMinimum": 5, "maximum": 5}
    ),
    (
      #|{"type": "integer", "minimum": "5"}
    ),
    (
      #|{"type": "integer", "maximum": true}
    ),
  ]
  for s in schemas {
    assert_int_schema_unsupported(s)
  }
}

///|
test "E2-F3-T2-04 integer multi-digit boundary transitions and no leading zeros" {
  let schema_a =
    #|{"type": "integer", "minimum": 999, "maximum": 1001}
  for ok in ["999", "1000", "1001"] {
    @harness.assert_schema_accepts(schema_a, ok)
  }
  for bad in ["998", "1002", "0999", "01000", "+1000"] {
    @harness.assert_schema_rejects(schema_a, bad)
  }
  let schema_b =
    #|{"type": "integer", "minimum": -1001, "maximum": -999}
  for ok in ["-1001", "-1000", "-999"] {
    @harness.assert_schema_accepts(schema_b, ok)
  }
  for bad in ["-1002", "-998", "-0999", "999"] {
    @harness.assert_schema_rejects(schema_b, bad)
  }
  let schema_c =
    #|{"type": "integer", "minimum": 0, "maximum": 9}
  @harness.assert_schema_accepts(schema_c, "0")
  @harness.assert_schema_accepts(schema_c, "9")
  for bad in ["00", "05", "-0", "+0", "+5"] {
    @harness.assert_schema_rejects(schema_c, bad)
  }
}

///|
test "E2-F3-T2-05 integer large range polynomial GBNF size and boundaries" {
  let schema_a =
    #|{"type": "integer", "minimum": 0, "maximum": 999999}
  let gbnf = match @gbnf.json_schema_to_gbnf(schema_a) {
    Ok(g) => g
    Err(e) => fail("expected json_schema_to_gbnf to succeed, got: \{e}")
  }
  assert_true(gbnf.length() < 4096)
  for ok in ["0", "1", "42", "99999", "100000", "999999"] {
    @harness.assert_schema_accepts(schema_a, ok)
  }
  for bad in ["-1", "1000000", "00", "000042"] {
    @harness.assert_schema_rejects(schema_a, bad)
  }
  let schema_b =
    #|{"type": "integer", "minimum": 12345, "maximum": 67890}
  for ok in ["12345", "12346", "20000", "67889", "67890"] {
    @harness.assert_schema_accepts(schema_b, ok)
  }
  for bad in ["12344", "67891", "9999", "100000"] {
    @harness.assert_schema_rejects(schema_b, bad)
  }
}

///|
test "E2-F3-T2-06 integer int64 large bounds and overflow error" {
  let schema_a =
    #|{"type": "integer", "minimum": 1000000000000, "maximum": 1000000000005}
  for ok in ["1000000000000", "1000000000003", "1000000000005"] {
    @harness.assert_schema_accepts(schema_a, ok)
  }
  @harness.assert_schema_rejects(schema_a, "999999999999")
  @harness.assert_schema_rejects(schema_a, "1000000000006")
  assert_int_schema_unsupported(
    (
      #|{"type": "integer", "exclusiveMinimum": 9223372036854775807}
    ),
  )
}
