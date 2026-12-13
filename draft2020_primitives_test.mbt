///|
test "decimal_parse_and_equality" {
  let a = @moon-gbnf.parse_dec_num("0.0001").unwrap()
  let b = @moon-gbnf.parse_dec_num("1e-4").unwrap()
  let c = @moon-gbnf.parse_dec_num("0.0001000").unwrap()
  assert_true(a.eq(b))
  assert_true(a.eq(c))
  assert_eq(a.compare(b), 0)

  let z1 = @moon-gbnf.parse_dec_num("0").unwrap()
  let z2 = @moon-gbnf.parse_dec_num("-0.0").unwrap()
  let z3 = @moon-gbnf.parse_dec_num("-0e+100").unwrap()
  assert_true(z1.eq(z2))
  assert_true(z1.eq(z3))
  assert_true(z2.is_integer())
  assert_eq(z2.to_int_exact(), Some(0))

  // Huge exponents and bignums
  let big1 = @moon-gbnf.parse_dec_num(
    "12345678910111213141516171819202122232425262728293031",
  ).unwrap()
  let big2 = @moon-gbnf.parse_dec_num(
    "12345678910111213141516171819202122232425262728293032",
  ).unwrap()
  assert_true(big1.is_integer())
  assert_eq(big1.compare(big2), -1)
  assert_eq(big2.compare(big1), 1)
  assert_eq(big1.to_int_exact(), None)

  // Int32 boundary checks
  assert_eq(
    @moon-gbnf.parse_dec_num("2147483647").unwrap().to_int_exact(),
    Some(2147483647),
  )
  assert_eq(
    @moon-gbnf.parse_dec_num("-2147483648").unwrap().to_int_exact(),
    Some(-2147483648),
  )
  assert_eq(
    @moon-gbnf.parse_dec_num("2147483648").unwrap().to_int_exact(),
    None,
  )
  assert_eq(
    @moon-gbnf.parse_dec_num("-2147483649").unwrap().to_int_exact(),
    None,
  )

  // High-precision float comparison from optional/bignum.json
  let hp_max = @moon-gbnf.parse_dec_num("972783798187987123879878123.18878137").unwrap()
  let hp_lo = @moon-gbnf.parse_dec_num("972783798187987123879878123.188781369").unwrap()
  let hp_hi = @moon-gbnf.parse_dec_num("972783798187987123879878123.188781371").unwrap()
  assert_eq(hp_lo.compare(hp_max), -1)
  assert_eq(hp_hi.compare(hp_max), 1)
  assert_false(hp_max.is_integer())

  // Negative high-precision comparison
  let nhp_min = @moon-gbnf.parse_dec_num(
    "-972783798187987123879878123.18878137",
  ).unwrap()
  let nhp_above = @moon-gbnf.parse_dec_num(
    "-972783798187987123879878123.188781369",
  ).unwrap()
  let nhp_below = @moon-gbnf.parse_dec_num(
    "-972783798187987123879878123.188781371",
  ).unwrap()
  assert_eq(nhp_above.compare(nhp_min), 1)
  assert_eq(nhp_below.compare(nhp_min), -1)

  // Huge exponent difference without OOM
  let tiny = @moon-gbnf.parse_dec_num("1e-1000000").unwrap()
  let huge = @moon-gbnf.parse_dec_num("1e1000000").unwrap()
  assert_eq(tiny.compare(huge), -1)
  assert_true(huge.is_integer())
  assert_false(tiny.is_integer())

  // Invalid strings
  assert_true(@moon-gbnf.parse_dec_num("") is None)
  assert_true(@moon-gbnf.parse_dec_num("abc") is None)
  assert_true(@moon-gbnf.parse_dec_num("1.") is None)
  assert_true(@moon-gbnf.parse_dec_num("1e") is None)
}

