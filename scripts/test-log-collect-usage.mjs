#!/usr/bin/env node
// factory log collect-usage: real per-worker API usage (Initial Load level 2) from synthetic, anonymized provider
// transcripts (scripts/fixtures/log-usage: Claude subagent transcripts, Codex rollouts; __WORKTREE__ is replaced with the
// fixture worktree). Claude and Codex parsing, worker matching (worker file, role file + Brief, another PROJ's worker file
// or Brief line, explore agents), still-running transcripts, the link to context.compiled (overhead_ratio), dedupe on a second run, the --wave
// and --provider filters, a missing transcript folder as a clean no-op, and the schema mirror of worker.usage.
process.env.FACTORY_ENV ??= "/dev/null"; // the developer's factory .env (projects and docs folders) must not change the results
process.env.FACTORY_PROJECTS_DIR = "specs"; // the projects folder of the tests: specs/ in the fixture repo
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const script = path.join(root, "skills/beerfac_5_implementing/scripts/log.mjs");
const fixtures = path.join(root, "scripts/fixtures/log-usage");
const temp = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "factory-log-usage-")));
const work = path.join(temp, "repo"), base = path.join(work, "specs/PROJ-1-test"), events = path.join(base, "logs/events.jsonl");
const claudeDir = path.join(temp, "claude-projects"), codexDir = path.join(temp, "codex-sessions");
fs.mkdirSync(base, { recursive: true });
fs.writeFileSync(path.join(base, "state.json"), JSON.stringify({ proj: "PROJ-1", theme: "test", phase: "P5", status: "running", waves: { current: 2 },
  worktree: { path: work, control_path: path.join(temp, "control"), branch: "proj/PROJ-1" } }));
const env = { ...process.env, FACTORY_LOG_STRICT: "1", FACTORY_LOG: "", FACTORY_RUN_ID: "", CLAUDE_CONFIG_DIR: path.join(temp, "no-claude"),
  CODEX_HOME: path.join(temp, "no-codex") };
const run = (args, extra = {}) => spawnSync(process.execPath, [script, ...args], { cwd: work, encoding: "utf8", env: { ...env, ...extra } });
const collect = (flags = [], extra) => {
  const r = run(["collect-usage", "1", "test", "--claude-dir", claudeDir, "--codex-dir", codexDir, ...flags], extra);
  assert.equal(r.status, 0, r.stderr); assert.equal(r.stderr, "", `unexpected warning: ${r.stderr}`);
  return r.stdout;
};
const usage = () => (fs.existsSync(events) ? fs.readFileSync(events, "utf8").split("\n").filter(Boolean).map(l => JSON.parse(l)) : [])
  .filter(e => e.type === "worker.usage");
const byWorker = id => usage().find(e => e.data.worker_id === id);
// Copy a fixture tree, replacing __WORKTREE__ in file names' parents and contents.
function install(from, to) {
  for (const entry of fs.readdirSync(from, { withFileTypes: true })) {
    const src = path.join(from, entry.name), dst = path.join(to, entry.name);
    if (entry.isDirectory()) install(src, dst);
    else { fs.mkdirSync(to, { recursive: true }); fs.writeFileSync(dst, fs.readFileSync(src, "utf8").replaceAll("__WORKTREE__", work)); }
  }
}

