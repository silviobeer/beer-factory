#!/usr/bin/env node
// log.mjs — the SOLE write path to <projects>/PROJ-<X>-<theme>/logs/events.jsonl (<projects>: factory projects).
//
// The PROJ's append-only telemetry stream across Steps 0a to 8. One JSON object per line, the envelope and the
// per-type rules of runner/schemas/events.schema.json (mirrored below; plain node, no dependencies). state.json and
// the findings ledgers stay the records: this stream only observes them and is never gate evidence (logs/ is excluded
// from every code fingerprint and clean-worktree check).
//
// Usage (factory log …):
//   log.mjs emit     <proj-x> <theme> <type> [envelope flags] [--data JSON]
//   log.mjs worker   <proj-x> <theme> <start|end|replaced|local-fallback> --wave N --id <US|Finding> --role <role>
//                    [--kind story|fix|diagnosis|review] [--tier standard|strong] [--model M] [--mode parallel|sequential]
//                    [--outcome ok|failed|escalated] [--files-owned N] [--files-touched N]
//                    [--inner-found N --inner-fixed N --inner-unresolved N] [--reason TEXT] [envelope flags]
//   log.mjs recovery <proj-x> <theme> --wave N --stage 1|2|3|4 --trigger <kind> --failed <csv> [--same-failure]
//                    [--root-cause <tag>] [--resolved true|false] [--commits <csv>] [envelope flags]
//   log.mjs loop     <proj-x> <theme> close --kind <loop_kind> --cap N --iterations N --outcome <outcome>
//                    [--convergence 5,3,1,0] [--entered-blocking N] [--entered-advisory N] [--fixed N] [--false-positive N]
//                    [--deferred N] [--carried-forward N] [--blocked-external N] [--escalated N] [--reopened N]
//                    [--leftover-json JSON] [envelope flags]
//   log.mjs loop     <proj-x> <theme> iteration --kind <loop_kind> --iteration N [--blocking N] [--advisory N] [envelope flags]
//   log.mjs query    <proj-x> <theme> [--type T[,T…]] [--wave N] [--phase P] [--step S] [--status S] [--since ISO] [--json]
//   log.mjs path     <proj-x> <theme>                 prints the PROJ's events file (absolute; see "where the stream lives")
//   log.mjs absorb   <proj-x> <theme> --from <file>   appends, under the log lock, every valid event line of <file> whose
//                    id the log lacks, unchanged; prints the count. Idempotent. `factory worktree cleanup` absorbs a
//                    worktree-local log before it removes the worktree. Fails normally (1, usage 64), FACTORY_LOG=off too.
//   envelope flags: [--step S] [--phase P] [--wave N] [--status S] [--duration-ms MS] [--span ID] [--parent ID]
//                   [--run-id ID] [--actor JSON] [--refs JSON] [--echo]   (--echo prints the written line)
//   log.mjs collect-usage <proj-x> <theme> [--wave N] [--provider auto|claude|codex] [--claude-dir DIR] [--codex-dir DIR]
//                    [--worktree PATH] [--run-id ID] [--echo]
//     Real per-worker API usage (Initial Load level 2) from the provider transcripts, no hooks: Claude subagent
//     transcripts (<claude-dir, default ${CLAUDE_CONFIG_DIR:-~/.claude}/projects>/<encoded worktree>/**/subagents/agent-*.jsonl)
//     and Codex rollouts (<codex-dir, default ${CODEX_HOME:-~/.codex}/sessions>/YYYY/MM/DD/rollout-*.jsonl whose cwd is the
//     worktree). One worker.usage event per transcript matched to a worker, deduplicated on refs.transcript_id; details at
//     collectUsage() below. Nothing to collect is a clean no-op (exit 0).
//
// Writing is non-blocking: any failure (bad input, missing PROJ folder, lock timeout, disk error) prints a warning on
// stderr and exits 0, so telemetry can never stop a gate. FACTORY_LOG_STRICT=1 turns every failure into exit 1
// (usage errors: 64). FACTORY_LOG=off makes every write a no-op. query, path and absorb fail normally (1, usage 64).
//
// Auto-filled when not given: phase from state.json; step from the phase (CP1 approved, P0 to P5 -> 5, P6..P8 -> 6..8);
// wave from .waves.current in P5; run_id from FACTORY_RUN_ID.
// Every string is scrubbed before the write: tokens (sk-…, ghp_…, github_pat_…, glpat-…, xox?-…, AKIA…, JWTs,
// Bearer …, key=value secrets, values of secret-named environment variables) become [REDACTED]; the worktree becomes
// <worktree>, the projects folder outside the working directory <projects>, the working directory a relative path, $HOME ~.
// The projects folder is the one projects-root.mjs resolves (FACTORY_PROJECTS_DIR, else specs/ in the working directory).
//
// Where the stream lives: <PROJ folder>/logs/events.jsonl, resolved by eventsFile() in projects-root.mjs. In a PROJ
// worktree of a single-repo layout (the PROJ folder lies inside its state.json's .worktree.path and
// .worktree.control_path exists) that is the control checkout's file, so the log is one file across CP1, P0..P8 and
// after cleanup. state.json (auto-fill, scrubbing) is always the current checkout's.
//
// Concurrency: a lock directory logs/.events.lock (atomic mkdir, as factory findings does; a lock older than 10s is
// stolen by an atomic rename). Under the lock one write(2) of the whole line on an O_APPEND descriptor, then fsync; a
// torn last line from a crashed writer is closed with a newline first, and readers skip lines that do not parse.
//
// In-process API for the other Node helpers (same folder in every layout: import from "./log.mjs"):
//   emitEvent(fields, { strict }) -> event | null      buildEvent(fields) -> event (throws)      validateEvent(event) -> errors[]
//   readEvents(projX, theme, filters) -> events[]      loopClosedData(opts) -> data      scrub(value) -> value
//   collectUsage(projX, theme, options) -> { events, collected, unmatched, running }
//   eventsPath(projX, theme) -> the events file         absorbEvents(projX, theme, file) -> { added, present, skipped }
import { closeSync, existsSync, fstatSync, fsyncSync, lstatSync, mkdirSync, openSync, readdirSync, readFileSync, readSync,
  realpathSync, renameSync, rmdirSync, statSync, writeSync } from "node:fs";
import { basename, dirname, join, resolve, sep } from "node:path";
import { homedir } from "node:os";
import { randomBytes } from "node:crypto";
import { fileURLToPath } from "node:url";
import { eventsFile, projectsRoot } from "./projects-root.mjs";

export const SCHEMA_VERSION = 1;
export const EVENT_TYPES = ["step.changed", "phase.changed", "check.completed", "context.compiled", "worker.lifecycle", "worker.usage",
  "lane.completed", "gate.round", "gate.friction", "recovery.stage", "quality.run", "review.completed", "finding.lifecycle",
  "loop.closed", "loop.iteration"];
export const STATUSES = ["ok", "failed", "blocked", "skipped", "reused", "degraded", "carried_forward", "deferred"];
export const ACTOR_KINDS = ["script", "lead", "worker", "runner", "human"];
export const PROVIDERS = ["claude", "codex", "gemini", "local"];
export const PHASES = ["CP1", "P0", "P5", "P6", "P7", "P8", "done"];
export const LOOP_KINDS = ["cross_review", "inner_ralph", "outer_ralph", "wave_gate", "quality_mutation", "quality_sonar",
  "quality_review_build_lint", "p6_qa_fix", "p8_ci"];
export const LOOP_OUTCOMES = ["first_pass", "resolved", "resolved_with_deferred", "carried_forward", "blocked_external", "escalated"];
export const LEFTOVER_BUCKETS = ["deferred", "carried_forward", "blocked_external", "escalated"];
export const WORKER_EVENTS = ["start", "end", "replaced", "local-fallback"];
const WORKER_KINDS = ["story", "fix", "diagnosis", "review"], TIERS = ["standard", "strong"], MODES = ["parallel", "sequential"];
const WORKER_OUTCOMES = ["ok", "failed", "escalated"], STEP_STATUSES = ["running", "done", "blocked"];
const FINDING_ACTIONS = ["add", "merge", "reopen", "set-status", "record-attempt", "auto-defer", "harvest"];
const SHAPES = ["solved", "improving", "oscillation", "stagnation", "single"];
export const USAGE_PROVIDERS = ["claude", "codex", "gemini"], USAGE_SOURCES = ["claude-transcript", "codex-rollout"];
export const USAGE_MATCHES = ["worker-file", "role-file", "brief"];
export const USAGE_TOTALS = ["input", "cache_read", "cache_creation", "output", "turns", "cost_usd"];
const USAGE_COUNTS = ["turn1_context_tokens", "post_brief_context_tokens", "peak_context_tokens", "compiled_initial_tokens"];
export const USAGE_REQUIRED = ["worker_id", "provider", "source", ...USAGE_COUNTS.slice(0, 2), "brief_delta_tokens", USAGE_COUNTS[2], "totals",
  USAGE_COUNTS[3], "overhead_ratio"];
const LANE_COUNTS = ["tokens", "tokens_in", "tokens_out", "cache_read_tokens", "cache_creation_tokens", "num_turns"];
const ENVELOPE_KEYS = ["v", "id", "ts", "proj", "theme", "run_id", "step", "phase", "wave", "span_id", "parent_span_id", "actor",
  "type", "status", "duration_ms", "data", "refs"];

const LOCK_STALE_MS = 10000;
const MAX_STRING = 16384, MAX_LINE = 256 * 1024;
const RE = {
  id: /^evt_[0-9]+_[0-9a-f]{8}$/, ts: /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?Z$/, proj: /^PROJ-[0-9]+$/,
  theme: /^[A-Za-z0-9][A-Za-z0-9._-]*$/, step: /^[0-8][a-z]?$/, slug: /^[a-z0-9][a-z0-9_.-]*$/, span: /^[A-Za-z0-9_.:-]{1,128}$/,
  phaseStatus: /^(CP1|P0|P5|P6|P7|P8|done):(pending|running|approved|blocked|done)$/,
};

