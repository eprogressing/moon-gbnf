import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const repoRoot = path.resolve(__dirname, "..");

function parseArgs(argv) {
  let noBuild = false;
  let stageDir = "_build/pages";
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--no-build") {
      noBuild = true;
    } else if (arg === "--stage") {
      if (i + 1 >= argv.length) {
        throw new Error("--stage requires a directory path");
      }
      stageDir = argv[i + 1];
      i += 1;
    } else if (arg === "--help" || arg === "-h") {
      console.log("Usage: node web/build.mjs [--no-build] [--stage <dir>]");
      process.exit(0);
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }
  return { noBuild, stageDir };
}

function findMoonBinary() {
  const home = process.env.HOME || "";
  const candidate = home ? path.join(home, ".moon", "bin", "moon") : "";
  if (candidate && fs.existsSync(candidate)) {
    return candidate;
  }
  return "moon";
}

function main() {
  const { noBuild, stageDir } = parseArgs(process.argv.slice(2));
  const resolvedStage = path.resolve(repoRoot, stageDir);

  if (!noBuild) {
    const moonBin = findMoonBinary();
    console.log(`[build] Running ${moonBin} build --target js --release`);
    execFileSync(moonBin, ["build", "--target", "js", "--release"], {
      cwd: repoRoot,
      stdio: "inherit",
    });
  }

  const builtBridge = path.join(
    repoRoot,
    "_build",
    "js",
    "release",
    "build",
    "playground_bridge",
    "playground_bridge.js",
  );
  if (!fs.existsSync(builtBridge)) {
    throw new Error(
      `Built MoonBit ESM bridge not found at ${builtBridge}. Run 'moon build --target js --release' first.`,
    );
  }

  const vendorDir = path.join(__dirname, "vendor");
  fs.mkdirSync(vendorDir, { recursive: true });
  const vendorBridge = path.join(vendorDir, "playground_bridge.js");
  fs.copyFileSync(builtBridge, vendorBridge);

  fs.mkdirSync(path.join(resolvedStage, "vendor"), { recursive: true });
  const filesToStage = [
    ["index.html", "index.html"],
    ["style.css", "style.css"],
    ["app.js", "app.js"],
    [path.join("vendor", "playground_bridge.js"), path.join("vendor", "playground_bridge.js")],
  ];

  for (const [srcRel, dstRel] of filesToStage) {
    const src = path.join(__dirname, srcRel);
    const dst = path.join(resolvedStage, dstRel);
    fs.copyFileSync(src, dst);
  }
  fs.writeFileSync(path.join(resolvedStage, ".nojekyll"), "", "utf8");

  const bridgeKb = (fs.statSync(vendorBridge).size / 1024).toFixed(1);
  console.log(
    `[build] Staged static Playground to ${path.relative(repoRoot, resolvedStage)} (playground_bridge.js: ${bridgeKb} KiB)`,
  );
}

main();
