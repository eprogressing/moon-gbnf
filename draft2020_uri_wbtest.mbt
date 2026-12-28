///|
fn parse_test_json(s : String) -> Json {
  @json.parse(s) catch {
    e => abort("test JSON parse failed: \{e}")
  }
}

///|
fn SchemaRegistry::resolve_ref(
  self : SchemaRegistry,
  base_uri : String,
  ref_str : String,
) -> (SchemaResource, Json, String, Bool)? {
  let norm_base = strip_empty_fragment(base_uri)
  let from_res = match self.lookup_resource(norm_base) {
    Some(r) => r
    None =>
      {
        res_id: 0,
        canonical_uri: norm_base,
        schema: Json::object(Map([])),
        dialect_schema_uri: None,
        is_builtin: false,
        embedded_trie: EmbeddedTrieNode::new(),
        anchors: Map([]),
        dynamic_anchors: Map([]),
      }
  }
  match self.resolve_ref_from_checked(from_res, ref_str) {
    Some((res, sub, ptr, is_dyn, _)) => Some((res, sub, ptr, is_dyn))
    None => None
  }
}

///|
test "split_uri_fragment and strip_empty_fragment" {
  assert_eq(
    split_uri_fragment("https://example.com/a"),
    ("https://example.com/a", None),
  )
  assert_eq(
    split_uri_fragment("https://example.com/a#"),
    ("https://example.com/a", Some("")),
  )
  assert_eq(
    split_uri_fragment("https://example.com/a#/$defs/x"),
    ("https://example.com/a", Some("/$defs/x")),
  )
  assert_eq(
    split_uri_fragment("https://example.com/a#foo#bar"),
    ("https://example.com/a", Some("foo#bar")),
  )
  assert_eq(split_uri_fragment("#"), ("", Some("")))
  assert_eq(split_uri_fragment("#anchor"), ("", Some("anchor")))

  assert_eq(
    strip_empty_fragment("https://example.com/a#"),
    "https://example.com/a",
  )
  assert_eq(
    strip_empty_fragment("https://example.com/a#foo"),
    "https://example.com/a#foo",
  )
  assert_eq(
    strip_empty_fragment("https://example.com/a"),
    "https://example.com/a",
  )
  assert_eq(strip_empty_fragment("#"), "")
}

///|
test "resolve_uri_ref RFC 3986 section 5.4.1 normal examples" {
  let base = "http://a/b/c/d;p?q"
  assert_eq(resolve_uri_ref(base, "g:h"), "g:h")
  assert_eq(resolve_uri_ref(base, "g"), "http://a/b/c/g")
  assert_eq(resolve_uri_ref(base, "./g"), "http://a/b/c/g")
  assert_eq(resolve_uri_ref(base, "g/"), "http://a/b/c/g/")
  assert_eq(resolve_uri_ref(base, "/g"), "http://a/g")
  assert_eq(resolve_uri_ref(base, "//g"), "http://g")
  assert_eq(resolve_uri_ref(base, "?y"), "http://a/b/c/d;p?y")
  assert_eq(resolve_uri_ref(base, "g?y"), "http://a/b/c/g?y")
  assert_eq(resolve_uri_ref(base, "#s"), "http://a/b/c/d;p?q#s")
  assert_eq(resolve_uri_ref(base, "g#s"), "http://a/b/c/g#s")
  assert_eq(resolve_uri_ref(base, "g?y#s"), "http://a/b/c/g?y#s")
  assert_eq(resolve_uri_ref(base, ";x"), "http://a/b/c/;x")
  assert_eq(resolve_uri_ref(base, "g;x"), "http://a/b/c/g;x")
  assert_eq(resolve_uri_ref(base, "g;x?y#s"), "http://a/b/c/g;x?y#s")
  assert_eq(resolve_uri_ref(base, ""), "http://a/b/c/d;p?q")
  assert_eq(resolve_uri_ref(base, "."), "http://a/b/c/")
  assert_eq(resolve_uri_ref(base, "./"), "http://a/b/c/")
  assert_eq(resolve_uri_ref(base, ".."), "http://a/b/")
  assert_eq(resolve_uri_ref(base, "../"), "http://a/b/")
  assert_eq(resolve_uri_ref(base, "../g"), "http://a/b/g")
  assert_eq(resolve_uri_ref(base, "../.."), "http://a/")
  assert_eq(resolve_uri_ref(base, "../../"), "http://a/")
  assert_eq(resolve_uri_ref(base, "../../g"), "http://a/g")
}