const isObject = v => v !== null && typeof v === "object" && !Array.isArray(v);
const isCount = v => Number.isInteger(v) && v >= 0;
const strictEnv = () => process.env.FACTORY_LOG_STRICT === "1";
const disabled = () => ["0", "off", "false", "no"].includes(String(process.env.FACTORY_LOG ?? "").toLowerCase());

class LogError extends Error {
  constructor(message, code = 1) { super(message); this.code = code; }
}
const usageError = message => new LogError(message, 64);

// --- where the stream lives ---------------------------------------------------------------------------------------
function projX(value) {
  const x = String(value ?? "").replace(/^PROJ-/, "");
  if (!/^[0-9]+$/.test(x)) throw new LogError(`invalid PROJ number '${value}'`);
  return x;
}
function checkTheme(theme) {
  if (typeof theme !== "string" || !RE.theme.test(theme)) throw new LogError(`invalid theme '${theme}'`);
  return theme;
}
const projBase = (x, theme) => join(projectsRoot(), `PROJ-${projX(x)}-${checkTheme(theme)}`);
// The PROJ's events file: the single resolution every writer and reader uses (projects-root.mjs eventsFile).
export const eventsPath = (x, theme) => eventsFile(projBase(x, theme));
// The events file of an existing PROJ folder (a missing folder is a wrong proj/theme, never created here).
function logFile(x, theme, code = 1) {
  const base = projBase(x, theme);
  if (!existsSync(base) || !statSync(base).isDirectory()) throw new LogError(`${base} does not exist — wrong proj/theme?`, code);
  return eventsFile(base);
}

function readState(base) {
  try { return JSON.parse(readFileSync(join(base, "state.json"), "utf8")); } catch { return null; }
}
// state.json keeps the PROJ worktree as .worktree.path (factory worktree); a plain string is accepted as well.
const stateWorktree = state => typeof state?.worktree === "string" ? state.worktree
  : typeof state?.worktree?.path === "string" ? state.worktree.path : undefined;

// --- scrubbing ----------------------------------------------------------------------------------------------------
const SECRET_PATTERNS = [
  [/\bBearer\s+[A-Za-z0-9._~+/=-]{8,}/g, "Bearer [REDACTED]"],
  [/\bsk-[A-Za-z0-9_-]{16,}/g, "[REDACTED]"],
  [/\bgithub_pat_[A-Za-z0-9_]{20,}/g, "[REDACTED]"],
  [/\bgh[pousr]_[A-Za-z0-9]{20,}/g, "[REDACTED]"],
  [/\bglpat-[A-Za-z0-9_-]{20,}/g, "[REDACTED]"],
  [/\bxox[abprs]-[A-Za-z0-9-]{10,}/g, "[REDACTED]"],
  [/\bAKIA[0-9A-Z]{16}\b/g, "[REDACTED]"],
  [/\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/g, "[REDACTED]"],
  [/\b((?:api[_-]?key|access[_-]?key|secret|token|password|passwd|pwd)["']?\s*[=:]\s*["']?)([^\s"',;]{8,})/gi, "$1[REDACTED]"],
];
const escapeRe = s => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

function secretEnvValues() {
  return Object.entries(process.env)
    .filter(([name, value]) => /(TOKEN|SECRET|PASSWORD|PASSWD|API_KEY|ACCESS_KEY|PRIVATE_KEY)/i.test(name) && typeof value === "string"
      && value.length >= 8 && !/^[/~]/.test(value)) // a path in such a variable is not the secret
    .map(([, value]) => value)
    .sort((a, b) => b.length - a.length);
}

// Absolute prefixes, longest first, each with its replacement. A prefix matches only up to a path boundary.
function pathRules({ worktree, projects } = {}) {
  const rules = [];
  const add = (prefix, replace, relative = false) => {
    if (typeof prefix !== "string" || prefix.length < 2 || !prefix.startsWith("/")) return;
    const clean = prefix.replace(/\/+$/, "");
    if (clean.length < 2 || rules.some(rule => rule.prefix === clean)) return;
    rules.push({ prefix: clean, replace, relative });
  };
  const variants = path => { const out = [path]; try { const real = realpathSync(path); if (real !== path) out.push(real); } catch { /* gone */ } return out; };
  const cwd = process.cwd();
  if (worktree) for (const p of variants(resolve(worktree))) if (p !== cwd) add(p, "<worktree>");
  if (projects) for (const p of variants(resolve(projects))) if (!(p + sep).startsWith(cwd + sep)) add(p, "<projects>");
  for (const p of variants(cwd)) add(p, ".", true);
  for (const p of variants(homedir())) add(p, "~");
  rules.sort((a, b) => b.prefix.length - a.prefix.length);
  return rules.map(rule => ({ ...rule, re: new RegExp(`${escapeRe(rule.prefix)}(?=[/\\s"'\`:;,)\\]}]|$)(/)?`, "g") }));
}

function scrubString(text, ctx) {
  let out = text;
  for (const value of ctx.envSecrets) out = out.split(value).join("[REDACTED]");
  for (const [re, replacement] of SECRET_PATTERNS) out = out.replace(re, replacement);
  for (const rule of ctx.paths) {
    out = out.replace(rule.re, (_, slash) => rule.relative ? (slash ? "" : ".") : rule.replace + (slash ?? ""));
  }
  if (out.length > MAX_STRING) out = `${out.slice(0, MAX_STRING)}…[truncated ${out.length - MAX_STRING} chars]`;
  return out;
}

export function scrub(value, options = {}) {
  const ctx = options.ctx ?? { envSecrets: secretEnvValues(), paths: pathRules(options) };
  if (typeof value === "string") return scrubString(value, ctx);
  if (Array.isArray(value)) return value.map(item => scrub(item, { ctx }));
  if (isObject(value)) return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, scrub(item, { ctx })]));
  return value;
}

