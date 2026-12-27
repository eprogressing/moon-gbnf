///|
/// Severity level for static grammar diagnostics.
#derive(Debug, Eq)
pub(all) enum ValidationSeverity {
  Error
  Warning
}

///|
/// Structured diagnostic code for static validation issues.
#derive(Debug, Eq)
pub(all) enum ValidationCode {
  EmptyGrammar
  MissingRoot
  DuplicateRule
  UndefinedRule
  EmptyCharClass
  InvalidCharRange
  UnreachableRule
  LeftRecursion
  EmptyCycle
}

///|
/// Single validation diagnostic with rule context and message.
#derive(Debug, Eq)
pub(all) struct ValidationIssue {
  severity : ValidationSeverity
  code : ValidationCode
  rule_name : String
  message : String
}

///|
/// Format validation issues with severity, rule name, and message.
pub impl Show for ValidationIssue with fn output(self, logger) {
  let sev = match self.severity {
    Error => "error"
    Warning => "warning"
  }
  logger.write_string("[\{sev}] (\{self.rule_name}): \{self.message}")
}

///|
/// Aggregated static validation report.
#derive(Debug, Eq)
pub(all) struct ValidationReport {
  issues : Array[ValidationIssue]
}

///|
/// Return true iff the report contains no `Error`-level issues.
pub fn ValidationReport::is_valid(self : ValidationReport) -> Bool {
  for issue in self.issues {
    if issue.severity == Error {
      return false
    }
  }
  true
}

///|
/// Return only error-level issues.
pub fn ValidationReport::errors(
  self : ValidationReport,
) -> Array[ValidationIssue] {
  let out : Array[ValidationIssue] = []
  for issue in self.issues {
    if issue.severity == Error {
      out.push(issue)
    }
  }
  out
}

///|
/// Return only warning-level issues.
pub fn ValidationReport::warnings(
  self : ValidationReport,
) -> Array[ValidationIssue] {
  let out : Array[ValidationIssue] = []
  for issue in self.issues {
    if issue.severity == Warning {
      out.push(issue)
    }
  }
  out
}

///|
fn is_valid_unicode_scalar(cp : Int32) -> Bool {
  cp >= 0 && cp <= 0x10FFFF && !(cp >= 0xD800 && cp <= 0xDFFF)
}

///|
fn collect_expr_checks(
  expr : Expr,
  rule_name : String,
  defined : Map[String, Bool],
  refs : Array[String],
  issues : Array[ValidationIssue],
) -> Unit {
  match expr {
    RuleRef(target) => {
      refs.push(target)
      if !defined.contains(target) {
        issues.push({
          severity: Error,
          code: UndefinedRule,
          rule_name,
          message: "Undefined rule reference '\{target}'",
        })
      }
    }
    CharClass(ranges, _) => {
      if ranges.length() == 0 {
        issues.push({
          severity: Error,
          code: EmptyCharClass,
          rule_name,
          message: "Character class cannot be empty",
        })
      }
      for r in ranges {
        if r.start > r.end ||
          !is_valid_unicode_scalar(r.start) ||
          !is_valid_unicode_scalar(r.end) {
          issues.push({
            severity: Error,
            code: InvalidCharRange,
            rule_name,
            message: "Invalid Unicode scalar range [\{r.start}..\{r.end}]",
          })
        }
      }
    }
    Literal(codes) =>
      for cp in codes {
        if !is_valid_unicode_scalar(cp) {
          issues.push({
            severity: Error,
            code: InvalidCharRange,
            rule_name,
            message: "Invalid Unicode scalar value \{cp} in string literal",
          })
        }
      }
    Seq(items) =>
      for item in items {
        collect_expr_checks(item, rule_name, defined, refs, issues)
      }
    Alt(branches) =>
      for b in branches {
        collect_expr_checks(b, rule_name, defined, refs, issues)
      }
    Repeat(inner, min_v, max_v) => {
      let max_rep = 10_000
      if min_v < 0 || min_v > max_rep {
        issues.push({
          severity: Error,
          code: InvalidCharRange,
          rule_name,
          message: "Repetition lower bound \{min_v} out of supported range [0..\{max_rep}]",
        })
      }
      match max_v {
        Some(hi) if hi < min_v || hi > max_rep =>
          issues.push({
            severity: Error,
            code: InvalidCharRange,
            rule_name,
            message: "Repetition upper bound \{hi} out of supported range [\{min_v}..\{max_rep}]",
          })
        _ => ()
      }
      collect_expr_checks(inner, rule_name, defined, refs, issues)
    }
    AnyChar => ()
  }
}

