#!/usr/bin/env node
// Synchronize the P0 helper inventory; never overwrite an unreviewed local edit.
import fs from "node:fs";
import path from "node:path";
import os from "node:os";
import { fileURLToPath } from "node:url";
import { createHash, randomBytes } from "node:crypto";
import { execFileSync } from "node:child_process";

const inventory = [
  ...["render-debt-map.mjs", "debt-graph.mjs", "debt-markdown.mjs", "debt-view.html"].map(name => [`beerfac_factory/scripts/${name}`, `scripts/${name}`]),
  ...["checkpoint","plan","implement","validate","document"].map(name =>
    [`beerfac_4-dev/subskills/${name}.md`, `templates/dev/subskills/${name}.md`]),
  ...["gate","wave-contract","review-evidence","qa","documentation","testing-antipatterns","planning"].map(name =>
    [`beerfac_4-dev/references/${name}.md`, `templates/dev/references/${name}.md`]),
  ["beerfac_status/scripts/dev-status.mjs", "scripts/dev-status.mjs"],
  ...["browser","delivery","evidence","gate","next","plan-check","run","worker","worktree"].map(name =>
    [`beerfac_4-dev/scripts/dev-${name}.mjs`, `scripts/dev-${name}.mjs`]),
  ["beerfac_2_write-prd/scripts/validate-prds.mjs", "scripts/validate-prds.mjs"],
  ["beerfac_3_architecture/scripts/validate-architecture.mjs", "scripts/validate-architecture.mjs"],
  ...["validate-wave-plan.mjs", "document-parser.mjs"].map(name => [`beerfac_4-dev/scripts/${name}`, `scripts/${name}`]),
  ["beerfac_3_architecture/scripts/architecture-parser.mjs", "scripts/architecture-parser.mjs"],
  ...["validate-concept.mjs", "proj-questions.mjs"].map(name => [`beerfac_1_concept/scripts/${name}`, `scripts/${name}`]),
  ...["factory", "factory-env.sh", "projects.sh"].map(name => [`beerfac_factory/scripts/${name}`, `scripts/${name}`]),
  ...["render.mjs", "render-pr-map.mjs", "compile-context.mjs", "story-slice.mjs", "state.sh", "preflight.sh", "env-local.sh", "projects-root.mjs", "compat.sh", "worktree.sh", "migration-drift-check.sh", "sync-framework.mjs", "log.mjs"].map(name => [`beerfac_4-dev/scripts/${name}`, `scripts/${name}`]),
  ...["backend-implementer", "explore", "frontend-implementer", "implementer", "micro-fixer", "reviewer"].map(name => [`beerfac_4-dev/manifests/roles/${name}.md`, `templates/roles/${name}.md`]),
  ...["decisions", "morning-report", "stop-report"].map(name => [`beerfac_4-dev/templates/${name}.md.tmpl`, `templates/${name}.md.tmpl`]),
  ...["cross-review.sh", "review-with-claude.sh", "review-with-codex.sh"].map(name => [`beerfac_cross-review/scripts/${name}`, `scripts/${name}`]),
  ["beerfac_cross-review/templates/cross-review-prompt.md.tmpl", "templates/cross-review-prompt.md.tmpl"],
  ["beerfac_4-dev/scripts/findings.mjs", "scripts/findings.mjs"],
  ["beerfac_4-dev/scripts/findings-store.mjs", "scripts/findings-store.mjs"],
  ["beerfac_4-dev/scripts/risk-check.sh", "scripts/risk-check.sh"],
  ["beerfac_4-dev/scripts/curation.sh", "scripts/curation.sh"],
  ["beerfac_4-dev/templates/agent-md-entry.md.tmpl", "templates/agent-md-entry.md.tmpl"],
  ["beerfac_4-dev/scripts/delivery.sh", "scripts/delivery.sh"],
  ["beerfac_4-dev/templates/pr-body.md.tmpl", "templates/pr-body.md.tmpl"],
  ...["wave-gate.sh", "quality.mjs", "gen-component-registry.mjs", "timeline.mjs"].map(name => [`beerfac_4-dev/scripts/${name}`, `scripts/${name}`]),
];

function safePath(root, relative) {
  let current = root;
  for (const part of relative.split("/")) {
    if (!part || part === "." || part === "..") throw new Error(`invalid managed path: ${relative}`);
    current = path.join(current, part);
    if (fs.lstatSync(current, { throwIfNoEntry: false })?.isSymbolicLink()) {
      throw new Error(`refusing managed symlink: ${current}`);
    }
  }
  return current;
}