// --- validation (mirrors runner/schemas/events.schema.json) --------------------------------------------------------
function dataErrors(type, data, errors) {
  const need = (...keys) => { for (const key of keys) if (data[key] === undefined) errors.push(`${type}: data.${key} is required`); };
  const oneOf = (key, values) => { if (data[key] !== undefined && !values.includes(data[key])) errors.push(`${type}: data.${key} '${data[key]}' is not one of ${values.join("|")}`); };
  const slug = key => { if (data[key] !== undefined && (typeof data[key] !== "string" || !RE.slug.test(data[key]))) errors.push(`${type}: data.${key} must be a lower-case slug`); };
  const count = (key, obj = data, label = key) => { if (obj[key] !== undefined && !isCount(obj[key])) errors.push(`${type}: data.${label} must be a whole number >= 0`); };
  const str = key => { if (data[key] !== undefined && (typeof data[key] !== "string" || !data[key])) errors.push(`${type}: data.${key} must be a non-empty string`); };
  const int = key => { if (data[key] !== undefined && !Number.isInteger(data[key])) errors.push(`${type}: data.${key} must be an integer`); };
  const bool = key => { if (data[key] !== undefined && typeof data[key] !== "boolean") errors.push(`${type}: data.${key} must be true or false`); };
  const closed = allowed => { for (const key of Object.keys(data)) if (!allowed.includes(key)) errors.push(`${type}: unknown data field '${key}'`); };
  switch (type) {
    case "step.changed":
      need("step", "status"); oneOf("status", STEP_STATUSES);
      if (data.step !== undefined && (typeof data.step !== "string" || !RE.step.test(data.step))) errors.push(`${type}: data.step must look like 1, 1b, 4`);
      break;
    case "phase.changed":
      need("from", "to");
      for (const key of ["from", "to"]) if (data[key] !== undefined && !RE.phaseStatus.test(String(data[key]))) errors.push(`${type}: data.${key} must be phase:status`);
      break;
    case "check.completed": need("check"); slug("check"); int("exit_code"); break;
    case "context.compiled": break;
    case "worker.lifecycle":
      need("event", "worker_id", "role"); oneOf("event", WORKER_EVENTS); str("worker_id"); slug("role");
      oneOf("kind", WORKER_KINDS); oneOf("tier", TIERS); oneOf("mode", MODES); oneOf("outcome", WORKER_OUTCOMES); str("model");
      count("files_owned"); count("files_touched");
      if (data.inner_ralph !== undefined) {
        if (!isObject(data.inner_ralph)) errors.push(`${type}: data.inner_ralph must be an object`);
        else for (const key of ["found", "fixed", "unresolved"]) {
          if (data.inner_ralph[key] === undefined) errors.push(`${type}: data.inner_ralph.${key} is required`);
          count(key, data.inner_ralph, `inner_ralph.${key}`);
        }
      }
      break;
    case "worker.usage": {
      const nullable = (key, test, what, obj = data, label = key) => {
        if (obj[key] !== undefined && obj[key] !== null && !test(obj[key])) errors.push(`${type}: data.${label} must be ${what} or null`);
      };
      const ratio = v => typeof v === "number" && Number.isFinite(v) && v >= 0;
      need(...USAGE_REQUIRED); closed([...USAGE_REQUIRED, "role", "kind", "matched_by", "model", "started_at", "ended_at"]);
      str("worker_id"); slug("role"); oneOf("kind", WORKER_KINDS); oneOf("provider", USAGE_PROVIDERS); oneOf("source", USAGE_SOURCES);
      oneOf("matched_by", USAGE_MATCHES); str("started_at"); str("ended_at");
      nullable("model", v => typeof v === "string" && v, "a non-empty string");
      for (const key of USAGE_COUNTS) nullable(key, isCount, "a whole number >= 0");
      nullable("brief_delta_tokens", Number.isInteger, "an integer");
      nullable("overhead_ratio", ratio, "a number >= 0");
      if (data.totals !== undefined) {
        if (!isObject(data.totals) || Object.keys(data.totals).some(k => !USAGE_TOTALS.includes(k))) errors.push(`${type}: data.totals must be {${USAGE_TOTALS.join(", ")}}`);
        else for (const key of USAGE_TOTALS) {
          if (data.totals[key] === undefined) errors.push(`${type}: data.totals.${key} is required`);
          nullable(key, key === "cost_usd" ? ratio : isCount, key === "cost_usd" ? "a number >= 0" : "a whole number >= 0", data.totals, `totals.${key}`);
        }
      }
      break;
    }
    case "lane.completed":
      need("lane"); str("lane"); int("exit_code"); oneOf("provider", ["claude", "codex"]); str("role"); str("model"); str("output_file");
      for (const key of LANE_COUNTS) count(key);
      if (data.cost_usd !== undefined && !(typeof data.cost_usd === "number" && data.cost_usd >= 0)) errors.push(`${type}: data.cost_usd must be a number >= 0`);
      break;
    case "gate.round": need("round"); if (data.round !== undefined && !(Number.isInteger(data.round) && data.round >= 1)) errors.push(`${type}: data.round must be an integer >= 1`); break;
    case "gate.friction": need("kind"); slug("kind"); count("wait_ms"); break;
    case "recovery.stage":
      need("stage", "trigger", "failed"); oneOf("stage", [1, 2, 3, 4]); slug("trigger"); slug("root_cause"); bool("same_failure"); bool("resolved");
      if (data.failed !== undefined && !(Array.isArray(data.failed) && data.failed.length && data.failed.every(s => typeof s === "string" && s))) errors.push(`${type}: data.failed must be a non-empty list of ids`);
      if (data.commits !== undefined && !(Array.isArray(data.commits) && data.commits.every(s => typeof s === "string" && s))) errors.push(`${type}: data.commits must be a list of commit ids`);
      break;
    case "quality.run":
      need("stream"); slug("stream"); int("exit_code"); bool("reused");
      if (data.attempt !== undefined && !(Number.isInteger(data.attempt) && data.attempt >= 1)) errors.push(`${type}: data.attempt must be an integer >= 1`);
      break;
    case "review.completed": need("mode"); slug("mode"); count("findings_added"); break;
    case "finding.lifecycle": need("action"); oneOf("action", FINDING_ACTIONS); break;
    case "loop.iteration":
      need("kind", "iteration"); oneOf("kind", LOOP_KINDS); count("blocking"); count("advisory");
      if (data.iteration !== undefined && !(Number.isInteger(data.iteration) && data.iteration >= 1)) errors.push(`${type}: data.iteration must be an integer >= 1`);
      closed(["kind", "iteration", "blocking", "advisory"]);
      break;
    case "loop.closed": {
      const required = ["kind", "cap", "iterations_used", "outcome", "first_pass", "cap_hit", "convergence", "entered", "resolved",
        "reopened_in_loop", ...LEFTOVER_BUCKETS, "leftover_items"];
      need(...required); closed([...required, "convergence_shape"]);
      oneOf("kind", LOOP_KINDS); oneOf("outcome", LOOP_OUTCOMES); oneOf("convergence_shape", SHAPES);
      for (const key of ["cap", "iterations_used", "reopened_in_loop", ...LEFTOVER_BUCKETS]) count(key);
      bool("first_pass"); bool("cap_hit");
      if (data.convergence !== undefined && !(Array.isArray(data.convergence) && data.convergence.every(isCount))) errors.push(`${type}: data.convergence must be a list of whole numbers >= 0`);
      for (const [key, parts] of [["entered", ["blocking", "advisory"]], ["resolved", ["fixed", "false_positive"]]]) {
        if (data[key] === undefined) continue;
        if (!isObject(data[key]) || Object.keys(data[key]).some(k => !parts.includes(k))) { errors.push(`${type}: data.${key} must be {${parts.join(", ")}}`); continue; }
        for (const part of parts) { if (data[key][part] === undefined) errors.push(`${type}: data.${key}.${part} is required`); count(part, data[key], `${key}.${part}`); }
      }
      if (data.leftover_items !== undefined) {
        if (!Array.isArray(data.leftover_items)) errors.push(`${type}: data.leftover_items must be a list`);
        else data.leftover_items.forEach((item, i) => {
          if (!isObject(item)) errors.push(`${type}: data.leftover_items[${i}] must be an object`);
          else if (!LEFTOVER_BUCKETS.includes(item.bucket)) errors.push(`${type}: data.leftover_items[${i}].bucket must be one of ${LEFTOVER_BUCKETS.join("|")}`);
        });
      }
      if (data.outcome === "first_pass" && isCount(data.iterations_used) && data.iterations_used > 1) errors.push(`${type}: outcome first_pass with ${data.iterations_used} iterations`);
      break;
    }
  }
}

export function validateEvent(event) {
  const errors = [];
  if (!isObject(event)) return ["event must be an object"];
  for (const key of Object.keys(event)) if (!ENVELOPE_KEYS.includes(key)) errors.push(`unknown envelope field '${key}'`);
  for (const key of ["v", "id", "ts", "proj", "theme", "type", "status", "actor", "data"]) if (event[key] === undefined) errors.push(`${key} is required`);
  if (event.v !== undefined && event.v !== SCHEMA_VERSION) errors.push(`v must be ${SCHEMA_VERSION}`);
  const pattern = (key, re, what) => { if (event[key] !== undefined && (typeof event[key] !== "string" || !re.test(event[key]))) errors.push(`${key} '${event[key]}' ${what}`); };
  pattern("id", RE.id, "is not evt_<ms>_<8 hex>");
  pattern("ts", RE.ts, "is not an ISO UTC time");
  pattern("proj", RE.proj, "is not PROJ-<n>");
  pattern("theme", RE.theme, "is not a theme slug");
  pattern("step", RE.step, "is not a pipeline step (0a … 8)");
  pattern("span_id", RE.span, "is not a span id");
  pattern("parent_span_id", RE.span, "is not a span id");
  if (event.run_id !== undefined && (typeof event.run_id !== "string" || !event.run_id || event.run_id.length > 128)) errors.push("run_id must be a string of 1-128 chars");
  if (event.phase !== undefined && !PHASES.includes(event.phase)) errors.push(`phase '${event.phase}' is not one of ${PHASES.join("|")}`);
  if (event.wave !== undefined && !(Number.isInteger(event.wave) && event.wave >= 1)) errors.push("wave must be an integer >= 1");
  if (event.type !== undefined && !EVENT_TYPES.includes(event.type)) errors.push(`unknown event type '${event.type}' (known: ${EVENT_TYPES.join(", ")})`);
  if (event.status !== undefined && !STATUSES.includes(event.status)) errors.push(`status '${event.status}' is not one of ${STATUSES.join("|")}`);
  if (event.duration_ms !== undefined && !isCount(event.duration_ms)) errors.push("duration_ms must be a whole number >= 0");
  if (event.actor !== undefined) {
    const actor = event.actor;
    if (!isObject(actor)) errors.push("actor must be an object");
    else {
      for (const key of Object.keys(actor)) if (!["kind", "provider", "model", "role"].includes(key)) errors.push(`unknown actor field '${key}'`);
      if (!ACTOR_KINDS.includes(actor.kind)) errors.push(`actor.kind '${actor.kind}' is not one of ${ACTOR_KINDS.join("|")}`);
      if (actor.provider !== undefined && !PROVIDERS.includes(actor.provider)) errors.push(`actor.provider '${actor.provider}' is not one of ${PROVIDERS.join("|")}`);
      for (const key of ["model", "role"]) if (actor[key] !== undefined && (typeof actor[key] !== "string" || !actor[key])) errors.push(`actor.${key} must be a non-empty string`);
    }
  }
  if (event.refs !== undefined && (!isObject(event.refs) || Object.values(event.refs).some(v => typeof v !== "string"))) errors.push("refs must be an object of strings");
  if (event.data !== undefined && !isObject(event.data)) errors.push("data must be an object");
  else if (event.data && EVENT_TYPES.includes(event.type)) dataErrors(event.type, event.data, errors);
  if (["worker.lifecycle", "recovery.stage"].includes(event.type) && event.wave === undefined) errors.push(`${event.type} needs a wave`);
  return errors;
}

// --- loop.closed data ---------------------------------------------------------------------------------------------
export function convergenceShape(rounds) {
  if (!Array.isArray(rounds) || rounds.length === 0) return undefined;
  if (rounds[rounds.length - 1] === 0) return "solved";
  if (rounds.length === 1) return "single";
  let fell = false;
  for (let i = 1; i < rounds.length; i++) {
    if (rounds[i] < rounds[i - 1]) fell = true;
    else if (rounds[i] > rounds[i - 1] && fell) return "oscillation";
  }
  return rounds[rounds.length - 1] < rounds[0] ? "improving" : "stagnation";
}

// Derives first_pass, cap_hit, convergence_shape and missing bucket counts (from leftover_items); everything else as given.
export function loopClosedData(opts) {
  const leftover = opts.leftover_items ?? [];
  const counted = bucket => Array.isArray(leftover) ? leftover.filter(item => isObject(item) && item.bucket === bucket).length : 0;
  const cap = opts.cap, used = opts.iterations_used, outcome = opts.outcome;
  const data = {
    kind: opts.kind, cap, iterations_used: used, outcome,
    first_pass: outcome === "first_pass",
    cap_hit: isCount(cap) && cap > 0 && isCount(used) && used >= cap && !["first_pass", "resolved", "resolved_with_deferred"].includes(outcome),
    convergence: opts.convergence ?? [],
    entered: { blocking: opts.entered?.blocking ?? 0, advisory: opts.entered?.advisory ?? 0 },
    resolved: { fixed: opts.resolved?.fixed ?? 0, false_positive: opts.resolved?.false_positive ?? 0 },
    reopened_in_loop: opts.reopened_in_loop ?? 0,
  };
  for (const bucket of LEFTOVER_BUCKETS) data[bucket] = opts[bucket] ?? counted(bucket);
  data.leftover_items = leftover;
  const shape = convergenceShape(data.convergence);
  if (shape) data.convergence_shape = shape;
  return data;
}

