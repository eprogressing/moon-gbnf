// Copyright 2026 eprogressing
//
// Original JavaScript E2E tests and validators in this file are licensed under
// the Apache License, Version 2.0 (see LICENSE and NOTICE).

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";

// ============================================================================
// Pure Utilities, Parsers, and Validators (exported for isolated Challenger tests)
// ============================================================================

/**
 * Execute `fn(targetDir)` with an isolated temporary `--target-dir` (or `args.targetDir`
 * if explicitly injected) and clean up the temporary directory in `finally`.
 *
 * @template T
 * @param {Record<string, any> | ((dir: string) => Promise<T> | T)} argsOrFn
 * @param {(dir: string) => Promise<T> | T} [maybeFn]
 * @returns {Promise<T>}
 */
export async function withIsolatedTargetDir(argsOrFn, maybeFn) {
  const args = typeof argsOrFn === "function" ? {} : (argsOrFn ?? {});
  const fn = typeof argsOrFn === "function" ? argsOrFn : maybeFn;
  if (typeof fn !== "function") {
    throw new TypeError("withIsolatedTargetDir requires a callback function");
  }
  if (typeof args.targetDir === "string" && args.targetDir.length > 0) {
    fs.mkdirSync(args.targetDir, { recursive: true });
    return await fn(args.targetDir);
  }
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "moon-gbnf-e2e-"));
  try {
    return await fn(tmpDir);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

/**
 * Strip MoonBit `//` line comments, `#|` multiline string lines, `"..."` strings,
 * and `'...'` character literals so static scans for `extern` only match code.
 *
 * @param {string} src
 * @returns {string}
 */
export function stripMoonBitCommentsAndStrings(src) {
  const lines = String(src).split(/\r?\n/);
  const out = [];
  for (const line of lines) {
    if (/^\s*[#$]\|/.test(line)) {
      out.push("");
      continue;
    }
    let res = "";
    let i = 0;
    let inString = false;
    let inChar = false;
    while (i < line.length) {
      const ch = line[i];
      const next = i + 1 < line.length ? line[i + 1] : "";
      if (inString) {
        if (ch === "\\") {
          i += 2;
          continue;
        }
        if (ch === "\"") {
          inString = false;
          res += " ";
        }
        i += 1;
        continue;
      }
      if (inChar) {
        if (ch === "\\") {
          i += 2;
          continue;
        }
        if (ch === "'") {
          inChar = false;
          res += " ";
        }
        i += 1;
        continue;
      }
      if (ch === "/" && next === "/") {
        break;
      }
      if (ch === "\"") {
        inString = true;
        i += 1;
        continue;
      }
      if (ch === "'") {
        inChar = true;
        i += 1;
        continue;
      }
      res += ch;
      i += 1;
    }
    out.push(res);
  }
  return out.join("\n");
}

/**
 * Extract the benchmark section and Markdown table from `README.md`.
 *
 * @param {string} markdownText
 */
export function parseBenchmarkTable(markdownText) {
  const text = String(markdownText ?? "");
  const lines = text.split(/\r?\n/);
  const headingRe = /^(#{1,6})\s+.*(benchmark|基准|性能)/i;
  let sectionStart = -1;
  let sectionDepth = 0;
  let sectionEnd = lines.length;
  for (let i = 0; i < lines.length; i += 1) {
    if (sectionStart === -1) {
      const hm = headingRe.exec(lines[i]);
      if (hm) {
        sectionStart = i;
        sectionDepth = hm[1].length;
      }
    } else {
      const nextHm = /^(#{1,6})\s+/.exec(lines[i]);
      if (nextHm && nextHm[1].length <= sectionDepth) {
        sectionEnd = i;
        break;
      }
    }
  }
  if (sectionStart === -1) {
    return {
      foundSection: false,
      hasTable: false,
      headers: [],
      rows: [],
      rawSection: "",
    };
  }
  const searchLines = lines.slice(sectionStart, sectionEnd);
  const rawSection = searchLines.join("\n");

  let headers = [];
  const rows = [];
  let inTable = false;
  for (let i = 0; i < searchLines.length; i += 1) {
    const line = searchLines[i].trim();
    if (!inTable) {
      if (
        line.startsWith("|") &&
        line.endsWith("|") &&
        i + 1 < searchLines.length &&
        /^\|[\s:|\-]+\|$/.test(searchLines[i + 1].trim()) &&
        searchLines[i + 1].includes("-")
      ) {
        headers = line
          .slice(1, -1)
          .split("|")
          .map((c) => c.trim());
        inTable = true;
        i += 1;
      }
    } else {
      if (!line.startsWith("|")) {
        break;
      }
      const cells = line
        .slice(1, line.endsWith("|") ? -1 : undefined)
        .split("|")
        .map((c) => c.trim());
      rows.push(cells);
    }
  }

  return {
    foundSection: sectionStart !== -1,
    hasTable: headers.length > 0 && rows.length > 0,
    headers,
    rows,
    rawSection,
  };
}

function stripYamlComment(line) {
  let inSingle = false;
  let inDouble = false;
  for (let i = 0; i < line.length; i += 1) {
    const ch = line[i];
    if (ch === "'" && !inDouble) {
      inSingle = !inSingle;
    } else if (ch === "\"" && !inSingle && (i === 0 || line[i - 1] !== "\\")) {
      inDouble = !inDouble;
    } else if (ch === "#" && !inSingle && !inDouble) {
      return line.slice(0, i);
    }
  }
  return line;
}

function parseInlineYamlArray(raw) {
  const inner = raw.trim().replace(/^\[/, "").replace(/\]$/, "");
  if (!inner.trim()) {
    return [];
  }
  return inner
    .split(",")
    .map((s) => s.trim().replace(/^['"]|['"]$/g, ""))
    .filter(Boolean);
}

/**
 * Parse key structural properties of a GitHub Actions CI workflow YAML file.
 *
 * @param {string} yamlText
 */
export function parseCiWorkflow(yamlText) {
  const rawLines = String(yamlText ?? "").split(/\r?\n/);
  const lines = rawLines.map(stripYamlComment);

  const pushBranches = [];
  const prBranches = [];
  const continueOnErrorLines = [];
  const runCommands = [];
  const matrixValues = {};

  let topKey = "";
  let onSubKey = "";
  let inBranchesList = "";
  let inRunBlock = false;
  let runBlockIndent = 0;
  let currentRunBuf = [];
  let inMatrix = false;
  let matrixIndent = 0;
  let matrixKey = "";
  let matrixKeyIndent = 0;

  for (let idx = 0; idx < lines.length; idx += 1) {
    const line = lines[idx];
    const trimmed = line.trim();
    if (!trimmed) {
      continue;
    }
    const indent = line.search(/\S/);

    if (inRunBlock) {
      if (indent > runBlockIndent) {
        currentRunBuf.push(trimmed);
        continue;
      } else {
        if (currentRunBuf.length > 0) {
          runCommands.push(currentRunBuf.join("\n"));
        }
        currentRunBuf = [];
        inRunBlock = false;
      }
    }

    if (indent === 0 && /^([A-Za-z0-9_-]+|on)\s*:/.test(trimmed)) {
      topKey = trimmed.split(":")[0].trim();
      onSubKey = "";
      inBranchesList = "";
      inMatrix = false;
      matrixKey = "";
      continue;
    }

    if (topKey === "on") {
      const mEvent = /^(push|pull_request)\s*:(.*)$/.exec(trimmed);
      if (mEvent) {
        onSubKey = mEvent[1];
        inBranchesList = "";
        continue;
      }
      const mBranches = /^branches\s*:\s*(.*)$/.exec(trimmed);
      if (mBranches && onSubKey) {
        const rest = mBranches[1].trim();
        if (rest.startsWith("[") && rest.endsWith("]")) {
          const items = parseInlineYamlArray(rest);
          if (onSubKey === "push") pushBranches.push(...items);
          else prBranches.push(...items);
          inBranchesList = "";
        } else {
          inBranchesList = onSubKey;
        }
        continue;
      }
      if (inBranchesList && trimmed.startsWith("-")) {
        const val = trimmed.slice(1).trim().replace(/^['"]|['"]$/g, "");
        if (val) {
          if (inBranchesList === "push") pushBranches.push(val);
          else prBranches.push(val);
        }
        continue;
      } else if (inBranchesList && !trimmed.startsWith("-")) {
        inBranchesList = "";
      }
    }

    if (/^continue-on-error\s*:\s*true\b/i.test(trimmed)) {
      continueOnErrorLines.push({ line: idx + 1, text: trimmed });
    }

    if (/^matrix\s*:/.test(trimmed)) {
      inMatrix = true;
      matrixIndent = indent;
      matrixKey = "";
      continue;
    }
    if (inMatrix) {
      if (indent <= matrixIndent && !trimmed.startsWith("-")) {
        inMatrix = false;
        matrixKey = "";
      } else {
        const mMat = /^([A-Za-z0-9_-]+)\s*:\s*\[(.+)\]\s*$/.exec(trimmed);
        if (mMat) {
          matrixValues[mMat[1]] = parseInlineYamlArray(`[${mMat[2]}]`);
          matrixKey = "";
          continue;
        }
        const mBlockKey = /^([A-Za-z0-9_-]+)\s*:\s*$/.exec(trimmed);
        if (mBlockKey) {
          matrixKey = mBlockKey[1];
          matrixKeyIndent = indent;
          if (!Array.isArray(matrixValues[matrixKey])) {
            matrixValues[matrixKey] = [];
          }
          continue;
        }
        if (matrixKey && trimmed.startsWith("-") && indent >= matrixKeyIndent) {
          const val = trimmed.slice(1).trim().replace(/^['"]|['"]$/g, "");
          if (val) {
            matrixValues[matrixKey].push(val);
          }
          continue;
        } else if (matrixKey && !trimmed.startsWith("-") && indent <= matrixKeyIndent) {
          matrixKey = "";
        }
      }
    }

    const runMatch = /^(?:-\s*)?run\s*:\s*(.*)$/.exec(trimmed);
    if (runMatch) {
      const rest = runMatch[1].trim();
      if (rest === "|" || rest === "|-" || rest === ">" || rest === ">-") {
        inRunBlock = true;
        runBlockIndent = indent;
        currentRunBuf = [];
      } else if (rest) {
        runCommands.push(rest);
      }
    }
  }

  if (inRunBlock && currentRunBuf.length > 0) {
    runCommands.push(currentRunBuf.join("\n"));
  }

  // Expand `${{ matrix.<key> }}` occurrences in runCommands
  const expandedRuns = [];
  for (const cmd of runCommands) {
    const matrixKeyMatches = [...cmd.matchAll(/\$\{\{\s*matrix\.([A-Za-z0-9_-]+)\s*\}\}/g)];
    if (matrixKeyMatches.length === 0) {
      expandedRuns.push(cmd);
    } else {
      let variants = [cmd];
      for (const m of matrixKeyMatches) {
        const key = m[1];
        const vals = matrixValues[key];
        if (Array.isArray(vals) && vals.length > 0) {
          const next = [];
          for (const v of variants) {
            for (const val of vals) {
              next.push(v.replaceAll(m[0], val));
            }
          }
          variants = next;
        }
      }
      expandedRuns.push(...variants);
    }
  }

  return {
    pushBranches,
    prBranches,
    continueOnErrorLines,
    runCommands,
    expandedRuns,
    matrixValues,
  };
}

/**
 * Validate GitHub Actions CI workflow coverage, branch triggers, and strictness.
 *
 * @param {string} yamlText
 * @param {{ requireTriggers?: boolean, requireCoverage?: boolean }} [opts]
 */
export function validateCiWorkflow(yamlText, opts = {}) {
  const { requireTriggers = true, requireCoverage = true } = opts;
  const parsed = parseCiWorkflow(yamlText);
  const combinedRuns = parsed.expandedRuns.join("\n").replace(/\\\r?\n/g, " ");
  const missing = [];
  const failures = [];

  if (requireCoverage) {
    if (!/\bmoon\s+(fmt\s+--check|check\s+[^\n]*--fmt)\b/.test(combinedRuns)) {
      missing.push("moon fmt --check");
    }
    if (!/\bmoon\s+check\b/.test(combinedRuns)) {
      missing.push("moon check");
    }
    for (const tgt of ["wasm-gc", "native", "js"]) {
      const targetRe = new RegExp(`\\bmoon\\s+test\\b[^\\n]*--target(?:\\s+|=)${tgt}\\b`);
      if (!targetRe.test(combinedRuns)) {
        missing.push(`moon test --target ${tgt}`);
      }
    }
    if (!/\bmoon\s+run\b[^\n]*\bcmd\b/.test(combinedRuns)) {
      missing.push("moon run cmd");
    }
    if (!/\bmoon\s+build\b[^\n]*--target(?:\s+|=)js\b/.test(combinedRuns)) {
      missing.push("moon build --target js");
    }
    if (!/\bmoon\s+package\b/.test(combinedRuns)) {
      missing.push("moon package");
    }
  }

  if (requireTriggers) {
    if (!parsed.pushBranches.includes("main")) {
      failures.push("on.push.branches does not include main");
    }
    if (!parsed.prBranches.includes("main")) {
      failures.push("on.pull_request.branches does not include main");
    }
    if (parsed.continueOnErrorLines.length > 0) {
      failures.push(
        `continue-on-error: true found on line(s) ${parsed.continueOnErrorLines.map((x) => x.line).join(", ")}`,
      );
    }
    for (const cmd of parsed.runCommands) {
      const normalizedCmd = cmd.replace(/\\\r?\n/g, " ");
      for (const line of normalizedCmd.split(/\r?\n/)) {
        if (/\bmoon\s+(fmt|check|test|build|package|run)\b/.test(line)) {
          if (/\|\|\s*true\b/.test(line)) {
            failures.push(`Error suppression (|| true) on moon command: ${line.trim()}`);
          }
        }
        if (/(?:^|[;&|])\s*set\s+\+[a-z]*e[a-z]*\b/m.test(line)) {
          failures.push(`Error suppression (set +e) found: ${line.trim()}`);
        }
      }
    }
  }

  return {
    ok: missing.length === 0 && failures.length === 0,
    missing,
    failures,
    parsed,
  };
}

/**
 * Parse MoonBit 1.0 `moon.mod` DSL metadata.
 *
 * @param {string} modText
 */
export function parseMoonMod(modText) {
  const text = String(modText ?? "");
  const getStringField = (key) => {
    const re = new RegExp(`^\\s*${key}\\s*=\\s*"((?:[^"\\\\]|\\\\.)*)"`, "m");
    const m = re.exec(text);
    return m ? JSON.parse(`"${m[1]}"`) : null;
  };
  const getBoolField = (key) => {
    const re = new RegExp(`^\\s*${key}\\s*=\\s*(true|false)\\b`, "m");
    const m = re.exec(text);
    return m ? m[1] === "true" : null;
  };
  const getArrayField = (key) => {
    const re = new RegExp(`^\\s*${key}\\s*=\\s*\\[([\\s\\S]*?)\\]`, "m");
    const m = re.exec(text);
    if (!m) {
      return null;
    }
    const items = [];
    for (const sm of m[1].matchAll(/"((?:[^"\\]|\\.)*)"/g)) {
      items.push(JSON.parse(`"${sm[1]}"`));
    }
    return items;
  };

  return {
    name: getStringField("name"),
    version: getStringField("version"),
    readme: getStringField("readme"),
    repository: getStringField("repository"),
    license: getStringField("license"),
    description: getStringField("description"),
    keywords: getArrayField("keywords"),
    private: getBoolField("private"),
  };
}

/**
 * Validate `moon.mod` metadata completeness and invariants.
 *
 * @param {ReturnType<typeof parseMoonMod>} parsed
 * @param {string} rootDir
 * @param {{ expectedName?: string, expectedRepository?: string }} [opts]
 */
export function validateMoonModMetadata(parsed, rootDir, opts = {}) {
  const errors = [];
  const expectedName = opts.expectedName ?? "eprogressing/moon-gbnf";
  const expectedRepo = opts.expectedRepository ?? "https://github.com/eprogressing/moon-gbnf";

  if (!parsed || typeof parsed !== "object") {
    return { ok: false, errors: ["Parsed moon.mod is missing"] };
  }
  if (!parsed.name || !/^[a-z0-9_-]+\/[a-z0-9_-]+$/i.test(parsed.name)) {
    errors.push(`Invalid or missing moon.mod name: ${JSON.stringify(parsed.name)}`);
  } else if (expectedName && parsed.name !== expectedName) {
    errors.push(`Expected moon.mod name ${expectedName}, got ${parsed.name}`);
  }

  const semverRe =
    /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-((?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*)(?:\.(?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*))*))?(?:\+([0-9a-zA-Z-]+(?:\.[0-9a-zA-Z-]+)*))?$/;
  if (!parsed.version || !semverRe.test(parsed.version)) {
    errors.push(`Invalid SemVer 2.0 version: ${JSON.stringify(parsed.version)}`);
  }

  if (parsed.license !== "Apache-2.0") {
    errors.push(`Expected license "Apache-2.0", got ${JSON.stringify(parsed.license)}`);
  }

  if (!parsed.readme || parsed.readme.length === 0) {
    errors.push("Missing readme field in moon.mod");
  } else if (rootDir) {
    const readmePath = path.join(rootDir, parsed.readme);
    if (!fs.existsSync(readmePath) || fs.statSync(readmePath).size === 0) {
      errors.push(`moon.mod readme path missing or empty: ${parsed.readme}`);
    }
  }

  if (!parsed.repository || !parsed.repository.startsWith("https://")) {
    errors.push(`Invalid repository URL: ${JSON.stringify(parsed.repository)}`);
  } else if (expectedRepo && !parsed.repository.startsWith(expectedRepo)) {
    errors.push(`Expected repository starting with ${expectedRepo}, got ${parsed.repository}`);
  }

  if (!parsed.description || parsed.description.trim().length < 20) {
    errors.push("moon.mod description missing or shorter than 20 chars");
  }

  if (!Array.isArray(parsed.keywords) || parsed.keywords.length === 0) {
    errors.push("moon.mod keywords must be a non-empty array");
  }

  if (parsed.private === true) {
    errors.push("moon.mod must not set private = true");
  }

  return { ok: errors.length === 0, errors };
}

/**
 * Parse `moon package --list` stdout into relative packaged paths and target archive path.
 *
 * @param {string} stdout
 */
export function parseMoonPackageList(stdout) {
  const files = [];
  let packageTo = null;
  for (const rawLine of String(stdout ?? "").split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line) continue;
    if (
      line.startsWith("Running ") ||
      line.startsWith("Finished.") ||
      line === "Check passed"
    ) {
      continue;
    }
    const pkgToMatch = /^Package to\s+(.+)$/.exec(line);
    if (pkgToMatch) {
      packageTo = pkgToMatch[1].trim();
      continue;
    }
    files.push(line);
  }
  return { files, packageTo };
}

/**
 * Parse a ZIP archive's End-of-Central-Directory and Central Directory headers
 * using pure Node.js `Buffer` APIs (zero external binaries required).
 *
 * @param {Buffer} zipBuffer
 */
export function inspectZipArchive(zipBuffer) {
  if (!Buffer.isBuffer(zipBuffer) || zipBuffer.length < 22) {
    throw new Error("Invalid ZIP buffer: too small");
  }
  const minOffset = Math.max(0, zipBuffer.length - 65557);
  let eocdOffset = -1;
  for (let i = zipBuffer.length - 22; i >= minOffset; i -= 1) {
    if (zipBuffer.readUInt32LE(i) === 0x06054b50) {
      eocdOffset = i;
      break;
    }
  }
  if (eocdOffset === -1) {
    throw new Error("Invalid ZIP archive: EOCD signature (0x06054b50) not found");
  }

  const totalEntries = zipBuffer.readUInt16LE(eocdOffset + 10);
  const cdOffset = zipBuffer.readUInt32LE(eocdOffset + 16);
  const entries = [];
  let ptr = cdOffset;

  for (let i = 0; i < totalEntries; i += 1) {
    if (ptr + 46 > zipBuffer.length || zipBuffer.readUInt32LE(ptr) !== 0x02014b50) {
      throw new Error(`Invalid ZIP central directory header at offset ${ptr}`);
    }
    const method = zipBuffer.readUInt16LE(ptr + 10);
    const compressedSize = zipBuffer.readUInt32LE(ptr + 20);
    const uncompressedSize = zipBuffer.readUInt32LE(ptr + 24);
    const nameLen = zipBuffer.readUInt16LE(ptr + 28);
    const extraLen = zipBuffer.readUInt16LE(ptr + 30);
    const commentLen = zipBuffer.readUInt16LE(ptr + 32);
    const externalAttr = zipBuffer.readUInt32LE(ptr + 38);
    const name = zipBuffer.toString("utf8", ptr + 46, ptr + 46 + nameLen);
    const unixMode = (externalAttr >>> 16) & 0o170000;
    const isSymlink = unixMode === 0o120000;
    entries.push({
      name,
      compressedSize,
      uncompressedSize,
      method,
      externalAttr,
      unixMode,
      isSymlink,
    });
    ptr += 46 + nameLen + extraLen + commentLen;
  }

  return { totalEntries, cdOffset, entries };
}

/**
 * Scan text for leaked credentials/secrets while ignoring obvious documentation placeholders.
 *
 * @param {string} text
 * @param {string} [filePath]
 */
export function scanForSecrets(text, filePath = "") {
  const findings = [];
  const src = String(text ?? "");
  const placeholderRe = /^(?:<[^>]+>|YOUR_[A-Z0-9_]+|PLACEHOLDER|EXAMPLE|REDACTED|xxx+|\.\.\.|\$\{\{[^}]+\}\})$/i;

  const patterns = [
    { name: "github_classic_pat", re: /\bghp_[A-Za-z0-9]{20,}\b/g },
    { name: "github_fine_grained_pat", re: /\bgithub_pat_[A-Za-z0-9_]{20,}\b/g },
    { name: "github_token", re: /\bgh[osr]_[A-Za-z0-9]{20,}\b/g },
    { name: "aws_access_key", re: /\bAKIA[0-9A-Z]{16}\b/g },
    { name: "private_key_block", re: /-----BEGIN [A-Z ]*PRIVATE KEY-----/g },
    {
      name: "mooncakes_token_literal",
      re: /\bMOONCAKES_TOKEN\s*=\s*(?:"([^"\n]*)"|'([^'\n]*)'|([^\s"'`]+))/g,
      checkCapture: true,
    },
    {
      name: "bearer_token_literal",
      re: /\bAuthorization\s*:\s*Bearer\s+([A-Za-z0-9._\-]{20,})/gi,
      checkCapture: true,
    },
  ];

  for (const pat of patterns) {
    for (const m of src.matchAll(pat.re)) {
      if (pat.checkCapture) {
        const val = (m[1] ?? m[2] ?? m[3] ?? "").trim();
        if (!val || placeholderRe.test(val)) {
          continue;
        }
      }
      findings.push({
        filePath,
        pattern: pat.name,
        match: m[0],
      });
    }
  }
  return findings;
}

/**
 * Validate a mooncakes.io publish checklist document (`RELEASE.md` or `README.md` section).
 *
 * @param {string} text
 */
export function validateReleaseChecklist(text) {
  const src = String(text ?? "");
  const missing = [];
  const bypasses = [];

  if (src.trim().length === 0) {
    return {
      ok: false,
      missing: ["non-empty release checklist"],
      bypasses: [],
    };
  }

  const requiredChecks = [
    { label: "moon check", re: /\bmoon\s+check\b/ },
    { label: "moon test", re: /\bmoon\s+test\b/ },
    { label: "moon package", re: /\bmoon\s+package\b/ },
    { label: "moon login", re: /\bmoon\s+login\b/ },
    { label: "moon publish --dry-run", re: /\bmoon\s+publish\s+--dry-run\b/ },
    { label: "moon publish", re: /\bmoon\s+publish\b(?!\s+--dry-run)/ },
  ];

  for (const req of requiredChecks) {
    if (!req.re.test(src)) {
      missing.push(req.label);
    }
  }

  // Verify logical ordering: login <= dry-run <= publish
  const idxLogin = src.search(/\bmoon\s+login\b/);
  const idxDry = src.search(/\bmoon\s+publish\s+--dry-run\b/);
  const idxPub = src.search(/\bmoon\s+publish\b(?!\s+--dry-run)/);
  if (idxLogin !== -1 && idxDry !== -1 && idxDry < idxLogin) {
    missing.push("logical order (moon login before moon publish --dry-run)");
  }
  if (idxDry !== -1 && idxPub !== -1 && idxPub < idxDry) {
    missing.push("logical order (moon publish --dry-run before moon publish)");
  }

  const bypassRules = [
    { label: "MOONCAKES_TOKEN assignment", re: /\bMOONCAKES_TOKEN\s*=/ },
    { label: "--token argument", re: /--token(?:\s+|=)\S+/ },
    { label: "piped stdin moon login", re: /\becho\b[^\n]*\|\s*moon\s+login\b/ },
  ];
  for (const bp of bypassRules) {
    if (bp.re.test(src)) {
      bypasses.push(bp.label);
    }
  }
  const skipBypassRe = /\b(?:skip|bypass)\b[^\n]*\blogin\b/i;
  const negationRe = /\b(?:never|do\s+not|don't|must\s+not|avoid|without|not)\b/i;
  if (src.split(/\r?\n/).some((line) => skipBypassRe.test(line) && !negationRe.test(line))) {
    bypasses.push("skip/bypass login instruction");
  }
  for (const secret of scanForSecrets(src, "checklist")) {
    bypasses.push(`secret pattern (${secret.pattern})`);
  }

  return {
    ok: missing.length === 0 && bypasses.length === 0,
    missing,
    bypasses,
  };
}

/**
 * Validate the Apache-2.0 + llama.cpp MIT open-source license and attribution suite.
 *
 * @param {string} rootDir
 */
export function validateLicenseSuite(rootDir) {
  const errors = [];
  const licensePath = path.join(rootDir, "LICENSE");
  const noticePath = path.join(rootDir, "NOTICE");
  const llamaMitPath = path.join(rootDir, "licenses", "LICENSE-llama.cpp-MIT.txt");
  const thirdPartyPath = path.join(rootDir, "THIRD_PARTY_LICENSES.md");
  const readmePath = path.join(rootDir, "README.md");

  for (const [label, p] of [
    ["LICENSE", licensePath],
    ["NOTICE", noticePath],
    ["licenses/LICENSE-llama.cpp-MIT.txt", llamaMitPath],
    ["THIRD_PARTY_LICENSES.md", thirdPartyPath],
    ["README.md", readmePath],
  ]) {
    if (!fs.existsSync(p)) {
      errors.push(`Missing required file: ${label}`);
    }
  }
  if (errors.length > 0) {
    return { ok: false, errors };
  }

  const licenseText = fs.readFileSync(licensePath, "utf8");
  for (const needle of [
    "Apache License",
    "Version 2.0, January 2004",
    "http://www.apache.org/licenses/",
    "END OF TERMS AND CONDITIONS",
    "APPENDIX: How to apply the Apache License to your work.",
  ]) {
    if (!licenseText.includes(needle)) {
      errors.push(`LICENSE missing verbatim Apache-2.0 marker: ${needle}`);
    }
  }
  const endTermsIdx = licenseText.indexOf("END OF TERMS AND CONDITIONS");
  if (endTermsIdx !== -1 && /Copyright\s+20\d{2}/i.test(licenseText.slice(0, endTermsIdx))) {
    errors.push("LICENSE appears modified with custom copyright line inside terms");
  }

  const noticeText = fs.readFileSync(noticePath, "utf8");
  for (const needle of [
    "moon-gbnf",
    "Copyright 2026 eprogressing",
    "Apache License, Version 2.0",
    "ggml-org/llama.cpp",
    "The ggml authors",
    "licenses/LICENSE-llama.cpp-MIT.txt",
    "THIRD_PARTY_LICENSES.md",
  ]) {
    if (!noticeText.includes(needle)) {
      errors.push(`NOTICE missing required attribution: ${needle}`);
    }
  }

  const llamaMitText = fs.readFileSync(llamaMitPath, "utf8");
  for (const needle of [
    "MIT License",
    "Copyright (c) 2023-2026 The ggml authors",
    "Permission is hereby granted, free of charge",
  ]) {
    if (!llamaMitText.includes(needle)) {
      errors.push(`licenses/LICENSE-llama.cpp-MIT.txt missing MIT text: ${needle}`);
    }
  }

  const thirdPartyText = fs.readFileSync(thirdPartyPath, "utf8");
  for (const needle of [
    "compat_test.mbt",
    "https://github.com/ggml-org/llama.cpp",
    "Copyright (c) 2023-2026 The ggml authors",
    "MIT License",
    "Permission is hereby granted, free of charge",
  ]) {
    if (!thirdPartyText.includes(needle)) {
      errors.push(`THIRD_PARTY_LICENSES.md missing required text: ${needle}`);
    }
  }

  const readmeText = fs.readFileSync(readmePath, "utf8");
  for (const needle of [
    "LICENSE",
    "NOTICE",
    "licenses/LICENSE-llama.cpp-MIT.txt",
    "THIRD_PARTY_LICENSES.md",
    "ggml-org/llama.cpp",
  ]) {
    if (!readmeText.includes(needle)) {
      errors.push(`README.md License section missing reference: ${needle}`);
    }
  }

  return { ok: errors.length === 0, errors };
}

// ============================================================================
// Internal Helpers for F7-F11 Tests
// ============================================================================

const _bridgeCache = new Map();

async function loadPlaygroundBridge(ctx, rootDir, args = {}) {
  const resolvedRoot = path.resolve(rootDir);
  if (!args.noCache && !args.targetDir && _bridgeCache.has(resolvedRoot)) {
    return _bridgeCache.get(resolvedRoot);
  }
  const bridgeDir = path.join(resolvedRoot, "playground_bridge");
  if (!fs.existsSync(bridgeDir)) {
    throw new Error(`M3 pending: playground_bridge/ package not found at ${bridgeDir}`);
  }

  const buildRoot = await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["build", "--target", "js", "--target-dir", tmpTarget, "--output-json"],
      { cwd: resolvedRoot, timeoutMs: 120000 },
    );
    assert.equal(
      res.code,
      0,
      `moon build --target js failed:\n${res.stdout}\n${res.stderr}`,
    );

    let jsPath = null;
    for (const line of `${res.stdout}\n${res.stderr}`.split(/\r?\n/)) {
      const trimmed = line.trim();
      if (trimmed.startsWith("{") && trimmed.endsWith("}")) {
        try {
          const obj = JSON.parse(trimmed);
          if (
            obj.$message_type === "artifact" &&
            typeof obj.package === "string" &&
            obj.package.endsWith("/playground_bridge") &&
            obj.target_backend === "js" &&
            typeof obj.path === "string"
          ) {
            jsPath = obj.path;
            break;
          }
        } catch {
          // ignore non-JSON line
        }
      }
    }

    if (!jsPath) {
      for (const profile of ["debug", "release"]) {
        const candDir = path.join(tmpTarget, "js", profile, "build", "playground_bridge");
        if (fs.existsSync(candDir)) {
          const jsFiles = fs.readdirSync(candDir).filter((f) => f.endsWith(".js"));
          if (jsFiles.length > 0) {
            jsPath = path.join(candDir, jsFiles[0]);
            break;
          }
        }
      }
    }

    assert.ok(
      jsPath && fs.existsSync(jsPath),
      `Could not locate built JS ESM artifact for playground_bridge under ${tmpTarget}`,
    );

    // Import into Node ESM cache before tmpTarget is cleaned up
    const mod = await import(`${pathToFileURL(jsPath).href}?t=${Date.now()}`);
    for (const fnName of [
      "compile_gbnf_playground",
      "compile_schema_playground",
      "step_decode_playground",
    ]) {
      assert.equal(
        typeof mod[fnName],
        "function",
        `playground_bridge ESM missing exported function "${fnName}"`,
      );
    }
    return { mod, jsPath };
  });

  if (!args.noCache && !args.targetDir) {
    _bridgeCache.set(resolvedRoot, buildRoot.mod);
  }
  return buildRoot.mod;
}

function callBridgeJson(fn, ...callArgs) {
  const raw = fn(...callArgs);
  assert.equal(typeof raw, "string", `Expected bridge function to return JSON string, got ${typeof raw}`);
  return JSON.parse(raw);
}

function extractBenchMetrics(output) {
  const has32k = /\b(?:32,?768|32k)\b/i.test(output);
  const has64k = /\b(?:65,?536|64k)\b/i.test(output);
  const has128k = /\b(?:128,?000|128k)\b/i.test(output);
  const hasCompile = /(compil|编译)/i.test(output);
  const hasStep = /(step|valid|增量|decode)/i.test(output);
  const hasMask = /(mask|throughput|吞吐|tok\/s|tokens\/s)/i.test(output);
  const metricNumRe =
    /(?:^|[\s:|(=~≈])(-?\d[\d,]*(?:\.\d+)?)\s*(?:[kKmM]\s*)?(?:ms|µs|us|ns|s\b|tok(?:ens)?\/s(?:ec)?)/gi;
  const extractNums = (txt) =>
    [...txt.matchAll(metricNumRe)].map((m) => Number(m[1].replaceAll(",", "")));
  const numbers = extractNums(output);

  const scaleRegexes = {
    "32k": /\b(?:32,?768|32k)\b/i,
    "64k": /\b(?:65,?536|64k)\b/i,
    "128k": /\b(?:128,?000|128k)\b/i,
  };
  const scaleNumbers = { "32k": [], "64k": [], "128k": [] };
  const lines = String(output ?? "").split(/\r?\n/);
  for (const [scale, re] of Object.entries(scaleRegexes)) {
    const otherRes = Object.entries(scaleRegexes)
      .filter(([k]) => k !== scale)
      .map(([, r]) => r);
    for (let i = 0; i < lines.length; i += 1) {
      if (!re.test(lines[i])) continue;
      let nums = extractNums(lines[i]);
      if (nums.length === 0) {
        for (let j = i + 1; j < lines.length && j <= i + 8; j += 1) {
          const nextLine = lines[j];
          if (!nextLine.trim() || /^(?:#{1,6}\s+|===|---)/.test(nextLine.trim())) break;
          if (otherRes.some((or) => or.test(nextLine))) break;
          nums.push(...extractNums(nextLine));
        }
      }
      scaleNumbers[scale].push(...nums);
    }
  }

  return {
    has32k,
    has64k,
    has128k,
    hasCompile,
    hasStep,
    hasMask,
    numbers,
    scaleNumbers,
    hasNaNOrInf: /\b(?:NaN|Infinity|-Infinity)\b/.test(output),
  };
}

function walkNonE2eFiles(rootDir, exts) {
  const results = [];
  const skipDirs = new Set([".git", "_build", ".mooncakes", "target", "node_modules", "e2e", ".agents"]);
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (skipDirs.has(entry.name)) continue;
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(full);
      } else if (exts.some((ext) => entry.name.endsWith(ext))) {
        results.push(full);
      }
    }
  };
  walk(rootDir);
  return results.sort();
}

function assertMoonTestOutputCount(stdout, minCount = 36) {
  const m = /Total tests:\s*(\d+),\s*passed:\s*(\d+),\s*failed:\s*(\d+)/.exec(stdout);
  assert.ok(m, `Could not parse MoonBit test summary from output:\n${stdout}`);
  const total = Number(m[1]);
  const passed = Number(m[2]);
  const failed = Number(m[3]);
  assert.ok(total >= minCount, `Expected >= ${minCount} root tests, got ${total}`);
  assert.equal(failed, 0, `Expected 0 failed root tests, got ${failed}:\n${stdout}`);
  assert.equal(passed, total, `Expected passed === total (${passed} vs ${total})`);
  assert.ok(
    !/moon-gbnf-e2e/.test(stdout),
    `Root moon test unexpectedly executed moon-gbnf-e2e:\n${stdout}`,
  );
  return { total, passed, failed };
}

// ============================================================================
// F7 — 32k-128k Benchmark Suite & README Table (6 Node tests)
// ============================================================================

export async function test_f7_cli_bench_outputs_metrics(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const res = ctx.runCmd(ctx.moonBin, ["run", "-q", "cmd", "--", "bench"], {
    cwd: rootDir,
    timeoutMs: 180000,
  });
  assert.equal(res.code, 0, `moon run -q cmd -- bench failed:\n${res.stdout}\n${res.stderr}`);
  assert.ok(
    !res.stdout.includes("=== moon-gbnf Demo"),
    `M2 pending: cmd bench fell back to static demo banner:\n${res.stdout}`,
  );
  const metrics = extractBenchMetrics(res.stdout);
  assert.ok(
    metrics.has32k && metrics.has64k && metrics.has128k,
    `cmd bench must report 32k, 64k, and 128k vocab metrics:\n${res.stdout}`,
  );
  for (const scale of ["32k", "64k", "128k"]) {
    const nums = metrics.scaleNumbers[scale];
    assert.ok(
      nums.length >= 1 && nums.every((n) => Number.isFinite(n) && n > 0),
      `cmd bench must report positive numeric timing/throughput metrics on ${scale} line/section, got ${JSON.stringify(nums)}:\n${res.stdout}`,
    );
  }
  assert.ok(metrics.hasCompile, `cmd bench missing compile time metric:\n${res.stdout}`);
  assert.ok(metrics.hasStep, `cmd bench missing per-step validation metric:\n${res.stdout}`);
  assert.ok(metrics.hasMask, `cmd bench missing mask_vocab throughput metric:\n${res.stdout}`);
  assert.ok(!metrics.hasNaNOrInf, `cmd bench emitted NaN/Infinity:\n${res.stdout}`);
  assert.ok(
    metrics.numbers.length >= 3 && metrics.numbers.every((n) => Number.isFinite(n) && n > 0),
    `cmd bench must report positive numeric timings/throughput, got ${JSON.stringify(metrics.numbers)}:\n${res.stdout}`,
  );
  return { ok: true, details: { numbersCount: metrics.numbers.length } };
}

export async function test_f7_readme_benchmark_table_present(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const readmePath = path.join(rootDir, "README.md");
  assert.ok(fs.existsSync(readmePath), `Missing README.md at ${readmePath}`);
  const readme = fs.readFileSync(readmePath, "utf8");
  const parsed = parseBenchmarkTable(readme);
  assert.ok(
    parsed.foundSection,
    "M2 pending: README.md does not contain a Benchmark / 性能 section",
  );
  assert.ok(
    parsed.hasTable && parsed.rows.length >= 3,
    "M2 pending: README.md benchmark section missing Markdown table with >= 3 data rows (32k, 64k, 128k)",
  );
  const rowStrings = parsed.rows.map((r) => r.join(" | "));
  const tableBlob = [parsed.headers.join(" | "), ...rowStrings].join("\n");
  assert.ok(
    rowStrings.some((r) => /\b(?:32,?768|32k)\b/i.test(r)) &&
      rowStrings.some((r) => /\b(?:65,?536|64k)\b/i.test(r)) &&
      rowStrings.some((r) => /\b(?:128,?000|128k)\b/i.test(r)),
    `README.md benchmark table must cover 32k, 64k, and 128k rows:\n${tableBlob}`,
  );
  const headerText = parsed.headers.join(" ");
  assert.ok(
    /(compil|编译)/i.test(headerText) || /(compil|编译)/i.test(parsed.rawSection),
    "README.md benchmark section missing compilation time metric",
  );
  assert.ok(
    /(step|valid|增量|decode)/i.test(headerText) || /(step|valid|增量)/i.test(parsed.rawSection),
    "README.md benchmark section missing per-step validation metric",
  );
  assert.ok(
    /(mask|throughput|吞吐|tok\/s|tokens\/s)/i.test(headerText) || /(mask|tok\/s)/i.test(parsed.rawSection),
    "README.md benchmark section missing mask_vocab throughput/latency metric",
  );
  return { ok: true, details: { rows: parsed.rows.length, headers: parsed.headers } };
}

export async function test_f7_repo_benchmark_suite_passes(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  let interactiveMs = null;

  await withIsolatedTargetDir(args, async (tmpTarget) => {
    const checkRes = ctx.runCmd(
      ctx.moonBin,
      ["check", "-d", "--no-mbti", "--target-dir", tmpTarget],
      { cwd: rootDir, timeoutMs: 120000 },
    );
    assert.equal(checkRes.code, 0, `root moon check failed:\n${checkRes.stdout}\n${checkRes.stderr}`);

    // Measure interactive timing of MoonBit E3-F7-T1-02 when e2e/platform exists
    if (fs.existsSync(path.join(rootDir, "e2e", "platform"))) {
      const e2eTmp = path.join(tmpTarget, "e2e-target");
      // Separate cold native compilation from interactive test execution
      const buildRes = ctx.runCmd(
        ctx.moonBin,
        [
          "-C",
          "e2e",
          "test",
          "--build-only",
          "-p",
          "eprogressing/moon-gbnf-e2e/platform",
          "--target",
          "native",
          "--target-dir",
          e2eTmp,
        ],
        { cwd: rootDir, timeoutMs: 180000 },
      );
      assert.equal(buildRes.code, 0, `E3-F7-T1-02 native build failed:\n${buildRes.stdout}\n${buildRes.stderr}`);

      const t0 = performance.now();
      const e2eRes = ctx.runCmd(
        ctx.moonBin,
        [
          "-C",
          "e2e",
          "test",
          "-p",
          "eprogressing/moon-gbnf-e2e/platform",
          "-f",
          "E3-F7-T1-02*",
          "--target",
          "native",
          "--target-dir",
          e2eTmp,
        ],
        { cwd: rootDir, timeoutMs: 180000 },
      );
      interactiveMs = Math.round(performance.now() - t0);
      assert.equal(e2eRes.code, 0, `E3-F7-T1-02 native timing check failed:\n${e2eRes.stdout}\n${e2eRes.stderr}`);
      assert.match(
        `${e2eRes.stdout}\n${e2eRes.stderr}`,
        /Total tests:\s*1,\s*passed:\s*1,\s*failed:\s*0/,
        `E3-F7-T1-02 filter must execute exactly 1 passing test:\n${e2eRes.stdout}\n${e2eRes.stderr}`,
      );
      assert.ok(
        interactiveMs < 60000,
        `E3-F7-T1-02 native execution exceeded interactive 60s bound: ${interactiveMs}ms`,
      );
    }

    // Require an actual executable benchmark in rootDir (`moon bench` OR `cmd bench`)
    const benchRes = ctx.runCmd(
      ctx.moonBin,
      ["bench", "--target", "native", "--target-dir", tmpTarget],
      { cwd: rootDir, timeoutMs: 180000 },
    );
    const benchOut = `${benchRes.stdout}\n${benchRes.stderr}`;
    const hasMoonBenchExec =
      benchRes.code === 0 &&
      /(?:time|mean|median|µs|us|ns|ms|bench)/i.test(benchOut) &&
      !/0 tests|no bench/i.test(benchOut) &&
      benchRes.stdout.trim().length > 0;

    const cliBenchRes = ctx.runCmd(
      ctx.moonBin,
      ["run", "-q", "cmd", "--", "bench"],
      { cwd: rootDir, timeoutMs: 180000 },
    );
    const cliMetrics = extractBenchMetrics(cliBenchRes.stdout);
    const hasCliBenchExec =
      cliBenchRes.code === 0 &&
      !cliBenchRes.stdout.includes("=== moon-gbnf Demo") &&
      cliMetrics.has32k &&
      cliMetrics.has128k &&
      cliMetrics.numbers.length >= 3;

    assert.ok(
      hasMoonBenchExec || hasCliBenchExec,
      `M2 pending: no executable 32k-128k benchmark suite (moon bench or cmd -- bench) ran successfully.\n` +
        `moon bench (code=${benchRes.code}): ${benchOut.slice(0, 400)}\n` +
        `cmd bench (code=${cliBenchRes.code}): ${cliBenchRes.stdout.slice(0, 400)}`,
    );
  });

  return { ok: true, details: { interactiveMs } };
}

export async function test_f7_readme_table_non_placeholder(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const readmePath = path.join(rootDir, "README.md");
  assert.ok(fs.existsSync(readmePath), `Missing README.md at ${readmePath}`);
  const parsed = parseBenchmarkTable(fs.readFileSync(readmePath, "utf8"));
  assert.ok(
    parsed.hasTable && parsed.rows.length >= 2,
    "M2 pending: README.md benchmark table missing or has fewer than 2 rows",
  );

  const placeholderRe = /\b(?:TBD|TODO|N\/A|XX+|placeholder|NaN|Infinity)\b|\?\?\?/i;
  const unitMetricRe =
    /(?:^|[^A-Za-z0-9_.])(-?\d[\d,]*(?:\.\d+)?)\s*(?:[kKmM]\s*)?(?:ms|µs|us|ns|s\b|tok|tokens)/gi;
  for (let rIdx = 0; rIdx < parsed.rows.length; rIdx += 1) {
    const row = parsed.rows[rIdx];
    for (let cIdx = 0; cIdx < row.length; cIdx += 1) {
      const cell = row[cIdx];
      const header = String(parsed.headers[cIdx] ?? "");
      const isVocabCol =
        /(?:vocab|词表|scale|size)/i.test(header) &&
        !/(?:time|latency|throughput|tok\/s|tokens\/s|ms|µs|us)/i.test(header);

      assert.ok(
        cell.length > 0 && cell !== "--" && cell !== "..." && cell !== "-",
        `Empty/placeholder benchmark cell at row ${rIdx + 1}, col ${cIdx + 1}: ${JSON.stringify(cell)}`,
      );
      assert.ok(
        !placeholderRe.test(cell),
        `Placeholder or NaN/Infinity value in benchmark cell (${rIdx + 1},${cIdx + 1}): ${JSON.stringify(cell)}`,
      );
      const numMatch =
        /^(-?\d+(?:\.\d+)?)\s*(?:[kKmM]\s*)?(?:ms|µs|us|ns|s|tok\/s|tokens\/s|tokens\/sec)?$/i.exec(
          cell.replaceAll(",", ""),
        );
      if (numMatch) {
        const val = Number(numMatch[1]);
        assert.ok(
          Number.isFinite(val) && val > 0,
          `Benchmark metric must be strictly positive, got ${JSON.stringify(cell)} at row ${rIdx + 1}`,
        );
      }
      if (!isVocabCol) {
        for (const m of cell.matchAll(unitMetricRe)) {
          const val = Number(m[1].replaceAll(",", ""));
          assert.ok(
            Number.isFinite(val) && val > 0,
            `Benchmark metric token must be strictly positive, got ${JSON.stringify(cell)} (value ${m[1]}) at row ${rIdx + 1}`,
          );
        }
      }
    }
  }
  return { ok: true, details: { verifiedRows: parsed.rows.length } };
}

export async function test_f7_cli_bench_determinism_and_no_nan(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const run1 = ctx.runCmd(ctx.moonBin, ["run", "-q", "cmd", "--", "bench"], {
    cwd: rootDir,
    timeoutMs: 180000,
  });
  const run2 = ctx.runCmd(ctx.moonBin, ["run", "-q", "cmd", "--", "bench"], {
    cwd: rootDir,
    timeoutMs: 180000,
  });
  for (const [label, r] of [["run1", run1], ["run2", run2]]) {
    assert.equal(r.code, 0, `${label} cmd bench failed:\n${r.stdout}\n${r.stderr}`);
    assert.ok(
      !r.stdout.includes("=== moon-gbnf Demo"),
      `M2 pending (${label}): cmd bench fell back to static demo banner`,
    );
    const m = extractBenchMetrics(r.stdout);
    assert.ok(!m.hasNaNOrInf, `${label} emitted NaN/Infinity:\n${r.stdout}`);
    assert.ok(!/\bnull\b/i.test(r.stdout), `${label} emitted null:\n${r.stdout}`);
    assert.ok(
      m.numbers.length >= 3 && m.numbers.every((n) => Number.isFinite(n) && n > 0),
      `${label} must have positive finite timings/throughput, got ${JSON.stringify(m.numbers)}`,
    );
  }
  const m1 = extractBenchMetrics(run1.stdout);
  const m2 = extractBenchMetrics(run2.stdout);
  assert.equal(m1.has32k, m2.has32k, "32k row presence differed between runs");
  assert.equal(m1.has64k, m2.has64k, "64k row presence differed between runs");
  assert.equal(m1.has128k, m2.has128k, "128k row presence differed between runs");
  assert.ok(m1.has32k && m1.has128k, "Both runs must include 32k and 128k metrics");
  return { ok: true, details: { run1Metrics: m1.numbers.length, run2Metrics: m2.numbers.length } };
}

export async function test_f7_cli_and_readme_metric_consistency(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  // Require executable benchmark target/subcommand (prevents hardcoded static README numbers)
  const benchFiles = walkNonE2eFiles(rootDir, [".mbt"]).filter(
    (f) => f.endsWith("_bench_test.mbt") || f.includes(`${path.sep}bench${path.sep}`),
  );
  const cliBench = ctx.runCmd(ctx.moonBin, ["run", "-q", "cmd", "--", "bench"], {
    cwd: rootDir,
    timeoutMs: 180000,
  });
  const cliValid =
    cliBench.code === 0 &&
    !cliBench.stdout.includes("=== moon-gbnf Demo") &&
    extractBenchMetrics(cliBench.stdout).numbers.length >= 3;
  assert.ok(
    cliValid || benchFiles.length > 0,
    "M2 pending: executable benchmark (cmd bench or *_bench_test.mbt) required alongside README table",
  );
  assert.ok(cliValid, `cmd bench must succeed with real metrics:\n${cliBench.stdout}\n${cliBench.stderr}`);

  const readmePath = path.join(rootDir, "README.md");
  assert.ok(fs.existsSync(readmePath), "Missing README.md");
  const parsed = parseBenchmarkTable(fs.readFileSync(readmePath, "utf8"));
  assert.ok(parsed.hasTable && parsed.rows.length >= 2, "README.md missing benchmark table");

  const cliMetrics = extractBenchMetrics(cliBench.stdout);
  assert.ok(
    cliMetrics.has32k && cliMetrics.has64k && cliMetrics.has128k,
    "CLI bench output missing 32k/64k/128k",
  );

  const rowStrings = parsed.rows.map((r) => r.join(" | "));
  assert.ok(
    rowStrings.some((r) => /\b(?:32,?768|32k)\b/i.test(r)) &&
      rowStrings.some((r) => /\b(?:65,?536|64k)\b/i.test(r)) &&
      rowStrings.some((r) => /\b(?:128,?000|128k)\b/i.test(r)),
    "README.md benchmark table must include 32k, 64k, and 128k rows",
  );

  const headers = parsed.headers.map((h) => h.trim());
  const maskLatencyColIdx = headers.findIndex(
    (h) =>
      /(?:mask|掩码)/i.test(h) &&
      /(?:latency|time|耗时|\bms\b|\bµs\b|\bus\b)/i.test(h) &&
      !/(?:compil|step)/i.test(h),
  );
  const throughputColIdx = headers.findIndex((h) =>
    /(?:throughput|tok\/s|tokens\/s|tokens\/sec|吞吐)/i.test(h),
  );

  // Check dimensional consistency between mask latency and tokens/sec in README rows when explicit mask-latency column exists
  const msRe = /(\d[\d,]*(?:\.\d+)?)\s*(ms|µs|us)\b/i;
  const tpsRe = /(\d[\d,]*(?:\.\d+)?)\s*(?:([km])\s*)?(?:tok(?:ens)?\/s(?:ec)?)\b/i;
  const vocabRe = /\b(32,?768|65,?536|128,?000|32k|64k|128k)\b/i;

  for (const row of parsed.rows) {
    const rowStr = row.join(" | ");
    const vm = vocabRe.exec(rowStr);
    if (!vm) continue;
    const rawV = vm[1].toLowerCase().replaceAll(",", "");
    const vocabSize =
      rawV === "32k" ? 32768 : rawV === "64k" ? 65536 : rawV === "128k" ? 128000 : Number(rawV);

    let latencySec = null;
    if (maskLatencyColIdx !== -1 && maskLatencyColIdx < row.length) {
      const mm = msRe.exec(row[maskLatencyColIdx]);
      if (mm) {
        const val = Number(mm[1].replaceAll(",", ""));
        const unit = mm[2].toLowerCase();
        const sec = unit === "ms" ? val / 1000 : val / 1_000_000;
        if (sec > 0) latencySec = sec;
      }
    }

    let tps = null;
    const parseTpsCell = (cell) => {
      const tm = tpsRe.exec(cell);
      if (!tm) return null;
      const rawT = Number(tm[1].replaceAll(",", ""));
      const multChar = (tm[2] ?? "").toLowerCase();
      const scale = multChar === "m" ? 1_000_000 : multChar === "k" ? 1_000 : 1;
      return rawT * scale;
    };
    if (throughputColIdx !== -1 && throughputColIdx < row.length) {
      tps = parseTpsCell(row[throughputColIdx]);
    } else {
      for (const cell of row) {
        const parsedTps = parseTpsCell(cell);
        if (parsedTps !== null) tps = parsedTps;
      }
    }

    if (latencySec !== null && tps !== null && tps > 0) {
      const implied = vocabSize / latencySec;
      const ratio = implied / tps;
      assert.ok(
        ratio >= 0.05 && ratio <= 20,
        `Dimensional mismatch in README row "${rowStr}": vocab=${vocabSize}, latencySec=${latencySec}, reported tps=${tps}, implied=${implied}`,
      );
    }
  }
  return { ok: true, details: { benchFiles: benchFiles.length, readmeRows: parsed.rows.length } };
}

// ============================================================================
// F8 — Browser Playground & JS/WASM Bridge (12 Node tests)
// ============================================================================

export async function test_f8_bridge_esm_build_and_exports(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);
  return {
    ok: true,
    details: {
      exports: ["compile_gbnf_playground", "compile_schema_playground", "step_decode_playground"].filter(
        (k) => typeof mod[k] === "function",
      ),
    },
  };
}

export async function test_f8_compile_gbnf_valid(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);
  const res = callBridgeJson(
    mod.compile_gbnf_playground,
    'root ::= "hello" [ ]+ ("world" | "moon")',
  );
  assert.equal(res.ok, true, `Expected ok=true, got ${JSON.stringify(res)}`);
  assert.ok(Array.isArray(res.errors), "Expected errors array");
  const errItems = res.errors.filter((e) => String(e.severity ?? "error").toLowerCase() === "error");
  assert.equal(errItems.length, 0, `Expected 0 error items, got ${JSON.stringify(errItems)}`);
  assert.ok(Array.isArray(res.rules) && res.rules.length >= 1, "Expected non-empty rules array");
  const hasRootRule = res.rules.some((r) =>
    typeof r === "string" ? r === "root" : r && typeof r === "object" && r.name === "root",
  );
  assert.ok(hasRootRule, `Expected res.rules to include "root", got ${JSON.stringify(res.rules)}`);
  assert.ok(
    typeof res.formatted === "string" &&
      res.formatted.includes("root") &&
      res.formatted.includes("::="),
    `Expected formatted GBNF string, got ${JSON.stringify(res.formatted)}`,
  );
  const recompile = callBridgeJson(mod.compile_gbnf_playground, res.formatted);
  assert.equal(recompile.ok, true, "Re-compiling formatted output must succeed");
  return { ok: true };
}

export async function test_f8_compile_schema_valid_with_m1_features(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);
  const schema = JSON.stringify({
    allOf: [
      {
        type: "object",
        properties: {
          tag: { type: "string", pattern: "^[a-z]{2,5}$" },
          count: { type: "integer", minimum: 1, maximum: 99 },
        },
        required: ["tag", "count"],
        additionalProperties: false,
      },
    ],
  });
  const res = callBridgeJson(mod.compile_schema_playground, schema);
  assert.equal(res.ok, true, `Expected schema compile ok=true, got ${JSON.stringify(res)}`);
  assert.ok(
    typeof res.gbnf === "string" && res.gbnf.includes("root ::="),
    `Expected compiled GBNF with root ::=, got ${JSON.stringify(res.gbnf)}`,
  );
  assert.ok(Array.isArray(res.errors) && res.errors.length === 0, `Unexpected errors: ${JSON.stringify(res.errors)}`);
  assert.ok(Array.isArray(res.rules) && res.rules.length >= 1, "Expected non-empty rules");
  const gbnfCheck = callBridgeJson(mod.compile_gbnf_playground, res.gbnf);
  assert.equal(gbnfCheck.ok, true, "Generated GBNF must compile cleanly via compile_gbnf_playground");

  const validStep = callBridgeJson(
    mod.step_decode_playground,
    res.gbnf,
    "gbnf",
    '{"tag":"ab","count":42}',
    "[]",
  );
  assert.equal(
    validStep.ok,
    true,
    `step_decode_playground failed on compiled schema GBNF: ${JSON.stringify(validStep)}`,
  );
  assert.equal(
    validStep.accepted,
    true,
    `Expected conforming M1 payload to be accepted: ${JSON.stringify(validStep)}`,
  );
  assert.equal(
    validStep.is_complete,
    true,
    `Expected conforming M1 payload to be complete: ${JSON.stringify(validStep)}`,
  );

  for (const [label, badInput] of [
    ["pattern_uppercase_violation", '{"tag":"AB","count":42}'],
    ["maximum_violation", '{"tag":"ab","count":100}'],
    ["additional_properties_violation", '{"tag":"ab","count":42,"extra":1}'],
  ]) {
    const badStep = callBridgeJson(mod.step_decode_playground, res.gbnf, "gbnf", badInput, "[]");
    assert.equal(badStep.ok, true, `[${label}] step_decode_playground failed: ${JSON.stringify(badStep)}`);
    assert.ok(
      badStep.accepted === false || badStep.is_complete === false,
      `[${label}] M1 violation ${badInput} must be rejected or incomplete, got ${JSON.stringify(badStep)}`,
    );
  }
  return { ok: true };
}

