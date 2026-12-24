// Gate receipts are reusable only on their original checkout, revision and inputs.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { lstatSync, readFileSync, readlinkSync, realpathSync, statSync } from "node:fs";
import { join, isAbsolute, relative, sep } from "node:path";
import { isDeepStrictEqual } from "node:util";

const digest = data => createHash("sha256").update(data).digest("hex");
function stable(value) {
  if (Array.isArray(value)) return value.map(stable);
  if (value && typeof value === "object")
    return Object.fromEntries(Object.keys(value).sort().map(key => [key, stable(value[key])]));
  return value;
}

function fileInput(file, config = false) {
  const entry = lstatSync(file, { throwIfNoEntry: false });
  if (!entry) return null;
  if (entry.isSymbolicLink()) {
    if (!config) return ["link", readlinkSync(file), null];
    const target = statSync(file, { throwIfNoEntry: false });
    if (!target) return ["link", readlinkSync(file), null];
    return ["link", readlinkSync(file), target.isFile() ? digest(readFileSync(file)) : ["nonfile", target.mode]];
  }
  return [entry.mode, entry.isFile() ? digest(readFileSync(file)) : null];
}

export function dirtyWorktree(cwd, env = process.env) {
  // A rename into logs must still expose the deletion of the source file.
  return execFileSync("git", [
    "status", "--porcelain=v1", "-z", "--no-renames", "--untracked-files=all", "--ignore-submodules=none",
  ], { cwd, encoding: "utf8", env, maxBuffer: 32 * 1024 * 1024 })
    .split("\0")
    .filter(line => line && !/(^|\/)PROJ-\d+-[^/]+\/logs\//.test(line.slice(3)));
}

export const DOC_ONLY_RE = /^(docs\/|README(?:\.|$)|AGENTS\.md$|CLAUDE\.md$)|\/agent\.md$/;

function snapshot(workspace, criteria, options = {}) {
  const { path, id, branch, base } = workspace;
  const git = (...args) => execFileSync("git", args, {
    cwd: path, encoding: "utf8", maxBuffer: 32 * 1024 * 1024,
  });
  const root = realpathSync(path);
  if (git("rev-parse", "--show-toplevel").trimEnd() !== root) throw Error("invalid evidence root");
  const head = git("rev-parse", "HEAD").trim();
  const ref = git("rev-parse", "--abbrev-ref", "HEAD").trim();
  if (branch && ref !== branch) throw Error("unexpected evidence branch");
  if (base) git("merge-base", "--is-ancestor", base, head);
  let effectiveHead = head;
  if (options.docOnlyFrom && options.docOnlyFrom !== head) {
    git("merge-base", "--is-ancestor", options.docOnlyFrom, head);
    const diff = git("diff", "--no-renames", "--name-only", "-z", options.docOnlyFrom, head)
      .split("\0").filter(Boolean);
    if (!diff.every(file => DOC_ONLY_RE.test(file))) throw Error("non-documentation change since verified head");
    effectiveHead = options.docOnlyFrom;
  }
  const dirty = dirtyWorktree(path);
  const changes = dirty.map(line => [line, fileInput(join(root, line.slice(3)))]);
  const env = [...new Set(criteria.flatMap(ac => ac.env ?? []))].sort()
    .map(key => [key, process.env[key] ?? null]);
  const config = [...new Set([".", ...criteria.map(ac => ac.cwd)])].sort().map(dir => {
    if (typeof dir !== "string" || !dir.trim() || isAbsolute(dir)) throw Error("Unsafe cwd");
    const cwd = realpathSync(join(root, dir));
    const rel = relative(root, cwd);
    if (rel === ".." || rel.startsWith(".." + sep) || !statSync(cwd).isDirectory()) throw Error("Unsafe cwd");
    return [dir, rel, ...[".env", ".env.local", "wave-gate-config.json"].map(name => fileInput(join(cwd, name), true))];
  });
  const inputs = { id, root, base, head: effectiveHead, ref, changes, criteria, env, config };
  return { hash: digest(JSON.stringify(stable(inputs))), dirty };
}

export function fingerprint(workspace, criteria, options) {
  return snapshot(workspace, criteria, options).hash;
}

export function assertEvidence(workspace, criteria, receipts, expectedHash, options) {
  const { hash, dirty } = snapshot(workspace, criteria, options);
  if (dirty.length) throw Error("dirty worktree: " + workspace.id);
  if (hash !== expectedHash) throw Error("stale verification inputs: " + workspace.id);
  if (!Array.isArray(receipts) || !criteria.length || receipts.length !== criteria.length ||
      new Set(criteria.map(ac => ac.id)).size !== criteria.length) throw Error("incomplete verification coverage");
  for (const ac of criteria) {
    const row = receipts.find(r => r?.id === ac.id);
    if (!row || row.fingerprint !== hash || row.exit !== 0 || row.skipped || row.failed || row.timedOut ||
        (row.status !== undefined && row.status !== "passed") ||
        !Number.isFinite(row.durationMs) || row.durationMs < 0 || !/^[a-f0-9]{64}$/.test(row.outputDigest) ||
        !ac.tests?.length || ac.env?.some(key => !process.env[key]) ||
        ["type", "command", "cwd", "timeout", "tests", "proof"].some(key => !isDeepStrictEqual(row[key], ac[key])))
      throw Error("missing, failed or stale receipt: " + ac.id);
  }
}
