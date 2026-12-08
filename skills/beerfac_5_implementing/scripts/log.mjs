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
//   envelope flags: [--step S] [--phase P] [--wave N] [--status S] [--duration-ms MS] [--span ID] [--parent ID]
//                   [--run-id ID] [--actor JSON] [--refs JSON] [--echo]   (--echo prints the written line)
//   collect-usage (real per-worker API usage) is not part of this version; it registers in SUBCOMMANDS below.
//
// Writing is non-blocking: any failure (bad input, missing PROJ folder, lock timeout, disk error) prints a warning on
// stderr and exits 0, so telemetry can never stop a gate. FACTORY_LOG_STRICT=1 turns every failure into exit 1
// (usage errors: 64). FACTORY_LOG=off makes every write a no-op. query is a read and fails normally (1, usage 64).
//
// Auto-filled when not given: phase from state.json; step from the phase (CP1 approved, P0 to P5 -> 5, P6..P8 -> 6..8);
// wave from .waves.current in P5; run_id from FACTORY_RUN_ID.
// Every string is scrubbed before the write: tokens (sk-…, ghp_…, github_pat_…, glpat-…, xox?-…, AKIA…, JWTs,
// Bearer …, key=value secrets, values of secret-named environment variables) become [REDACTED]; the worktree becomes
// <worktree>, the projects folder outside the working directory <projects>, the working directory a relative path, $HOME ~.
// The projects folder is the one projects-root.mjs resolves (FACTORY_PROJECTS_DIR, else specs/ in the working directory).
//
// Concurrency: a lock directory logs/.events.lock (atomic mkdir, as factory findings does; a lock older than 10s is
// stolen by an atomic rename). Under the lock one write(2) of the whole line on an O_APPEND descriptor, then fsync; a
// torn last line from a crashed writer is closed with a newline first, and readers skip lines that do not parse.
//
// In-process API for the other Node helpers (same folder in every layout: import from "./log.mjs"):
//   emitEvent(fields, { strict }) -> event | null      buildEvent(fields) -> event (throws)      validateEvent(event) -> errors[]
//   readEvents(projX, theme, filters) -> events[]      loopClosedData(opts) -> data      scrub(value) -> value
import { closeSync, existsSync, fstatSync, fsyncSync, lstatSync, mkdirSync, openSync, readFileSync, readSync,
  realpathSync, renameSync, rmdirSync, statSync, writeSync } from "node:fs";
import { join, resolve, sep } from "node:path";
import { homedir } from "node:os";
import { randomBytes } from "node:crypto";
import { fileURLToPath } from "node:url";
import { projectsRoot } from "./projects-root.mjs";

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
export const eventsPath = (x, theme) => join(projBase(x, theme), "logs", "events.jsonl");

function readState(base) {
  try { return JSON.parse(readFileSync(join(base, "state.json"), "utf8")); } catch { return null; }
}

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
    case "worker.usage": need("worker_id"); str("worker_id"); break;
    case "lane.completed": need("lane"); str("lane"); int("exit_code"); break;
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
    cap_hit: isCount(cap) && cap > 0 && isCount(used) && used >= cap && !["first_pass", "resolved"].includes(outcome),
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
  const wave = fields.wave ?? (phase === "P5" && Number.isInteger(state?.waves?.current) && state.waves.current >= 1 ? state.waves.current : undefined);
  if (wave !== undefined) event.wave = wave;
  for (const key of ["span_id", "parent_span_id"]) if (fields[key] !== undefined) event[key] = fields[key];
  event.actor = fields.actor ?? { kind: "script", provider: "local" };
  event.type = fields.type;
  event.status = fields.status ?? "ok";
  if (fields.duration_ms !== undefined) event.duration_ms = fields.duration_ms;
  event.data = fields.data ?? {};
  if (fields.refs !== undefined) event.refs = fields.refs;
  for (const key of Object.keys(fields)) if (!ENVELOPE_KEYS.includes(key)) throw new LogError(`unknown envelope field '${key}'`);
  const scrubbed = scrub(event, { worktree: typeof state?.worktree === "string" ? state.worktree : undefined, projects: projectsRoot() });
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

function appendLine(base, line) {
  if (!existsSync(base) || !statSync(base).isDirectory()) throw new LogError(`${base} does not exist — wrong proj/theme?`);
  const dir = join(base, "logs"), file = join(dir, "events.jsonl");
  refuseSymlink(dir);
  mkdirSync(dir, { recursive: true });
  refuseSymlink(file);
  withLock(dir, () => {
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
      const bytes = Buffer.from(`${prefix}${line}\n`, "utf8");
      let written = 0;
      while (written < bytes.length) written += writeSync(fd, bytes, written, bytes.length - written);
      fsyncSync(fd);
    } finally { closeSync(fd); }
    if (created) { try { const dfd = openSync(dir, "r"); try { fsyncSync(dfd); } finally { closeSync(dfd); } } catch { /* best effort */ } }
  });
}

export function writeEvent(event) {
  const errors = validateEvent(event);
  if (errors.length) throw new LogError(`invalid ${event?.type ?? "event"}: ${errors.join("; ")}`);
  const line = JSON.stringify(event);
  if (Buffer.byteLength(line) > MAX_LINE) throw new LogError(`event of ${Buffer.byteLength(line)} bytes exceeds ${MAX_LINE}`);
  appendLine(projBase(event.proj, event.theme), line);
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
  const base = projBase(x, theme);
  if (!existsSync(base)) throw new LogError(`${base} does not exist — wrong proj/theme?`, 2);
  const types = filters.type === undefined ? null : [].concat(filters.type).flatMap(t => String(t).split(",")).filter(Boolean);
  const since = filters.since === undefined ? null : Date.parse(filters.since);
  if (filters.since !== undefined && Number.isNaN(since)) throw new LogError(`--since '${filters.since}' is not a date`, 64);
  const file = join(base, "logs", "events.jsonl");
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
      return { proj: x, theme, type: "worker.lifecycle", ...envelope(flags, { status, actor: LEAD, refs }), data, echo: flags["--echo"] };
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
    "Usage: factory log <emit|worker|recovery|loop|query> <proj-x> <theme> …",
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
    "  query    <X> <theme> [--type T[,T…]] [--wave N] [--phase P] [--step S] [--status S] [--since ISO] [--json]",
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

function main(argv) {
  const [command, ...args] = argv;
  if (!command || command === "-h" || command === "--help") { console.error(usage()); return command ? 0 : 64; }
  if (command === "query") {
    try { query(args); return 0; }
    catch (error) { console.error(`log.mjs: ${error.message}`); if (error.code === 64) console.error(usage()); return error.code === 2 || error.code === 64 ? error.code : 1; }
  }
  const strict = strictEnv();
  try {
    const sub = SUBCOMMANDS[command];
    if (!sub) throw usageError(`unknown subcommand '${command}'`);
    if (disabled()) return 0;
    const { echo, ...fields } = sub.build(args);
    const event = writeEvent(buildEvent(fields));
    if (echo) console.log(JSON.stringify(event));
    return 0;
  } catch (error) {
    if (strict) { console.error(`log.mjs: ${error.message}`); if (error.code === 64) console.error(usage()); return error.code === 64 ? 64 : 1; }
    console.error(`log.mjs: warning: event not recorded: ${error.message}`);
    return 0;
  }
}

const isMain = () => { try { return realpathSync(process.argv[1]) === fileURLToPath(import.meta.url); } catch { return false; } };
if (isMain()) process.exitCode = main(process.argv.slice(2));