export async function test_f8_step_decode_incremental_and_mask(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);
  const vocab = ["<eos>", "{\"ok\":", "true", "false", "null", "}"];
  const vocabJson = JSON.stringify(vocab);
  const sources = [
    ["gbnf", 'root ::= "{\\"ok\\":" ("true" | "false") "}"'],
    [
      "schema",
      JSON.stringify({
        type: "object",
        properties: { ok: { type: "boolean" } },
        required: ["ok"],
        additionalProperties: false,
      }),
    ],
  ];

  const coversCp = (ranges, cp) =>
    Array.isArray(ranges) && ranges.some((r) => r.start <= cp && cp <= r.end);
  const assertMaskedIdentities = (stepRes, stepLabel) => {
    assert.equal(
      stepRes.masked_tokens.length,
      vocab.length,
      `[${stepLabel}] expected ${vocab.length} masked_tokens`,
    );
    for (let i = 0; i < vocab.length; i += 1) {
      assert.equal(
        stepRes.masked_tokens[i].id,
        i,
        `[${stepLabel}] masked_tokens[${i}].id mismatch: ${JSON.stringify(stepRes.masked_tokens[i])}`,
      );
      assert.equal(
        stepRes.masked_tokens[i].token,
        vocab[i],
        `[${stepLabel}] masked_tokens[${i}].token mismatch: ${JSON.stringify(stepRes.masked_tokens[i])}`,
      );
    }
  };

  for (const [mode, source] of sources) {
    const s0 = callBridgeJson(mod.step_decode_playground, source, mode, "", vocabJson);
    assert.equal(s0.ok, true, `[${mode} step 0] ok must be true: ${JSON.stringify(s0)}`);
    assert.equal(s0.accepted, true);
    assert.equal(s0.valid_prefix_len, 0);
    assert.equal(s0.is_complete, false);
    assert.ok(s0.active_stacks >= 1);
    assert.ok(
      coversCp(s0.allowed_ranges, 123),
      `[${mode} step 0] allowed_ranges must cover '{' (123): ${JSON.stringify(s0.allowed_ranges)}`,
    );
    assert.ok(
      typeof s0.next_chars_preview === "string" && s0.next_chars_preview.includes("{"),
      `[${mode} step 0] next_chars_preview must include '{': ${JSON.stringify(s0.next_chars_preview)}`,
    );
    assertMaskedIdentities(s0, `${mode} step 0`);
    assert.equal(s0.masked_tokens[0].allowed, false);
    assert.equal(s0.masked_tokens[1].allowed, true);
    assert.equal(s0.masked_tokens[4].allowed, false);

    const s1 = callBridgeJson(mod.step_decode_playground, source, mode, '{"ok":', vocabJson);
    assert.equal(s1.ok, true);
    assert.equal(s1.accepted, true);
    assert.equal(s1.valid_prefix_len, 6);
    assert.equal(s1.is_complete, false);
    assert.ok(
      coversCp(s1.allowed_ranges, 116) && coversCp(s1.allowed_ranges, 102),
      `[${mode} step 1] allowed_ranges must cover 't' (116) and 'f' (102): ${JSON.stringify(s1.allowed_ranges)}`,
    );
    assert.ok(
      !coversCp(s1.allowed_ranges, 110) && !coversCp(s1.allowed_ranges, 125),
      `[${mode} step 1] allowed_ranges must NOT cover 'n' (110) or '}' (125): ${JSON.stringify(s1.allowed_ranges)}`,
    );
    assert.ok(
      typeof s1.next_chars_preview === "string" &&
        s1.next_chars_preview.includes("t") &&
        s1.next_chars_preview.includes("f"),
      `[${mode} step 1] next_chars_preview must include 't' and 'f': ${JSON.stringify(s1.next_chars_preview)}`,
    );
    assertMaskedIdentities(s1, `${mode} step 1`);
    assert.equal(s1.masked_tokens[0].allowed, false);
    assert.equal(s1.masked_tokens[2].allowed, true);
    assert.equal(s1.masked_tokens[3].allowed, true);
    assert.equal(s1.masked_tokens[4].allowed, false);

    const s2 = callBridgeJson(mod.step_decode_playground, source, mode, '{"ok":true}', vocabJson);
    assert.equal(s2.ok, true);
    assert.equal(s2.accepted, true);
    assert.equal(s2.valid_prefix_len, 11);
    assert.equal(s2.is_complete, true);
    assertMaskedIdentities(s2, `${mode} step 2`);
    assert.equal(s2.masked_tokens[0].allowed, true);
  }
  return { ok: true };
}

