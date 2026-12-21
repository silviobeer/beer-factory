// One persistent worktree per project and repository. Git's private metadata
// holds an ownership receipt even if the supervisor stops before saving state.
import fs from "node:fs";
import { basename, dirname, isAbsolute, join } from "node:path";
import { execFileSync } from "node:child_process";
import { randomUUID } from "node:crypto";

function git(cwd, ...args) {
  const env = { ...process.env };
  for (const key of ["GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY"]) delete env[key];
  return execFileSync("git", args, {
    cwd, encoding: "utf8", env, stdio: ["ignore", "pipe", "pipe"],
  }).trimEnd();
}

function receipt(project, control) {
  if (!/^PROJ-[0-9]+-[a-zA-Z0-9][a-zA-Z0-9_-]*$/.test(project)) throw Error("invalid project");
  if (!isAbsolute(control) || fs.realpathSync(control) !== control || git(control, "rev-parse", "--show-toplevel") !== control)
    throw Error("expected canonical control checkout root");
  return join(common(control), "beerfac-" + project + ".json");
}

const common = cwd => fs.realpathSync(git(cwd, "rev-parse", "--path-format=absolute", "--git-common-dir"));
const present = file => fs.lstatSync(file, { throwIfNoEntry: false });
const read = file => JSON.parse(fs.readFileSync(file, "utf8"));
function save(file, data) {
  const tmp = file + "." + randomUUID();
  fs.writeFileSync(tmp, JSON.stringify(data), { flag: "wx", mode: 0o600 });
  fs.renameSync(tmp, file);
}

const marker = path => join(git(path, "rev-parse", "--absolute-git-dir"), "beerfac-owner");

function identity(path) {
  const st = fs.lstatSync(path, { bigint: true });
  if (!st.isDirectory() || fs.realpathSync(path) !== path) throw Error("unsafe workspace path");
  return String(st.dev) + ":" + st.ino;
}

function owned(project, workspace) {
  const file = receipt(project, workspace.control);
  const record = read(file);
  for (const key of ["id", "path", "base", "branch", "control"]) {
    if (!record.workspace[key] || record.workspace[key] !== workspace[key]) throw Error("workspace ownership mismatch: " + key);
  }
  return { file, record };
}

export function verify(project, workspace) {
  const { path, branch, control, base } = workspace;
  const { record } = owned(project, workspace);
  if (record.removed || identity(path) !== record.identity || common(path) !== common(control) ||
      git(path, "rev-parse", "--show-toplevel") !== path ||
      !record.token || fs.readFileSync(marker(path), "utf8") !== record.token ||
      git(path, "symbolic-ref", "HEAD") !== "refs/heads/" + branch ||
      !git(control, "worktree", "list", "--porcelain", "-z").split("\0").includes("worktree " + path))
    throw Error("worktree no longer matches registration: " + path);
  git(path, "merge-base", "--is-ancestor", base, "HEAD");
  return workspace;
}

export function setup(project, repo) {
  const { id, path: control, base: ref } = repo;
  const file = receipt(project, control);
  if (!id || !ref || typeof ref !== "string" || ref.startsWith("-")) throw Error("missing repository id or unsafe base");
  const branch = "proj/" + project;
  const root = fs.realpathSync(process.env.FACTORY_WORKTREE_ROOT || dirname(control));
  const path = join(root, basename(control) + "-" + project);
  if (path.startsWith(control + "/")) throw Error("workspace must be outside control checkout");
  if (present(file)) {
    const record = read(file);
    if (ref !== record.ref) throw Error("base ref changed");
    return verify(project, { id, control, branch, path, base: record.workspace.base });
  }
  if (present(path) || git(control, "branch", "--list", branch)) throw Error("unowned branch or workspace: " + path);
  const base = git(control, "rev-parse", "--verify", ref + "^{commit}");
  const workspace = { id, path, base, branch, control };
  git(control, "worktree", "add", "-b", branch, path, base);
  // An interruption before this exclusive write leaves an unowned tree.
  // Do not adopt an existing registration from a different process.
  const token = randomUUID();
  fs.writeFileSync(marker(path), token, { flag: "wx", mode: 0o600 });
  fs.writeFileSync(file, JSON.stringify({ workspace, ref, token, identity: identity(path) }), { flag: "wx", mode: 0o600 });
  return verify(project, workspace);
}

export function cleanup(project, workspace) {
  const { file, record } = owned(project, workspace);
  const { path, control, mergedHead } = workspace;
  if (!mergedHead || (record.removing && record.removing !== mergedHead)) throw Error("confirmed merge head required");
  if (record.removing && !present(path)) {
    if (git(control, "worktree", "list", "--porcelain", "-z").split("\0").includes("worktree " + path))
      throw Error("missing worktree remains registered");
    return;
  }
  verify(project, workspace);
  if (git(path, "rev-parse", "HEAD") !== mergedHead) throw Error("merge head mismatch");
  git(control, "merge-base", "--is-ancestor", mergedHead, record.ref);
  const changes = git(path, "status", "--porcelain", "-z", "--no-renames", "--ignored", "--untracked-files=all");
  const files = changes.split("\0").filter(Boolean);
  const logs = files.filter(line => /(^|\/)PROJ-[0-9]+-[^/]+\/logs\//.test(line.slice(3)));
  if (files.length !== logs.length) throw Error("retaining workspace with local files");
  // Logs do not affect code cleanliness. Preserve unsynchronized telemetry.
  if (logs.length) throw Error("retain workspace until local telemetry is absorbed with factory log absorb");
  save(file, { ...record, removing: mergedHead });
  git(control, "worktree", "remove", path);
  save(file, { ...record, removing: mergedHead, removed: true });
}