///|
test "decimal_is_multiple_of_exact" {
  let check = fn(num : String, div : String) -> Bool {
    @moon-gbnf.parse_dec_num(num)
    .unwrap()
    .is_multiple_of(@moon-gbnf.parse_dec_num(div).unwrap())
  }
  assert_true(check("10", "2"))
  assert_false(check("7", "2"))
  assert_true(check("0", "1.5"))
  assert_true(check("4.5", "1.5"))
  assert_true(check("-4.5", "1.5"))
  assert_false(check("35", "1.5"))
  assert_true(check("0.0075", "0.0001"))
  assert_false(check("0.00751", "0.0001"))
  assert_true(check("4e-8", "1e-8"))
  assert_false(check("1.5e-8", "1e-8"))
  assert_true(check("8.75", "0.25"))
  assert_false(check("8.75000000000001", "0.25"))
  assert_false(check("1e308", "0.123456789"))
  assert_true(check("1e308", "0.5"))
  assert_true(check("1e309", "0.5"))
  assert_true(check("1e309", "0.125"))
  assert_true(check("12391239123", "1e-8"))
  assert_false(check("1e-20", "1"))
  assert_true(check("300000000000000000000", "3"))
  assert_false(check("100000000000000000000", "3"))
  assert_true(check("1.0", "0.04"))
  assert_false(check("1.0", "0.08"))
  assert_false(check("10", "0"))
  assert_false(check("10", "-2"))
}

///|
test "decimal_parse_json_exact_and_deep_equal" {
  // Verify 1e309 and huge bignums parse with exact repr preserved
  let j_overflow = match @moon-gbnf.parse_json_exact("1e309") {
    Ok(j) => j
    Err(e) => fail("expected 1e309 to parse: \{e}")
  }
  match j_overflow {
    Number(n, repr~) => {
      let d = @moon-gbnf.dec_from_json_number(n, repr).unwrap()
      assert_true(d.is_integer())
      assert_true(d.is_multiple_of(@moon-gbnf.parse_dec_num("0.5").unwrap()))
    }
    _ => fail("expected Number")
  }

  let j_big = match
    @moon-gbnf.parse_json_exact(
      "98249283749234923498293171823948729348710298301928331",
    ) {
    Ok(j) => j
    Err(e) => fail("expected bignum to parse: \{e}")
  }
  let j_big_plus1 = match
    @moon-gbnf.parse_json_exact(
      "98249283749234923498293171823948729348710298301928332",
    ) {
    Ok(j) => j
    Err(e) => fail("expected bignum+1 to parse: \{e}")
  }
  assert_false(@moon-gbnf.json_deep_equal(j_big, j_big_plus1))

  // High-precision decimals from optional/bignum.json
  let hp1 = @moon-gbnf.parse_json_exact("0.123456789123456789").unwrap()
  let hp1_tz = @moon-gbnf.parse_json_exact("0.1234567891234567890").unwrap()
  let hp2 = @moon-gbnf.parse_json_exact("0.123456789123456790").unwrap()
  assert_true(@moon-gbnf.json_deep_equal(hp1, hp1_tz))
  assert_false(@moon-gbnf.json_deep_equal(hp1, hp2))

  // Type distinctions: true != 1, false != 0, 1 == 1.0
  assert_false(
    @moon-gbnf.json_deep_equal(
      @moon-gbnf.parse_json_exact("true").unwrap(),
      @moon-gbnf.parse_json_exact("1").unwrap(),
    ),
  )
  assert_false(
    @moon-gbnf.json_deep_equal(
      @moon-gbnf.parse_json_exact("false").unwrap(),
      @moon-gbnf.parse_json_exact("0").unwrap(),
    ),
  )
  assert_true(
    @moon-gbnf.json_deep_equal(
      @moon-gbnf.parse_json_exact("1").unwrap(),
      @moon-gbnf.parse_json_exact("1.0").unwrap(),
    ),
  )

  // Object key order independence & array order dependence
  let o1 = @moon-gbnf.parse_json_exact("{\"a\": 1, \"b\": [1.0, 2]}").unwrap()
  let o2 = @moon-gbnf.parse_json_exact("{\"b\": [1, 2.00], \"a\": 1e0}").unwrap()
  let o3 = @moon-gbnf.parse_json_exact("{\"b\": [2, 1], \"a\": 1}").unwrap()
  assert_true(@moon-gbnf.json_deep_equal(o1, o2))
  assert_false(@moon-gbnf.json_deep_equal(o1, o3))
}