function stripUiComments(content, ext) {
  const src = String(content ?? "");
  const lower = ext.toLowerCase();
  if (lower === ".css") {
    return src.replace(/\/\*[\s\S]*?\*\//g, "");
  }
  const stripJsComments = (js) => {
    let out = "";
    let i = 0;
    const n = js.length;
    while (i < n) {
      const ch = js[i];
      const next = i + 1 < n ? js[i + 1] : "";
      if (ch === "/" && next === "/") {
        while (i < n && js[i] !== "\n") i += 1;
        continue;
      }
      if (ch === "/" && next === "*") {
        i += 2;
        while (i < n && !(js[i] === "*" && js[i + 1] === "/")) i += 1;
        i += 2;
        continue;
      }
      if (ch === '"' || ch === "'" || ch === "`") {
        const quote = ch;
        out += ch;
        i += 1;
        while (i < n) {
          const c = js[i];
          out += c;
          if (c === "\\" && i + 1 < n) {
            out += js[i + 1];
            i += 2;
            continue;
          }
          i += 1;
          if (c === quote) break;
        }
        continue;
      }
      out += ch;
      i += 1;
    }
    return out;
  };
  if (lower === ".js" || lower === ".mjs") {
    return stripJsComments(src);
  }
  return src
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(
      /(<script\b[^>]*>)([\s\S]*?)(<\/script>)/gi,
      (_, open, body, close) => `${open}${stripJsComments(body)}${close}`,
    )
    .replace(
      /(<style\b[^>]*>)([\s\S]*?)(<\/style>)/gi,
      (_, open, body, close) => `${open}${body.replace(/\/\*[\s\S]*?\*\//g, "")}${close}`,
    );
}

export async function test_f8_static_playground_ui_and_pages_config(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const webDir = path.join(rootDir, "web");
  const docsDir = path.join(rootDir, "docs");
  const pagesYml = path.join(rootDir, ".github", "workflows", "pages.yml");

  const uiDir = fs.existsSync(webDir) ? webDir : fs.existsSync(docsDir) ? docsDir : null;
  assert.ok(
    uiDir,
    "M3 pending: neither web/ nor docs/ static Playground directory exists",
  );
  if (uiDir === webDir) {
    assert.ok(
      fs.existsSync(pagesYml),
      "M3 pending: web/ exists without .github/workflows/pages.yml",
    );
  }

  const indexHtmlPath = path.join(uiDir, "index.html");
  assert.ok(fs.existsSync(indexHtmlPath), `Missing ${path.relative(rootDir, indexHtmlPath)}`);

  const assetContents = [];
  const htmlContents = [];
  const walkUi = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walkUi(full);
      else if (/\.(html|js|mjs|css)$/i.test(entry.name)) {
        const ext = path.extname(entry.name);
        const stripped = stripUiComments(fs.readFileSync(full, "utf8"), ext);
        assetContents.push(stripped);
        if (ext.toLowerCase() === ".html") {
          htmlContents.push(stripped);
        }
      }
    }
  };
  walkUi(uiDir);
  const combined = assetContents.join("\n");
  const combinedHtml = htmlContents.join("\n");

  for (const fnName of [
    "compile_gbnf_playground",
    "compile_schema_playground",
    "step_decode_playground",
  ]) {
    assert.ok(
      combined.includes(fnName),
      `Static Playground UI in ${path.basename(uiDir)}/ does not reference ${fnName}`,
    );
  }
  const interactiveControls = combinedHtml.match(/<(?:textarea|input|select)\b[^>]*>/gi) ?? [];
  const textEntryControls = interactiveControls.filter((tag) => {
    if (/^<select\b/i.test(tag)) return false;
    const typeMatch = /\btype\s*=\s*["']?([a-z0-9_-]+)["']?/i.exec(tag);
    if (
      typeMatch &&
      ["button", "submit", "reset", "hidden", "checkbox", "radio", "file", "range", "color"].includes(
        typeMatch[1].toLowerCase(),
      )
    ) {
      return false;
    }
    return true;
  });
  const editableMatches = combinedHtml.match(/\bcontenteditable(?:\s*=\s*["']?true["']?)?/gi) ?? [];
  assert.ok(
    interactiveControls.length >= 2 && textEntryControls.length + editableMatches.length >= 2,
    `Static Playground UI must provide dual-panel interactive controls (>=2 distinct inputs covering grammar/schema and test text), found ${interactiveControls.length} controls (${textEntryControls.length} text entries)`,
  );
  assert.ok(
    /(schema|json.?schema)/i.test(combined) && /gbnf/i.test(combined),
    "Static Playground UI must support both JSON Schema and GBNF input",
  );
  assert.ok(
    /(next_chars_preview|allowed_ranges|valid.?char|char)/i.test(combined) &&
      /(masked_tokens|mask)/i.test(combined),
    "Static Playground UI must display next valid chars and token mask results",
  );

  if (fs.existsSync(pagesYml)) {
    const pagesText = fs.readFileSync(pagesYml, "utf8");
    assert.ok(
      /(deploy-pages|gh-pages)/i.test(pagesText),
      ".github/workflows/pages.yml missing GitHub Pages deployment action",
    );
    assert.ok(
      /\bmoon\s+build\b[^\n]*--target(?:\s+|=)js\b/.test(pagesText),
      ".github/workflows/pages.yml missing moon build --target js step",
    );
  }
  return { ok: true, details: { uiDir: path.basename(uiDir) } };
}

export async function test_f8_compile_gbnf_left_recursion_and_undefined_rule_spans(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);

  const lrGrammar = 'root ::= expr\nws ::= [ ]*\nexpr ::= expr "+" "1" | "1"';
  const lrRes = callBridgeJson(mod.compile_gbnf_playground, lrGrammar);
  assert.equal(lrRes.ok, false, `Expected left recursion ok=false, got ${JSON.stringify(lrRes)}`);
  assert.ok(Array.isArray(lrRes.errors) && lrRes.errors.length >= 1, "Expected left-recursion error");
  const lrErr = lrRes.errors.find((e) => /LeftRecursion/i.test(String(e.code ?? "")));
  assert.ok(lrErr, `Expected LeftRecursion error code, got ${JSON.stringify(lrRes.errors)}`);
  assert.equal(String(lrErr.severity).toLowerCase(), "error");
  assert.equal(lrErr.rule, "expr", `Expected rule="expr", got ${JSON.stringify(lrErr)}`);
  assert.equal(lrErr.line, 3, `Expected line=3 for expr rule, got ${JSON.stringify(lrErr)}`);
  assert.ok(typeof lrErr.col === "number" && lrErr.col >= 1, `Expected col >= 1, got ${JSON.stringify(lrErr)}`);

  const undefGrammar = 'root ::= "a" missing_rule';
  const undefRes = callBridgeJson(mod.compile_gbnf_playground, undefGrammar);
  assert.equal(undefRes.ok, false, `Expected undefined rule ok=false, got ${JSON.stringify(undefRes)}`);
  const undefErr = (undefRes.errors ?? []).find((e) => /UndefinedRule/i.test(String(e.code ?? "")));
  assert.ok(undefErr, `Expected UndefinedRule error code, got ${JSON.stringify(undefRes.errors)}`);
  assert.equal(undefErr.rule, "root");
  assert.equal(undefErr.line, 1);
  assert.ok(typeof undefErr.col === "number" && undefErr.col >= 1);
  assert.ok(
    String(undefErr.message ?? "").includes("missing_rule"),
    `Expected message to mention missing_rule, got ${JSON.stringify(undefErr)}`,
  );
  return { ok: true };
}

export async function test_f8_compile_gbnf_syntax_and_empty_errors_no_throw(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);
  for (const [label, src] of [
    ["syntax_error", 'root ::= ("unclosed'],
    ["empty_grammar", ""],
    ["missing_root", 'item ::= "a"'],
    ["empty_char_class", "root ::= []"],
  ]) {
    const res = callBridgeJson(mod.compile_gbnf_playground, src);
    assert.equal(res.ok, false, `[${label}] expected ok=false, got ${JSON.stringify(res)}`);
    assert.ok(
      Array.isArray(res.errors) && res.errors.length >= 1,
      `[${label}] expected >=1 errors, got ${JSON.stringify(res)}`,
    );
    assert.ok(
      typeof res.errors[0].message === "string" && res.errors[0].message.length > 0,
      `[${label}] expected non-empty error message`,
    );
    if (label === "syntax_error" || label === "empty_char_class") {
      assert.ok(
        typeof res.errors[0].line === "number" && res.errors[0].line >= 1,
        `[${label}] expected line >= 1, got ${JSON.stringify(res.errors[0])}`,
      );
    }
  }
  return { ok: true };
}

export async function test_f8_compile_schema_invalid_and_unsupported_no_throw(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);
  for (const [label, schema] of [
    ["invalid_json", "{not json"],
    ["backreference", JSON.stringify({ type: "string", pattern: "(a)\\1" })],
    ["lookahead", JSON.stringify({ type: "string", pattern: "(?=a)b" })],
    ["unsatisfiable_bounds", JSON.stringify({ type: "integer", minimum: 10, maximum: 5 })],
  ]) {
    const res = callBridgeJson(mod.compile_schema_playground, schema);
    assert.equal(res.ok, false, `[${label}] expected ok=false, got ${JSON.stringify(res)}`);
    assert.ok(
      Array.isArray(res.errors) && res.errors.length >= 1,
      `[${label}] expected >=1 error, got ${JSON.stringify(res)}`,
    );
    assert.ok(
      typeof res.errors[0].message === "string" && res.errors[0].message.length > 0,
      `[${label}] expected non-empty error message`,
    );
  }
  return { ok: true };
}