try {
  process.chdir(work);
  const log = await import(pathToFileURL(script).href);

  // 1. The embedded worker.usage / lane.completed rules mirror the schema.
  const schema = JSON.parse(fs.readFileSync(path.join(root, "runner/schemas/events.schema.json"), "utf8"));
  const rule = type => schema.allOf.find(r => r.if.properties.type.const === type).then.properties.data;
  const usageRule = rule("worker.usage");
  assert.deepEqual(usageRule.required, log.USAGE_REQUIRED);
  assert.equal(usageRule.additionalProperties, false);
  assert.deepEqual(usageRule.properties.provider.enum, log.USAGE_PROVIDERS);
  assert.deepEqual(usageRule.properties.source.enum, log.USAGE_SOURCES);
  assert.deepEqual(usageRule.properties.matched_by.enum, log.USAGE_MATCHES);
  assert.deepEqual(usageRule.properties.totals.required, log.USAGE_TOTALS);
  assert.deepEqual(Object.keys(usageRule.properties).sort(), [...log.USAGE_REQUIRED, "role", "kind", "matched_by", "attempt_id", "session_id", "model", "started_at", "ended_at"].sort());
  assert.deepEqual(rule("lane.completed").required, ["lane"]);
  assert.ok(log.validateEvent({ v: 1, id: "evt_1_0000abcd", ts: "2026-12-01T00:00:00Z", proj: "PROJ-1", theme: "test", type: "lane.completed",
    status: "ok", actor: { kind: "runner" }, data: { lane: "claude:writer", tokens_in: -1 } }).some(e => /tokens_in/.test(e)), "lane token counts are whole numbers");

  // 2. No transcript folder at all: a clean no-op (exit 0, nothing written), strict included.
  let out = collect();
  assert.match(out, /^collect-usage: 0 worker\.usage event\(s\) written/);
  assert.equal(fs.existsSync(events), false, "a no-op writes no log");
  const quiet = run(["collect-usage", "1", "test"]); // defaults (CLAUDE_CONFIG_DIR, CODEX_HOME) point at empty temp folders
  assert.equal(quiet.status, 0, quiet.stderr); assert.match(quiet.stdout, /0 worker\.usage/);

  // Initial Load level 1: context.compiled events (an older wave-1 value, then the latest; a per-worker event of wave 2).
  for (const [wave, data] of [
    [1, { workers: [{ worker_id: "PROJ-1-PRD-1-US-1", compiled_initial_tokens: 9999 }] }],
    [1, { workers: [{ worker_id: "PROJ-1-PRD-1-US-1", role: "backend-implementer", compiled_initial_tokens: 5000 }], roles: [{ role: "backend-implementer", total_tokens: 2500 }] }],
    [2, { worker_id: "PROJ-1-PRD-2-US-1", role: "backend-implementer", compiled_initial_tokens: 8000 }],
  ]) assert.ok(log.emitEvent({ proj: "1", theme: "test", type: "context.compiled", wave, data }, { strict: true }));

  // Claude Code names the project folder after the worktree with every non-alphanumeric character as "-".
  install(path.join(fixtures, "claude"), path.join(claudeDir, work.replace(/[^A-Za-z0-9]/g, "-")));
  install(path.join(fixtures, "codex"), codexDir);

  // 3. Claude only, wave 1: the story worker and the fix worker; the explore agent, another PROJ's worker file, this PROJ's
  //    role file with a Brief naming PROJ-2's story, and a Brief naming PROJ-12's story (PROJ-1 is its prefix) are no
  //    workers of PROJ-1; the still-running transcript waits.
  out = collect(["--provider", "claude", "--wave", "1"]);
  assert.match(out, /2 worker\.usage event\(s\) written; 0 already collected, 4 transcript\(s\) of no worker, 1 still running/);
  assert.equal(usage().length, 2);
  const story = byWorker("PROJ-1-PRD-1-US-1");
  assert.equal(story.wave, 1); assert.equal(story.phase, "P5"); assert.equal(story.status, "ok");
  assert.deepEqual(story.actor, { kind: "worker", provider: "claude", model: "claude-fixture-model", role: "backend-implementer" });
  assert.deepEqual(story.refs, { transcript_id: "claude:a0000000000000001", session_id: "a0000000000000001", story_id: "PROJ-1-PRD-1-US-1" });
  assert.equal(story.duration_ms, 300000);
  assert.deepEqual(story.data, {
    worker_id: "PROJ-1-PRD-1-US-1", role: "backend-implementer", kind: "story", provider: "claude", source: "claude-transcript",
    matched_by: "worker-file", session_id: "a0000000000000001", model: "claude-fixture-model",
    // split lines of one API message count once; the <synthetic> message is no turn
    turn1_context_tokens: 9003, post_brief_context_tokens: 13002, brief_delta_tokens: 3999, peak_context_tokens: 15505,
    totals: { input: 10, cache_read: 22000, cache_creation: 15500, output: 1220, turns: 3, cost_usd: null },
    compiled_initial_tokens: 5000, overhead_ratio: 2.6, // the latest context.compiled entry wins
    started_at: "2026-12-01T10:00:00.000Z", ended_at: "2026-12-01T10:05:00.000Z",
  });
  assert.equal(usage().some(e => /PROJ-(2|12)-/.test(e.data.worker_id)), false, "no other PROJ's story is attributed to PROJ-1");
  const fix = byWorker("F-PROJ-1-003");
  assert.equal(fix.data.kind, "fix"); assert.equal(fix.data.matched_by, "role-file"); assert.equal(fix.wave, 1);
  assert.deepEqual(fix.refs, { transcript_id: "claude:a0000000000000002", session_id: "a0000000000000002", finding_id: "F-PROJ-1-003" });
  assert.equal(fix.data.turn1_context_tokens, 7004); assert.equal(fix.data.post_brief_context_tokens, 8501);
  assert.equal(fix.data.compiled_initial_tokens, 2500, "a fix worker's compiled load is its role file");
  assert.equal(fix.data.overhead_ratio, 3.4);
  assert.equal(fix.data.totals.cost_usd, 0.0168, "cost only from what the transcript reports");

  // 4. Second run: the Claude transcripts are not collected again; the Codex rollout of the worktree is (wave 2). The
  //    rollout of another cwd is ignored; the rollout without task_complete waits.
  out = collect();
  assert.match(out, /1 worker\.usage event\(s\) written; 2 already collected, 4 transcript\(s\) of no worker, 2 still running/);
  assert.equal(usage().some(e => /PROJ-(2|12)-/.test(e.data.worker_id)), false, "without --wave, a Brief of another PROJ stays unattributed");
  const codex = byWorker("PROJ-1-PRD-2-US-1");
  assert.equal(codex.wave, 2); assert.equal(codex.actor.provider, "codex"); assert.equal(codex.actor.model, "codex-fixture-model");
  assert.deepEqual(codex.refs, { transcript_id: "codex:00000000-0000-4000-9000-00000000c0d1", session_id: "00000000-0000-4000-9000-00000000c0d1", story_id: "PROJ-1-PRD-2-US-1" });
  assert.deepEqual(codex.data, {
    worker_id: "PROJ-1-PRD-2-US-1", kind: "story", provider: "codex", source: "codex-rollout", matched_by: "worker-file",
    session_id: "00000000-0000-4000-9000-00000000c0d1", model: "codex-fixture-model",
    // a repeated token_count (same totals) is no new turn
    turn1_context_tokens: 12000, post_brief_context_tokens: 20000, brief_delta_tokens: 8000, peak_context_tokens: 21000,
    totals: { input: 20000, cache_read: 33000, cache_creation: 0, output: 800, turns: 3, cost_usd: null }, // Codex reports no cost
    compiled_initial_tokens: 8000, overhead_ratio: 2.5,
    started_at: "2026-12-01T15:00:00.000Z", ended_at: "2026-12-01T15:00:10.000Z",
  });

  // 5. Dedupe: a third run writes nothing.
  const count = usage().length;
  out = collect();
  assert.match(out, /0 worker\.usage event\(s\) written; 3 already collected/);
  assert.equal(usage().length, count);

  // 6. The finished running transcript is collected on the next run (it was never marked collected).
  const running = path.join(claudeDir, work.replace(/[^A-Za-z0-9]/g, "-"), "session-0001/subagents/agent-a0000000000000004");
  fs.writeFileSync(`${running}.meta.json`, JSON.stringify({ agentType: "factory-frontend-implementer", finished: true }));
  out = collect(["--provider", "claude", "--echo"]);
  const late = out.trim().split("\n").map(l => JSON.parse(l));
  assert.equal(late.length, 1); assert.equal(late[0].data.worker_id, "PROJ-1-PRD-1-US-2"); assert.equal(late[0].data.role, "frontend-implementer");
  assert.equal(late[0].data.post_brief_context_tokens, null, "no turn after the brief read: null, not an estimate");
  assert.equal(late[0].data.overhead_ratio, null); assert.equal(late[0].data.compiled_initial_tokens, null);

  // 6b. Session-id binding, attempt-id binding, failed brief Read rejection, and verified Read -> attempt_id linking.
  const subagentsDir = path.join(claudeDir, work.replace(/[^A-Za-z0-9]/g, "-"), "session-0001/subagents");
  const codexDayDir = path.join(codexDir, "2026/12/01");
  const emitWorker = args => {
    const r = run(["worker", "1", "test", ...args, "--echo"]);
    assert.equal(r.status, 0, r.stderr);
    return JSON.parse(r.stdout);
  };
  // Session-id binding without any brief file Read or Brief: line
  emitWorker(["start", "--wave", "2", "--id", "PROJ-1-PRD-2-US-9", "--role", "backend-implementer",
    "--attempt", "att_sess_1", "--provider", "claude", "--session-id", "a0000000000000091", "--run-id", "run_sess_1"]);
  fs.writeFileSync(path.join(subagentsDir, "agent-a0000000000000091.jsonl"), [
    JSON.stringify({ type: "user", timestamp: "2026-12-01T18:00:00.000Z", message: { role: "user", content: "Do the task." } }),
    JSON.stringify({ type: "assistant", timestamp: "2026-12-01T18:00:05.000Z", message: { id: "msg_b1", role: "assistant", model: "claude-fixture-model",
      content: [{ type: "text", text: "Completed the work." }], usage: { input_tokens: 10, cache_read_input_tokens: 2000, cache_creation_input_tokens: 500, output_tokens: 100 } } }),
  ].join("\n") + "\n");
  fs.writeFileSync(path.join(subagentsDir, "agent-a0000000000000091.meta.json"), JSON.stringify({ finished: true }));

  // Attempt-id binding on Codex without any brief file path or Brief: line
  emitWorker(["start", "--wave", "2", "--id", "PROJ-1-PRD-2-US-8", "--role", "frontend-implementer",
    "--attempt", "att_hint_2", "--provider", "codex", "--run-id", "run_att_2"]);
  fs.writeFileSync(path.join(codexDayDir, "rollout-2026-12-01T18-10-00-00000000-0000-4000-9000-00000000c0d9.jsonl"), [
    JSON.stringify({ timestamp: "2026-12-01T18:10:00.000Z", type: "session_meta", payload: { id: "00000000-0000-4000-9000-00000000c0d9", cwd: work } }),
    JSON.stringify({ timestamp: "2026-12-01T18:10:00.100Z", type: "event_msg", payload: { type: "task_started" } }),
    JSON.stringify({ timestamp: "2026-12-01T18:10:00.200Z", type: "turn_context", payload: { cwd: work, model: "codex-fixture-model" } }),
    JSON.stringify({ timestamp: "2026-12-01T18:10:00.300Z", type: "response_item", payload: { type: "message", role: "user",
      content: [{ type: "input_text", text: "Attempt: att_hint_2\nImplement the UI change." }] } }),
    JSON.stringify({ timestamp: "2026-12-01T18:10:05.000Z", type: "response_item", payload: { type: "message", role: "assistant",
      content: [{ type: "output_text", text: "All done." }] } }),
    JSON.stringify({ timestamp: "2026-12-01T18:10:05.100Z", type: "event_msg", payload: { type: "token_count", info: {
      total_token_usage: { input_tokens: 6000, cached_input_tokens: 1000, cache_write_input_tokens: 0, output_tokens: 200 },
      last_token_usage: { input_tokens: 6000, cached_input_tokens: 1000, cache_write_input_tokens: 0, output_tokens: 200 } } } }),
    JSON.stringify({ timestamp: "2026-12-01T18:10:06.000Z", type: "event_msg", payload: { type: "task_complete" } }),
  ].join("\n") + "\n");

  // Failed Claude brief Read (tool_result is_error: true) must NOT match as worker-file
  fs.writeFileSync(path.join(subagentsDir, "agent-a0000000000000092.jsonl"), [
    JSON.stringify({ type: "user", timestamp: "2026-12-01T18:20:00.000Z", message: { role: "user", content: "Inspect brief." } }),
    JSON.stringify({ type: "assistant", timestamp: "2026-12-01T18:20:01.000Z", message: { id: "msg_err1", role: "assistant", model: "claude-fixture-model",
      content: [{ type: "tool_use", id: "toolu_err1", name: "Read", input: { file_path: `${work}/specs/PROJ-1-test/context/workers/wave-2/PROJ-1-PRD-2-US-7.md` } }],
      usage: { input_tokens: 5, cache_read_input_tokens: 0, cache_creation_input_tokens: 4000, output_tokens: 50 } } }),
    JSON.stringify({ type: "user", timestamp: "2026-12-01T18:20:01.200Z", message: { role: "user",
      content: [{ type: "tool_result", tool_use_id: "toolu_err1", is_error: true, content: "File does not exist." }] } }),
    JSON.stringify({ type: "assistant", timestamp: "2026-12-01T18:20:03.000Z", message: { id: "msg_err2", role: "assistant", model: "claude-fixture-model",
      content: [{ type: "text", text: "Could not read file." }],
      usage: { input_tokens: 5, cache_read_input_tokens: 4000, cache_creation_input_tokens: 200, output_tokens: 40 } } }),
  ].join("\n") + "\n");
  fs.writeFileSync(path.join(subagentsDir, "agent-a0000000000000092.meta.json"), JSON.stringify({ finished: true }));

  // Failed Codex brief command (non-zero exit_code) must NOT match as worker-file
  fs.writeFileSync(path.join(codexDayDir, "rollout-2026-12-01T18-25-00-00000000-0000-4000-9000-00000000c0da.jsonl"), [
    JSON.stringify({ timestamp: "2026-12-01T18:25:00.000Z", type: "session_meta", payload: { id: "00000000-0000-4000-9000-00000000c0da", cwd: work } }),
    JSON.stringify({ timestamp: "2026-12-01T18:25:00.100Z", type: "event_msg", payload: { type: "task_started" } }),
    JSON.stringify({ timestamp: "2026-12-01T18:25:01.000Z", type: "response_item", payload: { type: "function_call", name: "exec_command", call_id: "call_fail",
      arguments: JSON.stringify({ cmd: "cat specs/PROJ-1-test/context/workers/wave-2/PROJ-1-PRD-2-US-5.md" }) } }),
    JSON.stringify({ timestamp: "2026-12-01T18:25:01.100Z", type: "response_item", payload: { type: "function_call_output", call_id: "call_fail",
      output: JSON.stringify({ output: "No such file", metadata: { exit_code: 1 } }) } }),
    JSON.stringify({ timestamp: "2026-12-01T18:25:02.000Z", type: "event_msg", payload: { type: "task_complete" } }),
  ].join("\n") + "\n");

  // Verified Claude brief Read (tool_result is_error: false) matches worker-file and links to worker start's auto-generated attempt_id
  const us6Start = emitWorker(["start", "--wave", "2", "--id", "PROJ-1-PRD-2-US-6", "--role", "backend-implementer", "--run-id", "run_us6"]);
  fs.writeFileSync(path.join(subagentsDir, "agent-a0000000000000093.jsonl"), [
    JSON.stringify({ type: "user", timestamp: "2026-12-01T18:30:00.000Z", message: { role: "user", content: "Implement US-6." } }),
    JSON.stringify({ type: "assistant", timestamp: "2026-12-01T18:30:01.000Z", message: { id: "msg_ok1", role: "assistant", model: "claude-fixture-model",
      content: [{ type: "tool_use", id: "toolu_ok1", name: "Read", input: { file_path: `${work}/specs/PROJ-1-test/context/workers/wave-2/PROJ-1-PRD-2-US-6.md` } }],
      usage: { input_tokens: 4, cache_read_input_tokens: 0, cache_creation_input_tokens: 5000, output_tokens: 60 } } }),
    JSON.stringify({ type: "user", timestamp: "2026-12-01T18:30:01.200Z", message: { role: "user",
      content: [{ type: "tool_result", tool_use_id: "toolu_ok1", is_error: false, content: "(synthetic brief)" }] } }),
    JSON.stringify({ type: "assistant", timestamp: "2026-12-01T18:30:04.000Z", message: { id: "msg_ok2", role: "assistant", model: "claude-fixture-model",
      content: [{ type: "text", text: "Brief: PROJ-1-PRD-2-US-6" }],
      usage: { input_tokens: 2, cache_read_input_tokens: 5000, cache_creation_input_tokens: 2500, output_tokens: 200 } } }),
  ].join("\n") + "\n");
  fs.writeFileSync(path.join(subagentsDir, "agent-a0000000000000093.meta.json"), JSON.stringify({ finished: true }));

  const bound = log.collectUsage("1", "test", { claudeDir, codexDir });
  assert.equal(bound.events.length, 3, "session-id, attempt-id, and verified worker-file are collected; failed reads are skipped");
  assert.deepEqual(bound.by_provider, {
    claude: { matched: 2, collected: 3, unmatched: 5, running: 0 },
    codex: { matched: 1, collected: 1, unmatched: 1, running: 1 },
  });
  assert.equal(byWorker("PROJ-1-PRD-2-US-7"), undefined, "failed Claude tool_result (is_error: true) must not match as worker-file");
  assert.equal(byWorker("PROJ-1-PRD-2-US-5"), undefined, "failed Codex function_call_output (exit_code: 1) must not match as worker-file");

  const sessEv = byWorker("PROJ-1-PRD-2-US-9");
  assert.equal(sessEv.data.matched_by, "session-id"); assert.equal(sessEv.wave, 2);
  assert.equal(sessEv.data.attempt_id, "att_sess_1"); assert.equal(sessEv.data.session_id, "a0000000000000091");
  assert.equal(sessEv.parent_span_id, "att_sess_1"); assert.equal(sessEv.run_id, "run_sess_1");
  assert.deepEqual(sessEv.refs, { transcript_id: "claude:a0000000000000091", session_id: "a0000000000000091", attempt_id: "att_sess_1", story_id: "PROJ-1-PRD-2-US-9" });

  const attEv = byWorker("PROJ-1-PRD-2-US-8");
  assert.equal(attEv.data.matched_by, "attempt-id"); assert.equal(attEv.wave, 2);
  assert.equal(attEv.data.attempt_id, "att_hint_2"); assert.equal(attEv.data.session_id, "00000000-0000-4000-9000-00000000c0d9");
  assert.equal(attEv.parent_span_id, "att_hint_2"); assert.equal(attEv.run_id, "run_att_2");
  assert.deepEqual(attEv.refs, { transcript_id: "codex:00000000-0000-4000-9000-00000000c0d9", session_id: "00000000-0000-4000-9000-00000000c0d9", attempt_id: "att_hint_2", story_id: "PROJ-1-PRD-2-US-8" });

  const okEv = byWorker("PROJ-1-PRD-2-US-6");
  assert.equal(okEv.data.matched_by, "worker-file"); assert.equal(okEv.wave, 2);
  assert.equal(okEv.data.attempt_id, us6Start.data.attempt_id); assert.equal(okEv.parent_span_id, us6Start.data.attempt_id);
  assert.equal(okEv.run_id, "run_us6"); assert.equal(okEv.data.post_brief_context_tokens, 7502);
  assert.deepEqual(okEv.refs, { transcript_id: "claude:a0000000000000093", session_id: "a0000000000000093", attempt_id: us6Start.data.attempt_id, story_id: "PROJ-1-PRD-2-US-6" });

  // 7. Every written event passes the embedded validation; no absolute path of the fixture leaks into the log.
  for (const e of usage()) assert.deepEqual(log.validateEvent(e), [], JSON.stringify(e));
  assert.equal(fs.readFileSync(events, "utf8").includes(temp), false, "no absolute fixture path in the log");

  // 8. FACTORY_LOG=off: no-op; a wrong PROJ is non-blocking without strict; a bad flag is refused under strict.
  assert.equal(run(["collect-usage", "1", "test", "--claude-dir", claudeDir], { FACTORY_LOG: "off" }).status, 0);
  const missing = run(["collect-usage", "9", "missing", "--claude-dir", claudeDir], { FACTORY_LOG_STRICT: "" });
  assert.equal(missing.status, 0); assert.match(missing.stderr, /warning: event not recorded: .*does not exist/);
  const bad = run(["collect-usage", "1", "test", "--provider", "gemini"]);
  assert.equal(bad.status, 1); assert.match(bad.stderr, /--provider must be one of auto\|claude\|codex/);
  assert.equal(run(["collect-usage", "1"]).status, 64);

  console.log("log-collect-usage: ok (schema mirror, no-op, claude story + fix workers, other PROJs never attributed, codex rollout, dedupe, running transcripts, overhead_ratio, filters)");
} finally {
  process.chdir(root);
  fs.rmSync(temp, { recursive: true, force: true });
}
