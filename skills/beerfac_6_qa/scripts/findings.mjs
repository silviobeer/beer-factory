#!/usr/bin/env node
// findings.mjs — the SOLE write path to stage-local findings.json files.
//
// Stage-local findings ledgers, aggregated per PROJ (CONCEPT.md §7): CodeRabbit,
// Sonar, code review, QA, merge gate, cross-review, CI, and debt markers
// all flow in here. The PR body, debt section, and reports are rendered
// FROM the selected ledgers — never maintained by hand. Plain node, no dependencies.
//
// Usage:
//   node findings.mjs add            <proj-x> <theme> [--wave N] [attribution flags]
//                                    read raw findings as JSON lines on stdin, dedupe + merge
//   node findings.mjs set-status     <proj-x> <theme> <id> <status> [fix-commit] [attribution flags]
//   node findings.mjs record-attempt <proj-x> <theme> <id>          count a fix ATTEMPT (before dispatch; basis of the 3-attempt stop rule)
//   node findings.mjs auto-defer     <proj-x> <theme>               open medium/low -> deferred (autonomy policy §8)
//   node findings.mjs queue          <proj-x> <theme>               open critical/high clustered by file (fix queue, JSON)
//   node findings.mjs stats          <proj-x> <theme>               counts by severity/status (JSON)
//   node findings.mjs harvest        <proj-x> <theme> [search-root] record `debt:` markers (the debt-marker convention, CONCEPT.md §7)
//                                    as `deferred` debt findings; same dedupe as add. search-root defaults to <app_root>/src
//                                    (pass . for the whole repo); zero markers or a missing root is not an error.
//
// Raw input record (one JSON object per line):
//   required: source, severity, summary
//   optional: category, file, line, anchor, provider, wave, status, debt_marker,
//             story_id, author_role, author_model, review_axis, root_cause_phase (attribution)
//
// Attribution (all optional): which story, worker role and model wrote the defective code, which review axis
// found it and which phase caused it, so factory timeline can trace defects back. The flags
//   --story <id> --author-role <role> --author-model <model> --axis <spec|standards|security|performance|test_quality>
//   --root-cause <concept|prd|architecture|plan|implementation|tooling_env>
// fill the field on every record of an add that does not carry it itself, and on set-status set it on the finding
// (the root cause is often known only once the fix is in). A merge keeps the attribution already recorded and only
// fills the fields that were missing.
//
// Telemetry: every mutation (add, merge, reopen, harvest, set-status, record-attempt, auto-defer) emits one
// finding.lifecycle event per finding to <projects>/PROJ-<X>-<theme>/logs/events.jsonl via log.mjs, after the
// ledger is written. Best-effort: a failed event only warns (FACTORY_LOG_STRICT=1 makes it fail) and never
// changes the ledger.
//
// Dedupe key: file | anchor-or-line | category (case-insensitive). Findings
// without a semantic anchor add a stable summary fingerprint so two distinct
// concerns at the same line cannot collapse. A re-reported finding merges
// (sources appended, severity escalated) instead of duplicating.
// A re-report with status open REOPENS a previously `fixed` finding — a repair
// that did not survive re-verification must not stay green. `deferred` and
// `false-positive` are deliberate triage decisions and are NOT reopened by
// re-reports. fix_attempts counts dispatched ATTEMPTS (record-attempt), not
// successes, so the §8 three-attempt stop rule is enforceable.
//
// Concurrency: every mutation takes the project lock directory .findings.lock
// (atomic mkdir + owner file {pid, host, token}), so parallel collection
// streams cannot lose each other's writes. A live owner on this host is never
// stolen regardless of lock age; a lock is taken over via atomic rename only
// when its owner PID is provably gone (ESRCH) or, if liveness cannot be checked
// (missing/unreadable owner or another host), after 2 minutes (LOCK_ORPHAN_MS).
// A writer releases only a lock carrying its own token.
//
// Exit codes: 0 ok · 1 invalid input / unknown severity / lock timeout (nothing written) · 2 findings.json missing · 64 usage
import { readFileSync, writeFileSync, existsSync, renameSync, mkdirSync, rmSync, statSync } from "node:fs";
import { join, dirname, isAbsolute, basename } from "node:path";
import { hostname } from "node:os";
import { stageDirectory, readFindingLedgers } from "./findings-store.mjs";
import { createHash, randomBytes } from "node:crypto";
import { projectsRoot, projDir } from "./projects-root.mjs";
import { execFileSync } from "node:child_process";
import { STAGE_DIRS } from "./findings-store.mjs";

