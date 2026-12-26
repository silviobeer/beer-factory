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
    const script = path.join(root, "skills/beerfac_4-dev/scripts/findings.mjs");
    const run = (args, input, env) => spawnSync(process.execPath, [script, ...args], { cwd: work, input, encoding: "utf8", env: env ? { ...process.env, ...env } : process.env });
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
    // Restore valid QA ledger before lock safety tests.
    fs.unlinkSync(ledger); fs.writeFileSync(ledger, bytes);

    // Lock safety: .findings.lock records {pid, host, token}; live owners are never stolen regardless of age,
    // dead PIDs on this host are taken over immediately, and ownerless/foreign-host locks fall back to 2 minutes.
    const lock = path.join(base, ".findings.lock"), ownerFile = path.join(lock, "owner");
    const lockLeftovers = () => fs.readdirSync(base).filter(name => name.startsWith(".findings.lock"));
    const holdLock = (owner, ageMs = 0) => {
      fs.mkdirSync(lock);
      if (owner) fs.writeFileSync(ownerFile, JSON.stringify(owner));
      const t = new Date(Date.now() - ageMs);
      fs.utimesSync(lock, t, t);
    };
    const host = os.hostname();
    const deadPid = Number(spawnSync(process.execPath, ["-e", "process.stdout.write(String(process.pid))"], { encoding: "utf8" }).stdout);
    assert.ok(Number.isInteger(deadPid) && deadPid > 0, "got exited child pid");
    const qaLedgerBefore = fs.readFileSync(ledger, "utf8");

    // 1. Live owner with mtime backdated 5 minutes (> 30s legacy threshold and > 2m orphan threshold): never stolen.
    const liveOwner = { pid: process.pid, host, token: "live-owner-token" };
    holdLock(liveOwner, 5 * 60000);
    const liveTimedOut = run(
      ["add", "1", "test", "--stage", "qa"],
      JSON.stringify({ source: "qa", severity: "low", summary: "Must not write while live owner holds lock" }),
      { FACTORY_FINDINGS_LOCK_TIMEOUT_MS: "200" },
    );
    assert.equal(liveTimedOut.status, 1, `live owner lock should time out: ${liveTimedOut.stderr}`);
    assert.match(liveTimedOut.stderr, /could not acquire ledger lock within 200ms/);
    assert.equal(fs.readFileSync(ledger, "utf8"), qaLedgerBefore, "timed-out waiter must not mutate findings.json");
    assert.equal(fs.existsSync(lock), true, "live owner's lock directory must remain intact");
    assert.deepEqual(JSON.parse(fs.readFileSync(ownerFile, "utf8")), liveOwner, "live owner's owner file must remain intact");
    assert.deepEqual(lockLeftovers(), [".findings.lock"], "no stale takeover leftovers for live owner");
    fs.rmSync(lock, { recursive: true, force: true });

    // 2. Dead PID on this host (even with fresh mtime): taken over immediately and mutation succeeds.
    holdLock({ pid: deadPid, host, token: "dead-owner-token" }, 0);
    const afterDead = run(
      ["add", "1", "test", "--stage", "qa"],
      JSON.stringify({ source: "qa", severity: "low", summary: "Added after dead owner takeover" }),
      { FACTORY_FINDINGS_LOCK_TIMEOUT_MS: "500" },
    );
    assert.equal(afterDead.status, 0, `dead owner lock should be taken over: ${afterDead.stderr}`);
    assert.deepEqual(lockLeftovers(), [], "dead owner takeover leaves no lock leftovers");
    assert.ok(JSON.parse(fs.readFileSync(ledger, "utf8")).findings.some(f => f.summary === "Added after dead owner takeover"));

    // 3. Ownerless lock: young (60s, < 2m) is NOT stolen; old (5m, > 2m) IS taken over.
    const qaLedgerMid = fs.readFileSync(ledger, "utf8");
    holdLock(null, 60000);
    const ownerlessYoung = run(
      ["add", "1", "test", "--stage", "qa"],
      JSON.stringify({ source: "qa", severity: "low", summary: "Must not steal young ownerless lock" }),
      { FACTORY_FINDINGS_LOCK_TIMEOUT_MS: "200" },
    );
    assert.equal(ownerlessYoung.status, 1, "young ownerless lock must not be stolen before 2m");
    assert.equal(fs.readFileSync(ledger, "utf8"), qaLedgerMid, "young ownerless timeout must not mutate findings.json");
    assert.equal(fs.existsSync(lock), true, "young ownerless lock remains intact");
    fs.rmSync(lock, { recursive: true, force: true });

    holdLock(null, 5 * 60000);
    const ownerlessOld = run(
      ["add", "1", "test", "--stage", "qa"],
      JSON.stringify({ source: "qa", severity: "low", summary: "Added after old ownerless takeover" }),
      { FACTORY_FINDINGS_LOCK_TIMEOUT_MS: "500" },
    );
    assert.equal(ownerlessOld.status, 0, `old ownerless lock (>2m) should be taken over: ${ownerlessOld.stderr}`);
    assert.deepEqual(lockLeftovers(), [], "old ownerless takeover leaves no lock leftovers");
    assert.ok(JSON.parse(fs.readFileSync(ledger, "utf8")).findings.some(f => f.summary === "Added after old ownerless takeover"));

    // 3b. Foreign-host owner: liveness cannot be checked locally, so age decides (young held, >2m taken over).
    const qaLedgerForeign = fs.readFileSync(ledger, "utf8");
    holdLock({ pid: deadPid, host: `${host}-elsewhere`, token: "other-host-token" }, 0);
    const foreignYoung = run(
      ["add", "1", "test", "--stage", "qa"],
      JSON.stringify({ source: "qa", severity: "low", summary: "Must not steal young foreign lock" }),
      { FACTORY_FINDINGS_LOCK_TIMEOUT_MS: "200" },
    );
    assert.equal(foreignYoung.status, 1, "young foreign-host lock must not be stolen");
    assert.equal(fs.readFileSync(ledger, "utf8"), qaLedgerForeign, "foreign-host timeout must not mutate findings.json");
    fs.rmSync(lock, { recursive: true, force: true });

    holdLock({ pid: deadPid, host: `${host}-elsewhere`, token: "other-host-token" }, 5 * 60000);
    const foreignOld = run(
      ["add", "1", "test", "--stage", "qa"],
      JSON.stringify({ source: "qa", severity: "low", summary: "Added after old foreign takeover" }),
      { FACTORY_FINDINGS_LOCK_TIMEOUT_MS: "500" },
    );
    assert.equal(foreignOld.status, 0, `old foreign-host lock (>2m) should be taken over: ${foreignOld.stderr}`);
    assert.deepEqual(lockLeftovers(), [], "old foreign-host takeover leaves no lock leftovers");
    assert.ok(JSON.parse(fs.readFileSync(ledger, "utf8")).findings.some(f => f.summary === "Added after old foreign takeover"));

    // 4. Mid-mutation fail() (calls process.exit(1), skipping finally) still releases its lock via the exit hook.
    const missingId = run(["set-status", "1", "test", "F-PROJ-1-999", "fixed"]);
    assert.equal(missingId.status, 1);
    assert.deepEqual(lockLeftovers(), [], "exit hook must release lock on mid-mutation fail()");

    console.log(`${provider}: stage ledgers, aggregation, concurrency, owner updates, lock safety and trust boundaries passed`);
  }
} finally { fs.rmSync(temp, { recursive: true, force: true }); }