export async function test_f8_step_decode_rejected_char_and_valid_prefix_len(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);
  const gbnf = 'root ::= "{\\"ok\\":" ("true" | "false") "}"';
  const vocabJson = JSON.stringify(["<eos>", "{\"ok\":", "true", "false", "}"]);

  const r0 = callBridgeJson(mod.step_decode_playground, gbnf, "gbnf", "X", vocabJson);
  assert.equal(r0.ok, true);
  assert.equal(r0.accepted, false);
  assert.equal(r0.valid_prefix_len, 0);
  assert.equal(r0.is_complete, false);

  const rMid = callBridgeJson(mod.step_decode_playground, gbnf, "gbnf", '{"ok":truX}', vocabJson);
  assert.equal(rMid.ok, true);
  assert.equal(rMid.accepted, false);
  assert.equal(rMid.valid_prefix_len, 9);
  assert.equal(rMid.is_complete, false);
  return { ok: true };
}

export async function test_f8_step_decode_bad_inputs_and_vocab_json_boundary(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);
  const validGbnf = 'root ::= "ok"';

  for (const [label, source, mode, text, vocabJson] of [
    ["empty_source", "", "gbnf", "", "[]"],
    ["bad_mode", validGbnf, "bad_mode", "", "[]"],
    ["malformed_vocab", validGbnf, "gbnf", "", "{bad"],
    ["non_string_vocab", validGbnf, "gbnf", "", "[123]"],
  ]) {
    const res = callBridgeJson(mod.step_decode_playground, source, mode, text, vocabJson);
    assert.equal(res.ok, false, `[${label}] expected ok=false, got ${JSON.stringify(res)}`);
    assert.ok(
      typeof res.error === "string" && res.error.length > 0,
      `[${label}] expected non-empty error string, got ${JSON.stringify(res)}`,
    );
  }

  const emptyVocabRes = callBridgeJson(mod.step_decode_playground, validGbnf, "gbnf", "", "[]");
  assert.equal(emptyVocabRes.ok, true);
  assert.deepEqual(emptyVocabRes.masked_tokens, []);
  return { ok: true };
}