// The event writer sits next to this file in every layout; without it the ledger still works.
const { emitEvent } = await import("./log.mjs").catch((error) => {
  if (process.env.FACTORY_LOG_STRICT === "1") throw error;
  return { emitEvent: null };
});

const SEVERITY_MAP = {
  blocker: "critical", critical: "critical",
  major: "high", high: "high",
  medium: "medium", moderate: "medium",
  minor: "low", trivial: "low", low: "low", info: "low", note: "low", advisory: "low",
};
const SEVERITY_ORDER = { critical: 0, high: 1, medium: 2, low: 3 };
const STATUSES = ["open", "fixed", "deferred", "false-positive"];
const SOURCES = ["coderabbit", "sonar", "review", "qa", "merge-gate", "cross-review", "ci", "debt"];
const REVIEW_AXES = ["spec", "standards", "security", "performance", "test_quality"];
const ROOT_CAUSE_PHASES = ["concept", "prd", "architecture", "plan", "implementation", "tooling_env"];
// field -> [CLI flag, check, what]
const ATTRIBUTION = {
  story_id: ["--story", (v) => /^[A-Za-z0-9][A-Za-z0-9._:-]*$/.test(v), "a story id such as PROJ-3-PRD-1-US-2"],
  author_role: ["--author-role", (v) => /^[a-z0-9][a-z0-9_.-]*$/.test(v), "a lower-case role slug such as frontend-implementer"],
  author_model: ["--author-model", (v) => /^\S.{0,127}$/.test(v), "a model name (1-128 characters)"],
  review_axis: ["--axis", (v) => REVIEW_AXES.includes(v), REVIEW_AXES.join("|")],
  root_cause_phase: ["--root-cause", (v) => ROOT_CAUSE_PHASES.includes(v), ROOT_CAUSE_PHASES.join("|")],
};

function usage() {
  console.error(
    "Usage: findings.mjs <add|list|set-status|record-attempt|auto-defer|queue|stats|harvest> <proj-x> <theme> [args]\n" +
    "  --stage <concept|requirements|architecture|plan|implementation|qa|docs|delivery> selects the add/list location\n" +
    "  add            [--wave N] [attribution]   (raw findings as JSON lines on stdin)\n" +
    "  harvest        [search-root]   (debt: markers -> deferred debt findings)\n" +
    "  set-status     <id> <open|fixed|deferred|false-positive> [fix-commit] [attribution]\n" +
    "  attribution:   [--story ID] [--author-role ROLE] [--author-model MODEL]\n" +
    `                 [--axis ${REVIEW_AXES.join("|")}] [--root-cause ${ROOT_CAUSE_PHASES.join("|")}]\n` +
    "  record-attempt <id>\n" +
    "  auto-defer | queue | stats",
  );
  process.exit(64);
}

const [cmd, projX, theme, ...rest] = process.argv.slice(2);
if (!cmd || !projX || !theme) usage();

const proj = `PROJ-${projX}`;
const base = join(projectsRoot(), `${proj}-${theme}`);
const stageIndex = rest.indexOf("--stage");
const stage = stageIndex < 0 ? null : rest[stageIndex + 1];
if (stageIndex >= 0) {
  if (!stage || stage.startsWith("--")) usage();
  rest.splice(stageIndex, 2);
}
let target;
try { target = join(stageDirectory(base, stage ?? "implementation"), "findings.json"); }
catch (error) { fail(error.message); }
// Attribution flags (add and set-status only), validated before anything is read or written.
const attributionFlags = {};
for (const [field, [flag, check, what]] of Object.entries(ATTRIBUTION)) {
  const index = rest.indexOf(flag);
  if (index < 0) continue;
  if (cmd !== "add" && cmd !== "set-status") usage();
  const value = rest[index + 1];
  if (value === undefined || value.startsWith("--")) usage();
  if (!check(value)) fail(`${flag} must be ${what}, got '${value}' — nothing written`);
  attributionFlags[field] = value;
  rest.splice(index, 2);
}
let origins = new Map(), originals = new Map();
const now = new Date().toISOString();

