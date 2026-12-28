///|
fn assert_domain_gbnf_compiles(schema_str : String) -> CompiledGrammar raise {
  let schema = parse_json_exact(schema_str).unwrap()
  let gbnf = build_layer2_domain_gbnf(schema)
  let g = match parse(gbnf) {
    Ok(g) => g
    Err(e) =>
      abort("failed to parse domain GBNF for \{schema_str}: \{e}\n\{gbnf}")
  }
  let report = g.validate()
  assert_true(report.is_valid())
  assert_eq(report.warnings().length(), 0)
  match g.compile() {
    Ok(cg) => cg
    Err(e) =>
      abort("failed to compile domain GBNF for \{schema_str}: \{e}\n\{gbnf}")
  }
}

///|
test "build_layer2_domain_gbnf all root types and lossless integer" {
  // object
  let cg_obj = assert_domain_gbnf_compiles("{\"type\": \"object\"}")
  assert_true(cg_obj.matches("{}"))
  assert_true(
    cg_obj.matches("  { \"a\" : [1, true, null, {\"b\": \"x\"}] } \n"),
  )
  assert_false(cg_obj.matches("[]"))
  assert_false(cg_obj.matches("\"str\""))
  assert_false(cg_obj.matches("42"))
  assert_false(cg_obj.matches("true"))
  assert_false(cg_obj.matches("null"))

  // array
  let cg_arr = assert_domain_gbnf_compiles("{\"type\": \"array\"}")
  assert_true(cg_arr.matches("[]"))
  assert_true(cg_arr.matches("[1, \"a\", {}, [true, null]]"))
  assert_false(cg_arr.matches("{}"))
  assert_false(cg_arr.matches("1"))

  // string
  let cg_str = assert_domain_gbnf_compiles("{\"type\": \"string\"}")
  assert_true(cg_str.matches("\"hello\\n\\u0041\""))
  assert_true(cg_str.matches(" \"\" "))
  assert_false(cg_str.matches("123"))
  assert_false(cg_str.matches("{}"))

  // integer: MUST be lossless for Draft 2020-12 (allows 1.0, 1e2, 1.5e1)
  let cg_int = assert_domain_gbnf_compiles("{\"type\": \"integer\"}")
  assert_true(cg_int.matches("42"))
  assert_true(cg_int.matches("-0"))
  assert_true(cg_int.matches("1.0"))
  assert_true(cg_int.matches("1e2"))
  assert_true(cg_int.matches("1.5e1"))
  assert_false(cg_int.matches("01"))
  assert_false(cg_int.matches("\"42\""))
  assert_false(cg_int.matches("{}"))
  assert_false(cg_int.matches("true"))
  assert_false(cg_int.matches("null"))

  // number
  let cg_num = assert_domain_gbnf_compiles("{\"type\": \"number\"}")
  assert_true(cg_num.matches("-0.5e+2"))
  assert_true(cg_num.matches("1e309"))
  assert_false(cg_num.matches("\"1\""))
  assert_false(cg_num.matches("[]"))

  // boolean
  let cg_bool = assert_domain_gbnf_compiles("{\"type\": \"boolean\"}")
  assert_true(cg_bool.matches("true"))
  assert_true(cg_bool.matches(" false "))
  assert_false(cg_bool.matches("null"))
  assert_false(cg_bool.matches("1"))

  // null
  let cg_null = assert_domain_gbnf_compiles("{\"type\": \"null\"}")
  assert_true(cg_null.matches("null"))
  assert_true(cg_null.matches("\t null \r\n"))
  assert_false(cg_null.matches("false"))
  assert_false(cg_null.matches("\"null\""))
}