// --- building and writing -----------------------------------------------------------------------------------------
function derivedStep(state) {
  if (!state) return undefined;
  if (["P5", "P6", "P7", "P8"].includes(state.phase)) return state.phase.slice(1);
  if (state.phase === "P0" || (state.phase === "CP1" && state.status === "approved")) return "5";
  return undefined;
}

// fields: { proj, theme, type, status?, step?, phase?, wave?, run_id?, span_id?, parent_span_id?, actor?, duration_ms?, data?, refs? }
// wave: null means "no wave" (no auto-fill from .waves.current).
export function buildEvent(fields) {
  if (!isObject(fields)) throw new LogError("event fields must be an object");
  const x = projX(fields.proj), theme = checkTheme(fields.theme);
  const base = join(projectsRoot(), `PROJ-${x}-${theme}`);
  const state = readState(base);
  const event = {
    v: SCHEMA_VERSION,
    id: `evt_${Date.now()}_${randomBytes(4).toString("hex")}`,
    ts: new Date().toISOString(),
    proj: `PROJ-${x}`, theme,
  };
  const runId = fields.run_id ?? process.env.FACTORY_RUN_ID;
  if (runId) event.run_id = runId;
  const step = fields.step ?? derivedStep(fields.phase ? { ...state, phase: fields.phase } : state); // a given phase decides the step
  if (step !== undefined) event.step = step;
  const phase = fields.phase ?? (PHASES.includes(state?.phase) ? state.phase : undefined);
  if (phase !== undefined) event.phase = phase;
  const wave = fields.wave === null ? undefined
    : fields.wave ?? (phase === "P5" && Number.isInteger(state?.waves?.current) && state.waves.current >= 1 ? state.waves.current : undefined);
  if (wave !== undefined) event.wave = wave;
  for (const key of ["span_id", "parent_span_id"]) if (fields[key] !== undefined) event[key] = fields[key];
  event.actor = fields.actor ?? { kind: "script", provider: "local" };
  event.type = fields.type;
  event.status = fields.status ?? "ok";
  if (fields.duration_ms !== undefined) event.duration_ms = fields.duration_ms;
  event.data = fields.data ?? {};
  if (fields.refs !== undefined) event.refs = fields.refs;
  for (const key of Object.keys(fields)) if (!ENVELOPE_KEYS.includes(key)) throw new LogError(`unknown envelope field '${key}'`);
  const scrubbed = scrub(event, { worktree: stateWorktree(state), projects: projectsRoot() });
  const errors = validateEvent(scrubbed);
  if (errors.length) throw new LogError(`invalid ${fields.type ?? "event"}: ${errors.join("; ")}`);
  return scrubbed;
}

const sleepMs = ms => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
const heldLocks = new Set();
let exitHookInstalled = false;
function installExitHook() {
  if (exitHookInstalled) return;
  exitHookInstalled = true;
  // process.exit() in a caller skips finally blocks; release any lock this process still holds.
  process.on("exit", () => { for (const lock of heldLocks) { try { rmdirSync(lock); } catch { /* released */ } } });
}

function withLock(dir, fn) {
  const lock = join(dir, ".events.lock");
  const configured = Number(process.env.FACTORY_LOG_LOCK_TIMEOUT_MS ?? 10000);
  const waitMs = Number.isFinite(configured) && configured >= 0 ? configured : 10000;
  const deadline = Date.now() + waitMs;
  installExitHook();
  for (;;) {
    try { mkdirSync(lock); break; }
    catch (error) {
      if (error.code !== "EEXIST") throw error;
      try {
        if (Date.now() - statSync(lock).mtimeMs > LOCK_STALE_MS) {
          // Steal atomically: only one waiter wins the rename; the loser sees ENOENT and retries.
          const stale = `${lock}.stale-${process.pid}-${randomBytes(3).toString("hex")}`;
          renameSync(lock, stale);
          try { rmdirSync(stale); } catch { /* someone else's leftovers */ }
          continue;
        }
      } catch { /* lock vanished between check and steal: retry */ }
      if (Date.now() > deadline) throw new LogError(`could not acquire ${lock} within ${waitMs}ms (stale writer?)`);
      sleepMs(5 + Math.floor(Math.random() * 20));
    }
  }
  heldLocks.add(lock);
  try { return fn(); } finally { heldLocks.delete(lock); try { rmdirSync(lock); } catch { /* already released */ } }
}

function refuseSymlink(path) {
  if (lstatSync(path, { throwIfNoEntry: false })?.isSymbolicLink()) throw new LogError(`refusing symlink: ${path}`);
}

// produce(file) runs under the lock (logs/.events.lock next to file) and returns the lines to append (all in one
// write); [] writes nothing. file: logFile().
function appendLines(file, produce) {
  const dir = dirname(file);
  refuseSymlink(dir);
  mkdirSync(dir, { recursive: true });
  refuseSymlink(file);
  return withLock(dir, () => {
    const lines = produce(file);
    if (!lines.length) return lines;
    const created = !existsSync(file);
    const fd = openSync(file, "a+");
    try {
      let prefix = "";
      const size = fstatSync(fd).size;
      if (size > 0) {
        const last = Buffer.alloc(1);
        readSync(fd, last, 0, 1, size - 1);
        if (last[0] !== 0x0a) prefix = "\n"; // a writer died mid-line: close it, never glue two events together
      }
      const bytes = Buffer.from(`${prefix}${lines.join("\n")}\n`, "utf8");
      let written = 0;
      while (written < bytes.length) written += writeSync(fd, bytes, written, bytes.length - written);
      fsyncSync(fd);
    } finally { closeSync(fd); }
    if (created) { try { const dfd = openSync(dir, "r"); try { fsyncSync(dfd); } finally { closeSync(dfd); } } catch { /* best effort */ } }
    return lines;
  });
}
const appendLine = (file, line) => appendLines(file, () => [line]);

export function writeEvent(event) {
  const errors = validateEvent(event);
  if (errors.length) throw new LogError(`invalid ${event?.type ?? "event"}: ${errors.join("; ")}`);
  const line = JSON.stringify(event);
  if (Buffer.byteLength(line) > MAX_LINE) throw new LogError(`event of ${Buffer.byteLength(line)} bytes exceeds ${MAX_LINE}`);
  appendLine(logFile(event.proj, event.theme), line);
  return event;
}

// Never throws unless strict (option or FACTORY_LOG_STRICT=1): telemetry must not stop the caller.
export function emitEvent(fields, options = {}) {
  if (disabled()) return null;
  try { return writeEvent(buildEvent(fields)); }
  catch (error) {
    if (options.strict ?? strictEnv()) throw error;
    console.error(`log.mjs: warning: event not recorded: ${error.message}`);
    return null;
  }
}

// --- reading ------------------------------------------------------------------------------------------------------
// filters: { type: string|string[], wave, phase, step, status, since (ISO) }
export function readEvents(x, theme, filters = {}) {
  const file = logFile(x, theme, 2);
  const types = filters.type === undefined ? null : [].concat(filters.type).flatMap(t => String(t).split(",")).filter(Boolean);
  const since = filters.since === undefined ? null : Date.parse(filters.since);
  if (filters.since !== undefined && Number.isNaN(since)) throw new LogError(`--since '${filters.since}' is not a date`, 64);
  refuseSymlink(file);
  if (!existsSync(file)) return [];
  let skipped = 0;
  const events = [];
  for (const line of readFileSync(file, "utf8").split("\n")) {
    if (!line.trim()) continue;
    let event;
    try { event = JSON.parse(line); } catch { skipped++; continue; }
    if (!isObject(event)) { skipped++; continue; }
    if (types && !types.some(t => t.endsWith(".*") ? String(event.type).startsWith(t.slice(0, -1)) : event.type === t)) continue;
    if (filters.wave !== undefined && event.wave !== Number(filters.wave)) continue;
    if (filters.phase !== undefined && event.phase !== filters.phase) continue;
    if (filters.step !== undefined && event.step !== filters.step) continue;
    if (filters.status !== undefined && event.status !== filters.status) continue;
    if (since !== null && !(Date.parse(event.ts) >= since)) continue;
    events.push(event);
  }
  if (skipped) console.error(`log.mjs: warning: skipped ${skipped} unreadable line(s) in ${file}`);
  return events;
}

// --- absorb: a second copy of the log back into the PROJ's log -------------------------------------------------------
// A worktree-local events.jsonl (written before .worktree was recorded, by an older log.mjs, or while the control
// checkout was missing) joins the PROJ's log before `factory worktree cleanup` removes the worktree. Under the log lock,
// every line of `from` that is a valid event of this PROJ and whose id the log lacks is appended unchanged, in file
// order; lines that do not parse or validate are skipped (reported). A second run adds nothing.
export function absorbEvents(x, theme, from) {
  if (typeof from !== "string" || !from) throw usageError("absorb needs --from <file>");
  const file = logFile(x, theme), proj = `PROJ-${projX(x)}`;
  refuseSymlink(from);
  if (!existsSync(from) || !statSync(from).isFile()) throw new LogError(`${from} is not a file`);
  const result = { added: 0, present: 0, skipped: 0, file };
  const incoming = [];
  for (const raw of readFileSync(from, "utf8").split("\n")) {
    const line = raw.trim();
    if (!line) continue;
    let event;
    try { event = JSON.parse(line); } catch { result.skipped++; continue; }
    if (validateEvent(event).length || event.proj !== proj || event.theme !== theme || Buffer.byteLength(line) > MAX_LINE) { result.skipped++; continue; }
    incoming.push({ id: event.id, line });
  }
  if (existsSync(file) && realOr(from) === realOr(file)) { result.present = incoming.length; return result; } // the log itself
  appendLines(file, target => {
    const known = new Set();
    if (existsSync(target)) for (const line of readFileSync(target, "utf8").split("\n")) {
      if (!line.includes('"id"')) continue;
      try { const e = JSON.parse(line); if (isObject(e) && typeof e.id === "string") known.add(e.id); } catch { /* torn */ }
    }
    const fresh = [];
    for (const { id, line } of incoming) {
      if (known.has(id)) { result.present++; continue; }
      known.add(id); fresh.push(line);
    }
    result.added = fresh.length;
    return fresh;
  });
  return result;
}

