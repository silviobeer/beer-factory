#!/usr/bin/env node
process.env.FACTORY_ENV ??= "/dev/null"; // the developer's factory .env (projects and docs folders) must not change the results
process.env.FACTORY_LOG_STRICT = "1"; // every finding.lifecycle event must be valid and written
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn, spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const temp = fs.mkdtempSync(path.join(os.tmpdir(), "stage-findings-"));
try {
  // findings.mjs is single-source and byte-identical across providers; run once.
  for (const provider of ["shared"]) {
    const work = path.join(temp, provider); fs.mkdirSync(work);
    const base = path.join(work, "specs/PROJ-1-test"); fs.mkdirSync(base, { recursive: true });
    const script = path.join(root, "skills/beerfac_6_qa/scripts/findings.mjs");
    const run = (args, input) => spawnSync(process.execPath, [script, ...args], { cwd: work, input, encoding: "utf8" });
    const ok = (args, input) => { const result = run(args, input); assert.equal(result.status, 0, result.stderr); return result.stdout; };
    const record = JSON.stringify({ source: "cross-review", severity: "high", summary: "Check contract", file: "spec.md", anchor: "contract" });
    const stages = { concept: "1_concept", requirements: "2_PRDs", architecture: "3-4_plan", qa: "6_qa", docs: "7_documentation", delivery: "8_delivery", implementation: "5_progress" };
    const initial = JSON.parse(ok(["list", "1", "test"])); assert.equal(initial.findings.length, 0);
    assert.deepEqual(fs.readdirSync(base), [], "reads must not create ledgers");
    // Parallel writers share the project lock and allocate unique global IDs.
    await Promise.all(Object.keys(stages).map(stage => new Promise((resolve, reject) => {
      const child = spawn(process.execPath, [script, "add", "1", "test", "--stage", stage], { cwd: work, stdio: ["pipe", "pipe", "pipe"] });
      let error = ""; child.stderr.on("data", data => error += data);
      child.on("error", reject); child.on("exit", code => code === 0 ? resolve() : reject(new Error(error)));
      child.stdin.end(record);
    })));
    const aggregate = () => JSON.parse(ok(["list", "1", "test"])).findings;
    assert.equal(aggregate().length, 7); assert.equal(new Set(aggregate().map(f => f.id)).size, 7);
    assert.equal(fs.existsSync(path.join(base, "findings.json")), false, "no central copy");
    // Parallel writers each log their add under the shared event lock: one event per finding, its stage named.
    const events = () => fs.readFileSync(path.join(base, "logs/events.jsonl"), "utf8").trim().split("\n").map(line => JSON.parse(line));
    const adds = events().filter(e => e.type === "finding.lifecycle" && e.data.action === "add");
    assert.deepEqual(adds.map(e => e.data.stage).sort(), Object.keys(stages).sort());
    assert.deepEqual(new Set(adds.map(e => e.refs.finding_id)), new Set(aggregate().map(f => f.id)));
    for (const e of adds) assert.equal(e.step, { concept: "1", requirements: "2", architecture: "3", qa: "6", docs: "7", delivery: "8", implementation: "5" }[e.data.stage]);
    for (const [stage, directory] of Object.entries(stages)) {
      const file = path.join(base, directory, "findings.json");
      const findings = JSON.parse(fs.readFileSync(file)).findings; assert.equal(findings.length, 1);
      const id = findings[0].id;
      assert.equal(JSON.parse(ok(["list", "1", "test", "--stage", stage])).findings[0].id, id);
      ok(["set-status", "1", "test", id, "fixed", "abc"]);
      // Without --stage, a status change names the stage of the ledger that owns the finding.
      const last = events().at(-1);
      assert.equal(last.data.action, "set-status"); assert.equal(last.refs.finding_id, id);
      assert.equal(last.data.stage, stage);
      ok(["record-attempt", "1", "test", id]);
      assert.equal(JSON.parse(fs.readFileSync(file)).findings[0].fix_attempts, 1);
      ok(["add", "1", "test", "--stage", stage], record);
      assert.equal(JSON.parse(fs.readFileSync(file)).findings[0].status, "open", "re-report reopens in its own stage");
      assert.equal(aggregate().length, 7);
    }
    // Plan and architecture share their artifact folder and dedupe there.
    ok(["add", "1", "test", "--stage", "plan"], record); assert.equal(aggregate().length, 7);
    assert.equal(JSON.parse(ok(["stats", "1", "test"])).open_blocking, 7);
    ok(["set-status", "1", "test", aggregate()[0].id, "deferred"]);
    assert.equal(JSON.parse(ok(["stats", "1", "test"])).open_blocking, 6);
    const before = fs.readFileSync(path.join(base, "1_concept/findings.json"), "utf8");
    assert.equal(run(["add", "1", "test", "--stage", "../2b_handoff"], record).status, 1);
    assert.equal(fs.readFileSync(path.join(base, "1_concept/findings.json"), "utf8"), before);
    // Generated packages are excluded, even if they contain a findings.json file.
    fs.mkdirSync(path.join(base, "2b_handoff/run"), { recursive: true });
    fs.writeFileSync(path.join(base, "2b_handoff/run/findings.json"), "invalid generated artifact");
    assert.equal(aggregate().length, 7);
    // Corrupt ledgers fail closed, rather than making gates see zero findings.
    const ledger = path.join(base, "6_qa/findings.json"); const bytes = fs.readFileSync(ledger);
    fs.writeFileSync(ledger, "broken"); assert.notEqual(run(["list", "1", "test"]).status, 0); fs.writeFileSync(ledger, bytes);
    fs.unlinkSync(ledger); fs.symlinkSync(path.join(base, "1_concept/findings.json"), ledger);
    assert.notEqual(run(["list", "1", "test"]).status, 0);
    console.log(`${provider}: stage ledgers, aggregation, concurrency, owner updates and trust boundaries passed`);
  }
} finally { fs.rmSync(temp, { recursive: true, force: true }); }