///|
test "build_layer2_domain_gbnf union types const enum untyped and boolean schemas" {
  // Union type array
  let cg_obj_null = assert_domain_gbnf_compiles(
    "{\"type\": [\"object\", \"null\"]}",
  )
  assert_true(cg_obj_null.matches("{\"k\": 1}"))
  assert_true(cg_obj_null.matches("null"))
  assert_false(cg_obj_null.matches("[]"))
  assert_false(cg_obj_null.matches("\"x\""))
  assert_false(cg_obj_null.matches("1"))

  // Deduplicated integer + number
  let cg_int_num = assert_domain_gbnf_compiles(
    "{\"type\": [\"integer\", \"number\"]}",
  )
  assert_true(cg_int_num.matches("3.14"))
  assert_false(cg_int_num.matches("\"3.14\""))

  // const without type
  let cg_const_str = assert_domain_gbnf_compiles("{\"const\": \"ok\"}")
  assert_true(cg_const_str.matches("\"ok\""))
  assert_false(cg_const_str.matches("123"))

  let cg_const_null = assert_domain_gbnf_compiles("{\"const\": null}")
  assert_true(cg_const_null.matches("null"))
  assert_false(cg_const_null.matches("true"))

  // enum without type
  let cg_enum = assert_domain_gbnf_compiles("{\"enum\": [\"a\", 1, true]}")
  assert_true(cg_enum.matches("\"a\""))
  assert_true(cg_enum.matches("1"))
  assert_true(cg_enum.matches("true"))
  assert_false(cg_enum.matches("null"))
  assert_false(cg_enum.matches("{}"))
  assert_false(cg_enum.matches("[]"))

  // Untyped schema with object-only keywords MUST remain general JSON value!
  let cg_untyped_props = assert_domain_gbnf_compiles(
    "{\"properties\": {\"a\": {\"type\": \"string\"}}, \"required\": [\"a\"]}",
  )
  assert_true(cg_untyped_props.matches("{}"))
  assert_true(cg_untyped_props.matches("\"still valid in Draft 2020-12\""))
  assert_true(cg_untyped_props.matches("42"))
  assert_true(cg_untyped_props.matches("null"))

  // Sibling type alongside $ref still safely tightens root!
  let cg_ref_obj = assert_domain_gbnf_compiles(
    "{\"$ref\": \"#/$defs/x\", \"type\": \"object\"}",
  )
  assert_true(cg_ref_obj.matches("{}"))
  assert_false(cg_ref_obj.matches("123"))

  // Boolean schemas true/false and contradictory schema must always compile
  let cg_true = assert_domain_gbnf_compiles("true")
  assert_true(cg_true.matches("42"))
  let cg_false = assert_domain_gbnf_compiles("false")
  assert_true(cg_false.matches("42"))
  let cg_contra = assert_domain_gbnf_compiles(
    "{\"type\": \"string\", \"const\": 42}",
  )
  assert_true(cg_contra.matches("42"))
}