///|
test "resolve_uri_ref RFC 3986 section 5.4.2 abnormal examples" {
  let base = "http://a/b/c/d;p?q"
  assert_eq(resolve_uri_ref(base, "../../../g"), "http://a/g")
  assert_eq(resolve_uri_ref(base, "../../../../g"), "http://a/g")
  assert_eq(resolve_uri_ref(base, "/./g"), "http://a/g")
  assert_eq(resolve_uri_ref(base, "/../g"), "http://a/g")
  assert_eq(resolve_uri_ref(base, "g."), "http://a/b/c/g.")
  assert_eq(resolve_uri_ref(base, ".g"), "http://a/b/c/.g")
  assert_eq(resolve_uri_ref(base, "g.."), "http://a/b/c/g..")
  assert_eq(resolve_uri_ref(base, "..g"), "http://a/b/c/..g")
  assert_eq(resolve_uri_ref(base, "./../g"), "http://a/b/g")
  assert_eq(resolve_uri_ref(base, "./g/."), "http://a/b/c/g/")
  assert_eq(resolve_uri_ref(base, "g/./h"), "http://a/b/c/g/h")
  assert_eq(resolve_uri_ref(base, "g/../h"), "http://a/b/c/h")
  assert_eq(resolve_uri_ref(base, "g;x=1/./y"), "http://a/b/c/g;x=1/y")
  assert_eq(resolve_uri_ref(base, "g;x=1/../y"), "http://a/b/c/y")
  assert_eq(resolve_uri_ref(base, "g?y/./x"), "http://a/b/c/g?y/./x")
  assert_eq(resolve_uri_ref(base, "g?y/../x"), "http://a/b/c/g?y/../x")
  assert_eq(resolve_uri_ref(base, "g#s/./x"), "http://a/b/c/g#s/./x")
  assert_eq(resolve_uri_ref(base, "g#s/../x"), "http://a/b/c/g#s/../x")
  // Strict parser (RFC 3986 §5.4.2)
  assert_eq(resolve_uri_ref(base, "http:g"), "http:g")
}

///|
test "resolve_uri_ref URN, file, authority-empty-path, and JSON Schema id.json cases" {
  // URN with fragment pointer & anchor
  assert_eq(
    resolve_uri_ref(
      "urn:uuid:deadbeef-1234-00ff-ff00-4321feebdaed", "#/$defs/bar",
    ),
    "urn:uuid:deadbeef-1234-00ff-ff00-4321feebdaed#/$defs/bar",
  )
  assert_eq(
    resolve_uri_ref(
      "urn:example:foo-bar-baz-qux?+CCResolve:cc=uk", "#/$defs/bar",
    ),
    "urn:example:foo-bar-baz-qux?+CCResolve:cc=uk#/$defs/bar",
  )
  assert_eq(
    resolve_uri_ref("urn:example:weather?=op=map&lat=39.56", "#anchor"),
    "urn:example:weather?=op=map&lat=39.56#anchor",
  )
  // file:/// URIs (*nix and Windows)
  assert_eq(
    resolve_uri_ref("file:///folder/file.json", "#/$defs/foo"),
    "file:///folder/file.json#/$defs/foo",
  )
  assert_eq(
    resolve_uri_ref("file:///c:/folder/file.json", "#/$defs/foo"),
    "file:///c:/folder/file.json#/$defs/foo",
  )
  // Authority with empty path
  assert_eq(
    resolve_uri_ref("http://example.com", "foo.json"),
    "http://example.com/foo.json",
  )
  // Network-path reference
  assert_eq(
    resolve_uri_ref("http://example.com/a.json", "//other.example.com/b.json"),
    "http://other.example.com/b.json",
  )
  // Trailing dot / dot-dot segments
  assert_eq(
    resolve_uri_ref("http://example.com/a/b/c.json", "x/.."),
    "http://example.com/a/b/",
  )
  assert_eq(
    resolve_uri_ref("http://example.com/a.json", "x/."),
    "http://example.com/x/",
  )
  // Query-only reference
  assert_eq(
    resolve_uri_ref("http://example.com/a.json?x", "?y"),
    "http://example.com/a.json?y",
  )
  // Arbitrary scheme and tag URI
  assert_eq(
    resolve_uri_ref("tag:foo.example,2025:bar/baz", "#foo"),
    "tag:foo.example,2025:bar/baz#foo",
  )
  assert_eq(resolve_uri_ref("foo:bar/baz", "#qux"), "foo:bar/baz#qux")
}

