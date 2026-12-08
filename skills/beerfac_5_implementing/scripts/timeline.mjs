#!/usr/bin/env node
// timeline.mjs — read-only efficiency report: where a PROJ run spent its time, how many review
// rounds each phase needed, and the counter-metrics that keep speed honest. Writes nothing.
// Sources: state.json (history, cross_review, lanes, stops, waves, pr), the PROJ branch's commits,
// the aggregated findings ledgers and the wave gate's ralph-wave-N.json evidence; the PROJ event log
// (logs/events.jsonl, read through ./log.mjs) is the primary source of the telemetry sections below.
//
//   timeline.mjs <proj-x> <theme> [--json | --format md|json] [--now <iso>]   one run in detail
//   timeline.mjs --all [projects-dir] [--last N] [--json | --format md|json|csv] [--now <iso>]
//       one row per PROJ under projects-dir (default: the projects folder), the last N PROJs by number with --last;
//       md adds the Factory Scorecard once any PROJ has telemetry; --format json|csv print the rows and the scorecard
//       (sorted keys and rows); --json keeps the older output (an array of the per-PROJ reports)
//
// Telemetry sections (each only when its data exists, so a PROJ without it reads exactly as before):
// Worker Initial Load & Token Usage (context.compiled, worker.lifecycle, worker.usage; 5_progress/context-load.json),
// Loops & Convergence (loop.closed), Gate & Quality Gate Breakdown (gate.round, quality.run, gate.friction; else the
// rounds[].stages of ralph-wave-N.json and the timed quality-*.json records), Root-Cause & Attribution (the findings
// ledgers' attribution fields, completed from finding.lifecycle; recovery.stage root causes). A value never reported
// is shown as "–", never estimated.
//
// Per phase: wall time split into running / blocked / idle (idle = waiting for a human or the next
// phase), cross-review rounds with findings_added per round, commits, lanes and tokens, stops.
// Counter-metrics: findings by source (QA first), finding lifecycle (time to fix, reopens), rework
// commits after CP1 approval, first-pass yield per wave, CI cycles, human attention events and the
// reason of every stop. Anything the run never recorded is shown as such ("not recorded", "n/a"),
// never estimated. --now fixes the end of open intervals (reproducible output).
// Exit: 0 ok · 2 state.json / specs dir missing · 64 usage
import { readFileSync, existsSync, readdirSync, lstatSync } from "node:fs";
import { join, basename, resolve } from "node:path";
import { execFileSync } from "node:child_process";
import { readFindings } from "./findings-store.mjs";
import { eventsFile, projectsRoot, projDir } from "./projects-root.mjs";

// The event log reader; without log.mjs next to this file the log is read directly (same tolerant line parse).
let logApi = null;
try { logApi = await import("./log.mjs"); } catch { /* not synced: plain read below */ }

const PHASES = ["CP1", "P0", "P5", "P6", "P7", "P8"];
const usage = () => {
  console.error("Usage: timeline.mjs <proj-x> <theme> [--json | --format md|json] [--now <iso>]\n       timeline.mjs --all [projects-dir] [--last N] [--json | --format md|json|csv] [--now <iso>]");
  process.exit(64);
};

const argv = process.argv.slice(2);
const VALUED = ["--now", "--last", "--format"];
const flags = {}, positional = [];
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (VALUED.includes(a)) { if (a in flags || i + 1 >= argv.length) usage(); flags[a] = argv[++i]; }
  else if (a === "--json" || a === "--all") flags[a] = true;
  else if (a.startsWith("--")) continue; // unknown flags were always ignored
  else positional.push(a);
}
const all = flags["--all"] === true;
const nowArg = flags["--now"] ?? null;
if ("--now" in flags && Number.isNaN(Date.parse(nowArg))) usage();
const format = flags["--format"] ?? (flags["--json"] ? "json" : "md");
if (!["md", "json", "csv"].includes(format) || (flags["--json"] && "--format" in flags)) usage();
if (format === "csv" && !all) usage();
const legacyJson = flags["--json"] === true; // --all --json: the per-PROJ reports as before; --format json: rows + scorecard
const last = "--last" in flags ? Number(flags["--last"]) : null;
if (last !== null && (!all || !/^[1-9][0-9]*$/.test(flags["--last"]))) usage();
const json = format === "json";
if (all ? positional.length > 1 : positional.length !== 2) usage();
const NOW = nowArg ? Date.parse(nowArg) : Date.now();
const ms = (iso) => Date.parse(iso);
const readJson = (p) => JSON.parse(readFileSync(p, "utf8"));

const median = (xs) => {
  if (!xs.length) return null;
  const s = [...xs].sort((a, b) => a - b), m = Math.floor(s.length / 2);
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
};
const git = (args) => execFileSync("git", args, { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] });

// Outer Ralph rounds per wave (the gate's ralph-wave-N.json .rounds): how many ac-only and full rounds a wave needed, how long
// each took and how the AC counts moved. Rounds are shown as recorded; nothing is derived for evidence that has none.
const countOf = (x) => (Array.isArray(x) ? x.length : typeof x === "number" ? x : 0);
function outerRalphSummary(perWave) {
  const waves = perWave.sort((x, y) => x.wave - y.wave).map(({ wave, rounds }) => ({
    wave,
    ac_only_rounds: rounds.filter((r) => r.mode === "ac-only").length,
    full_rounds: rounds.filter((r) => r.mode === "full").length,
    rounds,
  }));
  const all = waves.flatMap((w) => w.rounds);
  return {
    recorded: waves.length > 0,
    waves,
    totals: {
      rounds: all.length,
      ac_only_rounds: waves.reduce((t, w) => t + w.ac_only_rounds, 0),
      full_rounds: waves.reduce((t, w) => t + w.full_rounds, 0),
      duration_seconds: all.reduce((t, r) => t + (typeof r.duration_seconds === "number" ? r.duration_seconds : 0), 0),
    },
  };
}