///|
test "inc_json nested objects and arrays exact paths and event ordering" {
  let st = IncJsonState::new()
  let input = "{\"users\":[{\"id\":1,\"ok\":true}],\"empty\":{}}"
  let events = st.accept_str(input).unwrap()
  assert_true(st.is_complete_value())
  assert_false(st.is_in_error())

  // Expected exact event sequence (13 events):
  // 0: KeyClosed([], "users", [], false)
  // 1: KeyClosed([Key("users"), Index(0)], "id", [], false)
  // 2: PropertyValueClosed([Key("users"), Index(0)], "id", 1, {"id": 1})
  // 3: KeyClosed([Key("users"), Index(0)], "ok", ["id"], false)
  // 4: PropertyValueClosed([Key("users"), Index(0)], "ok", true, {"id": 1, "ok": true})
  // 5: ObjectClosed([Key("users"), Index(0)], {"id": 1, "ok": true})
  // 6: ArrayItemClosed([Key("users")], 0, {"id": 1, "ok": true}, [{"id": 1, "ok": true}])
  // 7: ArrayClosed([Key("users")], [{"id": 1, "ok": true}])
  // 8: PropertyValueClosed([], "users", [{"id": 1, "ok": true}], {"users": [...]})
  // 9: KeyClosed([], "empty", ["users"], false)
  // 10: ObjectClosed([Key("empty")], {})
  // 11: PropertyValueClosed([], "empty", {}, {"users": [...], "empty": {}})
  // 12: ObjectClosed([], root)
  // 13: RootClosed(root)
  assert_eq(events.length(), 14)

  match events[0] {
    IncJsonEvent::KeyClosed(path, key, existing, is_dup) => {
      assert_eq(path, [])
      assert_eq(key, "users")
      assert_eq(existing, [])
      assert_false(is_dup)
    }
    _ => fail("expected KeyClosed at 0")
  }
  match events[1] {
    IncJsonEvent::KeyClosed(path, key, existing, is_dup) => {
      assert_eq(path, [PathSeg::Key("users"), PathSeg::Index(0)])
      assert_eq(key, "id")
      assert_eq(existing, [])
      assert_false(is_dup)
    }
    _ => fail("expected KeyClosed at 1")
  }
  // Verify snapshot immutability: event[2] props MUST only have "id" (NOT "ok"!)
  match events[2] {
    IncJsonEvent::PropertyValueClosed(path, key, val, props) => {
      assert_eq(path, [PathSeg::Key("users"), PathSeg::Index(0)])
      assert_eq(key, "id")
      assert_true(json_deep_equal(val, parse_json_exact("1").unwrap()))
      assert_eq(props.length(), 1)
      assert_true(props.contains("id"))
      assert_false(props.contains("ok"))
    }
    _ => fail("expected PropertyValueClosed at 2")
  }
  match events[3] {
    IncJsonEvent::KeyClosed(path, key, existing, is_dup) => {
      assert_eq(path, [PathSeg::Key("users"), PathSeg::Index(0)])
      assert_eq(key, "ok")
      assert_eq(existing, ["id"])
      assert_false(is_dup)
    }
    _ => fail("expected KeyClosed at 3")
  }
  match events[4] {
    IncJsonEvent::PropertyValueClosed(path, key, val, props) => {
      assert_eq(path, [PathSeg::Key("users"), PathSeg::Index(0)])
      assert_eq(key, "ok")
      assert_true(val is True)
      assert_eq(props.length(), 2)
    }
    _ => fail("expected PropertyValueClosed at 4")
  }
  match events[5] {
    IncJsonEvent::ObjectClosed(path, _) =>
      assert_eq(path, [PathSeg::Key("users"), PathSeg::Index(0)])
    _ => fail("expected ObjectClosed at 5")
  }
  match events[6] {
    IncJsonEvent::ArrayItemClosed(path, idx, _, items) => {
      assert_eq(path, [PathSeg::Key("users")])
      assert_eq(idx, 0)
      assert_eq(items.length(), 1)
    }
    _ => fail("expected ArrayItemClosed at 6")
  }
  match events[7] {
    IncJsonEvent::ArrayClosed(path, _) =>
      assert_eq(path, [PathSeg::Key("users")])
    _ => fail("expected ArrayClosed at 7")
  }
  match events[8] {
    IncJsonEvent::PropertyValueClosed(path, key, _, props) => {
      assert_eq(path, [])
      assert_eq(key, "users")
      assert_eq(props.length(), 1)
    }
    _ => fail("expected PropertyValueClosed at 8")
  }
  match events[9] {
    IncJsonEvent::KeyClosed(path, key, existing, is_dup) => {
      assert_eq(path, [])
      assert_eq(key, "empty")
      assert_eq(existing, ["users"])
      assert_false(is_dup)
    }
    _ => fail("expected KeyClosed at 9")
  }
  match events[10] {
    IncJsonEvent::ObjectClosed(path, _) =>
      assert_eq(path, [PathSeg::Key("empty")])
    _ => fail("expected ObjectClosed at 10")
  }
  match events[11] {
    IncJsonEvent::PropertyValueClosed(path, key, _, props) => {
      assert_eq(path, [])
      assert_eq(key, "empty")
      assert_eq(props.length(), 2)
    }
    _ => fail("expected PropertyValueClosed at 11")
  }
  match events[12] {
    IncJsonEvent::ObjectClosed(path, _) => assert_eq(path, [])
    _ => fail("expected ObjectClosed at 12")
  }
  match events[13] {
    IncJsonEvent::RootClosed(root) => {
      let expected = parse_json_exact(input).unwrap()
      assert_true(json_deep_equal(root, expected))
    }
    _ => fail("expected RootClosed at 13")
  }

  // finish() after root already closed returns no duplicate events
  let (finished_json, final_events) = st.finish().unwrap()
  assert_eq(final_events.length(), 0)
  assert_true(json_deep_equal(finished_json, parse_json_exact(input).unwrap()))
}

