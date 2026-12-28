// Copyright 2026 eprogressing
//
// Original MoonBit URI, JSON Pointer, and schema registry code in this file is
// licensed under the Apache License, Version 2.0 (see LICENSE and NOTICE).
//
// Third-party attribution:
// The nine official JSON Schema Draft 2020-12 standard meta-schema documents
// embedded in `builtin_draft2020_12_metaschemas()` originate from
// `json-schema-org/json-schema-spec` (https://github.com/json-schema-org/json-schema-spec)
// and are redistributed under the BSD-3-Clause license (elected from the
// upstream BSD-3-Clause / AFL-3.0 dual license):
//   Copyright (c) 2022 JSON Schema Specification Authors
// Implementation-specific single-vocabulary policy for referencing an individual
// vocabulary meta-schema URI directly as `$schema` is kept separate from the
// upstream JSON documents in `builtin_single_vocab_schema_flags` /
// `builtin_single_vocab_config`.
// See `licenses/LICENSE-json-schema-spec-BSD3.txt` and `THIRD_PARTY_LICENSES.md`.

///|
/// RFC 3986 URI reference resolution, RFC 6901 JSON Pointer traversal, UTF-8
/// percent-decoding, embedded Draft 2020-12 standard metaschemas, and the
/// `$id` / `$anchor` / `$dynamicAnchor` schema resource registry.

///|
/// Convert a MoonBit UTF-16 `String` into an array of Unicode scalar values.
fn uri_str_to_chars(s : String) -> Array[Char] {
  let out : Array[Char] = []
  for c in s {
    out.push(c)
  }
  out
}