export async function test_f8_step_decode_unicode_multibyte_stepping(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mod = await loadPlaygroundBridge(ctx, rootDir, args);
  const gbnf = 'root ::= "café" | "日本語"';
  const vocabJson = JSON.stringify(["<eos>", "caf", "é", "日本", "語", "🚀"]);

  const pCafe = callBridgeJson(mod.step_decode_playground, gbnf, "gbnf", "caf", vocabJson);
  assert.equal(pCafe.ok, true);
  assert.equal(pCafe.accepted, true);
  assert.equal(pCafe.valid_prefix_len, 3);
  assert.equal(pCafe.is_complete, false);
  assert.ok(
    pCafe.allowed_ranges.some((r) => r.start <= 0xe9 && 0xe9 <= r.end),
    `Expected allowed_ranges to cover U+00E9 after "caf": ${JSON.stringify(pCafe.allowed_ranges)}`,
  );

  const fullCafe = callBridgeJson(mod.step_decode_playground, gbnf, "gbnf", "café", vocabJson);
  assert.equal(fullCafe.ok, true);
  assert.equal(fullCafe.accepted, true);
  assert.equal(fullCafe.is_complete, true);

  const pJp = callBridgeJson(mod.step_decode_playground, gbnf, "gbnf", "日本", vocabJson);
  assert.equal(pJp.ok, true);
  assert.equal(pJp.accepted, true);
  assert.equal(pJp.is_complete, false);
  assert.equal(pJp.masked_tokens[4].allowed, true); // "語"
  assert.equal(pJp.masked_tokens[5].allowed, false); // "🚀"

  const fullJp = callBridgeJson(mod.step_decode_playground, gbnf, "gbnf", "日本語", vocabJson);
  assert.equal(fullJp.ok, true);
  assert.equal(fullJp.accepted, true);
  assert.equal(fullJp.is_complete, true);
  return { ok: true };
}