///|
test "inc_json duplicate key detection and scoping" {
  let st = IncJsonState::new()
  let events = st.accept_str("{\"a\":{\"a\":1},\"b\":2,\"a\":3}").unwrap()
  let key_events : Array[(Array[PathSeg], String, Array[String], Bool)] = []
  for ev in events {
    match ev {
      IncJsonEvent::KeyClosed(p, k, ex, dup) => key_events.push((p, k, ex, dup))
      _ => ()
    }
  }
  assert_eq(key_events.length(), 4)
  // 0: outer "a"
  assert_eq(key_events[0].0, [])
  assert_eq(key_events[0].1, "a")
  assert_eq(key_events[0].2, [])
  assert_false(key_events[0].3)
  // 1: inner "a" (different object scope -> NOT duplicate!)
  assert_eq(key_events[1].0, [PathSeg::Key("a")])
  assert_eq(key_events[1].1, "a")
  assert_eq(key_events[1].2, [])
  assert_false(key_events[1].3)
  // 2: outer "b"
  assert_eq(key_events[2].0, [])
  assert_eq(key_events[2].1, "b")
  assert_eq(key_events[2].2, ["a"])
  assert_false(key_events[2].3)
  // 3: outer duplicate "a"
  assert_eq(key_events[3].0, [])
  assert_eq(key_events[3].1, "a")
  assert_eq(key_events[3].2, ["a", "b"])
  assert_true(key_events[3].3)
}

///|
test "inc_json exact number preservation via parse_json_exact" {
  let cases = ["1.0", "1e308", "1e309", "999999999999999999999999999", "-0.0"]
  for raw in cases {
    let st = IncJsonState::new()
    let evts = st.accept_str(raw).unwrap()
    assert_eq(evts.length(), 0) // number still open until delimiter or finish()
    assert_true(st.is_complete_value())
    let cur = st.current_root_json().unwrap()
    match cur {
      Number(_, repr=Some(r)) => assert_eq(r, raw)
      _ => fail("expected Number with exact repr for \{raw}")
    }
    let (finished, fin_evts) = st.finish().unwrap()
    assert_eq(fin_evts.length(), 1)
    match finished {
      Number(n, repr=Some(r)) => {
        assert_eq(r, raw)
        let d = dec_from_json_number(n, Some(r)).unwrap()
        assert_true(d.is_integer())
      }
      _ => fail("expected Number with exact repr after finish for \{raw}")
    }
  }

  // Exact bignum inequality inside an array
  let st = IncJsonState::new()
  let _ = st
    .accept_str("[999999999999999999999999999,999999999999999999999999998]")
    .unwrap()
  let root = st.current_root_json().unwrap()
  match root {
    Array(items) => {
      assert_eq(items.length(), 2)
      assert_false(json_deep_equal(items[0], items[1]))
    }
    _ => fail("expected Array")
  }
}