function fail(msg) { console.error(`findings.mjs: ${msg}`); process.exit(1); }

const sleepMs = (ms) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);

// Mutations run under the project lock directory .findings.lock (atomic mkdir)
// with its owner in .findings.lock/owner ({pid, host, token}), written right
// after mkdir (tmp file + rename, so a reader never sees half of it). A waiter
// takes the lock over only from a writer that is provably gone: an owner on
// this host whose pid no longer exists (kill 0: ESRCH). A live owner is never
// taken over, however long it holds the lock. Only where liveness cannot be
// checked (no readable owner or another host) does lock age decide
// (LOCK_ORPHAN_MS). Takeover uses atomic rename (one waiter wins); a writer
// releases only a lock carrying its own token.
const LOCK_ORPHAN_MS = 120000, LOCK_OWNER = "owner";
const heldLocks = new Map(); // lock dir -> token
let exitHookInstalled = false;
function installExitHook() {
  if (exitHookInstalled) return;
  exitHookInstalled = true;
  // process.exit() inside fn() (e.g. via fail()) skips finally blocks; release any lock this process still holds.
  process.on("exit", () => { for (const [lock, token] of heldLocks) releaseLock(lock, token); });
}

function readOwner(lock) {
  try {
    const owner = JSON.parse(readFileSync(join(lock, LOCK_OWNER), "utf8"));
    return isObject(owner) && Number.isInteger(owner.pid) && owner.pid > 0 && typeof owner.host === "string" && typeof owner.token === "string" ? owner : null;
  } catch { return null; }
}
function ownerGone(owner, mtimeMs) {
  if (!owner || owner.host !== hostname()) return Date.now() - mtimeMs > LOCK_ORPHAN_MS;
  try { process.kill(owner.pid, 0); return false; } catch (error) { return error.code === "ESRCH"; } // EPERM: alive, not ours
}
// true: the lock is gone or was taken over (retry the mkdir at once); false: a live writer holds it (wait).
function takeOverOrphan(lock) {
  let before;
  try { before = statSync(lock); } catch { return true; }
  const owner = readOwner(lock);
  if (!ownerGone(owner, before.mtimeMs)) return false;
  const stale = `${lock}.stale-${process.pid}-${randomBytes(3).toString("hex")}`;
  try { renameSync(lock, stale); } catch { return true; } // another waiter was first
  // Between the check and the rename another waiter may have taken the orphan over and a new writer the lock: then the
  // renamed directory is that live lock, handed back (should the path be taken again meanwhile, that writer's lock is
  // lost, and its release, finding another token, leaves the new lock alone).
  let after;
  try { after = statSync(stale); } catch { return true; }
  if (after.ino !== before.ino || readOwner(stale)?.token !== owner?.token) {
    try { renameSync(stale, lock); return false; } catch { /* taken again */ }
  }
  try { rmSync(stale, { recursive: true, force: true }); } catch { /* someone else's leftovers */ }
  return true;
}
function releaseLock(lock, token) {
  heldLocks.delete(lock);
  if (readOwner(lock)?.token !== token) return; // no longer ours: never remove another writer's lock
  try { rmSync(lock, { recursive: true, force: true }); } catch { /* already released */ }
}

function withLock(fn) {
  const lock = join(base, ".findings.lock");
  const rawTimeout = process.env.FACTORY_FINDINGS_LOCK_TIMEOUT_MS;
  const configured = rawTimeout === undefined || rawTimeout === "" ? 15000 : Number(rawTimeout);
  const waitMs = Number.isFinite(configured) && configured >= 0 ? configured : 15000;
  const deadline = Date.now() + waitMs;
  installExitHook();
  for (;;) {
    try { mkdirSync(lock); break; }
    catch (e) {
      if (e.code === "ENOENT") fail(`${base} does not exist — wrong proj/theme?`);
      if (e.code !== "EEXIST") fail(`could not create ledger lock ${lock}: ${e.message}`);
      if (takeOverOrphan(lock)) continue;
      if (Date.now() > deadline) fail(`could not acquire ledger lock within ${waitMs}ms (held by a live writer?)`);
      sleepMs(5 + Math.floor(Math.random() * 20));
    }
  }
  const token = randomBytes(8).toString("hex");
  try {
    const tmp = join(lock, `${LOCK_OWNER}.tmp`);
    writeFileSync(tmp, JSON.stringify({ pid: process.pid, host: hostname(), token }));
    renameSync(tmp, join(lock, LOCK_OWNER));
  } catch (error) {
    try { rmSync(lock, { recursive: true, force: true }); } catch { /* best effort */ }
    fail(`could not write lock owner in ${lock}: ${error.message}`);
  }
  heldLocks.set(lock, token);
  try { return fn(); } finally { releaseLock(lock, token); }
}