export async function test_f8_playground_zero_ffi_and_package_cleanliness(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const pkgPath = path.join(rootDir, "playground_bridge", "moon.pkg");
  assert.ok(
    fs.existsSync(pkgPath),
    `M3 pending: missing playground_bridge/moon.pkg at ${pkgPath}`,
  );
  const pkgText = fs.readFileSync(pkgPath, "utf8");
  assert.ok(
    /pkgtype\s*\([^)]*kind\s*:\s*"foreign_library"/.test(pkgText),
    `playground_bridge/moon.pkg missing pkgtype(kind: "foreign_library"):\n${pkgText}`,
  );
  assert.ok(
    /"esm"/.test(pkgText),
    `playground_bridge/moon.pkg missing ESM link option:\n${pkgText}`,
  );

  const mbtFiles = fs
    .readdirSync(path.join(rootDir, "playground_bridge"))
    .filter((f) => f.endsWith(".mbt"));
  assert.ok(mbtFiles.length > 0, "No .mbt files in playground_bridge/");
  for (const f of mbtFiles) {
    const stripped = stripMoonBitCommentsAndStrings(
      fs.readFileSync(path.join(rootDir, "playground_bridge", f), "utf8"),
    );
    assert.ok(
      !/\bextern\b/.test(stripped),
      `FFI extern declaration found in playground_bridge/${f}`,
    );
  }

  await withIsolatedTargetDir(args, async (tmpTarget) => {
    const pkgList = ctx.runCmd(
      ctx.moonBin,
      ["package", "--list", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(pkgList.code, 0, `moon package --list failed:\n${pkgList.stdout}\n${pkgList.stderr}`);
    const parsed = parseMoonPackageList(`${pkgList.stdout}\n${pkgList.stderr}`);
    assert.ok(parsed.files.length >= 1, "Expected non-empty moon package --list output");
    const buildEntries = parsed.files.filter((p) => p.includes("_build/"));
    assert.equal(buildEntries.length, 0, `_build/ leaked into moon package --list: ${buildEntries.join(", ")}`);
  });
  return { ok: true };
}

// ============================================================================
// F9 — CLI Subcommands, /// Docs & README.md (12 Node tests)
// ============================================================================

export async function test_f9_cli_default_and_demo_subcommand(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  for (const cmdArgs of [["run", "-q", "cmd"], ["run", "-q", "cmd", "--", "demo"]]) {
    const res = ctx.runCmd(ctx.moonBin, cmdArgs, { cwd: rootDir });
    assert.equal(res.code, 0, `moon ${cmdArgs.join(" ")} failed:\n${res.stdout}\n${res.stderr}`);
    assert.ok(res.stdout.includes("moon-gbnf Demo"), `Missing demo header:\n${res.stdout}`);
    assert.ok(
      res.stdout.includes("[ACCEPT]") && res.stdout.includes("[REJECT]"),
      `Missing [ACCEPT]/[REJECT] output:\n${res.stdout}`,
    );
    assert.ok(
      /(allowed|token|id)/i.test(res.stdout),
      `Missing token-level allowed IDs in demo output:\n${res.stdout}`,
    );
  }
  return { ok: true };
}

export async function test_f9_cli_validate_valid_gbnf(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const res = ctx.runCmd(
    ctx.moonBin,
    ["run", "-q", "cmd", "--", "validate", 'root ::= "ok" ("!" | "?")'],
    { cwd: rootDir },
  );
  assert.equal(res.code, 0, `cmd validate failed:\n${res.stdout}\n${res.stderr}`);
  assert.ok(
    !res.stdout.includes("=== moon-gbnf Demo"),
    `M4 pending: cmd validate fell back to static demo banner:\n${res.stdout}`,
  );
  assert.ok(
    /\b(valid|ok|pass|passed)\b/i.test(res.stdout) &&
      !/\b(invalid|reject|rejected|error|fail|failed)\b/i.test(res.stdout),
    `Expected positive valid/ok/pass status from cmd validate:\n${res.stdout}`,
  );
  return { ok: true };
}

export async function test_f9_cli_schema_valid_m1_keywords(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const schema = JSON.stringify({
    type: "object",
    properties: {
      code: { type: "string", pattern: "^[A-Z]{2}$" },
      n: { type: "integer", minimum: 1, maximum: 9 },
    },
    required: ["code", "n"],
    additionalProperties: false,
  });
  const res = ctx.runCmd(ctx.moonBin, ["run", "-q", "cmd", "--", "schema", schema], {
    cwd: rootDir,
  });
  assert.equal(res.code, 0, `cmd schema failed:\n${res.stdout}\n${res.stderr}`);
  assert.ok(
    !res.stdout.includes("=== moon-gbnf Demo"),
    `M4 pending: cmd schema fell back to static demo banner:\n${res.stdout}`,
  );
  assert.ok(
    res.stdout.includes("root ::="),
    `Expected compiled GBNF containing "root ::=" from cmd schema:\n${res.stdout}`,
  );
  return { ok: true };
}

export async function test_f9_cli_decode_accepts_valid_text(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const res = ctx.runCmd(
    ctx.moonBin,
    ["run", "-q", "cmd", "--", "decode", 'root ::= "{\\"n\\":" [1-9] "}"', '{"n":7}'],
    { cwd: rootDir },
  );
  assert.equal(res.code, 0, `cmd decode failed:\n${res.stdout}\n${res.stderr}`);
  assert.ok(
    !res.stdout.includes("=== moon-gbnf Demo"),
    `M4 pending: cmd decode fell back to static demo banner:\n${res.stdout}`,
  );
  assert.ok(
    /\b(accept|accepted|true|valid|ok)\b/i.test(res.stdout) &&
      !/\b(reject|rejected|invalid|unacceptable|error|fail|failed)\b/i.test(res.stdout),
    `Expected positive acceptance output from cmd decode:\n${res.stdout}`,
  );
  return { ok: true };
}

export async function test_f9_missing_doc_warning_check_and_pub_docs(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["check", "-d", "--no-mbti", "--target-dir", tmpTarget, "--warn-list", "+missing_doc"],
      { cwd: rootDir },
    );
    assert.equal(res.code, 0, `moon check --warn-list +missing_doc failed:\n${res.stdout}\n${res.stderr}`);
    assert.ok(
      !/missing_doc/.test(res.stdout + res.stderr),
      `missing_doc warnings found:\n${res.stdout}\n${res.stderr}`,
    );
  });

  // Scan root *.mbt non-test source files for /// doc comments above pub declarations
  const rootMbtFiles = fs
    .readdirSync(rootDir)
    .filter((f) => f.endsWith(".mbt") && !f.endsWith("_test.mbt"));
  const undocumented = [];
  for (const f of rootMbtFiles) {
    const lines = fs.readFileSync(path.join(rootDir, f), "utf8").split(/\r?\n/);
    for (let i = 0; i < lines.length; i += 1) {
      const trimmed = lines[i].trim();
      if (/^pub(?:\(all\))?\s+(?:fn|struct|enum)\b/.test(trimmed)) {
        let hasDoc = false;
        for (let j = i - 1; j >= 0 && j >= i - 12; j -= 1) {
          const prev = lines[j].trim();
          if (prev.startsWith("///") && prev !== "///|") {
            hasDoc = true;
            break;
          }
          if (prev === "///|" || prev.startsWith("#") || prev === "") {
            continue;
          }
          break;
        }
        if (!hasDoc) {
          undocumented.push(`${f}:${i + 1}: ${trimmed}`);
        }
      }
    }
  }
  assert.equal(
    undocumented.length,
    0,
    `Undocumented public declarations found:\n${undocumented.join("\n")}`,
  );
  return { ok: true, details: { checkedFiles: rootMbtFiles.length } };
}

export async function test_f9_readme_completeness_and_attributions(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const licenseCheck = validateLicenseSuite(rootDir);
  assert.ok(licenseCheck.ok, `License suite check failed: ${licenseCheck.errors.join("; ")}`);

  const readme = fs.readFileSync(path.join(rootDir, "README.md"), "utf8");
  for (const sub of ["validate", "schema", "decode"]) {
    assert.ok(
      new RegExp(`\\b${sub}\\b`).test(readme),
      `M4 pending: README.md missing CLI subcommand documentation for "${sub}"`,
    );
  }
  assert.ok(
    /eprogressing\.github\.io\/moon-gbnf/i.test(readme),
    "M3/M4 pending: README.md missing Playground URL (eprogressing.github.io/moon-gbnf)",
  );
  assert.ok(
    /\b(?:32,?768|32k)\b/i.test(readme) &&
      /\b(?:65,?536|64k)\b/i.test(readme) &&
      /\b(?:128,?000|128k)\b/i.test(readme),
    "M2/M4 pending: README.md missing 32k/64k/128k benchmark table coverage",
  );
  return { ok: true };
}

export async function test_f9_cli_validate_rejects_invalid_gbnf(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const lr = ctx.runCmd(
    ctx.moonBin,
    ["run", "-q", "cmd", "--", "validate", 'root ::= root "a" | "b"'],
    { cwd: rootDir },
  );
  assert.notEqual(lr.code, 0, `cmd validate must exit non-zero on left recursion:\n${lr.stdout}`);
  assert.ok(
    /(LeftRecursion|left recursion)/i.test(lr.stdout + lr.stderr),
    `Expected LeftRecursion diagnostic:\n${lr.stdout}\n${lr.stderr}`,
  );

  const undef = ctx.runCmd(
    ctx.moonBin,
    ["run", "-q", "cmd", "--", "validate", "root ::= missing_rule"],
    { cwd: rootDir },
  );
  assert.notEqual(undef.code, 0, `cmd validate must exit non-zero on undefined rule:\n${undef.stdout}`);
  assert.ok(
    /(UndefinedRule|undefined)/i.test(undef.stdout + undef.stderr),
    `Expected UndefinedRule diagnostic:\n${undef.stdout}\n${undef.stderr}`,
  );
  return { ok: true };
}

export async function test_f9_cli_schema_rejects_bad_json_and_unsupported_regex(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  for (const [label, input] of [
    ["bad_json", "{bad-json"],
    ["backreference", '{"type":"string","pattern":"(a)\\1"}'],
  ]) {
    const res = ctx.runCmd(ctx.moonBin, ["run", "-q", "cmd", "--", "schema", input], {
      cwd: rootDir,
    });
    assert.notEqual(res.code, 0, `[${label}] cmd schema must exit non-zero:\n${res.stdout}`);
    assert.ok(
      (res.stdout + res.stderr).trim().length > 0,
      `[${label}] cmd schema must emit diagnostic output`,
    );
  }
  return { ok: true };
}

