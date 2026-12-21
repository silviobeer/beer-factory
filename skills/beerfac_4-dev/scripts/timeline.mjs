#!/usr/bin/env node
// timeline.mjs — read-only efficiency report: where a PROJ run spent its time, how many review
// rounds each phase needed, and the counter-metrics that keep speed honest. Writes nothing.
// Sources: state.json (history, cross_review, lanes, stops, waves, pr), the PROJ branch's commits,
// the aggregated findings ledgers and the wave gate's ralph-wave-N.json evidence; the PROJ event log
// (logs/events.jsonl, read through ./log.mjs) is the primary source of the telemetry sections below.
//
//   timeline.mjs <proj-x> <theme> [--json | --format md|json] [--now <iso>]   one run in detail
//   timeline.mjs --all [projects-dir] [--last N] [--json | --format md|json] [--now <iso>]
//       one row per PROJ under projects-dir (default: the projects folder), the last N PROJs by number with --last;
//       --format json prints the rows (sorted keys); --json keeps the older output (an array of the per-PROJ reports)
//
// Telemetry sections (each only when its data exists, so a PROJ without it reads exactly as before):
// Worker Initial Load & Token Usage (context.compiled, worker.lifecycle, worker.usage; 5_progress/context-load.json),
// Loops & Convergence (loop.closed of outer_ralph and wave_gate), Gate & Quality Gate Breakdown (gate.round, quality.run,
// gate.friction; else the rounds[].stages of ralph-wave-N.json and the timed quality-*.json records), Root-Cause &
// Attribution (case by case: the findings that carry attribution, completed from finding.lifecycle, and each
// recovery.stage root cause). A value never reported is shown as "–", never estimated; a total says how many workers
// reported it; whatever comes from the evidence files instead of events is labelled so.
//
// Per phase: wall time split into running / blocked / idle (idle = waiting for a human or the next
// phase), cross-review rounds with findings_added per round, commits, lanes and tokens, stops.
// Counter-metrics: findings by source (QA first), finding lifecycle (time to fix, reopens), rework
// commits after CP1 approval, first-pass yield per wave, CI cycles, human attention events and the
// reason of every stop. Anything the run never recorded is shown as such ("not recorded", "n/a"),
// never estimated. --now fixes the end of open intervals (reproducible output).
// Exit: 0 ok · 2 state.json / specs dir missing · 64 usage
import { readFileSync, existsSync, readdirSync, lstatSync, realpathSync } from "node:fs";
import { join, basename, resolve, relative, isAbsolute } from "node:path";
import { execFileSync } from "node:child_process";
import { readFindings } from "./findings-store.mjs";
import { eventsFile, projectsRoot, projDir } from "./projects-root.mjs";

// The event log reader; without log.mjs next to this file the log is read directly (same tolerant line parse).
let logApi = null;
try { logApi = await import("./log.mjs"); } catch { /* not synced: plain read below */ }

const PHASES = ["CP1", "P0", "P5", "P6", "P7", "P8"];
const usage = () => {
  console.error("Usage: timeline.mjs <proj-x> <theme> [--json | --format md|json] [--now <iso>]\n       timeline.mjs --all [projects-dir] [--last N] [--json | --format md|json] [--now <iso>]");
  process.exit(64);
};

const argv = process.argv.slice(2);
const VALUED = ["--now", "--last", "--format"];
const flags = {}, positional = [];
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (VALUED.includes(a)) { if (a in flags || i + 1 >= argv.length) usage(); flags[a] = argv[++i]; }
  else if (a === "--json" || a === "--all") flags[a] = true;
  else if (a.startsWith("--")) usage();
  else positional.push(a);
}
const all = flags["--all"] === true;
const nowArg = flags["--now"] ?? null;
if ("--now" in flags && Number.isNaN(Date.parse(nowArg))) usage();
const format = flags["--format"] ?? (flags["--json"] ? "json" : "md");
if (!["md", "json"].includes(format) || (flags["--json"] && "--format" in flags)) usage();
const legacyJson = flags["--json"] === true; // --all --json: the per-PROJ reports as before; --format json: the rows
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
const git = (args, cwd) => execFileSync("git", cwd ? ["-C", cwd, ...args] : args, { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] });
const realpathOr = (p) => { try { return realpathSync(p); } catch { return resolve(p); } };

function readRangeCommits(cwd, baseSha, branch, base, allowHeadFallback = true) {
  const ref = (name) => { try { git(["rev-parse", "--verify", "--quiet", `${name}^{commit}`], cwd); return true; } catch { return false; } };
  const tip = branch && ref(branch) ? branch : (allowHeadFallback ? "HEAD" : null);
  if (!tip || !baseSha || !ref(baseSha)) return null;
  let specDirs = [];
  try {
    const repoRoot = realpathOr(git(["rev-parse", "--show-toplevel"], cwd).trim());
    const relBase = relative(repoRoot, realpathOr(base)).replaceAll("\\", "/").replace(/\/+$/, "");
    if (relBase === "") specDirs = ["1_concept/", "2_PRDs/", "3-4_plan/"];
    else if (!relBase.startsWith("..") && !isAbsolute(relBase)) specDirs = ["1_concept/", "2_PRDs/", "3-4_plan/"].map((d) => `${relBase}/${d}`);
  } catch { /* outside git repo */ }
  const raw = git(["log", "-z", "--format=%x1e%H%x00%at%x00%s", "--name-only", `${baseSha}..${tip}`], cwd);
  return raw.split("\x1e").filter(Boolean).map((block) => {
    const [sha, at, subject, ...rawFiles] = block.split("\0");
    const files = rawFiles.map((f, i) => (i === 0 ? f.replace(/^\n/, "") : f)).filter(Boolean);
    return { sha, at: Number(at) * 1000, subject, files, specDirs };
  });
}