function load({ mustExist = false } = {}) {
  let entries;
  try {
    target = join(stageDirectory(base, stage ?? "implementation"), "findings.json");
    entries = readFindingLedgers(base);
  } catch (error) { fail(error.message); }
  if (mustExist && !entries.length) { console.error(`findings.mjs: no findings ledger in ${base}`); process.exit(2); }
  origins = new Map(); originals = new Map();
  for (const { file, ledger } of entries) {
    originals.set(file, JSON.stringify(ledger.findings));
    for (const finding of ledger.findings) origins.set(finding.id, file);
  }
  return { proj, updated_at: now, findings: entries.flatMap(({ ledger }) => ledger.findings) };
}

// Every record must satisfy the findings.schema.json contract before it
// reaches disk — an agent writing a malformed record fails loudly at write
// time, not silently at render time.
function validateLedger(ledger) {
  if (!/^PROJ-\d+$/.test(ledger.proj ?? "")) fail(`invalid ledger proj '${ledger.proj}' — nothing written`);
  if (!Array.isArray(ledger.findings)) fail("ledger findings is not an array — nothing written");
  for (const f of ledger.findings) {
    for (const req of ["id", "source", "severity", "status", "category", "summary", "created_at"])
      if (!f[req]) fail(`invalid record '${f.id ?? "?"}': missing ${req} — nothing written`);
    if (!(f.severity in SEVERITY_ORDER)) fail(`invalid record '${f.id}': severity '${f.severity}' — nothing written`);
    if (!STATUSES.includes(f.status)) fail(`invalid record '${f.id}': status '${f.status}' — nothing written`);
    for (const [field, [, check, what]] of Object.entries(ATTRIBUTION))
      if (f[field] != null && (typeof f[field] !== "string" || !check(f[field]))) fail(`invalid record '${f.id}': ${field} must be ${what} — nothing written`);
  }
}

// --- telemetry: one finding.lifecycle event per changed finding, after the ledger write -----------------------------
const stageOf = (finding) => {
  if (stage) return stage;
  const directory = basename(dirname(origins.get(finding.id) ?? target));
  return Object.keys(STAGE_DIRS).find((key) => STAGE_DIRS[key] === directory) ?? "implementation";
};
const STEP_OF_STAGE = { concept: "1", requirements: "2", architecture: "3", plan: "4", implementation: "5", qa: "6", docs: "7", delivery: "8" };
const pending = [];
function lifecycle(action, finding, fromStatus, extra = {}) {
  const data = { action, from_status: fromStatus, to_status: finding.status, severity: finding.severity, stage: stageOf(finding),
    source: finding.source, category: finding.category, ...extra };
  for (const field of Object.keys(ATTRIBUTION)) if (finding[field] != null) data[field] = finding[field];
  if (fromStatus == null) delete data.from_status;
  const refs = { finding_id: finding.id };
  if (finding.story_id) refs.story_id = finding.story_id;
  if (finding.fix_commit) refs.commit = finding.fix_commit;
  pending.push({ data, refs, wave: Number.isInteger(finding.wave) && finding.wave >= 1 ? finding.wave : undefined });
}
function flushEvents() {
  if (!emitEvent || pending.length === 0) return;
  // Before P0 there is no state.json to derive the step from: the ledger's stage names it.
  const preRun = !existsSync(join(base, "state.json"));
  try {
    for (const { data, refs, wave } of pending.splice(0)) {
      emitEvent({ proj: projX, theme, type: "finding.lifecycle", status: data.to_status === "deferred" ? "deferred" : "ok",
        ...(preRun && { step: STEP_OF_STAGE[data.stage] }), ...(wave !== undefined && { wave }), data, refs });
    }
  } catch (error) { // only under FACTORY_LOG_STRICT=1; the ledger is already written
    console.error(`findings.mjs: event not recorded: ${error.message}`);
    process.exitCode = 1;
  }
}

