// Copyright 2026 eprogressing (MoonBit test harness glue, Apache-2.0)
// Embedded JSON Schema Test Suite cases:
// Copyright (c) 2012 Julian Berman (MIT License; see
// licenses/LICENSE-JSON-Schema-Test-Suite-MIT.txt and THIRD_PARTY_LICENSES.md)
//
// Auto-generated from json-schema-org/JSON-Schema-Test-Suite (Draft 2020-12).
// Category: Draft 2020-12 Core Format Annotation & Assertion tests

///|
test "suite/format-date" {
  run_suite_file("format-date.json", [
    {
      desc: "validation of non-string date values",
      schema: "{\"format\":\"date\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "date format annotation",
      schema: "{\"format\":\"date\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid date string is only an annotation by default",
          data: "\"06/19/1963\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of date strings",
      schema: "{\"format\":\"date\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        { desc: "a valid date string", data: "\"1963-06-19\"", valid: true, },
        {
          desc: "a valid date string with 31 days in January",
          data: "\"2020-01-31\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 32 days in January",
          data: "\"2020-01-32\"",
          valid: false,
        },
        {
          desc: "a valid date string with 28 days in February (normal)",
          data: "\"2021-02-28\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 30 days in February (leap)",
          data: "\"2020-02-30\"",
          valid: false,
        },
        {
          desc: "a valid date string with 31 days in March",
          data: "\"2020-03-31\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 32 days in March",
          data: "\"2020-03-32\"",
          valid: false,
        },
        {
          desc: "a valid date string with 30 days in April",
          data: "\"2020-04-30\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 31 days in April",
          data: "\"2020-04-31\"",
          valid: false,
        },
        {
          desc: "a valid date string with 31 days in May",
          data: "\"2020-05-31\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 32 days in May",
          data: "\"2020-05-32\"",
          valid: false,
        },
        {
          desc: "a valid date string with 30 days in June",
          data: "\"2020-06-30\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 31 days in June",
          data: "\"2020-06-31\"",
          valid: false,
        },
        {
          desc: "a valid date string with 31 days in July",
          data: "\"2020-07-31\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 32 days in July",
          data: "\"2020-07-32\"",
          valid: false,
        },
        {
          desc: "a valid date string with 31 days in August",
          data: "\"2020-08-31\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 32 days in August",
          data: "\"2020-08-32\"",
          valid: false,
        },
        {
          desc: "a valid date string with 30 days in September",
          data: "\"2020-09-30\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 31 days in September",
          data: "\"2020-09-31\"",
          valid: false,
        },
        {
          desc: "a valid date string with 31 days in October",
          data: "\"2020-10-31\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 32 days in October",
          data: "\"2020-10-32\"",
          valid: false,
        },
        {
          desc: "a valid date string with 30 days in November",
          data: "\"2020-11-30\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 31 days in November",
          data: "\"2020-11-31\"",
          valid: false,
        },
        {
          desc: "a valid date string with 31 days in December",
          data: "\"2020-12-31\"",
          valid: true,
        },
        {
          desc: "a invalid date string with 32 days in December",
          data: "\"2020-12-32\"",
          valid: false,
        },
        {
          desc: "an invalid date string",
          data: "\"06/19/1963\"",
          valid: false,
        },
        {
          desc: "only RFC3339 not all of ISO 8601 are valid",
          data: "\"2013-350\"",
          valid: false,
        },
        {
          desc: "non-padded month dates are not valid",
          data: "\"1998-1-20\"",
          valid: false,
        },
        {
          desc: "non-padded day dates are not valid",
          data: "\"1998-01-1\"",
          valid: false,
        },
        { desc: "invalid month", data: "\"1998-13-01\"", valid: false, },
        {
          desc: "2021 is not a leap year",
          data: "\"2021-02-29\"",
          valid: false,
        },
        { desc: "2020 is a leap year", data: "\"2020-02-29\"", valid: true, },
        {
          desc: "invalid non-ASCII '\u{9EA}' (a Bengali 4)",
          data: "\"1963-06-1\u{9EA}\"",
          valid: false,
        },
        {
          desc: "invalid: non-ASCII Bengali digit in month field",
          data: "\"2020-0\u{9EA}-01\"",
          valid: false,
        },
        {
          desc: "ISO8601 / non-RFC3339: YYYYMMDD without dashes (2023-03-28)",
          data: "\"20230328\"",
          valid: false,
        },
        {
          desc: "ISO8601 / non-RFC3339: week number implicit day of week (2023-01-02)",
          data: "\"2023-W01\"",
          valid: false,
        },
        {
          desc: "ISO8601 / non-RFC3339: week number with day of week (2023-03-28)",
          data: "\"2023-W13-2\"",
          valid: false,
        },
        {
          desc: "ISO8601 / non-RFC3339: week number rollover to next year (2023-01-01)",
          data: "\"2022W527\"",
          valid: false,
        },
        {
          desc: "an invalid time string in date-time format",
          data: "\"2020-11-28T23:55:45Z\"",
          valid: false,
        },
        {
          desc: "century year 0100 is not a leap year",
          data: "\"0100-02-29\"",
          valid: false,
        },
        {
          desc: "century year 0400 is a leap year",
          data: "\"0400-02-29\"",
          valid: true,
        },
        {
          desc: "century year 2100 is not a leap year",
          data: "\"2100-02-29\"",
          valid: false,
        },
        {
          desc: "invalid: leading whitespace is not permitted",
          data: "\" 2024-01-15\"",
          valid: false,
        },
        {
          desc: "invalid: trailing whitespace is not permitted",
          data: "\"2024-01-15 \"",
          valid: false,
        },
        {
          desc: "invalid: a trailing newline is not permitted",
          data: "\"2024-01-15\\n\"",
          valid: false,
        },
        {
          desc: "invalid: month 00 is not valid per date-month range 01-12",
          data: "\"2024-00-15\"",
          valid: false,
        },
        {
          desc: "invalid: day 00 is not valid per date-mday minimum of 01",
          data: "\"2024-01-00\"",
          valid: false,
        },
        { desc: "invalid: empty string", data: "\"\"", valid: false, },
        {
          desc: "invalid: embedded whitespace between year and month",
          data: "\"2020 -01-01\"",
          valid: false,
        },
        {
          desc: "invalid: trailing character after valid full-date",
          data: "\"2020-01-01X\"",
          valid: false,
        },
        {
          desc: "invalid: trailing Z after full-date",
          data: "\"2020-01-01Z\"",
          valid: false,
        },
        {
          desc: "invalid: full-date followed by space and time component",
          data: "\"2020-01-01 00:00:00Z\"",
          valid: false,
        },
        {
          desc: "valid: four-digit year 0001",
          data: "\"0001-01-01\"",
          valid: true,
        },
        {
          desc: "invalid: two-digit year (N-2 digits)",
          data: "\"20-01-01\"",
          valid: false,
        },
        {
          desc: "invalid: three-digit year (N-1 digits)",
          data: "\"998-01-01\"",
          valid: false,
        },
        {
          desc: "invalid: five-digit year (N+1 digits)",
          data: "\"12020-01-01\"",
          valid: false,
        },
        {
          desc: "invalid: positive sign prefix on year",
          data: "\"+2020-01-01\"",
          valid: false,
        },
        {
          desc: "invalid: negative sign prefix on year",
          data: "\"-2020-01-01\"",
          valid: false,
        },
        {
          desc: "invalid: non-ASCII Bengali digit in year field",
          data: "\"\u{9E8}020-01-01\"",
          valid: false,
        },
        {
          desc: "invalid: alphabetic characters in year field",
          data: "\"YYYY-01-01\"",
          valid: false,
        },
        {
          desc: "invalid: three-digit month (N+1 digits)",
          data: "\"2020-001-01\"",
          valid: false,
        },
        {
          desc: "invalid: alphabetic characters in month field",
          data: "\"2020-MM-01\"",
          valid: false,
        },
        {
          desc: "invalid: three-digit day (N+1 digits)",
          data: "\"2020-01-001\"",
          valid: false,
        },
        {
          desc: "invalid: alphabetic characters in day field",
          data: "\"2020-01-DD\"",
          valid: false,
        },
        {
          desc: "invalid: colon separators",
          data: "\"2020:01:01\"",
          valid: false,
        },
        {
          desc: "invalid: dot separators",
          data: "\"2020.01.01\"",
          valid: false,
        },
        {
          desc: "invalid: space separators",
          data: "\"2020 01 01\"",
          valid: false,
        },
        {
          desc: "invalid: mixed slash and hyphen separators",
          data: "\"2020-01/01\"",
          valid: false,
        },
        {
          desc: "invalid: duplicated first hyphen",
          data: "\"2020--01-01\"",
          valid: false,
        },
        {
          desc: "invalid: duplicated second hyphen",
          data: "\"2020-01--01\"",
          valid: false,
        },
        {
          desc: "valid: date inside the Julian to Gregorian reform gap",
          data: "\"1582-10-10\"",
          valid: true,
        },
        {
          desc: "invalid: year field numerically larger than a 32-bit signed integer",
          data: "\"2147483648-01-01\"",
          valid: false,
        },
        {
          desc: "invalid: character just above '9' as the second digit of the day",
          data: "\"2020-01-0:\"",
          valid: false,
        },
        {
          desc: "invalid: non-ASCII digit leaving ten UTF-8 bytes but eight characters",
          data: "\"\\u09e80-01-01\"",
          valid: false,
        },
        {
          desc: "invalid: en dash separators instead of hyphen-minus",
          data: "\"2020\\u201301\\u201301\"",
          valid: false,
        },
        {
          desc: "invalid: NUL character after an otherwise valid full-date",
          data: "\"2020-01-01\\u0000\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/format-date-time" {
  run_suite_file("format-date-time.json", [
    {
      desc: "validation of non-string date-time values",
      schema: "{\"format\":\"date-time\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "date-time annotation",
      schema: "{\"format\":\"date-time\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid date-time string is only an annotation by default",
          data: "\"1990-02-31T15:59:60.123-08:00\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of date-time strings",
      schema: "{\"format\":\"date-time\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid date-time string",
          data: "\"1963-06-19T08:30:06.283185Z\"",
          valid: true,
        },
        {
          desc: "a valid date-time string without second fraction",
          data: "\"1963-06-19T08:30:06Z\"",
          valid: true,
        },
        {
          desc: "a valid date-time string with plus offset",
          data: "\"1937-01-01T12:00:27.87+00:20\"",
          valid: true,
        },
        {
          desc: "a valid date-time string with minus offset",
          data: "\"1990-12-31T15:59:50.123-08:00\"",
          valid: true,
        },
        {
          desc: "a valid date-time with a leap second, UTC",
          data: "\"1998-12-31T23:59:60Z\"",
          valid: true,
        },
        {
          desc: "a valid date-time with a leap second, with minus offset",
          data: "\"1998-12-31T15:59:60.123-08:00\"",
          valid: true,
        },
        {
          desc: "an invalid date-time past leap second, UTC",
          data: "\"1998-12-31T23:59:61Z\"",
          valid: false,
        },
        {
          desc: "an invalid date-time with leap second on a wrong minute, UTC",
          data: "\"1998-12-31T23:58:60Z\"",
          valid: false,
        },
        {
          desc: "an invalid date-time with leap second on a wrong hour, UTC",
          data: "\"1998-12-31T22:59:60Z\"",
          valid: false,
        },
        {
          desc: "an invalid day in date-time string",
          data: "\"1990-02-31T15:59:59.123-08:00\"",
          valid: false,
        },
        {
          desc: "an invalid offset in date-time string",
          data: "\"1990-12-31T15:59:59-24:00\"",
          valid: false,
        },
        {
          desc: "an invalid closing Z after time-zone offset",
          data: "\"1963-06-19T08:30:06.28123+01:00Z\"",
          valid: false,
        },
        {
          desc: "an invalid hour in date-time string",
          data: "\"1990-12-31T24:00:00Z\"",
          valid: false,
        },
        {
          desc: "an invalid minute in date-time string",
          data: "\"1990-12-31T15:60:00Z\"",
          valid: false,
        },
        {
          desc: "an invalid offset minute in date-time string",
          data: "\"1990-12-31T10:00:00+10:60\"",
          valid: false,
        },
        {
          desc: "an invalid date-time string",
          data: "\"06/19/1963 08:30:06 PST\"",
          valid: false,
        },
        {
          desc: "case-insensitive T and Z",
          data: "\"1963-06-19t08:30:06.283185z\"",
          valid: true,
        },
        {
          desc: "only RFC3339 not all of ISO 8601 are valid",
          data: "\"2013-350T01:01:01\"",
          valid: false,
        },
        {
          desc: "invalid non-padded month dates",
          data: "\"1963-6-19T08:30:06.283185Z\"",
          valid: false,
        },
        {
          desc: "invalid non-padded day dates",
          data: "\"1963-06-1T08:30:06.283185Z\"",
          valid: false,
        },
        {
          desc: "invalid non-ASCII '\u{9EA}' (a Bengali 4) in date portion",
          data: "\"1963-06-1\u{9EA}T00:00:00Z\"",
          valid: false,
        },
        {
          desc: "invalid non-ASCII '\u{9EA}' (a Bengali 4) in time portion",
          data: "\"1963-06-11T0\u{9EA}:00:00Z\"",
          valid: false,
        },
        {
          desc: "invalid extended year",
          data: "\"+11963-06-19T08:30:06.283185Z\"",
          valid: false,
        },
        {
          desc: "a numeric offset without minutes is invalid",
          data: "\"1985-04-12T23:20:50+01\"",
          valid: false,
        },
        {
          desc: "hour 24 is invalid even with a leap second",
          data: "\"2016-12-31T24:59:60+01:00\"",
          valid: false,
        },
        {
          desc: "a second fraction of fifteen nines is valid",
          data: "\"1985-04-12T00:59:59.999999999999999Z\"",
          valid: true,
        },
        {
          desc: "a trailing newline is invalid",
          data: "\"1985-04-12T23:20:50Z\\n\"",
          valid: false,
        },
        {
          desc: "an invalid date-time string without seconds",
          data: "\"1985-04-12T23:20Z\"",
          valid: false,
        },
        {
          desc: "an invalid date-time string with trailing content after the offset",
          data: "\"1985-04-12T23:20:50Ztail\"",
          valid: false,
        },
        {
          desc: "an invalid minute in date-time string, with a numeric offset",
          data: "\"1985-04-12T23:60:00+00:01\"",
          valid: false,
        },
        {
          desc: "a valid date-time string with 28 days in February (normal)",
          data: "\"2021-02-28T00:00:00Z\"",
          valid: true,
        },
        {
          desc: "an invalid date-time string with 30 days in February (leap)",
          data: "\"2020-02-30T00:00:00Z\"",
          valid: false,
        },
        {
          desc: "2021 is not a leap year",
          data: "\"2021-02-29T00:00:00Z\"",
          valid: false,
        },
        {
          desc: "2020 is a leap year",
          data: "\"2020-02-29T00:00:00Z\"",
          valid: true,
        },
        {
          desc: "century year 0100 is not a leap year",
          data: "\"0100-02-29T00:00:00Z\"",
          valid: false,
        },
        {
          desc: "century year 0400 is a leap year",
          data: "\"0400-02-29T00:00:00Z\"",
          valid: true,
        },
        {
          desc: "century year 2100 is not a leap year",
          data: "\"2100-02-29T00:00:00Z\"",
          valid: false,
        },
        {
          desc: "a second fraction with no digits",
          data: "\"1985-04-12T23:20:50.Z\"",
          valid: false,
        },
        {
          desc: "a comma decimal separator with a time-offset",
          data: "\"1985-04-12T23:20:50,5Z\"",
          valid: false,
        },
        {
          desc: "leading whitespace before a valid date-time",
          data: "\" 1985-04-12T23:20:50Z\"",
          valid: false,
        },
        {
          desc: "trailing whitespace after a valid date-time",
          data: "\"1985-04-12T23:20:50Z \"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/format-time" {
  run_suite_file("format-time.json", [
    {
      desc: "validation of non-string time values",
      schema: "{\"format\":\"time\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "time format",
      schema: "{\"format\":\"time\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid time string is only an annotation by default",
          data: "\"08:30:06 PST\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of time strings",
      schema: "{\"format\":\"time\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        { desc: "a valid time string", data: "\"08:30:06Z\"", valid: true, },
        {
          desc: "invalid time string with extra leading zeros",
          data: "\"008:030:006Z\"",
          valid: false,
        },
        {
          desc: "invalid time string with no leading zero for single digit",
          data: "\"8:3:6Z\"",
          valid: false,
        },
        {
          desc: "hour, minute, second must be two digits",
          data: "\"8:0030:6Z\"",
          valid: false,
        },
        {
          desc: "a valid time string with second fraction",
          data: "\"23:20:50.52Z\"",
          valid: true,
        },
        {
          desc: "a valid time string with precise second fraction",
          data: "\"08:30:06.283185Z\"",
          valid: true,
        },
        {
          desc: "a valid time string with plus offset",
          data: "\"08:30:06+00:20\"",
          valid: true,
        },
        {
          desc: "a valid time string with minus offset",
          data: "\"08:30:06-08:00\"",
          valid: true,
        },
        {
          desc: "time with unknown local offset is valid",
          data: "\"12:34:56-00:00\"",
          valid: true,
        },
        {
          desc: "hour, minute in time-offset must be two digits",
          data: "\"08:30:06-8:000\"",
          valid: false,
        },
        {
          desc: "a valid time string with case-insensitive Z",
          data: "\"08:30:06z\"",
          valid: true,
        },
        {
          desc: "an invalid time string with invalid hour",
          data: "\"24:00:00Z\"",
          valid: false,
        },
        {
          desc: "an invalid time string with invalid minute",
          data: "\"00:60:00Z\"",
          valid: false,
        },
        {
          desc: "an invalid time string with invalid second",
          data: "\"00:00:61Z\"",
          valid: false,
        },
        {
          desc: "an invalid time string with invalid time numoffset hour",
          data: "\"01:02:03+24:00\"",
          valid: false,
        },
        {
          desc: "an invalid time string with invalid time numoffset minute",
          data: "\"01:02:03+00:60\"",
          valid: false,
        },
        {
          desc: "an invalid time string with invalid time with both Z and numoffset",
          data: "\"01:02:03Z+00:30\"",
          valid: false,
        },
        {
          desc: "an invalid offset indicator",
          data: "\"08:30:06 PST\"",
          valid: false,
        },
        {
          desc: "only RFC3339 not all of ISO 8601 are valid",
          data: "\"01:01:01,1111\"",
          valid: false,
        },
        { desc: "no time offset", data: "\"12:00:00\"", valid: false, },
        {
          desc: "no time offset with second fraction",
          data: "\"12:00:00.52\"",
          valid: false,
        },
        {
          desc: "invalid non-ASCII '\u{9E8}' (a Bengali 2)",
          data: "\"1\u{9E8}:00:00Z\"",
          valid: false,
        },
        {
          desc: "offset not starting with plus or minus",
          data: "\"08:30:06#00:20\"",
          valid: false,
        },
        { desc: "contains letters", data: "\"ab:cd:ef\"", valid: false, },
        {
          desc: "an invalid time string in date-time format",
          data: "\"2020-11-28T23:55:45Z\"",
          valid: false,
        },
        {
          desc: "a numeric time-offset requires the colon separator",
          data: "\"08:30:06+0130\"",
          valid: false,
        },
        {
          desc: "a numeric time-offset requires the minutes component",
          data: "\"08:30:06+01\"",
          valid: false,
        },
        {
          desc: "a trailing newline after a valid time",
          data: "\"08:30:06Z\\n\"",
          valid: false,
        },
        {
          desc: "hour 24 is invalid with a numeric time-offset",
          data: "\"24:59:00+01:00\"",
          valid: false,
        },
        {
          desc: "minute 60 is invalid with a numeric time-offset",
          data: "\"23:60:00+00:01\"",
          valid: false,
        },
        {
          desc: "a valid time string with a 15 digit second fraction",
          data: "\"00:59:59.999999999999999Z\"",
          valid: true,
        },
        {
          desc: "a second fraction with no digits",
          data: "\"08:30:06.Z\"",
          valid: false,
        },
        {
          desc: "partial-time requires the seconds component",
          data: "\"12:00Z\"",
          valid: false,
        },
        {
          desc: "a comma decimal separator with a time-offset",
          data: "\"08:30:06,5Z\"",
          valid: false,
        },
        {
          desc: "leading whitespace before a valid time",
          data: "\" 08:30:06Z\"",
          valid: false,
        },
        {
          desc: "trailing whitespace after a valid time",
          data: "\"08:30:06Z \"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/format-duration" {
  run_suite_file("format-duration.json", [
    {
      desc: "validation of non-string duration values",
      schema: "{\"format\":\"duration\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "duration format annotation",
      schema: "{\"format\":\"duration\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid duration string is only an annotation by default",
          data: "\"PT1D\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of duration strings",
      schema: "{\"format\":\"duration\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid duration string",
          data: "\"P4DT12H30M5S\"",
          valid: true,
        },
        { desc: "an invalid duration string", data: "\"PT1D\"", valid: false, },
        { desc: "must start with P", data: "\"4DT12H30M5S\"", valid: false, },
        { desc: "no elements present", data: "\"P\"", valid: false, },
        { desc: "no time elements present", data: "\"P1YT\"", valid: false, },
        {
          desc: "no date or time elements present",
          data: "\"PT\"",
          valid: false,
        },
        { desc: "elements out of order", data: "\"P2D1Y\"", valid: false, },
        { desc: "missing time separator", data: "\"P1D2H\"", valid: false, },
        {
          desc: "time element in the date position",
          data: "\"P2S\"",
          valid: false,
        },
        { desc: "four years duration", data: "\"P4Y\"", valid: true, },
        { desc: "zero time, in seconds", data: "\"PT0S\"", valid: true, },
        { desc: "zero time, in days", data: "\"P0D\"", valid: true, },
        { desc: "one month duration", data: "\"P1M\"", valid: true, },
        { desc: "one minute duration", data: "\"PT1M\"", valid: true, },
        {
          desc: "one and a half days, in hours",
          data: "\"PT36H\"",
          valid: true,
        },
        {
          desc: "one and a half days, in days and hours",
          data: "\"P1DT12H\"",
          valid: true,
        },
        { desc: "two weeks", data: "\"P2W\"", valid: true, },
        {
          desc: "weeks cannot be combined with other units",
          data: "\"P1Y2W\"",
          valid: false,
        },
        {
          desc: "invalid non-ASCII '\u{9E8}' (a Bengali 2)",
          data: "\"P\u{9E8}Y\"",
          valid: false,
        },
        { desc: "element without unit", data: "\"P1\"", valid: false, },
        {
          desc: "all date and time components",
          data: "\"P1Y2M3DT4H5M6S\"",
          valid: true,
        },
        { desc: "date components only", data: "\"P1Y2M3D\"", valid: true, },
        { desc: "time components only", data: "\"PT1H2M3S\"", valid: true, },
        { desc: "month and day", data: "\"P1M2D\"", valid: true, },
        { desc: "hour and minute", data: "\"PT1H30M\"", valid: true, },
        {
          desc: "multi-digit values in all components",
          data: "\"P10Y10M10DT10H10M10S\"",
          valid: true,
        },
        {
          desc: "fractional duration is not allowed by RFC 3339 ABNF",
          data: "\"PT0.5S\"",
          valid: false,
        },
        {
          desc: "leading whitespace is invalid",
          data: "\" P1D\"",
          valid: false,
        },
        {
          desc: "trailing whitespace is invalid",
          data: "\"P1D \"",
          valid: false,
        },
        { desc: "empty string is invalid", data: "\"\"", valid: false, },
        {
          desc: "years and months can appear without days",
          data: "\"P1Y2M\"",
          valid: true,
        },
        {
          desc: "years and days cannot appear without months",
          data: "\"P1Y2D\"",
          valid: false,
        },
        {
          desc: "hours and minutes can appear without seconds",
          data: "\"PT1H2M\"",
          valid: true,
        },
        {
          desc: "hours and seconds cannot appear without minutes",
          data: "\"PT1H2S\"",
          valid: false,
        },
        {
          desc: "minutes and seconds can appear without hour",
          data: "\"PT1M2S\"",
          valid: true,
        },
        {
          desc: "a leading sign is not allowed",
          data: "\"-P1D\"",
          valid: false,
        },
        {
          desc: "a number before the time separator has no unit",
          data: "\"P1D2T3H\"",
          valid: false,
        },
        {
          desc: "exponent notation is not allowed in a component",
          data: "\"P1e2D\"",
          valid: false,
        },
        {
          desc: "a trailing newline is invalid",
          data: "\"P1D\\n\"",
          valid: false,
        },
        {
          desc: "weeks cannot be combined with a time component",
          data: "\"P1WT1H\"",
          valid: false,
        },
        {
          desc: "weeks cannot be combined with a zero-valued component",
          data: "\"P0Y1W\"",
          valid: false,
        },
        {
          desc: "a leading zero in a component is valid",
          data: "\"P01D\"",
          valid: true,
        },
        {
          desc: "a component with many digits is valid",
          data: "\"P999999999999999999999999999999999999999999999999999999999999999999999999999999D\"",
          valid: true,
        },
        {
          desc: "a comma as the decimal separator is invalid",
          data: "\"PT0,5S\"",
          valid: false,
        },
        {
          desc: "a sign inside a component is invalid",
          data: "\"P-1D\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/format-email" {
  run_suite_file("format-email.json", [
    {
      desc: "validation of non-string email values",
      schema: "{\"format\":\"email\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "email format annotation",
      schema: "{\"format\":\"email\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid email string is only an annotation by default",
          data: "\"2962\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of e-mail addresses",
      schema: "{\"format\":\"email\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid e-mail address",
          data: "\"joe.bloggs@example.com\"",
          valid: true,
        },
        { desc: "an invalid e-mail address", data: "\"2962\"", valid: false, },
        {
          desc: "tilde in local part is valid",
          data: "\"te~st@example.com\"",
          valid: true,
        },
        {
          desc: "tilde before local part is valid",
          data: "\"~test@example.com\"",
          valid: true,
        },
        {
          desc: "tilde after local part is valid",
          data: "\"test~@example.com\"",
          valid: true,
        },
        {
          desc: "a quoted string with a space in the local part is valid",
          data: "\"\\\"joe bloggs\\\"@example.com\"",
          valid: true,
        },
        {
          desc: "a quoted string with a double dot in the local part is valid",
          data: "\"\\\"joe..bloggs\\\"@example.com\"",
          valid: true,
        },
        {
          desc: "a quoted string with a @ in the local part is valid",
          data: "\"\\\"joe@bloggs\\\"@example.com\"",
          valid: true,
        },
        {
          desc: "an IPv4-address-literal after the @ is valid",
          data: "\"joe.bloggs@[127.0.0.1]\"",
          valid: true,
        },
        {
          desc: "an IPv6-address-literal after the @ is valid",
          data: "\"joe.bloggs@[IPv6:::1]\"",
          valid: true,
        },
        {
          desc: "dot before local part is not valid",
          data: "\".test@example.com\"",
          valid: false,
        },
        {
          desc: "dot after local part is not valid",
          data: "\"test.@example.com\"",
          valid: false,
        },
        {
          desc: "two separated dots inside local part are valid",
          data: "\"te.s.t@example.com\"",
          valid: true,
        },
        {
          desc: "two subsequent dots inside local part are not valid",
          data: "\"te..st@example.com\"",
          valid: false,
        },
        {
          desc: "two email addresses is not valid",
          data: "\"user1@oceania.org, user2@oceania.org\"",
          valid: false,
        },
        {
          desc: "full \"From\" header is invalid",
          data: "\"\\\"Winston Smith\\\" <winston.smith@recdep.minitrue> (Records Department)\"",
          valid: false,
        },
        {
          desc: "local part is required",
          data: "\"@example.com\"",
          valid: false,
        },
        { desc: "domain is required", data: "\"joe.bloggs@\"", valid: false, },
        {
          desc: "unquoted space in local part is invalid",
          data: "\"joe bloggs@example.com\"",
          valid: false,
        },
        {
          desc: "a domain that looks like an IPv4 address without brackets is valid",
          data: "\"test@255.255.255.255\"",
          valid: true,
        },
        {
          desc: "an empty quoted string in the local part is valid",
          data: "\"\\\"\\\"@iana.org\"",
          valid: true,
        },
        {
          desc: "a quoted string containing only a space in the local part is valid",
          data: "\"\\\" \\\"@iana.org\"",
          valid: true,
        },
        {
          desc: "consecutive hyphens inside a domain label are valid",
          data: "\"test@c--n.com\"",
          valid: true,
        },
        {
          desc: "a domain label starting with a digit is valid",
          data: "\"test@123.com\"",
          valid: true,
        },
        {
          desc: "a non-ASCII character in the local part is not valid",
          data: "\"a\\u00e9@iana.org\"",
          valid: false,
        },
        {
          desc: "a non-ASCII character in the domain is not valid",
          data: "\"a@\\u00e9.org\"",
          valid: false,
        },
        {
          desc: "a fullwidth commercial at is not a valid separator",
          data: "\"a\\uff20iana.org\"",
          valid: false,
        },
        {
          desc: "a non-ASCII character in a quoted pair is not valid",
          data: "\"\\\"test\\\\\\u00a9\\\"@iana.org\"",
          valid: false,
        },
        {
          desc: "a trailing line feed is not valid",
          data: "\"test@iana.org\\n\"",
          valid: false,
        },
        {
          desc: "a trailing carriage return is not valid",
          data: "\"test@iana.org\\r\"",
          valid: false,
        },
        {
          desc: "a tab in the local part is not valid",
          data: "\"a\\tb@iana.org\"",
          valid: false,
        },
        {
          desc: "a delete character in the local part is not valid",
          data: "\"\\u007f@iana.org\"",
          valid: false,
        },
        {
          desc: "a quoted string with no special characters in the local part is valid",
          data: "\"\\\"test\\\"@iana.org\"",
          valid: true,
        },
        {
          desc: "a quoted pair in the local part is valid",
          data: "\"\\\"\\\\a\\\"@iana.org\"",
          valid: true,
        },
        {
          desc: "an escaped double quote in the local part is valid",
          data: "\"\\\"\\\\\\\"\\\"@iana.org\"",
          valid: true,
        },
        {
          desc: "an escaped backslash in the local part is valid",
          data: "\"\\\"\\\\\\\\\\\"@iana.org\"",
          valid: true,
        },
        {
          desc: "an unescaped double quote in an unquoted local part is not valid",
          data: "\"test\\\"@iana.org\"",
          valid: false,
        },
        {
          desc: "text after the closing double quote in the local part is not valid",
          data: "\"\\\"test\\\"test@iana.org\"",
          valid: false,
        },
        {
          desc: "an unclosed double quote in the local part is not valid",
          data: "\"\\\"test@iana.org\"",
          valid: false,
        },
        {
          desc: "two unquoted @ signs are not valid",
          data: "\"a@b@c.org\"",
          valid: false,
        },
        {
          desc: "a backslash-escaped @ in an unquoted local part is not valid",
          data: "\"test\\\\@test@iana.org\"",
          valid: false,
        },
        {
          desc: "an address literal in the local part position is not valid",
          data: "\"[1.2.3.4]@iana.org\"",
          valid: false,
        },
        { desc: "an empty string is not valid", data: "\"\"", valid: false, },
        {
          desc: "a domain starting with a dot is not valid",
          data: "\"test@.iana.org\"",
          valid: false,
        },
        {
          desc: "a domain ending with a dot is not valid",
          data: "\"test@iana.org.\"",
          valid: false,
        },
        {
          desc: "two subsequent dots inside the domain are not valid",
          data: "\"test@iana..com\"",
          valid: false,
        },
        {
          desc: "a single-label domain is valid",
          data: "\"test@io\"",
          valid: true,
        },
        {
          desc: "an unclosed address literal is not valid",
          data: "\"test@[1.2.3.4\"",
          valid: false,
        },
        {
          desc: "a domain label before the opening bracket is not valid",
          data: "\"test@a[255.255.255.255]\"",
          valid: false,
        },
        {
          desc: "a lowercase IPv6 tag in an address literal is valid",
          data: "\"a@[ipv6:::1]\"",
          valid: true,
        },
        {
          desc: "a comma in an unquoted local part is not valid",
          data: "\"a,b@iana.org\"",
          valid: false,
        },
        {
          desc: "a semicolon in an unquoted local part is not valid",
          data: "\"a;b@iana.org\"",
          valid: false,
        },
        {
          desc: "a colon in an unquoted local part is not valid",
          data: "\"a:b@iana.org\"",
          valid: false,
        },
      ],
    },
    {
      desc: "validation of e-mail addresses against the RFC 5321 Mailbox rule",
      schema: "{\"format\":\"email\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a parenthesis in an unquoted local part is not valid",
          data: "\"test(comment)@iana.org\"",
          valid: false,
        },
        {
          desc: "a parenthesis in the domain is not valid",
          data: "\"a@b(c).org\"",
          valid: false,
        },
        {
          desc: "bracketed content that is not an address is not valid",
          data: "\"test@[RFC-5322-domain-literal]\"",
          valid: false,
        },
        {
          desc: "empty brackets after the @ are not valid",
          data: "\"a@[]\"",
          valid: false,
        },
        {
          desc: "an IPv4-address-literal with three octets is not valid",
          data: "\"a@[1.2.3]\"",
          valid: false,
        },
        {
          desc: "an IPv4-address-literal with five octets is not valid",
          data: "\"a@[1.2.3.4.5]\"",
          valid: false,
        },
        {
          desc: "an invalid IPv4-address-literal",
          data: "\"joe.bloggs@[127.0.0.300]\"",
          valid: false,
        },
        {
          desc: "a domain label starting with a hyphen is not valid",
          data: "\"test@-iana.org\"",
          valid: false,
        },
        {
          desc: "a domain label ending with a hyphen is not valid",
          data: "\"test@iana-.com\"",
          valid: false,
        },
        {
          desc: "an invalid domain",
          data: "\"joe.bloggs@invalid=domain.com\"",
          valid: false,
        },
        {
          desc: "a leading space is not valid",
          data: "\" a@iana.org\"",
          valid: false,
        },
        {
          desc: "a trailing space is not valid",
          data: "\"a@iana.org \"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/format-hostname" {
  run_suite_file("format-hostname.json", [
    {
      desc: "validation of non-string hostname values",
      schema: "{\"format\":\"hostname\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "hostname format annotation",
      schema: "{\"format\":\"hostname\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid hostname string is only an annotation by default",
          data: "\"-a-host-name-that-starts-with--\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of host names",
      schema: "{\"format\":\"hostname\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        { desc: "a valid host name", data: "\"www.example.com\"", valid: true, },
        { desc: "single label", data: "\"hostname\"", valid: true, },
        { desc: "single label with digits", data: "\"h0stn4me\"", valid: true, },
        {
          desc: "single label starting with digit",
          data: "\"1host\"",
          valid: true,
        },
        {
          desc: "single label ending with digit",
          data: "\"hostnam3\"",
          valid: true,
        },
        { desc: "empty string", data: "\"\"", valid: false, },
        { desc: "single dot", data: "\".\"", valid: false, },
        { desc: "leading dot", data: "\".example\"", valid: false, },
        { desc: "trailing dot", data: "\"example.\"", valid: false, },
        {
          desc: "IDN label separator",
          data: "\"example\\uff0ecom\"",
          valid: false,
        },
        {
          desc: "single label with hyphen",
          data: "\"host-name\"",
          valid: true,
        },
        { desc: "starts with hyphen", data: "\"-hostname\"", valid: false, },
        { desc: "ends with hyphen", data: "\"hostname-\"", valid: false, },
        { desc: "contains underscore", data: "\"host_name\"", valid: false, },
        {
          desc: "exceeds maximum overall length (256)",
          data: "\"abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijk.abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijk.abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijk.abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijk.com\"",
          valid: false,
        },
        {
          desc: "maximum label length (63)",
          data: "\"abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijk.com\"",
          valid: true,
        },
        {
          desc: "exceeds maximum label length (63)",
          data: "\"abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijkl.com\"",
          valid: false,
        },
        {
          desc: "trailing newline is invalid",
          data: "\"example.com\\n\"",
          valid: false,
        },
        {
          desc: "leading space is invalid",
          data: "\" example.com\"",
          valid: false,
        },
        {
          desc: "space inside a label is invalid",
          data: "\"ex ample.com\"",
          valid: false,
        },
        {
          desc: "invalid non-ASCII KELVIN SIGN (U+212A)",
          data: "\"\\u212Aelvin.example.com\"",
          valid: false,
        },
        {
          desc: "consecutive hyphens inside a label",
          data: "\"a--b.com\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of A-label (punycode) host names",
      schema: "{\"format\":\"hostname\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        { desc: "invalid Punycode", data: "\"xn--X\"", valid: false, },
        {
          desc: "a valid host name (example.test in Hangul)",
          data: "\"xn--9n2bp8q.xn--9t4b11yi5a\"",
          valid: true,
        },
        {
          desc: "contains illegal char U+302E Hangul single dot tone mark",
          data: "\"xn--07jt112bpxg.xn--9t4b11yi5a\"",
          valid: false,
        },
        {
          desc: "Begins with a Spacing Combining Mark",
          data: "\"xn--hello-txk\"",
          valid: false,
        },
        {
          desc: "Begins with a Nonspacing Mark",
          data: "\"xn--hello-zed\"",
          valid: false,
        },
        {
          desc: "Begins with an Enclosing Mark",
          data: "\"xn--hello-6bf\"",
          valid: false,
        },
        {
          desc: "Exceptions that are PVALID, left-to-right chars",
          data: "\"xn--zca29lwxobi7a\"",
          valid: true,
        },
        {
          desc: "Exceptions that are PVALID, right-to-left chars",
          data: "\"xn--qmbc\"",
          valid: true,
        },
        {
          desc: "Exceptions that are DISALLOWED, right-to-left chars",
          data: "\"xn--chb89f\"",
          valid: false,
        },
        {
          desc: "Exceptions that are DISALLOWED, left-to-right chars",
          data: "\"xn--07jceefgh4c\"",
          valid: false,
        },
        {
          desc: "MIDDLE DOT with no preceding 'l'",
          data: "\"xn--al-0ea\"",
          valid: false,
        },
        {
          desc: "MIDDLE DOT with nothing preceding",
          data: "\"xn--l-fda\"",
          valid: false,
        },
        {
          desc: "MIDDLE DOT with no following 'l'",
          data: "\"xn--la-0ea\"",
          valid: false,
        },
        {
          desc: "MIDDLE DOT with nothing following",
          data: "\"xn--l-gda\"",
          valid: false,
        },
        {
          desc: "MIDDLE DOT with surrounding 'l's",
          data: "\"xn--ll-0ea\"",
          valid: true,
        },
        {
          desc: "Greek KERAIA not followed by Greek",
          data: "\"xn--S-jib3p\"",
          valid: false,
        },
        {
          desc: "Greek KERAIA not followed by anything",
          data: "\"xn--wva3j\"",
          valid: false,
        },
        {
          desc: "Greek KERAIA followed by Greek",
          data: "\"xn--wva3je\"",
          valid: true,
        },
        {
          desc: "Hebrew GERESH not preceded by Hebrew",
          data: "\"xn--A-2hc5h\"",
          valid: false,
        },
        {
          desc: "Hebrew GERESH not preceded by anything",
          data: "\"xn--5db1e\"",
          valid: false,
        },
        {
          desc: "Hebrew GERESH preceded by Hebrew",
          data: "\"xn--4dbc5h\"",
          valid: true,
        },
        {
          desc: "Hebrew GERSHAYIM not preceded by Hebrew",
          data: "\"xn--A-2hc8h\"",
          valid: false,
        },
        {
          desc: "Hebrew GERSHAYIM not preceded by anything",
          data: "\"xn--5db3e\"",
          valid: false,
        },
        {
          desc: "Hebrew GERSHAYIM preceded by Hebrew",
          data: "\"xn--4dbc8h\"",
          valid: true,
        },
        {
          desc: "KATAKANA MIDDLE DOT with no Hiragana, Katakana, or Han",
          data: "\"xn--defabc-k64e\"",
          valid: false,
        },
        {
          desc: "KATAKANA MIDDLE DOT with no other characters",
          data: "\"xn--vek\"",
          valid: false,
        },
        {
          desc: "KATAKANA MIDDLE DOT with Hiragana",
          data: "\"xn--k8j5u\"",
          valid: true,
        },
        {
          desc: "KATAKANA MIDDLE DOT with Katakana",
          data: "\"xn--bck0j\"",
          valid: true,
        },
        {
          desc: "KATAKANA MIDDLE DOT with Han",
          data: "\"xn--vek778f\"",
          valid: true,
        },
        {
          desc: "Arabic-Indic digits mixed with Extended Arabic-Indic digits",
          data: "\"xn--ngb6iyr\"",
          valid: false,
        },
        {
          desc: "Arabic-Indic digits not mixed with Extended Arabic-Indic digits",
          data: "\"xn--ngba1o\"",
          valid: true,
        },
        {
          desc: "Extended Arabic-Indic digits not mixed with Arabic-Indic digits",
          data: "\"xn--0-gyc\"",
          valid: true,
        },
        {
          desc: "ZERO WIDTH JOINER not preceded by Virama",
          data: "\"xn--11b2er09f\"",
          valid: false,
        },
        {
          desc: "ZERO WIDTH JOINER not preceded by anything",
          data: "\"xn--02b508i\"",
          valid: false,
        },
        {
          desc: "ZERO WIDTH JOINER preceded by Virama",
          data: "\"xn--11b2ezcw70k\"",
          valid: true,
        },
        {
          desc: "ZERO WIDTH NON-JOINER preceded by Virama",
          data: "\"xn--11b2ezcs70k\"",
          valid: true,
        },
        {
          desc: "ZERO WIDTH NON-JOINER not preceded by Virama but matches regexp",
          data: "\"xn--ngba5hb2804a\"",
          valid: true,
        },
        {
          desc: "contains \"--\" in the 3rd and 4th position",
          data: "\"XN--aa---o47jg78q\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/format-ipv4" {
  run_suite_file("format-ipv4.json", [
    {
      desc: "validation of non-string IP addresses",
      schema: "{\"format\":\"ipv4\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "ipv4 format annotation",
      schema: "{\"format\":\"ipv4\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid ipv4 string is only an annotation by default",
          data: "\"127.0.0.0.1\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of IP addresses",
      schema: "{\"format\":\"ipv4\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        { desc: "a valid IP address", data: "\"192.168.0.1\"", valid: true, },
        {
          desc: "an IP address with too many components",
          data: "\"127.0.0.0.1\"",
          valid: false,
        },
        {
          desc: "an IP address with out-of-range values",
          data: "\"256.256.256.256\"",
          valid: false,
        },
        {
          desc: "an IP address without 4 components",
          data: "\"127.0\"",
          valid: false,
        },
        {
          desc: "a 2-part address resolving to a routable IP (inet_aton shorthand)",
          data: "\"127.1\"",
          valid: false,
        },
        {
          desc: "a 3-part address resolving to a routable IP (inet_aton shorthand)",
          data: "\"127.0.1\"",
          valid: false,
        },
        {
          desc: "an IP address as an integer",
          data: "\"0x7f000001\"",
          valid: false,
        },
        {
          desc: "an IP address as an integer (decimal)",
          data: "\"2130706433\"",
          valid: false,
        },
        {
          desc: "invalid non-ASCII '\u{9E8}' (a Bengali 2)",
          data: "\"1\u{9E8}7.0.0.1\"",
          valid: false,
        },
        {
          desc: "invalid fullwidth digits (non-ASCII)",
          data: "\"\u{FF11}\u{FF19}\u{FF12}.\u{FF11}\u{FF16}\u{FF18}.\u{FF11}.\u{FF11}\"",
          valid: false,
        },
        {
          desc: "invalid mathematical bold digits (non-ASCII)",
          data: "\"\u{1D7CF}\u{1D7D7}\u{1D7D0}.\u{1D7CF}\u{1D7D4}\u{1D7D6}.\u{1D7CF}.\u{1D7CF}\"",
          valid: false,
        },
        {
          desc: "netmask is not a part of ipv4 address",
          data: "\"192.168.1.0/24\"",
          valid: false,
        },
        {
          desc: "leading whitespace is invalid",
          data: "\" 192.168.0.1\"",
          valid: false,
        },
        {
          desc: "trailing whitespace is invalid",
          data: "\"192.168.0.1 \"",
          valid: false,
        },
        {
          desc: "trailing newline is invalid",
          data: "\"192.168.0.1\\n\"",
          valid: false,
        },
        {
          desc: "hexadecimal notation is invalid",
          data: "\"0x7f.0.0.1\"",
          valid: false,
        },
        {
          desc: "octal notation explicit is invalid",
          data: "\"0o10.0.0.1\"",
          valid: false,
        },
        {
          desc: "empty part (double dot) is invalid",
          data: "\"192.168..1\"",
          valid: false,
        },
        {
          desc: "leading dot is invalid",
          data: "\".192.168.0.1\"",
          valid: false,
        },
        {
          desc: "trailing dot is invalid",
          data: "\"192.168.0.1.\"",
          valid: false,
        },
        {
          desc: "minimum valid IPv4 address",
          data: "\"0.0.0.0\"",
          valid: true,
        },
        {
          desc: "maximum valid IPv4 address",
          data: "\"255.255.255.255\"",
          valid: true,
        },
        {
          desc: "valid IPv4 with an octet in the 200 to 249 range",
          data: "\"200.0.0.0\"",
          valid: true,
        },
        {
          desc: "valid IPv4 with two-digit octets",
          data: "\"10.20.30.40\"",
          valid: true,
        },
        { desc: "empty string is invalid", data: "\"\"", valid: false, },
        { desc: "plus sign is invalid", data: "\"+1.2.3.4\"", valid: false, },
        {
          desc: "negative sign is invalid",
          data: "\"-1.2.3.4\"",
          valid: false,
        },
        {
          desc: "exponential notation is invalid",
          data: "\"1e2.0.0.1\"",
          valid: false,
        },
        {
          desc: "alpha characters are invalid",
          data: "\"192.168.a.1\"",
          valid: false,
        },
        {
          desc: "internal whitespace is invalid",
          data: "\"192. 168.0.1\"",
          valid: false,
        },
        {
          desc: "tab character is invalid",
          data: "\"192.168.0.1\\t\"",
          valid: false,
        },
        {
          desc: "additional content after an embedded NUL byte",
          data: "\"192.168.0.1\\u0000.evil.com\"",
          valid: false,
        },
        {
          desc: "with port number is invalid",
          data: "\"192.168.0.1:80\"",
          valid: false,
        },
        {
          desc: "an IPv4-mapped IPv6 address is invalid",
          data: "\"::ffff:192.168.0.1\"",
          valid: false,
        },
        {
          desc: "single octet out of range in last position",
          data: "\"192.168.0.256\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/format-ipv6" {
  run_suite_file("format-ipv6.json", [
    {
      desc: "validation of non-string ipv6 values",
      schema: "{\"format\":\"ipv6\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "ipv6 format",
      schema: "{\"format\":\"ipv6\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid ipv6 string is only an annotation by default",
          data: "\"12345::\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of IPv6 addresses",
      schema: "{\"format\":\"ipv6\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        { desc: "a valid IPv6 address", data: "\"::1\"", valid: true, },
        {
          desc: "an IPv6 address with out-of-range values",
          data: "\"12345::\"",
          valid: false,
        },
        {
          desc: "trailing 4 hex symbols is valid",
          data: "\"::abef\"",
          valid: true,
        },
        {
          desc: "trailing 5 hex symbols is invalid",
          data: "\"::abcef\"",
          valid: false,
        },
        {
          desc: "an IPv6 address with too many components",
          data: "\"1:1:1:1:1:1:1:1:1:1:1:1:1:1:1:1\"",
          valid: false,
        },
        {
          desc: "an IPv6 address containing illegal characters",
          data: "\"::laptop\"",
          valid: false,
        },
        { desc: "no digits is valid", data: "\"::\"", valid: true, },
        { desc: "leading colons is valid", data: "\"::42:ff:1\"", valid: true, },
        { desc: "trailing colons is valid", data: "\"d6::\"", valid: true, },
        {
          desc: "missing leading octet is invalid",
          data: "\":2:3:4:5:6:7:8\"",
          valid: false,
        },
        {
          desc: "missing trailing octet is invalid",
          data: "\"1:2:3:4:5:6:7:\"",
          valid: false,
        },
        {
          desc: "missing leading octet with omitted octets later",
          data: "\":2:3:4::8\"",
          valid: false,
        },
        {
          desc: "single set of double colons in the middle is valid",
          data: "\"1:d6::42\"",
          valid: true,
        },
        {
          desc: "two sets of double colons is invalid",
          data: "\"1::d6::42\"",
          valid: false,
        },
        {
          desc: "mixed format with the ipv4 section as decimal octets",
          data: "\"1::d6:192.168.0.1\"",
          valid: true,
        },
        {
          desc: "mixed format with double colons between the sections",
          data: "\"1:2::192.168.0.1\"",
          valid: true,
        },
        {
          desc: "mixed format with ipv4 section with octet out of range",
          data: "\"1::2:192.168.256.1\"",
          valid: false,
        },
        {
          desc: "mixed format with ipv4 section with a hex octet",
          data: "\"1::2:192.168.ff.1\"",
          valid: false,
        },
        {
          desc: "mixed format with leading double colons (ipv4-mapped ipv6 address)",
          data: "\"::ffff:192.168.0.1\"",
          valid: true,
        },
        {
          desc: "triple colons is invalid",
          data: "\"1:2:3:4:5:::8\"",
          valid: false,
        },
        { desc: "8 octets", data: "\"1:2:3:4:5:6:7:8\"", valid: true, },
        {
          desc: "insufficient octets without double colons",
          data: "\"1:2:3:4:5:6:7\"",
          valid: false,
        },
        { desc: "no colons is invalid", data: "\"1\"", valid: false, },
        { desc: "ipv4 is not ipv6", data: "\"127.0.0.1\"", valid: false, },
        {
          desc: "ipv4 segment must have 4 octets",
          data: "\"1:2:3:4:1.2.3\"",
          valid: false,
        },
        {
          desc: "leading whitespace is invalid",
          data: "\"  ::1\"",
          valid: false,
        },
        {
          desc: "trailing whitespace is invalid",
          data: "\"::1  \"",
          valid: false,
        },
        {
          desc: "netmask is not a part of ipv6 address",
          data: "\"fe80::/64\"",
          valid: false,
        },
        {
          desc: "zone id is not a part of ipv6 address",
          data: "\"fe80::a%eth1\"",
          valid: false,
        },
        {
          desc: "a long valid ipv6",
          data: "\"1000:1000:1000:1000:1000:1000:255.255.255.255\"",
          valid: true,
        },
        {
          desc: "a long invalid ipv6, below length limit, first",
          data: "\"100:100:100:100:100:100:255.255.255.255.255\"",
          valid: false,
        },
        {
          desc: "a long invalid ipv6, below length limit, second",
          data: "\"100:100:100:100:100:100:100:255.255.255.255\"",
          valid: false,
        },
        {
          desc: "invalid non-ASCII '\u{9EA}' (a Bengali 4)",
          data: "\"1:2:3:4:5:6:7:\u{9EA}\"",
          valid: false,
        },
        {
          desc: "invalid non-ASCII '\u{9EA}' (a Bengali 4) in the IPv4 portion",
          data: "\"1:2::192.16\u{9EA}.0.1\"",
          valid: false,
        },
        {
          desc: "a bracketed address is invalid",
          data: "\"[::1]\"",
          valid: false,
        },
        {
          desc: "a leading zero in the last IPv4 octet is invalid",
          data: "\"::ffff:192.168.0.01\"",
          valid: false,
        },
        {
          desc: "uppercase hex digits are valid",
          data: "\"2001:DB8::1\"",
          valid: true,
        },
        {
          desc: "leading zeros in every group are valid",
          data: "\"2001:0db8:0000:0000:0000:0000:0000:0001\"",
          valid: true,
        },
        {
          desc: "two groups before '::' and four groups after is valid",
          data: "\"1:2::3:4:5:6\"",
          valid: true,
        },
        {
          desc: "eight groups alongside '::' is invalid",
          data: "\"1:2:3:4:5:6:7:8::\"",
          valid: false,
        },
        {
          desc: "trailing newline is invalid",
          data: "\"::1\\n\"",
          valid: false,
        },
        {
          desc: "an out-of-range first octet in the embedded IPv4 is invalid",
          data: "\"::ffff:256.1.1.1\"",
          valid: false,
        },
        {
          desc: "one group before '::' and five groups after is valid",
          data: "\"1::2:3:4:5:6\"",
          valid: true,
        },
        {
          desc: "'::' followed by six groups is valid",
          data: "\"::1:2:3:4:5:6\"",
          valid: true,
        },
        {
          desc: "leading '::' before five groups and an embedded IPv4 is valid",
          data: "\"::1:2:3:4:5:1.2.3.4\"",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/format-uuid" {
  run_suite_file("format-uuid.json", [
    {
      desc: "validation of non-string uuid values",
      schema: "{\"format\":\"uuid\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "uuid format annotation",
      schema: "{\"format\":\"uuid\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid uuid string is only an annotation by default",
          data: "\"2eb8aa08-aa98-11ea-b4aa-73b441d1638\"",
          valid: true,
        },
      ],
    },
    {
      desc: "uuid format",
      schema: "{\"format\":\"uuid\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "all upper-case",
          data: "\"2EB8AA08-AA98-11EA-B4AA-73B441D16380\"",
          valid: true,
        },
        {
          desc: "all lower-case",
          data: "\"2eb8aa08-aa98-11ea-b4aa-73b441d16380\"",
          valid: true,
        },
        {
          desc: "mixed case",
          data: "\"2eb8aa08-AA98-11ea-B4Aa-73B441D16380\"",
          valid: true,
        },
        {
          desc: "all zeroes is valid",
          data: "\"00000000-0000-0000-0000-000000000000\"",
          valid: true,
        },
        {
          desc: "wrong length",
          data: "\"2eb8aa08-aa98-11ea-b4aa-73b441d1638\"",
          valid: false,
        },
        {
          desc: "missing section",
          data: "\"2eb8aa08-aa98-11ea-73b441d16380\"",
          valid: false,
        },
        {
          desc: "bad characters (not hex)",
          data: "\"2eb8aa08-aa98-11ea-b4ga-73b441d16380\"",
          valid: false,
        },
        {
          desc: "no dashes",
          data: "\"2eb8aa08aa9811eab4aa73b441d16380\"",
          valid: false,
        },
        {
          desc: "too few dashes",
          data: "\"2eb8aa08aa98-11ea-b4aa73b441d16380\"",
          valid: false,
        },
        {
          desc: "too many dashes",
          data: "\"2eb8-aa08-aa98-11ea-b4aa73b44-1d16380\"",
          valid: false,
        },
        {
          desc: "dashes in the wrong spot",
          data: "\"2eb8aa08aa9811eab4aa73b441d16380----\"",
          valid: false,
        },
        {
          desc: "shifted dashes",
          data: "\"2eb8aa0-8aa98-11e-ab4aa7-3b441d16380\"",
          valid: false,
        },
        {
          desc: "valid version 4",
          data: "\"98d80576-482e-427f-8434-7f86890ab222\"",
          valid: true,
        },
        {
          desc: "valid version 5",
          data: "\"99c17cbb-656f-564a-940f-1a4568f03487\"",
          valid: true,
        },
        {
          desc: "hypothetical version 6",
          data: "\"99c17cbb-656f-664a-940f-1a4568f03487\"",
          valid: true,
        },
        {
          desc: "hypothetical version 15",
          data: "\"99c17cbb-656f-f64a-940f-1a4568f03487\"",
          valid: true,
        },
        {
          desc: "URN prefixed UUID is invalid",
          data: "\"urn:uuid:2eb8aa08-aa98-11ea-b4aa-73b441d16380\"",
          valid: false,
        },
        {
          desc: "a UUID wrapped in curly braces is invalid",
          data: "\"{2eb8aa08-aa98-11ea-b4aa-73b441d16380}\"",
          valid: false,
        },
        {
          desc: "trailing hyphen after a complete UUID is invalid",
          data: "\"2eb8aa08-aa98-11ea-b4aa-73b441d16380-\"",
          valid: false,
        },
        {
          desc: "non-ASCII digit '\u{9E8}' (a Bengali 2) is invalid",
          data: "\"\u{9E8}eb8aa08-aa98-11ea-b4aa-73b441d16380\"",
          valid: false,
        },
        {
          desc: "an underscore in place of a hex digit is invalid",
          data: "\"2eb8aa08-aa98-11ea-b4aa-73b441d1_380\"",
          valid: false,
        },
        {
          desc: "a trailing newline after a complete UUID is invalid",
          data: "\"2eb8aa08-aa98-11ea-b4aa-73b441d16380\\n\"",
          valid: false,
        },
        {
          desc: "a variant nibble not defined by RFC 4122 is valid",
          data: "\"2eb8aa08-aa98-11ea-f4aa-73b441d16380\"",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/format-uri" {
  run_suite_file("format-uri.json", [
    {
      desc: "validation of non-string uri values",
      schema: "{\"format\":\"uri\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "uri format annotation",
      schema: "{\"format\":\"uri\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid uri string is only an annotation by default",
          data: "\"//foo.bar/?baz=qux#quux\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of URIs",
      schema: "{\"format\":\"uri\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid URL with anchor tag",
          data: "\"http://foo.bar/?baz=qux#quux\"",
          valid: true,
        },
        {
          desc: "a valid URL with anchor tag and parentheses",
          data: "\"http://foo.com/blah_(wikipedia)_blah#cite-1\"",
          valid: true,
        },
        {
          desc: "a valid URL with URL-encoded stuff",
          data: "\"http://foo.bar/?q=Test%20URL-encoded%20stuff\"",
          valid: true,
        },
        {
          desc: "a valid puny-coded URL ",
          data: "\"http://xn--nw2a.xn--j6w193g/\"",
          valid: true,
        },
        {
          desc: "a valid URL with many special characters",
          data: "\"http://-.~_!$&'()*+,;=:%40:80%2f::::::@example.com\"",
          valid: true,
        },
        {
          desc: "a valid URL based on IPv4",
          data: "\"http://223.255.255.254\"",
          valid: true,
        },
        {
          desc: "a valid URL with ftp scheme",
          data: "\"ftp://ftp.is.co.za/rfc/rfc1808.txt\"",
          valid: true,
        },
        {
          desc: "a valid URL for a simple text file",
          data: "\"http://www.ietf.org/rfc/rfc2396.txt\"",
          valid: true,
        },
        {
          desc: "a valid URL",
          data: "\"ldap://[2001:db8::7]/c=GB?objectClass?one\"",
          valid: true,
        },
        {
          desc: "a valid mailto URI",
          data: "\"mailto:John.Doe@example.com\"",
          valid: true,
        },
        {
          desc: "a valid newsgroup URI",
          data: "\"news:comp.infosystems.www.servers.unix\"",
          valid: true,
        },
        {
          desc: "a valid tel URI",
          data: "\"tel:+1-816-555-1212\"",
          valid: true,
        },
        {
          desc: "a valid URN",
          data: "\"urn:oasis:names:specification:docbook:dtd:xml:4.1.2\"",
          valid: true,
        },
        {
          desc: "an invalid protocol-relative URI Reference",
          data: "\"//foo.bar/?baz=qux#quux\"",
          valid: false,
        },
        {
          desc: "an invalid relative URI Reference",
          data: "\"/abc\"",
          valid: false,
        },
        {
          desc: "an invalid URI",
          data: "\"\\\\\\\\WINDOWS\\\\fileshare\"",
          valid: false,
        },
        {
          desc: "an invalid URI though valid URI reference",
          data: "\"abc\"",
          valid: false,
        },
        {
          desc: "an invalid URI with spaces",
          data: "\"http:// shouldfail.com\"",
          valid: false,
        },
        {
          desc: "an invalid URI with spaces and missing scheme",
          data: "\":// should fail\"",
          valid: false,
        },
        {
          desc: "an invalid URI with comma in scheme",
          data: "\"bar,baz:foo\"",
          valid: false,
        },
        {
          desc: "invalid userinfo",
          data: "\"https://[@example.org/test.txt\"",
          valid: false,
        },
        {
          desc: "unescaped non US-ASCII characters",
          data: "\"https://example.org/foobar\u{AE}.txt\"",
          valid: false,
        },
        {
          desc: "invalid backslash character",
          data: "\"https://example.org/foobar\\\\.txt\"",
          valid: false,
        },
        {
          desc: "invalid \" character",
          data: "\"https://example.org/foobar\\\".txt\"",
          valid: false,
        },
        {
          desc: "invalid <> characters",
          data: "\"https://example.org/foobar<>.txt\"",
          valid: false,
        },
        {
          desc: "invalid {} characters",
          data: "\"https://example.org/foobar{}.txt\"",
          valid: false,
        },
        {
          desc: "invalid ^ character",
          data: "\"https://example.org/foobar^.txt\"",
          valid: false,
        },
        {
          desc: "invalid ` character",
          data: "\"https://example.org/foobar`.txt\"",
          valid: false,
        },
        {
          desc: "invalid SPACE character",
          data: "\"https://example.org/foo bar.txt\"",
          valid: false,
        },
        {
          desc: "invalid | character",
          data: "\"https://example.org/foobar|.txt\"",
          valid: false,
        },
        {
          desc: "URI with leading-zero IPv4 is structurally valid as a reg-name",
          data: "\"http://087.10.0.1/\"",
          valid: true,
        },
        {
          desc: "URI with out-of-bounds IPv4 is structurally valid as a reg-name",
          data: "\"http://999.999.999.999/\"",
          valid: true,
        },
        {
          desc: "invalid percent-encoding with non-hex digits",
          data: "\"http://example.com/%6G\"",
          valid: false,
        },
        {
          desc: "incomplete percent-encoding triplet",
          data: "\"http://example.com/%A\"",
          valid: false,
        },
        {
          desc: "lone percent sign is invalid",
          data: "\"http://example.com/%\"",
          valid: false,
        },
        {
          desc: "scheme must start with a letter",
          data: "\"1http://example.com\"",
          valid: false,
        },
        {
          desc: "invalid character in scheme",
          data: "\"ht_tp://example.com\"",
          valid: false,
        },
        {
          desc: "non-numeric port is invalid",
          data: "\"http://example.com:abc/path\"",
          valid: false,
        },
        {
          desc: "leading zero in an embedded IPv4 address is invalid",
          data: "\"http://[::ffff:01.2.3.4]\"",
          valid: false,
        },
        {
          desc: "square brackets are not allowed in a path segment",
          data: "\"http:/[::1]\"",
          valid: false,
        },
        {
          desc: "a trailing newline after a valid URI is invalid",
          data: "\"http://foo.bar/\\n\"",
          valid: false,
        },
        {
          desc: "an IPv6 address without enclosing brackets is invalid",
          data: "\"http://2001:0db8:85a3:0000:0000:8a2e:0370:7334\"",
          valid: false,
        },
        {
          desc: "a URI with a port is valid",
          data: "\"http://example.com:8080/\"",
          valid: true,
        },
        {
          desc: "a URI with an IPv6 literal and a port is valid",
          data: "\"http://[::1]:8080/\"",
          valid: true,
        },
        {
          desc: "a URI with user information before an IPv6 literal is valid",
          data: "\"http://user@[::1]/\"",
          valid: true,
        },
        {
          desc: "a URI with an empty port is valid",
          data: "\"http://example.com:/\"",
          valid: true,
        },
        {
          desc: "a line feed before the colon of the scheme is invalid",
          data: "\"http\\n://example.com/\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/format-uri-reference" {
  run_suite_file("format-uri-reference.json", [
    {
      desc: "validation of non-string uri-reference values",
      schema: "{\"format\":\"uri-reference\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "uri-reference format annotation",
      schema: "{\"format\":\"uri-reference\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid uri-reference string is only an annotation by default",
          data: "\"\\\\\\\\WINDOWS\\\\fileshare\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of URI References",
      schema: "{\"format\":\"uri-reference\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid URI",
          data: "\"http://foo.bar/?baz=qux#quux\"",
          valid: true,
        },
        {
          desc: "a valid protocol-relative URI Reference",
          data: "\"//foo.bar/?baz=qux#quux\"",
          valid: true,
        },
        {
          desc: "a valid relative URI Reference",
          data: "\"/abc\"",
          valid: true,
        },
        {
          desc: "an invalid URI Reference",
          data: "\"\\\\\\\\WINDOWS\\\\fileshare\"",
          valid: false,
        },
        { desc: "a valid URI Reference", data: "\"abc\"", valid: true, },
        { desc: "a valid URI fragment", data: "\"#fragment\"", valid: true, },
        {
          desc: "an invalid URI fragment",
          data: "\"#frag\\\\ment\"",
          valid: false,
        },
        {
          desc: "unescaped non US-ASCII characters",
          data: "\"/foobar\u{AE}.txt\"",
          valid: false,
        },
        {
          desc: "invalid backslash character",
          data: "\"https://example.org/foobar\\\\.txt\"",
          valid: false,
        },
        {
          desc: "URI with leading-zero IPv4 is structurally valid as a reg-name",
          data: "\"http://087.10.0.1/\"",
          valid: true,
        },
        {
          desc: "URI with out-of-bounds IPv4 is structurally valid as a reg-name",
          data: "\"http://999.999.999.999/\"",
          valid: true,
        },
        { desc: "an empty URI reference", data: "\"\"", valid: true, },
        { desc: "a query-only reference", data: "\"?query=1\"", valid: true, },
        {
          desc: "a network-path reference with an empty authority",
          data: "\"//\"",
          valid: true,
        },
        {
          desc: "an incomplete percent-encoding",
          data: "\"/%zz\"",
          valid: false,
        },
        {
          desc: "incomplete percent-encoding triplet",
          data: "\"/%A\"",
          valid: false,
        },
        { desc: "lone percent sign is invalid", data: "\"/%\"", valid: false, },
        { desc: "a double quote in a path", data: "\"/a\\\"b\"", valid: false, },
        {
          desc: "square brackets outside an authority",
          data: "\"/[::1]\"",
          valid: false,
        },
        {
          desc: "a non-numeric port in a network-path reference",
          data: "\"//example.com:abc/p\"",
          valid: false,
        },
        {
          desc: "more than one at-sign in the authority",
          data: "\"//a@b@example.com/\"",
          valid: false,
        },
        {
          desc: "a leading zero in the IPv4 part of an IPv6 literal",
          data: "\"//[::ffff:192.168.0.01]/p\"",
          valid: false,
        },
        {
          desc: "a colon in the first segment of a relative-path reference",
          data: "\"1:b\"",
          valid: false,
        },
        {
          desc: "a colon in the first segment preceded by a dot-segment",
          data: "\"./this:that\"",
          valid: true,
        },
        { desc: "a trailing line feed", data: "\"/p\\n\"", valid: false, },
      ],
    },
  ])
}

///|
test "suite/format-json-pointer" {
  run_suite_file("format-json-pointer.json", [
    {
      desc: "validation of non-string json-pointer values",
      schema: "{\"format\":\"json-pointer\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "json-pointer format",
      schema: "{\"format\":\"json-pointer\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid json-pointer string is only an annotation by default",
          data: "\"/foo/bar~\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of JSON-pointers (JSON String Representation)",
      schema: "{\"format\":\"json-pointer\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid JSON-pointer",
          data: "\"/foo/bar~0/baz~1/%a\"",
          valid: true,
        },
        {
          desc: "not a valid JSON-pointer (~ not escaped)",
          data: "\"/foo/bar~\"",
          valid: false,
        },
        {
          desc: "valid JSON-pointer with empty segment",
          data: "\"/foo//bar\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer with the last empty segment",
          data: "\"/foo/bar/\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #1",
          data: "\"\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #2",
          data: "\"/foo\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #3",
          data: "\"/foo/0\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #4",
          data: "\"/\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #5",
          data: "\"/a~1b\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #6",
          data: "\"/c%d\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #7",
          data: "\"/e^f\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #8",
          data: "\"/g|h\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #9",
          data: "\"/i\\\\j\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #10",
          data: "\"/k\\\"l\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #11",
          data: "\"/ \"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer as stated in RFC 6901 #12",
          data: "\"/m~0n\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer used adding to the last array position",
          data: "\"/foo/-\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer (- used as object member name)",
          data: "\"/foo/-/bar\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer (multiple escaped characters)",
          data: "\"/~1~0~0~1~1\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer (escaped with fraction part) #1",
          data: "\"/~1.1\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer (escaped with fraction part) #2",
          data: "\"/~0.1\"",
          valid: true,
        },
        {
          desc: "not a valid JSON-pointer (URI Fragment Identifier) #1",
          data: "\"#\"",
          valid: false,
        },
        {
          desc: "not a valid JSON-pointer (URI Fragment Identifier) #2",
          data: "\"#/\"",
          valid: false,
        },
        {
          desc: "not a valid JSON-pointer (URI Fragment Identifier) #3",
          data: "\"#a\"",
          valid: false,
        },
        {
          desc: "not a valid JSON-pointer (some escaped, but not all) #1",
          data: "\"/~0~\"",
          valid: false,
        },
        {
          desc: "not a valid JSON-pointer (some escaped, but not all) #2",
          data: "\"/~0/~\"",
          valid: false,
        },
        {
          desc: "not a valid JSON-pointer (wrong escape character) #1",
          data: "\"/~2\"",
          valid: false,
        },
        {
          desc: "not a valid JSON-pointer (wrong escape character) #2",
          data: "\"/~-1\"",
          valid: false,
        },
        {
          desc: "not a valid JSON-pointer (multiple characters not escaped)",
          data: "\"/~~\"",
          valid: false,
        },
        {
          desc: "not a valid JSON-pointer (isn't empty nor starts with /) #1",
          data: "\"a\"",
          valid: false,
        },
        {
          desc: "not a valid JSON-pointer (isn't empty nor starts with /) #2",
          data: "\"0\"",
          valid: false,
        },
        {
          desc: "not a valid JSON-pointer (isn't empty nor starts with /) #3",
          data: "\"a/a\"",
          valid: false,
        },
        {
          desc: "valid JSON-pointer (Unicode characters allowed by RFC 6901)",
          data: "\"/foo/bar/\u{1F60E}\"",
          valid: true,
        },
        {
          desc: "valid JSON-pointer (control characters allowed after JSON unescaping)",
          data: "\"/foo\\u0000bar\\n\\tbaz\"",
          valid: true,
        },
      ],
    },
  ])
}

///|
test "suite/format-relative-json-pointer" {
  run_suite_file("format-relative-json-pointer.json", [
    {
      desc: "validation of non-string relative-json-pointer values",
      schema: "{\"format\":\"relative-json-pointer\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "relative-json-pointer format",
      schema: "{\"format\":\"relative-json-pointer\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid relative-json-pointer string is only an annotation by default",
          data: "\"/foo/bar\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of Relative JSON Pointers (RJP)",
      schema: "{\"format\":\"relative-json-pointer\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        { desc: "a valid upwards RJP", data: "\"1\"", valid: true, },
        { desc: "a valid downwards RJP", data: "\"0/foo/bar\"", valid: true, },
        {
          desc: "a valid up and then down RJP, with array index",
          data: "\"2/0/baz/1/zip\"",
          valid: true,
        },
        {
          desc: "a valid RJP taking the member or index name",
          data: "\"0#\"",
          valid: true,
        },
        {
          desc: "an invalid RJP that is a valid JSON Pointer",
          data: "\"/foo/bar\"",
          valid: false,
        },
        {
          desc: "a json-pointer part that does not start with a slash is invalid",
          data: "\"1foo\"",
          valid: false,
        },
        { desc: "negative prefix", data: "\"-1/foo/bar\"", valid: false, },
        {
          desc: "explicit positive prefix",
          data: "\"+1/foo/bar\"",
          valid: false,
        },
        {
          desc: "non-ASCII digit in the prefix is not allowed",
          data: "\"\u{661}/foo\"",
          valid: false,
        },
        {
          desc: "## is not a valid json-pointer",
          data: "\"0##\"",
          valid: false,
        },
        {
          desc: "zero cannot be followed by other digits, plus json-pointer",
          data: "\"01/a\"",
          valid: false,
        },
        {
          desc: "zero cannot be followed by other digits, plus octothorpe",
          data: "\"01#\"",
          valid: false,
        },
        { desc: "empty string", data: "\"\"", valid: false, },
        {
          desc: "multi-digit integer prefix",
          data: "\"120/foo/bar\"",
          valid: true,
        },
        {
          desc: "multi-digit prefix with a zero followed by another digit",
          data: "\"100\"",
          valid: true,
        },
        {
          desc: "tilde not followed by 0 or 1 in the json-pointer part",
          data: "\"0/~2\"",
          valid: false,
        },
        {
          desc: "unescaped tilde at the end of the json-pointer part",
          data: "\"0/foo/bar~\"",
          valid: false,
        },
        {
          desc: "octothorpe followed by a json-pointer",
          data: "\"1#/foo/bar\"",
          valid: false,
        },
        {
          desc: "empty reference tokens in the json-pointer part",
          data: "\"0//\"",
          valid: true,
        },
        {
          desc: "valid escaped slash (~1) in the json-pointer part",
          data: "\"0/a~1b\"",
          valid: true,
        },
        {
          desc: "valid escaped tilde (~0) in the json-pointer part",
          data: "\"0/m~0n\"",
          valid: true,
        },
        {
          desc: "multiple escaped characters in the json-pointer part",
          data: "\"0/~1~0~0~1~1\"",
          valid: true,
        },
        {
          desc: "- used as a member name in the json-pointer part",
          data: "\"1/foo/-\"",
          valid: true,
        },
        {
          desc: "multiple unescaped tildes in the json-pointer part",
          data: "\"0/~~\"",
          valid: false,
        },
        {
          desc: "trailing newline after the non-negative integer",
          data: "\"1\\n\"",
          valid: false,
        },
      ],
    },
  ])
}

///|
test "suite/format-regex" {
  run_suite_file("format-regex.json", [
    {
      desc: "validation of non-string regex values",
      schema: "{\"format\":\"regex\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "all string formats ignore integers", data: "12", valid: true, },
        { desc: "all string formats ignore floats", data: "13.7", valid: true, },
        { desc: "all string formats ignore objects", data: "{}", valid: true, },
        { desc: "all string formats ignore arrays", data: "[]", valid: true, },
        {
          desc: "all string formats ignore booleans",
          data: "false",
          valid: true,
        },
        { desc: "all string formats ignore nulls", data: "null", valid: true, },
      ],
    },
    {
      desc: "regex format",
      schema: "{\"format\":\"regex\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        {
          desc: "invalid regex string is only an annotation by default",
          data: "\"^(abc]\"",
          valid: true,
        },
      ],
    },
    {
      desc: "validation of regular expressions",
      schema: "{\"format\":\"regex\"}",
      format_assertion: true,
      remotes: [],
      cases: [
        {
          desc: "a valid regular expression",
          data: "\"([abc])+\\\\s+$\"",
          valid: true,
        },
        {
          desc: "a regular expression with unclosed parens is invalid",
          data: "\"^(abc]\"",
          valid: false,
        },
        {
          desc: "a quantifier with nothing to repeat is invalid",
          data: "\"*a\"",
          valid: false,
        },
        {
          desc: "a character class range in reverse order is invalid",
          data: "\"[z-a]\"",
          valid: false,
        },
        {
          desc: "a trailing backslash is invalid",
          data: "\"\\\\\"",
          valid: false,
        },
        {
          desc: "an unmatched closing parenthesis is invalid",
          data: "\"a)\"",
          valid: false,
        },
        {
          desc: "an unterminated character class is invalid",
          data: "\"[abc\"",
          valid: false,
        },
        {
          desc: "an empty regular expression is valid",
          data: "\"\"",
          valid: true,
        },
        { desc: "alternation is valid", data: "\"a|b\"", valid: true, },
        {
          desc: "a bounded quantifier is valid",
          data: "\"a{2,3}\"",
          valid: true,
        },
        {
          desc: "a negated range character class is valid",
          data: "\"[^a-z]\"",
          valid: true,
        },
        { desc: "a lazy quantifier is valid", data: "\"a+?\"", valid: true, },
      ],
    },
  ])
}

///|
test "suite/format-unknown" {
  run_suite_file("format-unknown.json", [
    {
      desc: "unknown format",
      schema: "{\"format\":\"unknown\"}",
      format_assertion: false,
      remotes: [],
      cases: [
        { desc: "unknown formats ignore integers", data: "12", valid: true, },
        { desc: "unknown formats ignore floats", data: "13.7", valid: true, },
        { desc: "unknown formats ignore objects", data: "{}", valid: true, },
        { desc: "unknown formats ignore arrays", data: "[]", valid: true, },
        { desc: "unknown formats ignore booleans", data: "false", valid: true, },
        { desc: "unknown formats ignore nulls", data: "null", valid: true, },
        {
          desc: "unknown formats ignore strings",
          data: "\"string\"",
          valid: true,
        },
      ],
    },
  ])
}