// Everything measured for one PROJ.
function analyze(base) {
  const state = readJson(join(base, "state.json"));

  // ---- phase intervals from history ---------------------------------------
  // Each history entry opens a (phase,status) segment that lasts until the next entry; the last
  // one lasts until NOW, except the terminal done:done which closes at its own timestamp.
  const history = [...(state.history ?? [])].sort((a, b) => ms(a.at) - ms(b.at));
  const seg = history.map((h, i) => {
    const [phase, status] = h.to.split(":");
    const end = i + 1 < history.length ? ms(history[i + 1].at) : (phase === "done" ? ms(h.at) : NOW);
    return { phase, status, start: ms(h.at), end, open: i + 1 === history.length && phase !== "done" };
  });
  const rows = PHASES.map((phase) => {
    const blank = { phase, started: null, end: null, wall: 0, running: 0, blocked: 0, idle: 0, open: false, rounds: [], commits: 0, lanes: 0, laneMs: 0, failedLanes: 0, tokens: 0, laneTokens: 0, stops: 0 };
    const own = seg.filter((s) => s.phase === phase);
    if (!own.length) return blank;
    const sum = (status) => own.filter((s) => s.status === status).reduce((t, s) => t + (s.end - s.start), 0);
    const started = own[0].start, end = own[own.length - 1].end;
    const running = sum("running"), blocked = sum("blocked");
    return { ...blank, started, end, wall: end - started, running, blocked, idle: end - started - running - blocked, open: own.some((s) => s.open) };
  });
  const phaseAt = (t) => { // the last phase started at or before t
    let hit = null;
    for (const r of rows) if (r.started !== null && r.started <= t) hit = r;
    return hit;
  };
  const started = rows.filter((r) => r.started !== null);
  const totals = { wall: started.length ? started.at(-1).end - started[0].started : 0 };
  for (const k of ["running", "blocked", "idle"]) totals[k] = rows.reduce((t, r) => t + r[k], 0);

  // ---- cross-review rounds ---------------------------------------------------
  const reviews = (state.cross_review ?? []).map((r) => ({ ...r, phase: phaseAt(ms(r.at))?.phase ?? "pre-P0" }));
  for (const r of reviews) rows.find((x) => x.phase === r.phase)?.rounds.push(r);

  // ---- lanes and tokens (tokens only where the provider reported them) ----------
  for (const l of state.lanes ?? []) {
    const row = rows.find((x) => x.phase === l.phase);
    if (!row) continue;
    row.lanes++;
    if (l.started_at && l.ended_at) row.laneMs += ms(l.ended_at) - ms(l.started_at);
    if (typeof l.exit_code === "number" && l.exit_code !== 0) row.failedLanes++;
    if (typeof l.tokens === "number") { row.tokens += l.tokens; row.laneTokens++; }
  }

  // ---- stops: every transition to blocked, with its recorded reason -----------
  // state.stops is aligned from the end with the blocked history entries: runs that predate it
  // have fewer records, and their oldest stops stay "not recorded".
  const blockedAt = history.flatMap((h, i) => (h.to.endsWith(":blocked") ? [i] : []));
  const recorded = state.stops ?? [];
  const offset = blockedAt.length - recorded.length;
  const stops = blockedAt.map((hi, i) => {
    const h = history[hi];
    let reason = (i >= offset ? recorded[i - offset]?.reason : null) ?? null;
    // The latest stop of a run still parked may be explained by .stop even without a stops record.
    if (!reason && i === blockedAt.length - 1 && state.status === "blocked" && state.stop?.reason) reason = state.stop.reason;
    const phase = h.to.split(":")[0];
    const next = history.slice(hi + 1).find((n) => n.from.endsWith(":blocked"));
    return { phase, at: h.at, reason, parked_ms: (next ? ms(next.at) : NOW) - ms(h.at) };
  });
  for (const s of stops) { const row = rows.find((r) => r.phase === s.phase); if (row) row.stops++; }

  // ---- commits and rework ----------------------------------------------------
  const cp1 = [...history].reverse().find((h) => h.to === "CP1:approved");
  let commits = null;
  try {
    const ref = (name) => { try { git(["rev-parse", "--verify", "--quiet", `${name}^{commit}`]); return true; } catch { return false; } };
    const tip = state.branch && ref(state.branch) ? state.branch : "HEAD";
    if (!state.base_sha || !ref(state.base_sha)) throw new Error("no base_sha");
    commits = git(["log", "--format=@@%H%x09%at%x09%s", "--name-only", `${state.base_sha}..${tip}`]).split("@@").filter(Boolean).map((block) => {
      const [head, ...files] = block.split("\n");
      const [sha, at, ...subject] = head.split("\t");
      return { sha, at: Number(at) * 1000, subject: subject.join("\t"), files: files.filter(Boolean) };
    });
  } catch { /* no usable git range: commit metrics are reported as unavailable */ }
  // Rework = work redone after the plan was approved: a fix/revert commit, or one that edits the
  // approved spec artifacts (concept, PRDs, architecture, plan). Evidence dirs are not rework.
  const SPEC_DIRS = ["1_concept/", "2_PRDs/", "3-4_plan/"].map((d) => `${base}/${d}`);
  const afterCp1 = commits && cp1 ? commits.filter((c) => c.at >= ms(cp1.at)) : [];
  const rework = afterCp1.filter((c) => /^(fix|revert)(\(|:|!)/.test(c.subject) || c.files.some((f) => SPEC_DIRS.some((d) => f.startsWith(d))));
  for (const c of commits ?? []) { const row = phaseAt(c.at); if (row) row.commits++; }

  // ---- findings: by source and lifecycle -----------------------------------------
  let findings = [];
  try { findings = readFindings(base); } catch { /* unreadable ledger: counted as none */ }
  const bySource = {};
  for (const f of findings) {
    const s = (bySource[f.source] ??= { total: 0, open: 0, fixed: 0, deferred: 0, falsePositive: 0, attempts: 0 });
    s.total++; s.attempts += f.fix_attempts ?? 0;
    if (f.status === "open") s.open++; else if (f.status === "fixed") s.fixed++;
    else if (f.status === "deferred") s.deferred++; else s.falsePositive++;
  }
  const fixedWithTime = findings.filter((f) => f.status === "fixed" && f.fixed_at && f.created_at);
  const lifecycle = {
    fixed: findings.filter((f) => f.status === "fixed").length,
    time_to_fix_median_ms: median(fixedWithTime.map((f) => ms(f.fixed_at) - ms(f.created_at))),
    time_to_fix_known: fixedWithTime.length,
    reopened: findings.reduce((t, f) => t + (f.reopen_count ?? 0), 0),
  };
  const stories = Object.keys(state.waves?.stories ?? {}).length;
  const qa = bySource.qa?.total ?? 0;

  // ---- first-pass yield from the wave gate's evidence ------------------------------
  // With round evidence (.rounds, one record per gate invocation) an AC passed first time when it passed in the first round
  // that reached a verdict (an infrastructure stop or an interruption says nothing about the code and is skipped). Older
  // evidence has no rounds: there an AC passed first time when its command passed on attempt 1; later attempts are recovery.
  const progress = join(base, "5_progress");
  // The same files carry duration_seconds / reused per command and regression (absent in older evidence).
  const gateRuns = [];
  const outerRalph = []; // per wave: its gate rounds, in order
  const waves = existsSync(progress) ? readdirSync(progress).flatMap((n) => {
    const m = /^ralph-wave-(\d+)\.json$/.exec(n);
    if (!m) return [];
    try {
      const evidence = readJson(join(progress, n));
      const cmds = evidence.commands ?? [];
      for (const [list, kind, key] of [[cmds, "ac", "id"], [evidence.regressions ?? [], "regression", "label"]]) {
        for (const c of list) {
          if (typeof c?.duration_seconds !== "number") continue;
          gateRuns.push({ kind, name: String(c[key] ?? "?"), wave: Number(m[1]), duration_seconds: c.duration_seconds, reused: c.reused === true });
        }
      }
      const passed = cmds.filter((c) => c.status === "passed");
      const rounds = Array.isArray(evidence.rounds) ? evidence.rounds.filter((r) => r && typeof r === "object") : [];
      if (rounds.length) outerRalph.push({ wave: Number(m[1]), rounds });
      const verdict = rounds.find((r) => ["passed", "failed", "blocked_external"].includes(r.outcome) && typeof r.acs?.total === "number" && Array.isArray(r.acs?.runs));
      if (verdict) {
        const inRound = verdict.acs.runs.filter((x) => x.status === "passed").length + (typeof verdict.acs.reused === "number" ? verdict.acs.reused : 0);
        return [{ wave: Number(m[1]), acs: verdict.acs.total, passed: passed.length, first_pass: inRound, basis: "round", round: verdict.round ?? null }];
      }
      const first = passed.filter((c) => (c.attempts ?? 1) <= 1).length;
      return [{ wave: Number(m[1]), acs: cmds.length, passed: passed.length, first_pass: first, basis: "attempt", round: null }];
    } catch { return []; }
  }).sort((a, b) => a.wave - b.wave) : [];
  // A wave without ralph-wave evidence (pruned 5_progress, another checkout) is read from its gate.round events: the same
  // round records, with the AC counts only (first pass = run + reused - red in the first round with a verdict).
  const events = loadEvents(base);
  const covered = new Set([...waves.map((w) => w.wave), ...outerRalph.map((o) => o.wave)]);
  const eventRounds = new Map();
  for (const e of events) {
    if (e.type !== "gate.round" || !Number.isInteger(e.wave) || covered.has(e.wave) || !isObj(e.data) || !Number.isInteger(e.data.round)) continue;
    eventRounds.set(e.wave, [...(eventRounds.get(e.wave) ?? []), { ...e.data, duration_seconds: isNum(e.data.duration_s) ? e.data.duration_s : undefined }]);
  }
  for (const [wave, rounds] of eventRounds) {
    outerRalph.push({ wave, rounds });
    const verdict = rounds.find((r) => ["passed", "failed", "blocked_external"].includes(r.outcome) && typeof r.acs?.total === "number");
    if (!verdict) continue;
    const red = countOf(verdict.acs.failed) + countOf(verdict.acs.blocked_external);
    waves.push({ wave, acs: verdict.acs.total, passed: null, first_pass: Math.max(0, countOf(verdict.acs.run) + countOf(verdict.acs.reused) - red), basis: "round", round: verdict.round });
  }
  waves.sort((a, b) => a.wave - b.wave);
  const fpy = {
    waves,
    // Round evidence counts every AC of the wave (one that never went green is a miss); attempt evidence counts passed ACs only.
    acs: waves.reduce((t, w) => t + (w.basis === "round" ? w.acs : w.passed), 0),
    first_pass: waves.reduce((t, w) => t + w.first_pass, 0),
  };
  fpy.rate = fpy.acs ? Number((fpy.first_pass / fpy.acs).toFixed(2)) : null;
  const executedRuns = gateRuns.filter((r) => !r.reused);
  const gateCommands = {
    executed: executedRuns.length,
    reused: gateRuns.length - executedRuns.length,
    slowest: [...executedRuns].sort((x, y) => y.duration_seconds - x.duration_seconds).slice(0, 5),
  };

  // ---- CI cycles (P8) --------------------------------------------------------------
  const ciRounds = [...(state.pr?.ci_rounds ?? [])].sort((a, b) => ms(a.at) - ms(b.at));
  const firstGreen = ciRounds.find((r) => r.result === "green");
  const ci = {
    polls: ciRounds.length,
    red: ciRounds.filter((r) => r.result === "red").length,
    to_green_ms: ciRounds.length && firstGreen ? ms(firstGreen.at) - ms(ciRounds[0].at) : null,
    recorded: ciRounds.length > 0,
  };

  // ---- human attention events ------------------------------------------------------
  let decisions = null;
  if (state.decision_log && existsSync(state.decision_log)) decisions = (readFileSync(state.decision_log, "utf8").match(/^### D-/gm) ?? []).length;
  const attention = {
    stops: stops.length,
    resumes: history.filter((h) => h.from.endsWith(":blocked") && h.to.endsWith(":running")).length,
    cp1_decisions: decisions,
    manual_review_rounds: reviews.filter((r) => r.round > 3).length, // rounds beyond the 3 automatic ones were requested by a person
  };

  const orl = outerRalphSummary(outerRalph);
  return {
    state, rows, totals, reviews, stops, commits, cp1, rework, bySource, lifecycle, stories, qa, fpy, gateCommands, outerRalph: orl, ci, attention,
    degraded: reviews.filter((r) => r.degraded_fallback).length,
    laneTotal: (state.lanes ?? []).length, laneWithTokens: (state.lanes ?? []).filter((l) => typeof l.tokens === "number").length,
    findings, tele: telemetry(base, events, findings, orl.waves.filter((w) => !eventRounds.has(w.wave))),
  };
}

// ==== telemetry (the PROJ event log; the evidence files only where they carry the same new fields) ====================
const isObj = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const isNum = (v) => typeof v === "number" && Number.isFinite(v);
const LOOP_KINDS = ["cross_review", "inner_ralph", "outer_ralph", "wave_gate", "quality_mutation", "quality_sonar", "quality_review_build_lint", "p6_qa_fix", "p8_ci"];
const STAGES = [["prechecks_s", "Prechecks"], ["selection_s", "Selection"], ["migration_drift_s", "Migration drift"], ["acs_s", "ACs"],
  ["static_checks_s", "Static checks"], ["regressions_s", "Regressions"], ["smoke_s", "Smoke"], ["dev_server_ready_s", "Dev server ¹"],
  ["registry_s", "Registry"], ["build_review_s", "Build + review"], ["build_s", "Build ¹"], ["coderabbit_s", "CodeRabbit ¹"]];
const ATTRIBUTION = ["root_cause_phase", "review_axis", "author_role", "author_model"];
const HIGH = ["critical", "high"];
const storyOf = (id) => String(id ?? "").replace(/\.(backend|frontend)$/, "");
const byStr = (x, y) => (x < y ? -1 : x > y ? 1 : 0); // code-unit order: locale-independent
const add = (a, b) => (isNum(b) ? (a ?? 0) + b : a);

// All events of one PROJ, in log order, from the file eventsFile() resolves (in a single-repo PROJ worktree the control
// checkout's log, as log.mjs writes it). log.mjs reads the configured projects folder; a folder elsewhere (--all <dir>)
// or a repo without log.mjs is read directly with the same tolerance (unreadable lines skipped).
function loadEvents(base) {
  const file = eventsFile(base);
  if (!existsSync(file)) return [];
  const m = /^PROJ-(\d+)-(.+)$/.exec(basename(base));
  if (logApi && m) {
    try { if (resolve(logApi.eventsPath(m[1], m[2])) === resolve(file)) return logApi.readEvents(m[1], m[2]); } catch { /* plain read */ }
  }
  try {
    if (lstatSync(file).isSymbolicLink()) return [];
    return readFileSync(file, "utf8").split("\n").flatMap((line) => {
      if (!line.trim()) return [];
      try { const e = JSON.parse(line); return isObj(e) && typeof e.type === "string" ? [e] : []; } catch { return []; }
    });
  } catch { return []; }
}

// Worker rows: compiled load (latest context.compiled per wave, else context-load.json), lifecycle and real usage.
function workerRows(base, events) {
  const compiled = new Map();
  for (const e of events) if (e.type === "context.compiled" && Number.isInteger(e.wave) && isObj(e.data) && Array.isArray(e.data.workers)) compiled.set(e.wave, e.data);
  if (!compiled.size) {
    try {
      const snap = readJson(join(base, "5_progress", "context-load.json"));
      for (const [w, load] of Object.entries(snap.waves ?? {})) if (/^[1-9][0-9]*$/.test(w) && isObj(load) && Array.isArray(load.workers)) compiled.set(Number(w), load);
    } catch { /* no snapshot */ }
  }
  const rows = new Map();
  const row = (wave, id) => {
    const key = `${wave ?? ""}\u0000${id}`;
    if (!rows.has(key)) rows.set(key, { wave, worker_id: id, story_id: storyOf(id), role: null, tier: null, model: null, kind: null, complexity: null, outcome: null,
      replaced: false, compiled_tokens: null, effective_tokens: null, top_source: null, top_source_tokens: null, provider: null, transcripts: 0,
      turn1_context_tokens: null, post_brief_context_tokens: null, peak_context_tokens: null,
      totals: { input: null, cache_read: null, cache_creation: null, output: null, turns: null, cost_usd: null }, sources: null });
    return rows.get(key);
  };
  for (const [wave, load] of compiled) {
    const roles = new Map((Array.isArray(load.roles) ? load.roles : []).filter(isObj).map((r) => [r.role, r]));
    for (const w of load.workers) {
      if (!isObj(w) || typeof w.worker_id !== "string") continue;
      const r = row(wave, w.worker_id), role = roles.get(w.role);
      r.role ??= w.role ?? null; r.complexity = w.complexity ?? null;
      if (typeof w.story_id === "string") r.story_id = w.story_id;
      r.compiled_tokens = isNum(w.compiled_initial_tokens) ? w.compiled_initial_tokens : null;
      r.effective_tokens = isNum(w.effective_initial_load_tokens) ? w.effective_initial_load_tokens : null;
      // Every part of this worker's initial load, by source: role sources, the story, files read by path, the agent file.
      const sources = {};
      for (const [k, t] of Object.entries(isObj(role?.sources) ? role.sources : {})) if (isNum(t)) sources[k] = t;
      if (isNum(w.story_tokens)) sources.story = w.story_tokens;
      const inFile = Object.entries(sources).sort(([ka, a], [kb, b]) => b - a || byStr(ka, kb))[0];
      if (inFile) [r.top_source, r.top_source_tokens] = inFile;
      for (const [k, t] of Object.entries(isObj(w.referenced_files_tokens) ? w.referenced_files_tokens : {})) if (isNum(t)) sources[k] = t;
      if (isNum(w.agent_file_tokens) && w.agent_file_tokens > 0) sources["agent-file"] = w.agent_file_tokens;
      r.sources = sources;
    }
  }
  for (const e of events) {
    if (e.type !== "worker.lifecycle" || !isObj(e.data) || typeof e.data.worker_id !== "string") continue;
    const d = e.data, r = row(Number.isInteger(e.wave) ? e.wave : null, d.worker_id);
    for (const k of ["role", "tier", "model", "kind"]) if (typeof d[k] === "string") r[k] = d[k];
    if (d.event === "end" && typeof d.outcome === "string") r.outcome = d.outcome;
    if (d.event === "replaced") r.replaced = true;
  }
  for (const e of events) {
    if (e.type !== "worker.usage" || !isObj(e.data) || typeof e.data.worker_id !== "string") continue;
    const d = e.data;
    let wave = Number.isInteger(e.wave) ? e.wave : null;
    if (wave === null) wave = [...rows.values()].filter((r) => r.worker_id === d.worker_id).at(-1)?.wave ?? null;
    const r = row(wave, d.worker_id);
    r.transcripts++;
    r.role ??= d.role ?? null; r.kind ??= d.kind ?? null; r.provider ??= d.provider ?? null;
    if (!r.model && typeof d.model === "string") r.model = d.model;
    r.turn1_context_tokens ??= isNum(d.turn1_context_tokens) ? d.turn1_context_tokens : null;
    r.post_brief_context_tokens ??= isNum(d.post_brief_context_tokens) ? d.post_brief_context_tokens : null;
    if (isNum(d.peak_context_tokens)) r.peak_context_tokens = Math.max(r.peak_context_tokens ?? 0, d.peak_context_tokens);
    for (const k of Object.keys(r.totals)) r.totals[k] = add(r.totals[k], d.totals?.[k]);
    if (r.compiled_tokens === null && isNum(d.compiled_initial_tokens)) r.compiled_tokens = d.compiled_initial_tokens;
  }
  return [...rows.values()].map((r) => {
    const t = r.totals, parts = [t.input, t.cache_read, t.cache_creation, t.output].filter(isNum);
    const context = [t.input, t.cache_read, t.cache_creation];
    const total = parts.length ? parts.reduce((s, x) => s + x, 0) : null;
    const denominator = context.every(isNum) ? context.reduce((s, x) => s + x, 0) : 0;
    return { ...r, total_tokens: total, cache_hit: denominator ? Number((t.cache_read / denominator).toFixed(4)) : null,
      cost_usd: isNum(t.cost_usd) ? Number(t.cost_usd.toFixed(4)) : null };
  }).sort((x, y) => (x.wave ?? Infinity) - (y.wave ?? Infinity) || byStr(x.worker_id, y.worker_id));
}

function loopRows(events) {
  return events.filter((e) => e.type === "loop.closed" && isObj(e.data) && LOOP_KINDS.includes(e.data.kind)).map((e, i) => {
    const d = e.data, n = (k) => (isNum(d[k]) ? d[k] : 0);
    return { kind: d.kind, wave: Number.isInteger(e.wave) ? e.wave : null, phase: e.phase ?? null, cap: n("cap"), iterations_used: n("iterations_used"),
      convergence: Array.isArray(d.convergence) ? d.convergence.filter(isNum) : [], convergence_shape: d.convergence_shape ?? null,
      fixed: isNum(d.resolved?.fixed) ? d.resolved.fixed : 0, false_positive: isNum(d.resolved?.false_positive) ? d.resolved.false_positive : 0,
      deferred: n("deferred"), carried_forward: n("carried_forward"), blocked_external: n("blocked_external"), escalated: n("escalated"),
      outcome: d.outcome ?? null, cap_hit: d.cap_hit === true, first_pass: d.first_pass === true,
      leftover_items: Array.isArray(d.leftover_items) ? d.leftover_items.filter(isObj) : [], order: i };
  }).sort((x, y) => LOOP_KINDS.indexOf(x.kind) - LOOP_KINDS.indexOf(y.kind) || (x.wave ?? 0) - (y.wave ?? 0) || x.order - y.order)
    .map(({ order, ...r }) => r);
}

// Gate rounds: gate.round events; a round without one (a missed emit, or a run older than the event log) falls back to
// the ralph-wave-N.json round of the same wave and number when that carries `stages`.
function gateRounds(events, fileWaves) {
  const fromEvents = events.filter((e) => e.type === "gate.round" && isObj(e.data) && Number.isInteger(e.data.round))
    .map((e) => ({ wave: Number.isInteger(e.wave) ? e.wave : null, ...e.data, duration_seconds: isNum(e.data.duration_s) ? e.data.duration_s : null, source: "event" }));
  const covered = new Set(fromEvents.map((r) => `${r.wave}:${r.round}`));
  const fromFiles = fileWaves.flatMap((w) => w.rounds.filter((r) => isObj(r.stages) && !covered.has(`${w.wave}:${r.round ?? null}`))
    .map((r) => ({ wave: w.wave, ...r, duration_seconds: isNum(r.duration_seconds) ? r.duration_seconds : null, source: "file" })));
  return [...fromEvents, ...fromFiles].map((r) => ({
    wave: r.wave, round: r.round ?? null, mode: r.mode ?? null, outcome: r.outcome ?? null, duration_seconds: r.duration_seconds, source: r.source,
    stages: Object.fromEntries(STAGES.map(([k]) => [k, isNum(r.stages?.[k]) ? r.stages[k] : null])),
    acs: { run: countOf(r.acs?.run), reused: countOf(r.acs?.reused), red: [...(Array.isArray(r.acs?.failed) ? r.acs.failed : []), ...(Array.isArray(r.acs?.blocked_external) ? r.acs.blocked_external : [])] },
    static_checks: { run: countOf(r.static_checks?.run), reused: countOf(r.static_checks?.reused) },
    regressions: isObj(r.regressions) ? { run: countOf(r.regressions.run), same: countOf(r.regressions.reused_same_code), cross: countOf(r.regressions.reused_cross_wave) } : null,
    coderabbit: isObj(r.coderabbit) && r.coderabbit.enabled === true ? r.coderabbit : null,
    friction: isObj(r.friction) ? r.friction : null,
  })).sort((x, y) => (x.wave ?? 0) - (y.wave ?? 0) || (x.round ?? 0) - (y.round ?? 0));
}

// Quality Gate streams: quality.run events; without any, the timed quality-<key>.json records (one run each).
function qualityRuns(base, events) {
  const runs = events.filter((e) => e.type === "quality.run" && isObj(e.data) && typeof e.data.stream === "string")
    .map((e) => ({ key: String(e.data.key || e.data.stream), status: e.status, ...e.data }));
  if (runs.length) return runs;
  const progress = join(base, "5_progress");
  if (!existsSync(progress)) return [];
  return readdirSync(progress).sort(byStr).flatMap((n) => {
    const m = /^quality-(.+)\.json$/.exec(n);
    if (!m || m[1] === "sonar-rounds") return [];
    try {
      const r = readJson(join(progress, n));
      if (!Number.isInteger(r.attempt)) return []; // records before the timing fields: not shown
      const key = decodeURIComponent(m[1]);
      return [{ key, status: r.rc === 0 ? (r.reused ? "reused" : "ok") : "failed", exit_code: r.rc, attempt: r.attempt, reused: r.reused === true,
        duration_seconds: r.duration_seconds, mutants: r.mutants, survivors: r.survivors, open_issues: Array.isArray(r.open) ? r.open.length : undefined, findings: r.findings }];
    } catch { return []; }
  });
}

function qualityStreams(runs) {
  const streams = new Map();
  for (const r of runs) {
    const s = streams.get(r.key) ?? { stream: r.key, runs: 0, failed: 0, reused: 0, attempts: 0, seconds: 0, last: null };
    s.runs++; if (r.status === "failed") s.failed++; if (r.reused === true) s.reused++;
    if (Number.isInteger(r.attempt)) s.attempts = Math.max(s.attempts, r.attempt);
    if (r.reused !== true && isNum(r.duration_seconds)) s.seconds += r.duration_seconds;
    s.last = r; streams.set(r.key, s);
  }
  return [...streams.values()].sort((x, y) => byStr(x.stream, y.stream)).map(({ last, ...s }) => ({
    ...s, seconds: Math.round(s.seconds * 100) / 100,
    last: { status: last.status ?? null, exit_code: Number.isInteger(last.exit_code) ? last.exit_code : null,
      ...(isNum(last.survivors) ? { survivors: last.survivors, mutants: isNum(last.mutants) ? last.mutants : null } : {}),
      ...(isNum(last.open_issues) ? { open_issues: last.open_issues } : {}) },
  }));
}

// Friction: gate.friction events plus what file-sourced rounds recorded (those rounds emitted none).
function frictionItems(events, rounds) {
  const items = events.filter((e) => e.type === "gate.friction" && isObj(e.data) && typeof e.data.kind === "string").map((e) => ({ wave: e.wave ?? null, status: e.status, ...e.data }));
  for (const r of rounds.filter((x) => x.source === "file" && x.friction)) {
    const f = r.friction;
    if (f.auth_pacing_sleep_s > 0) items.push({ wave: r.wave, kind: "auth_pacing", round: r.round, wait_ms: f.auth_pacing_sleep_s * 1000 });
    if (f.rate_limit_retries > 0) items.push({ wave: r.wave, kind: "rate_limit", round: r.round, wait_ms: (f.rate_limit_backoff_s ?? 0) * 1000, retries: f.rate_limit_retries });
    for (const h of Array.isArray(f.headroom_warnings) ? f.headroom_warnings.filter(isObj) : []) items.push({ wave: r.wave, kind: "timeout_headroom", round: r.round, ...h });
  }
  return items;
}

function frictionSummary(items) {
  const of = (kind) => items.filter((i) => i.kind === kind);
  const waitS = (list) => Math.round(list.reduce((t, i) => t + (isNum(i.wait_ms) ? i.wait_ms : 0), 0) / 1000);
  const headroom = of("timeout_headroom"), locks = of("lock_wait"), limits = of("rate_limit"), pacing = of("auth_pacing");
  const worst = [...headroom].sort((x, y) => (y.pct ?? 0) - (x.pct ?? 0) || byStr(String(x.label), String(y.label)))[0];
  const longest = [...locks].sort((x, y) => (y.wait_ms ?? 0) - (x.wait_ms ?? 0) || byStr(String(x.lock), String(y.lock)))[0];
  const other = [...new Set(items.map((i) => i.kind))].filter((k) => !["timeout_headroom", "lock_wait", "rate_limit", "auth_pacing"].includes(k)).sort(byStr);
  return {
    timeout_headroom: { count: headroom.length, worst: worst ? { label: worst.label ?? null, seconds: worst.seconds ?? null, timeout_s: worst.timeout_s ?? null, pct: worst.pct ?? null } : null },
    lock_wait: { count: locks.length, wait_s: waitS(locks), max_wait_s: longest ? Math.round((longest.wait_ms ?? 0) / 1000) : null, max_lock: longest?.lock ?? null,
      timed_out: locks.filter((l) => l.timed_out === true).length },
    rate_limit: { count: limits.length, retries: limits.reduce((t, i) => t + (isNum(i.retries) ? i.retries : 1), 0), backoff_s: waitS(limits) },
    auth_pacing: { count: pacing.length, sleep_s: waitS(pacing) },
    other: other.map((kind) => ({ kind, count: of(kind).length, wait_s: waitS(of(kind)) })),
  };
}

// Attribution: the ledgers' fields, completed from the latest finding.lifecycle event of each finding (and findings
// that only the log knows).
function attributedFindings(findings, events) {
  const latest = new Map();
  for (const e of events) {
    if (e.type !== "finding.lifecycle" || !isObj(e.data) || typeof e.refs?.finding_id !== "string") continue;
    const prev = latest.get(e.refs.finding_id) ?? {};
    const next = { ...prev };
    for (const k of [...ATTRIBUTION, "story_id", "severity", "source"]) if (typeof e.data[k] === "string") next[k] = e.data[k];
    if (typeof e.data.to_status === "string") next.status = e.data.to_status;
    latest.set(e.refs.finding_id, next);
  }
  const out = findings.map((f) => {
    const ev = latest.get(f.id) ?? {};
    const merged = { id: f.id, source: f.source, severity: f.severity, status: f.status, story_id: f.story_id ?? ev.story_id ?? null, file: f.file ?? null };
    for (const k of ATTRIBUTION) merged[k] = f[k] ?? ev[k] ?? null;
    latest.delete(f.id);
    return merged;
  });
  for (const [id, ev] of [...latest].sort(([x], [y]) => byStr(x, y)))
    out.push({ id, source: ev.source ?? null, severity: ev.severity ?? null, status: ev.status ?? null, story_id: ev.story_id ?? null, file: null,
      ...Object.fromEntries(ATTRIBUTION.map((k) => [k, ev[k] ?? null])) });
  return out;
}

function attributionSummary(list, events) {
  const dims = ATTRIBUTION.map((dimension) => {
    const groups = new Map();
    for (const f of list) {
      const value = f[dimension] ?? null, g = groups.get(value) ?? { value, findings: 0, critical_high: 0, qa: 0, open: 0 };
      g.findings++; if (HIGH.includes(f.severity)) g.critical_high++; if (f.source === "qa") g.qa++; if (f.status === "open") g.open++;
      groups.set(value, g);
    }
    return { dimension, values: [...groups.values()].sort((x, y) => (x.value === null) - (y.value === null) || y.findings - x.findings || byStr(String(x.value), String(y.value))) };
  });
  const stories = new Map();
  for (const f of list.filter((x) => x.story_id)) {
    const s = stories.get(f.story_id) ?? { story_id: f.story_id, findings: 0, critical_high: 0 };
    s.findings++; if (HIGH.includes(f.severity)) s.critical_high++; stories.set(f.story_id, s);
  }
  const recovery = new Map();
  for (const e of events) if (e.type === "recovery.stage" && typeof e.data?.root_cause === "string") recovery.set(e.data.root_cause, (recovery.get(e.data.root_cause) ?? 0) + 1);
  return {
    dimensions: dims,
    stories: [...stories.values()].sort((x, y) => y.findings - x.findings || byStr(x.story_id, y.story_id)).slice(0, 5),
    recovery_root_causes: [...recovery].map(([cause, count]) => ({ cause, count })).sort((x, y) => y.count - x.count || byStr(x.cause, y.cause)),
  };
}

// The first gate round of a wave that reached a verdict: its red ACs decide a story's first pass.
function firstVerdicts(rounds, fileWaves) {
  const verdict = (list) => list.find((r) => ["passed", "failed", "blocked_external"].includes(r.outcome));
  const out = new Map();
  const eventWaves = new Set(rounds.filter((r) => r.source === "event").map((r) => r.wave));
  for (const w of eventWaves) { const v = verdict(rounds.filter((r) => r.wave === w && r.source === "event")); if (v) out.set(w, v.acs.red); }
  for (const w of fileWaves) {
    if (out.has(w.wave) || eventWaves.has(w.wave)) continue;
    const v = verdict(w.rounds);
    if (v) out.set(w.wave, [...(Array.isArray(v.acs?.failed) ? v.acs.failed : []), ...(Array.isArray(v.acs?.blocked_external) ? v.acs.blocked_external : [])]);
  }
  return out;
}

function telemetry(base, events, findings, fileWaves) {
  const workers = workerRows(base, events);
  const loops = loopRows(events);
  const rounds = gateRounds(events, fileWaves);
  const runs = qualityRuns(base, events);
  const friction = frictionItems(events, rounds);
  const attributed = attributedFindings(findings, events);
  const hasAttribution = attributed.some((f) => ATTRIBUTION.some((k) => f[k] !== null));
  const recoveries = events.filter((e) => e.type === "recovery.stage" && isObj(e.data));
  // A story passed first time: its wave's first verdict had none of its ACs red, no recovery stage named it, and its
  // worker was neither replaced nor ended failed/escalated. Unknown (null) without round evidence for the wave.
  const verdicts = firstVerdicts(rounds, fileWaves);
  const recoveryIds = recoveries.flatMap((e) => (Array.isArray(e.data.failed) ? e.data.failed : []));
  const names = (story, ids) => ids.some((id) => id === story || String(id).startsWith(`${story}-AC-`));
  for (const w of workers) {
    const red = verdicts.get(w.wave);
    w.first_pass = red === undefined ? null : !names(w.story_id, red) && !names(w.story_id, recoveryIds) && !w.replaced && !["failed", "escalated"].includes(w.outcome);
  }
  const reviews = runs.filter((r) => r.key === "review" && isObj(r.findings) && r.status !== "failed");
  return {
    events: events.length,
    workers, loops, rounds, runs, friction, attributed, recoveries,
    has: { workers: workers.length > 0, loops: loops.length > 0, gate: rounds.length > 0 || runs.length > 0 || friction.length > 0, attribution: hasAttribution },
    quality: qualityStreams(runs),
    review_axes: reviews.length ? { reviews: reviews.length, first: reviews[0].findings, latest: reviews.at(-1).findings } : null,
    frictionSummary: frictionSummary(friction),
    attribution: hasAttribution ? attributionSummary(attributed, events) : null,
  };
}

// ---- formatting ---------------------------------------------------------------------
const dur = (t) => {
  if (t === null || t === undefined) return "n/a";
  if (!t) return "0m";
  const m = Math.round(t / 60000), d = Math.floor(m / 1440), h = Math.floor((m % 1440) / 60);
  return [d && `${d}d`, (d || h) && `${h}h`, `${m % 60}m`].filter(Boolean).join(" ");
};
// Gate command durations are recorded in whole seconds ("45s", "13m02s"), the same format the gate prints.
const secs = (t) => { const r = Math.round(t); return r < 60 ? `${r}s` : `${Math.floor(r / 60)}m${String(r % 60).padStart(2, "0")}s`; };
const stamp = (t) => (t === null ? "—" : new Date(t).toISOString().slice(0, 16).replace("T", " "));
const cell = (s) => String(s).replaceAll("|", "\\|").replace(/\r\n|\r|\n/g, " ");
const perRound = (rounds) => (rounds.length ? rounds.map((r) => `${r.mode ?? "?"} r${r.round}: +${r.findings_added ?? "?"}`).join(", ") : "—");
const pct = (x) => (x === null ? "n/a" : `${Math.round(x * 100)}%`);

// One wave: "wave 1: 3 ac-only rounds (412s, 188s, 95s) + full 640s; ACs run/reused/failed 8/0/2 → 8/0/1 → 3/5/0".
// A round that did not reach a verdict is marked with its outcome; deferred ACs are named, never counted as passed.
function roundsLine({ wave, rounds }) {
  const time = (r) => `${typeof r.duration_seconds === "number" ? secs(r.duration_seconds) : "n/a"}${["infrastructure_failed", "interrupted"].includes(r.outcome) ? ` ${r.outcome}` : ""}`;
  const ac = rounds.filter((r) => r.mode === "ac-only"), full = rounds.filter((r) => r.mode === "full");
  const parts = [];
  if (ac.length) parts.push(`${ac.length} ac-only round${ac.length === 1 ? "" : "s"} (${ac.map(time).join(", ")})`);
  if (full.length === 1) parts.push(`full ${time(full[0])}`);
  else if (full.length) parts.push(`${full.length} full rounds (${full.map(time).join(", ")})`);
  const counts = ac.map((r) => `${countOf(r.acs?.run)}/${countOf(r.acs?.reused)}/${countOf(r.acs?.failed)}${countOf(r.acs?.deferred) ? ` (+${countOf(r.acs.deferred)} deferred)` : ""}`);
  return `wave ${wave}: ${parts.join(" + ")}${counts.length ? `; ACs run/reused/failed ${counts.join(" → ")}` : ""}`;
}

function model(a) {
  const { state } = a;
  return {
    proj: state.proj, theme: state.theme, status: `${state.phase}:${state.status}`, ...a.totals,
    phases: a.rows.map((r) => ({
      phase: r.phase, started: r.started === null ? null : new Date(r.started).toISOString(), wall_ms: r.wall, running_ms: r.running, blocked_ms: r.blocked, idle_ms: r.idle,
      open: r.open, review_rounds: r.rounds.map((x) => ({ mode: x.mode, round: x.round, findings_added: x.findings_added ?? null, degraded_fallback: !!x.degraded_fallback })),
      commits: r.commits, lanes: r.lanes, lane_ms: r.laneMs, failed_lanes: r.failedLanes, tokens: r.laneTokens ? r.tokens : null, stops: r.stops,
    })),
    tokens: { total: a.rows.reduce((t, r) => t + r.tokens, 0), lanes_reporting: a.laneWithTokens, lanes: a.laneTotal },
    counter_metrics: {
      qa_findings: a.qa, qa_findings_per_story: a.stories ? Number((a.qa / a.stories).toFixed(2)) : null, stories: a.stories,
      findings_by_source: a.bySource,
      finding_lifecycle: a.lifecycle,
      commits_total: a.commits?.length ?? null,
      rework_commits_after_cp1: a.commits && a.cp1 ? a.rework.length : null,
      rework: a.rework.map((c) => ({ sha: c.sha.slice(0, 8), subject: c.subject })),
      first_pass_yield: a.fpy,
      outer_ralph: a.outerRalph,
      gate_commands: a.gateCommands,
      ci: a.ci,
      attention: a.attention,
      degraded_review_rounds: a.degraded,
      stops: a.stops,
    },
    ...(hasTelemetry(a.tele) ? { telemetry: telemetryModel(a.tele) } : {}),
  };
}

const hasTelemetry = (t) => Object.values(t.has).some(Boolean);
function telemetryModel(t) {
  return {
    events: t.events,
    workers: t.has.workers ? t.workers.map(({ totals, sources, ...w }) => ({ ...w, ...totals, cost_usd: w.cost_usd, sources })) : null,
    loops: t.has.loops ? t.loops : null,
    gate: t.has.gate ? {
      rounds: t.rounds.map(({ friction, ...r }) => r),
      reuse: reuseSummary(t.rounds), coderabbit: coderabbitSummary(t.rounds),
      quality: t.quality, review_axes: t.review_axes, friction: t.frictionSummary,
    } : null,
    attribution: t.attribution,
  };
}

function reuseSummary(rounds) {
  const sum = (f) => rounds.reduce((t, r) => t + f(r), 0);
  const reg = rounds.filter((r) => r.regressions);
  return {
    acs: { run: sum((r) => r.acs.run), reused: sum((r) => r.acs.reused) },
    static_checks: { run: sum((r) => r.static_checks.run), reused: sum((r) => r.static_checks.reused) },
    regressions: { run: reg.reduce((t, r) => t + r.regressions.run, 0), reused_same_code: reg.reduce((t, r) => t + r.regressions.same, 0),
      reused_cross_wave: reg.reduce((t, r) => t + r.regressions.cross, 0) },
  };
}

function coderabbitSummary(rounds) {
  const cr = rounds.map((r) => r.coderabbit).filter(Boolean);
  if (!cr.length) return null;
  const total = (k) => cr.reduce((t, c) => t + (isNum(c[k]) ? c[k] : 0), 0);
  return { reviews: cr.length, modes: cr.map((c) => c.mode ?? "?"), files_in_scope: total("files_in_scope"), raw_findings: total("raw_findings"),
    duration_s: total("duration_s"), fallback_reasons: cr.map((c) => c.fallback_reason).filter((x) => typeof x === "string") };
}

// ---- telemetry sections (markdown) ----------------------------------------------------------
const num = (x) => (isNum(x) ? x.toLocaleString("en-US") : "–");
const ratio = (x, digits = 0) => (isNum(x) ? `${(x * 100).toFixed(digits)}%` : "–");
const usd = (x) => (isNum(x) ? `$${x.toFixed(2)}` : "–");
const secsOr = (x) => (isNum(x) ? secs(x) : "–");

function workerSection(t) {
  const out = ["", "## Worker Initial Load & Token Usage", "",
    "| Wave | Worker | Role | Tier | Model | Compiled load (top source) | Initial load T1 → post-brief | Peak context | Total tokens | Cache hit | Turns | Cost |",
    "|---|---|---|---|---|---|---|---|---|---|---|---|"];
  for (const w of t.workers) {
    const load = isNum(w.compiled_tokens) ? `${num(w.compiled_tokens)}${w.top_source ? ` (${w.top_source} ${num(w.top_source_tokens)})` : ""}` : "–";
    const initial = w.turn1_context_tokens === null && w.post_brief_context_tokens === null ? "–" : `${num(w.turn1_context_tokens)} → ${num(w.post_brief_context_tokens)}`;
    out.push(`| ${w.wave ?? "–"} | ${cell(w.worker_id)} | ${cell(w.role ?? "–")} | ${w.tier ?? "–"} | ${cell(w.model ?? "–")} | ${cell(load)} | ${initial} | ${num(w.peak_context_tokens)} | ${num(w.total_tokens)} | ${ratio(w.cache_hit)} | ${num(w.totals.turns)} | ${usd(w.cost_usd)} |`);
  }
  out.push("", "_Compiled = the worker file (role context + story, ~4 chars/token); T1 = the first turn (harness overhead), post-brief = the turn after the brief was read (the real initial load); – = not reported._");
  return out;
}

function loopSection(t) {
  const out = ["", "## Loops & Convergence", "",
    "| Loop | Wave | Iter/cap | Convergence | Resolved | Deferred | Carried forward | Blocked external | Escalated | Outcome |",
    "|---|---|---|---|---|---|---|---|---|---|"];
  for (const kind of LOOP_KINDS) {
    const mine = t.loops.filter((l) => l.kind === kind);
    if (!mine.length) { out.push(`| ${kind} | — | not recorded | — | — | — | — | — | — | — |`); continue; }
    for (const l of mine) {
      const conv = l.convergence.length ? `${l.convergence.join("→")}${l.convergence_shape ? ` (${l.convergence_shape})` : ""}` : "–";
      out.push(`| ${kind} | ${l.wave ?? "—"} | ${l.iterations_used}/${l.cap || "–"} | ${conv} | ${l.fixed}${l.false_positive ? ` (+${l.false_positive} false-positive)` : ""} | ${l.deferred} | ${l.carried_forward} | ${l.blocked_external} | ${l.escalated} | ${l.outcome ?? "?"}${l.cap_hit ? ", cap hit" : ""} |`);
    }
  }
  const clean = t.loops.filter((l) => ["first_pass", "resolved"].includes(l.outcome)).length;
  out.push("", `- Clean resolution: ${clean} of ${t.loops.length} loops closed first pass or resolved; ${t.loops.filter((l) => l.cap_hit).length} hit their cap`);
  const leftovers = t.loops.flatMap((l) => l.leftover_items.map((i) => ({ kind: l.kind, ...i })));
  for (const i of leftovers) out.push(`  - ${i.kind}: ${i.bucket} ${cell(i.id ?? "?")}${i.summary ? ` — ${cell(i.summary)}` : ""}${i.reason ? ` (${cell(i.reason)})` : ""}`);
  return out;
}

function gateSection(t) {
  const out = ["", "## Gate & Quality Gate Breakdown"];
  if (t.rounds.length) {
    const cols = STAGES.filter(([k]) => t.rounds.some((r) => r.stages[k] !== null));
    out.push("", "| Wave | Round | Mode | Outcome | Total | " + cols.map(([, l]) => l).join(" | ") + " |", "|---|---|---|---|---|" + cols.map(() => "---|").join(""));
    for (const r of t.rounds) out.push(`| ${r.wave ?? "–"} | ${r.round ?? "–"} | ${r.mode ?? "–"} | ${r.outcome ?? "–"} | ${secsOr(r.duration_seconds)} | ${cols.map(([k]) => secsOr(r.stages[k])).join(" | ")} |`);
    const total = (k) => t.rounds.reduce((s, r) => s + (r.stages[k] ?? 0), 0);
    out.push(`| all | ${t.rounds.length} | | | ${secs(t.rounds.reduce((s, r) => s + (r.duration_seconds ?? 0), 0))} | ${cols.map(([k]) => secs(total(k))).join(" | ")} |`);
    if (cols.some(([, l]) => l.endsWith("¹"))) out.push("", "_¹ measured inside another stage (dev server in Smoke, build and CodeRabbit in Build + review), not added on top._");
    const u = reuseSummary(t.rounds), share = (run, reused) => (run + reused ? ` (${Math.round((reused / (run + reused)) * 100)}% reused)` : "");
    out.push("", `- Reuse: ACs ${u.acs.run} run / ${u.acs.reused} reused${share(u.acs.run, u.acs.reused)}; regressions ${u.regressions.run} run / ${u.regressions.reused_same_code + u.regressions.reused_cross_wave} reused (${u.regressions.reused_same_code} same code, ${u.regressions.reused_cross_wave} cross-wave); static checks ${u.static_checks.run} run / ${u.static_checks.reused} reused`);
    const cr = coderabbitSummary(t.rounds);
    if (cr) out.push(`- CodeRabbit: ${cr.reviews} review${cr.reviews === 1 ? "" : "s"} (${cr.modes.join(", ")}), ${cr.files_in_scope} files in scope, ${cr.raw_findings} raw findings, ${secs(cr.duration_s)}${cr.fallback_reasons.length ? `; fallback: ${cr.fallback_reasons.map(cell).join("; ")}` : ""}`);
  }
  if (t.quality.length) {
    out.push("", "| Quality stream | Runs | Failed | Reused | Attempts | Time | Last |", "|---|---|---|---|---|---|---|");
    for (const s of t.quality) {
      const l = s.last, lastText = [l.status ?? "?", l.exit_code === null ? null : `exit ${l.exit_code}`,
        "survivors" in l ? `${l.survivors}/${l.mutants ?? "?"} survivors` : null, "open_issues" in l ? `${l.open_issues} open issues` : null].filter(Boolean).join(", ");
      out.push(`| ${cell(s.stream)} | ${s.runs} | ${s.failed} | ${s.reused} | ${s.attempts || "–"} | ${secs(s.seconds)} | ${lastText} |`);
    }
    if (t.review_axes) {
      const axis = (counts, a) => ["p0", "p1", "p2", "p3"].map((p) => counts?.[a]?.[p] ?? 0).join("/");
      const both = (c) => `spec ${axis(c, "spec")} · standards ${axis(c, "standards")}`;
      out.push("", `- Review findings P0/P1/P2/P3: ${both(t.review_axes.first)}${t.review_axes.reviews > 1 ? ` → ${both(t.review_axes.latest)} (${t.review_axes.reviews} reviews)` : ""}`);
    }
  }
  const f = t.frictionSummary, lines = [];
  if (f.timeout_headroom.count) { const w = f.timeout_headroom.worst; lines.push(`- Timeout headroom warnings: ${f.timeout_headroom.count} (worst ${cell(w.label ?? "?")} ${secsOr(w.seconds)} of ${secsOr(w.timeout_s)}, ${w.pct ?? "?"}%)`); }
  if (f.lock_wait.count) lines.push(`- Lock waits: ${f.lock_wait.count}, ${secs(f.lock_wait.wait_s)} in total (longest ${secs(f.lock_wait.max_wait_s)} on ${cell(f.lock_wait.max_lock ?? "?")}; ${f.lock_wait.timed_out} timed out)`);
  if (f.rate_limit.count) lines.push(`- Rate limits: ${f.rate_limit.retries} ${f.rate_limit.retries === 1 ? "retry" : "retries"}, ${secs(f.rate_limit.backoff_s)} backoff`);
  if (f.auth_pacing.count) lines.push(`- Auth pacing: ${secs(f.auth_pacing.sleep_s)} slept`);
  for (const o of f.other) lines.push(`- ${o.kind}: ${o.count}, ${secs(o.wait_s)} waited`);
  out.push("", ...(lines.length ? lines : ["- Friction: none recorded"]));
  return out;
}

function attributionSection(t) {
  const s = t.attribution, out = ["", "## Root-Cause & Attribution", "",
    "| Dimension | Value | Findings | Critical/High | From QA | Open |", "|---|---|---|---|---|---|"];
  for (const d of s.dimensions) for (const v of d.values) out.push(`| ${d.dimension} | ${cell(v.value ?? "(not attributed)")} | ${v.findings} | ${v.critical_high} | ${v.qa} | ${v.open} |`);
  out.push("", `- Stories with the most findings: ${s.stories.length ? s.stories.map((x) => `${x.story_id} ${x.findings} (${x.critical_high} critical/high)`).join(", ") : "none attributed"}`);
  if (s.recovery_root_causes.length) out.push(`- Outer Ralph recovery root causes: ${s.recovery_root_causes.map((x) => `${x.cause} ${x.count}`).join(", ")}`);
  return out;
}

function telemetrySections(t) {
  return [...(t.has.workers ? workerSection(t) : []), ...(t.has.loops ? loopSection(t) : []), ...(t.has.gate ? gateSection(t) : []),
    ...(t.has.attribution ? attributionSection(t) : [])];
}

function detail(a) {
  const m = model(a), { state } = a, out = [];
  out.push(`# Timeline — ${state.proj} ${state.theme}`, "");
  out.push(`Status ${m.status} · wall ${dur(a.totals.wall)} = running ${dur(a.totals.running)} + blocked ${dur(a.totals.blocked)} + idle ${dur(a.totals.idle)}`);
  out.push("_Idle = waiting between steps (human or handoff); blocked = parked by a stop. Open phases run to the report time._", "");
  out.push("| Phase | Started | Wall | Running | Blocked | Idle | Review rounds (findings added) | Commits | Lanes (time, failed, tokens) | Stops |");
  out.push("|---|---|---|---|---|---|---|---|---|---|");
  for (const r of a.rows) {
    if (r.started === null) { out.push(`| ${r.phase} | — | — | — | — | — | — | — | — | — |`); continue; }
    const lanes = r.lanes ? `${r.lanes} (${dur(r.laneMs)}, ${r.failedLanes} failed, ${r.laneTokens ? r.tokens.toLocaleString("en-US") : "n/a"})` : "—";
    out.push(`| ${r.phase}${r.open ? " (open)" : ""} | ${stamp(r.started)} | ${dur(r.wall)} | ${dur(r.running)} | ${dur(r.blocked)} | ${dur(r.idle)} | ${perRound(r.rounds)} | ${a.commits ? r.commits : "n/a"} | ${lanes} | ${r.stops} |`);
  }
  if (a.laneTotal) out.push("", `_Tokens: ${a.laneWithTokens} of ${a.laneTotal} lanes reported usage (codex prints it; claude -p text output does not) — totals cover those lanes only._`);

  out.push("", "## Counter-metrics", "");
  out.push(`- QA findings: ${a.qa}${a.stories ? ` (${m.counter_metrics.qa_findings_per_story} per story, ${a.stories} stories)` : ""}`);
  const src = Object.entries(a.bySource).map(([k, v]) => `${k} ${v.total} (${v.open} open, ${v.fixed} fixed, ${v.deferred} deferred, ${v.falsePositive} false-positive; ${v.attempts} fix attempts)`);
  out.push(`- Findings by source: ${src.join("; ") || "none"}`);
  const lc = a.lifecycle;
  out.push(`- Finding lifecycle: ${lc.fixed} fixed, median time to fix ${lc.time_to_fix_known ? `${dur(lc.time_to_fix_median_ms)} (over ${lc.time_to_fix_known})` : "n/a (no fixed_at recorded)"}, ${lc.reopened} reopened after a fix`);
  out.push(`- Commits since base: ${a.commits ? a.commits.length : "n/a (no base_sha / git range)"}`);
  out.push(`- Rework commits after CP1 approval: ${a.commits && a.cp1 ? a.rework.length : "n/a (needs CP1:approved in history and a git range)"}${a.rework.length ? " — fix/revert commits or edits to approved concept/PRD/architecture/plan files" : ""}`);
  for (const c of a.rework) out.push(`  - ${c.sha.slice(0, 8)} ${c.subject}`);
  const bases = new Set(a.fpy.waves.map((w) => w.basis));
  const basisText = bases.size > 1 ? "in round 1 (waves with round evidence) or on attempt 1 (older evidence)" : bases.has("round") ? "in round 1" : "on attempt 1";
  out.push(`- First-pass yield: ${a.fpy.acs ? `${a.fpy.first_pass}/${a.fpy.acs} ACs passed ${basisText} (${pct(a.fpy.rate)})` : "n/a (no ralph-wave evidence)"}`);
  for (const w of a.fpy.waves) {
    if (w.basis === "round") out.push(`  - wave ${w.wave}: ${w.first_pass}/${w.acs} passed in round 1${w.round && w.round !== 1 ? ` (first round with a verdict: ${w.round})` : ""}`);
    else out.push(`  - wave ${w.wave}: ${w.first_pass}/${w.passed} first pass${w.passed < w.acs ? `, ${w.acs - w.passed} not passed` : ""}`);
  }
  const orl = a.outerRalph;
  out.push(`- Outer Ralph rounds: ${orl.recorded ? `${orl.totals.rounds} gate rounds (${orl.totals.ac_only_rounds} ac-only, ${orl.totals.full_rounds} full), ${secs(orl.totals.duration_seconds)} in total` : "n/a (no rounds in the ralph-wave evidence)"}`);
  for (const w of orl.waves) out.push(`  - ${roundsLine(w)}`);
  const gc = a.gateCommands;
  out.push(`- Slowest gate commands: ${gc.slowest.length ? gc.slowest.map((r) => `${r.name} (wave ${r.wave}) ${secs(r.duration_seconds)}`).join(", ") : "n/a (no duration_seconds in the ralph-wave evidence)"}${gc.reused ? `; ${gc.reused} reused result${gc.reused === 1 ? "" : "s"} not counted` : ""}`);
  out.push(`- CI (P8): ${a.ci.recorded ? `${a.ci.polls} polls, ${a.ci.red} red, first poll to green ${dur(a.ci.to_green_ms)}` : "not recorded (needs factory state append .pr.ci_rounds)"}`);
  const at = a.attention;
  out.push(`- Human attention: ${at.stops} stops, ${at.resumes} resumes, ${at.cp1_decisions ?? "n/a"} CP1 decisions, ${at.manual_review_rounds} manually requested review rounds`);
  out.push(`- Review rounds on a degraded (same-provider) fallback: ${a.degraded}`);
  out.push("", "## Stops", "");
  if (!a.stops.length) out.push("none");
  else {
    out.push("| Phase | At | Parked for | Reason |", "|---|---|---|---|");
    for (const s of a.stops) out.push(`| ${s.phase} | ${stamp(ms(s.at))} | ${dur(s.parked_ms)} | ${cell(s.reason ?? "not recorded")} |`);
  }
  out.push(...telemetrySections(a.tele));
  return out.join("\n");
}

function overview(entries) {
  const out = ["# Timeline — all PROJs", "",
    "| PROJ | Status | Wall | Running | Blocked | Idle | Review rounds | QA findings | Rework | First-pass | CI red | Stops |",
    "|---|---|---|---|---|---|---|---|---|---|---|---|"];
  for (const { a } of entries) {
    const m = model(a), c = m.counter_metrics;
    out.push(`| ${a.state.proj} ${a.state.theme} | ${m.status} | ${dur(a.totals.wall)} | ${dur(a.totals.running)} | ${dur(a.totals.blocked)} | ${dur(a.totals.idle)} | ${a.reviews.length} | ${a.qa} | ${c.rework_commits_after_cp1 ?? "n/a"} | ${pct(a.fpy.rate)} | ${a.ci.recorded ? a.ci.red : "n/a"} | ${a.stops.length} |`);
  }
  return out.join("\n");
}

// ---- Factory Scorecard (--all) -------------------------------------------------------------
const rate = (n, d) => (d ? Number((n / d).toFixed(4)) : null);
const fixed2 = (x) => (isNum(x) ? String(Number(x.toFixed(2))) : "n/a");
const avg = (xs) => (xs.length ? Math.round(xs.reduce((t, x) => t + x, 0) / xs.length) : null);

function projectRow(a) {
  const m = model(a), c = m.counter_metrics, t = a.tele;
  const costs = t.workers.map((w) => w.cost_usd).filter(isNum), tokens = t.workers.map((w) => w.total_tokens).filter(isNum);
  return {
    proj: a.state.proj, theme: a.state.theme, status: m.status, wall_ms: a.totals.wall, running_ms: a.totals.running, blocked_ms: a.totals.blocked, idle_ms: a.totals.idle,
    review_rounds: a.reviews.length, stories: a.stories, qa_findings: a.qa, qa_findings_per_story: c.qa_findings_per_story,
    rework_commits_after_cp1: c.rework_commits_after_cp1, first_pass_yield: a.fpy.rate, ci_red: a.ci.recorded ? a.ci.red : null, stops: a.stops.length,
    lane_tokens: a.laneWithTokens ? m.tokens.total : null, events: t.events, telemetry: hasTelemetry(t), workers: t.workers.length,
    worker_tokens: tokens.length ? tokens.reduce((s, x) => s + x, 0) : null, worker_cost_usd: costs.length ? Number(costs.reduce((s, x) => s + x, 0).toFixed(4)) : null,
    loops_closed: t.loops.length,
  };
}

function scorecard(entries) {
  const as = entries.map(({ a }) => a);
  // First-pass yield & QA findings per story by tier × role (a contract story counts for both of its roles).
  const groups = new Map(), storyGroups = new Map();
  for (const a of as) for (const w of a.tele.workers) {
    if (w.kind && w.kind !== "story") continue;
    const tier = w.tier ?? "unknown", role = w.role ?? "unknown", key = `${tier}\u0000${role}`, story = `${a.state.proj}\u0000${w.story_id}`;
    const g = groups.get(key) ?? { tier, role, stories: new Map(), qa: 0 };
    const prev = g.stories.get(story);
    g.stories.set(story, prev === false || w.first_pass === false ? false : prev === true || w.first_pass === true ? true : null);
    groups.set(key, g);
    storyGroups.set(story, new Set([...(storyGroups.get(story) ?? []), key]));
  }
  let unmapped = 0;
  for (const a of as) for (const f of a.tele.attributed.filter((x) => x.source === "qa")) {
    const keys = storyGroups.get(`${a.state.proj}\u0000${f.story_id}`);
    if (!f.story_id || !keys) { unmapped++; continue; }
    for (const k of keys) groups.get(k).qa++;
  }
  const tierRole = [...groups.values()].map((g) => {
    const verdicts = [...g.stories.values()].filter((v) => v !== null), passed = verdicts.filter(Boolean).length;
    return { tier: g.tier, role: g.role, stories: g.stories.size, stories_with_verdict: verdicts.length, first_pass: passed, first_pass_yield: rate(passed, verdicts.length),
      qa_findings: g.qa, qa_findings_per_story: rate(g.qa, g.stories.size) };
  }).sort((x, y) => byStr(x.tier, y.tier) || byStr(x.role, y.role));

  // Initial load and context bloat per source (average tokens a source adds to one worker's initial load).
  const workers = as.flatMap((a) => a.tele.workers);
  const loaded = workers.filter((w) => w.sources);
  const sources = new Map();
  for (const w of loaded) for (const [k, v] of Object.entries(w.sources)) { const s = sources.get(k) ?? { source: k, workers: 0, total_tokens: 0 }; s.workers++; s.total_tokens += v; sources.set(k, s); }
  const grand = [...sources.values()].reduce((t, s) => t + s.total_tokens, 0);
  const ratios = workers.filter((w) => isNum(w.post_brief_context_tokens) && w.compiled_tokens > 0).map((w) => w.post_brief_context_tokens / w.compiled_tokens);
  const initialLoad = {
    workers: workers.length, workers_compiled: workers.filter((w) => isNum(w.compiled_tokens)).length,
    avg_compiled_tokens: avg(workers.map((w) => w.compiled_tokens).filter(isNum)), avg_effective_tokens: avg(workers.map((w) => w.effective_tokens).filter(isNum)),
    workers_with_usage: workers.filter((w) => w.transcripts > 0).length,
    avg_turn1_context_tokens: avg(workers.map((w) => w.turn1_context_tokens).filter(isNum)), avg_post_brief_context_tokens: avg(workers.map((w) => w.post_brief_context_tokens).filter(isNum)),
    avg_peak_context_tokens: avg(workers.map((w) => w.peak_context_tokens).filter(isNum)),
    avg_overhead_ratio: ratios.length ? Number((ratios.reduce((t, x) => t + x, 0) / ratios.length).toFixed(2)) : null,
    sources: [...sources.values()].map((s) => ({ ...s, avg_tokens_per_worker: Math.round(s.total_tokens / loaded.length), share: rate(s.total_tokens, grand) }))
      .sort((x, y) => y.total_tokens - x.total_tokens || byStr(x.source, y.source)),
  };

  // Loops: clean resolution (first pass or resolved without leftovers) and cap hits per kind.
  const allLoops = as.flatMap((a) => a.tele.loops);
  const loops = LOOP_KINDS.map((kind) => {
    const l = allLoops.filter((x) => x.kind === kind), sum = (k) => l.reduce((t, x) => t + x[k], 0);
    const clean = l.filter((x) => ["first_pass", "resolved"].includes(x.outcome)).length, capHits = l.filter((x) => x.cap_hit).length;
    return { kind, closed: l.length, first_pass: l.filter((x) => x.outcome === "first_pass").length, clean, clean_rate: rate(clean, l.length), cap_hits: capHits,
      cap_hit_rate: rate(capHits, l.length), avg_iterations: l.length ? Number((sum("iterations_used") / l.length).toFixed(2)) : null,
      deferred: sum("deferred"), carried_forward: sum("carried_forward"), blocked_external: sum("blocked_external"), escalated: sum("escalated") };
  });

  // Carry-forward -> QA high: items the pre-QA loops carried forward that came back as a critical/high QA finding (same
  // id, an AC of the finding's story, or the finding's file named in the item).
  let carried = 0, converted = 0, projsCarry = 0, projsCarryHigh = 0, qaHigh = 0;
  for (const a of as) {
    const pre = a.tele.loops.filter((l) => !["p6_qa_fix", "p8_ci"].includes(l.kind));
    const n = pre.reduce((t, l) => t + l.carried_forward, 0), highs = a.tele.attributed.filter((f) => f.source === "qa" && HIGH.includes(f.severity));
    carried += n; qaHigh += highs.length;
    if (n) { projsCarry++; if (highs.length) projsCarryHigh++; }
    const items = pre.flatMap((l) => l.leftover_items.filter((i) => i.bucket === "carried_forward"));
    converted += items.filter((i) => highs.some((f) => i.id === f.id || (f.story_id && String(i.id ?? "").startsWith(`${f.story_id}-AC-`))
      || (f.file && String(i.summary ?? "").includes(f.file)))).length;
  }
  const carryForward = { carried_forward: carried, converted_to_qa_high: converted, conversion_rate: rate(converted, carried), qa_high_findings: qaHigh,
    projects_with_carry_forward: projsCarry, projects_with_carry_forward_and_qa_high: projsCarryHigh };

  // Top bottlenecks: where the time went, across PROJs (parked and idle phases, gate stages, quality streams, friction waits).
  const sinks = new Map();
  const sink = (category, where, seconds) => {
    if (!(seconds > 0)) return;
    const key = `${category}\u0000${where}`, s = sinks.get(key) ?? { category, where, seconds: 0, occurrences: 0 };
    s.seconds += seconds; s.occurrences++; sinks.set(key, s);
  };
  for (const a of as) {
    for (const r of a.rows) { sink("blocked", r.phase, r.blocked / 1000); sink("idle", r.phase, r.idle / 1000); }
    for (const r of a.tele.rounds) for (const [k, l] of STAGES) sink("gate stage", l.replace(" ¹", ""), r.stages[k] ?? 0);
    for (const s of a.tele.quality) sink("quality stream", s.stream, s.seconds);
    for (const f of a.tele.friction) if (isNum(f.wait_ms)) sink("friction", f.kind, f.wait_ms / 1000);
  }
  const bottlenecks = [...sinks.values()].map((s) => ({ ...s, seconds: Math.round(s.seconds) }))
    .sort((x, y) => y.seconds - x.seconds || byStr(x.category, y.category) || byStr(x.where, y.where)).slice(0, 5).map((s, i) => ({ rank: i + 1, ...s }));

  // Top root causes: the findings' root_cause_phase and the Outer Ralph recovery root-cause tags.
  const causes = new Map();
  const cause = (source, name) => { const key = `${source}\u0000${name}`, c = causes.get(key) ?? { source, cause: name, count: 0 }; c.count++; causes.set(key, c); };
  for (const a of as) {
    for (const f of a.tele.attributed) if (f.root_cause_phase) cause("finding", f.root_cause_phase);
    for (const e of a.tele.recoveries) if (typeof e.data.root_cause === "string") cause("recovery", e.data.root_cause);
  }
  const rootCauses = [...causes.values()].sort((x, y) => y.count - x.count || byStr(x.source, y.source) || byStr(x.cause, y.cause)).slice(0, 5).map((c, i) => ({ rank: i + 1, ...c }));

  const acs = as.reduce((t, a) => t + a.fpy.acs, 0), fp = as.reduce((t, a) => t + a.fpy.first_pass, 0), stories = as.reduce((t, a) => t + a.stories, 0), qa = as.reduce((t, a) => t + a.qa, 0);
  return {
    totals: { projects: as.length, projects_with_telemetry: as.filter((a) => hasTelemetry(a.tele)).length, stories, qa_findings: qa, qa_findings_per_story: rate(qa, stories),
      acs, first_pass_acs: fp, first_pass_yield: rate(fp, acs), qa_findings_without_story: unmapped },
    tier_role: tierRole, initial_load: initialLoad, loops, carry_forward: carryForward, bottlenecks, root_causes: rootCauses,
  };
}

function scorecardMd(sc) {
  const t = sc.totals, l = sc.initial_load, c = sc.carry_forward, out = ["", "## Factory Scorecard", "",
    `_${t.projects} PROJs, ${t.projects_with_telemetry} with telemetry · first-pass yield ${pct(t.first_pass_yield)} (${t.first_pass_acs}/${t.acs} ACs) · ${t.qa_findings} QA findings over ${t.stories} stories (${fixed2(t.qa_findings_per_story)} per story)._`,
    "", "### First-pass yield & QA findings by tier × role", ""];
  if (sc.tier_role.length) {
    out.push("| Tier | Role | Stories | First pass | FPY | QA findings | QA per story |", "|---|---|---|---|---|---|---|");
    for (const g of sc.tier_role) out.push(`| ${cell(g.tier)} | ${cell(g.role)} | ${g.stories} | ${g.first_pass}/${g.stories_with_verdict} | ${pct(g.first_pass_yield)} | ${g.qa_findings} | ${fixed2(g.qa_findings_per_story)} |`);
    if (t.qa_findings_without_story) out.push("", `_${t.qa_findings_without_story} QA findings name no story of a recorded worker._`);
  } else out.push("n/a (no worker telemetry)");
  out.push("", "### Initial load & context bloat", "");
  out.push(`- Workers: ${l.workers} (${l.workers_compiled} compiled, ${l.workers_with_usage} with provider usage); average compiled load ${num(l.avg_compiled_tokens)}, with files read by path ${num(l.avg_effective_tokens)}; average T1 ${num(l.avg_turn1_context_tokens)} → post-brief ${num(l.avg_post_brief_context_tokens)}, peak ${num(l.avg_peak_context_tokens)}; overhead ratio post-brief/compiled ${l.avg_overhead_ratio ?? "–"}`);
  if (l.sources.length) {
    out.push("", "| Source | Workers | Avg tokens per worker | Total | Share |", "|---|---|---|---|---|");
    for (const s of l.sources) out.push(`| ${cell(s.source)} | ${s.workers} | ${num(s.avg_tokens_per_worker)} | ${num(s.total_tokens)} | ${ratio(s.share, 1)} |`);
  }
  out.push("", "### Loops", "", "| Loop | Closed | Clean | Clean rate | Cap hits | Cap-hit rate | Avg iterations | Deferred | Carried forward | Blocked external | Escalated |",
    "|---|---|---|---|---|---|---|---|---|---|---|");
  for (const x of sc.loops) out.push(x.closed
    ? `| ${x.kind} | ${x.closed} | ${x.clean} | ${pct(x.clean_rate)} | ${x.cap_hits} | ${pct(x.cap_hit_rate)} | ${x.avg_iterations} | ${x.deferred} | ${x.carried_forward} | ${x.blocked_external} | ${x.escalated} |`
    : `| ${x.kind} | 0 | — | — | — | — | — | — | — | — | — |`);
  out.push("", "### Carry-forward → QA high", "",
    `- ${c.carried_forward} items carried forward by pre-QA loops; ${c.converted_to_qa_high} came back as a critical/high QA finding (${pct(c.conversion_rate)}); ${c.qa_high_findings} critical/high QA findings in all; ${c.projects_with_carry_forward_and_qa_high} of ${c.projects_with_carry_forward} PROJs with carry-forward had critical/high QA findings`);
  out.push("", "### Top bottlenecks", "");
  if (sc.bottlenecks.length) { out.push("| # | Category | Where | Time | Occurrences |", "|---|---|---|---|---|"); for (const b of sc.bottlenecks) out.push(`| ${b.rank} | ${b.category} | ${cell(b.where)} | ${dur(b.seconds * 1000)} | ${b.occurrences} |`); }
  else out.push("none recorded");
  out.push("", "### Top root causes", "");
  if (sc.root_causes.length) { out.push("| # | Source | Cause | Count |", "|---|---|---|---|"); for (const r of sc.root_causes) out.push(`| ${r.rank} | ${r.source} | ${cell(r.cause)} | ${r.count} |`); }
  else out.push("none recorded");
  return out;
}

// Machine output: keys sorted at every level, so the same data prints the same bytes.
const sortKeys = (v) => (Array.isArray(v) ? v.map(sortKeys) : isObj(v) ? Object.fromEntries(Object.keys(v).sort(byStr).map((k) => [k, sortKeys(v[k])])) : v);

// CSV: one long table (section, group, metric, value), rows sorted by section, group and metric.
function csv(projects, sc) {
  const rows = [];
  const put = (section, group, obj) => { for (const [k, v] of Object.entries(obj)) if (!isObj(v) && !Array.isArray(v)) rows.push([section, group, k, v]); };
  for (const p of projects) { const { proj, theme, ...rest } = p; put("project", `${proj} ${theme}`, rest); }
  put("totals", "all", sc.totals);
  for (const g of sc.tier_role) { const { tier, role, ...rest } = g; put("tier_role", `${tier}/${role}`, rest); }
  put("initial_load", "all", sc.initial_load);
  for (const s of sc.initial_load.sources) { const { source, ...rest } = s; put("context_source", source, rest); }
  for (const x of sc.loops) { const { kind, ...rest } = x; put("loop", kind, rest); }
  put("carry_forward", "all", sc.carry_forward);
  for (const b of sc.bottlenecks) put("bottleneck", `${b.category}/${b.where}`, { rank: b.rank, seconds: b.seconds, occurrences: b.occurrences });
  for (const r of sc.root_causes) put("root_cause", `${r.source}/${r.cause}`, { rank: r.rank, count: r.count });
  rows.sort((x, y) => byStr(x[0], y[0]) || byStr(x[1], y[1]) || byStr(x[2], y[2]));
  const field = (v) => { const s = v === null || v === undefined ? "" : String(v); return /[",\n\r]/.test(s) ? `"${s.replaceAll('"', '""')}"` : s; };
  return ["section,group,metric,value", ...rows.map((r) => r.map(field).join(","))].join("\n");
}

// ---- main ------------------------------------------------------------------------------
if (all) {
  const specs = positional[0] ?? projectsRoot();
  if (!existsSync(specs)) { console.error(`timeline.mjs: ${specs} missing`); process.exit(2); }
  let names = readdirSync(specs).filter((n) => /^PROJ-\d+-/.test(n) && existsSync(join(specs, n, "state.json")))
    .sort((x, y) => Number(x.split("-")[1]) - Number(y.split("-")[1]) || byStr(x, y));
  if (last !== null) names = names.slice(-last);
  const entries = names.map((n) => ({ name: n, a: analyze(join(specs, n)) }));
  if (legacyJson) console.log(JSON.stringify(entries.map(({ a }) => model(a)), null, 2));
  else if (format === "md") console.log([overview(entries), ...(entries.some(({ a }) => hasTelemetry(a.tele)) ? scorecardMd(scorecard(entries)) : [])].join("\n"));
  else {
    const projects = entries.map(({ a }) => projectRow(a)), sc = scorecard(entries);
    console.log(format === "json" ? JSON.stringify(sortKeys({ projects, scorecard: sc }), null, 2) : csv(projects, sc));
  }
} else {
  const base = projDir(positional[0], positional[1]);
  if (!existsSync(join(base, "state.json"))) { console.error(`timeline.mjs: ${base}/state.json missing`); process.exit(2); }
  const a = analyze(base);
  console.log(json ? JSON.stringify(model(a), null, 2) : detail(a));
}
