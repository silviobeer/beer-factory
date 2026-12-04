#!/usr/bin/env node
// timeline.mjs — read-only efficiency report: where a PROJ run spent its time, how many review
// rounds each phase needed, and the counter-metrics that keep speed honest. Writes nothing.
// Sources: state.json (history, cross_review, lanes, stops, waves, pr), the PROJ branch's commits,
// the aggregated findings ledgers and the wave gate's ralph-wave-N.json evidence.
//
//   timeline.mjs <proj-x> <theme> [--json] [--now <iso>]   one run in detail
//   timeline.mjs --all [projects-dir] [--json] [--now <iso>]  one row per PROJ under projects-dir (default: the projects folder)
//
// Per phase: wall time split into running / blocked / idle (idle = waiting for a human or the next
// phase), cross-review rounds with findings_added per round, commits, lanes and tokens, stops.
// Counter-metrics: findings by source (QA first), finding lifecycle (time to fix, reopens), rework
// commits after CP1 approval, first-pass yield per wave, CI cycles, human attention events and the
// reason of every stop. Anything the run never recorded is shown as such ("not recorded", "n/a"),
// never estimated. --now fixes the end of open intervals (reproducible output).
// Exit: 0 ok · 2 state.json / specs dir missing · 64 usage
import { readFileSync, existsSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { execFileSync } from "node:child_process";
import { readFindings } from "./findings-store.mjs";
import { projectsRoot, projDir } from "./projects-root.mjs";

const PHASES = ["CP1", "P0", "P5", "P6", "P7", "P8"];
const usage = () => {
  console.error("Usage: timeline.mjs <proj-x> <theme> [--json] [--now <iso>]\n       timeline.mjs --all [projects-dir] [--json] [--now <iso>]");
  process.exit(64);
};

const argv = process.argv.slice(2);
const json = argv.includes("--json");
const all = argv.includes("--all");
const nowIdx = argv.indexOf("--now");
const nowArg = nowIdx >= 0 ? argv[nowIdx + 1] : null;
if (nowIdx >= 0 && (!nowArg || Number.isNaN(Date.parse(nowArg)))) usage();
const positional = argv.filter((a, i) => !a.startsWith("--") && !(nowIdx >= 0 && i === nowIdx + 1));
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

  return {
    state, rows, totals, reviews, stops, commits, cp1, rework, bySource, lifecycle, stories, qa, fpy, gateCommands, outerRalph: outerRalphSummary(outerRalph), ci, attention,
    degraded: reviews.filter((r) => r.degraded_fallback).length,
    laneTotal: (state.lanes ?? []).length, laneWithTokens: (state.lanes ?? []).filter((l) => typeof l.tokens === "number").length,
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
  };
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

// ---- main ------------------------------------------------------------------------------
if (all) {
  const specs = positional[0] ?? projectsRoot();
  if (!existsSync(specs)) { console.error(`timeline.mjs: ${specs} missing`); process.exit(2); }
  const entries = readdirSync(specs).filter((n) => /^PROJ-\d+-/.test(n) && existsSync(join(specs, n, "state.json")))
    .sort((x, y) => Number(x.split("-")[1]) - Number(y.split("-")[1]))
    .map((n) => ({ name: n, a: analyze(join(specs, n)) }));
  console.log(json ? JSON.stringify(entries.map(({ a }) => model(a)), null, 2) : overview(entries));
} else {
  const base = projDir(positional[0], positional[1]);
  if (!existsSync(join(base, "state.json"))) { console.error(`timeline.mjs: ${base}/state.json missing`); process.exit(2); }
  const a = analyze(base);
  console.log(json ? JSON.stringify(model(a), null, 2) : detail(a));
}