///|
test "ecma_regex_syntax_validation" {
  // Valid ECMA-262 patterns (format-regex.json & optional/format-regex.json)
  assert_true(@moon-gbnf.ecma_regex_is_valid(""))
  assert_true(@moon-gbnf.ecma_regex_is_valid("([abc])+\\s+$"))
  assert_true(@moon-gbnf.ecma_regex_is_valid("a|b"))
  assert_true(@moon-gbnf.ecma_regex_is_valid("a{2,3}"))
  assert_true(@moon-gbnf.ecma_regex_is_valid("[^a-z]"))
  assert_true(@moon-gbnf.ecma_regex_is_valid("a+?"))
  assert_true(@moon-gbnf.ecma_regex_is_valid("(?<name>x)"))
  assert_true(@moon-gbnf.ecma_regex_is_valid("(?<n>a)\\k<n>"))
  assert_true(@moon-gbnf.ecma_regex_is_valid("(?<=a+)b"))
  assert_true(@moon-gbnf.ecma_regex_is_valid("[]"))
  assert_true(@moon-gbnf.ecma_regex_is_valid("[^]"))
  assert_true(@moon-gbnf.ecma_regex_is_valid("\\cA"))

  // Invalid ECMA-262 patterns
  assert_false(@moon-gbnf.ecma_regex_is_valid("^(abc]"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("*a"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("[z-a]"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("\\"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("a)"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("[abc"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("\\a"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("(?P<name>x)"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("(?P<n>a)(?P=n)"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("(?#comment)a"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("(?i)abc"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("(?ims)abc"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("a{3,2}"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("a**"))
  assert_false(@moon-gbnf.ecma_regex_is_valid("(+)"))
}

///|
test "ecma_regex_matching_semantics" {
  let m = fn(pat : String, txt : String) -> Bool {
    match @moon-gbnf.ecma_regex_matches(pat, txt) {
      Ok(b) => b
      Err(e) => abort("regex compile failed for \{pat}: \{e}")
    }
  }
  // Unanchored substring
  assert_true(m("a+", "xxaayy"))
  // $ does NOT match trailing newline
  assert_false(m("^abc$", "abc\n"))
  assert_true(m("^abc$", "abc"))
  // . does not match line terminators
  assert_true(m("^.$", "a"))
  assert_false(m("^.$", "\n"))
  assert_false(m("^.$", "\r"))
  assert_false(m("^.$", "\u{2028}"))
  assert_false(m("^.$", "\u{2029}"))
  // Control escapes
  assert_true(m("^\\cC$", "\u{0003}"))
  assert_true(m("^\\cc$", "\u{0003}"))
  // \d and \w are ASCII-only
  assert_true(m("^\\d$", "0"))
  assert_false(m("^\\d$", "\u{07c0}"))
  assert_true(m("^\\D$", "\u{07c0}"))
  assert_true(m("^\\w$", "a"))
  assert_false(m("^\\w$", "é"))
  assert_true(m("^\\W$", "é"))
  // \s includes Unicode Space_Separator & BOM
  assert_true(m("^\\s$", "\u{00a0}"))
  assert_true(m("^\\s$", "\u{feff}"))
  assert_true(m("^\\s$", "\u{2003}"))
  assert_false(m("^\\s$", "\u{2013}"))
  // Non-BMP Unicode (optional/non-bmp-regex.json)
  assert_true(m("^🐲*$", ""))
  assert_true(m("^🐲*$", "🐲"))
  assert_true(m("^🐲*$", "🐲🐲"))
  assert_false(m("^🐲*$", "🐉"))
  // Surrogate pair escape combining
  assert_true(m("^\\uD83D\\uDC32$", "🐲"))
  assert_true(m("^\\u{1F432}$", "🐲"))
  // Unicode property escapes
  assert_true(m("^\\p{Letter}+$", "Hello"))
  assert_true(m("^\\p{Letter}+$", "πλ"))
  assert_false(m("^\\p{Letter}+$", "123"))
  assert_true(m("\\p{Letter}cole", "l'école"))
  assert_false(m("\\p{Letter}cole", "L'ÉCOLE"))
  assert_true(m("^\\p{digit}+$", "42"))
  assert_true(m("^\\p{digit}+$", "৪২"))
  assert_false(m("^\\p{digit}+$", "-%#"))
  // Lookahead, variable-width lookbehind, backrefs, word boundary
  assert_true(m("foo(?=bar)", "foobar"))
  assert_false(m("foo(?=bar)", "foobaz"))
  assert_true(m("foo(?!bar)", "foobaz"))
  assert_true(m("(?<=a+)b", "aaab"))
  assert_false(m("(?<=a+)b", "cb"))
  assert_true(m("(?<!a+)b", "cb"))
  assert_false(m("(?<!a+)b", "ab"))
  assert_true(m("^(\\w+)-\\1$", "abc-abc"))
  assert_false(m("^(\\w+)-\\1$", "abc-def"))
  assert_true(m("^(?<w>\\w+)-\\k<w>$", "xyz-xyz"))
  assert_true(m("\\bcat\\b", "a cat!"))
  assert_false(m("\\bcat\\b", "concatenate"))
  // Empty-matching loop and pathological backtracking terminate cleanly
  assert_true(m("(a*)*$", "aaa"))
  assert_false(m("^(a+)+b$", "aaaaaaaaaaaaaaaaaaaaaaaaac"))
}

///|
test "unicode_codepoint_len_basic_and_non_bmp" {
  assert_eq(@moon-gbnf.unicode_codepoint_len(""), 0)
  assert_eq(@moon-gbnf.unicode_codepoint_len("abc"), 3)
  assert_eq(@moon-gbnf.unicode_codepoint_len("💩"), 1)
  assert_eq(@moon-gbnf.unicode_codepoint_len("🐲🐲"), 2)
  assert_eq(@moon-gbnf.unicode_codepoint_len("a💩b"), 3)
}

///|
test "format_date_time_and_duration" {
  let vf = fn(f : String, s : String) -> Bool {
    @moon-gbnf.validate_format_value(f, s)
  }
  // date
  assert_true(vf("date", "1963-06-19"))
  assert_true(vf("date", "2020-02-29"))
  assert_true(vf("date", "0400-02-29"))
  assert_false(vf("date", "2021-02-29"))
  assert_false(vf("date", "0100-02-29"))
  assert_false(vf("date", "2100-02-29"))
  assert_false(vf("date", "2020-04-31"))
  assert_false(vf("date", "1963-06-1৪"))
  assert_false(vf("date", "2020-01-01\n"))

  // time (including leap second UTC adjustment)
  assert_true(vf("time", "08:30:06Z"))
  assert_true(vf("time", "08:30:06.283185z"))
  assert_true(vf("time", "12:34:56-00:00"))
  assert_true(vf("time", "23:59:60Z"))
  assert_true(vf("time", "01:29:60+01:30"))
  assert_true(vf("time", "23:29:60+23:30"))
  assert_true(vf("time", "15:59:60-08:00"))
  assert_true(vf("time", "00:29:60-23:30"))
  assert_false(vf("time", "22:59:60Z"))
  assert_false(vf("time", "23:58:60Z"))
  assert_false(vf("time", "23:59:60+01:00"))
  assert_false(vf("time", "23:59:60-00:30"))
  assert_false(vf("time", "12:00:00"))
  assert_false(vf("time", "08:30:06.Z"))

  // date-time
  assert_true(vf("date-time", "1963-06-19T08:30:06.283185Z"))
  assert_true(vf("date-time", "1963-06-19t08:30:06z"))
  assert_true(vf("date-time", "1998-12-31T15:59:60.123-08:00"))
  assert_false(vf("date-time", "1998-12-31T22:59:60Z"))
  assert_false(vf("date-time", "1990-02-31T15:59:59Z"))
  assert_false(vf("date-time", "1963-06-19 08:30:06Z"))

  // duration (RFC 3339 Appendix A)
  assert_true(vf("duration", "P4DT12H30M5S"))
  assert_true(vf("duration", "P2W"))
  assert_true(vf("duration", "P1Y2M3DT4H5M6S"))
  assert_true(vf("duration", "P1Y2M"))
  assert_true(vf("duration", "PT1H2M"))
  assert_true(vf("duration", "PT1M2S"))
  assert_false(vf("duration", "P"))
  assert_false(vf("duration", "PT"))
  assert_false(vf("duration", "P1YT"))
  assert_false(vf("duration", "P1Y2D"))
  assert_false(vf("duration", "PT1H2S"))
  assert_false(vf("duration", "P1Y2W"))
  assert_false(vf("duration", "PT0.5S"))
  assert_false(vf("duration", "P২Y"))
}

///|
test "format_uuid_ip_hostname_email" {
  let vf = fn(f : String, s : String) -> Bool {
    @moon-gbnf.validate_format_value(f, s)
  }
  // uuid
  assert_true(vf("uuid", "2eb8aa08-AA98-11ea-B4Aa-73B441D16380"))
  assert_false(vf("uuid", "2eb8aa08-aa98-11ea-b4ga-73b441d16380"))
  assert_false(vf("uuid", "urn:uuid:2eb8aa08-aa98-11ea-b4aa-73b441d16380"))

  // ipv4 & ipv6
  assert_true(vf("ipv4", "192.168.0.1"))
  assert_true(vf("ipv4", "0.0.0.0"))
  assert_true(vf("ipv4", "255.255.255.255"))
  assert_false(vf("ipv4", "256.0.0.1"))
  assert_false(vf("ipv4", "127.0.1"))
  assert_false(vf("ipv4", "192.168.0.1/24"))

  assert_true(vf("ipv6", "::1"))
  assert_true(vf("ipv6", "::"))
  assert_true(vf("ipv6", "2001:DB8::1"))
  assert_true(vf("ipv6", "::ffff:192.168.0.1"))
  assert_true(vf("ipv6", "::1:2:3:4:5:1.2.3.4"))
  assert_false(vf("ipv6", "::ffff:192.168.0.01"))
  assert_false(vf("ipv6", "1:2:3:4:5:6:7:8::"))
  assert_false(vf("ipv6", "fe80::a%eth1"))
  assert_false(vf("ipv6", "1::2::3"))

  // hostname & idn-hostname (including Punycode / IDNA2008 rules)
  assert_true(vf("hostname", "www.example.com"))
  assert_true(vf("hostname", "xn--9n2bp8q.xn--9t4b11yi5a"))
  assert_true(vf("hostname", "xn--ll-0ea"))
  assert_true(vf("hostname", "xn--ngba5hb2804a"))
  assert_true(vf("hostname", "xn--k8j5u"))
  assert_false(vf("hostname", "-hostname"))
  assert_false(vf("hostname", "xn--X"))
  assert_false(vf("hostname", "xn--al-0ea"))
  assert_false(vf("hostname", "xn--ngb6iyr"))
  assert_false(vf("hostname", "XN--aa---o47jg78q"))
  assert_false(vf("hostname", "xn--07jt112bpxg.xn--9t4b11yi5a"))
  assert_false(vf("hostname", "xn--defabc-k64e"))
  assert_false(vf("hostname", "xn--vek"))

  assert_true(vf("idn-hostname", "실례.테스트"))
  assert_true(vf("idn-hostname", "a\u{3002}b"))
  assert_true(vf("idn-hostname", "l\u{00b7}l"))
  assert_true(vf("idn-hostname", "cafe\u{0301}.com"))
  assert_true(vf("idn-hostname", "xn--NXASMQ6B"))
  assert_true(vf("idn-hostname", "\u{ff58}\u{ff4e}--nxasmq6b"))
  assert_true(vf("idn-hostname", "\u{0628}\u{064a}\u{200c}\u{0628}\u{064a}"))
  assert_true(vf("idn-hostname", "\u{0915}\u{094d}\u{200d}\u{0937}"))
  assert_true(vf("idn-hostname", "\u{30fb}\u{3041}"))
  assert_false(vf("idn-hostname", "def\u{30fb}abc"))
  assert_false(vf("idn-hostname", "\u{30fb}"))
  assert_false(vf("idn-hostname", "\u{0300}hello"))
  assert_false(vf("idn-hostname", "0a.\u{05d0}"))
  assert_false(vf("idn-hostname", "a\u{05d0}"))
  assert_false(vf("idn-hostname", "\u{05d0}0\u{0660}"))
  assert_false(vf("idn-hostname", "xn--7a"))
  assert_false(vf("idn-hostname", "xn--0ca24w"))
  assert_false(vf("idn-hostname", "xn--example-"))
  assert_false(vf("idn-hostname", "xn---9uc"))

  // email & idn-email
  assert_true(vf("email", "joe.bloggs@example.com"))
  assert_true(vf("email", "\"joe@bloggs\"@example.com"))
  assert_true(vf("email", "joe.bloggs@[127.0.0.1]"))
  assert_true(vf("email", "a@[ipv6:::1]"))
  assert_true(vf("email", "test@255.255.255.255"))
  assert_false(vf("email", ".test@example.com"))
  assert_false(vf("email", "te..st@example.com"))
  assert_false(vf("email", "test(comment)@iana.org"))
  assert_false(vf("email", "a\u{00e9}@iana.org"))

  assert_true(vf("idn-email", "실례@실례.테스트"))
  assert_true(vf("idn-email", "user@cafe\u{0301}.com"))
  assert_false(vf("idn-email", "δοκιμή@\u{0300}례.테스트"))
  assert_false(vf("idn-email", "user\u{ff20}example.com"))
}

///|
test "format_uri_iri_template_and_pointers" {
  let vf = fn(f : String, s : String) -> Bool {
    @moon-gbnf.validate_format_value(f, s)
  }
  // uri & uri-reference
  assert_true(vf("uri", "http://foo.bar/?baz=qux#quux"))
  assert_true(vf("uri", "ldap://[2001:db8::7]/c=GB?objectClass?one"))
  assert_true(vf("uri", "http://087.10.0.1/"))
  assert_true(vf("uri", "http://example.com:/"))
  assert_false(vf("uri", "//foo.bar/?baz=qux#quux"))
  assert_false(vf("uri", "http://[::ffff:01.2.3.4]"))
  assert_false(vf("uri", "http://example.com/%6G"))
  assert_false(vf("uri", "http://2001:0db8:85a3:0000:0000:8a2e:0370:7334"))

  assert_true(vf("uri-reference", "//foo.bar/?baz=qux#quux"))
  assert_true(vf("uri-reference", ""))
  assert_true(vf("uri-reference", "./this:that"))
  assert_false(vf("uri-reference", "1:b"))
  assert_false(vf("uri-reference", "//a@b@example.com/"))

  // iri & iri-reference
  assert_true(vf("iri", "http://ƒøø.ßår/?∂éœ=πîx#πîüx"))
  assert_true(vf("iri", "http://ƒøø.ßår/?q=\u{f0000}"))
  assert_false(vf("iri", "htτp://example.com"))
  assert_true(vf("iri-reference", "/âππ/𐌀"))
  assert_false(vf("iri-reference", "â:b"))

  // uri-template
  assert_true(
    vf("uri-template", "http://example.com/dictionary/{term:1}/{term}"),
  )
  assert_true(vf("uri-template", "a'b"))
  assert_true(vf("uri-template", "{+var}"))
  assert_true(vf("uri-template", "{var*}"))
  assert_false(vf("uri-template", "{}"))
  assert_false(vf("uri-template", "{v:0}"))
  assert_false(vf("uri-template", "{v:01}"))
  assert_false(vf("uri-template", "{v:10000}"))
  assert_false(vf("uri-template", "{var:1*}"))
  assert_false(vf("uri-template", "a b"))

  // json-pointer & relative-json-pointer
  assert_true(vf("json-pointer", ""))
  assert_true(vf("json-pointer", "/foo/bar~0/baz~1/%a"))
  assert_true(vf("json-pointer", "/foo/bar/😎"))
  assert_false(vf("json-pointer", "/foo/bar~"))
  assert_false(vf("json-pointer", "/~2"))
  assert_false(vf("json-pointer", "#/"))

  assert_true(vf("relative-json-pointer", "0/foo/bar"))
  assert_true(vf("relative-json-pointer", "0#"))
  assert_true(vf("relative-json-pointer", "100"))
  assert_false(vf("relative-json-pointer", "01/a"))
  assert_false(vf("relative-json-pointer", "1#/foo"))
  assert_false(vf("relative-json-pointer", "/foo"))

  // Unknown format returns true
  assert_true(vf("unknown-custom-format", "anything!"))
}
