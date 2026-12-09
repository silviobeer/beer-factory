#!/usr/bin/env node
// factory log: the sole writer of <projects>/PROJ-<X>-<theme>/logs/events.jsonl. Envelope and per-type validation (in
// step with runner/schemas/events.schema.json), auto-fill from state.json, secret and path scrubbing, non-blocking vs
// FACTORY_LOG_STRICT=1, parallel writers losing no line, lock takeover only from a gone owner and timeouts, torn lines, query filters, the
// single-repo PROJ worktree writing the control checkout's log, `path` and `absorb`.
process.env.FACTORY_ENV ??= "/dev/null"; // the developer's factory .env (projects and docs folders) must not change the results
process.env.FACTORY_PROJECTS_DIR = "specs"; // the projects folder of the tests: specs/ in each fixture repo
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn, spawnSync } from "node:child_process";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const script = path.join(root, "skills/beerfac_5_implementing/scripts/log.mjs");
const factory = path.join(root, "skills/beerfac_factory/scripts/factory");
const temp = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "factory-log-")));
const work = path.join(temp, "repo"), base = path.join(work, "specs/PROJ-1-test"), events = path.join(base, "logs/events.jsonl");
fs.mkdirSync(base, { recursive: true });
const baseEnv = { ...process.env, FACTORY_LOG_STRICT: "", FACTORY_LOG: "", FACTORY_RUN_ID: "" };
const run = (args, env = {}) => spawnSync(process.execPath, [script, ...args], { cwd: work, encoding: "utf8", env: { ...baseEnv, ...env } });
const lines = () => fs.existsSync(events) ? fs.readFileSync(events, "utf8").split("\n").filter(Boolean) : [];
const last = () => JSON.parse(lines().at(-1));
const emit = (args, env) => { const r = run(args, env); assert.equal(r.status, 0, r.stderr); assert.equal(r.stderr, "", `unexpected warning: ${r.stderr}`); return r.stdout ? JSON.parse(r.stdout) : null; };
// A rejected write: non-blocking exits 0 with a warning and writes nothing; strict exits non-zero and writes nothing.
const rejected = (args, pattern, strictCode = 1) => {
  const before = lines().length;
  const soft = run(args);
  assert.equal(soft.status, 0, `non-blocking must exit 0: ${soft.stderr}`);
  assert.match(soft.stderr, /warning: event not recorded/);
  assert.match(soft.stderr, pattern);
  const hard = run(args, { FACTORY_LOG_STRICT: "1" });
  assert.equal(hard.status, strictCode, `strict exit for ${args.join(" ")}: ${hard.stderr}`);
  assert.match(hard.stderr, pattern);
  assert.equal(lines().length, before, "a rejected event must write nothing");
};