///|
test "is_valid_anchor_name Draft 2020-12 section 8.2.2" {
  assert_eq(is_valid_anchor_name("foo"), true)
  assert_eq(is_valid_anchor_name("_foo"), true)
  assert_eq(is_valid_anchor_name("A_0.b-c"), true)
  assert_eq(is_valid_anchor_name("_"), true)
  assert_eq(is_valid_anchor_name(""), false)
  assert_eq(is_valid_anchor_name("0foo"), false)
  assert_eq(is_valid_anchor_name("-foo"), false)
  assert_eq(is_valid_anchor_name(".foo"), false)
  assert_eq(is_valid_anchor_name("foo/bar"), false)
  assert_eq(is_valid_anchor_name("foo#bar"), false)
  assert_eq(is_valid_anchor_name("foo bar"), false)
}

///|
test "percent_decode_utf8 decodes ASCII, multibyte UTF-8, and emoji" {
  assert_eq(percent_decode_utf8("plain"), Ok("plain"))
  assert_eq(percent_decode_utf8("foo%22bar"), Ok("foo\"bar"))
  assert_eq(percent_decode_utf8("percent%25field"), Ok("percent%field"))
  assert_eq(percent_decode_utf8("a%20b%2fc"), Ok("a b/c"))
  // 2-byte UTF-8: U+00E9 'é' = C3 A9
  assert_eq(percent_decode_utf8("caf%C3%A9"), Ok("café"))
  // 3-byte UTF-8: '中文' = E4 B8 AD E6 96 87
  assert_eq(percent_decode_utf8("%E4%B8%AD%E6%96%87"), Ok("中文"))
  // 4-byte non-BMP UTF-8: U+1F600 '😀' = F0 9F 98 80
  assert_eq(percent_decode_utf8("hi-%F0%9F%98%80!"), Ok("hi-😀!"))
  // Mixed raw Unicode + percent escapes
  assert_eq(percent_decode_utf8("中%20😀%21"), Ok("中 😀!"))
  // Invalid sequences rejected
  assert_eq(percent_decode_utf8("%") is Err(_), true)
  assert_eq(percent_decode_utf8("%2") is Err(_), true)
  assert_eq(percent_decode_utf8("%ZZ") is Err(_), true)
  assert_eq(percent_decode_utf8("%C3") is Err(_), true)
  // Overlong UTF-8 for '/'
  assert_eq(percent_decode_utf8("%C0%AF") is Err(_), true)
  // UTF-16 surrogate U+D800
  assert_eq(percent_decode_utf8("%ED%A0%80") is Err(_), true)
  // Above U+10FFFF
  assert_eq(percent_decode_utf8("%F4%90%80%80") is Err(_), true)
}

///|
test "json_pointer_unescape respects ~1 before ~0 order" {
  assert_eq(json_pointer_unescape("a~1b"), "a/b")
  assert_eq(json_pointer_unescape("m~0n"), "m~n")
  // Critical RFC 6901 ordering: ~01 -> ~1 (NOT /)
  assert_eq(json_pointer_unescape("~01"), "~1")
  assert_eq(json_pointer_unescape("~10"), "/0")
  assert_eq(json_pointer_unescape("~0~1"), "~/")
  assert_eq(json_pointer_unescape("~~1"), "~/")
}