///|
test "inc_json mid-stream invalid number rejection and completeness tracking" {
  let bad_numbers = [
    "01", "-01", "1.a", "1. ", "1e+a", "1e ", "1e-", "--1", "1.2.3", "0a", "[1.]",
    "{\"a\":1e}",
  ]
  for bad in bad_numbers {
    let st = IncJsonState::new()
    match st.accept_str(bad) {
      Ok(_) =>
        // If accepted without error, finish() MUST fail (e.g. "1e-")
        assert_true(st.finish() is Err(_))
      Err(_) => assert_true(st.is_in_error())
    }
  }
  // Explicitly verify immediate mid-stream rejection (before EOF!)
  for immediate_bad in ["01", "1.a", "1e+a", "--1", "1.2.3"] {
    let st = IncJsonState::new()
    assert_true(st.accept_str(immediate_bad) is Err(_))
    assert_true(st.is_in_error())
    // Subsequent calls stay in error
    assert_true(st.accept_char('0') is Err(_))
    assert_true(st.finish() is Err(_))
    assert_false(st.is_complete_value())
    assert_true(st.current_root_json() is None)
  }

  // Step-by-step completeness tracking on "-1.5e+2"
  let st = IncJsonState::new()
  assert_false(st.is_complete_value())
  let _ = st.accept_char('-').unwrap()
  assert_false(st.is_complete_value())
  let _ = st.accept_char('1').unwrap()
  assert_true(st.is_complete_value())
  let _ = st.accept_char('.').unwrap()
  assert_false(st.is_complete_value())
  let _ = st.accept_char('5').unwrap()
  assert_true(st.is_complete_value())
  let _ = st.accept_char('e').unwrap()
  assert_false(st.is_complete_value())
  let _ = st.accept_char('+').unwrap()
  assert_false(st.is_complete_value())
  let _ = st.accept_char('2').unwrap()
  assert_true(st.is_complete_value())
  // Trailing space finalizes number immediately
  let evts = st.accept_char(' ').unwrap()
  assert_eq(evts.length(), 1)
  match evts[0] {
    IncJsonEvent::RootClosed(Number(_, repr=Some(r))) => assert_eq(r, "-1.5e+2")
    _ => fail("expected RootClosed(-1.5e+2)")
  }
  // Trailing garbage after root whitespace fails
  assert_true(st.accept_char('x') is Err(_))
}

///|
test "inc_json string escapes surrogate pairs control chars and escaped keys" {
  // Surrogate pair + all standard escapes
  let st = IncJsonState::new()
  let raw = "\"a\\\"b\\\\c\\/d\\b\\f\\n\\r\\t\\u0041\\uD83D\\uDE00\""
  let evts = st.accept_str(raw).unwrap()
  assert_eq(evts.length(), 1)
  match evts[0] {
    IncJsonEvent::RootClosed(String(s)) => {
      let expected = match parse_json_exact(raw).unwrap() {
        String(es) => es
        _ => abort("unreachable")
      }
      assert_eq(s, expected)
      assert_true(s.contains("😀"))
    }
    _ => fail("expected RootClosed(String)")
  }

  // Escaped key in object
  let st_key = IncJsonState::new()
  let key_evts = st_key.accept_str("{\"k\\\"\\n\\u0042\": 7}").unwrap()
  match key_events_first(key_evts) {
    Some(k) => assert_eq(k, "k\"\nB")
    None => fail("expected KeyClosed")
  }

  // Unescaped DEL (0x7F) is legal in RFC 8259
  let st_del = IncJsonState::new()
  assert_true(st_del.accept_str("\"\u{7F}\"") is Ok(_))

  // Unescaped control characters < 0x20 MUST be rejected immediately
  let st_ctrl = IncJsonState::new()
  let _ = st_ctrl.accept_char('"').unwrap()
  assert_true(st_ctrl.accept_char('\n') is Err(_))

  let st_nul = IncJsonState::new()
  let _ = st_nul.accept_char('"').unwrap()
  assert_true(st_nul.accept_char('\u{00}') is Err(_))

  // Invalid escapes MUST be rejected immediately
  let st_bad_esc = IncJsonState::new()
  assert_true(st_bad_esc.accept_str("\"\\a\"") is Err(_))
  let st_bad_hex = IncJsonState::new()
  assert_true(st_bad_hex.accept_str("\"\\u12G4\"") is Err(_))
}