function save(ledger) {
  validateLedger(ledger);
  const groups = new Map();
  for (const finding of ledger.findings) {
    const file = origins.get(finding.id) ?? target;
    if (!groups.has(file)) groups.set(file, []);
    groups.get(file).push(finding);
  }
  for (const [file, findings] of groups) {
    if (originals.get(file) === JSON.stringify(findings)) continue;
    mkdirSync(dirname(file), { recursive: true });
    const tmp = join(dirname(file), `.findings.${process.pid}.tmp`);
    writeFileSync(tmp, JSON.stringify({ proj, updated_at: now, findings }, null, 2) + "\n");
    renameSync(tmp, file);
  }
}

const summaryFingerprint = (summary) => createHash("sha256")
  .update(String(summary ?? "").trim().replace(/\s+/g, " ").toLowerCase())
  .digest("hex")
  .slice(0, 16);

const dedupeKey = (f) => {
  const location = f.anchor ?? (f.line != null ? String(f.line) : null);
  const discriminator = f.anchor ? location : `${location ?? ""}|summary:${summaryFingerprint(f.summary)}`;
  return [f.file ?? "", discriminator, f.category ?? "general"].join("|").toLowerCase();
};

const nextId = (findings) => {
  const max = findings.reduce((m, f) => {
    const n = Number((f.id ?? "").split("-").pop());
    return Number.isFinite(n) && n > m ? n : m;
  }, 0);
  return `F-${proj}-${String(max + 1).padStart(3, "0")}`;
};

function findOrFail(ledger, id) {
  const f = ledger.findings.find((x) => x.id === id);
  if (!f) fail(`no finding with id '${id}'`);
  return f;
}

function defaultHarvestRoot() {
  const config = join(base, "3-4_plan", "wave-gate-config.json");
  const appRoot = existsSync(config) ? JSON.parse(readFileSync(config, "utf8")).app_root ?? "." : ".";
  if (typeof appRoot !== "string" || !appRoot.trim() || isAbsolute(appRoot) || appRoot.split(/[\\/]/).includes("..")) {
    fail("app_root must be a relative path without '..'");
  }
  if (!existsSync(appRoot) || !statSync(appRoot).isDirectory()) fail(`app_root '${appRoot}' is not a directory`);
  return join(appRoot, "src");
}