///|
/// Build a `String` from a half-open slice `[start, end)` of `Array[Char]`.
fn uri_chars_slice(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
/// Check whether `chars` starting at `offset` matches ASCII string `prefix`.
fn uri_chars_starts_with(
  chars : Array[Char],
  offset : Int32,
  prefix : String,
) -> Bool {
  let p = uri_str_to_chars(prefix)
  if offset + p.length() > chars.length() {
    return false
  }
  for i = 0; i < p.length(); i = i + 1 {
    if chars[offset + i] != p[i] {
      return false
    }
  }
  true
}

///|
/// Check whether `chars[offset..]` equals ASCII string `target`.
fn uri_chars_equals_from(
  chars : Array[Char],
  offset : Int32,
  target : String,
) -> Bool {
  let t = uri_str_to_chars(target)
  if chars.length() - offset != t.length() {
    return false
  }
  for i = 0; i < t.length(); i = i + 1 {
    if chars[offset + i] != t[i] {
      return false
    }
  }
  true
}

///|
/// Check whether `c` is an ASCII letter `[A-Za-z]`.
fn uri_is_ascii_alpha(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

///|
/// Check whether `c` is an ASCII digit `[0-9]`.
fn uri_is_ascii_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
/// Check whether `c` is allowed after the first character of an RFC 3986 scheme.
fn uri_is_scheme_cont(c : Char) -> Bool {
  uri_is_ascii_alpha(c) ||
  uri_is_ascii_digit(c) ||
  c == '+' ||
  c == '-' ||
  c == '.'
}

///|
/// Split a URI or URI-reference on its first `#` character.
///
/// Returns `(uri, None)` when no `#` is present, or `(before, Some(after))`
/// when `#` appears.
fn split_uri_fragment(uri : String) -> (String, String?) {
  let chars = uri_str_to_chars(uri)
  let n = chars.length()
  for i = 0; i < n; i = i + 1 {
    if chars[i] == '#' {
      return (
        uri_chars_slice(chars, 0, i),
        Some(uri_chars_slice(chars, i + 1, n)),
      )
    }
  }
  (uri, None)
}

///|
/// Strip a trailing empty fragment (`#`) from `uri`, leaving non-empty
/// fragments intact.
fn strip_empty_fragment(uri : String) -> String {
  match split_uri_fragment(uri) {
    (before, Some("")) => before
    _ => uri
  }
}

///|
/// Decomposed RFC 3986 URI components.
priv struct UriParts {
  scheme : String?
  authority : String?
  path : String
  query : String?
  fragment : String?
}

///|
/// Parse a URI or URI-reference into RFC 3986 components.
fn parse_uri_parts(uri : String) -> UriParts {
  let (no_frag, fragment) = split_uri_fragment(uri)
  let chars = uri_str_to_chars(no_frag)
  let n = chars.length()

  // Extract query (from first '?').
  let mut q_pos = -1
  for i = 0; i < n; i = i + 1 {
    if chars[i] == '?' {
      q_pos = i
      break
    }
  }
  let (query, end_before_q) = if q_pos >= 0 {
    (Some(uri_chars_slice(chars, q_pos + 1, n)), q_pos)
  } else {
    (None, n)
  }

  // Extract scheme: ALPHA *( ALPHA / DIGIT / "+" / "-" / "." ) ":"
  let mut scheme : String? = None
  let mut pos = 0
  if end_before_q > 0 && uri_is_ascii_alpha(chars[0]) {
    let mut i = 1
    while i < end_before_q && uri_is_scheme_cont(chars[i]) {
      i += 1
    }
    if i < end_before_q && chars[i] == ':' {
      scheme = Some(uri_chars_slice(chars, 0, i))
      pos = i + 1
    }
  }

  // Extract authority ("//" followed by chars up to next '/' or end).
  let mut authority : String? = None
  if pos + 1 < end_before_q && chars[pos] == '/' && chars[pos + 1] == '/' {
    pos += 2
    let auth_start = pos
    while pos < end_before_q && chars[pos] != '/' {
      pos += 1
    }
    authority = Some(uri_chars_slice(chars, auth_start, pos))
  }

  let path = uri_chars_slice(chars, pos, end_before_q)
  { scheme, authority, path, query, fragment, }
}

///|
/// Recompose RFC 3986 components into a URI string (RFC 3986 §5.3).
fn recompose_uri_parts(parts : UriParts) -> String {
  let buf = StringBuilder()
  match parts.scheme {
    Some(s) => {
      buf.write_string(s)
      buf.write_char(':')
    }
    None => ()
  }
  match parts.authority {
    Some(a) => {
      buf.write_string("//")
      buf.write_string(a)
    }
    None => ()
  }
  buf.write_string(parts.path)
  match parts.query {
    Some(q) => {
      buf.write_char('?')
      buf.write_string(q)
    }
    None => ()
  }
  match parts.fragment {
    Some(f) => {
      buf.write_char('#')
      buf.write_string(f)
    }
    None => ()
  }
  buf.to_string()
}

///|
/// Merge a relative-path reference with a base path (RFC 3986 §5.2.3).
fn merge_uri_paths(base : UriParts, ref_path : String) -> String {
  if base.authority is Some(_) && base.path.length() == 0 {
    "/\{ref_path}"
  } else {
    let base_chars = uri_str_to_chars(base.path)
    let mut last_slash = -1
    for i = 0; i < base_chars.length(); i = i + 1 {
      if base_chars[i] == '/' {
        last_slash = i
      }
    }
    if last_slash >= 0 {
      uri_chars_slice(base_chars, 0, last_slash + 1) + ref_path
    } else {
      ref_path
    }
  }
}

///|
/// Remove `.` and `..` path segments according to RFC 3986 §5.2.4.
fn remove_dot_segments(path : String) -> String {
  let chars = uri_str_to_chars(path)
  let n = chars.length()
  let mut pos = 0
  let out : Array[String] = []

  // Helper state: when rule B/C replaces a prefix with "/", we track that a
  // synthetic leading '/' precedes `chars[pos..]`.
  let mut pending_slash = false

  while pending_slash || pos < n {
    // Materialize current view only as needed by checking pending_slash + chars[pos..].
    if !pending_slash {
      // Rule A: "../" or "./"
      if uri_chars_starts_with(chars, pos, "../") {
        pos += 3
        continue
      }
      if uri_chars_starts_with(chars, pos, "./") {
        pos += 2
        continue
      }
      // Rule B: "/./" or "/."
      if uri_chars_starts_with(chars, pos, "/./") {
        pos += 3
        pending_slash = true
        continue
      }
      if uri_chars_equals_from(chars, pos, "/.") {
        pos = n
        pending_slash = true
        continue
      }
      // Rule C: "/../" or "/.."
      if uri_chars_starts_with(chars, pos, "/../") {
        pos += 4
        pending_slash = true
        let _ = out.pop()
        continue
      }
      if uri_chars_equals_from(chars, pos, "/..") {
        pos = n
        pending_slash = true
        let _ = out.pop()
        continue
      }
      // Rule D: "." or ".."
      if uri_chars_equals_from(chars, pos, ".") ||
        uri_chars_equals_from(chars, pos, "..") {
        pos = n
        continue
      }
      // Rule E: move first path segment (including optional leading '/') to out.
      let seg_start = pos
      if chars[pos] == '/' {
        pos += 1
      }
      while pos < n && chars[pos] != '/' {
        pos += 1
      }
      out.push(uri_chars_slice(chars, seg_start, pos))
    } else {
      // Current buffer logically starts with '/' followed by chars[pos..].
      // Rule B: "/./" -> chars[pos..] starts with "./"; "/." -> chars[pos..] == "."
      if uri_chars_starts_with(chars, pos, "./") {
        pos += 2
        // pending_slash remains true
        continue
      }
      if uri_chars_equals_from(chars, pos, ".") {
        pos = n
        // pending_slash remains true
        continue
      }
      // Rule C: "/../" -> chars[pos..] starts with "../"; "/.." -> chars[pos..] == ".."
      if uri_chars_starts_with(chars, pos, "../") {
        pos += 3
        // pending_slash remains true
        let _ = out.pop()
        continue
      }
      if uri_chars_equals_from(chars, pos, "..") {
        pos = n
        // pending_slash remains true
        let _ = out.pop()
        continue
      }
      // Rule E: consume the leading '/' and everything up to the next '/' or end.
      pending_slash = false
      let seg_start = pos
      while pos < n && chars[pos] != '/' {
        pos += 1
      }
      out.push("/" + uri_chars_slice(chars, seg_start, pos))
    }
  }

  let buf = StringBuilder()
  for seg in out {
    buf.write_string(seg)
  }
  buf.to_string()
}

///|
/// Resolve a URI reference `ref_str` against a `base` URI according to RFC 3986 §5.2.
///
/// Handles absolute URIs, network-path references (`//...`), root-relative
/// paths (`/...`), relative paths with `.` / `..` dot-segment removal,
/// query-only references, fragment-only references, and opaque/URN bases
/// (e.g. `urn:uuid:...`).
fn resolve_uri_ref(base : String, ref_str : String) -> String {
  let b = parse_uri_parts(base)
  let r = parse_uri_parts(ref_str)

  let t_scheme : String? = match r.scheme {
    Some(_) => r.scheme
    None => b.scheme
  }

  let (t_authority, t_path, t_query) = match r.scheme {
    Some(_) => (r.authority, remove_dot_segments(r.path), r.query)
    None =>
      match r.authority {
        Some(_) => (r.authority, remove_dot_segments(r.path), r.query)
        None =>
          if r.path.length() == 0 {
            let q = match r.query {
              Some(_) => r.query
              None => b.query
            }
            (b.authority, b.path, q)
          } else {
            let r_chars = uri_str_to_chars(r.path)
            let p = if r_chars[0] == '/' {
              remove_dot_segments(r.path)
            } else {
              remove_dot_segments(merge_uri_paths(b, r.path))
            }
            (b.authority, p, r.query)
          }
      }
  }

  recompose_uri_parts({
    scheme: t_scheme,
    authority: t_authority,
    path: t_path,
    query: t_query,
    fragment: r.fragment,
  })
}

///|
/// Validate a JSON Schema Draft 2020-12 `$anchor` / `$dynamicAnchor` name.
///
/// Per Draft 2020-12 §8.2.2, valid anchor names match `^[A-Za-z_][A-Za-z0-9._-]*$`.
fn is_valid_anchor_name(s : String) -> Bool {
  let chars = uri_str_to_chars(s)
  let n = chars.length()
  if n == 0 {
    return false
  }
  let c0 = chars[0]
  if !(uri_is_ascii_alpha(c0) || c0 == '_') {
    return false
  }
  for i = 1; i < n; i = i + 1 {
    let c = chars[i]
    let ok = uri_is_ascii_alpha(c) ||
      uri_is_ascii_digit(c) ||
      c == '.' ||
      c == '_' ||
      c == '-'
    if !ok {
      return false
    }
  }
  true
}

///|
/// Convert an ASCII hex digit to `0..15`, or `-1` if invalid.
fn hex_nibble(c : Char) -> Int32 {
  if c >= '0' && c <= '9' {
    c.to_int() - '0'.to_int()
  } else if c >= 'a' && c <= 'f' {
    c.to_int() - 'a'.to_int() + 10
  } else if c >= 'A' && c <= 'F' {
    c.to_int() - 'A'.to_int() + 10
  } else {
    -1
  }
}

///|
/// Strictly decode a UTF-8 byte array (RFC 3629) into `buf`.
fn decode_utf8_bytes_into(
  bytes : Array[Int32],
  buf : StringBuilder,
) -> Result[Unit, String] {
  let n = bytes.length()
  let mut i = 0
  while i < n {
    let b0 = bytes[i]
    if b0 < 0x80 {
      buf.write_char(b0.unsafe_to_char())
      i += 1
    } else if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 1 >= n {
        return Err("truncated 2-byte UTF-8 sequence")
      }
      let b1 = bytes[i + 1]
      if (b1 & 0xC0) != 0x80 {
        return Err("invalid UTF-8 continuation byte")
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      i += 2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      if i + 2 >= n {
        return Err("truncated 3-byte UTF-8 sequence")
      }
      let b1 = bytes[i + 1]
      let b2 = bytes[i + 2]
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        return Err("invalid UTF-8 continuation byte")
      }
      if (b0 == 0xE0 && b1 < 0xA0) || (b0 == 0xED && b1 >= 0xA0) {
        return Err("overlong or surrogate 3-byte UTF-8 sequence")
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      i += 3
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      if i + 3 >= n {
        return Err("truncated 4-byte UTF-8 sequence")
      }
      let b1 = bytes[i + 1]
      let b2 = bytes[i + 2]
      let b3 = bytes[i + 3]
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        return Err("invalid UTF-8 continuation byte")
      }
      if (b0 == 0xF0 && b1 < 0x90) || (b0 == 0xF4 && b1 >= 0x90) {
        return Err("overlong or out-of-range 4-byte UTF-8 sequence")
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      i += 4
    } else {
      return Err("invalid UTF-8 leading byte")
    }
  }
  Ok(())
}

///|
/// Percent-decode `%XX` hex escapes in `s` as UTF-8 into a Unicode `String`.
///
/// Properly decodes 1-, 2-, 3-, and 4-byte UTF-8 sequences (including non-BMP
/// scalar values such as emoji) and rejects incomplete escapes, invalid hex
/// digits, overlong UTF-8 encodings, and surrogates.
fn percent_decode_utf8(s : String) -> Result[String, String] {
  let chars = uri_str_to_chars(s)
  let n = chars.length()
  let buf = StringBuilder()
  let pending : Array[Int32] = []
  let mut i = 0
  while i < n {
    if chars[i] == '%' {
      if i + 2 >= n {
        return Err("incomplete percent-encoding sequence")
      }
      let hi = hex_nibble(chars[i + 1])
      let lo = hex_nibble(chars[i + 2])
      if hi < 0 || lo < 0 {
        return Err("invalid hex digit in percent-encoding sequence")
      }
      pending.push((hi << 4) | lo)
      i += 3
    } else {
      if pending.length() > 0 {
        match decode_utf8_bytes_into(pending, buf) {
          Ok(_) => pending.clear()
          Err(e) => return Err(e)
        }
      }
      buf.write_char(chars[i])
      i += 1
    }
  }
  if pending.length() > 0 {
    match decode_utf8_bytes_into(pending, buf) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(buf.to_string())
}

///|
/// Unescape a single RFC 6901 JSON Pointer reference token.
///
/// Replaces `~1` with `/` before `~0` with `~` (so `~01` becomes `~1`, not `/`).
fn json_pointer_unescape(seg : String) -> String {
  let chars = uri_str_to_chars(seg)
  let n = chars.length()
  let buf = StringBuilder()
  let mut i = 0
  while i < n {
    if chars[i] == '~' && i + 1 < n {
      let next = chars[i + 1]
      if next == '1' {
        buf.write_char('/')
        i += 2
        continue
      } else if next == '0' {
        buf.write_char('~')
        i += 2
        continue
      }
    }
    buf.write_char(chars[i])
    i += 1
  }
  buf.to_string()
}

///|
/// Escape a raw object key or index into an RFC 6901 JSON Pointer token.
fn json_pointer_escape(seg : String) -> String {
  let buf = StringBuilder()
  for c in seg {
    if c == '~' {
      buf.write_string("~0")
    } else if c == '/' {
      buf.write_string("~1")
    } else {
      buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// Append an escaped token segment to an RFC 6901 JSON Pointer path.
fn append_pointer_segment(ptr : String, raw_seg : String) -> String {
  ptr + "/" + json_pointer_escape(raw_seg)
}

///|
/// Check whether an RFC 6901 reference token contains only valid `~0`/`~1` escapes.
fn has_valid_pointer_escapes(seg : String) -> Bool {
  let chars = uri_str_to_chars(seg)
  let n = chars.length()
  let mut i = 0
  while i < n {
    if chars[i] == '~' {
      if i + 1 >= n {
        return false
      }
      let next = chars[i + 1]
      if next != '0' && next != '1' {
        return false
      }
      i += 2
    } else {
      i += 1
    }
  }
  true
}

///|
/// Parse an RFC 6901 array index (`"0"` or `[1-9][0-9]*`) bounded by `limit`.
fn parse_json_pointer_index(seg : String, limit : Int32) -> Int32? {
  let chars = uri_str_to_chars(seg)
  let n = chars.length()
  if n == 0 {
    return None
  }
  if n == 1 {
    let c = chars[0]
    if uri_is_ascii_digit(c) {
      let idx = c.to_int() - '0'.to_int()
      return if idx < limit { Some(idx) } else { None }
    }
    return None
  }
  // Multi-digit index cannot have a leading '0'.
  let first = chars[0]
  if first < '1' || first > '9' {
    return None
  }
  let mut idx = first.to_int() - '0'.to_int()
  for i = 1; i < n; i = i + 1 {
    let c = chars[i]
    if !uri_is_ascii_digit(c) {
      return None
    }
    if idx > limit {
      return None
    }
    idx = idx * 10 + (c.to_int() - '0'.to_int())
  }
  if idx < limit {
    Some(idx)
  } else {
    None
  }
}

///|
/// Split a non-empty RFC 6901 JSON Pointer (starting with `/`) into its raw
/// escaped reference tokens. Returns `None` if `pointer` does not start with `/`.
fn split_json_pointer_segments(pointer : String) -> Array[String]? {
  let chars = uri_str_to_chars(pointer)
  let n = chars.length()
  if n == 0 || chars[0] != '/' {
    return None
  }
  let segs : Array[String] = []
  let mut start = 1
  for i = 1; i < n; i = i + 1 {
    if chars[i] == '/' {
      segs.push(uri_chars_slice(chars, start, i))
      start = i + 1
    }
  }
  segs.push(uri_chars_slice(chars, start, n))
  Some(segs)
}

///|
/// Resolve an RFC 6901 JSON Pointer against `root`.
///
/// `""` returns `Some(root)`. Any non-empty pointer must start with `/`.
/// Object members are indexed by unescaped key; arrays are indexed by exact
/// non-negative base-10 integers without leading zeros (other than `"0"`).
fn resolve_rfc6901_pointer(root : Json, pointer : String) -> Json? {
  if pointer.length() == 0 {
    return Some(root)
  }
  let raw_segs = match split_json_pointer_segments(pointer) {
    Some(s) => s
    None => return None
  }
  let mut cur = root
  for raw in raw_segs {
    if !has_valid_pointer_escapes(raw) {
      return None
    }
    let key = json_pointer_unescape(raw)
    match cur {
      Object(map) =>
        match map.get(key) {
          Some(next) => cur = next
          None => return None
        }
      Array(arr) =>
        match parse_json_pointer_index(key, arr.length()) {
          Some(idx) => cur = arr[idx]
          None => return None
        }
      _ => return None
    }
  }
  Some(cur)
}

///|
/// Resolve a URI fragment identifier as an RFC 6901 JSON Pointer against `root`.
///
/// `""` returns `Some(root)`. Per RFC 6901 §6, the URI fragment is UTF-8
/// percent-decoded first; if the decoded fragment begins with `/`, it is
/// resolved with `resolve_rfc6901_pointer`.
fn resolve_uri_fragment_pointer(root : Json, fragment : String) -> Json? {
  if fragment.length() == 0 {
    return Some(root)
  }
  let decoded = match percent_decode_utf8(fragment) {
    Ok(s) => s
    Err(_) => return None
  }
  if !decoded.has_prefix("/") {
    return None
  }
  resolve_rfc6901_pointer(root, decoded)
}

///|
/// Immutable O(1)-extendable linked JSON Pointer path avoiding quadratic string
/// concatenation while indexing deep schema trees, with a lazily populated
/// `EmbeddedTrieNode` memo cell so inserting `K` embedded `$id`s at depth `D`
/// runs in strictly `O(D + K)` total time.
priv enum PtrNode {
  PtrRoot
  PtrSeg(PtrNode, String, Ref[EmbeddedTrieNode?])
}

///|
fn ptr_seg(parent : PtrNode, seg : String) -> PtrNode {
  PtrNode::PtrSeg(parent, seg, { val: None, })
}

///|
/// Segment-trie node for O(1)-per-hop resource-local embedded `$id` lookups
/// (eliminating eager `to_pointer_string()` materialization during indexing).
priv struct EmbeddedTrieNode {
  mut resource : SchemaResource?
  children : Map[String, EmbeddedTrieNode]
}

///|
fn EmbeddedTrieNode::new() -> EmbeddedTrieNode {
  { resource: None, children: Map([]), }
}

///|
/// Ensure the trie path for `ptr_node` exists under `root_trie` in amortized O(1)
/// per unique tree edge (stopping upward traversal at the first memoized ancestor).
fn ensure_embedded_trie_node(
  root_trie : EmbeddedTrieNode,
  ptr_node : PtrNode,
) -> EmbeddedTrieNode {
  let missing : Array[(String, Ref[EmbeddedTrieNode?])] = []
  let mut cur = ptr_node
  let mut base = root_trie
  while true {
    match cur {
      PtrRoot => break
      PtrSeg(parent, seg, cell) =>
        match cell.val {
          Some(cached) => {
            base = cached
            break
          }
          None => {
            missing.push((seg, cell))
            cur = parent
          }
        }
    }
  }
  let mut node = base
  for i = missing.length() - 1; i >= 0; i = i - 1 {
    let (seg, cell) = missing[i]
    let next = match node.children.get(seg) {
      Some(existing) => existing
      None => {
        let created = EmbeddedTrieNode::new()
        node.children[seg] = created
        created
      }
    }
    cell.val = Some(next)
    node = next
  }
  node
}

///|
/// Materialize a `PtrNode` into an RFC 6901 JSON Pointer string (only invoked
/// when an `$anchor` is actually resolved or a cacheable `enum >= 16` is indexed).
fn PtrNode::to_pointer_string(self : PtrNode) -> String {
  let segs : Array[String] = []
  let mut cur = self
  while true {
    match cur {
      PtrRoot => break
      PtrSeg(parent, seg, _) => {
        segs.push(seg)
        cur = parent
      }
    }
  }
  if segs.length() == 0 {
    return ""
  }
  let buf = StringBuilder()
  for i = segs.length() - 1; i >= 0; i = i - 1 {
    buf.write_char('/')
    buf.write_string(json_pointer_escape(segs[i]))
  }
  buf.to_string()
}

///|
/// A single JSON Schema resource identified by its canonical base URI, along
/// with its effective (declared or inherited) `$schema` dialect URI, its own
/// resource-local segment trie of embedded `$id` children, and lazy `PtrNode`
/// maps of plain-name `$anchor` and `$dynamicAnchor` subschemas.
priv struct SchemaResource {
  res_id : Int32
  canonical_uri : String
  schema : Json
  dialect_schema_uri : String?
  is_builtin : Bool
  embedded_trie : EmbeddedTrieNode
  anchors : Map[String, (Json, PtrNode)]
  dynamic_anchors : Map[String, (Json, PtrNode)]
}

///|
/// Look up a direct embedded `$id` child resource by RFC 6901 JSON Pointer
/// without allocating a normalized pointer string.
fn SchemaResource::lookup_embedded(
  self : SchemaResource,
  schema_ptr : String,
) -> SchemaResource? {
  if schema_ptr.length() == 0 {
    return self.embedded_trie.resource
  }
  let raw_segs = match split_json_pointer_segments(schema_ptr) {
    Some(s) => s
    None => return None
  }
  let mut cur = self.embedded_trie
  for raw in raw_segs {
    let key = json_pointer_unescape(raw)
    match cur.children.get(key) {
      Some(next) => cur = next
      None => return None
    }
  }
  cur.resource
}

///|
/// Registry of indexed JSON Schema resources (root schema, embedded `$id`
/// resources owned directly by their parent `SchemaResource`, caller-provided
/// remote schemas, and embedded Draft 2020-12 standard metaschemas).
priv struct SchemaRegistry {
  resources : Map[String, SchemaResource]
  collided_uris : Map[String, Bool]
  dialect_collided_uris : Map[String, Bool]
  root_uri : String
  root_res : SchemaResource
}

///|
/// Check whether an `$id` string has no non-empty fragment (Draft 2020-12 §8.2.1).
fn is_valid_id_value(id_str : String) -> Bool {
  match split_uri_fragment(id_str) {
    (_, None) | (_, Some("")) => true
    _ => false
  }
}

///|
/// Check whether `key` holds a single direct subschema in Draft 2020-12.
/// Legacy Draft-07 `additionalItems` is intentionally excluded (it is an
/// unknown annotation keyword in Draft 2020-12).
fn is_single_subschema_keyword(key : String) -> Bool {
  key == "additionalProperties" ||
  key == "items" ||
  key == "contains" ||
  key == "propertyNames" ||
  key == "not" ||
  key == "if" ||
  key == "then" ||
  key == "else" ||
  key == "unevaluatedProperties" ||
  key == "unevaluatedItems" ||
  key == "contentSchema"
}

///|
/// Check whether `key` holds an array of subschemas in Draft 2020-12.
fn is_array_subschema_keyword(key : String) -> Bool {
  key == "allOf" || key == "anyOf" || key == "oneOf" || key == "prefixItems"
}

///|
let default_draft2020_metaschema_uri : String = "https://json-schema.org/draft/2020-12/schema"

///|
/// Check whether `key` holds a string-keyed map of subschemas in Draft 2020-12.
/// Legacy Draft-07 `definitions` is excluded under custom non-default dialects
/// (Core §7.7/§8.2.4), and is recognized uniformly under the default Draft 2020-12
/// metaschema (explicit or implicit, Validation Appendix A) via
/// `is_map_subschema_keyword_for_dialect`.
fn is_map_subschema_keyword(key : String) -> Bool {
  key == "$defs" ||
  key == "properties" ||
  key == "patternProperties" ||
  key == "dependentSchemas"
}

///|
/// Return `true` iff `dialect_uri` identifies the default Draft 2020-12 metaschema
/// (including `None` for bare resources that omit `$schema`, normalizing any
/// trailing empty `#` fragment per Core §8.2.1).
fn is_default_draft2020_dialect(dialect_uri : String?) -> Bool {
  match dialect_uri {
    Some(d) => strip_empty_fragment(d) == default_draft2020_metaschema_uri
    None => true
  }
}

///|
/// Implementation-defined single-vocabulary schema-position flags `(applicator,
/// unevaluated, content)` when a schema directly references one of the eight
/// built-in Draft 2020-12 individual vocabulary meta-schemas as `$schema` (kept
/// separate from the upstream JSON documents, which carry no `$vocabulary` key).
fn builtin_single_vocab_schema_flags(uri : String) -> (Bool, Bool, Bool)? {
  match strip_empty_fragment(uri) {
    "https://json-schema.org/draft/2020-12/meta/core" =>
      Some((false, false, false))
    "https://json-schema.org/draft/2020-12/meta/applicator" =>
      Some((true, false, false))
    "https://json-schema.org/draft/2020-12/meta/unevaluated" =>
      Some((false, true, false))
    "https://json-schema.org/draft/2020-12/meta/validation" =>
      Some((false, false, false))
    "https://json-schema.org/draft/2020-12/meta/meta-data" =>
      Some((false, false, false))
    "https://json-schema.org/draft/2020-12/meta/format-annotation" =>
      Some((false, false, false))
    "https://json-schema.org/draft/2020-12/meta/format-assertion" =>
      Some((false, false, false))
    "https://json-schema.org/draft/2020-12/meta/content" =>
      Some((false, false, true))
    _ => None
  }
}

///|
/// Derive effective `(applicator, unevaluated, content)` schema-position flags
/// for a registered metaschema resource directly from `self.resources` so
/// post-initialization traversals (`traverse_pointer_with_resources`,
/// `preindex_enum_cache`) can never diverge from `resolve_dialect_vocab_uri`.
fn SchemaRegistry::lookup_vocab_flags(
  self : SchemaRegistry,
  dialect_uri : String?,
) -> (Bool, Bool, Bool) {
  let meta_uri = match dialect_uri {
    Some(s) => s
    None => return (true, true, true)
  }
  let meta_res = match self.lookup_resource(meta_uri) {
    Some(r) => r
    None => return (true, true, true)
  }
  match extract_metaschema_vocab_flags(meta_res.schema) {
    Some(flags) => flags
    None =>
      if meta_res.is_builtin {
        builtin_single_vocab_schema_flags(meta_res.canonical_uri).unwrap_or(
          (true, true, true),
        )
      } else {
        (true, true, true)
      }
  }
}

///|
/// Pre-collect embedded `$id` metaschema `$vocabulary` flags from `doc` using
/// the currently known `dialect_vocab_flags`, bounded by `budget` nodes and
/// never overwriting top-level document winners in `top_level_flag_uris`.
/// Returns `true` if any new embedded metaschema flag entry was added.
fn precollect_embedded_vocab_flags(
  doc : Json,
  initial_base : String,
  dialect_vocab_flags : Map[String, (Bool, Bool, Bool)],
  top_level_flag_uris : Map[String, Bool],
  budget : Ref[Int32],
) -> Bool {
  let base_norm = strip_empty_fragment(initial_base)
  let root_uri = match doc {
    Object(obj) =>
      match obj.get("$id") {
        Some(String(id_str)) if is_valid_id_value(id_str) =>
          strip_empty_fragment(resolve_uri_ref(base_norm, id_str))
        _ => base_norm
      }
    _ => base_norm
  }
  let root_dialect : String? = match doc {
    Object(obj) =>
      match obj.get("$schema") {
        Some(String(s)) => Some(s)
        _ => Some(default_draft2020_metaschema_uri)
      }
    _ => Some(default_draft2020_metaschema_uri)
  }
  let work : Array[(Json, String, String?, Bool)] = [
    (doc, root_uri, root_dialect, true),
  ]
  let mut added = false
  let max_precollect_nodes : Int32 = 65_536
  while work.length() > 0 && budget.val < max_precollect_nodes {
    let (node, cur_base, cur_dialect, is_root) = match work.pop() {
      Some(item) => item
      None => break
    }
    budget.val += 1
    let obj = match node {
      Object(m) => m
      _ => continue
    }
    let (active_base, active_dialect) = if !is_root {
      match obj.get("$id") {
        Some(String(id_str)) if is_valid_id_value(id_str) => {
          let new_uri = strip_empty_fragment(resolve_uri_ref(cur_base, id_str))
          let child_dialect = match obj.get("$schema") {
            Some(String(s)) => Some(s)
            _ => cur_dialect
          }
          if new_uri.length() > 0 &&
            !top_level_flag_uris.contains(new_uri) &&
            !dialect_vocab_flags.contains(new_uri) {
            match extract_metaschema_vocab_flags(node) {
              Some(flags) => {
                dialect_vocab_flags[new_uri] = flags
                added = true
              }
              None => ()
            }
          }
          (new_uri, child_dialect)
        }
        _ => (cur_base, cur_dialect)
      }
    } else {
      (cur_base, cur_dialect)
    }
    let (has_app, has_uneval, has_content) = lookup_dialect_schema_flags(
      dialect_vocab_flags, active_dialect,
    )
    obj.each(fn(k, v) {
      if is_single_subschema_keyword_for_vocab(
          k, has_app, has_uneval, has_content,
        ) {
        work.push((v, active_base, active_dialect, false))
      } else if is_array_subschema_keyword_for_vocab(k, has_app) {
        match v {
          Array(arr) =>
            for item in arr {
              work.push((item, active_base, active_dialect, false))
            }
          _ => ()
        }
      } else if is_map_subschema_keyword_for_vocab(k, active_dialect, has_app) {
        match v {
          Object(submap) =>
            submap.each(fn(_, subv) {
              work.push((subv, active_base, active_dialect, false))
            })
          _ => ()
        }
      }
    })
  }
  added
}

///|
/// Extract `(applicator, unevaluated, content)` schema-position vocabulary flags
/// from a metaschema document declaring `$vocabulary`.
fn extract_metaschema_vocab_flags(doc : Json) -> (Bool, Bool, Bool)? {
  match doc {
    Object(obj) =>
      match obj.get("$vocabulary") {
        Some(Object(vm)) =>
          Some(
            (
              vm.contains(
                "https://json-schema.org/draft/2020-12/vocab/applicator",
              ),
              vm.contains(
                "https://json-schema.org/draft/2020-12/vocab/unevaluated",
              ),
              vm.contains("https://json-schema.org/draft/2020-12/vocab/content"),
            ),
          )
        _ => None
      }
    _ => None
  }
}

///|
/// Look up `(applicator, unevaluated, content)` schema-position vocabulary flags
/// for `dialect_uri`, defaulting to `(true, true, true)` when the metaschema is
/// unknown or omits `$vocabulary` (matching `default_vocab_config`).
fn lookup_dialect_schema_flags(
  dialect_vocab_flags : Map[String, (Bool, Bool, Bool)],
  dialect_uri : String?,
) -> (Bool, Bool, Bool) {
  match dialect_uri {
    Some(d) =>
      dialect_vocab_flags
      .get(strip_empty_fragment(d))
      .unwrap_or((true, true, true))
    None => (true, true, true)
  }
}

///|
/// Vocabulary-gated single-subschema keyword check (Draft 2020-12 §§6.5, 8.1.2).
fn is_single_subschema_keyword_for_vocab(
  key : String,
  has_applicator : Bool,
  has_unevaluated : Bool,
  has_content : Bool,
) -> Bool {
  if key == "additionalProperties" ||
    key == "items" ||
    key == "contains" ||
    key == "propertyNames" ||
    key == "not" ||
    key == "if" ||
    key == "then" ||
    key == "else" {
    has_applicator
  } else if key == "unevaluatedProperties" || key == "unevaluatedItems" {
    has_unevaluated
  } else if key == "contentSchema" {
    has_content
  } else {
    false
  }
}

///|
/// Vocabulary-gated array-of-subschemas keyword check (Applicator vocabulary).
fn is_array_subschema_keyword_for_vocab(
  key : String,
  has_applicator : Bool,
) -> Bool {
  has_applicator && is_array_subschema_keyword(key)
}

///|
/// Vocabulary-gated map-of-subschemas keyword check (`$defs` is always Core;
/// `properties`/`patternProperties`/`dependentSchemas` require Applicator;
/// legacy `definitions` applies under the default Draft 2020-12 dialect).
fn is_map_subschema_keyword_for_vocab(
  key : String,
  dialect_uri : String?,
  has_applicator : Bool,
) -> Bool {
  if key == "$defs" {
    true
  } else if key == "properties" ||
    key == "patternProperties" ||
    key == "dependentSchemas" {
    has_applicator
  } else {
    key == "definitions" && is_default_draft2020_dialect(dialect_uri)
  }
}

///|
let max_registry_eq_steps : Int32 = 250_000

///|
fn record_seen_dialect(
  seen_dialects_by_uri : Map[String, String],
  dialect_collided_uris : Map[String, Bool],
  uri : String,
  dialect_uri : String?,
) -> Unit {
  match dialect_uri {
    Some(d) => {
      let d_norm = strip_empty_fragment(d)
      match seen_dialects_by_uri.get(uri) {
        None => seen_dialects_by_uri[uri] = d_norm
        Some(prev_d) =>
          if prev_d != d_norm {
            dialect_collided_uris[uri] = true
          }
      }
    }
    None => ()
  }
}

///|
/// Register a `SchemaResource` into `resources[uri]` with a concrete effective
/// dialect (`Some(dialect_uri)`), keeping resource identity and conflict tracking
/// 100% consistent across canonical URIs and retrieval-URI aliases in O(1)
/// amortized time (via `peer_res` subtree identity reuse, zero full-registry
/// scans, zero speculative rebinding, and never mutating another document's
/// embedded trie slots).
///
/// Returns `Ok((effective_resource, reused_identical, replaced_equal_existing))`.
fn register_resource_uri(
  resources : Map[String, SchemaResource],
  collided_uris : Map[String, Bool],
  dialect_collided_uris : Map[String, Bool],
  seen_dialects_by_uri : Map[String, String],
  eq_steps : Ref[Int32],
  uri : String,
  candidate : SchemaResource,
  prefer_override : Bool,
  peer_res_opt~ : SchemaResource? = None,
) -> Result[(SchemaResource, Bool, SchemaResource?), String] {
  record_seen_dialect(
    seen_dialects_by_uri,
    dialect_collided_uris,
    uri,
    candidate.dialect_schema_uri,
  )
  match resources.get(uri) {
    None => {
      resources[uri] = candidate
      Ok((candidate, false, None))
    }
    Some(existing) => {
      let schemas_equal = match peer_res_opt {
        Some(pr) if pr.res_id == existing.res_id => true
        _ =>
          match
            json_deep_equal_budgeted(
              existing.schema,
              candidate.schema,
              eq_steps,
              max_registry_eq_steps,
            ) {
            Ok(eq) => eq
            Err(_) =>
              return Err(
                "schema resource equality comparison exceeded complexity budget (\{max_registry_eq_steps})",
              )
          }
      }
      let same_base = existing.canonical_uri == candidate.canonical_uri
      if !schemas_equal || !same_base {
        collided_uris[uri] = true
        if prefer_override {
          resources[uri] = candidate
          Ok((candidate, false, None))
        } else {
          Ok((existing, false, None))
        }
      } else {
        match (existing.dialect_schema_uri, candidate.dialect_schema_uri) {
          (Some(d1), Some(d2)) =>
            if strip_empty_fragment(d1) != strip_empty_fragment(d2) {
              collided_uris[uri] = true
              dialect_collided_uris[uri] = true
              if prefer_override {
                resources[uri] = candidate
                Ok((candidate, false, Some(existing)))
              } else {
                Ok((existing, false, Some(existing)))
              }
            } else if prefer_override {
              resources[uri] = candidate
              Ok((candidate, false, Some(existing)))
            } else {
              Ok((existing, true, None))
            }
          (None, Some(_)) => {
            resources[uri] = candidate
            Ok((candidate, false, Some(existing)))
          }
          (Some(_), None) => Ok((existing, true, None))
          (None, None) =>
            if prefer_override {
              resources[uri] = candidate
              Ok((candidate, false, Some(existing)))
            } else {
              Ok((existing, true, None))
            }
        }
      }
    }
  }
}

///|
/// Index a subschema object and its known Draft 2020-12 schema-position descendants
/// using an explicit heap work-stack, O(1) linked `PtrNode` paths, an amortized-O(1)
/// segment trie (`embedded_trie`), and O(1) `peer_trie` structural-equality reuse.
///
/// Fails closed with `Err(...)` if the schema exceeds `max_index_nodes = 65_536`
/// or `max_registry_eq_steps = 250_000` so a partially built registry is NEVER used.
fn index_subschema(
  resources : Map[String, SchemaResource],
  collided_uris : Map[String, Bool],
  dialect_collided_uris : Map[String, Bool],
  seen_dialects_by_uri : Map[String, String],
  dialect_vocab_flags : Map[String, (Bool, Bool, Bool)],
  next_res_id : Ref[Int32],
  eq_steps : Ref[Int32],
  initial_res : SchemaResource,
  initial_node : Json,
  initial_ptr : PtrNode,
  initial_peer_trie : EmbeddedTrieNode?,
  initial_is_root : Bool,
) -> Result[Unit, String] {
  let step_peer = fn(t : EmbeddedTrieNode?, seg : String) -> EmbeddedTrieNode? {
    match t {
      Some(tn) => tn.children.get(seg)
      None => None
    }
  }
  let work : Array[(SchemaResource, Json, PtrNode, EmbeddedTrieNode?, Bool)] = [
    (initial_res, initial_node, initial_ptr, initial_peer_trie, initial_is_root),
  ]
  let max_index_nodes : Int32 = 65_536
  let mut visited_nodes : Int32 = 0
  while work.length() > 0 {
    if visited_nodes >= max_index_nodes {
      return Err(
        "schema resource indexing exceeded maximum node budget (\{max_index_nodes})",
      )
    }
    let (current_res, node, pointer_node, cur_peer_trie, is_resource_root) = match
      work.pop() {
      Some(item) => item
      None => break
    }
    visited_nodes += 1
    let obj = match node {
      Object(m) => m
      _ => continue
    }

    // If this non-root subschema declares a valid `$id`, start a new embedded resource
    // stored in `current_res.embedded_trie` (strictly local to this resource instance).
    let (active_res, active_ptr, active_peer_trie) = if !is_resource_root {
      match obj.get("$id") {
        Some(String(id_str)) if is_valid_id_value(id_str) => {
          let new_uri = strip_empty_fragment(
            resolve_uri_ref(current_res.canonical_uri, id_str),
          )
          let child_dialect = match obj.get("$schema") {
            Some(String(s)) => Some(s)
            _ => current_res.dialect_schema_uri
          }
          let rid = next_res_id.val
          next_res_id.val += 1
          let new_res : SchemaResource = {
            res_id: rid,
            canonical_uri: new_uri,
            schema: node,
            dialect_schema_uri: child_dialect,
            is_builtin: false,
            embedded_trie: EmbeddedTrieNode::new(),
            anchors: Map([]),
            dynamic_anchors: Map([]),
          }
          let peer_res_opt = match cur_peer_trie {
            Some(pt) => pt.resource
            None => None
          }
          let (winner, reused_identical, replaced_equal) = match
            register_resource_uri(
              resources,
              collided_uris,
              dialect_collided_uris,
              seen_dialects_by_uri,
              eq_steps,
              new_uri,
              new_res,
              false,
              peer_res_opt~,
            ) {
            Ok(triple) => triple
            Err(msg) => return Err(msg)
          }
          let trie_slot = ensure_embedded_trie_node(
            current_res.embedded_trie,
            pointer_node,
          )
          if reused_identical {
            trie_slot.resource = Some(winner)
            continue
          }
          trie_slot.resource = Some(new_res)
          let next_peer : EmbeddedTrieNode? = match replaced_equal {
            Some(old_ex) => Some(old_ex.embedded_trie)
            None => None
          }
          (new_res, PtrNode::PtrRoot, next_peer)
        }
        _ => (current_res, pointer_node, cur_peer_trie)
      }
    } else {
      (current_res, pointer_node, cur_peer_trie)
    }

    // Register plain-name `$anchor` and `$dynamicAnchor` lazily in O(1) using `PtrNode`.
    match obj.get("$anchor") {
      Some(String(anchor_name)) if is_valid_anchor_name(anchor_name) =>
        active_res.anchors[anchor_name] = (node, active_ptr)
      _ => ()
    }
    match obj.get("$dynamicAnchor") {
      Some(String(dyn_name)) if is_valid_anchor_name(dyn_name) =>
        active_res.dynamic_anchors[dyn_name] = (node, active_ptr)
      _ => ()
    }

    // Enqueue Draft 2020-12 schema-position children gated strictly by the
    // active resource's declared/inherited vocabulary (never const/enum/disabled
    // vocabulary keywords). Under the default Draft 2020-12 metaschema
    // (Validation Appendix A), push legacy `definitions` BEFORE `$defs` on the
    // LIFO stack so `$defs` is always processed first regardless of key order.
    let (has_app, has_uneval, has_content) = lookup_dialect_schema_flags(
      dialect_vocab_flags,
      active_res.dialect_schema_uri,
    )
    if is_default_draft2020_dialect(active_res.dialect_schema_uri) {
      match obj.get("definitions") {
        Some(Object(submap)) => {
          let base_ptr = ptr_seg(active_ptr, "definitions")
          let base_peer = step_peer(active_peer_trie, "definitions")
          submap.each(fn(subk, subv) {
            work.push(
              (
                active_res,
                subv,
                ptr_seg(base_ptr, subk),
                step_peer(base_peer, subk),
                false,
              ),
            )
          })
        }
        _ => ()
      }
    }
    obj.each(fn(k, v) {
      if is_single_subschema_keyword_for_vocab(
          k, has_app, has_uneval, has_content,
        ) {
        work.push(
          (
            active_res,
            v,
            ptr_seg(active_ptr, k),
            step_peer(active_peer_trie, k),
            false,
          ),
        )
      } else if is_array_subschema_keyword_for_vocab(k, has_app) {
        match v {
          Array(arr) => {
            let base_ptr = ptr_seg(active_ptr, k)
            let base_peer = step_peer(active_peer_trie, k)
            for i = 0; i < arr.length(); i = i + 1 {
              let iseg = i.to_string()
              work.push(
                (
                  active_res,
                  arr[i],
                  ptr_seg(base_ptr, iseg),
                  step_peer(base_peer, iseg),
                  false,
                ),
              )
            }
          }
          _ => ()
        }
      } else if k != "definitions" &&
        is_map_subschema_keyword_for_vocab(
          k,
          active_res.dialect_schema_uri,
          has_app,
        ) {
        match v {
          Object(submap) => {
            let base_ptr = ptr_seg(active_ptr, k)
            let base_peer = step_peer(active_peer_trie, k)
            submap.each(fn(subk, subv) {
              work.push(
                (
                  active_res,
                  subv,
                  ptr_seg(base_ptr, subk),
                  step_peer(base_peer, subk),
                  false,
                ),
              )
            })
          }
          _ => ()
        }
      }
    })
  }
  Ok(())
}

///|
/// Return `true` iff `doc` declares a top-level string `$schema` keyword.
fn doc_has_explicit_schema(doc : Json) -> Bool {
  match doc {
    Object(obj) =>
      match obj.get("$schema") {
        Some(String(_)) => true
        _ => false
      }
    _ => false
  }
}

///|
/// Index a top-level schema document under `initial_base` (and its own `$id`,
/// if declared) with a concrete effective dialect (`explicit $schema` or
/// `default_draft2020_metaschema_uri`).
fn index_document(
  resources : Map[String, SchemaResource],
  collided_uris : Map[String, Bool],
  dialect_collided_uris : Map[String, Bool],
  seen_dialects_by_uri : Map[String, String],
  dialect_vocab_flags : Map[String, (Bool, Bool, Bool)],
  top_level_uris : Map[String, Bool],
  next_res_id : Ref[Int32],
  eq_steps : Ref[Int32],
  doc : Json,
  initial_base : String,
  prefer_override~ : Bool = false,
  is_builtin~ : Bool = false,
) -> Result[(String, SchemaResource), String] {
  let base_norm = strip_empty_fragment(initial_base)
  let canonical_uri = match doc {
    Object(obj) =>
      match obj.get("$id") {
        Some(String(id_str)) if is_valid_id_value(id_str) =>
          strip_empty_fragment(resolve_uri_ref(base_norm, id_str))
        _ => base_norm
      }
    _ => base_norm
  }
  let dialect_schema_uri = match doc {
    Object(obj) =>
      match obj.get("$schema") {
        Some(String(s)) => Some(s)
        _ => Some(default_draft2020_metaschema_uri)
      }
    _ => Some(default_draft2020_metaschema_uri)
  }
  let rid = next_res_id.val
  next_res_id.val += 1
  let res : SchemaResource = {
    res_id: rid,
    canonical_uri,
    schema: doc,
    dialect_schema_uri,
    is_builtin,
    embedded_trie: EmbeddedTrieNode::new(),
    anchors: Map([]),
    dynamic_anchors: Map([]),
  }
  // A top-level document (remote or root) always takes precedence over an
  // unused embedded `$id` subschema from another document, while earlier
  // top-level documents retain priority unless `prefer_override == true` (root).
  let canon_override = prefer_override ||
    (canonical_uri.length() > 0 && !top_level_uris.contains(canonical_uri))
  let (winner, reused_identical, replaced_equal) = match
    register_resource_uri(
      resources, collided_uris, dialect_collided_uris, seen_dialects_by_uri, eq_steps,
      canonical_uri, res, canon_override,
    ) {
    Ok(triple) => triple
    Err(msg) => return Err(msg)
  }
  if canonical_uri.length() > 0 {
    top_level_uris[canonical_uri] = true
  }
  let bound_res = if reused_identical { winner } else { res }
  if base_norm.length() > 0 && base_norm != canonical_uri {
    let alias_override = prefer_override || !top_level_uris.contains(base_norm)
    match
      register_resource_uri(
        resources, collided_uris, dialect_collided_uris, seen_dialects_by_uri, eq_steps,
        base_norm, bound_res, alias_override,
      ) {
      Ok(_) => top_level_uris[base_norm] = true
      Err(msg) => return Err(msg)
    }
  }
  if reused_identical {
    return Ok((canonical_uri, bound_res))
  }
  let init_peer : EmbeddedTrieNode? = match replaced_equal {
    Some(old_ex) => Some(old_ex.embedded_trie)
    None => None
  }
  match
    index_subschema(
      resources,
      collided_uris,
      dialect_collided_uris,
      seen_dialects_by_uri,
      dialect_vocab_flags,
      next_res_id,
      eq_steps,
      res,
      doc,
      PtrNode::PtrRoot,
      init_peer,
      true,
    ) {
    Ok(_) => Ok((canonical_uri, res))
    Err(msg) => Err(msg)
  }
}

///|
/// Build a `SchemaRegistry` in two frozen-snapshot phases so every registered
/// `SchemaResource` has a concrete `Some(dialect_uri)` and canonical-base identity
/// with vocabulary-aware schema-position discovery and zero speculative
/// `definitions` indexing or post-hoc undo:
/// 1. Pre-scan metaschema `$vocabulary` declarations (built-ins, explicit remotes,
///    root, and bare remotes) so schema-position indexing respects disabled
///    vocabularies (e.g., `meta/core` excludes Applicator/Unevaluated keywords).
/// 2. Phase 1: built-in Draft 2020-12 standard metaschemas, explicit-`$schema`
///    caller remotes (sorted URI order), and `root_schema` (`default` when `$schema`
///    is omitted). At the end of Phase 1, freeze `phase1_eligible` containing only
///    canonical (`res.canonical_uri == uri`), uncollided (`!collided_uris` and
///    `!dialect_collided_uris`) Phase-1 resources.
/// 3. Phase 2a: match bare caller remotes without `$schema` read-only against
///    frozen `phase1_eligible` — binding identical preloads as aliases without
///    observing Phase-2 mutations or touching `definitions`.
/// 4. Phase 2b: index all remaining standalone bare remotes under the uniform
///    default Draft 2020-12 dialect (`Some(default_draft2020_metaschema_uri)`).
///    Top-level document URIs (`top_level_uris`) take precedence over colliding
///    embedded `$id` subschemas, and resource reuse requires matching both
///    structural schema equality and canonical base URI.
///
/// Returns `Err(...)` if resource indexing exceeds the `65_536`-node or
/// `250_000`-equality-step fail-closed safety budgets.
fn SchemaRegistry::new(
  root_schema : Json,
  remotes : Map[String, Json],
) -> Result[SchemaRegistry, String] {
  let resources : Map[String, SchemaResource] = Map([])
  let collided_uris : Map[String, Bool] = Map([])
  let dialect_collided_uris : Map[String, Bool] = Map([])
  let seen_dialects_by_uri : Map[String, String] = Map([])
  let dialect_vocab_flags : Map[String, (Bool, Bool, Bool)] = Map([])
  let top_level_uris : Map[String, Bool] = Map([])
  let next_res_id : Ref[Int32] = { val: 1, }
  let eq_steps : Ref[Int32] = { val: 0, }

  let top_level_flag_uris : Map[String, Bool] = Map([])
  let record_top_level_vocab_flags = fn(
    doc : Json,
    initial_base : String,
    override_existing : Bool,
    is_builtin_doc : Bool,
  ) {
    let base_norm = strip_empty_fragment(initial_base)
    let canonical_uri = match doc {
      Object(obj) =>
        match obj.get("$id") {
          Some(String(id_str)) if is_valid_id_value(id_str) =>
            strip_empty_fragment(resolve_uri_ref(base_norm, id_str))
          _ => base_norm
        }
      _ => base_norm
    }
    let flags = match extract_metaschema_vocab_flags(doc) {
      Some(f) => f
      None =>
        if is_builtin_doc {
          builtin_single_vocab_schema_flags(canonical_uri).unwrap_or(
            (true, true, true),
          )
        } else {
          (true, true, true)
        }
    }
    if canonical_uri.length() > 0 &&
      (override_existing || !top_level_flag_uris.contains(canonical_uri)) {
      dialect_vocab_flags[canonical_uri] = flags
      top_level_flag_uris[canonical_uri] = true
    }
    if base_norm.length() > 0 &&
      base_norm != canonical_uri &&
      (override_existing || !top_level_flag_uris.contains(base_norm)) {
      dialect_vocab_flags[base_norm] = flags
      top_level_flag_uris[base_norm] = true
    }
  }

  // Partition caller-supplied remotes into explicit-`$schema` (Phase 1b) and
  // bare no-`$schema` (Phase 2), each processed in deterministic sorted URI order.
  let explicit_remote_uris : Array[String] = []
  let bare_remote_uris : Array[String] = []
  remotes.each(fn(uri, doc) {
    if doc_has_explicit_schema(doc) {
      explicit_remote_uris.push(uri)
    } else {
      bare_remote_uris.push(uri)
    }
  })
  explicit_remote_uris.sort()
  bare_remote_uris.sort()

  // Pre-collect metaschema `$vocabulary` flags in exact `resources` winner order
  // (built-ins -> explicit remotes -> root override -> bare remotes -> embedded
  // `$id` metaschemas) so winning docs without `$vocabulary` are never poisoned
  // by losing/overridden docs and bundled `$defs` metaschemas are discovered
  // before Phase 1 indexing runs.
  let metas = builtin_draft2020_12_metaschemas()
  let parsed_metas : Array[(String, Json)] = []
  metas.each(fn(uri, json_str) {
    let parsed : Json? = Some(@json.parse(json_str)) catch { _ => None }
    match parsed {
      Some(doc) => {
        parsed_metas.push((uri, doc))
        record_top_level_vocab_flags(doc, uri, false, true)
      }
      None => ()
    }
  })
  for uri in explicit_remote_uris {
    match remotes.get(uri) {
      Some(doc) => record_top_level_vocab_flags(doc, uri, false, false)
      None => ()
    }
  }
  record_top_level_vocab_flags(root_schema, "", true, false)
  for uri in bare_remote_uris {
    match remotes.get(uri) {
      Some(doc) => record_top_level_vocab_flags(doc, uri, false, false)
      None => ()
    }
  }
  // Bounded fixed-point discovery of bundled/embedded `$id` metaschemas.
  let precollect_budget : Ref[Int32] = { val: 0, }
  for _pass = 0; _pass < 8; _pass = _pass + 1 {
    let mut changed_flags = false
    for uri in explicit_remote_uris {
      match remotes.get(uri) {
        Some(doc) =>
          if precollect_embedded_vocab_flags(
              doc, uri, dialect_vocab_flags, top_level_flag_uris, precollect_budget,
            ) {
            changed_flags = true
          }
        None => ()
      }
    }
    if precollect_embedded_vocab_flags(
        root_schema, "", dialect_vocab_flags, top_level_flag_uris, precollect_budget,
      ) {
      changed_flags = true
    }
    for uri in bare_remote_uris {
      match remotes.get(uri) {
        Some(doc) =>
          if precollect_embedded_vocab_flags(
              doc, uri, dialect_vocab_flags, top_level_flag_uris, precollect_budget,
            ) {
            changed_flags = true
          }
        None => ()
      }
    }
    if !changed_flags || precollect_budget.val >= 65_536 {
      break
    }
  }

  // Phase 1a: Pre-load official Draft 2020-12 standard metaschemas offline.
  for pair in parsed_metas {
    let _ = index_document(
      resources,
      collided_uris,
      dialect_collided_uris,
      seen_dialects_by_uri,
      dialect_vocab_flags,
      top_level_uris,
      next_res_id,
      eq_steps,
      pair.1,
      pair.0,
      is_builtin=true,
    )
  }

  // Phase 1b: Index all explicit-`$schema` remotes before `root_schema`.
  for uri in explicit_remote_uris {
    match remotes.get(uri) {
      Some(doc) =>
        match
          index_document(
            resources, collided_uris, dialect_collided_uris, seen_dialects_by_uri,
            dialect_vocab_flags, top_level_uris, next_res_id, eq_steps, doc, uri,
          ) {
          Ok(_) => ()
          Err(msg) => return Err(msg)
        }
      None => ()
    }
  }

  // Phase 1c: Index `root_schema` with its concrete dialect (`$schema` or default).
  let (root_uri, root_res) = match
    index_document(
      resources,
      collided_uris,
      dialect_collided_uris,
      seen_dialects_by_uri,
      dialect_vocab_flags,
      top_level_uris,
      next_res_id,
      eq_steps,
      root_schema,
      "",
      prefer_override=true,
    ) {
    Ok(pair) => pair
    Err(msg) => return Err(msg)
  }

  // Freeze unambiguous, canonical Phase-1 resources before any Phase-2 bare
  // remote executes so Phase-2 alias eligibility is immune to Phase-2 mutations,
  // Phase-2 bare-remote ordering, and Phase-1 same-dialect or cross-dialect collisions.
  let phase1_eligible : Map[String, SchemaResource] = Map([])
  resources.each(fn(u, res) {
    if !collided_uris.contains(u) &&
      !dialect_collided_uris.contains(u) &&
      res.canonical_uri == u {
      phase1_eligible[u] = res
    }
  })

  // Phase 2a: Read-only alias matching against frozen `phase1_eligible`.
  let standalone_bare_uris : Array[String] = []
  for uri in bare_remote_uris {
    match remotes.get(uri) {
      Some(doc) => {
        let base_norm = strip_empty_fragment(uri)
        let canonical_uri = match doc {
          Object(obj) =>
            match obj.get("$id") {
              Some(String(id_str)) if is_valid_id_value(id_str) =>
                strip_empty_fragment(resolve_uri_ref(base_norm, id_str))
              _ => base_norm
            }
          _ => base_norm
        }
        let mut matched_p1 = false
        if canonical_uri.length() > 0 {
          match phase1_eligible.get(canonical_uri) {
            Some(p1_res) =>
              match
                json_deep_equal_budgeted(
                  p1_res.schema,
                  doc,
                  eq_steps,
                  max_registry_eq_steps,
                ) {
                Ok(true) => {
                  top_level_uris[canonical_uri] = true
                  if base_norm.length() > 0 && base_norm != canonical_uri {
                    let alias_override = !top_level_uris.contains(base_norm)
                    match
                      register_resource_uri(
                        resources, collided_uris, dialect_collided_uris, seen_dialects_by_uri,
                        eq_steps, base_norm, p1_res, alias_override,
                      ) {
                      Ok(_) => top_level_uris[base_norm] = true
                      Err(msg) => return Err(msg)
                    }
                  }
                  matched_p1 = true
                }
                Ok(false) => ()
                Err(_) =>
                  return Err(
                    "schema resource equality comparison exceeded complexity budget (\{max_registry_eq_steps})",
                  )
              }
            None => ()
          }
        }
        if !matched_p1 {
          standalone_bare_uris.push(uri)
        }
      }
      None => ()
    }
  }

  // Phase 2b: Index all remaining standalone bare remotes under the uniform
  // default Draft 2020-12 dialect.
  for uri in standalone_bare_uris {
    match remotes.get(uri) {
      Some(doc) =>
        match
          index_document(
            resources, collided_uris, dialect_collided_uris, seen_dialects_by_uri,
            dialect_vocab_flags, top_level_uris, next_res_id, eq_steps, doc, uri,
          ) {
          Ok(_) => ()
          Err(msg) => return Err(msg)
        }
      None => ()
    }
  }

  Ok({ resources, collided_uris, dialect_collided_uris, root_uri, root_res, })
}

///|
/// Look up a registered `SchemaResource` by its canonical or retrieval URI.
fn SchemaRegistry::lookup_resource(
  self : SchemaRegistry,
  uri : String,
) -> SchemaResource? {
  self.resources.get(strip_empty_fragment(uri))
}

///|
/// State machine tracking whether a JSON Pointer traversal is currently inside
/// a Draft 2020-12 schema position so `$id` resource boundaries are recognized
/// accurately without being fooled by `$id` inside `const`/`enum`/unknown keywords.
priv enum PointerSchemaState {
  AtSchema
  AtSchemaArray
  AtSchemaMap
  NonSchema
}

///|
/// Traverse a decoded JSON Pointer from `start_res`, updating the active
/// `SchemaResource` whenever traversal enters an embedded `$id` subschema.
/// Returns `(active_res, target_node, rel_ptr, in_schema_pos)`.
fn SchemaRegistry::traverse_pointer_with_resources(
  self : SchemaRegistry,
  start_res : SchemaResource,
  decoded_ptr : String,
) -> (SchemaResource, Json, String, Bool)? {
  if decoded_ptr.length() == 0 {
    return Some((start_res, start_res.schema, "", true))
  }
  let raw_segs = match split_json_pointer_segments(decoded_ptr) {
    Some(s) => s
    None => return None
  }
  let mut cur = start_res.schema
  let mut active_res = start_res
  let mut cur_trie : EmbeddedTrieNode? = Some(start_res.embedded_trie)
  let mut rel_ptr = ""
  let mut state = PointerSchemaState::AtSchema

  for raw in raw_segs {
    if !has_valid_pointer_escapes(raw) {
      return None
    }
    let key = json_pointer_unescape(raw)
    let next_val = match cur {
      Object(map) =>
        match map.get(key) {
          Some(v) => v
          None => return None
        }
      Array(arr) =>
        match parse_json_pointer_index(key, arr.length()) {
          Some(idx) => arr[idx]
          None => return None
        }
      _ => return None
    }

    let (has_app, has_uneval, has_content) = self.lookup_vocab_flags(
      active_res.dialect_schema_uri,
    )
    let next_state = match state {
      AtSchema =>
        if is_single_subschema_keyword_for_vocab(
            key, has_app, has_uneval, has_content,
          ) {
          PointerSchemaState::AtSchema
        } else if is_array_subschema_keyword_for_vocab(key, has_app) {
          PointerSchemaState::AtSchemaArray
        } else if is_map_subschema_keyword_for_vocab(
            key,
            active_res.dialect_schema_uri,
            has_app,
          ) {
          PointerSchemaState::AtSchemaMap
        } else {
          PointerSchemaState::NonSchema
        }
      AtSchemaArray => PointerSchemaState::AtSchema
      AtSchemaMap => PointerSchemaState::AtSchema
      NonSchema => PointerSchemaState::NonSchema
    }

    cur = next_val
    state = next_state
    rel_ptr = append_pointer_segment(rel_ptr, key)
    cur_trie = match cur_trie {
      Some(tn) => tn.children.get(key)
      None => None
    }

    // If we landed on a Draft 2020-12 schema-position embedded `$id`, switch active resource
    // in O(1) via `cur_trie` (strictly local to this resource instance).
    match (state, cur) {
      (AtSchema, Object(obj)) =>
        match obj.get("$id") {
          Some(String(id_str)) if is_valid_id_value(id_str) =>
            match cur_trie {
              Some(tn) =>
                match tn.resource {
                  Some(embedded_res) => {
                    active_res = embedded_res
                    cur_trie = Some(embedded_res.embedded_trie)
                    rel_ptr = ""
                  }
                  None => ()
                }
              None => ()
            }
          _ => ()
        }
      _ => ()
    }
  }

  let in_schema_pos = state is PointerSchemaState::AtSchema
  Some((active_res, cur, rel_ptr, in_schema_pos))
}

///|
/// Return `Some(target_doc_uri)` iff `ref_str` resolves to an external canonical
/// URI registered under genuinely conflicting explicit `$schema` dialects.
fn SchemaRegistry::dialect_collided_ref_uri(
  self : SchemaRegistry,
  from_res : SchemaResource,
  ref_str : String,
) -> String? {
  if ref_str.has_prefix("#") {
    return None
  }
  let full = resolve_uri_ref(from_res.canonical_uri, ref_str)
  let (target_doc_uri, _) = split_uri_fragment(full)
  let norm = strip_empty_fragment(target_doc_uri)
  if norm == from_res.canonical_uri {
    return None
  }
  if self.dialect_collided_uris.contains(norm) {
    Some(norm)
  } else {
    match self.resources.get(norm) {
      Some(res) if self.dialect_collided_uris.contains(res.canonical_uri) =>
        Some(res.canonical_uri)
      _ => None
    }
  }
}

///|
/// Resolve a `$ref` or `$dynamicRef` URI reference `ref_str` from an active
/// `SchemaResource`, preserving same-resource `#...` fragment resolution even
/// when two embedded subschemas declare the same `$id`, and refusing ambiguous
/// canonical URIs (or retrieval-URI aliases targeting them) registered under
/// conflicting explicit `$schema` dialects.
fn SchemaRegistry::resolve_ref_from_checked(
  self : SchemaRegistry,
  from_res : SchemaResource,
  ref_str : String,
) -> (SchemaResource, Json, String, Bool, Bool)? {
  let full = resolve_uri_ref(from_res.canonical_uri, ref_str)
  let (target_doc_uri, frag_opt) = split_uri_fragment(full)
  let norm_doc_uri = strip_empty_fragment(target_doc_uri)
  // Same-resource fragment reference (`#...` or matching canonical URI): resolve
  // directly against `from_res` so embedded resources never lose their own `$defs`.
  let res = if ref_str.has_prefix("#") || norm_doc_uri == from_res.canonical_uri {
    from_res
  } else if self.dialect_collided_uris.contains(norm_doc_uri) {
    return None
  } else {
    match self.resources.get(norm_doc_uri) {
      Some(r) =>
        if self.dialect_collided_uris.contains(r.canonical_uri) {
          return None
        } else {
          r
        }
      None => return None
    }
  }
  match frag_opt {
    None | Some("") => Some((res, res.schema, "", false, true))
    Some(frag) =>
      // Per RFC 6901 §6 and RFC 3986 §2.3, percent-decode the URI fragment once
      // (validating UTF-8) before classifying JSON Pointer (`/...`) vs plain-name anchor.
      match percent_decode_utf8(frag) {
        Err(_) => None
        Ok(decoded) =>
          if decoded.has_prefix("/") {
            match self.traverse_pointer_with_resources(res, decoded) {
              Some((active_res, target_json, rel_ptr, in_schema_pos)) =>
                Some((active_res, target_json, rel_ptr, false, in_schema_pos))
              None => None
            }
          } else {
            match res.dynamic_anchors.get(decoded) {
              Some((sub, ptr_node)) =>
                Some((res, sub, ptr_node.to_pointer_string(), true, true))
              None =>
                match res.anchors.get(decoded) {
                  Some((sub, ptr_node)) =>
                    Some((res, sub, ptr_node.to_pointer_string(), false, true))
                  None => None
                }
            }
          }
      }
  }
}

///|
/// Return the 9 official JSON Schema Draft 2020-12 standard metaschemas as a
/// map from canonical metaschema URI to raw JSON text for offline resolution.
fn builtin_draft2020_12_metaschemas() -> Map[String, String] {
  let m : Map[String, String] = Map([])

  m["https://json-schema.org/draft/2020-12/schema"] = (
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "$id": "https://json-schema.org/draft/2020-12/schema",
    #|  "$vocabulary": {
    #|    "https://json-schema.org/draft/2020-12/vocab/core": true,
    #|    "https://json-schema.org/draft/2020-12/vocab/applicator": true,
    #|    "https://json-schema.org/draft/2020-12/vocab/unevaluated": true,
    #|    "https://json-schema.org/draft/2020-12/vocab/validation": true,
    #|    "https://json-schema.org/draft/2020-12/vocab/meta-data": true,
    #|    "https://json-schema.org/draft/2020-12/vocab/format-annotation": true,
    #|    "https://json-schema.org/draft/2020-12/vocab/content": true
    #|  },
    #|  "$dynamicAnchor": "meta",
    #|  "title": "Core and Validation specifications meta-schema",
    #|  "allOf": [
    #|    { "$ref": "meta/core" },
    #|    { "$ref": "meta/applicator" },
    #|    { "$ref": "meta/unevaluated" },
    #|    { "$ref": "meta/validation" },
    #|    { "$ref": "meta/meta-data" },
    #|    { "$ref": "meta/format-annotation" },
    #|    { "$ref": "meta/content" }
    #|  ],
    #|  "type": ["object", "boolean"],
    #|  "$comment": "This meta-schema also defines keywords that have appeared in previous drafts in order to prevent incompatible extensions as they remain in common use.",
    #|  "properties": {
    #|    "definitions": {
    #|      "$comment": "\"definitions\" has been replaced by \"$defs\".",
    #|      "type": "object",
    #|      "additionalProperties": { "$dynamicRef": "#meta" },
    #|      "deprecated": true,
    #|      "default": {}
    #|    },
    #|    "dependencies": {
    #|      "$comment": "\"dependencies\" has been split and replaced by \"dependentSchemas\" and \"dependentRequired\" in order to serve their differing semantics.",
    #|      "type": "object",
    #|      "additionalProperties": {
    #|        "anyOf": [
    #|          { "$dynamicRef": "#meta" },
    #|          { "$ref": "meta/validation#/$defs/stringArray" }
    #|        ]
    #|      },
    #|      "deprecated": true,
    #|      "default": {}
    #|    },
    #|    "$recursiveAnchor": {
    #|      "$comment": "\"$recursiveAnchor\" has been replaced by \"$dynamicAnchor\".",
    #|      "$ref": "meta/core#/$defs/anchorString",
    #|      "deprecated": true
    #|    },
    #|    "$recursiveRef": {
    #|      "$comment": "\"$recursiveRef\" has been replaced by \"$dynamicRef\".",
    #|      "$ref": "meta/core#/$defs/uriReferenceString",
    #|      "deprecated": true
    #|    }
    #|  }
    #|}
  )

  m["https://json-schema.org/draft/2020-12/meta/core"] = (
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "$id": "https://json-schema.org/draft/2020-12/meta/core",
    #|  "$dynamicAnchor": "meta",
    #|  "title": "Core vocabulary meta-schema",
    #|  "type": ["object", "boolean"],
    #|  "properties": {
    #|    "$id": {
    #|      "$ref": "#/$defs/uriReferenceString",
    #|      "$comment": "Non-empty fragments not allowed.",
    #|      "pattern": "^[^#]*#?$"
    #|    },
    #|    "$schema": { "$ref": "#/$defs/uriString" },
    #|    "$ref": { "$ref": "#/$defs/uriReferenceString" },
    #|    "$anchor": { "$ref": "#/$defs/anchorString" },
    #|    "$dynamicRef": { "$ref": "#/$defs/uriReferenceString" },
    #|    "$dynamicAnchor": { "$ref": "#/$defs/anchorString" },
    #|    "$vocabulary": {
    #|      "type": "object",
    #|      "propertyNames": { "$ref": "#/$defs/uriString" },
    #|      "additionalProperties": { "type": "boolean" }
    #|    },
    #|    "$comment": { "type": "string" },
    #|    "$defs": {
    #|      "type": "object",
    #|      "additionalProperties": { "$dynamicRef": "#meta" }
    #|    }
    #|  },
    #|  "$defs": {
    #|    "anchorString": {
    #|      "type": "string",
    #|      "pattern": "^[A-Za-z_][-A-Za-z0-9._]*$"
    #|    },
    #|    "uriString": {
    #|      "type": "string",
    #|      "format": "uri"
    #|    },
    #|    "uriReferenceString": {
    #|      "type": "string",
    #|      "format": "uri-reference"
    #|    }
    #|  }
    #|}
  )

  m["https://json-schema.org/draft/2020-12/meta/applicator"] = (
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "$id": "https://json-schema.org/draft/2020-12/meta/applicator",
    #|  "$dynamicAnchor": "meta",
    #|  "title": "Applicator vocabulary meta-schema",
    #|  "type": ["object", "boolean"],
    #|  "properties": {
    #|    "prefixItems": { "$ref": "#/$defs/schemaArray" },
    #|    "items": { "$dynamicRef": "#meta" },
    #|    "contains": { "$dynamicRef": "#meta" },
    #|    "additionalProperties": { "$dynamicRef": "#meta" },
    #|    "properties": {
    #|      "type": "object",
    #|      "additionalProperties": { "$dynamicRef": "#meta" },
    #|      "default": {}
    #|    },
    #|    "patternProperties": {
    #|      "type": "object",
    #|      "additionalProperties": { "$dynamicRef": "#meta" },
    #|      "propertyNames": { "format": "regex" },
    #|      "default": {}
    #|    },
    #|    "dependentSchemas": {
    #|      "type": "object",
    #|      "additionalProperties": { "$dynamicRef": "#meta" },
    #|      "default": {}
    #|    },
    #|    "propertyNames": { "$dynamicRef": "#meta" },
    #|    "if": { "$dynamicRef": "#meta" },
    #|    "then": { "$dynamicRef": "#meta" },
    #|    "else": { "$dynamicRef": "#meta" },
    #|    "allOf": { "$ref": "#/$defs/schemaArray" },
    #|    "anyOf": { "$ref": "#/$defs/schemaArray" },
    #|    "oneOf": { "$ref": "#/$defs/schemaArray" },
    #|    "not": { "$dynamicRef": "#meta" }
    #|  },
    #|  "$defs": {
    #|    "schemaArray": {
    #|      "type": "array",
    #|      "minItems": 1,
    #|      "items": { "$dynamicRef": "#meta" }
    #|    }
    #|  }
    #|}
  )

  m["https://json-schema.org/draft/2020-12/meta/unevaluated"] = (
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "$id": "https://json-schema.org/draft/2020-12/meta/unevaluated",
    #|  "$dynamicAnchor": "meta",
    #|  "title": "Unevaluated applicator vocabulary meta-schema",
    #|  "type": ["object", "boolean"],
    #|  "properties": {
    #|    "unevaluatedItems": { "$dynamicRef": "#meta" },
    #|    "unevaluatedProperties": { "$dynamicRef": "#meta" }
    #|  }
    #|}
  )

  m["https://json-schema.org/draft/2020-12/meta/validation"] = (
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "$id": "https://json-schema.org/draft/2020-12/meta/validation",
    #|  "$dynamicAnchor": "meta",
    #|  "title": "Validation vocabulary meta-schema",
    #|  "type": ["object", "boolean"],
    #|  "properties": {
    #|    "type": {
    #|      "anyOf": [
    #|        { "$ref": "#/$defs/simpleTypes" },
    #|        {
    #|          "type": "array",
    #|          "items": { "$ref": "#/$defs/simpleTypes" },
    #|          "minItems": 1,
    #|          "uniqueItems": true
    #|        }
    #|      ]
    #|    },
    #|    "const": true,
    #|    "enum": {
    #|      "type": "array",
    #|      "items": true
    #|    },
    #|    "multipleOf": {
    #|      "type": "number",
    #|      "exclusiveMinimum": 0
    #|    },
    #|    "maximum": { "type": "number" },
    #|    "exclusiveMaximum": { "type": "number" },
    #|    "minimum": { "type": "number" },
    #|    "exclusiveMinimum": { "type": "number" },
    #|    "maxLength": { "$ref": "#/$defs/nonNegativeInteger" },
    #|    "minLength": { "$ref": "#/$defs/nonNegativeIntegerDefault0" },
    #|    "pattern": {
    #|      "type": "string",
    #|      "format": "regex"
    #|    },
    #|    "maxItems": { "$ref": "#/$defs/nonNegativeInteger" },
    #|    "minItems": { "$ref": "#/$defs/nonNegativeIntegerDefault0" },
    #|    "uniqueItems": {
    #|      "type": "boolean",
    #|      "default": false
    #|    },
    #|    "maxContains": { "$ref": "#/$defs/nonNegativeInteger" },
    #|    "minContains": {
    #|      "$ref": "#/$defs/nonNegativeInteger",
    #|      "default": 1
    #|    },
    #|    "maxProperties": { "$ref": "#/$defs/nonNegativeInteger" },
    #|    "minProperties": { "$ref": "#/$defs/nonNegativeIntegerDefault0" },
    #|    "required": { "$ref": "#/$defs/stringArray" },
    #|    "dependentRequired": {
    #|      "type": "object",
    #|      "additionalProperties": { "$ref": "#/$defs/stringArray" }
    #|    }
    #|  },
    #|  "$defs": {
    #|    "nonNegativeInteger": {
    #|      "type": "integer",
    #|      "minimum": 0
    #|    },
    #|    "nonNegativeIntegerDefault0": {
    #|      "$ref": "#/$defs/nonNegativeInteger",
    #|      "default": 0
    #|    },
    #|    "simpleTypes": {
    #|      "enum": [
    #|        "array",
    #|        "boolean",
    #|        "integer",
    #|        "null",
    #|        "number",
    #|        "object",
    #|        "string"
    #|      ]
    #|    },
    #|    "stringArray": {
    #|      "type": "array",
    #|      "items": { "type": "string" },
    #|      "uniqueItems": true,
    #|      "default": []
    #|    }
    #|  }
    #|}
  )

  m["https://json-schema.org/draft/2020-12/meta/meta-data"] = (
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "$id": "https://json-schema.org/draft/2020-12/meta/meta-data",
    #|  "$dynamicAnchor": "meta",
    #|  "title": "Meta-data vocabulary meta-schema",
    #|  "type": ["object", "boolean"],
    #|  "properties": {
    #|    "title": { "type": "string" },
    #|    "description": { "type": "string" },
    #|    "default": true,
    #|    "deprecated": {
    #|      "type": "boolean",
    #|      "default": false
    #|    },
    #|    "readOnly": {
    #|      "type": "boolean",
    #|      "default": false
    #|    },
    #|    "writeOnly": {
    #|      "type": "boolean",
    #|      "default": false
    #|    },
    #|    "examples": {
    #|      "type": "array",
    #|      "items": true
    #|    }
    #|  }
    #|}
  )

  m["https://json-schema.org/draft/2020-12/meta/format-annotation"] = (
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "$id": "https://json-schema.org/draft/2020-12/meta/format-annotation",
    #|  "$dynamicAnchor": "meta",
    #|  "title": "Format vocabulary meta-schema for annotation results",
    #|  "type": ["object", "boolean"],
    #|  "properties": {
    #|    "format": { "type": "string" }
    #|  }
    #|}
  )

  m["https://json-schema.org/draft/2020-12/meta/format-assertion"] = (
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "$id": "https://json-schema.org/draft/2020-12/meta/format-assertion",
    #|  "$dynamicAnchor": "meta",
    #|  "title": "Format vocabulary meta-schema for assertion results",
    #|  "type": ["object", "boolean"],
    #|  "properties": {
    #|    "format": { "type": "string" }
    #|  }
    #|}
  )

  m["https://json-schema.org/draft/2020-12/meta/content"] = (
    #|{
    #|  "$schema": "https://json-schema.org/draft/2020-12/schema",
    #|  "$id": "https://json-schema.org/draft/2020-12/meta/content",
    #|  "$dynamicAnchor": "meta",
    #|  "title": "Content vocabulary meta-schema",
    #|  "type": ["object", "boolean"],
    #|  "properties": {
    #|    "contentEncoding": { "type": "string" },
    #|    "contentMediaType": { "type": "string" },
    #|    "contentSchema": { "$dynamicRef": "#meta" }
    #|  }
    #|}
  )

  m
}