export async function test_f9_cli_decode_rejects_invalid_and_incomplete_text(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  for (const [label, text] of [
    ["invalid", "ac"],
    ["incomplete", "a"],
  ]) {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["run", "-q", "cmd", "--", "decode", 'root ::= "ab"', text],
      { cwd: rootDir },
    );
    const out = res.stdout + res.stderr;
    assert.ok(
      !res.stdout.includes("=== moon-gbnf Demo"),
      `M4 pending [${label}]: cmd decode fell back to static demo banner`,
    );
    assert.ok(
      !/(\[ACCEPT\]|\bACCEPT\b(?!\s*:\s*false)|accepted\s*:\s*true)/i.test(out),
      `[${label}] cmd decode must not report ACCEPT/accepted: true:\n${out}`,
    );
    assert.ok(
      res.code !== 0 || /(REJECT|false|invalid|incomplete)/i.test(out),
      `[${label}] cmd decode must exit non-zero or print REJECT/false/invalid:\n${out}`,
    );
  }
  return { ok: true };
}

export async function test_f9_cli_unknown_subcommand_and_missing_args(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  for (const [label, subArgs] of [
    ["unknown_subcmd", ["no_such_subcommand"]],
    ["missing_validate_arg", ["validate"]],
    ["missing_decode_text", ["decode", 'root ::= "a"']],
  ]) {
    const res = ctx.runCmd(ctx.moonBin, ["run", "-q", "cmd", "--", ...subArgs], {
      cwd: rootDir,
    });
    assert.notEqual(res.code, 0, `[${label}] expected non-zero exit:\n${res.stdout}`);
    assert.ok(
      !res.stdout.includes("=== moon-gbnf Demo"),
      `[${label}] must not fall back to demo banner`,
    );
    assert.ok(
      (res.stdout + res.stderr).trim().length > 0,
      `[${label}] must print error or usage text`,
    );
  }
  return { ok: true };
}

export async function test_f9_zero_extern_ffi_scan_across_repo(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mbtFiles = walkNonE2eFiles(rootDir, [".mbt"]);
  assert.ok(mbtFiles.length > 0, "No .mbt files found outside e2e/");
  const hits = [];
  for (const full of mbtFiles) {
    const stripped = stripMoonBitCommentsAndStrings(fs.readFileSync(full, "utf8"));
    if (/\bextern\b/.test(stripped)) {
      hits.push(path.relative(rootDir, full));
    }
  }
  assert.equal(hits.length, 0, `FFI extern keyword found in: ${hits.join(", ")}`);
  return { ok: true, details: { scannedFiles: mbtFiles.length } };
}

export async function test_f9_cli_help_and_native_target_parity(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const helpRes = ctx.runCmd(ctx.moonBin, ["run", "-q", "cmd", "--", "--help"], {
    cwd: rootDir,
  });
  assert.equal(helpRes.code, 0, `--help failed:\n${helpRes.stdout}\n${helpRes.stderr}`);
  assert.ok(
    !helpRes.stdout.includes("=== moon-gbnf Demo"),
    "M4 pending: --help fell back to static demo banner",
  );
  for (const sub of ["demo", "validate", "schema", "decode"]) {
    assert.ok(
      new RegExp(`\\b${sub}\\b`).test(helpRes.stdout),
      `--help output missing subcommand "${sub}":\n${helpRes.stdout}`,
    );
  }

  const nativeRes = ctx.runCmd(
    ctx.moonBin,
    ["run", "-q", "cmd", "--target", "native", "--", "validate", 'root ::= "ok"'],
    { cwd: rootDir },
  );
  assert.equal(nativeRes.code, 0, `native validate failed:\n${nativeRes.stdout}\n${nativeRes.stderr}`);
  assert.ok(!nativeRes.stdout.includes("=== moon-gbnf Demo"), "native validate fell back to demo");
  assert.ok(
    /\b(valid|ok|pass|passed)\b/i.test(nativeRes.stdout) &&
      !/\b(invalid|reject|rejected|error|fail|failed)\b/i.test(nativeRes.stdout),
    `native validate unexpected output:\n${nativeRes.stdout}`,
  );
  return { ok: true };
}

// ============================================================================
// F10 — Multi-target CI & Repository Hygiene (12 Node tests)
// ============================================================================

export async function test_f10_t1_fmt_and_check_deny_warn(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const fmtRes = ctx.runCmd(ctx.moonBin, ["fmt", "--check"], { cwd: rootDir });
  assert.equal(fmtRes.code, 0, `moon fmt --check failed:\n${fmtRes.stdout}\n${fmtRes.stderr}`);

  await withIsolatedTargetDir(args, async (tmpTarget) => {
    const checkRes = ctx.runCmd(
      ctx.moonBin,
      ["check", "--deny-warn", "--no-mbti", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(
      checkRes.code,
      0,
      `moon check --deny-warn failed:\n${checkRes.stdout}\n${checkRes.stderr}`,
    );
  });
  return { ok: true };
}

export async function test_f10_t1_test_wasm_gc(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const summary = await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["test", "--target", "wasm-gc", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(res.code, 0, `moon test --target wasm-gc failed:\n${res.stdout}\n${res.stderr}`);
    return assertMoonTestOutputCount(res.stdout, 36);
  });
  return { ok: true, details: summary };
}

export async function test_f10_t1_test_native(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const summary = await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["test", "--target", "native", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(res.code, 0, `moon test --target native failed:\n${res.stdout}\n${res.stderr}`);
    return assertMoonTestOutputCount(res.stdout, 36);
  });
  return { ok: true, details: summary };
}

export async function test_f10_t1_test_js(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const summary = await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["test", "--target", "js", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(res.code, 0, `moon test --target js failed:\n${res.stdout}\n${res.stderr}`);
    return assertMoonTestOutputCount(res.stdout, 36);
  });
  return { ok: true, details: summary };
}

export async function test_f10_t1_build_js_artifact(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const jsPath = await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["build", "--target", "js", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(res.code, 0, `moon build --target js failed:\n${res.stdout}\n${res.stderr}`);

    const realTarget = fs.realpathSync(tmpTarget);
    let artifactPath = null;
    for (const line of `${res.stdout}\n${res.stderr}`.split(/\r?\n/)) {
      const m = /\bjs\s+(\S+\.js)\s*$/.exec(line.trim());
      if (m && fs.existsSync(m[1]) && fs.realpathSync(m[1]).startsWith(realTarget)) {
        artifactPath = m[1];
        break;
      }
    }
    if (!artifactPath) {
      const fallback = path.join(tmpTarget, "js", "debug", "build", "cmd", "cmd.js");
      if (fs.existsSync(fallback)) artifactPath = fallback;
    }
    assert.ok(artifactPath && fs.existsSync(artifactPath), `JS artifact not found under ${tmpTarget}`);
    assert.ok(fs.statSync(artifactPath).size > 0, `JS artifact is empty: ${artifactPath}`);

    const syntaxCheck = ctx.runCmd(ctx.nodeBin, ["--check", artifactPath], { cwd: rootDir });
    assert.equal(
      syntaxCheck.code,
      0,
      `node --check failed on ${artifactPath}:\n${syntaxCheck.stderr}`,
    );
    return artifactPath;
  });
  return { ok: true, details: { verifiedArtifact: path.basename(jsPath) } };
}

export async function test_f10_t1_ci_workflow_coverage(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const ciPath = path.join(rootDir, ".github", "workflows", "ci.yml");
  assert.ok(fs.existsSync(ciPath), `Missing CI workflow at ${ciPath}`);
  const result = validateCiWorkflow(fs.readFileSync(ciPath, "utf8"), {
    requireCoverage: true,
    requireTriggers: false,
  });
  assert.ok(
    result.ok,
    `M4 pending: .github/workflows/ci.yml missing required CI step(s): ${result.missing.join(", ")}`,
  );
  return { ok: true, details: { expandedRuns: result.parsed.expandedRuns.length } };
}

export async function test_f10_t2_ci_triggers_and_strictness(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const ciPath = path.join(rootDir, ".github", "workflows", "ci.yml");
  assert.ok(fs.existsSync(ciPath), `Missing CI workflow at ${ciPath}`);
  const result = validateCiWorkflow(fs.readFileSync(ciPath, "utf8"), {
    requireCoverage: false,
    requireTriggers: true,
  });
  assert.ok(
    result.ok,
    `CI workflow trigger/strictness violation(s): ${result.failures.join("; ")}`,
  );
  return {
    ok: true,
    details: {
      pushBranches: result.parsed.pushBranches,
      prBranches: result.parsed.prBranches,
    },
  };
}

export async function test_f10_t2_e2e_isolation_from_root(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const moonignorePath = path.join(rootDir, "e2e", ".moonignore");
  assert.ok(fs.existsSync(moonignorePath), `Missing ${moonignorePath}`);
  const moonignore = fs.readFileSync(moonignorePath, "utf8");
  assert.ok(
    moonignore.split(/\r?\n/).some((l) => l.trim() === "*"),
    `e2e/.moonignore must contain "*"`,
  );

  await withIsolatedTargetDir(args, async (tmpTarget) => {
    const checkRes = ctx.runCmd(
      ctx.moonBin,
      ["check", "--no-mbti", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(checkRes.code, 0, `root moon check failed:\n${checkRes.stdout}\n${checkRes.stderr}`);
    assert.ok(
      !/(moon-gbnf-e2e|\be2e\/)/.test(checkRes.stdout + checkRes.stderr),
      `root moon check referenced e2e:\n${checkRes.stdout}`,
    );

    const testRes = ctx.runCmd(ctx.moonBin, ["test", "--target-dir", tmpTarget], {
      cwd: rootDir,
    });
    assert.equal(testRes.code, 0, `root moon test failed:\n${testRes.stdout}\n${testRes.stderr}`);
    assert.ok(
      !/(moon-gbnf-e2e|\be2e\/)/.test(testRes.stdout + testRes.stderr),
      `root moon test referenced e2e:\n${testRes.stdout}`,
    );
  });
  return { ok: true };
}

export async function test_f10_t2_gitignore_excludes_build_and_deps(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const giPath = path.join(rootDir, ".gitignore");
  assert.ok(fs.existsSync(giPath), `Missing .gitignore at ${giPath}`);
  const entries = fs
    .readFileSync(giPath, "utf8")
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith("#"));

  for (const dirName of ["_build", ".mooncakes", "target"]) {
    assert.ok(
      entries.includes(dirName) || entries.includes(`${dirName}/`) || entries.includes(`/${dirName}/`),
      `.gitignore missing entry for ${dirName}/`,
    );
  }

  if (fs.existsSync(path.join(rootDir, ".git"))) {
    const res = ctx.runCmd("git", ["check-ignore", "_build/", ".mooncakes/", "target/"], {
      cwd: rootDir,
    });
    assert.equal(
      res.code,
      0,
      `git check-ignore failed for _build/ .mooncakes/ target/:\n${res.stdout}\n${res.stderr}`,
    );
  }
  return { ok: true };
}

export async function test_f10_t2_tracked_files_clean_no_artifacts_or_secrets(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  let tracked = [];
  if (fs.existsSync(path.join(rootDir, ".git"))) {
    const res = ctx.runCmd("git", ["ls-files"], { cwd: rootDir });
    assert.equal(res.code, 0, `git ls-files failed:\n${res.stderr}`);
    tracked = res.stdout.split(/\r?\n/).filter(Boolean);
  } else {
    tracked = walkNonE2eFiles(rootDir, [""]).map((p) => path.relative(rootDir, p));
  }

  const badPaths = [];
  const forbiddenPatterns = [
    /(?:^|\/)(?:_build|\.mooncakes|\.agents)(?:\/|$)/,
    /^e2e\/(?:_build|\.mooncakes)/,
    /(?:^|\/)\.env(?:\.|$)/,
    /\.(?:pem|key|p12|pfx|crt)$/i,
    /(?:^|\/)id_(?:rsa|ed25519|ecdsa)$/,
    /(?:^|\/)\.npmrc$/,
    /\.(?:wasm|exe|zip|tar\.gz|tgz|so|dylib|dll)$/i,
  ];
  for (const p of tracked) {
    if (forbiddenPatterns.some((re) => re.test(p))) {
      badPaths.push(p);
    }
  }
  assert.equal(
    badPaths.length,
    0,
    `Forbidden artifact/secret paths tracked in git: ${badPaths.join(", ")}`,
  );
  return { ok: true, details: { trackedCount: tracked.length } };
}

export async function test_f10_t2_tracked_content_no_leaked_secrets(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  let tracked = [];
  if (fs.existsSync(path.join(rootDir, ".git"))) {
    const res = ctx.runCmd("git", ["ls-files"], { cwd: rootDir });
    assert.equal(res.code, 0, `git ls-files failed:\n${res.stderr}`);
    tracked = res.stdout.split(/\r?\n/).filter(Boolean);
  } else {
    tracked = walkNonE2eFiles(rootDir, [""]).map((p) => path.relative(rootDir, p));
  }

  const allFindings = [];
  for (const rel of tracked) {
    // Skip scanning E2E test definitions themselves for regex pattern literals
    if (rel.startsWith("e2e/")) continue;
    const full = path.join(rootDir, rel);
    if (!fs.existsSync(full) || fs.statSync(full).isDirectory()) continue;
    const buf = fs.readFileSync(full);
    if (buf.includes(0)) continue; // skip binary
    allFindings.push(...scanForSecrets(buf.toString("utf8"), rel));
  }
  assert.equal(
    allFindings.length,
    0,
    `Leaked secret pattern(s) found: ${JSON.stringify(allFindings)}`,
  );
  return { ok: true, details: { scannedTrackedFiles: tracked.length } };
}

export async function test_f10_t2_pure_moonbit_zero_ffi(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const mbtFiles = walkNonE2eFiles(rootDir, [".mbt"]);
  const pkgFiles = walkNonE2eFiles(rootDir, ["moon.pkg", "moon.mod"]);
  const cStubs = walkNonE2eFiles(rootDir, [".c", ".h", ".cc", ".cpp"]);

  assert.equal(cStubs.length, 0, `Native C/C++ stub files found: ${cStubs.join(", ")}`);

  const ffiHits = [];
  for (const full of mbtFiles) {
    const stripped = stripMoonBitCommentsAndStrings(fs.readFileSync(full, "utf8"));
    if (/^\s*(?:pub\s+)?extern\b/m.test(stripped) || /\bextern\s+"(?:c|js|wasm)"/i.test(stripped)) {
      ffiHits.push(path.relative(rootDir, full));
    }
  }
  for (const full of pkgFiles) {
    const txt = fs.readFileSync(full, "utf8");
    if (/\b(?:native-stub|cc-flags|js-stub)\b/.test(txt)) {
      ffiHits.push(path.relative(rootDir, full));
    }
  }
  assert.equal(ffiHits.length, 0, `FFI declarations/stubs found: ${ffiHits.join(", ")}`);
  return { ok: true, details: { mbtFiles: mbtFiles.length, pkgFiles: pkgFiles.length } };
}

// ============================================================================
// F11 — mooncakes.io Packaging & Release Checklist (12 Node tests)
// ============================================================================

export async function test_f11_t1_moon_mod_metadata(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const modPath = path.join(rootDir, "moon.mod");
  assert.ok(fs.existsSync(modPath), `Missing moon.mod at ${modPath}`);
  const parsed = parseMoonMod(fs.readFileSync(modPath, "utf8"));
  const check = validateMoonModMetadata(parsed, rootDir);
  assert.ok(check.ok, `moon.mod metadata validation failed: ${check.errors.join("; ")}`);
  return { ok: true, details: { name: parsed.name, version: parsed.version } };
}

export async function test_f11_t1_package_list_clean(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const parsed = await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["package", "--list", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(res.code, 0, `moon package --list failed:\n${res.stdout}\n${res.stderr}`);
    const out = parseMoonPackageList(`${res.stdout}\n${res.stderr}`);
    for (const req of [
      "moon.mod",
      "moon.pkg",
      "README.md",
      "LICENSE",
      "NOTICE",
      "licenses/LICENSE-llama.cpp-MIT.txt",
      "THIRD_PARTY_LICENSES.md",
      "pkg.generated.mbti",
      "cmd/moon.pkg",
      "cmd/main.mbt",
    ]) {
      assert.ok(
        out.files.includes(req),
        `moon package --list missing required file "${req}". Got: ${out.files.join(", ")}`,
      );
    }
    const leaked = out.files.filter((f) => f.startsWith("e2e/") || f.includes("_build/"));
    assert.equal(leaked.length, 0, `Excluded files leaked into package list: ${leaked.join(", ")}`);
    return out;
  });
  return { ok: true, details: { fileCount: parsed.files.length } };
}

