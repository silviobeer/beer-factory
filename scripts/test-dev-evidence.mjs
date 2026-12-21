import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import { join } from "node:path";
import { assertEvidence, fingerprint } from "../skills/beerfac_4-dev/scripts/dev-evidence.mjs";

const path = fs.realpathSync(fs.mkdtempSync(join(os.tmpdir(), "factory-evidence-")));
Object.assign(process.env, { HOME: path, FACTORY_ENV: "/dev/null", GIT_CONFIG_NOSYSTEM: "1", FIXTURE_INPUT: "one" });
delete process.env.FACTORY_PROJECTS_DIR;
delete process.env.FACTORY_DOCS_DIR;
const git = (...args) => execFileSync("git", args, { cwd: path, encoding: "utf8" }).trim();
try {
  git("init", "-b", "main");
  git("config", "user.name", "Fixture");
  git("config", "user.email", "fixture@example.invalid");
  fs.writeFileSync(join(path, ".gitignore"), ".env.local\n");
  git("add", ".gitignore");
  git("commit", "-m", "base");
  const space = { path, id: "repo", base: git("rev-parse", "HEAD"), branch: "main" };
  const ac = { id: "AC-1", type: "unit", command: "node --test", tests: ["case"], env: ["FIXTURE_INPUT"], cwd: ".", timeout: 5 };
  fs.symlinkSync("..", join(path, "outside"));
  assert.throws(() => fingerprint(space, [{ ...ac, cwd: "outside" }]), /Unsafe cwd/);
  fs.unlinkSync(join(path, "outside"));
  const target = join(path, ".git", "test-env");
  fs.writeFileSync(target,"one");
  fs.symlinkSync(target,join(path,".env.local"));
  const linked = fingerprint(space,[ac]);
  fs.writeFileSync(target,"two");
  assert.notEqual(fingerprint(space,[ac]), linked);
  fs.unlinkSync(join(path,".env.local"));
  const hash = fingerprint(space, [ac]);
  const row = { ...ac, exit: 0, durationMs: 15, outputDigest: "0".repeat(64), fingerprint: hash };
  const check = (receipts = [row]) => assertEvidence(space, [ac], receipts, hash);
  check();
  for (const change of [{ exit: 1 }, { skipped: true }, { timedOut: true }, { tests: [] }, { type: "native" },
    { outputDigest: "" }, { fingerprint: "old" }, { command: "true" }, { timeout: 6 }])
    assert.throws(() => check([{ ...row, ...change }]), /receipt/);
  assert.throws(() => check([]), /coverage/);
  const logs = join(path, "specs", "PROJ-905-example", "logs");
  fs.mkdirSync(logs, { recursive: true });
  fs.writeFileSync(join(logs, "fixture.txt"), "log");
  check();
  process.env.FIXTURE_INPUT = "two";
  assert.throws(() => check(), /stale/);
  process.env.FIXTURE_INPUT = "one";
  fs.writeFileSync(join(path, ".env.local"), "fixture");
  assert.throws(() => check(), /stale/);
  fs.unlinkSync(join(path, ".env.local"));
  fs.writeFileSync(join(path, "test.js"), "first");
  const first = fingerprint(space, [ac]);
  fs.writeFileSync(join(path, "test.js"), "second");
  assert.notEqual(first, fingerprint(space, [ac]));
  assert.throws(() => check(), /dirty/);
  git("add", "test.js");
  git("commit", "-m", "repair");
  assert.throws(() => check(), /stale/);
  assert.throws(() => assertEvidence(space, [ac], [row], fingerprint(space, [ac])), /receipt/);
  console.log("dev-evidence: ok");
} finally {
  fs.rmSync(path, { recursive: true, force: true });
}