const hash = bytes => createHash("sha256").update(bytes).digest("hex");
const tempPathFor = file => path.join(path.dirname(file), `.${path.basename(file)}.tmp-${process.pid}-${randomBytes(6).toString("hex")}`);

function writeAtomic(file, bytes, mode) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const pending = tempPathFor(file);
  try {
    fs.writeFileSync(pending, bytes, mode === undefined ? { flag: "wx" } : { flag: "wx", mode });
    if (mode !== undefined) fs.chmodSync(pending, mode);
    fs.renameSync(pending, file);
  } catch (error) {
    fs.rmSync(pending, { force: true });
    throw error;
  }
}

const STALE_LOCK_MS = 120_000;
function isPidAlive(pid) {
  try { process.kill(pid, 0); return true; } catch (error) { return error.code === "EPERM"; }
}
function isStaleLock(lock) {
  const ownerPath = path.join(lock, "owner");
  try {
    const owner = JSON.parse(fs.readFileSync(ownerPath, "utf8"));
    if (Number.isInteger(owner.pid) && owner.pid > 0 && owner.host === os.hostname() && !isPidAlive(owner.pid)) return true;
  } catch { /* Missing or unreadable metadata: fall back to age-based staleness. */ }
  try {
    const stat = fs.statSync(lock);
    return Date.now() - stat.mtimeMs > STALE_LOCK_MS;
  } catch { return false; }
}
function acquireLock(lock) {
  for (let attempt = 0; attempt < 3; attempt++) {
    try {
      fs.mkdirSync(lock);
      fs.writeFileSync(path.join(lock, "owner"), JSON.stringify({ pid: process.pid, host: os.hostname(), created_at: Date.now() }) + "\n");
      return;
    } catch (error) {
      if (error.code !== "EEXIST") throw error;
      if (!isStaleLock(lock)) throw new Error(`helper sync already locked: ${lock}; remove only after confirming no sync is running`);
      const stale = `${lock}.stale-${process.pid}-${randomBytes(4).toString("hex")}`;
      try { fs.renameSync(lock, stale); fs.rmSync(stale, { recursive: true, force: true }); }
      catch (reapErr) { if (reapErr.code !== "ENOENT") throw new Error(`helper sync already locked: ${lock}; remove only after confirming no sync is running`); }
    }
  }
  throw new Error(`helper sync already locked: ${lock}; remove only after confirming no sync is running`);
}