export async function test_f11_t1_package_builds_archive(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const info = await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["package", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(res.code, 0, `moon package failed:\n${res.stdout}\n${res.stderr}`);
    const parsed = parseMoonPackageList(`${res.stdout}\n${res.stderr}`);
    assert.ok(parsed.packageTo, `Could not find "Package to <zip>" in:\n${res.stdout}\n${res.stderr}`);
    assert.ok(fs.existsSync(parsed.packageTo), `Archive file missing: ${parsed.packageTo}`);
    assert.ok(
      fs.realpathSync(parsed.packageTo).startsWith(fs.realpathSync(tmpTarget)),
      `Package archive ${parsed.packageTo} is not inside isolated target dir ${tmpTarget}`,
    );
    const size = fs.statSync(parsed.packageTo).size;
    assert.ok(size > 0, "Generated package archive is empty");
    const zipInfo = inspectZipArchive(fs.readFileSync(parsed.packageTo));
    assert.ok(zipInfo.entries.length > 0, "ZIP central directory has 0 entries");

    const unzipCheck = ctx.runCmd("unzip", ["-t", parsed.packageTo], { cwd: rootDir });
    if (!unzipCheck.error) {
      assert.equal(
        unzipCheck.code,
        0,
        `unzip -t failed on ${parsed.packageTo}:\n${unzipCheck.stdout}\n${unzipCheck.stderr}`,
      );
    }
    return { size, entryCount: zipInfo.entries.length };
  });
  return { ok: true, details: info };
}

export async function test_f11_t1_license_and_notice_files(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const res = validateLicenseSuite(rootDir);
  assert.ok(res.ok, `License & NOTICE compliance check failed: ${res.errors.join("; ")}`);
  return { ok: true };
}

export async function test_f11_t1_publish_checklist_documented(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const releasePath = path.join(rootDir, "RELEASE.md");
  const readmePath = path.join(rootDir, "README.md");
  let checklistText = "";
  let source = "";
  if (fs.existsSync(releasePath)) {
    checklistText = fs.readFileSync(releasePath, "utf8");
    source = "RELEASE.md";
  } else if (fs.existsSync(readmePath)) {
    const readme = fs.readFileSync(readmePath, "utf8");
    if (/mooncakes\.io/i.test(readme) && /\bmoon\s+publish\b/.test(readme)) {
      checklistText = readme;
      source = "README.md";
    }
  }
  assert.ok(
    checklistText.length > 0,
    "M4 pending: neither RELEASE.md nor a mooncakes.io publish checklist section in README.md exists",
  );
  const check = validateReleaseChecklist(checklistText);
  assert.ok(
    check.ok,
    `Publish checklist (${source}) validation failed. Missing: [${check.missing.join(", ")}]; Bypasses: [${check.bypasses.join(", ")}]`,
  );
  return { ok: true, details: { source } };
}

export async function test_f11_t1_archive_matches_package_list(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const counts = await withIsolatedTargetDir(args, async (tmpTarget) => {
    const listRes = ctx.runCmd(
      ctx.moonBin,
      ["package", "--list", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(listRes.code, 0, `moon package --list failed:\n${listRes.stderr}`);
    const pkgRes = ctx.runCmd(
      ctx.moonBin,
      ["package", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(pkgRes.code, 0, `moon package failed:\n${pkgRes.stderr}`);

    const listed = parseMoonPackageList(`${listRes.stdout}\n${listRes.stderr}`).files.sort();
    assert.ok(listed.length >= 10, "Expected non-empty moon package --list output");
    const zipPath = parseMoonPackageList(`${pkgRes.stdout}\n${pkgRes.stderr}`).packageTo;
    assert.ok(zipPath && fs.existsSync(zipPath), "Missing generated zip path");
    const zipEntries = inspectZipArchive(fs.readFileSync(zipPath))
      .entries.map((e) => e.name)
      .sort();

    assert.deepEqual(
      zipEntries,
      listed,
      `1:1 mismatch between ZIP entries and moon package --list`,
    );
    for (const req of [
      "LICENSE",
      "NOTICE",
      "licenses/LICENSE-llama.cpp-MIT.txt",
      "THIRD_PARTY_LICENSES.md",
      "moon.mod",
      "README.md",
    ]) {
      assert.ok(zipEntries.includes(req), `ZIP archive missing required file "${req}"`);
    }
    return { count: zipEntries.length };
  });
  return { ok: true, details: counts };
}

export async function test_f11_t2_package_list_zero_excluded_paths(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["package", "--list", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(res.code, 0, `moon package --list failed:\n${res.stderr}`);
    const files = parseMoonPackageList(`${res.stdout}\n${res.stderr}`).files;
    assert.ok(files.length >= 10, "Expected non-empty moon package --list output");
    const forbidden = [
      /^e2e(?:\/|$)/,
      /(?:^|\/)(?:\.agents|\.git|_build|\.mooncakes|target|node_modules)(?:\/|$)/,
      /\.DS_Store$/,
      /\.sw[po]$/,
      /^trace\.json$/,
      /(?:^|\/)\.env(?:\.|$)/,
      /\.(?:pem|key|p12|pfx|crt)$/i,
      /credentials/i,
    ];
    const bad = files.filter((f) => forbidden.some((re) => re.test(f)));
    assert.equal(bad.length, 0, `Excluded path(s) present in moon package --list: ${bad.join(", ")}`);
  });
  return { ok: true };
}

export async function test_f11_t2_semver_and_archive_naming(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const parsedMod = parseMoonMod(fs.readFileSync(path.join(rootDir, "moon.mod"), "utf8"));
  const metaCheck = validateMoonModMetadata(parsedMod, rootDir);
  assert.ok(metaCheck.ok, `moon.mod metadata invalid: ${metaCheck.errors.join("; ")}`);

  const expectedZipName = `${parsedMod.name.replace("/", "-")}-${parsedMod.version}.zip`;
  await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["package", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(res.code, 0, `moon package failed:\n${res.stderr}`);
    const zipPath = parseMoonPackageList(`${res.stdout}\n${res.stderr}`).packageTo;
    assert.ok(zipPath, "Missing Package to path");
    assert.equal(
      path.basename(zipPath),
      expectedZipName,
      `Expected archive filename ${expectedZipName}, got ${path.basename(zipPath)}`,
    );
  });

  const e2eModPath = path.join(rootDir, "e2e", "moon.mod");
  if (fs.existsSync(e2eModPath)) {
    const e2eMod = fs.readFileSync(e2eModPath, "utf8");
    assert.ok(
      e2eMod.includes(`${parsedMod.name}@${parsedMod.version}`),
      `e2e/moon.mod dependency version out of sync with root ${parsedMod.name}@${parsedMod.version}`,
    );
  }
  return { ok: true, details: { expectedZipName } };
}

export async function test_f11_t2_archive_bounds_and_no_symlinks(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const sizeInfo = await withIsolatedTargetDir(args, async (tmpTarget) => {
    const res = ctx.runCmd(
      ctx.moonBin,
      ["package", "--target-dir", tmpTarget],
      { cwd: rootDir },
    );
    assert.equal(res.code, 0, `moon package failed:\n${res.stderr}`);
    const zipPath = parseMoonPackageList(`${res.stdout}\n${res.stderr}`).packageTo;
    assert.ok(zipPath && fs.existsSync(zipPath), "Missing generated zip");
    const size = fs.statSync(zipPath).size;
    assert.ok(
      size >= 4096 && size <= 5 * 1024 * 1024,
      `ZIP size ${size} bytes outside bounds [4096, 5242880]`,
    );
    const info = inspectZipArchive(fs.readFileSync(zipPath));
    for (const entry of info.entries) {
      assert.equal(entry.isSymlink, false, `ZIP contains symlink entry: ${entry.name}`);
      assert.ok(
        !entry.name.startsWith("/") && !entry.name.split("/").includes(".."),
        `ZIP contains unsafe path: ${entry.name}`,
      );
      if (["moon.mod", "LICENSE", "NOTICE", "README.md"].includes(entry.name)) {
        assert.ok(
          entry.uncompressedSize > 0,
          `ZIP entry ${entry.name} has 0 uncompressed bytes`,
        );
      }
    }
    return { size, entries: info.entries.length };
  });

  // Also walk rootDir for any broken symlinks on disk
  const skip = new Set([".git", "_build", ".mooncakes", "target", "node_modules"]);
  const brokenSymlinks = [];
  const walkLinks = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (skip.has(entry.name)) continue;
      const full = path.join(dir, entry.name);
      const lst = fs.lstatSync(full);
      if (lst.isSymbolicLink()) {
        if (!fs.existsSync(full)) {
          brokenSymlinks.push(path.relative(rootDir, full));
        }
      } else if (lst.isDirectory()) {
        walkLinks(full);
      }
    }
  };
  walkLinks(rootDir);
  assert.equal(brokenSymlinks.length, 0, `Broken symlinks found: ${brokenSymlinks.join(", ")}`);
  return { ok: true, details: sizeInfo };
}

export async function test_f11_t2_checklist_no_secrets_or_login_bypass(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const releasePath = path.join(rootDir, "RELEASE.md");
  const readmePath = path.join(rootDir, "README.md");

  const hasRelease = fs.existsSync(releasePath);
  const readmeText = fs.existsSync(readmePath) ? fs.readFileSync(readmePath, "utf8") : "";
  const hasReadmeChecklist =
    /mooncakes\.io/i.test(readmeText) && /\bmoon\s+publish\b/.test(readmeText);

  assert.ok(
    hasRelease || hasReadmeChecklist,
    "M4 pending: RELEASE.md (or mooncakes.io publish checklist in README.md) must exist before bypass/secret validation",
  );

  if (hasRelease) {
    const relText = fs.readFileSync(releasePath, "utf8");
    const chk = validateReleaseChecklist(relText);
    assert.equal(
      chk.bypasses.length,
      0,
      `RELEASE.md contains login bypass or secret patterns: ${chk.bypasses.join(", ")}`,
    );
  }
  if (hasReadmeChecklist) {
    const readmeChk = validateReleaseChecklist(readmeText);
    assert.equal(
      readmeChk.bypasses.length,
      0,
      `README.md checklist contains login bypass or secret patterns: ${readmeChk.bypasses.join(", ")}`,
    );
  }
  if (readmeText) {
    const readmeSecrets = scanForSecrets(readmeText, "README.md");
    assert.equal(
      readmeSecrets.length,
      0,
      `README.md contains leaked secret patterns: ${JSON.stringify(readmeSecrets)}`,
    );
    assert.ok(
      !/\bMOONCAKES_TOKEN\s*=/.test(readmeText) && !/\becho\b[^\n]*\|\s*moon\s+login\b/.test(readmeText),
      "README.md contains login bypass command",
    );
  }
  return { ok: true };
}

export async function test_f11_t2_no_legacy_json_manifests_and_valid_links(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  for (const legacy of ["moon.mod.json", "moon.pkg.json", path.join("cmd", "moon.pkg.json")]) {
    assert.equal(
      fs.existsSync(path.join(rootDir, legacy)),
      false,
      `Legacy MoonBit manifest must not exist: ${legacy}`,
    );
  }
  const parsed = parseMoonMod(fs.readFileSync(path.join(rootDir, "moon.mod"), "utf8"));
  const check = validateMoonModMetadata(parsed, rootDir);
  assert.ok(check.ok, `moon.mod metadata validation failed: ${check.errors.join("; ")}`);
  return { ok: true };
}

export async function test_f11_t2_third_party_mit_attribution_intact(ctx, args = {}) {
  const rootDir = args.rootDir ?? ctx.repoRoot;
  const thirdPartyPath = path.join(rootDir, "THIRD_PARTY_LICENSES.md");
  assert.ok(fs.existsSync(thirdPartyPath), "Missing THIRD_PARTY_LICENSES.md");
  const thirdPartyText = fs.readFileSync(thirdPartyPath, "utf8");

  const compatPath = path.join(rootDir, "compat_test.mbt");
  assert.ok(fs.existsSync(compatPath), "Missing compat_test.mbt");

  const mbtFiles = walkNonE2eFiles(rootDir, [".mbt"]);
  for (const full of mbtFiles) {
    const rel = path.relative(rootDir, full);
    const txt = fs.readFileSync(full, "utf8");
    const mentionsLlama =
      rel === "compat_test.mbt" ||
      /llama\.cpp|The ggml authors/i.test(txt);
    if (mentionsLlama) {
      for (const needle of [
        "Copyright (c) 2023-2026 The ggml authors",
        "ggml-org/llama.cpp",
        "licenses/LICENSE-llama.cpp-MIT.txt",
        "THIRD_PARTY_LICENSES.md",
      ]) {
        assert.ok(
          txt.includes(needle),
          `${rel} mentions/adapts llama.cpp but is missing attribution "${needle}"`,
        );
      }
      assert.ok(
        thirdPartyText.includes(path.basename(rel)),
        `THIRD_PARTY_LICENSES.md does not list ${rel}`,
      );
    }
  }
  return { ok: true };
}