// --- collect-usage: real per-worker API usage (Initial Load level 2) ------------------------------------------------
// Reads provider transcripts after the fact (no hooks) and writes one worker.usage event per transcript that belongs to
// a factory worker of this PROJ. Matching, in this order (the ID is the worker's US-ID, fix workers their finding id):
//   1. one of the transcript's first BRIEF_CALLS tool calls names context/workers/wave-<N>/<ID>.md of this PROJ;
//   2. it names context/roles/wave-<N>/<role>.md and the last assistant message starts with `Brief: <ID>`;
//   3. the last assistant message starts with `Brief: <ID>` (no wave, no post-brief turn).
// Anything else (explore agents, the lead's own lanes) is not a worker and is skipped. Per turn, the context is everything
// sent as input: Claude input + cache_read + cache_creation of the API message (a message split over several transcript
// lines counts once); Codex last_token_usage.input_tokens (cached tokens are part of it). turn1 = the first turn (harness
// overhead), post_brief = the turn right after the one that read the brief (the real initial load), brief_delta = post_brief
// - turn1, peak = the largest turn. totals: Claude sums the turns; Codex takes the last total_token_usage and splits
// cached_input_tokens (and cache_write_input_tokens) out of input_tokens. cost_usd is what the transcript reports (Claude
// costUSD lines) or null — never an estimate; Codex rollouts carry no cost. compiled_initial_tokens comes from the latest
// context.compiled event of the wave (per-worker entry, or the role entry for a role-file match), overhead_ratio =
// post_brief / compiled_initial. A transcript still being written (Claude meta finished:false, Codex task not complete) waits
// for the next run; a transcript once collected is never collected again (refs.transcript_id, checked under the log lock).
const BRIEF_CALLS = 5;
const PATH_RE = /(?:(PROJ-[0-9]+-[A-Za-z0-9._-]+)\/)?context\/(workers|roles)\/wave-([0-9]+)\/([A-Za-z0-9][A-Za-z0-9._-]*?)\.md(?![A-Za-z0-9])/g;
const BRIEF_RE = /^[\s>*_`#-]*Brief\s*:[\s*_`]*([A-Za-z0-9][A-Za-z0-9._-]*[A-Za-z0-9])/m;
const nonNeg = v => (Number.isFinite(v) && v >= 0 ? v : 0);

function readJsonl(file) {
  const out = [];
  for (const line of readFileSync(file, "utf8").split("\n")) {
    if (!line.trim()) continue;
    try { const v = JSON.parse(line); if (isObject(v)) out.push(v); } catch { /* a torn or foreign line */ }
  }
  return out;
}
function firstLine(file, cap = 4 * 1024 * 1024) {
  const fd = openSync(file, "r");
  try {
    const chunks = []; let size = 0;
    for (;;) {
      const buf = Buffer.alloc(65536), n = readSync(fd, buf, 0, buf.length, size);
      if (n <= 0) break;
      const nl = buf.subarray(0, n).indexOf(0x0a);
      chunks.push(buf.subarray(0, nl >= 0 ? nl : n)); size += n;
      if (nl >= 0 || size >= cap) break;
    }
    return Buffer.concat(chunks).toString("utf8");
  } finally { closeSync(fd); }
}
function walk(dir, depth, accept, out = []) {
  let entries;
  try { entries = readdirSync(dir, { withFileTypes: true }); } catch { return out; }
  for (const entry of entries) {
    const path = join(dir, entry.name);
    if (entry.isDirectory() && depth > 0) walk(path, depth - 1, accept, out);
    else if (entry.isFile() && accept(path, entry.name)) out.push(path);
  }
  return out.sort();
}
const realOr = path => { try { return realpathSync(path); } catch { return resolve(path); } };
const timeSpan = stamps => {
  const ms = stamps.map(t => Date.parse(t)).filter(Number.isFinite);
  if (!ms.length) return {};
  const start = Math.min(...ms), end = Math.max(...ms);
  return { started_at: new Date(start).toISOString(), ended_at: new Date(end).toISOString(), duration_ms: end - start };
};

// The worker a transcript belongs to, or null. calls: [{ turn, text }] in order; lastText: the last assistant text.
function matchWorker(calls, lastText, projDir) {
  const brief = typeof lastText === "string" ? lastText.match(BRIEF_RE)?.[1] : undefined;
  let role = null;
  for (const call of calls.slice(0, BRIEF_CALLS)) {
    for (const m of call.text.matchAll(PATH_RE)) {
      if (m[1] && m[1] !== projDir) continue; // another PROJ's file
      if (m[2] === "workers") return { worker_id: m[4], wave: Number(m[3]), matched_by: "worker-file", brief_turn: call.turn };
      role ??= { role: m[4], wave: Number(m[3]), brief_turn: call.turn };
    }
  }
  if (role && brief) return { worker_id: brief, ...role, matched_by: "role-file" };
  if (brief) return { worker_id: brief, matched_by: "brief" };
  return null;
}

// turns: [{ ctx, usage? }]; the shared shape of both parsers.
function contextStats(turns, briefTurn) {
  const ctx = turns.map(t => t.ctx).filter(v => v !== null);
  const turn1 = turns.length && turns[0].ctx !== null ? turns[0].ctx : null;
  const post = briefTurn !== undefined && briefTurn !== null && turns[briefTurn + 1] && turns[briefTurn + 1].ctx !== null ? turns[briefTurn + 1].ctx : null;
  return {
    turn1_context_tokens: turn1, post_brief_context_tokens: post,
    brief_delta_tokens: turn1 !== null && post !== null ? post - turn1 : null,
    peak_context_tokens: ctx.length ? Math.max(...ctx) : null,
  };
}

function parseClaude(file) {
  const id = basename(file).replace(/^agent-/, "").replace(/\.jsonl$/, "");
  let meta = null;
  try { meta = JSON.parse(readFileSync(file.replace(/\.jsonl$/, ".meta.json"), "utf8")); } catch { /* older Claude Code: no meta file */ }
  const turns = [], byId = new Map(), calls = [], seenCalls = new Set(), stamps = [];
  for (const line of readJsonl(file)) {
    if (typeof line.timestamp === "string") stamps.push(line.timestamp);
    const msg = line.message;
    if (line.type !== "assistant" || !isObject(msg) || msg.model === "<synthetic>") continue;
    const key = msg.id ?? line.requestId ?? line.uuid ?? `line-${stamps.length}`;
    let turn = byId.get(key);
    if (!turn) { turn = { index: turns.length, usage: null, model: msg.model, cost: null, text: "" }; byId.set(key, turn); turns.push(turn); }
    if (isObject(msg.usage)) turn.usage = msg.usage; // the last line of a split message carries the final usage
    if (typeof line.costUSD === "number") turn.cost = line.costUSD;
    for (const block of Array.isArray(msg.content) ? msg.content : []) {
      if (block?.type === "tool_use") {
        if (block.id && seenCalls.has(block.id)) continue;
        if (block.id) seenCalls.add(block.id);
        calls.push({ turn: turn.index, text: JSON.stringify(block.input ?? {}) });
      } else if (block?.type === "text" && typeof block.text === "string" && !turn.text.includes(block.text)) turn.text += block.text;
    }
  }
  for (const turn of turns) {
    const u = turn.usage;
    turn.ctx = u ? nonNeg(u.input_tokens) + nonNeg(u.cache_read_input_tokens) + nonNeg(u.cache_creation_input_tokens) : null;
  }
  const used = turns.filter(t => t.usage);
  const sum = key => used.reduce((n, t) => n + nonNeg(t.usage[key]), 0);
  const costs = turns.filter(t => t.cost !== null);
  return {
    transcript_id: `claude:${id}`, provider: "claude", source: "claude-transcript",
    running: meta?.finished === false,
    role: typeof meta?.agentType === "string" && /^factory-[a-z0-9]/.test(meta.agentType) ? meta.agentType.slice("factory-".length) : undefined,
    model: turns.find(t => typeof t.model === "string" && t.model)?.model ?? null,
    turns: turns.map(t => ({ ctx: t.ctx })), calls,
    lastText: [...turns].reverse().find(t => t.text.trim())?.text,
    totals: {
      input: used.length ? sum("input_tokens") : null, cache_read: used.length ? sum("cache_read_input_tokens") : null,
      cache_creation: used.length ? sum("cache_creation_input_tokens") : null, output: used.length ? sum("output_tokens") : null,
      turns: turns.length, cost_usd: costs.length ? Number(costs.reduce((n, t) => n + nonNeg(t.cost), 0).toFixed(6)) : null,
    },
    ...timeSpan(stamps),
  };
}