///|
fn key_events_first(evts : Array[IncJsonEvent]) -> String? {
  for ev in evts {
    match ev {
      IncJsonEvent::KeyClosed(_, k, _, _) => return Some(k)
      _ => ()
    }
  }
  None
}

///|
test "inc_json root primitives structural errors and trailing garbage" {
  // true, false, null, string at root with leading/trailing whitespace
  for
    pair in [
      ("  true \n", "true"),
      ("\tfalse\r", "false"),
      (" null ", "null"),
      (" \"hi\" ", "\"hi\""),
    ] {
    let st = IncJsonState::new()
    let evts = st.accept_str(pair.0).unwrap()
    assert_eq(evts.length(), 1)
    assert_true(st.is_complete_value())
    let (v, fin_evts) = st.finish().unwrap()
    assert_eq(fin_evts.length(), 0)
    assert_true(json_deep_equal(v, parse_json_exact(pair.1).unwrap()))
  }

  // Root number finalized by finish()
  let st_num = IncJsonState::new()
  let evts = st_num.accept_str("  42").unwrap()
  assert_eq(evts.length(), 0)
  assert_true(st_num.is_complete_value())
  let (v, fin1) = st_num.finish().unwrap()
  assert_eq(fin1.length(), 1)
  assert_true(json_deep_equal(v, parse_json_exact("42").unwrap()))
  // Second finish() is idempotent
  let (_, fin2) = st_num.finish().unwrap()
  assert_eq(fin2.length(), 0)

  // Invalid syntax and trailing garbage
  let invalid_inputs = [
    "{,}", "{\"a\":1,}", "{\"a\" 1}", "{\"a\":}", "{\"a\":1 \"b\":2}", "[,]", "[1,]",
    "[1 2]", "{\"a\":1]", "[1}", "}", "]", "truefalse", "{} 1", "42 43", "tru",
  ]
  for bad in invalid_inputs {
    let st = IncJsonState::new()
    match st.accept_str(bad) {
      Ok(_) => assert_true(st.finish() is Err(_))
      Err(_) => assert_true(st.is_in_error())
    }
  }
}

///|
test "inc_json clone deep isolation and reset" {
  let base = IncJsonState::new()
  let _ = base.accept_str("{\"items\":[1,{\"name\":\"al").unwrap()

  // Branch A completes with "alice" and adds a second item
  let branch_a = base.clone()
  // Branch B completes with "albert" and closes immediately
  let branch_b = base.clone()
  // Branch C triggers a syntax error
  let branch_c = base.clone()

  let _ = branch_a.accept_str("ice\"},2]}").unwrap()
  let _ = branch_b.accept_str("bert\"}]}").unwrap()
  assert_true(branch_c.accept_str("x\n") is Err(_))

  // Verify base is completely untouched and still mid-string!
  assert_false(base.is_in_error())
  assert_false(base.is_complete_value())
  assert_true(base.current_root_json() is None)

  // Verify branch A and branch B produced independent exact ASTs
  let json_a = branch_a.current_root_json().unwrap()
  let json_b = branch_b.current_root_json().unwrap()
  assert_true(
    json_deep_equal(
      json_a,
      parse_json_exact("{\"items\":[1,{\"name\":\"alice\"},2]}").unwrap(),
    ),
  )
  assert_true(
    json_deep_equal(
      json_b,
      parse_json_exact("{\"items\":[1,{\"name\":\"albert\"}]}").unwrap(),
    ),
  )
  assert_false(json_deep_equal(json_a, json_b))

  // Base itself can still finish along a third independent path!
  let _ = base.accept_str("ex\"}],\"extra\":true}").unwrap()
  assert_true(base.is_complete_value())
  assert_true(
    json_deep_equal(
      base.current_root_json().unwrap(),
      parse_json_exact("{\"items\":[1,{\"name\":\"alex\"}],\"extra\":true}").unwrap(),
    ),
  )

  // Clone mid-number isolation
  let num_base = IncJsonState::new()
  let _ = num_base.accept_str("12").unwrap()
  let num_a = num_base.clone()
  let num_b = num_base.clone()
  let _ = num_a.accept_str("3").unwrap()
  let _ = num_b.accept_str(".5").unwrap()
  assert_true(
    json_deep_equal(
      num_base.current_root_json().unwrap(),
      parse_json_exact("12").unwrap(),
    ),
  )
  assert_true(
    json_deep_equal(
      num_a.current_root_json().unwrap(),
      parse_json_exact("123").unwrap(),
    ),
  )
  assert_true(
    json_deep_equal(
      num_b.current_root_json().unwrap(),
      parse_json_exact("12.5").unwrap(),
    ),
  )

  // reset() clears both completed state and error state
  branch_c.reset()
  assert_false(branch_c.is_in_error())
  assert_false(branch_c.is_complete_value())
  let _ = branch_c.accept_str("[true,null]").unwrap()
  assert_true(branch_c.is_complete_value())
  assert_true(
    json_deep_equal(
      branch_c.current_root_json().unwrap(),
      parse_json_exact("[true,null]").unwrap(),
    ),
  )
}