///|
test "resolve_rfc6901_pointer and resolve_uri_fragment_pointer RFC 6901" {
  let doc = parse_test_json(
    (
      #|{
      #|  "foo": ["bar", "baz"],
      #|  "": 0,
      #|  "a/b": 1,
      #|  "c%d": 2,
      #|  "e^f": 3,
      #|  "g|h": 4,
      #|  "i\\j": 5,
      #|  "k\"l": 6,
      #|  " ": 7,
      #|  "m~n": 8,
      #|  "~1": 9,
      #|  "😀": 10,
      #|  "$defs": {
      #|    "": {
      #|      "$defs": {
      #|        "": { "type": "number" }
      #|      }
      #|    }
      #|  }
      #|}
    ),
  )

  assert_eq(resolve_rfc6901_pointer(doc, ""), Some(doc))
  assert_eq(resolve_rfc6901_pointer(doc, "/foo/0"), Some(Json::string("bar")))
  assert_eq(resolve_rfc6901_pointer(doc, "/foo/1"), Some(Json::string("baz")))
  assert_eq(resolve_rfc6901_pointer(doc, "/foo/01"), None)
  assert_eq(resolve_rfc6901_pointer(doc, "/foo/-"), None)
  assert_eq(resolve_rfc6901_pointer(doc, "/foo/2"), None)
  assert_eq(resolve_rfc6901_pointer(doc, "/"), Some(Json::number(0.0)))
  assert_eq(resolve_rfc6901_pointer(doc, "/a~1b"), Some(Json::number(1.0)))
  assert_eq(resolve_rfc6901_pointer(doc, "/c%d"), Some(Json::number(2.0)))
  assert_eq(resolve_rfc6901_pointer(doc, "/k\"l"), Some(Json::number(6.0)))
  assert_eq(resolve_rfc6901_pointer(doc, "/ "), Some(Json::number(7.0)))
  assert_eq(resolve_rfc6901_pointer(doc, "/m~0n"), Some(Json::number(8.0)))
  assert_eq(resolve_rfc6901_pointer(doc, "/~01"), Some(Json::number(9.0)))
  // Invalid pointers
  assert_eq(resolve_rfc6901_pointer(doc, "foo"), None)
  assert_eq(resolve_rfc6901_pointer(doc, "/bad~2escape"), None)
  // Empty segments inside path: "/$defs//$defs/"
  assert_eq(resolve_rfc6901_pointer(doc, "/$defs//$defs/") is Some(_), true)

  // URI fragment pointer representation (percent-decoded BEFORE pointer traversal)
  assert_eq(resolve_uri_fragment_pointer(doc, ""), Some(doc))
  assert_eq(
    resolve_uri_fragment_pointer(doc, "/c%25d"),
    Some(Json::number(2.0)),
  )
  assert_eq(
    resolve_uri_fragment_pointer(doc, "/k%22l"),
    Some(Json::number(6.0)),
  )
  assert_eq(resolve_uri_fragment_pointer(doc, "/%20"), Some(Json::number(7.0)))
  assert_eq(
    resolve_uri_fragment_pointer(doc, "/%F0%9F%98%80"),
    Some(Json::number(10.0)),
  )
  assert_eq(resolve_uri_fragment_pointer(doc, "not-a-pointer"), None)
}

///|
test "SchemaRegistry indexes nested $id boundaries and nearest-parent resolution" {
  let root = parse_test_json(
    (
      #|{
      #|  "$id": "http://example.com/a.json",
      #|  "$defs": {
      #|    "x": {
      #|      "$id": "http://example.com/b/c.json",
      #|      "not": {
      #|        "$defs": {
      #|          "y": {
      #|            "$id": "d.json",
      #|            "type": "number"
      #|          }
      #|        }
      #|      }
      #|    }
      #|  }
      #|}
    ),
  )
  let reg = SchemaRegistry::new(root, Map([])).unwrap()
  assert_eq(reg.root_uri, "http://example.com/a.json")
  assert_eq(reg.lookup_resource("http://example.com/b/c.json") is Some(_), true)
  assert_eq(reg.lookup_resource("http://example.com/b/d.json") is Some(_), true)

  // Resolving via JSON Pointer across an embedded `$id` switches active resource
  match reg.resolve_ref("http://example.com/a.json", "#/$defs/x/not/$defs/y") {
    Some((res, target, rel_ptr, is_dyn)) => {
      assert_eq(res.canonical_uri, "http://example.com/b/d.json")
      assert_eq(rel_ptr, "")
      assert_eq(is_dyn, false)
      assert_eq(
        resolve_rfc6901_pointer(target, "/type"),
        Some(Json::string("number")),
      )
    }
    None => abort("expected pointer across nested $id to resolve")
  }
}