function parseCodex(file, lines) {
  let meta = null, model = null, total = null, prevTotal, lastText, running = false;
  const turns = [], calls = [], stamps = [];
  for (const line of lines) {
    if (typeof line.timestamp === "string") stamps.push(line.timestamp);
    const p = line.payload;
    if (!isObject(p)) continue;
    if (line.type === "session_meta") meta ??= p;
    else if (line.type === "turn_context") model ??= typeof p.model === "string" && p.model ? p.model : null;
    else if (line.type === "event_msg" && p.type === "token_count") {
      const info = p.info;
      if (!isObject(info)) continue;
      const key = JSON.stringify(info.total_token_usage ?? null);
      if (key === prevTotal) continue; // a repeated count (rate-limit refresh) is no new turn
      prevTotal = key;
      if (isObject(info.last_token_usage)) turns.push({ ctx: nonNeg(info.last_token_usage.input_tokens) });
      if (isObject(info.total_token_usage)) total = info.total_token_usage;
    } else if (line.type === "event_msg" && p.type === "task_started") running = true;
    else if (line.type === "event_msg" && p.type === "task_complete") running = false;
    else if (line.type === "response_item" && ["function_call", "custom_tool_call", "local_shell_call"].includes(p.type)) {
      const input = p.arguments ?? p.input ?? p.action ?? {};
      calls.push({ turn: turns.length, text: typeof input === "string" ? input : JSON.stringify(input) });
    } else if (line.type === "response_item" && p.type === "message" && p.role === "assistant") {
      const text = (Array.isArray(p.content) ? p.content : []).map(c => (typeof c?.text === "string" ? c.text : "")).join("");
      if (text.trim()) lastText = text;
    }
  }
  const id = meta?.id ?? meta?.session_id ?? basename(file).replace(/^rollout-/, "").replace(/\.jsonl$/, "");
  const cached = total ? nonNeg(total.cached_input_tokens) : 0, written = total ? nonNeg(total.cache_write_input_tokens) : 0;
  return {
    transcript_id: `codex:${id}`, provider: "codex", source: "codex-rollout", running, model,
    turns, calls, lastText,
    totals: {
      input: total ? Math.max(0, nonNeg(total.input_tokens) - cached - written) : null, cache_read: total ? cached : null,
      cache_creation: total ? written : null, output: total ? nonNeg(total.output_tokens) : null, turns: turns.length, cost_usd: null,
    },
    ...timeSpan(stamps),
  };
}