function main() {
  let skills = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
  let target = process.cwd();
  let check = false;
  const adopted = new Set();
  const args = process.argv.slice(2);
  while (args.length) {
    const arg = args.shift();
    if (arg === "--check") check = true;
    else if (["--skills-root", "--target", "--adopt"].includes(arg) && args[0] && !args[0].startsWith("--")) {
      const value = args.shift();
      if (arg === "--skills-root") skills = path.resolve(value);
      else if (arg === "--target") target = path.resolve(value);
      else adopted.add(value);
    } else throw new Error("Usage: node <installed>/beerfac_4-dev/scripts/sync-framework.mjs [--check] [--target REPO] [--skills-root SKILLS] [--adopt PATH]...");
  }
  if (check && adopted.size) throw new Error("--check cannot adopt changes");
  for (const name of adopted) {
    if (!inventory.some(([, destination]) => destination === name)) throw new Error(`not a managed path: ${name}`);
  }
  target = fs.realpathSync(target);
  skills = fs.realpathSync(skills);
  if (!fs.existsSync(path.join(skills, "beerfac_4-dev/scripts/sync-framework.mjs"))) throw new Error("invoke the installed synchronizer, or supply --skills-root pointing to an installed skill tree");
  const git = (...command) => execFileSync("git", command, { cwd: target, encoding: "utf8" }).trim();
  if (fs.realpathSync(git("rev-parse", "--show-toplevel")) !== target) throw new Error("target must be the Git worktree root");
  const signature = file => fs.existsSync(file) ? hash(fs.readFileSync(file)) : null;
  const lock = check ? null : git("rev-parse", "--path-format=absolute", "--git-path", "factory-helper-sync.lock");
  if (lock) acquireLock(lock);
  try {
    const manifestPath = safePath(target, ".factory-helpers.json");
    const previous = fs.existsSync(manifestPath) ? JSON.parse(fs.readFileSync(manifestPath, "utf8")) : { version: 1, files: {} };
    if (previous.version !== 1 || !previous.files || typeof previous.files !== "object" || Array.isArray(previous.files)) throw new Error("invalid .factory-helpers.json");
    const next = { version: 1, files: {} };
    const updates = [], conflicts = [];
    for (const [source, destination] of inventory) {
      const from = safePath(skills, source), to = safePath(target, destination);
      if (!fs.statSync(from).isFile()) throw new Error(`installed helper missing: ${source}`);
      const bytes = fs.readFileSync(from);
      const sourceHash = hash(bytes), localHash = signature(to), old = previous.files[destination];
      const oldIsValid = old && old.source === source && /^[a-f0-9]{64}$/.test(old.source_hash) && /^[a-f0-9]{64}$/.test(old.local_hash);
      const unchanged = oldIsValid && old.local_hash === localHash;
      const reviewed = unchanged && old.source_hash === sourceHash;
      const replaceable = localHash === null || localHash === sourceHash || (unchanged && old.local_hash === old.source_hash);
      if (adopted.has(destination) && localHash === null) throw new Error(`cannot adopt missing file: ${destination}`);
      if (!replaceable && !reviewed && !adopted.has(destination)) {
        conflicts.push(`${destination} (${oldIsValid && old.source_hash !== sourceHash ? "upstream changed; reconcile local adaptation" : "untracked or modified local copy"})`);
        continue;
      }
      const keepLocal = adopted.has(destination) || !replaceable;
      const mode = fs.statSync(from).mode & 0o777;
      // Git tracks owner-execute only; group/other execute drift does not change its file mode.
      const needsCopy = !keepLocal && (localHash !== sourceHash || (fs.statSync(to).mode & 0o100) !== (mode & 0o100));
      if (needsCopy) updates.push({ bytes, to, mode, expected: localHash });
      next.files[destination] = { source, source_hash: sourceHash, local_hash: keepLocal ? localHash : sourceHash };
    }
    if (conflicts.length) {
      throw new Error(`no files changed; reconcile these helpers:\n${conflicts.join("\n")}\nCompare with the installed source. After merging and testing an adaptation, rerun with --adopt <path> for each reviewed file. Do not adopt an outdated copy merely to bypass this check.`);
    }
    const serialized = JSON.stringify(next, null, 2) + "\n";
    const manifestChanged = !fs.existsSync(manifestPath) || fs.readFileSync(manifestPath, "utf8") !== serialized;
    if (check) {
      if (updates.length || manifestChanged) throw new Error(`helper refresh required (${updates.length} files; manifest ${manifestChanged ? "needs update" : "current"}); run sync-framework.mjs without --check`);
      console.log("Framework helpers current (reviewed adaptations preserved).");
      return;
    }
    // Plan first: missing sources or conflicts above must not cause a partial refresh.
    const applied = [];
    try {
      for (const { bytes, to, mode, expected } of updates) {
        const prevBytes = expected === null ? null : (fs.existsSync(to) ? fs.readFileSync(to) : null);
        const prevHash = prevBytes === null ? null : hash(prevBytes);
        if (prevHash !== expected) throw new Error(`file changed during sync: ${to}`);
        const prevMode = prevBytes === null ? null : fs.statSync(to).mode & 0o777;
        writeAtomic(to, bytes, mode);
        applied.push({ to, prevBytes, prevMode });
        if (signature(to) !== hash(bytes) || (fs.statSync(to).mode & 0o100) !== (mode & 0o100)) {
          throw new Error(`verification failed after writing: ${to}`);
        }
      }
      if (manifestChanged) writeAtomic(manifestPath, serialized);
    } catch (error) {
      for (const entry of applied.reverse()) {
        try {
          if (entry.prevBytes === null) fs.rmSync(entry.to, { force: true });
          else writeAtomic(entry.to, entry.prevBytes, entry.prevMode);
        } catch { /* Best-effort rollback of prior files. */ }
      }
      throw error;
    }
    console.log(`Framework helpers synchronized: ${updates.length} updated, ${Object.values(next.files).filter(v => v.source_hash !== v.local_hash).length} reviewed adaptations. Commit changed helpers and .factory-helpers.json before implementation.`);
  } finally { if (lock) fs.rmSync(lock, { recursive: true, force: true }); }
}

try { main(); } catch (error) { console.error(`sync-framework: ${error.message}`); process.exitCode = 1; }