///|
test "SchemaRegistry distinguishes $anchor and $dynamicAnchor across scopes" {
  let root = parse_test_json(
    (
      #|{
      #|  "$id": "http://localhost:1234/foobar",
      #|  "$defs": {
      #|    "A": {
      #|      "$id": "child1",
      #|      "allOf": [
      #|        {
      #|          "$id": "child2",
      #|          "$anchor": "my_anchor",
      #|          "type": "number"
      #|        },
      #|        {
      #|          "$anchor": "my_anchor",
      #|          "type": "string"
      #|        },
      #|        {
      #|          "$anchor": "items",
      #|          "$dynamicAnchor": "dyn_items",
      #|          "type": "boolean"
      #|        }
      #|      ]
      #|    }
      #|  }
      #|}
    ),
  )
  let reg = SchemaRegistry::new(root, Map([])).unwrap()

  // child1#my_anchor resolves to allOf/1 (type: string), NOT child2 (type: number)
  match reg.resolve_ref("http://localhost:1234/foobar", "child1#my_anchor") {
    Some((res, target, ptr, is_dyn)) => {
      assert_eq(res.canonical_uri, "http://localhost:1234/child1")
      assert_eq(ptr, "/allOf/1")
      assert_eq(is_dyn, false)
      assert_eq(
        resolve_rfc6901_pointer(target, "/type"),
        Some(Json::string("string")),
      )
    }
    None => abort("expected child1#my_anchor to resolve")
  }

  // child2#my_anchor resolves to child2 root (type: number)
  match reg.resolve_ref("http://localhost:1234/foobar", "child2#my_anchor") {
    Some((res, target, ptr, is_dyn)) => {
      assert_eq(res.canonical_uri, "http://localhost:1234/child2")
      assert_eq(ptr, "")
      assert_eq(is_dyn, false)
      assert_eq(
        resolve_rfc6901_pointer(target, "/type"),
        Some(Json::string("number")),
      )
    }
    None => abort("expected child2#my_anchor to resolve")
  }

  // Mixed $anchor: "items" + $dynamicAnchor: "dyn_items"
  match reg.resolve_ref("http://localhost:1234/child1", "#items") {
    Some((_, _, ptr, is_dyn)) => {
      assert_eq(ptr, "/allOf/2")
      assert_eq(is_dyn, false)
    }
    None => abort("expected #items to resolve as static anchor")
  }
  match reg.resolve_ref("http://localhost:1234/child1", "#dyn_items") {
    Some((_, _, ptr, is_dyn)) => {
      assert_eq(ptr, "/allOf/2")
      assert_eq(is_dyn, true)
    }
    None => abort("expected #dyn_items to resolve as dynamic anchor")
  }
}