///|
/// Perform static semantic validation on a parsed GBNF grammar.
pub fn Grammar::validate(self : Grammar) -> ValidationReport {
  let issues : Array[ValidationIssue] = []
  if self.rules.length() == 0 {
    issues.push({
      severity: Error,
      code: EmptyGrammar,
      rule_name: "",
      message: "Grammar contains no rules",
    })
    return { issues, }
  }
  let defined : Map[String, Bool] = Map([])
  for rule in self.rules {
    if defined.contains(rule.name) {
      issues.push({
        severity: Error,
        code: DuplicateRule,
        rule_name: rule.name,
        message: "Duplicate rule definition '\{rule.name}'",
      })
    } else {
      defined[rule.name] = true
    }
  }
  let has_root = defined.contains("root")
  if !has_root {
    issues.push({
      severity: Error,
      code: MissingRoot,
      rule_name: "root",
      message: "Grammar must define an entry rule named 'root'",
    })
  }
  let adj : Map[String, Array[String]] = Map([])
  for rule in self.rules {
    let refs : Array[String] = []
    collect_expr_checks(rule.expr, rule.name, defined, refs, issues)
    adj[rule.name] = refs
  }
  if has_root {
    let reachable : Map[String, Bool] = Map([])
    let queue : Array[String] = ["root"]
    reachable["root"] = true
    let mut head = 0
    while head < queue.length() {
      let cur = queue[head]
      head += 1
      match adj.get(cur) {
        Some(targets) =>
          for t in targets {
            if defined.contains(t) && !reachable.contains(t) {
              reachable[t] = true
              queue.push(t)
            }
          }
        None => ()
      }
    }
    let warned : Map[String, Bool] = Map([])
    for rule in self.rules {
      if !reachable.contains(rule.name) && !warned.contains(rule.name) {
        warned[rule.name] = true
        issues.push({
          severity: Warning,
          code: UnreachableRule,
          rule_name: rule.name,
          message: "Rule '\{rule.name}' is not reachable from 'root'",
        })
      }
    }
  }
  for name in self.find_left_recursion() {
    issues.push({
      severity: Error,
      code: LeftRecursion,
      rule_name: name,
      message: "Left recursion detected involving rule '\{name}'",
    })
  }
  for name in self.find_empty_cycles() {
    issues.push({
      severity: Error,
      code: EmptyCycle,
      rule_name: name,
      message: "Zero-consuming (empty) cycle detected involving rule '\{name}'",
    })
  }
  { issues, }
}

///|
/// Resolve the best-effort source `Span` for a static validation diagnostic.
/// Returns the duplicate rule's `Span` for `DuplicateRule`, the owning or
/// referencing rule's `Span` for rule-scoped issues, and `None` for
/// grammar-wide diagnostics (`EmptyGrammar`, `MissingRoot`).
pub fn Grammar::issue_span(self : Grammar, issue : ValidationIssue) -> Span? {
  match issue.code {
    EmptyGrammar | MissingRoot => None
    DuplicateRule => {
      let mut count = 0
      for rule in self.rules {
        if rule.name == issue.rule_name {
          count += 1
          if count == 2 {
            return Some(rule.span)
          }
        }
      }
      None
    }
    _ =>
      match self.get_rule(issue.rule_name) {
        Some(rule) => Some(rule.span)
        None => None
      }
  }
}