///|
test "inc_json single char closes number and container together plus Show formatting" {
  // Closing '}' on {"x":1.5e2} emits PropertyValueClosed, ObjectClosed, RootClosed in one accept_char
  let st = IncJsonState::new()
  let prefix_evts = st.accept_str("{\"x\":1.5e2").unwrap()
  assert_eq(prefix_evts.length(), 1) // KeyClosed("x")
  assert_true(Show::to_string(prefix_evts[0]).contains("KeyClosed"))
  assert_true(Show::to_string(PathSeg::Key("x")).contains("Key"))
  assert_true(Show::to_string(PathSeg::Index(0)).contains("Index(0)"))

  let close_evts = st.accept_char('}').unwrap()
  assert_eq(close_evts.length(), 3)
  assert_true(Show::to_string(close_evts[0]).contains("PropertyValueClosed"))
  assert_true(Show::to_string(close_evts[1]).contains("ObjectClosed"))
  assert_true(Show::to_string(close_evts[2]).contains("RootClosed"))

  // Closing ']' on [1,2] emits ArrayItemClosed, ArrayClosed, RootClosed in one accept_char
  let st_arr = IncJsonState::new()
  let _ = st_arr.accept_str("[1,2").unwrap()
  let arr_close_evts = st_arr.accept_char(']').unwrap()
  assert_eq(arr_close_evts.length(), 3)
  assert_true(Show::to_string(arr_close_evts[0]).contains("ArrayItemClosed"))
  assert_true(Show::to_string(arr_close_evts[1]).contains("ArrayClosed"))
  assert_true(Show::to_string(arr_close_evts[2]).contains("RootClosed"))
}

///|
test "inc_json iterative clone_json_deep handles 6000-level nesting without stack overflow" {
  let mut deep = Json::number(1.0)
  for i = 0; i < 6000; i = i + 1 {
    deep = Json::array([deep])
  }
  let cloned = clone_json_deep(deep)
  assert_true(json_deep_equal(deep, cloned))
}