// One raw debt finding per `debt:` marker; the summary is `debt: ` + the marker text.
function harvestLines(root) {
  if (!(existsSync(root) && statSync(root).isDirectory())) { console.log(`findings.mjs: search root '${root}' does not exist — nothing to harvest`); process.exit(0); }
  let matches = "";
  try {
    matches = execFileSync("grep", ["-R", "-n", "-I", "-E", "debt:", root, "--exclude-dir=.git", "--exclude-dir=node_modules", "--exclude-dir=specs"],
      { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"], maxBuffer: 64 * 1024 * 1024 });
  } catch (error) {
    // grep exits 1 without a match, 2 on unreadable files: use what it found; but never a truncated scan
    if (error.code === "ENOBUFS" || error.code === "ERR_CHILD_PROCESS_STDIO_MAXBUFFER") fail("harvest found more than 64 MiB of markers — narrow the search root");
    matches = error.stdout ?? "";
  }
  const found = matches.split("\n").map((l) => /^(.+):(\d+):(.*)$/.exec(l)).filter(Boolean);
  if (found.length === 0) { console.log(`findings.mjs: no debt: markers under ${root}`); process.exit(0); }
  return found.map(([, file, line, text]) => {
    const note = /debt:\s*(.*)/.exec(text)?.[1] ?? text;
    return JSON.stringify({
      source: "debt", severity: "low", status: "deferred", category: "debt",
      summary: `debt: ${note.startsWith(" ") ? note.slice(1) : note}`, file, line: Number(line), debt_marker: note,
    });
  });
}

if (cmd === "add" || cmd === "harvest") {
  const waveIdx = cmd === "add" ? rest.indexOf("--wave") : -1;
  const wave = waveIdx >= 0 ? Number(rest[waveIdx + 1]) : undefined;
  if (waveIdx >= 0 && !Number.isInteger(wave)) fail("--wave must be an integer — nothing written");
  const lines = cmd === "harvest"
    ? harvestLines(rest[0] ?? defaultHarvestRoot())
    : readFileSync(0, "utf8").split("\n").map((l) => l.trim()).filter(Boolean);
  if (lines.length === 0) fail("add requires at least one JSON finding on stdin — nothing written");

  // Parse and validate BEFORE taking the lock, so bad input cannot stall writers.
  const incomingRecords = lines.map((line) => {
    let rec;
    try { rec = JSON.parse(line); } catch { fail(`not valid JSON: ${line}`); }
    if (!rec || typeof rec !== "object" || Array.isArray(rec)) fail(`finding must be a JSON object: ${line}`);
    for (const req of ["source", "severity", "summary"]) {
      if (typeof rec[req] !== "string" || rec[req].trim() === "") {
        fail(`missing or invalid required field '${req}': ${line}`);
      }
    }
    for (const field of ["category", "file", "anchor", "provider", "debt_marker"]) {
      if (rec[field] != null && typeof rec[field] !== "string") {
        fail(`optional field '${field}' must be a string or null: ${line}`);
      }
    }
    if (rec.line != null && !Number.isInteger(rec.line)) fail(`optional field 'line' must be an integer or null: ${line}`);
    if (!SOURCES.includes(rec.source)) fail(`unknown source '${rec.source}' (known: ${SOURCES.join(", ")})`);
    const severity = SEVERITY_MAP[String(rec.severity).toLowerCase()];
    if (!severity) fail(`unknown severity '${rec.severity}' (mapping table in findings.mjs)`);
    const status = rec.status ?? "open";
    if (!STATUSES.includes(status)) fail(`unknown status '${rec.status}'`);
    if (rec.provider != null && !["claude", "codex"].includes(rec.provider)) fail(`unknown provider '${rec.provider}'`);
    const attribution = {};
    for (const [field, [, check, what]] of Object.entries(ATTRIBUTION)) {
      const value = rec[field] ?? attributionFlags[field];
      if (value == null) continue;
      if (typeof value !== "string" || !check(value)) fail(`optional field '${field}' must be ${what}: ${line}`);
      attribution[field] = value;
    }
    return {
      source: rec.source, severity, status,
      category: rec.category ?? "general", summary: rec.summary,
      ...(rec.file && { file: rec.file }),
      ...(rec.line != null && { line: Number(rec.line) }),
      ...(rec.anchor && { anchor: rec.anchor }),
      ...(rec.provider && { provider: rec.provider }),
      ...(rec.debt_marker && { debt_marker: rec.debt_marker }),
      ...(wave != null && { wave }),
      ...attribution,
    };
  });

  withLock(() => {
    const ledger = load();
    const byKey = new Map(ledger.findings.filter(f => (origins.get(f.id) ?? target) === target || (!stage && origins.get(f.id) === join(base, "findings.json"))).map((f) => [dedupeKey(f), f]));
    let added = 0, merged = 0, reopened = 0, changed = false;

    for (const incoming of incomingRecords) {
      const existing = byKey.get(dedupeKey(incoming));
      if (existing) {
        const sources = existing.sources ?? [existing.source];
        if (!sources.includes(incoming.source)) {
          existing.sources = [...sources, incoming.source];
          existing.updated_at = now;
          changed = true;
        }
        if (SEVERITY_ORDER[incoming.severity] < SEVERITY_ORDER[existing.severity]) {
          existing.severity = incoming.severity;
          existing.updated_at = now;
          changed = true;
        }
        // Attribution already recorded stays; a re-report only fills what was missing.
        for (const field of Object.keys(ATTRIBUTION)) {
          if (existing[field] == null && incoming[field] != null) { existing[field] = incoming[field]; existing.updated_at = now; changed = true; }
        }
        // A fresh OPEN report against a `fixed` finding means the repair did
        // not survive re-verification — reopen it. deferred/false-positive
        // are deliberate triage decisions and stay untouched.
        const fromStatus = existing.status;
        if (existing.status === "fixed" && incoming.status === "open") {
          existing.status = "open";
          existing.updated_at = now;
          existing.reopen_count = (existing.reopen_count ?? 0) + 1;
          reopened++;
          changed = true;
          lifecycle("reopen", existing, fromStatus, { reported_by: incoming.source, reopen_count: existing.reopen_count });
        } else {
          lifecycle("merge", existing, fromStatus, { reported_by: incoming.source });
        }
        merged++;
      } else {
        const record = { id: nextId(ledger.findings), ...incoming, fix_attempts: 0, created_at: now };
        ledger.findings.push(record);
        byKey.set(dedupeKey(record), record);
        added++; changed = true;
        lifecycle(cmd, record, null);
      }
    }

    if (changed) save(ledger);
    const reopenNote = reopened > 0 ? `, ${reopened} REOPENED (fix did not survive re-report)` : "";
    console.log(`findings.mjs: ${added} added, ${merged} deduped${reopenNote} (${ledger.findings.length} total)`);
  });
  flushEvents();
} else if (cmd === "set-status") {
  const [id, status, fixCommit] = rest;
  if (!id || !STATUSES.includes(status)) usage();
  withLock(() => {
    const ledger = load({ mustExist: true });
    const f = findOrFail(ledger, id);
    const fromStatus = f.status;
    if (status === "fixed" && f.status !== "fixed") f.fixed_at = now;
    f.status = status;
    f.updated_at = now;
    if (fixCommit) f.fix_commit = fixCommit;
    Object.assign(f, attributionFlags);
    save(ledger);
    lifecycle("set-status", f, fromStatus, { fix_attempts: f.fix_attempts ?? 0 });
    console.log(`findings.mjs: ${id} -> ${status}`);
  });
  flushEvents();
} else if (cmd === "record-attempt") {
  const [id] = rest;
  if (!id) usage();
  withLock(() => {
    const ledger = load({ mustExist: true });
    const f = findOrFail(ledger, id);
    f.fix_attempts = (f.fix_attempts ?? 0) + 1;
    f.updated_at = now;
    save(ledger);
    lifecycle("record-attempt", f, f.status, { fix_attempts: f.fix_attempts });
    console.log(`findings.mjs: ${id} fix_attempts=${f.fix_attempts}${f.fix_attempts >= 3 ? " — 3-attempt cap reached: stop condition on next failure (§8)" : ""}`);
  });
  flushEvents();
} else if (cmd === "auto-defer") {
  withLock(() => {
    const ledger = load({ mustExist: true });
    let n = 0;
    for (const f of ledger.findings) {
      if (f.status === "open" && (f.severity === "medium" || f.severity === "low")) {
        f.status = "deferred";
        f.updated_at = now;
        n++;
        lifecycle("auto-defer", f, "open");
      }
    }
    if (n > 0) save(ledger);
    console.log(`findings.mjs: ${n} medium/low findings auto-deferred (decided at Checkpoint 2, not mid-run)`);
  });
  flushEvents();
} else if (cmd === "list") {
  const ledger = load();
  if (stage) ledger.findings = ledger.findings.filter(f => origins.get(f.id) === target);
  console.log(JSON.stringify(ledger, null, 2));
} else if (cmd === "queue") {
  const ledger = load({ mustExist: true });
  const open = ledger.findings.filter(
    (f) => f.status === "open" && (f.severity === "critical" || f.severity === "high"),
  );
  const clusters = new Map();
  for (const f of open) {
    const k = f.file ?? "(no file)";
    if (!clusters.has(k)) clusters.set(k, []);
    clusters.get(k).push(f);
  }
  const queue = [...clusters.entries()]
    .map(([fileKey, findings]) => ({
      file: fileKey,
      max_severity: findings.reduce((m, f) => (SEVERITY_ORDER[f.severity] < SEVERITY_ORDER[m] ? f.severity : m), "high"),
      findings: findings.map((f) => f.id),
    }))
    .sort((a, b) => SEVERITY_ORDER[a.max_severity] - SEVERITY_ORDER[b.max_severity] || a.file.localeCompare(b.file));
  console.log(JSON.stringify(queue, null, 2));
} else if (cmd === "stats") {
  const ledger = load({ mustExist: true });
  const count = (fn) =>
    ledger.findings.reduce((acc, f) => { const k = fn(f); acc[k] = (acc[k] ?? 0) + 1; return acc; }, {});
  const stats = {
    total: ledger.findings.length,
    by_severity: count((f) => f.severity),
    by_status: count((f) => f.status),
    open_blocking: ledger.findings.filter(
      (f) => f.status === "open" && (f.severity === "critical" || f.severity === "high"),
    ).length,
  };
  console.log(JSON.stringify(stats, null, 2));
} else {
  usage();
}
