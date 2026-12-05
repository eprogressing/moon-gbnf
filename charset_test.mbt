///|
test "normalize merges overlapping and adjacent ranges" {
  let raw : Array[@moon-gbnf.CharRange] = [
    { start: 97, end: 100, },
    { start: 101, end: 105, },
    { start: 48, end: 57, },
    { start: 99, end: 102, },
  ]
  let norm = @moon-gbnf.normalize_ranges(raw)
  assert_eq(norm, [{ start: 48, end: 57, }, { start: 97, end: 105, }])
  assert_eq(@moon-gbnf.ranges_contains(norm, 47), false)
  assert_eq(@moon-gbnf.ranges_contains(norm, 48), true)
  assert_eq(@moon-gbnf.ranges_contains(norm, 57), true)
  assert_eq(@moon-gbnf.ranges_contains(norm, 58), false)
  assert_eq(@moon-gbnf.ranges_contains(norm, 100), true)
  assert_eq(@moon-gbnf.ranges_contains(norm, 105), true)
  assert_eq(@moon-gbnf.ranges_contains(norm, 106), false)
}

///|
test "complement excludes specified code points and surrogates" {
  let excluded : Array[@moon-gbnf.CharRange] = [
    { start: 34, end: 34, }, // '"'
    { start: 92, end: 92, }, // '\\'
  ]
  let comp = @moon-gbnf.complement_ranges(excluded)
  assert_eq(@moon-gbnf.ranges_contains(comp, 34), false)
  assert_eq(@moon-gbnf.ranges_contains(comp, 92), false)
  assert_eq(@moon-gbnf.ranges_contains(comp, 65), true)
  assert_eq(@moon-gbnf.ranges_contains(comp, 0x4E2D), true) // '中'
  assert_eq(@moon-gbnf.ranges_contains(comp, 0xD800), false) // surrogate
  assert_eq(@moon-gbnf.ranges_contains(comp, 0x10FFFF), true)
}

///|
test "union and intersection of ranges" {
  let a : Array[@moon-gbnf.CharRange] = [
    { start: 10, end: 20, },
    { start: 30, end: 40, },
  ]
  let b : Array[@moon-gbnf.CharRange] = [{ start: 15, end: 35, }]
  assert_eq(@moon-gbnf.ranges_union(a, b), [{ start: 10, end: 40, }])
  assert_eq(@moon-gbnf.ranges_intersect(a, b), [
    { start: 15, end: 20, },
    { start: 30, end: 35, },
  ])
}