///|
test "schema_decoder genuine runtime stack-overflow fallback is transactional, per-token isolated, clone-safe, and resettable" {
  // Construct a PureGbnf SchemaDecoder backed by an intentionally ambiguous non-tail
  // grammar (`r_i ::= "x" r_{i+1} "z" | "x" r_{i+1} "z"` for i=0..12) whose 13 binary
  // frames remain on the stack, creating `2^13 = 8192` distinct active stacks
  // (> `max_active_stacks = 4096`) on `"xxxxxxxxxxxxxzzzzzzzzzzzzz"` while valid under `{"type":"string"}`.
  let gbnf =
    #|root ::= "\"" r0 "\""
    #|r0 ::= "x" r1 "z" | "x" r1 "z"
    #|r1 ::= "x" r2 "z" | "x" r2 "z"
    #|r2 ::= "x" r3 "z" | "x" r3 "z"
    #|r3 ::= "x" r4 "z" | "x" r4 "z"
    #|r4 ::= "x" r5 "z" | "x" r5 "z"
    #|r5 ::= "x" r6 "z" | "x" r6 "z"
    #|r6 ::= "x" r7 "z" | "x" r7 "z"
    #|r7 ::= "x" r8 "z" | "x" r8 "z"
    #|r8 ::= "x" r9 "z" | "x" r9 "z"
    #|r9 ::= "x" r10 "z" | "x" r10 "z"
    #|r10 ::= "x" r11 "z" | "x" r11 "z"
    #|r11 ::= "x" r12 "z" | "x" r12 "z"
    #|r12 ::= "x" "z" | "x" "z"
  let cg = compile(gbnf).unwrap()
  // Confirm the raw grammar genuinely overflows `max_active_stacks = 4096`.
  let raw_st = GrammarState::new(cg)
  let good = "\"xxxxxxxxxxxxxzzzzzzzzzzzzz\""
  assert_false(raw_st.accept_str(good))
  assert_true(raw_st.stack_limit_exceeded())

  let validator = Draft202012Validator::new("{\"type\":\"string\"}").unwrap()
  let dec : SchemaDecoder = {
    initial_mode: DecoderMode::PureGbnf,
    initial_gbnf_grammar: cg,
    mode: DecoderMode::PureGbnf,
    validator,
    gbnf_state: GrammarState::new(cg),
    inc_json: None,
    raw_buf: [],
    domain_gbnf_text: None,
    has_dynamic_ref: false,
    initial_dead: false,
    dead: false,
    last_err: None,
    prune_eval_steps: 0,
    root_must_hold: [],
    mh_trie: [PathTrieNode::new()],
    last_mh_path: None,
    last_mh_schemas: [],
    last_mh_cost: 0,
    last_mh_trie_id: -1,
  }
  // 1. Non-mutating probes & per-token isolated mask_vocab do not poison subsequent tokens or mutate mode
  assert_false(dec.can_accept_str("["))
  assert_true(dec.can_accept_str(good))
  assert_false(dec.can_accept_str("["))
  assert_eq(dec.mode(), DecoderMode::PureGbnf)
  assert_eq(dec.allowed_token_ids(["<eos>", "[", good], eos_token_id=0), [2])
  assert_eq(dec.allowed_token_ids(["<eos>", good, "["], eos_token_id=0), [1])
  assert_eq(dec.mode(), DecoderMode::PureGbnf)

  // 2. Rejected overflowing transaction rolls back cleanly keeping PureGbnf mode
  assert_false(dec.accept_str("\"xxxxxxxxxxxxxzzzzzzzzzzzzz\"!"))
  assert_eq(dec.mode(), DecoderMode::PureGbnf)
  assert_false(dec.is_complete())

  // 3. Clone preserves independent PureGbnf state; committing good transitions to StatefulLayer2
  let branch = dec.clone()
  assert_true(dec.accept_str(good))
  assert_eq(dec.mode(), DecoderMode::StatefulLayer2)
  assert_true(dec.is_complete())
  assert_eq(dec.allowed_token_ids(["<eos>"], eos_token_id=0), [0])
  assert_eq(branch.mode(), DecoderMode::PureGbnf)
  assert_false(branch.is_complete())

  // 4. reset() restores initial PureGbnf mode cleanly
  dec.reset()
  assert_eq(dec.mode(), DecoderMode::PureGbnf)
  assert_false(dec.is_complete())
}