///|
test "SchemaRegistry ignores $id and $anchor inside const, enum, and unknown keywords" {
  let root = parse_test_json(
    (
      #|{
      #|  "$defs": {
      #|    "id_in_enum": {
      #|      "enum": [
      #|        {
      #|          "$id": "https://localhost:1234/my_id.json",
      #|          "$anchor": "my_anchor",
      #|          "type": "null"
      #|        }
      #|      ]
      #|    },
      #|    "real_id": {
      #|      "$id": "https://localhost:1234/my_id.json",
      #|      "type": "string"
      #|    },
      #|    "real_anchor": {
      #|      "$anchor": "my_anchor",
      #|      "type": "integer"
      #|    },
      #|    "id_in_const": {
      #|      "const": {
      #|        "$id": "https://localhost:1234/my_id.json",
      #|        "$anchor": "my_anchor",
      #|        "type": "boolean"
      #|      }
      #|    },
      #|    "id_in_unknown": {
      #|      "not": {
      #|        "unknown_container": {
      #|          "foo": {
      #|            "$id": "https://localhost:1234/my_id.json",
      #|            "type": "array"
      #|          }
      #|        }
      #|      }
      #|    }
      #|  },
      #|  "examples": [{ "type": "string" }],
      #|  "unknown-keyword": { "type": "integer" }
      #|}
    ),
  )
  let reg = SchemaRegistry::new(root, Map([])).unwrap()

  // Real $id won; enum/const/unknown fakes were ignored
  match reg.resolve_ref("", "https://localhost:1234/my_id.json") {
    Some((_, target, _, _)) =>
      assert_eq(
        resolve_rfc6901_pointer(target, "/type"),
        Some(Json::string("string")),
      )
    None => abort("expected real $id to resolve")
  }

  // Real $anchor won; enum/const fakes were ignored
  match reg.resolve_ref("", "#my_anchor") {
    Some((_, target, _, _)) =>
      assert_eq(
        resolve_rfc6901_pointer(target, "/type"),
        Some(Json::string("integer")),
      )
    None => abort("expected real $anchor to resolve")
  }

  // JSON Pointer still resolves into arbitrary keywords and examples
  match reg.resolve_ref("", "#/unknown-keyword") {
    Some((_, target, _, _)) =>
      assert_eq(
        resolve_rfc6901_pointer(target, "/type"),
        Some(Json::string("integer")),
      )
    None => abort("expected pointer to #/unknown-keyword to resolve")
  }
  match reg.resolve_ref("", "#/examples/0") {
    Some((_, target, _, _)) =>
      assert_eq(
        resolve_rfc6901_pointer(target, "/type"),
        Some(Json::string("string")),
      )
    None => abort("expected pointer to #/examples/0 to resolve")
  }
}

///|
test "SchemaRegistry remote schema with different $id registers both URIs" {
  let remotes : Map[String, Json] = Map([])
  remotes["http://localhost:1234/urn-ref-string.json"] = parse_test_json(
    (
      #|{
      #|  "$id": "urn:uuid:feebdaed-ffff-0000-2020-1200deadbeef",
      #|  "$defs": {
      #|    "bar": { "type": "string" }
      #|  },
      #|  "$ref": "#/$defs/bar"
      #|}
    ),
  )
  let reg = SchemaRegistry::new(parse_test_json("{}"), remotes).unwrap()

  // Looking up via HTTP retrieval URI yields resource whose canonical_uri is the URN
  match reg.resolve_ref("", "http://localhost:1234/urn-ref-string.json") {
    Some((res, _, _, _)) => {
      assert_eq(
        res.canonical_uri,
        "urn:uuid:feebdaed-ffff-0000-2020-1200deadbeef",
      )
      // Following internal `#/$defs/bar` from canonical URN resolves cleanly
      match reg.resolve_ref(res.canonical_uri, "#/$defs/bar") {
        Some((_, target, ptr, _)) => {
          assert_eq(ptr, "/$defs/bar")
          assert_eq(
            resolve_rfc6901_pointer(target, "/type"),
            Some(Json::string("string")),
          )
        }
        None => abort("expected internal URN pointer ref to resolve")
      }
    }
    None => abort("expected retrieval URI to resolve")
  }
}