function devWaves(base, state) {
  try {
    const plan = readJson(join(base, "3-4_plan", "dev.json"));
    const waves = Array.isArray(plan?.waves) ? plan.waves : [];
    return {
      current: Math.min((state.dev.wave ?? 0) + 1, waves.length),
      total: waves.length,
      stories: Object.fromEntries(waves.flatMap((w, i) => (w.stories ?? []).map((s) => [
        s.id,
        { wave: i + 1, status: state.dev.qa ? "verified" : (state.dev.finished?.includes(s.id) ? "done" : "pending") },
      ]))),
    };
  } catch { return null; }
}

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
  if (state.dev?.version === 1 && !state.waves) {
    const synthesized = devWaves(base, state);
    if (synthesized) state.waves = synthesized;
  }

  // ---- phase intervals from history ---------------------------------------
  // Each history entry opens a (phase,status) segment that lasts until the next entry; the last
  // one lasts until NOW, except a terminal one (done:done, P8:done, or lifecycle shipped/dropped) which
  // closes at its own timestamp.
  const history = [...(state.history ?? [])].sort((a, b) => ms(a.at) - ms(b.at));
  const closedLifecycle = ["shipped", "dropped"].includes(state.lifecycle);
  const terminal = (phase, status) => closedLifecycle || phase === "done" || (phase === "P8" && status === "done");
  const seg = history.map((h, i) => {
    const [phase, status] = h.to.split(":");
    const last = i + 1 === history.length;
    const end = !last ? ms(history[i + 1].at) : (terminal(phase, status) ? ms(h.at) : NOW);
    return { phase, status, start: ms(h.at), end, open: last && !terminal(phase, status) };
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
    if (l.started_at && l.ended_at) { const d = ms(l.ended_at) - ms(l.started_at); if (isNum(d)) row.laneMs += d; }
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
    const closedAt = closedLifecycle && history.length ? ms(history.at(-1).at) : NOW;
    return { phase, at: h.at, reason, parked_ms: (next ? ms(next.at) : closedAt) - ms(h.at) };
  });
  for (const s of stops) { const row = rows.find((r) => r.phase === s.phase); if (row) row.stops++; }

  // ---- commits and rework ----------------------------------------------------
  const cp1 = [...history].reverse().find((h) => h.to === "CP1:approved");
  let commits = null;
  try {
    if (state.base_sha) {
      commits = readRangeCommits(null, state.base_sha, state.branch, base, true);
    } else if (state.dev?.version === 1 && Array.isArray(state.dev.spaces) && state.dev.spaces.length) {
      const seen = new Set(), collected = [];
      let anyRange = false;
      for (const space of state.dev.spaces) {
        if (!space?.base) continue;
        const cwd = space.path && existsSync(space.path) ? space.path : (space.control && existsSync(space.control) ? space.control : null);
        if (!cwd) continue;
        try {
          const part = readRangeCommits(cwd, space.base, space.branch, base, cwd === space.path);
          if (!part) continue;
          anyRange = true;
          for (const c of part) if (!seen.has(c.sha)) { seen.add(c.sha); collected.push(c); }
        } catch { /* unreadable space range */ }
      }
      if (anyRange) commits = collected;
    }
  } catch { /* no usable git range: commit metrics are reported as unavailable */ }
  // Rework = work redone after the plan was approved: a fix/revert commit, or one that edits the
  // approved spec artifacts (concept, PRDs, architecture, plan). Evidence dirs are not rework.
  const afterCp1 = commits && cp1 ? commits.filter((c) => c.at >= ms(cp1.at)) : [];
  const rework = afterCp1.filter((c) => /^(fix|revert)(\(|:|!)/.test(c.subject) || c.files.some((f) => c.specDirs.some((d) => f.startsWith(d))));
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
    time_to_fix_median_ms: median(fixedWithTime.map((f) => ms(f.fixed_at) - ms(f.created_at)).filter(isNum)),
    time_to_fix_known: fixedWithTime.length,
    reopened: findings.reduce((t, f) => t + (f.reopen_count ?? 0), 0),
  };
  const stories = Object.keys(state.waves?.stories ?? {}).length;
  const qa = bySource.qa?.total ?? 0;

  // ---- first-pass yield from the wave gate's evidence ------------------------------
  // With round evidence (.rounds, one record per gate invocation) an AC passed first time when it passed in the first round
  // that reached a verdict (an infrastructure stop or an interruption says nothing about the code and is skipped). Older
  // evidence has no rounds: there an AC passed first time when its command passed on attempt 1; later attempts are recovery.
  const events = loadEvents(base);
  const { gateRuns, outerRalphInput, fpyWaves: waves, mergedRounds, verdicts } = collectWaveRounds(base, events);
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
  const ciGreenMs = ciRounds.length && firstGreen ? ms(firstGreen.at) - ms(ciRounds[0].at) : null;
  const ci = {
    polls: ciRounds.length,
    red: ciRounds.filter((r) => r.result === "red").length,
    to_green_ms: isNum(ciGreenMs) ? ciGreenMs : null,
    recorded: ciRounds.length > 0,
  };

  // ---- human attention events ------------------------------------------------------
  let decisions = null;
  if (typeof state.decision_log === "string" && state.decision_log) {
    let repoRoot = null;
    try { repoRoot = realpathOr(git(["rev-parse", "--show-toplevel"]).trim()); } catch { /* not in a git repo */ }
    const candidates = isAbsolute(state.decision_log)
      ? [state.decision_log]
      : [join(base, state.decision_log), state.decision_log, ...(repoRoot ? [join(repoRoot, state.decision_log)] : [])];
    const logPath = candidates.find((p) => existsSync(p));
    if (logPath) {
      try { decisions = (readFileSync(logPath, "utf8").match(/^### D-/gm) ?? []).length; } catch { /* unreadable decision log */ }
    }
  }
  const attention = {
    stops: stops.length,
    resumes: history.filter((h) => h.from.endsWith(":blocked") && h.to.endsWith(":running")).length,
    cp1_decisions: decisions,
    manual_review_rounds: reviews.filter((r) => r.round > 3).length, // rounds beyond the 3 automatic ones were requested by a person
  };

  const orl = outerRalphSummary(outerRalphInput);
  return {
    state, rows, totals, reviews, stops, commits, cp1, rework, bySource, lifecycle, stories, qa, fpy, gateCommands, outerRalph: orl, ci, attention,
    degraded: reviews.filter((r) => r.degraded_fallback).length,
    laneTotal: (state.lanes ?? []).length, laneWithTokens: (state.lanes ?? []).filter((l) => typeof l.tokens === "number").length,
    findings, tele: telemetry(base, state, events, findings, mergedRounds, verdicts),
  };
}

// Unified wave-round and first-verdict resolution across ralph-wave-N.json files and gate.round events.
// Event rounds override file rounds with the same (wave, round) without hiding other rounds of that wave.
function collectWaveRounds(base, events) {
  const progress = join(base, "5_progress");
  const gateRuns = [];
  const fileWaves = new Map();
  if (existsSync(progress)) {
    for (const n of readdirSync(progress)) {
      const m = /^ralph-wave-(\d+)\.json$/.exec(n);
      if (!m) continue;
      const wave = Number(m[1]);
      try {
        const evidence = readJson(join(progress, n));
        const cmds = evidence.commands ?? [];
        for (const [list, kind, key] of [[cmds, "ac", "id"], [evidence.regressions ?? [], "regression", "label"]]) {
          for (const c of list) {
            if (typeof c?.duration_seconds !== "number") continue;
            gateRuns.push({ kind, name: String(c[key] ?? "?"), wave, duration_seconds: c.duration_seconds, reused: c.reused === true });
          }
        }
        const rounds = Array.isArray(evidence.rounds) ? evidence.rounds.filter(isObj) : [];
        fileWaves.set(wave, { wave, cmds, rounds });
      } catch { /* unreadable wave file */ }
    }
  }
  const eventWaves = new Map();
  for (const e of events) {
    if (e.type !== "gate.round" || !Number.isInteger(e.wave) || !isObj(e.data) || !Number.isInteger(e.data.round)) continue;
    const durSec = isNum(e.data.duration_s) ? e.data.duration_s : (isNum(e.data.duration_seconds) ? e.data.duration_seconds : null);
    const rec = {
      wave: e.wave,
      round: e.data.round,
      round_id: typeof e.data.round_id === "string" ? e.data.round_id : (typeof e.refs?.round_id === "string" ? e.refs.round_id : null),
      span_id: typeof e.span_id === "string" ? e.span_id : null,
      duration_seconds: durSec,
      source: "event",
      raw: { ...e.data, duration_seconds: isNum(e.data.duration_s) ? e.data.duration_s : undefined },
    };
    if (!eventWaves.has(e.wave)) eventWaves.set(e.wave, []);
    eventWaves.get(e.wave).push(rec);
  }
  const isVerdict = (r) =>
    ["passed", "failed", "blocked_external"].includes(r.raw.outcome)
    && typeof r.raw.acs?.total === "number"
    && (r.source === "event" || Array.isArray(r.raw.acs?.passed) || Array.isArray(r.raw.acs?.runs));
  const fpyWaves = [], outerRalphInput = [], mergedRounds = [], verdicts = new Map();
  for (const wave of [...new Set([...fileWaves.keys(), ...eventWaves.keys()])].sort((a, b) => a - b)) {
    const fw = fileWaves.get(wave), evList = eventWaves.get(wave) ?? [];
    const evRoundNums = new Set(evList.map((r) => r.round));
    const fileList = (fw?.rounds ?? [])
      .filter((r) => !Number.isInteger(r.round) || !evRoundNums.has(r.round))
      .map((r) => ({
        wave,
        round: Number.isInteger(r.round) ? r.round : null,
        round_id: typeof r.round_id === "string" ? r.round_id : null,
        span_id: null,
        duration_seconds: isNum(r.duration_seconds) ? r.duration_seconds : null,
        source: "file",
        raw: r,
      }));
    const combined = [...fileList, ...evList].sort((a, b) => (a.round ?? Infinity) - (b.round ?? Infinity));
    if (combined.length) outerRalphInput.push({ wave, rounds: combined.map((r) => r.raw) });
    mergedRounds.push(...combined);
    const passedCmds = fw ? fw.cmds.filter((c) => c.status === "passed") : [];
    const v = combined.find(isVerdict);
    if (v) {
      const acs = v.raw.acs;
      const firstPass = Array.isArray(acs.passed)
        ? acs.passed.length
        : Array.isArray(acs.runs)
          ? acs.runs.filter((x) => x.status === "passed").length + (typeof acs.reused === "number" ? acs.reused : 0)
          : Math.max(0, countOf(acs.run) - Math.max(0, countOf(acs.failed) - countOf(acs.shared_failed))) + countOf(acs.reused);
      fpyWaves.push({ wave, acs: acs.total, passed: fw ? passedCmds.length : null, first_pass: firstPass, basis: "round", round: v.round });
      const failed = Array.isArray(acs.failed) ? acs.failed : [];
      const blocked = Array.isArray(acs.blocked_external) ? acs.blocked_external : [];
      const passedList = Array.isArray(acs.passed) ? acs.passed : null;
      const untested = Array.isArray(acs.untested) ? acs.untested : null;
      const runs = Array.isArray(acs.runs) ? acs.runs.filter(isObj).map((x) => x.id) : [];
      const red = [...failed, ...blocked];
      verdicts.set(wave, {
        passed: passedList, failed, blocked, untested, red,
        results: [...runs, ...(passedList ?? []), ...red],
        explicit: passedList !== null || untested !== null,
      });
    } else if (fw) {
      const first = passedCmds.filter((c) => (c.attempts ?? 1) <= 1).length;
      fpyWaves.push({ wave, acs: fw.cmds.length, passed: passedCmds.length, first_pass: first, basis: "attempt", round: null });
    }
  }
  return { gateRuns, outerRalphInput, fpyWaves, mergedRounds, verdicts };
}

// ==== telemetry (the PROJ event log; the evidence files only where they carry the same new fields) ====================
const isObj = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const isNum = (v) => typeof v === "number" && Number.isFinite(v);
// The loops the wave gate closes; loop.closed of any other kind (older logs) is not shown.
const LOOP_KINDS = ["outer_ralph", "wave_gate"];
const TOP_STAGES = [["prechecks_s", "Prechecks"], ["selection_s", "Selection"], ["migration_drift_s", "Migration drift"], ["acs_s", "ACs"],
  ["static_checks_s", "Static checks"], ["regressions_s", "Regressions"], ["smoke_s", "Smoke"], ["registry_s", "Registry"], ["build_review_s", "Build + review"]];
const NESTED_STAGES = [["dev_server_ready_s", "Dev server", "Smoke"], ["build_s", "Build", "Build + review"], ["coderabbit_s", "CodeRabbit", "Build + review"]];
const ATTRIBUTION = ["root_cause_phase", "review_axis", "author_role", "author_model"];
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

// Worker rows: compiled load (latest context.compiled per wave, else the context-load.json snapshot), lifecycle and real
// usage. Returns the rows and where the compiled load came from ("events", "evidence_files" or null).
function workerRows(base, events) {
  const compiled = new Map();
  for (const e of events) if (e.type === "context.compiled" && Number.isInteger(e.wave) && isObj(e.data) && Array.isArray(e.data.workers)) compiled.set(e.wave, e.data);
  let compiledSource = compiled.size ? "events" : null;
  if (!compiled.size) {
    try {
      const snap = readJson(join(base, "5_progress", "context-load.json"));
      for (const [w, load] of Object.entries(snap.waves ?? {})) if (/^[1-9][0-9]*$/.test(w) && isObj(load) && Array.isArray(load.workers)) compiled.set(Number(w), load);
      if (compiled.size) compiledSource = "evidence_files";
    } catch { /* no snapshot */ }
  }
  const rows = new Map();
  const row = (wave, id) => {
    const key = `${wave ?? ""}\u0000${id}`;
    if (!rows.has(key)) rows.set(key, { wave, worker_id: id, story_id: storyOf(id), role: null, tier: null, model: null, kind: null, complexity: null, outcome: null,
      started: false, replaced: false, local_fallback: false, attempt_id: null, session_id: null, _attempts: new Set(),
      compiled_tokens: null, effective_tokens: null, preamble_duplicated_tokens: null, top_source: null, top_source_tokens: null, provider: null, transcripts: 0,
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
      r.preamble_duplicated_tokens = isNum(w.preamble_duplicated_tokens) ? w.preamble_duplicated_tokens : null;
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
  const strId = (...xs) => xs.find((x) => typeof x === "string" && x) ?? null;
  for (const e of events) {
    if (e.type !== "worker.lifecycle" || !isObj(e.data) || typeof e.data.worker_id !== "string") continue;
    const d = e.data, r = row(Number.isInteger(e.wave) ? e.wave : null, d.worker_id);
    for (const k of ["role", "tier", "model", "kind"]) if (typeof d[k] === "string") r[k] = d[k];
    if (typeof d.provider === "string") r.provider = d.provider;
    else if (d.event !== "local-fallback" && !r.provider && typeof e.actor?.provider === "string" && e.actor.provider !== "local") r.provider = e.actor.provider;
    const aid = strId(d.attempt_id, e.refs?.attempt_id);
    if (aid) { r.attempt_id = aid; r._attempts.add(aid); }
    const sid = strId(d.session_id, e.refs?.session_id);
    if (sid) r.session_id = sid;
    if (d.event === "start") r.started = true;
    if (d.event === "end" && typeof d.outcome === "string") r.outcome = d.outcome;
    if (d.event === "replaced") r.replaced = true;
    if (d.event === "local-fallback") r.local_fallback = true;
  }
  for (const e of events) {
    if (e.type !== "worker.usage" || !isObj(e.data) || typeof e.data.worker_id !== "string") continue;
    const d = e.data;
    let wave = Number.isInteger(e.wave) ? e.wave : null;
    if (wave === null) wave = [...rows.values()].filter((r) => r.worker_id === d.worker_id).at(-1)?.wave ?? null;
    const r = row(wave, d.worker_id);
    r.transcripts++;
    r.role ??= d.role ?? null; r.kind ??= d.kind ?? null;
    if (typeof d.provider === "string") r.provider = d.provider;
    const aid = strId(d.attempt_id, e.refs?.attempt_id);
    if (aid) { r.attempt_id ??= aid; r._attempts.add(aid); }
    const sid = strId(d.session_id, e.refs?.session_id);
    if (sid) r.session_id ??= sid;
    if (!r.model && typeof d.model === "string") r.model = d.model;
    r.turn1_context_tokens ??= isNum(d.turn1_context_tokens) ? d.turn1_context_tokens : null;
    r.post_brief_context_tokens ??= isNum(d.post_brief_context_tokens) ? d.post_brief_context_tokens : null;
    if (isNum(d.peak_context_tokens)) r.peak_context_tokens = Math.max(r.peak_context_tokens ?? 0, d.peak_context_tokens);
    for (const k of Object.keys(r.totals)) r.totals[k] = add(r.totals[k], d.totals?.[k]);
    if (r.compiled_tokens === null && isNum(d.compiled_initial_tokens)) r.compiled_tokens = d.compiled_initial_tokens;
  }
  const list = [...rows.values()].map(({ _attempts, ...r }) => {
    const t = r.totals, parts = [t.input, t.cache_read, t.cache_creation, t.output].filter(isNum);
    const total = parts.length ? parts.reduce((s, x) => s + x, 0) : null;
    const denominator = isNum(t.input) && isNum(t.cache_read) ? t.input + t.cache_read + (t.cache_creation ?? 0) : 0;
    return { ...r, attempts: _attempts.size, total_tokens: total, cache_hit: denominator ? Number((t.cache_read / denominator).toFixed(4)) : null,
      cost_usd: isNum(t.cost_usd) ? Number(t.cost_usd.toFixed(4)) : null };
  }).sort((x, y) => (x.wave ?? Infinity) - (y.wave ?? Infinity) || byStr(x.worker_id, y.worker_id));
  return { rows: list, compiledSource };
}

function groupByProvider(items, countKey, tokenKey) {
  const groups = new Map();
  for (const item of items) {
    const p = typeof item.provider === "string" && item.provider ? item.provider : "unknown";
    if (!groups.has(p)) groups.set(p, []);
    groups.get(p).push(item);
  }
  const by_provider = {};
  for (const p of [...groups.keys()].sort(byStr)) {
    const list = groups.get(p);
    const wt = list.filter((x) => isNum(x[tokenKey])), wc = list.filter((x) => isNum(x.cost_usd));
    by_provider[p] = {
      [countKey]: list.length,
      matched: list.filter((x) => isNum(x[tokenKey]) && isNum(x.cost_usd)).length,
      partial: list.filter((x) => isNum(x[tokenKey]) && !isNum(x.cost_usd)).length,
      missing: list.filter((x) => !isNum(x[tokenKey])).length,
      tokens: wt.length ? wt.reduce((t, x) => t + x[tokenKey], 0) : null,
      cost_usd: wc.length ? Number(wc.reduce((t, x) => t + x.cost_usd, 0).toFixed(4)) : null,
    };
  }
  return by_provider;
}

// Token and cost totals over the workers that reported them, always with their coverage: a sum over 3 of 4 workers is
// never shown as the PROJ total. Codex rollouts report no cost: such a worker's cost is unavailable, never 0.
function workerTotals(workers) {
  const withTokens = workers.filter((w) => isNum(w.total_tokens)), withCost = workers.filter((w) => isNum(w.cost_usd));
  const dup = workers.filter((w) => isNum(w.preamble_duplicated_tokens) && w.preamble_duplicated_tokens > 0);
  return {
    workers: workers.length,
    tokens: { total: withTokens.length ? withTokens.reduce((t, w) => t + w.total_tokens, 0) : null, workers_reporting: withTokens.length },
    cost_usd: { total: withCost.length ? Number(withCost.reduce((t, w) => t + w.cost_usd, 0).toFixed(4)) : null, workers_reporting: withCost.length,
      codex_unavailable: workers.filter((w) => w.provider === "codex" && !isNum(w.cost_usd)).length },
    by_provider: groupByProvider(workers, "workers", "total_tokens"),
    duplicated_preamble: {
      workers_with_agent_file: dup.length,
      tokens_per_worker_max: dup.length ? Math.max(...dup.map((w) => w.preamble_duplicated_tokens)) : 0,
      total_tokens: dup.reduce((t, w) => t + w.preamble_duplicated_tokens, 0),
    },
  };
}

// Reconcile runner lane usage and worker transcript usage as separate scopes (never summed together).
function usageScope(state, events, wt) {
  const stateLanes = Array.isArray(state.lanes) ? state.lanes.filter(isObj) : [];
  const lanes = stateLanes.length
    ? stateLanes
    : events.filter((e) => e.type === "lane.completed" && isObj(e.data)).map((e) => {
        const d = e.data;
        const provider = d.provider ?? (typeof d.lane === "string" && d.lane.includes(":") ? d.lane.split(":")[0] : null)
          ?? (typeof e.actor?.provider === "string" && e.actor.provider !== "local" ? e.actor.provider : null);
        return { ...d, provider };
      });
  const lt = lanes.filter((l) => isNum(l.tokens)), lc = lanes.filter((l) => isNum(l.cost_usd));
  return {
    reconciliation: "separate_scopes_not_summed",
    lanes: {
      total: lanes.length, tokens_reporting: lt.length, cost_reporting: lc.length,
      tokens: lt.length ? lt.reduce((t, l) => t + l.tokens, 0) : null,
      cost_usd: lc.length ? Number(lc.reduce((t, l) => t + l.cost_usd, 0).toFixed(4)) : null,
      by_provider: groupByProvider(lanes, "lanes", "tokens"),
    },
    workers: {
      total: wt.workers, tokens_reporting: wt.tokens.workers_reporting, cost_reporting: wt.cost_usd.workers_reporting,
      tokens: wt.tokens.total, cost_usd: wt.cost_usd.total, by_provider: wt.by_provider,
    },
  };
}

function loopRows(events) {
  return events.filter((e) => e.type === "loop.closed" && isObj(e.data) && LOOP_KINDS.includes(e.data.kind)).map((e, i) => {
    const d = e.data, n = (k) => (isNum(d[k]) ? d[k] : 0);
    return { kind: d.kind, wave: Number.isInteger(e.wave) ? e.wave : null, phase: e.phase ?? null, cap: n("cap"), iterations_used: n("iterations_used"),
      start_reason: typeof d.start_reason === "string" ? d.start_reason : null,
      end_reason: typeof d.end_reason === "string" ? d.end_reason : null,
      round_ids: Array.isArray(d.round_ids) ? d.round_ids.filter((x) => typeof x === "string") : [],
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
function gateRounds(events, mergedRounds) {
  const lockWaits = events.filter((e) => e.type === "gate.friction" && isObj(e.data) && e.data.kind === "lock_wait");
  return mergedRounds.filter((m) => m.source === "event" || isObj(m.raw.stages)).map((m) => {
    const r = m.raw;
    const failed = Array.isArray(r.acs?.failed) ? r.acs.failed : [];
    const blocked = Array.isArray(r.acs?.blocked_external) ? r.acs.blocked_external : [];
    const passed = Array.isArray(r.acs?.passed) ? r.acs.passed : null;
    const untested = Array.isArray(r.acs?.untested) ? r.acs.untested : null;
    const matchIds = new Set([m.round_id, m.span_id].filter((x) => typeof x === "string" && x));
    const linkedLockMs = matchIds.size
      ? lockWaits.filter((e) => matchIds.has(e.data.round_id) || matchIds.has(e.refs?.round_id) || matchIds.has(e.parent_span_id))
          .reduce((t, e) => t + (isNum(e.data.wait_ms) ? e.data.wait_ms : 0), 0)
      : 0;
    const waits_s = (isNum(r.friction?.auth_pacing_sleep_s) ? r.friction.auth_pacing_sleep_s : 0)
      + (isNum(r.friction?.rate_limit_backoff_s) ? r.friction.rate_limit_backoff_s : 0)
      + Math.round(linkedLockMs / 1000);
    return {
      wave: m.wave, round: m.round, round_id: m.round_id, mode: r.mode ?? null, outcome: r.outcome ?? null, duration_seconds: m.duration_seconds, source: m.source,
      stages: Object.fromEntries(TOP_STAGES.map(([k]) => [k, isNum(r.stages?.[k]) ? r.stages[k] : null])),
      nested_stages: Object.fromEntries(NESTED_STAGES.map(([k]) => [k, isNum(r.stages?.[k]) ? r.stages[k] : null])),
      waits_s,
      acs: { run: countOf(r.acs?.run), reused: countOf(r.acs?.reused), red: [...failed, ...blocked], failed, blocked_external: blocked, passed, untested },
      static_checks: { run: countOf(r.static_checks?.run), reused: countOf(r.static_checks?.reused) },
      regressions: isObj(r.regressions) ? { run: countOf(r.regressions.run), same: countOf(r.regressions.reused_same_code), cross: countOf(r.regressions.reused_cross_wave) } : null,
      coderabbit: isObj(r.coderabbit) && r.coderabbit.enabled === true ? r.coderabbit : null,
      friction: isObj(r.friction) ? r.friction : null,
    };
  });
}

// Quality Gate streams: quality.run events; without any, the timed quality-<key>.json records (one run each).
function qualityRuns(base, events) {
  const runs = events.filter((e) => e.type === "quality.run" && isObj(e.data) && typeof e.data.stream === "string")
    .map((e) => ({ ...e.data, key: String(e.data.key || e.data.stream), status: e.status, source: "event" }));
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
        duration_seconds: r.duration_seconds, mutants: r.mutants, survivors: r.survivors, open_issues: Array.isArray(r.open) ? r.open.length : undefined, source: "file" }];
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

// Case by case, no counts or rankings: each finding that carries attribution, and each recovery stage's root cause.
function attributionCases(list, events) {
  return {
    findings: list.filter((f) => ATTRIBUTION.some((k) => f[k] !== null)),
    recoveries: events.filter((e) => e.type === "recovery.stage" && isObj(e.data) && typeof e.data.root_cause === "string").map((e) => ({
      wave: Number.isInteger(e.wave) ? e.wave : null, stage: isNum(e.data.stage) ? e.data.stage : null, trigger: typeof e.data.trigger === "string" ? e.data.trigger : null,
      root_cause: e.data.root_cause, failed: Array.isArray(e.data.failed) ? e.data.failed.map(String) : [], resolved: typeof e.data.resolved === "boolean" ? e.data.resolved : null })),
  };
}

function telemetry(base, state, events, findings, mergedRounds, verdicts) {
  const { rows: workers, compiledSource } = workerRows(base, events);
  const loops = loopRows(events);
  const rounds = gateRounds(events, mergedRounds);
  const runs = qualityRuns(base, events);
  const friction = frictionItems(events, rounds);
  const attributed = attributedFindings(findings, events);
  const cases = attributionCases(attributed, events);
  const hasAttribution = cases.findings.length > 0 || cases.recoveries.length > 0;
  const recoveries = events.filter((e) => e.type === "recovery.stage" && isObj(e.data));
  // A story's first-pass verdict (story_verdict): "blocked" on blocked_external/escalated, "fail" on failed/recovery/replaced,
  // "pass" when explicit script evidence proves pass (or legacy wave verdict had it green), "untested" otherwise; null without
  // round evidence for the wave. first_pass is true for pass, false for fail/blocked, null otherwise.
  const recoveryIds = recoveries.flatMap((e) => (Array.isArray(e.data.failed) ? e.data.failed : []));
  const names = (story, ids) => ids.some((id) => id === story || String(id).startsWith(`${story}-AC-`));
  for (const w of workers) {
    const v = verdicts.get(w.wave);
    if (v === undefined) w.story_verdict = null;
    else if (names(w.story_id, v.blocked) || w.outcome === "escalated") w.story_verdict = "blocked";
    else if (names(w.story_id, v.failed) || names(w.story_id, recoveryIds) || w.replaced || w.outcome === "failed") w.story_verdict = "fail";
    else if (v.explicit) w.story_verdict = names(w.story_id, v.passed ?? []) && !names(w.story_id, v.untested ?? []) ? "pass" : "untested";
    else w.story_verdict = !w.started && !w.local_fallback && !names(w.story_id, v.results) ? "untested" : "pass";
    w.first_pass = w.story_verdict === "pass" ? true : ["fail", "blocked"].includes(w.story_verdict) ? false : null;
  }
  const wt = workerTotals(workers);
  return {
    events: events.length,
    workers, loops, rounds,
    has: { workers: workers.length > 0, loops: loops.length > 0, gate: rounds.length > 0 || runs.length > 0 || friction.length > 0, attribution: hasAttribution },
    // Where each section's records came from: the event log, or the evidence files when the log has none.
    record_sources: { workers: compiledSource, quality: runs.length ? (runs[0].source === "file" ? "evidence_files" : "events") : null },
    worker_totals: wt,
    usage_scope: usageScope(state, events, wt),
    quality: qualityStreams(runs),
    frictionSummary: frictionSummary(friction),
    attribution: hasAttribution ? cases : null,
  };
}

// ---- formatting ---------------------------------------------------------------------
const dur = (t) => {
  if (!isNum(t)) return "n/a";
  const sign = t < 0 ? "-" : "";
  const m = Math.round(Math.abs(t) / 60000);
  if (!m) return "0m";
  const d = Math.floor(m / 1440), h = Math.floor((m % 1440) / 60);
  return sign + [d && `${d}d`, (d || h) && `${h}h`, `${m % 60}m`].filter(Boolean).join(" ");
};
// Gate command durations are recorded in whole seconds ("45s", "13m02s"), the same format the gate prints.
const secs = (t) => {
  if (!isNum(t)) return "n/a";
  const sign = t < 0 ? "-" : "", r = Math.round(Math.abs(t));
  return sign + (r < 60 ? `${r}s` : `${Math.floor(r / 60)}m${String(r % 60).padStart(2, "0")}s`);
};
const stamp = (t) => (!isNum(t) ? "—" : new Date(t).toISOString().slice(0, 16).replace("T", " "));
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
      phase: r.phase, started: isNum(r.started) ? new Date(r.started).toISOString() : null, wall_ms: r.wall, running_ms: r.running, blocked_ms: r.blocked, idle_ms: r.idle,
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
    record_sources: t.record_sources,
    workers: t.has.workers ? t.workers.map(({ totals, sources, ...w }) => ({ ...w, ...totals, cost_usd: w.cost_usd, sources })) : null,
    worker_totals: t.has.workers ? t.worker_totals : null,
    usage_scope: t.has.workers || t.usage_scope.lanes.total > 0 ? t.usage_scope : null,
    loops: t.has.loops ? t.loops : null,
    gate: t.has.gate ? {
      rounds: t.rounds.map(({ friction, ...r }) => r),
      reuse: reuseSummary(t.rounds), coderabbit: coderabbitSummary(t.rounds),
      quality: t.quality, friction: t.frictionSummary,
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

const VERDICT = { pass: "yes", fail: "no", blocked: "blocked", untested: "untested" };
const costCell = (w) => (isNum(w.cost_usd) ? usd(w.cost_usd) : w.provider === "codex" ? "unavailable (Codex)" : "–");

function workerSection(t) {
  const out = ["", "## Worker Initial Load & Token Usage", "",
    "| Wave | Worker | Role | Tier | Model | Compiled load (top source) | Initial load T1 → post-brief | Peak context | Total tokens | Cache hit | Turns | Cost | First pass |",
    "|---|---|---|---|---|---|---|---|---|---|---|---|---|"];
  for (const w of t.workers) {
    const load = isNum(w.compiled_tokens) ? `${num(w.compiled_tokens)}${w.top_source ? ` (${w.top_source} ${num(w.top_source_tokens)})` : ""}` : "–";
    const initial = w.turn1_context_tokens === null && w.post_brief_context_tokens === null ? "–" : `${num(w.turn1_context_tokens)} → ${num(w.post_brief_context_tokens)}`;
    out.push(`| ${w.wave ?? "–"} | ${cell(w.worker_id)} | ${cell(w.role ?? "–")} | ${w.tier ?? "–"} | ${cell(w.model ?? "–")} | ${cell(load)} | ${initial} | ${num(w.peak_context_tokens)} | ${num(w.total_tokens)} | ${ratio(w.cache_hit)} | ${num(w.totals.turns)} | ${costCell(w)} | ${VERDICT[w.story_verdict] ?? "–"} |`);
  }
  const wt = t.worker_totals, of = (n) => `${n} of ${wt.workers} worker${wt.workers === 1 ? "" : "s"}`;
  out.push("", `- Totals (only the workers that reported them): tokens ${num(wt.tokens.total)} (${of(wt.tokens.workers_reporting)} with usage); cost ${usd(wt.cost_usd.total)} (${of(wt.cost_usd.workers_reporting)} with a cost${wt.cost_usd.codex_unavailable ? `; unavailable for ${wt.cost_usd.codex_unavailable} Codex worker${wt.cost_usd.codex_unavailable === 1 ? "" : "s"}, Codex reports no cost` : ""})`);
  const cov = Object.entries(wt.by_provider).map(([p, s]) => `${p}: ${s.matched} matched, ${s.partial} partial${p === "codex" && s.partial ? " (cost unavailable)" : ""}, ${s.missing} missing`);
  if (cov.length) out.push(`- Coverage by provider: ${cov.join("; ")}`);
  if (wt.duplicated_preamble.workers_with_agent_file > 0) {
    const dp = wt.duplicated_preamble;
    out.push(`- Duplicated Claude preamble: ${dp.workers_with_agent_file} worker${dp.workers_with_agent_file === 1 ? "" : "s"} with agent file (${num(dp.total_tokens)} tokens repeated across compiled briefs; Claude only)`);
  }
  if (t.usage_scope.lanes.total > 0) {
    const ls = t.usage_scope.lanes, ws = t.usage_scope.workers;
    const lanesSummary = `${ls.total} lane${ls.total === 1 ? "" : "s"}, ${num(ls.tokens)} tokens (${ls.tokens_reporting}/${ls.total}), ${usd(ls.cost_usd)} (${ls.cost_reporting}/${ls.total})`;
    const workersSummary = `${ws.total} worker${ws.total === 1 ? "" : "s"}, ${num(ws.tokens)} tokens (${ws.tokens_reporting}/${ws.total}), ${usd(ws.cost_usd)} (${ws.cost_reporting}/${ws.total})`;
    out.push(`- Scope reconciliation: runner lanes (${lanesSummary}) and worker transcripts (${workersSummary}) measure separate scopes and are not summed together.`);
  }
  if (t.record_sources.workers === "evidence_files") out.push("", "_Compiled load from evidence files (5_progress/context-load.json, latest records per wave): no context.compiled events._");
  out.push("", "_Compiled = the worker file (role context + story, ~4 chars/token); T1 = the first turn (harness overhead), post-brief = the turn after the brief was read (the real initial load); First pass = yes when the story's ACs passed in its wave's first gate verdict, no on failed/recovery/replaced, blocked on blocked_external/escalated, untested when script evidence did not prove pass; – = not reported._");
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
      const outcome = `${l.outcome ?? "?"}${l.end_reason ? ` (${cell(l.end_reason)})` : ""}${l.cap_hit ? ", cap hit" : ""}`;
      out.push(`| ${kind} | ${l.wave ?? "—"} | ${l.iterations_used}/${l.cap || "–"} | ${conv} | ${l.fixed}${l.false_positive ? ` (+${l.false_positive} false-positive)` : ""} | ${l.deferred} | ${l.carried_forward} | ${l.blocked_external} | ${l.escalated} | ${outcome} |`);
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
    const cols = TOP_STAGES.filter(([k]) => t.rounds.some((r) => r.stages[k] !== null));
    const tail = (cells) => (cells.length ? ` ${cells.join(" | ")} |` : "");
    out.push("", `| Wave | Round | Mode | Outcome | Total |${tail(cols.map(([, l]) => l))}`, `|---|---|---|---|---|${cols.map(() => "---|").join("")}`);
    for (const r of t.rounds) out.push(`| ${r.wave ?? "–"} | ${r.round ?? "–"} | ${r.mode ?? "–"} | ${r.outcome ?? "–"} | ${secsOr(r.duration_seconds)} |${tail(cols.map(([k]) => secsOr(r.stages[k])))}`);
    const total = (k) => t.rounds.reduce((s, r) => s + (r.stages[k] ?? 0), 0);
    out.push(`| all | ${t.rounds.length} | | | ${secs(t.rounds.reduce((s, r) => s + (r.duration_seconds ?? 0), 0))} |${tail(cols.map(([k]) => secs(total(k))))}`);
    const nestedLines = t.rounds.flatMap((r) => {
      const byParent = new Map();
      for (const [k, label, parent] of NESTED_STAGES) {
        if (r.nested_stages[k] === null) continue;
        if (!byParent.has(parent)) byParent.set(parent, []);
        byParent.get(parent).push(`${label} ${secs(r.nested_stages[k])}`);
      }
      if (!byParent.size) return [];
      const parts = [...byParent.entries()].map(([parent, items]) => `${items.join(" + ")} (in ${parent})`);
      return [`  - wave ${r.wave ?? "–"} round ${r.round ?? "–"}: ${parts.join(", ")}`];
    });
    if (nestedLines.length) out.push("", "- Nested work (measured inside a stage above, not additive):", ...nestedLines);
    const fileRounds = t.rounds.filter((r) => r.source === "file");
    if (fileRounds.length) {
      const waves = [...new Set(fileRounds.map((r) => r.wave))];
      out.push("", `_From evidence files (ralph-wave-N.json .rounds), no gate.round event: ${waves.map((w) => `wave ${w ?? "–"} round${fileRounds.filter((r) => r.wave === w).length === 1 ? "" : "s"} ${fileRounds.filter((r) => r.wave === w).map((r) => r.round ?? "–").join(", ")}`).join("; ")} (with their friction)._`);
    }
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
    if (t.record_sources.quality === "evidence_files") out.push("", "_Quality streams from evidence files (5_progress/quality-*.json, latest records: one run per stream, earlier runs not kept): no quality.run events._");
  }
  const f = t.frictionSummary, lines = [], waits = [];
  if (f.timeout_headroom.count) { const w = f.timeout_headroom.worst; lines.push(`- Timeout headroom warnings: ${f.timeout_headroom.count} (worst ${cell(w.label ?? "?")} ${secsOr(w.seconds)} of ${secsOr(w.timeout_s)}, ${w.pct ?? "?"}%)`); }
  if (f.lock_wait.count) waits.push(`  - Lock waits: ${f.lock_wait.count}, ${secs(f.lock_wait.wait_s)} in total (longest ${secs(f.lock_wait.max_wait_s)} on ${cell(f.lock_wait.max_lock ?? "?")}; ${f.lock_wait.timed_out} timed out)`);
  if (f.rate_limit.count) waits.push(`  - Rate limits: ${f.rate_limit.retries} ${f.rate_limit.retries === 1 ? "retry" : "retries"}, ${secs(f.rate_limit.backoff_s)} backoff`);
  if (f.auth_pacing.count) waits.push(`  - Auth pacing: ${secs(f.auth_pacing.sleep_s)} slept`);
  for (const o of f.other) waits.push(`  - ${o.kind}: ${o.count}, ${secs(o.wait_s)} waited`);
  if (waits.length) lines.push("- Waits (included inside stage wall time, not additive):", ...waits);
  out.push("", ...(lines.length ? lines : ["- Friction: none recorded"]));
  return out;
}

function attributionSection(t) {
  const s = t.attribution, out = ["", "## Root-Cause & Attribution"];
  if (s.findings.length) {
    out.push("", "| Finding | Severity | Source | Status | Story | Root cause | Axis | Author |", "|---|---|---|---|---|---|---|---|");
    for (const f of s.findings) {
      const author = [f.author_role, f.author_model].filter(Boolean).join(" · ") || "–";
      out.push(`| ${cell(f.id)} | ${f.severity ?? "–"} | ${f.source ?? "–"} | ${f.status ?? "–"} | ${cell(f.story_id ?? "–")} | ${cell(f.root_cause_phase ?? "–")} | ${cell(f.review_axis ?? "–")} | ${cell(author)} |`);
    }
  }
  if (s.recoveries.length) {
    out.push("", "- Outer Ralph recovery root causes:");
    for (const r of s.recoveries) out.push(`  - wave ${r.wave ?? "–"}${r.stage === null ? "" : ` stage ${r.stage}`}: ${cell(r.root_cause)}${r.trigger ? ` (${cell(r.trigger)}${r.failed.length ? `: ${r.failed.map(cell).join(", ")}` : ""})` : ""}${r.resolved === null ? "" : r.resolved ? ", resolved" : ", not resolved"}`);
  }
  out.push("", "_Only findings that carry attribution, one by one; the ledgers stay the record._");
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

// ---- --all --format json: one row per PROJ ---------------------------------------------------
// Partial sums always carry their coverage (how many lanes / workers reported them), never a bare total.
function projectRow(a) {
  const m = model(a), c = m.counter_metrics, t = a.tele, wt = t.worker_totals;
  return {
    proj: a.state.proj, theme: a.state.theme, status: m.status, wall_ms: a.totals.wall, running_ms: a.totals.running, blocked_ms: a.totals.blocked, idle_ms: a.totals.idle,
    review_rounds: a.reviews.length, stories: a.stories, qa_findings: a.qa, qa_findings_per_story: c.qa_findings_per_story,
    rework_commits_after_cp1: c.rework_commits_after_cp1, first_pass_yield: a.fpy.rate, ci_red: a.ci.recorded ? a.ci.red : null, stops: a.stops.length,
    lane_tokens: { total: a.laneWithTokens ? m.tokens.total : null, lanes_reporting: a.laneWithTokens, lanes: a.laneTotal },
    events: t.events, telemetry: hasTelemetry(t), workers: wt.workers,
    worker_tokens: { total: wt.tokens.total, workers_reporting: wt.tokens.workers_reporting },
    worker_cost_usd: { total: wt.cost_usd.total, workers_reporting: wt.cost_usd.workers_reporting, codex_unavailable: wt.cost_usd.codex_unavailable },
    loops_closed: t.loops.length,
  };
}

// Machine output: keys sorted at every level, so the same data prints the same bytes.
const sortKeys = (v) => (Array.isArray(v) ? v.map(sortKeys) : isObj(v) ? Object.fromEntries(Object.keys(v).sort(byStr).map((k) => [k, sortKeys(v[k])])) : v);

// ---- main ------------------------------------------------------------------------------
if (all) {
  const specs = positional[0] ?? projectsRoot();
  if (!existsSync(specs)) { console.error(`timeline.mjs: ${specs} missing`); process.exit(2); }
  let names = readdirSync(specs).filter((n) => /^PROJ-\d+-/.test(n) && existsSync(join(specs, n, "state.json")))
    .sort((x, y) => Number(x.split("-")[1]) - Number(y.split("-")[1]) || byStr(x, y));
  if (last !== null) names = names.slice(-last);
  const entries = names.map((n) => ({ name: n, a: analyze(join(specs, n)) }));
  if (legacyJson) console.log(JSON.stringify(entries.map(({ a }) => model(a)), null, 2));
  else if (format === "md") console.log(overview(entries));
  else console.log(JSON.stringify(sortKeys({ projects: entries.map(({ a }) => projectRow(a)) }), null, 2));
} else {
  const base = projDir(positional[0], positional[1]);
  if (!existsSync(join(base, "state.json"))) { console.error(`timeline.mjs: ${base}/state.json missing`); process.exit(2); }
  const a = analyze(base);
  console.log(json ? JSON.stringify(model(a), null, 2) : detail(a));
}