try {
  process.chdir(work);
  const log = await import(pathToFileURL(script).href);

  // 1. The embedded validation mirrors the schema's enums.
  const schema = JSON.parse(fs.readFileSync(path.join(root, "runner/schemas/events.schema.json"), "utf8"));
  assert.deepEqual(log.EVENT_TYPES, schema.properties.type.enum);
  assert.deepEqual(log.STATUSES, schema.properties.status.enum);
  assert.deepEqual(log.PHASES, schema.properties.phase.enum);
  assert.deepEqual(log.ACTOR_KINDS, schema.properties.actor.properties.kind.enum);
  assert.deepEqual(log.PROVIDERS, schema.properties.actor.properties.provider.enum);
  assert.deepEqual(log.LOOP_KINDS, schema.$defs.loopKind.enum);
  const loopRule = schema.allOf.find(rule => rule.if.properties.type.const === "loop.closed").then.properties.data;
  assert.deepEqual(log.LOOP_OUTCOMES, loopRule.properties.outcome.enum);
  assert.deepEqual(log.LEFTOVER_BUCKETS, loopRule.properties.leftover_items.items.properties.bucket.enum);
  assert.deepEqual(schema.required, ["v", "id", "ts", "proj", "theme", "type", "status", "actor", "data"]);
  const workerRule = schema.allOf.find(rule => rule.if.properties.type.const === "worker.lifecycle").then.properties.data;
  assert.deepEqual(log.WORKER_EVENTS, workerRule.properties.event.enum);
  assert.deepEqual(schema.allOf.map(rule => rule.if.properties.type.const).sort(), [...log.EVENT_TYPES].sort(), "every type has its data rule");
  // The whole per-type rule (data sub-schema and the envelope fields it needs) is embedded as published, descriptions aside.
  const bare = value => Array.isArray(value) ? value.map(bare) : value && typeof value === "object"
    ? Object.fromEntries(Object.entries(value).filter(([key]) => key !== "description").map(([key, item]) => [key, bare(item)])) : value;
  assert.deepEqual(log.DATA_RULES, Object.fromEntries(schema.allOf.map(rule => [rule.if.properties.type.const,
    { ...(rule.then.required ? { required: rule.then.required } : {}), data: bare(rule.then.properties.data) }])));
  assert.deepEqual(log.SCHEMA_DEFS, bare(schema.$defs));

  // 2. Writers: envelope, defaults, auto-fill from state.json, explicit flags win.
  assert.equal(fs.existsSync(path.join(base, "logs")), false);
  let e = emit(["emit", "1", "test", "check.completed", "--data", '{"check":"prds","exit_code":0}', "--echo"]);
  assert.match(e.id, /^evt_\d+_[0-9a-f]{8}$/); assert.equal(e.v, 1); assert.equal(e.proj, "PROJ-1"); assert.equal(e.theme, "test");
  assert.equal(e.status, "ok"); assert.deepEqual(e.actor, { kind: "script", provider: "local" });
  assert.equal(e.phase, undefined, "no state.json: nothing to auto-fill"); assert.equal(e.run_id, undefined);
  assert.deepEqual(last(), e, "the echoed event is the written line");
  assert.equal(run(["emit", "1", "test", "check.completed", "--data", '{"check":"plan"}']).stdout, "", "silent without --echo");
  fs.writeFileSync(path.join(base, "state.json"), JSON.stringify({ proj: "PROJ-1", theme: "test", phase: "P5", status: "running", waves: { current: 2 }, worktree: path.join(temp, "wt") }));
  e = emit(["emit", "1", "test", "gate.round", "--data", '{"round":1}', "--echo"], { FACTORY_RUN_ID: "run-42" });
  assert.equal(e.phase, "P5"); assert.equal(e.step, "5"); assert.equal(e.wave, 2); assert.equal(e.run_id, "run-42");
  e = emit(["emit", "1", "test", "quality.run", "--phase", "P6", "--step", "6", "--wave", "3", "--status", "reused", "--duration-ms", "1500",
    "--span", "sp_1", "--parent", "sp_0", "--run-id", "r1", "--actor", '{"kind":"runner","provider":"gemini","model":"m"}',
    "--refs", '{"commit":"abc","log":"5_progress/x.log"}', "--data", '{"stream":"build","reused":true,"attempt":2}', "--echo"]);
  assert.deepEqual([e.phase, e.step, e.wave, e.status, e.duration_ms, e.span_id, e.parent_span_id, e.run_id], ["P6", "6", 3, "reused", 1500, "sp_1", "sp_0", "r1"]);
  assert.deepEqual(e.actor, { kind: "runner", provider: "gemini", model: "m" }); assert.deepEqual(e.refs, { commit: "abc", log: "5_progress/x.log" });
  e = emit(["emit", "1", "test", "check.completed", "--phase", "P6", "--data", '{"check":"x"}', "--echo"]);
  assert.equal(e.wave, undefined, "the current wave is filled in P5 only"); assert.equal(e.step, "6", "a given phase decides the step");
  fs.writeFileSync(path.join(base, "state.json"), JSON.stringify({ proj: "PROJ-1", theme: "test", phase: "CP1", status: "pending" }));
  e = emit(["emit", "1", "test", "step.changed", "--data", '{"step":"3","status":"running"}', "--echo"]);
  assert.equal(e.step, undefined, "before CP1 approval: no step unless given"); assert.equal(e.phase, "CP1");
  assert.equal(emit(["emit", "1", "test", "step.changed", "--step", "3", "--data", '{"step":"3","status":"done"}', "--echo"]).step, "3");
  fs.writeFileSync(path.join(base, "state.json"), JSON.stringify({ proj: "PROJ-1", theme: "test", phase: "CP1", status: "approved" }));
  assert.equal(emit(["emit", "1", "test", "check.completed", "--data", '{"check":"cp1"}', "--echo"]).step, "5", "CP1 approved: Step 5");
  fs.writeFileSync(path.join(base, "state.json"), JSON.stringify({ proj: "PROJ-1", theme: "test", phase: "P5", status: "running", waves: { current: 1 }, worktree: path.join(temp, "wt") }));

  e = emit(["worker", "1", "test", "start", "--wave", "1", "--id", "PROJ-1-PRD-1-US-2", "--role", "frontend-implementer", "--echo"]);
  assert.match(e.data.attempt_id, /^att_\d+_[0-9a-f]{8}$/, "worker start auto-generates a stable attempt_id");
  assert.equal(e.span_id, e.data.attempt_id, "worker start uses attempt_id as default span_id");
  assert.deepEqual(e.refs, { story_id: "PROJ-1-PRD-1-US-2", attempt_id: e.data.attempt_id });
  e = emit(["worker", "1", "test", "start", "--wave", "1", "--id", "PROJ-1-PRD-1-US-2", "--role", "frontend-implementer",
    "--attempt", "att_custom_1", "--provider", "claude", "--session-id", "sess_abc123", "--span", "sp_override", "--echo"]);
  assert.equal(e.data.attempt_id, "att_custom_1"); assert.equal(e.data.provider, "claude"); assert.equal(e.data.session_id, "sess_abc123");
  assert.equal(e.span_id, "sp_override", "explicit --span overrides attempt_id default");
  assert.deepEqual(e.refs, { story_id: "PROJ-1-PRD-1-US-2", attempt_id: "att_custom_1", session_id: "sess_abc123" });
  e = emit(["worker", "1", "test", "end", "--wave", "1", "--id", "PROJ-1-PRD-1-US-2", "--role", "frontend-implementer", "--tier", "strong",
    "--model", "opus", "--mode", "parallel", "--outcome", "ok", "--duration-ms", "60000", "--files-owned", "4", "--files-touched", "3", "--echo"]);
  assert.equal(e.type, "worker.lifecycle"); assert.equal(e.actor.kind, "lead"); assert.equal(e.duration_ms, 60000);
  assert.deepEqual(e.data, { event: "end", worker_id: "PROJ-1-PRD-1-US-2", role: "frontend-implementer", kind: "story", tier: "strong", mode: "parallel",
    outcome: "ok", model: "opus", files_owned: 4, files_touched: 3 });
  assert.deepEqual(e.refs, { story_id: "PROJ-1-PRD-1-US-2" });
  e = emit(["worker", "1", "test", "end", "--wave", "1", "--id", "PROJ-1-PRD-1-US-2", "--role", "frontend-implementer",
    "--attempt", "att_custom_1", "--provider", "codex", "--session-id", "sess_xyz789", "--outcome", "ok", "--echo"]);
  assert.equal(e.span_id, "att_custom_1", "explicit --attempt sets span_id when --span omitted");
  assert.equal(e.data.provider, "codex"); assert.equal(e.data.session_id, "sess_xyz789");
  assert.deepEqual(e.refs, { story_id: "PROJ-1-PRD-1-US-2", attempt_id: "att_custom_1", session_id: "sess_xyz789" });
  assert.deepEqual(log.readEvents("1", "test", { type: "loop.closed" }), [], "a worker end closes no loop (no Inner Ralph loop is logged)");
  e = emit(["worker", "1", "test", "local-fallback", "--wave", "1", "--id", "F-PROJ-1-003", "--role", "micro-fixer", "--reason", "no peer", "--echo"]);
  assert.equal(e.status, "degraded"); assert.equal(e.data.kind, "fix"); assert.deepEqual(e.refs, { finding_id: "F-PROJ-1-003" });
  assert.equal(emit(["worker", "1", "test", "end", "--wave", "1", "--id", "PROJ-1-PRD-1-US-2", "--role", "implementer", "--outcome", "escalated", "--echo"]).status, "blocked");

  e = emit(["recovery", "1", "test", "--wave", "1", "--stage", "3", "--trigger", "same_failure", "--failed", "AC-1, AC-2", "--same-failure",
    "--root-cause", "flaky-test", "--resolved", "true", "--commits", "abc,def", "--echo"]);
  assert.deepEqual(e.data, { stage: 3, trigger: "same_failure", failed: ["AC-1", "AC-2"], same_failure: true, root_cause: "flaky-test", resolved: true, commits: ["abc", "def"] });
  assert.equal(e.status, "ok");
  assert.equal(emit(["recovery", "1", "test", "--wave", "1", "--stage", "1", "--trigger", "ac_red", "--failed", "AC-1", "--resolved", "false", "--echo"]).status, "failed");

  e = emit(["loop", "1", "test", "close", "--kind", "outer_ralph", "--cap", "3", "--iterations", "3", "--outcome", "escalated",
    "--start-reason", "wave_ac_red", "--end-reason", "cap_exhausted", "--round-ids", "rnd_1,rnd_2,rnd_3",
    "--convergence", "5,3,4", "--entered-blocking", "5", "--entered-advisory", "2", "--fixed", "3", "--false-positive", "1", "--reopened", "1",
    "--leftover-json", '[{"bucket":"carried_forward","id":"AC-3"},{"bucket":"deferred","id":"F-PROJ-1-009","severity":"medium"}]', "--echo"]);
  assert.equal(e.type, "loop.closed"); assert.equal(e.status, "failed");
  assert.deepEqual(e.data, { kind: "outer_ralph", cap: 3, iterations_used: 3, outcome: "escalated", first_pass: false, cap_hit: true,
    start_reason: "wave_ac_red", end_reason: "cap_exhausted", round_ids: ["rnd_1", "rnd_2", "rnd_3"],
    convergence: [5, 3, 4], entered: { blocking: 5, advisory: 2 }, resolved: { fixed: 3, false_positive: 1 }, reopened_in_loop: 1,
    deferred: 1, carried_forward: 1, blocked_external: 0, escalated: 0,
    leftover_items: [{ bucket: "carried_forward", id: "AC-3" }, { bucket: "deferred", id: "F-PROJ-1-009", severity: "medium" }], convergence_shape: "oscillation" });
  e = emit(["loop", "1", "test", "close", "--kind", "wave_gate", "--cap", "2", "--iterations", "1", "--outcome", "first_pass", "--deferred", "2", "--echo"]);
  assert.equal(e.data.first_pass, true); assert.equal(e.data.cap_hit, false); assert.equal(e.data.deferred, 2, "a given count wins"); assert.equal(e.data.convergence_shape, undefined);
  for (const [outcome, status] of [["resolved", "ok"], ["blocked_external", "blocked"], ["escalated", "failed"]]) {
    assert.equal(emit(["loop", "1", "test", "close", "--kind", "outer_ralph", "--cap", "3", "--iterations", "2", "--outcome", outcome, "--echo"]).status, status);
  }
  assert.equal(log.convergenceShape([4, 2, 0]), "solved"); assert.equal(log.convergenceShape([4, 2, 1]), "improving");
  assert.equal(log.convergenceShape([3, 3, 3]), "stagnation"); assert.equal(log.convergenceShape([3, 1, 2]), "oscillation");
  assert.equal(log.convergenceShape([2]), "single"); assert.equal(log.convergenceShape([]), undefined);
  assert.equal(log.loopClosedData({ kind: "wave_gate", cap: 3, iterations_used: 3, outcome: "resolved" }).cap_hit, false, "resolved on the last allowed round is no cap hit");
  assert.equal(log.loopClosedData({ kind: "outer_ralph", cap: 3, iterations_used: 3, outcome: "blocked_external" }).cap_hit, true, "blocked_external on the last allowed round is a cap hit");
  assert.equal(log.loopClosedData({ kind: "wave_gate", cap: 0, iterations_used: 9, outcome: "escalated" }).cap_hit, false, "cap 0: no cap");

  // 3. Scrubbing: tokens, secret-named environment values, the worktree, the working directory, $HOME.
  const secret = "s3cr3t-value-from-env";
  e = emit(["emit", "1", "test", "check.completed", "--refs", JSON.stringify({ log: `${work}/specs/PROJ-1-test/5_progress/x.log` }), "--data", JSON.stringify({
    check: "ci",
    a: "Authorization: Bearer abcdefghijklmnop.qrs", b: `key sk-ant-api03-${"a".repeat(24)} and sk-proj-${"b".repeat(20)}`,
    c: `gh ghp_${"c".repeat(36)} github_pat_${"d".repeat(30)} lab glpat-${"e".repeat(20)}`, d: `aws AKIA${"F".repeat(16)} slack xoxb-${"1".repeat(12)}`,
    e: `jwt eyJ${"g".repeat(12)}.${"h".repeat(12)}.${"i".repeat(12)}`, f: "password=hunter2hunter2 token: 0123456789abcdef", g: `env ${secret}`,
    h: `${work}/src/app.ts:12 and ${work}`, i: `${os.homedir()}/.claude/projects/x.jsonl`, j: `${path.join(temp, "wt")}/src/a.ts`,
    l: "total_tokens 12345678 stays", m: ["nested", { n: `${work}/deep` }],
  }), "--echo"], { MY_SERVICE_TOKEN: secret, SOME_PASSWORD_FILE: "/etc/not-a-secret" });
  const written = fs.readFileSync(events, "utf8");
  for (const leak of ["abcdefghijklmnop", "sk-ant-api03", "sk-proj-", "ghp_", "github_pat_", "glpat-", "AKIA", "xoxb-", "eyJ", "hunter2", "0123456789abcdef", secret, work, os.homedir(), temp])
    assert.equal(written.includes(leak), false, `leaked into the log: ${leak}`);
  assert.equal(e.data.a, "Authorization: Bearer [REDACTED]"); assert.equal(e.data.b, "key [REDACTED] and [REDACTED]");
  assert.equal(e.data.c, "gh [REDACTED] [REDACTED] lab [REDACTED]"); assert.equal(e.data.d, "aws [REDACTED] slack [REDACTED]");
  assert.equal(e.data.e, "jwt [REDACTED]"); assert.equal(e.data.f, "password=[REDACTED] token: [REDACTED]"); assert.equal(e.data.g, "env [REDACTED]");
  assert.equal(e.data.h, "src/app.ts:12 and ."); assert.equal(e.data.i, "~/.claude/projects/x.jsonl"); assert.equal(e.data.j, "<worktree>/src/a.ts");
  assert.equal(e.data.l, "total_tokens 12345678 stays"); assert.deepEqual(e.data.m, ["nested", { n: "deep" }]);
  assert.equal(e.refs.log, "specs/PROJ-1-test/5_progress/x.log");
  e = emit(["emit", "1", "test", "check.completed", "--data", JSON.stringify({ check: "x", k: `${work}2/other` }), "--echo"]);
  assert.equal(e.data.k, `${work}2/other`, "a sibling folder is not cut as if it were the working directory");
  assert.equal(log.scrub("/etc/not-a-secret"), "/etc/not-a-secret", "a path in a secret-named variable is not redacted");
  // Keys are scrubbed too: a secret-named variable's value or an absolute path used as a (nested) data key.
  const keySecret = "k3y-secret-from-env";
  e = emit(["emit", "1", "test", "check.completed", "--data", JSON.stringify({ check: "keys", nested: { [keySecret]: 1, [`${work}/src/k.ts`]: 2 } }), "--echo"],
    { MY_API_KEY: keySecret });
  assert.deepEqual(e.data.nested, { "[REDACTED]": 1, "src/k.ts": 2 });
  assert.equal(fs.readFileSync(events, "utf8").includes(keySecret), false, "a secret key leaked into the log");
  // factory worktree records the worktree as .worktree.path: scrubbed the same way.
  const stateFile = path.join(base, "state.json"), plain = fs.readFileSync(stateFile, "utf8");
  fs.writeFileSync(stateFile, JSON.stringify({ ...JSON.parse(plain), worktree: { path: path.join(temp, "wt"), control_path: work, branch: "proj/PROJ-1" } }));
  e = emit(["emit", "1", "test", "check.completed", "--data", JSON.stringify({ check: "x", j: `${path.join(temp, "wt")}/src/b.ts` }), "--echo"]);
  assert.equal(e.data.j, "<worktree>/src/b.ts");
  fs.writeFileSync(stateFile, plain);

  // 4. Rejections: non-blocking by default, failing with FACTORY_LOG_STRICT=1, nothing written either way.
  rejected(["emit", "1", "test", "bogus.type"], /unknown event type 'bogus.type'/);
  rejected(["emit", "1", "test", "check.completed", "--data", '{"check":"x"}', "--status", "great"], /status 'great'/);
  rejected(["emit", "1", "test", "check.completed", "--data", '{"check":"x"}', "--actor", '{"kind":"script","provider":"openai"}'], /actor.provider 'openai'/);
  rejected(["emit", "1", "test", "check.completed", "--data", '{"check":"x"}', "--actor", '{"kind":"robot"}'], /actor.kind 'robot'/);
  rejected(["emit", "1", "test", "check.completed"], /data.check is required/);
  rejected(["emit", "1", "test", "check.completed", "--data", "[1]"], /--data must be a JSON object/);
  rejected(["emit", "1", "test", "check.completed", "--data", "{oops"], /--data is not valid JSON/);
  rejected(["emit", "1", "test", "check.completed", "--data", '{"check":"x"}', "--wave", "0"], /--wave must be a whole number >= 1/);
  rejected(["emit", "1", "test", "check.completed", "--data", '{"check":"x"}', "--phase", "P9"], /phase 'P9'/);
  rejected(["emit", "1", "test", "check.completed", "--data", '{"check":"x"}', "--step", "9z"], /not a pipeline step/);
  rejected(["emit", "1", "test", "check.completed", "--data", '{"check":"x"}', "--refs", '{"commit":1}'], /refs must be an object of strings/);
  rejected(["emit", "1", "test", "worker.lifecycle", "--data", '{"event":"start","worker_id":"US-1","role":"implementer"}', "--phase", "P6"], /worker.lifecycle needs a wave/);
  rejected(["emit", "1", "test", "loop.closed", "--data", '{"kind":"wave_gate"}'], /data.cap is required/);
  // Only the wave gate's two loops are logged: loop.iteration and every other loop kind are gone.
  rejected(["emit", "1", "test", "loop.iteration", "--data", '{"kind":"wave_gate","iteration":1}'], /unknown event type 'loop.iteration'/);
  for (const kind of ["cross_review", "inner_ralph", "quality_mutation", "quality_sonar", "quality_review_build_lint", "p6_qa_fix", "p8_ci"]) {
    rejected(["emit", "1", "test", "loop.closed", "--data", JSON.stringify(log.loopClosedData({ kind, cap: 3, iterations_used: 1, outcome: "resolved" }))],
      /data.kind must be one of outer_ralph\|wave_gate/);
    rejected(["loop", "1", "test", "close", "--kind", kind, "--cap", "3", "--iterations", "1", "--outcome", "resolved"], /--kind must be one of outer_ralph\|wave_gate/);
  }
  rejected(["emit", "1", "test", "phase.changed", "--data", '{"from":"P5","to":"P6:running"}'], /data.from must be phase:status/);
  // Every data payload is checked against its type's sub-schema, not only the hand-picked fields.
  rejected(["emit", "1", "test", "context.compiled", "--data", '{"plan":5}'], /context.compiled: data.plan must be a string/);
  rejected(["emit", "1", "test", "context.compiled", "--data", '{"workers":{"US-1":{}}}'], /data.workers must be a list/);
  rejected(["emit", "1", "test", "step.changed", "--data", '{"step":"3","status":"done","reason":1}'], /data.reason must be a string/);
  rejected(["emit", "1", "test", "loop.closed", "--data", JSON.stringify(log.loopClosedData({ kind: "wave_gate", cap: 3, iterations_used: 1, outcome: "resolved",
    leftover_items: [{ bucket: "deferred", id: 7 }] }))], /data.leftover_items\[0\].id must be a string/);
  rejected(["emit", "1", "test", "loop.closed", "--data", JSON.stringify({ ...log.loopClosedData({ kind: "wave_gate", cap: 3, iterations_used: 1, outcome: "resolved" }),
    entered: { blocking: 1, advisory: 0, other: 2 } })], /unknown data field 'entered.other'/);
  rejected(["emit", "1", "test", "recovery.stage", "--wave", "1", "--data", '{"stage":1,"trigger":"ac_red","failed":[]}'], /data.failed must hold at least 1 item/);
  rejected(["emit", "1", "test", "worker.lifecycle", "--wave", "1", "--data", '{"event":"start","worker_id":"","role":"implementer"}'], /data.worker_id must be a non-empty string/);
  assert.equal(emit(["emit", "1", "test", "context.compiled", "--data", JSON.stringify({ compile_id: "cmp_1", wave_id: "wave-1", estimator: "ceil(chars / 4)", plan: "4_plan/wave-1.md", plan_sha: "abc",
    roles: [{ role: "implementer", total_tokens: 10 }], workers: [{ worker_id: "US-1", compiled_initial_tokens: 12 }] }), "--echo"]).data.plan, "4_plan/wave-1.md",
    "a context.compiled event as compile-context.mjs writes it");
  assert.equal(emit(["emit", "1", "test", "gate.round", "--data", '{"round":1,"round_id":"rnd_1","wave_id":"wave-1"}', "--refs", '{"round_id":"rnd_1"}', "--echo"]).data.round_id, "rnd_1");
  assert.equal(emit(["emit", "1", "test", "lane.completed", "--data", '{"lane":"claude:writer","session_id":"sess_lane_1"}', "--refs", '{"session_id":"sess_lane_1"}', "--echo"]).data.session_id, "sess_lane_1");
  rejected(["loop", "1", "test", "close", "--kind", "wave_gate", "--iterations", "1", "--outcome", "resolved"], /--cap is required/, 64);
  for (const dropped of ["won", "resolved_with_deferred", "carried_forward"]) {
    rejected(["loop", "1", "test", "close", "--kind", "wave_gate", "--cap", "3", "--iterations", "1", "--outcome", dropped], /--outcome must be one of/);
    rejected(["emit", "1", "test", "loop.closed", "--data", JSON.stringify(log.loopClosedData({ kind: "wave_gate", cap: 3, iterations_used: 1, outcome: dropped }))], /data.outcome must be one of/);
  }
  rejected(["loop", "1", "test", "close", "--kind", "wave_gate", "--cap", "3", "--iterations", "1", "--outcome", "resolved", "--round-ids", "bad id!"], /data.round_ids\[0\] must be a span id/);
  rejected(["loop", "1", "test", "close", "--kind", "lunch", "--cap", "3", "--iterations", "1", "--outcome", "resolved"], /--kind must be one of/);
  rejected(["loop", "1", "test", "close", "--kind", "wave_gate", "--cap", "-1", "--iterations", "1", "--outcome", "resolved"], /--cap must be a whole number/);
  rejected(["loop", "1", "test", "close", "--kind", "wave_gate", "--cap", "3", "--iterations", "3", "--outcome", "first_pass"], /first_pass with 3 iterations/);
  rejected(["loop", "1", "test", "close", "--kind", "wave_gate", "--cap", "3", "--iterations", "1", "--outcome", "resolved", "--leftover-json", '[{"bucket":"lost"}]'], /bucket must be one of/);
  rejected(["loop", "1", "test", "close", "--kind", "wave_gate", "--cap", "3", "--iterations", "1", "--outcome", "resolved", "--convergence", "3,x"], /--convergence must be whole numbers/);
  rejected(["loop", "1", "test", "close", "--kind", "wave_gate", "--cap", "3", "--iterations", "1", "--outcome", "resolved", "--iteration", "1"], /unknown flag --iteration/, 64);
  rejected(["loop", "1", "test", "iteration", "--kind", "wave_gate"], /loop needs <proj-x> <theme> close/, 64);
  for (const flag of ["--inner-found", "--inner-fixed", "--inner-unresolved"])
    rejected(["worker", "1", "test", "end", "--wave", "1", "--id", "US-1", "--role", "implementer", flag, "1"], new RegExp(`unknown flag ${flag}`), 64);
  rejected(["worker", "1", "test", "begin", "--wave", "1", "--id", "US-1", "--role", "implementer"], /worker event must be one of/, 64);
  rejected(["worker", "1", "test", "start", "--id", "US-1", "--role", "implementer"], /--wave is required/, 64);
  rejected(["worker", "1", "test", "start", "--wave", "1", "--id", "US-1", "--role", "Implementer!"], /data.role must be a lower-case slug/);
  rejected(["worker", "1", "test", "start", "--wave", "1", "--id", "US-1", "--role", "implementer", "--provider", "openai"], /--provider must be one of claude\|codex\|gemini/);
  rejected(["recovery", "1", "test", "--wave", "1", "--stage", "5", "--trigger", "x", "--failed", "AC-1"], /--stage must be one of/);
  rejected(["recovery", "1", "test", "--wave", "1", "--stage", "1", "--trigger", "x"], /--failed is required/, 64);
  rejected(["emit", "1", "test", "check.completed", "--bogus", "1"], /unknown flag --bogus/, 64);
  rejected(["collect", "1", "test"], /unknown subcommand 'collect'/, 64);
  rejected(["emit", "1", "Bad/Theme", "check.completed", "--data", '{"check":"x"}'], /invalid theme/);
  rejected(["emit", "x", "test", "check.completed", "--data", '{"check":"x"}'], /invalid PROJ number/);
  rejected(["emit", "2", "missing", "check.completed", "--data", '{"check":"x"}'], /does not exist — wrong proj\/theme/);
  // Without a configured projects folder the writer falls back to specs/ in the working directory (projects-root.mjs).
  const before = lines().length;
  const noRoot = run(["emit", "1", "test", "check.completed", "--data", '{"check":"default-root"}'], { FACTORY_PROJECTS_DIR: "", FACTORY_ENV: "/dev/null" });
  assert.equal(noRoot.status, 0, noRoot.stderr); assert.equal(noRoot.stderr, ""); assert.equal(lines().length, before + 1);
  assert.equal(last().data.check, "default-root");
  const elsewhere = path.join(temp, "projects"); fs.mkdirSync(path.join(elsewhere, "PROJ-1-test"), { recursive: true });
  const outside = run(["emit", "1", "test", "check.completed", "--data", JSON.stringify({ check: "outside", p: `${elsewhere}/PROJ-1-test/x.md` }), "--echo"],
    { FACTORY_PROJECTS_DIR: elsewhere, FACTORY_LOG_STRICT: "1" });
  assert.equal(outside.status, 0, outside.stderr); assert.equal(lines().length, before + 1, "a projects folder outside the repo gets its own log");
  assert.equal(JSON.parse(outside.stdout).data.p, "<projects>/PROJ-1-test/x.md", "the projects folder outside the working directory is scrubbed");
  assert.equal(JSON.parse(fs.readFileSync(path.join(elsewhere, "PROJ-1-test/logs/events.jsonl"), "utf8")).data.check, "outside");
  const off = lines().length;
  assert.equal(run(["emit", "1", "test", "check.completed", "--data", '{"check":"x"}'], { FACTORY_LOG: "off" }).status, 0);
  assert.equal(lines().length, off, "FACTORY_LOG=off writes nothing");
  assert.equal(run([]).status, 64); assert.equal(run(["--help"]).status, 0);

  // 5. In-process API (what quality.mjs, compile-context.mjs and findings.mjs import from "./log.mjs").
  let count = lines().length;
  const api = log.emitEvent({ proj: "1", theme: "test", type: "context.compiled", data: { role: "implementer", total_tokens: 1200 } });
  assert.equal(api.type, "context.compiled"); assert.equal(api.wave, 1); assert.equal(lines().length, count + 1);
  assert.equal(log.emitEvent({ proj: "PROJ-1", theme: "test", type: "gate.round", data: { round: 2 } }).proj, "PROJ-1", "PROJ-<n> is accepted as well");
  count = lines().length;
  const stderr = process.stderr.write; let warned = "";
  process.stderr.write = chunk => { warned += chunk; return true; };
  try { assert.equal(log.emitEvent({ proj: "1", theme: "test", type: "nope" }), null); } finally { process.stderr.write = stderr; }
  assert.match(warned, /warning: event not recorded/); assert.equal(lines().length, count);
  assert.throws(() => log.emitEvent({ proj: "1", theme: "test", type: "nope" }, { strict: true }), /unknown event type/);
  assert.throws(() => log.buildEvent({ proj: "1", theme: "test", type: "gate.round", data: { round: 1 }, colour: "red" }), /unknown envelope field 'colour'/);
  assert.deepEqual(log.validateEvent(last()), []);
  assert.ok(log.validateEvent({ ...last(), extra: 1 }).some(error => /unknown envelope field 'extra'/.test(error)));
  for (const line of lines()) assert.deepEqual(log.validateEvent(JSON.parse(line)), [], `every written line is valid: ${line}`);

  // 6. Concurrency: parallel processes (API and CLI) lose no line and leave no lock behind.
  fs.rmSync(events);
  const writer = path.join(temp, "writer.mjs");
  fs.writeFileSync(writer, `import { emitEvent } from ${JSON.stringify(pathToFileURL(script).href)};
const n = Number(process.argv[2]), id = process.argv[3];
for (let i = 0; i < n; i++) if (!emitEvent({ proj: "1", theme: "test", type: "gate.friction", data: { kind: "lock_wait", writer: id, i, pad: "x".repeat(2000) } }, { strict: true })) process.exit(3);
`);
  const spawnNode = args => new Promise((resolve, reject) => {
    const child = spawn(process.execPath, args, { cwd: work, env: { ...baseEnv, FACTORY_LOG_STRICT: "1" }, stdio: ["ignore", "ignore", "pipe"] });
    let error = ""; child.stderr.on("data", data => error += data);
    child.on("error", reject); child.on("exit", code => code === 0 ? resolve() : reject(new Error(`exit ${code}: ${error}`)));
  });
  const WRITERS = 8, EACH = 40, CLI = 12;
  await Promise.all([
    ...Array.from({ length: WRITERS }, (_, w) => spawnNode([writer, String(EACH), `w${w}`])),
    ...Array.from({ length: CLI }, (_, c) => spawnNode([script, "worker", "1", "test", "start", "--wave", "1", "--id", `PROJ-1-PRD-1-US-${c}`, "--role", "implementer"])),
  ]);
  const all = lines().map(line => JSON.parse(line));
  assert.equal(all.length, WRITERS * EACH + CLI, "parallel writers lost or merged lines");
  assert.equal(new Set(all.map(event => event.id)).size, all.length, "event ids are unique");
  for (let w = 0; w < WRITERS; w++) {
    const mine = all.filter(event => event.data.writer === `w${w}`).map(event => event.data.i);
    assert.deepEqual(mine, Array.from({ length: EACH }, (_, i) => i), `writer w${w}: its own events in order`);
  }
  assert.equal(all.filter(event => event.type === "worker.lifecycle").length, CLI);
  assert.equal(fs.existsSync(path.join(base, "logs/.events.lock")), false, "no lock left behind");
  assert.ok(fs.readFileSync(events, "utf8").endsWith("\n"));

  // 7. Lock safety: the lock records its owner (pid, host). It is taken over only from a writer provably gone (dead pid on
  // this host; without a readable owner or on another host: older than 2 minutes), never from a live one however old;
  // a held lock times out (non-blocking: warn, strict: fail) and nothing is written.
  const lock = path.join(base, "logs/.events.lock"), ownerFile = path.join(lock, "owner");
  const logsDir = path.join(base, "logs"), leftovers = () => fs.readdirSync(logsDir).filter(name => name.startsWith(".events.lock"));
  const age = ms => { const t = new Date(Date.now() - ms); fs.utimesSync(lock, t, t); };
  const holdLock = (owner, ageMs = 0) => { fs.mkdirSync(lock); if (owner) fs.writeFileSync(ownerFile, JSON.stringify(owner)); age(ageMs); };
  const takenOver = kind => {
    const n = lines().length;
    emit(["emit", "1", "test", "gate.friction", "--data", JSON.stringify({ kind }), "--echo"]);
    assert.equal(lines().length, n + 1, `${kind}: written`); assert.deepEqual(leftovers(), [], `${kind}: the orphaned lock and its takeover copy are gone`);
  };
  const notTakenOver = kind => {
    const n = lines().length;
    const r = run(["emit", "1", "test", "gate.friction", "--data", JSON.stringify({ kind })], { FACTORY_LOG_LOCK_TIMEOUT_MS: "150", FACTORY_LOG_STRICT: "1" });
    assert.equal(r.status, 1, `${kind}: ${r.stderr}`); assert.match(r.stderr, /could not acquire .*within 150ms/);
    assert.equal(lines().length, n, `${kind}: a lock timeout writes nothing`);
    assert.equal(fs.existsSync(lock), true, `${kind}: the lock is not taken over`); fs.rmSync(lock, { recursive: true });
  };
  const deadPid = spawnSync(process.execPath, ["-e", "process.stdout.write(String(process.pid))"], { encoding: "utf8" }).stdout;
  const host = os.hostname();
  holdLock(null, 10 * 60000); takenOver("ownerless_old"); // the writer died between mkdir and owner file (or an older log.mjs)
  holdLock({ pid: Number(deadPid), host, token: "t" }); takenOver("dead_owner"); // a dead pid on this host: at once
  holdLock({ pid: process.pid, host, token: "t" }, 10 * 60000); notTakenOver("live_owner_old"); // a slow live writer keeps its lock
  holdLock({ pid: Number(deadPid), host: `${host}-elsewhere`, token: "t" }); notTakenOver("other_host_young"); // liveness unknown: age decides
  holdLock({ pid: Number(deadPid), host: `${host}-elsewhere`, token: "t" }, 10 * 60000); takenOver("other_host_old");
  holdLock(null, 60000); notTakenOver("ownerless_young");
  count = lines().length;
  fs.mkdirSync(lock);
  const held = run(["emit", "1", "test", "gate.friction", "--data", '{"kind":"held"}'], { FACTORY_LOG_LOCK_TIMEOUT_MS: "150" });
  assert.equal(held.status, 0); assert.match(held.stderr, /could not acquire .*within 150ms/);
  assert.equal(lines().length, count, "a lock timeout writes nothing"); fs.rmdirSync(lock);
  // A writer records itself in its lock and removes it afterwards; parallel writers taking turns leave nothing behind.
  const ownerSeen = path.join(temp, "owner-seen.mjs");
  fs.writeFileSync(ownerSeen, `import fs from "node:fs";
const lock = process.argv[2]; let seen = null;
for (const t = Date.now(); Date.now() - t < 5000 && !seen;) { try { seen = JSON.parse(fs.readFileSync(lock + "/owner", "utf8")); } catch { /* not yet */ } }
process.stdout.write(JSON.stringify(seen));
`);
  const watcher = spawn(process.execPath, [ownerSeen, lock], { stdio: ["ignore", "pipe", "inherit"] });
  let watched = ""; watcher.stdout.on("data", data => watched += data);
  const watcherDone = new Promise(resolve => watcher.on("exit", resolve));
  const smallWriter = path.join(temp, "small-writer.mjs");
  fs.writeFileSync(smallWriter, `import { emitEvent } from ${JSON.stringify(pathToFileURL(script).href)};
for (let i = 0; i < 200; i++) if (!emitEvent({ proj: "1", theme: "test", type: "gate.friction", data: { kind: "owner_check" } }, { strict: true })) process.exit(3);
`);
  await spawnNode([smallWriter]);
  await watcherDone;
  const seen = JSON.parse(watched);
  assert.ok(seen && Number.isInteger(seen.pid) && seen.host === host && /^[0-9a-f]{16}$/.test(seen.token), `the lock names its owner: ${watched}`);
  assert.deepEqual(leftovers(), [], "no lock left behind");

  // 8. A torn last line (writer died mid-write) is closed first; readers skip it with a warning.
  fs.appendFileSync(events, '{"v":1,"id":"evt_torn');
  emit(["emit", "1", "test", "gate.friction", "--data", '{"kind":"after_torn"}']);
  const raw = fs.readFileSync(events, "utf8").split("\n");
  assert.equal(raw.at(-3), '{"v":1,"id":"evt_torn'); assert.equal(JSON.parse(raw.at(-2)).data.kind, "after_torn");
  const torn = run(["query", "1", "test", "--type", "gate.friction", "--json"]);
  assert.equal(torn.status, 0); assert.match(torn.stderr, /skipped 1 unreadable line/);
  assert.equal(JSON.parse(torn.stdout).at(-1).data.kind, "after_torn");

  // 9. Symlinks are refused (the log must not be redirected outside the PROJ folder).
  fs.renameSync(events, `${events}.real`); fs.symlinkSync(`${events}.real`, events);
  rejected(["emit", "1", "test", "gate.friction", "--data", '{"kind":"x"}'], /refusing symlink/);
  fs.unlinkSync(events); fs.renameSync(`${events}.real`, events);

  // 10. query: filters, prefix types, JSON and text output, errors.
  fs.rmSync(events);
  emit(["emit", "1", "test", "check.completed", "--phase", "P0", "--data", '{"check":"preflight"}']);
  emit(["loop", "1", "test", "close", "--kind", "wave_gate", "--cap", "3", "--iterations", "2", "--outcome", "resolved", "--wave", "2"]);
  emit(["emit", "1", "test", "gate.round", "--wave", "2", "--status", "failed", "--data", '{"round":1}']);
  emit(["worker", "1", "test", "start", "--wave", "1", "--id", "PROJ-1-PRD-1-US-1", "--role", "implementer"]);
  const q = (...args) => { const r = run(["query", "1", "test", ...args, "--json"]); assert.equal(r.status, 0, r.stderr); return JSON.parse(r.stdout); };
  assert.equal(q().length, 4);
  assert.deepEqual(q("--type", "gate.*,loop.*").map(event => event.type), ["loop.closed", "gate.round"]);
  assert.deepEqual(q("--type", "check.completed,worker.lifecycle").map(event => event.type), ["check.completed", "worker.lifecycle"]);
  assert.equal(q("--wave", "2").length, 2); assert.equal(q("--wave", "1").length, 1);
  assert.equal(q("--phase", "P0").length, 1); assert.equal(q("--phase", "P5").length, 3);
  assert.equal(q("--status", "failed").length, 1); assert.equal(q("--step", "5").length, 4);
  assert.equal(q("--since", "2000-01-01T00:00:00Z").length, 4); assert.equal(q("--since", new Date(Date.now() + 60000).toISOString()).length, 0);
  const text = run(["query", "1", "test", "--type", "loop.closed,worker.lifecycle"]);
  assert.equal(text.status, 0); assert.match(text.stdout, /loop\.closed +ok +P5 wave 2 +wave_gate 2\/3 resolved/);
  assert.match(text.stdout, /worker\.lifecycle +ok +P5 wave 1 +start PROJ-1-PRD-1-US-1 \(implementer\)/);
  assert.deepEqual(log.readEvents("1", "test", { type: "loop.closed" }).map(event => event.data.kind), ["wave_gate"]);
  fs.rmSync(events); assert.deepEqual(q(), [], "no log yet: an empty list");
  assert.equal(run(["query", "9", "nope"]).status, 2, "a missing PROJ folder");
  assert.equal(run(["query", "1", "test", "--since", "yesterday-ish"]).status, 64);
  assert.equal(run(["query", "1"]).status, 64);

  // 11. Through the dispatcher: `factory log` reaches this script and passes the exit code on.
  const viaFactory = spawnSync("bash", [factory, "log", "emit", "1", "test", "check.completed", "--data", '{"check":"factory"}', "--echo"], { cwd: work, encoding: "utf8", env: baseEnv });
  assert.equal(viaFactory.status, 0, viaFactory.stderr); assert.equal(JSON.parse(viaFactory.stdout).data.check, "factory");
  assert.equal(spawnSync("bash", [factory, "log", "emit", "1", "test", "nope"], { cwd: work, encoding: "utf8", env: { ...baseEnv, FACTORY_LOG_STRICT: "1" } }).status, 1);
  // 12. The copy next to findings.mjs (beerfac_6_qa) runs on its own in the skill tree (its imports resolve there).
  const sibling = spawnSync(process.execPath, [path.join(root, "skills/beerfac_6_qa/scripts/log.mjs"), "emit", "1", "test", "check.completed", "--data", '{"check":"qa"}', "--echo"],
    { cwd: work, encoding: "utf8", env: { ...baseEnv, FACTORY_LOG_STRICT: "1" } });
  assert.equal(sibling.status, 0, sibling.stderr); assert.equal(JSON.parse(sibling.stdout).data.check, "qa");

  // 13. Single-repo PROJ worktree: the PROJ folder inside its state's .worktree.path writes and reads the control
  // checkout's log (one file, never removed with the worktree); auto-fill still comes from the worktree's state.
  // `path` prints the resolved file, `absorb` merges a second copy idempotently.
  const control = path.join(temp, "control"), tree = path.join(temp, "control-proj2");
  const ctlBase = path.join(control, "specs/PROJ-2-wt"), wtBase = path.join(tree, "specs/PROJ-2-wt");
  const ctlEvents = path.join(ctlBase, "logs/events.jsonl"), wtEvents = path.join(wtBase, "logs/events.jsonl");
  fs.mkdirSync(ctlBase, { recursive: true }); fs.mkdirSync(wtBase, { recursive: true });
  fs.writeFileSync(path.join(ctlBase, "state.json"), JSON.stringify({ proj: "PROJ-2", theme: "wt", phase: "CP1", status: "approved" }));
  const wtState = { proj: "PROJ-2", theme: "wt", phase: "P5", status: "running", waves: { current: 3 }, worktree: { path: tree, control_path: control } };
  fs.writeFileSync(path.join(wtBase, "state.json"), JSON.stringify(wtState));
  const runIn = (cwd, args, env = {}) => spawnSync(process.execPath, [script, ...args], { cwd, encoding: "utf8", env: { ...baseEnv, FACTORY_LOG_STRICT: "1", ...env } });
  const ok = (r, what) => { assert.equal(r.status, 0, `${what}: ${r.stderr}`); return r.stdout; };
  const fileLines = file => fs.existsSync(file) ? fs.readFileSync(file, "utf8").split("\n").filter(Boolean).map(line => JSON.parse(line)) : [];
  assert.equal(ok(runIn(tree, ["path", "2", "wt"]), "path in the worktree").trim(), ctlEvents, "the worktree resolves to the control checkout's log");
  assert.equal(ok(runIn(control, ["path", "2", "wt"]), "path in the control checkout").trim(), ctlEvents);
  ok(runIn(control, ["emit", "2", "wt", "check.completed", "--data", '{"check":"before-prepare"}']), "control emit");
  const inTree = JSON.parse(ok(runIn(tree, ["emit", "2", "wt", "gate.round", "--data", '{"round":1}', "--echo"]), "worktree emit"));
  assert.equal(inTree.phase, "P5"); assert.equal(inTree.wave, 3, "auto-fill reads the worktree's state");
  assert.equal(fs.existsSync(path.join(wtBase, "logs")), false, "nothing is written in the worktree");
  assert.deepEqual(fileLines(ctlEvents).map(event => event.type), ["check.completed", "gate.round"]);
  for (const cwd of [tree, control]) {
    assert.deepEqual(JSON.parse(ok(runIn(cwd, ["query", "2", "wt", "--json"]), "query")).map(event => event.type), ["check.completed", "gate.round"]);
  }
  // The in-process reader and the lock follow the same file; the lock lives next to it.
  process.chdir(tree);
  assert.equal(path.resolve(log.eventsPath("2", "wt")), ctlEvents);
  assert.deepEqual(log.readEvents("2", "wt").map(event => event.type), ["check.completed", "gate.round"]);
  fs.mkdirSync(path.join(ctlBase, "logs/.events.lock"));
  assert.equal(runIn(tree, ["emit", "2", "wt", "gate.round", "--data", '{"round":2}'], { FACTORY_LOG_LOCK_TIMEOUT_MS: "100" }).status, 1, "the control log's lock serialises the worktree too");
  fs.rmdirSync(path.join(ctlBase, "logs/.events.lock"));
  process.chdir(work);
  // No redirect: a missing control checkout (local file, absorbed at cleanup) and a PROJ folder outside the worktree.
  fs.writeFileSync(path.join(wtBase, "state.json"), JSON.stringify({ ...wtState, worktree: { path: tree, control_path: path.join(temp, "gone") } }));
  assert.equal(ok(runIn(tree, ["path", "2", "wt"]), "missing control").trim(), wtEvents);
  const shared = path.join(temp, "shared-projects"), sharedBase = path.join(shared, "PROJ-2-wt");
  fs.mkdirSync(sharedBase, { recursive: true });
  fs.writeFileSync(path.join(sharedBase, "state.json"), JSON.stringify(wtState));
  assert.equal(ok(runIn(tree, ["path", "2", "wt"], { FACTORY_PROJECTS_DIR: shared }), "shared projects folder").trim(), path.join(sharedBase, "logs/events.jsonl"),
    "a projects folder outside the worktree (multi-repo) is the log of every checkout");
  fs.writeFileSync(path.join(wtBase, "state.json"), JSON.stringify(wtState));

  // absorb: valid events of this PROJ the log lacks, appended (a clean line byte for byte); duplicates, junk and other PROJs skipped.
  const [early] = fileLines(ctlEvents);
  const stray = [1, 2].map(i => ({ ...early, id: `evt_${1700000000000 + i}_0000000${i}`, data: { check: `stray-${i}` } }));
  const strayLines = [JSON.stringify(stray[0]), JSON.stringify(early), "{}", '{"v":1,"id":"evt_torn', JSON.stringify({ ...stray[1], id: "evt_1700000000009_00000009", proj: "PROJ-7" }), JSON.stringify(stray[1])];
  const strayFile = path.join(temp, "stray.jsonl"); fs.writeFileSync(strayFile, `${strayLines.join("\n")}\n`);
  const absorbed = runIn(tree, ["absorb", "2", "wt", "--from", strayFile]);
  assert.equal(ok(absorbed, "absorb").trim(), "2"); assert.match(absorbed.stderr, /2 event\(s\) added .*; 1 already there, 3 line\(s\) skipped/);
  assert.deepEqual(fileLines(ctlEvents).map(event => event.data.check ?? event.data.round), ["before-prepare", 1, "stray-1", "stray-2"]);
  assert.equal(fs.readFileSync(ctlEvents, "utf8").split("\n").filter(Boolean).at(-1), JSON.stringify(stray[1]), "the line is kept as written");
  assert.equal(ok(runIn(tree, ["absorb", "2", "wt", "--from", strayFile], { FACTORY_LOG: "off" }), "absorb again").trim(), "0", "absorb is idempotent (and not switched off)");
  assert.equal(ok(runIn(control, ["absorb", "2", "wt", "--from", ctlEvents]), "absorb the log itself").trim(), "0");
  assert.equal(fileLines(ctlEvents).length, 4);
  // The absorbed lines go through emit's scrubbing and validation: a secret never reaches the log through absorb, a
  // schema-invalid event is skipped, and the id is kept, so a second run still adds nothing.
  const leakSecret = "env-secret-for-absorb";
  const leaky = { ...early, id: "evt_1700000000003_00000003", data: { check: "leaky", auth: "Authorization: Bearer abcdefghijklmnop.qrs", nested: { [leakSecret]: `${tree}/src/x.ts` } } };
  const invalid = { ...early, id: "evt_1700000000004_00000004", type: "context.compiled", data: { plan: 5 } };
  const leakFile = path.join(temp, "leaky.jsonl"); fs.writeFileSync(leakFile, `${JSON.stringify(leaky)}\n${JSON.stringify(invalid)}\n`);
  const absorbedLeak = runIn(tree, ["absorb", "2", "wt", "--from", leakFile], { MY_SERVICE_TOKEN: leakSecret });
  assert.equal(ok(absorbedLeak, "absorb a leaky line").trim(), "1"); assert.match(absorbedLeak.stderr, /1 event\(s\) added .*; 0 already there, 1 line\(s\) skipped/);
  const logged = fs.readFileSync(ctlEvents, "utf8");
  for (const leak of ["abcdefghijklmnop", leakSecret, tree]) assert.equal(logged.includes(leak), false, `absorb leaked into the log: ${leak}`);
  const leakQuery = ok(runIn(tree, ["query", "2", "wt", "--json"], { MY_SERVICE_TOKEN: leakSecret }), "query after absorb");
  assert.equal(leakQuery.includes("abcdefghijklmnop"), false, "query shows no absorbed secret");
  const absorbedEvent = fileLines(ctlEvents).at(-1);
  assert.equal(absorbedEvent.id, leaky.id, "absorb keeps the id");
  assert.deepEqual(absorbedEvent.data, { check: "leaky", auth: "Authorization: Bearer [REDACTED]", nested: { "[REDACTED]": "src/x.ts" } });
  assert.equal(ok(runIn(tree, ["absorb", "2", "wt", "--from", leakFile], { MY_SERVICE_TOKEN: leakSecret }), "absorb the leaky file again").trim(), "0", "the scrubbed event is deduplicated by its id");
  assert.equal(fileLines(ctlEvents).length, 5);
  assert.equal(runIn(tree, ["absorb", "2", "wt"]).status, 64, "--from is required");
  assert.equal(runIn(tree, ["absorb", "2", "wt", "--from", path.join(temp, "none.jsonl")]).status, 1, "a missing file fails");
  fs.symlinkSync(strayFile, path.join(temp, "link.jsonl"));
  assert.equal(runIn(tree, ["absorb", "2", "wt", "--from", path.join(temp, "link.jsonl")]).status, 1, "a symlink is refused");
  assert.equal(runIn(tree, ["path", "9", "nope"]).status, 2, "path of a missing PROJ folder");
  assert.equal(runIn(tree, ["path", "2"]).status, 64);

  // 14. A state transition logs phase.changed / step.changed only: P6:done or P6:blocked closes no P6 fix loop.
  const state = (...args) => {
    const r = spawnSync("bash", [factory, "state", ...args], { cwd: work, encoding: "utf8", env: { ...baseEnv, FACTORY_LOG_STRICT: "1" } });
    assert.equal(r.status, 0, r.stderr);
  };
  const p6Events = path.join(work, "specs/PROJ-3-p6/logs/events.jsonl");
  for (const theme of ["p6", "p6b"]) {
    fs.mkdirSync(path.join(work, `specs/PROJ-3-${theme}`), { recursive: true });
    state("init", "3", theme);
    for (const to of ["CP1 running", "CP1 approved", "P0 running", "P0 done", "P5 running", "P5 done", "P6 running"]) state("transition", "3", theme, ...to.split(" "));
  }
  state("transition", "3", "p6", "P6", "done");
  state("transition", "3", "p6b", "P6", "blocked", "--reason", "a finding out of attempts");
  for (const file of [p6Events, path.join(work, "specs/PROJ-3-p6b/logs/events.jsonl")]) {
    const types = [...new Set(fileLines(file).map(event => event.type))].sort();
    assert.deepEqual(types, ["phase.changed", "step.changed"], `a P6 stop or finish writes no loop event (${file})`);
  }
  console.log("test-log: ok");
} finally {
  process.chdir(root);
  fs.rmSync(temp, { recursive: true, force: true });
}