///|
test "builtin Draft 2020-12 metaschemas are pre-loaded and resolvable offline" {
  let metas = builtin_draft2020_12_metaschemas()
  assert_eq(metas.length(), 9)

  let reg = SchemaRegistry::new(parse_test_json("true"), Map([])).unwrap()
  let expected_uris : Array[String] = [
    "https://json-schema.org/draft/2020-12/schema", "https://json-schema.org/draft/2020-12/meta/core",
    "https://json-schema.org/draft/2020-12/meta/applicator", "https://json-schema.org/draft/2020-12/meta/unevaluated",
    "https://json-schema.org/draft/2020-12/meta/validation", "https://json-schema.org/draft/2020-12/meta/meta-data",
    "https://json-schema.org/draft/2020-12/meta/format-annotation", "https://json-schema.org/draft/2020-12/meta/format-assertion",
    "https://json-schema.org/draft/2020-12/meta/content",
  ]
  for uri in expected_uris {
    match reg.lookup_resource(uri) {
      Some(res) => {
        assert_eq(res.canonical_uri, uri)
        assert_eq(res.dynamic_anchors.contains("meta"), true)
      }
      None => abort("missing builtin metaschema: \{uri}")
    }
  }

  // Relative $ref resolution from root metaschema to vocab metaschema $defs
  match
    reg.resolve_ref(
      "https://json-schema.org/draft/2020-12/schema", "meta/core#/$defs/anchorString",
    ) {
    Some((res, target, ptr, is_dyn)) => {
      assert_eq(
        res.canonical_uri,
        "https://json-schema.org/draft/2020-12/meta/core",
      )
      assert_eq(ptr, "/$defs/anchorString")
      assert_eq(is_dyn, false)
      assert_eq(
        resolve_rfc6901_pointer(target, "/type"),
        Some(Json::string("string")),
      )
    }
    None => abort("expected meta/core#/$defs/anchorString to resolve offline")
  }

  // Dynamic anchor #meta on meta/applicator
  match
    reg.resolve_ref(
      "https://json-schema.org/draft/2020-12/meta/applicator", "#meta",
    ) {
    Some((res, _, ptr, is_dyn)) => {
      assert_eq(
        res.canonical_uri,
        "https://json-schema.org/draft/2020-12/meta/applicator",
      )
      assert_eq(ptr, "")
      assert_eq(is_dyn, true)
    }
    None => abort("expected #meta dynamicAnchor on meta/applicator")
  }
}

///|
/// Test-only helper delegating to budgeted `json_deep_equal_budgeted`.
fn json_deep_equal(a : Json, b : Json) -> Bool {
  let steps : Ref[Int32] = { val: 0, }
  match json_deep_equal_budgeted(a, b, steps, 10_000_000) {
    Ok(eq) => eq
    Err(_) => false
  }
}

///|
test "whitebox R23-P2-02 & P2-03: dangling 65537-slash $ref allocates 0 trie nodes & shape traversal charges every trie allocation" {
  let slashes = StringBuilder()
  slashes.write_string("{\"type\":\"string\",\"$defs\":{\"foo\":{\"$ref\":\"#")
  for _i = 0; _i < 65537; _i = _i + 1 {
    slashes.write_char('/')
  }
  slashes.write_string("\"}}}")
  let doc = parse_json_exact(slashes.to_string()).unwrap()
  let root_trie = ShapePtrTrie::new()
  let trie_nodes : Ref[Int32] = { val: 1, }
  let work : Array[(Json, ShapePtrTrie, Bool)] = []
  let foo_obj = match resolve_rfc6901_pointer(doc, "/$defs/foo") {
    Some(Object(m)) => m
    _ => abort("expected /$defs/foo object")
  }
  assert_true(
    enqueue_internal_ref_target_trie(doc, foo_obj, root_trie, work, trie_nodes),
  )
  assert_eq(trie_nodes.val, 1)
  assert_eq(work.length(), 0)

  // Shape pass budgets descendant trie allocations (3,334 entries × 3 nodes = 10,002 > 10,000)
  let defs = StringBuilder()
  defs.write_string(
    "{\"$ref\":\"#/default\",\"default\":{\"type\":\"string\",\"$defs\":{",
  )
  for i = 0; i < 3334; i = i + 1 {
    if i > 0 {
      defs.write_char(',')
    }
    defs.write_string(
      "\"d" + i.to_string() + "\":{\"properties\":{},\"$defs\":{}}",
    )
  }
  defs.write_string("}}}")
  let bomb = parse_json_exact(defs.to_string()).unwrap()
  let steps : Ref[Int32] = { val: 0, }
  let shape_trie = ShapePtrTrie::new()
  assert_true(
    validate_schema_node_shape(bomb, bomb, 0, steps, shape_trie, None)
    is Err(UnsupportedSchema(_)),
  )
  assert_true(steps.val <= max_schema_compile_steps + 1)
}