// Claude Code names a project folder after the working directory with every non-alphanumeric character as "-"
// (older versions: only "/"); all spellings are tried.
function claudeProjectDirs(claudeDir, worktree) {
  const names = new Set();
  for (const path of new Set([resolve(worktree), realOr(worktree)])) {
    names.add(path.replace(/[^A-Za-z0-9]/g, "-")); names.add(path.replace(/\//g, "-")); names.add(path.replace(/[/.]/g, "-"));
  }
  return [...names].map(name => join(claudeDir, name)).filter(dir => existsSync(dir));
}

function claudeTranscripts(claudeDir, worktree, skip) {
  const out = [];
  for (const dir of claudeProjectDirs(claudeDir, worktree)) {
    for (const file of walk(dir, 4, (path, name) => /^agent-.+\.jsonl$/.test(name) && basename(dirname(path)) === "subagents")) {
      const id = `claude:${basename(file).replace(/^agent-/, "").replace(/\.jsonl$/, "")}`;
      if (skip.has(id)) { out.push({ transcript_id: id, collected: true }); continue; }
      try { out.push(parseClaude(file)); } catch (error) { console.error(`log.mjs: warning: unreadable transcript ${basename(file)}: ${error.message}`); }
    }
  }
  return out;
}

function codexTranscripts(codexDir, worktree, skip) {
  const out = [], want = new Set([resolve(worktree), realOr(worktree)]);
  for (const file of walk(codexDir, 4, (_, name) => /^rollout-.+\.jsonl$/.test(name))) {
    try {
      let head;
      try { head = JSON.parse(firstLine(file)); } catch { continue; }
      const cwd = head?.type === "session_meta" ? head.payload?.cwd : undefined;
      if (typeof cwd !== "string" || !(want.has(resolve(cwd)) || want.has(realOr(cwd)))) continue;
      const id = `codex:${head.payload.id ?? head.payload.session_id ?? basename(file).replace(/^rollout-/, "").replace(/\.jsonl$/, "")}`;
      if (skip.has(id)) { out.push({ transcript_id: id, collected: true }); continue; }
      out.push(parseCodex(file, readJsonl(file)));
    } catch (error) { console.error(`log.mjs: warning: unreadable rollout ${basename(file)}: ${error.message}`); }
  }
  return out;
}

// The compiled initial load (Initial Load level 1) of a worker: the latest context.compiled event of its wave with a
// per-worker entry ({worker_id, compiled_initial_tokens}, data.workers as a map or a list); for a role-file match the
// role entry (data.roles[role] / {role, …}: compiled_initial_tokens, else total_tokens). Read defensively; null if none.
export function compiledInitialTokens(events, { wave, worker_id: workerId, role, matched_by: matchedBy }) {
  const ids = [workerId, workerId?.replace(/\.(backend|frontend)$/, "")].filter(Boolean);
  const pick = (entry, keys) => { for (const key of keys) if (isObject(entry) && isCount(entry[key])) return entry[key]; return null; };
  const entries = (collection, key, wanted) => Array.isArray(collection)
    ? collection.filter(e => isObject(e) && wanted.includes(e[key] ?? e.id))
    : isObject(collection) ? wanted.map(w => collection[w]).filter(isObject) : [];
  const recent = events.filter(e => e.type === "context.compiled" && (wave === undefined || e.wave === undefined || e.wave === wave)).reverse();
  for (const e of recent) {
    const d = isObject(e.data) ? e.data : {};
    for (const entry of [...(ids.includes(d.worker_id) ? [d] : []), ...entries(d.workers, "worker_id", ids)]) {
      const v = pick(entry, ["compiled_initial_tokens"]);
      if (v !== null) return v;
    }
  }
  if (matchedBy !== "role-file" || !role) return null;
  for (const e of recent) {
    const d = isObject(e.data) ? e.data : {};
    for (const entry of [...(d.role === role && !d.worker_id ? [d] : []), ...entries(d.roles, "role", [role])]) {
      const v = pick(entry, ["compiled_initial_tokens", "total_tokens"]);
      if (v !== null) return v;
    }
  }
  return null;
}

function collectedIds(file) {
  const ids = new Set();
  if (!existsSync(file)) return ids;
  for (const line of readFileSync(file, "utf8").split("\n")) {
    if (!line.includes("worker.usage")) continue;
    try { const e = JSON.parse(line); if (e?.type === "worker.usage" && typeof e.refs?.transcript_id === "string") ids.add(e.refs.transcript_id); } catch { /* torn */ }
  }
  return ids;
}

// options: { wave, provider: auto|claude|codex, claudeDir, codexDir, worktree, run_id }
// -> { events (written), collected (already in the log), unmatched, running }
export function collectUsage(x, theme, options = {}) {
  const base = projBase(x, theme), projDir = `PROJ-${projX(x)}-${theme}`;
  if (!existsSync(base)) throw new LogError(`${base} does not exist — wrong proj/theme?`);
  const state = readState(base);
  const worktree = options.worktree ?? stateWorktree(state) ?? process.cwd();
  const provider = options.provider ?? "auto";
  const claudeDir = options.claudeDir ?? join(process.env.CLAUDE_CONFIG_DIR || join(homedir(), ".claude"), "projects");
  const codexDir = options.codexDir ?? join(process.env.CODEX_HOME || join(homedir(), ".codex"), "sessions");
  const events = readEvents(x, theme);
  const known = new Set(events.filter(e => e.type === "worker.usage" && typeof e.refs?.transcript_id === "string").map(e => e.refs.transcript_id));
  const transcripts = [
    ...(provider === "auto" || provider === "claude" ? claudeTranscripts(claudeDir, worktree, known) : []),
    ...(provider === "auto" || provider === "codex" ? codexTranscripts(codexDir, worktree, known) : []),
  ];
  const result = { events: [], collected: 0, unmatched: 0, running: 0 };
  const built = [];
  for (const t of transcripts) {
    if (t.collected) { result.collected++; continue; }
    if (t.running) { result.running++; continue; }
    const hit = matchWorker(t.calls, t.lastText, projDir);
    if (!hit) { result.unmatched++; continue; }
    if (options.wave !== undefined && hit.wave !== options.wave) continue;
    const role = hit.role ?? t.role;
    const kind = /^F-/.test(hit.worker_id) ? "fix" : hit.matched_by === "worker-file" || /(^|-)US-[0-9]/.test(hit.worker_id) ? "story" : undefined;
    const compiled = compiledInitialTokens(events, { wave: hit.wave, worker_id: hit.worker_id, role, matched_by: hit.matched_by });
    const stats = contextStats(t.turns, hit.brief_turn);
    const data = {
      worker_id: hit.worker_id, ...(role && RE.slug.test(role) ? { role } : {}), ...(kind ? { kind } : {}),
      provider: t.provider, source: t.source, matched_by: hit.matched_by, model: t.model ?? null,
      ...stats, totals: t.totals, compiled_initial_tokens: compiled,
      overhead_ratio: compiled && stats.post_brief_context_tokens !== null ? Number((stats.post_brief_context_tokens / compiled).toFixed(3)) : null,
      ...(t.started_at ? { started_at: t.started_at, ended_at: t.ended_at } : {}),
    };
    const story = hit.worker_id.replace(/\.(backend|frontend)$/, "");
    built.push(buildEvent({
      proj: x, theme, type: "worker.usage", status: t.turns.length ? "ok" : "degraded",
      ...(hit.matched_by === "worker-file" ? { phase: "P5" } : {}), wave: hit.wave ?? null,
      ...(options.run_id ? { run_id: options.run_id } : {}),
      actor: { kind: "worker", provider: t.provider, ...(t.model ? { model: t.model } : {}), ...(role ? { role } : {}) },
      ...(t.duration_ms !== undefined ? { duration_ms: t.duration_ms } : {}),
      data, refs: { transcript_id: t.transcript_id, ...(kind === "fix" ? { finding_id: hit.worker_id } : { story_id: story }) },
    }));
  }
  if (!built.length) return result;
  // Dedupe again under the lock: a concurrent collect-usage may have written the same transcripts meanwhile.
  appendLines(logFile(x, theme), file => {
    const done = collectedIds(file);
    const fresh = built.filter(e => !done.has(e.refs.transcript_id));
    result.collected += built.length - fresh.length;
    result.events = fresh;
    return fresh.map(e => {
      const line = JSON.stringify(e);
      if (Buffer.byteLength(line) > MAX_LINE) throw new LogError(`event of ${Buffer.byteLength(line)} bytes exceeds ${MAX_LINE}`);
      return line;
    });
  });
  return result;
}

// --- CLI ------------------------------------------------------------------------------------------------------------
const ENVELOPE_FLAGS = ["--step", "--phase", "--wave", "--status", "--duration-ms", "--span", "--parent", "--run-id", "--actor", "--refs"];
const BOOLEAN_FLAGS = ["--echo", "--json", "--same-failure"];

function parseFlags(args, allowed) {
  const flags = {}, positional = [];
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (!arg.startsWith("--")) { positional.push(arg); continue; }
    if (!allowed.includes(arg)) throw usageError(`unknown flag ${arg}`);
    if (BOOLEAN_FLAGS.includes(arg)) { flags[arg] = true; continue; }
    if (i + 1 >= args.length) throw usageError(`${arg} needs a value`);
    if (arg in flags) throw usageError(`${arg} given twice`);
    flags[arg] = args[++i];
  }
  return { flags, positional };
}
const int = (flags, name, { min = 0 } = {}) => {
  if (flags[name] === undefined) return undefined;
  if (!/^-?[0-9]+$/.test(flags[name]) || Number(flags[name]) < min) throw new LogError(`${name} must be a whole number >= ${min}, got '${flags[name]}'`);
  return Number(flags[name]);
};
const json = (flags, name, check, what) => {
  if (flags[name] === undefined) return undefined;
  let value;
  try { value = JSON.parse(flags[name]); } catch { throw new LogError(`${name} is not valid JSON`); }
  if (!check(value)) throw new LogError(`${name} must be ${what}`);
  return value;
};
const csv = value => value === undefined ? undefined : String(value).split(",").map(s => s.trim()).filter(Boolean);
const need = (flags, ...names) => { for (const name of names) if (flags[name] === undefined) throw usageError(`${name} is required`); };
const oneOfFlag = (flags, name, values) => {
  if (flags[name] !== undefined && !values.map(String).includes(flags[name])) throw new LogError(`${name} must be one of ${values.join("|")}, got '${flags[name]}'`);
  return flags[name];
};

function envelope(flags, defaults = {}) {
  const fields = {};
  if (flags["--step"] !== undefined) fields.step = flags["--step"];
  if (flags["--phase"] !== undefined) fields.phase = flags["--phase"];
  const wave = int(flags, "--wave", { min: 1 }); if (wave !== undefined) fields.wave = wave;
  fields.status = flags["--status"] ?? defaults.status;
  const duration = int(flags, "--duration-ms"); if (duration !== undefined) fields.duration_ms = duration;
  if (flags["--span"] !== undefined) fields.span_id = flags["--span"];
  if (flags["--parent"] !== undefined) fields.parent_span_id = flags["--parent"];
  if (flags["--run-id"] !== undefined) fields.run_id = flags["--run-id"];
  fields.actor = json(flags, "--actor", isObject, "a JSON object") ?? defaults.actor;
  const refs = json(flags, "--refs", isObject, "a JSON object");
  if (refs || defaults.refs) fields.refs = { ...(defaults.refs ?? {}), ...(refs ?? {}) };
  if (fields.status === undefined) delete fields.status;
  if (fields.actor === undefined) delete fields.actor;
  return fields;
}
const LEAD = { kind: "lead" };

const SUBCOMMANDS = {
  emit: {
    flags: [...ENVELOPE_FLAGS, "--data", "--echo"],
    build(args) {
      const { flags, positional } = parseFlags(args, this.flags);
      const [x, theme, type, ...extra] = positional;
      if (!x || !theme || !type || extra.length) throw usageError("emit needs <proj-x> <theme> <type>");
      return { proj: x, theme, type, ...envelope(flags), data: json(flags, "--data", isObject, "a JSON object") ?? {}, echo: flags["--echo"] };
    },
  },
  worker: {
    flags: [...ENVELOPE_FLAGS, "--echo", "--id", "--role", "--kind", "--tier", "--model", "--mode", "--outcome", "--files-owned",
      "--files-touched", "--inner-found", "--inner-fixed", "--inner-unresolved", "--reason"],
    build(args) {
      const { flags, positional } = parseFlags(args, this.flags);
      const [x, theme, event, ...extra] = positional;
      if (!x || !theme || !event || extra.length) throw usageError("worker needs <proj-x> <theme> <start|end|replaced|local-fallback>");
      if (!WORKER_EVENTS.includes(event)) throw usageError(`worker event must be one of ${WORKER_EVENTS.join("|")}, got '${event}'`);
      need(flags, "--wave", "--id", "--role");
      const id = flags["--id"];
      const data = { event, worker_id: id, role: flags["--role"] };
      const kind = oneOfFlag(flags, "--kind", WORKER_KINDS) ?? (/^F-/.test(id) ? "fix" : /-US-/.test(id) ? "story" : undefined);
      if (kind) data.kind = kind;
      for (const [flag, key, values] of [["--tier", "tier", TIERS], ["--mode", "mode", MODES], ["--outcome", "outcome", WORKER_OUTCOMES]]) {
        const value = oneOfFlag(flags, flag, values); if (value !== undefined) data[key] = value;
      }
      if (flags["--model"] !== undefined) data.model = flags["--model"];
      for (const [flag, key] of [["--files-owned", "files_owned"], ["--files-touched", "files_touched"]]) {
        const value = int(flags, flag); if (value !== undefined) data[key] = value;
      }
      const inner = ["--inner-found", "--inner-fixed", "--inner-unresolved"];
      const given = inner.filter(flag => flags[flag] !== undefined);
      if (given.length && given.length < inner.length) throw usageError(`${inner.join(", ")} go together`);
      if (given.length) data.inner_ralph = { found: int(flags, "--inner-found"), fixed: int(flags, "--inner-fixed"), unresolved: int(flags, "--inner-unresolved") };
      if (flags["--reason"] !== undefined) data.reason = flags["--reason"];
      const status = data.outcome === "failed" ? "failed" : data.outcome === "escalated" ? "blocked" : event === "local-fallback" ? "degraded" : "ok";
      const refs = /^F-/.test(id) ? { finding_id: id } : { story_id: id };
      const fields = { proj: x, theme, type: "worker.lifecycle", ...envelope(flags, { status, actor: LEAD, refs }), data, echo: flags["--echo"] };
      // `end` with self-review counts also closes that worker's Inner Ralph loop (cap 1), so the lead makes one call.
      if (event === "end" && data.inner_ralph) {
        const { found, fixed, unresolved } = data.inner_ralph;
        const outcome = found === 0 ? "first_pass" : unresolved === 0 ? "resolved" : "carried_forward";
        const loop = loopClosedData({ kind: "inner_ralph", cap: 1, iterations_used: 1, outcome, convergence: [found],
          entered: { blocking: found }, resolved: { fixed }, carried_forward: unresolved });
        fields.also = [{ ...fields, echo: undefined, also: undefined, type: "loop.closed", duration_ms: undefined,
          status: outcome === "carried_forward" ? "carried_forward" : "ok", data: loop }];
      }
      return fields;
    },
  },
  recovery: {
    flags: [...ENVELOPE_FLAGS, "--echo", "--stage", "--trigger", "--failed", "--same-failure", "--root-cause", "--resolved", "--commits"],
    build(args) {
      const { flags, positional } = parseFlags(args, this.flags);
      const [x, theme, ...extra] = positional;
      if (!x || !theme || extra.length) throw usageError("recovery needs <proj-x> <theme>");
      need(flags, "--wave", "--stage", "--trigger", "--failed");
      oneOfFlag(flags, "--stage", [1, 2, 3, 4]);
      oneOfFlag(flags, "--resolved", ["true", "false"]);
      const data = { stage: Number(flags["--stage"]), trigger: flags["--trigger"], failed: csv(flags["--failed"]), same_failure: Boolean(flags["--same-failure"]) };
      if (flags["--root-cause"] !== undefined) data.root_cause = flags["--root-cause"];
      if (flags["--resolved"] !== undefined) data.resolved = flags["--resolved"] === "true";
      if (flags["--commits"] !== undefined) data.commits = csv(flags["--commits"]);
      const status = data.resolved === false ? "failed" : "ok";
      return { proj: x, theme, type: "recovery.stage", ...envelope(flags, { status, actor: LEAD }), data, echo: flags["--echo"] };
    },
  },
  loop: {
    flags: [...ENVELOPE_FLAGS, "--echo", "--kind", "--cap", "--iterations", "--outcome", "--convergence", "--entered-blocking",
      "--entered-advisory", "--fixed", "--false-positive", "--deferred", "--carried-forward", "--blocked-external", "--escalated",
      "--reopened", "--leftover-json", "--iteration", "--blocking", "--advisory"],
    build(args) {
      const { flags, positional } = parseFlags(args, this.flags);
      const [x, theme, action, ...extra] = positional;
      if (!x || !theme || !["close", "iteration"].includes(action) || extra.length) throw usageError("loop needs <proj-x> <theme> close|iteration");
      oneOfFlag(flags, "--kind", LOOP_KINDS);
      const closeOnly = ["--cap", "--iterations", "--outcome", "--convergence", "--entered-blocking", "--entered-advisory", "--fixed", "--false-positive",
        "--deferred", "--carried-forward", "--blocked-external", "--escalated", "--reopened", "--leftover-json"];
      const iterationOnly = ["--iteration", "--blocking", "--advisory"];
      for (const flag of action === "close" ? iterationOnly : closeOnly) if (flags[flag] !== undefined) throw usageError(`${flag} does not belong to loop ${action}`);
      if (action === "iteration") {
        need(flags, "--kind", "--iteration");
        const data = { kind: flags["--kind"], iteration: int(flags, "--iteration", { min: 1 }) };
        for (const [flag, key] of [["--blocking", "blocking"], ["--advisory", "advisory"]]) { const v = int(flags, flag); if (v !== undefined) data[key] = v; }
        return { proj: x, theme, type: "loop.iteration", ...envelope(flags, { actor: LEAD }), data, echo: flags["--echo"] };
      }
      need(flags, "--kind", "--cap", "--iterations", "--outcome");
      const outcome = oneOfFlag(flags, "--outcome", LOOP_OUTCOMES);
      const convergence = flags["--convergence"] === undefined ? [] : csv(flags["--convergence"]).map(n => {
        if (!/^[0-9]+$/.test(n)) throw new LogError(`--convergence must be whole numbers, got '${flags["--convergence"]}'`);
        return Number(n);
      });
      const leftover = json(flags, "--leftover-json", Array.isArray, "a JSON array of {bucket, id?, severity?, summary?, reason?}") ?? [];
      const opts = {
        kind: flags["--kind"], cap: int(flags, "--cap"), iterations_used: int(flags, "--iterations"), outcome, convergence,
        entered: { blocking: int(flags, "--entered-blocking"), advisory: int(flags, "--entered-advisory") },
        resolved: { fixed: int(flags, "--fixed"), false_positive: int(flags, "--false-positive") },
        reopened_in_loop: int(flags, "--reopened"), leftover_items: leftover,
        deferred: int(flags, "--deferred"), carried_forward: int(flags, "--carried-forward"),
        blocked_external: int(flags, "--blocked-external"), escalated: int(flags, "--escalated"),
      };
      const status = { first_pass: "ok", resolved: "ok", resolved_with_deferred: "deferred", carried_forward: "carried_forward",
        blocked_external: "blocked", escalated: "failed" }[outcome];
      return { proj: x, theme, type: "loop.closed", ...envelope(flags, { status, actor: LEAD }), data: loopClosedData(opts), echo: flags["--echo"] };
    },
  },
};

function usage() {
  return [
    "Usage: factory log <emit|worker|recovery|loop|collect-usage|query|path|absorb> <proj-x> <theme> …",
    "  emit     <X> <theme> <type> [--data JSON]",
    "  worker   <X> <theme> <start|end|replaced|local-fallback> --wave N --id <US|Finding> --role <role> [--kind K] [--tier T] [--model M]",
    "           [--mode parallel|sequential] [--outcome ok|failed|escalated] [--files-owned N] [--files-touched N]",
    "           [--inner-found N --inner-fixed N --inner-unresolved N] [--reason TEXT]",
    "  recovery <X> <theme> --wave N --stage 1|2|3|4 --trigger <kind> --failed <csv> [--same-failure] [--root-cause <tag>]",
    "           [--resolved true|false] [--commits <csv>]",
    "  loop     <X> <theme> close --kind <loop_kind> --cap N --iterations N --outcome <outcome> [--convergence 5,3,1,0]",
    "           [--entered-blocking N] [--entered-advisory N] [--fixed N] [--false-positive N] [--deferred N] [--carried-forward N]",
    "           [--blocked-external N] [--escalated N] [--reopened N] [--leftover-json JSON]",
    "  loop     <X> <theme> iteration --kind <loop_kind> --iteration N [--blocking N] [--advisory N]",
    "  collect-usage <X> <theme> [--wave N] [--provider auto|claude|codex] [--claude-dir DIR] [--codex-dir DIR] [--worktree PATH]",
    "           [--run-id ID] [--echo]   (worker.usage from Claude subagent transcripts and Codex rollouts; nothing found: no-op)",
    "  query    <X> <theme> [--type T[,T…]] [--wave N] [--phase P] [--step S] [--status S] [--since ISO] [--json]",
    "  path     <X> <theme>   (the PROJ's events file; in a single-repo PROJ worktree the control checkout's)",
    "  absorb   <X> <theme> --from <file>   (appends the valid events of <file> the log lacks; prints the count; idempotent)",
    "  writer flags: [--step S] [--phase P] [--wave N] [--status S] [--duration-ms MS] [--span ID] [--parent ID] [--run-id ID]",
    "                [--actor JSON] [--refs JSON] [--echo]",
    `  types: ${EVENT_TYPES.join(", ")}`,
    `  loop kinds: ${LOOP_KINDS.join(", ")}; outcomes: ${LOOP_OUTCOMES.join(", ")}`,
  ].join("\n");
}

function query(args) {
  const { flags, positional } = parseFlags(args, ["--type", "--wave", "--phase", "--step", "--status", "--since", "--json"]);
  const [x, theme, ...extra] = positional;
  if (!x || !theme || extra.length) throw usageError("query needs <proj-x> <theme>");
  const filters = {};
  for (const key of ["type", "phase", "step", "status", "since"]) if (flags[`--${key}`] !== undefined) filters[key] = flags[`--${key}`];
  if (flags["--wave"] !== undefined) filters.wave = int(flags, "--wave", { min: 1 });
  const events = readEvents(x, theme, filters);
  if (flags["--json"]) { console.log(JSON.stringify(events, null, 2)); return; }
  for (const e of events) {
    const where = [e.phase, e.wave !== undefined ? `wave ${e.wave}` : null].filter(Boolean).join(" ");
    const d = e.data ?? {};
    const detail = e.type === "worker.lifecycle" ? `${d.event} ${d.worker_id} (${d.role})`
      : e.type === "loop.closed" ? `${d.kind} ${d.iterations_used}/${d.cap} ${d.outcome}`
      : e.type === "recovery.stage" ? `stage ${d.stage} ${d.trigger}`
      : d.kind ?? d.check ?? d.stream ?? d.mode ?? d.action ?? d.worker_id ?? d.lane ?? d.to ?? d.step ?? "";
    console.log([e.ts, e.type.padEnd(17), e.status.padEnd(15), where.padEnd(10), detail].join("  ").trimEnd());
  }
}

function pathCli(args) {
  const { positional } = parseFlags(args, []);
  const [x, theme, ...extra] = positional;
  if (!x || !theme || extra.length) throw usageError("path needs <proj-x> <theme>");
  console.log(resolve(logFile(x, theme, 2)));
}

function absorbCli(args) {
  const { flags, positional } = parseFlags(args, ["--from"]);
  const [x, theme, ...extra] = positional;
  if (!x || !theme || extra.length) throw usageError("absorb needs <proj-x> <theme> --from <file>");
  need(flags, "--from");
  const result = absorbEvents(x, theme, flags["--from"]);
  console.error(`absorb: ${result.added} event(s) added to ${resolve(result.file)}; ${result.present} already there, ${result.skipped} line(s) skipped`);
  console.log(result.added);
}

function collectUsageCli(args) {
  const { flags, positional } = parseFlags(args, ["--wave", "--provider", "--claude-dir", "--codex-dir", "--worktree", "--run-id", "--echo"]);
  const [x, theme, ...extra] = positional;
  if (!x || !theme || extra.length) throw usageError("collect-usage needs <proj-x> <theme>");
  const provider = oneOfFlag(flags, "--provider", ["auto", "claude", "codex"]);
  const result = collectUsage(x, theme, {
    wave: int(flags, "--wave", { min: 1 }), provider, claudeDir: flags["--claude-dir"], codexDir: flags["--codex-dir"],
    worktree: flags["--worktree"], run_id: flags["--run-id"],
  });
  if (flags["--echo"]) for (const event of result.events) console.log(JSON.stringify(event));
  else console.log(`collect-usage: ${result.events.length} worker.usage event(s) written; ${result.collected} already collected, `
    + `${result.unmatched} transcript(s) of no worker, ${result.running} still running`);
}

function main(argv) {
  const [command, ...args] = argv;
  if (!command || command === "-h" || command === "--help") { console.error(usage()); return command ? 0 : 64; }
  const reads = { query, path: pathCli, absorb: absorbCli }; // not telemetry writes: they fail normally
  if (Object.hasOwn(reads, command)) {
    try { reads[command](args); return 0; }
    catch (error) { console.error(`log.mjs: ${error.message}`); if (error.code === 64) console.error(usage()); return error.code === 2 || error.code === 64 ? error.code : 1; }
  }
  const strict = strictEnv();
  try {
    if (command === "collect-usage") { if (!disabled()) collectUsageCli(args); return 0; }
    const sub = SUBCOMMANDS[command];
    if (!sub) throw usageError(`unknown subcommand '${command}'`);
    if (disabled()) return 0;
    const { echo, also = [], ...fields } = sub.build(args);
    const event = writeEvent(buildEvent(fields));
    if (echo) console.log(JSON.stringify(event));
    for (const { echo: _e, also: _a, ...extra } of also) writeEvent(buildEvent(extra));
    return 0;
  } catch (error) {
    if (strict) { console.error(`log.mjs: ${error.message}`); if (error.code === 64) console.error(usage()); return error.code === 64 ? 64 : 1; }
    console.error(`log.mjs: warning: event not recorded: ${error.message}`);
    return 0;
  }
}

const isMain = () => { try { return realpathSync(process.argv[1]) === fileURLToPath(import.meta.url); } catch { return false; } };
if (isMain()) process.exitCode = main(process.argv.slice(2));
