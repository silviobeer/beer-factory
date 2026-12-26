// projects-root.mjs — the projects folder for the Node helpers: FACTORY_PROJECTS_DIR from
// the factory .env (resolved by factory-env.sh), else `specs` in the repo the helper runs in.
// It holds one folder per PROJ (PROJ-<X>-<theme>/) and the shared clarification and intake files.
import { execFileSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync, realpathSync, statSync } from "node:fs";
import { dirname, isAbsolute, join, relative, sep } from "node:path";
import { fileURLToPath } from "node:url";

let cached, cachedEnv;
export function projectsRoot() {
  if (process.env.FACTORY_PROJECTS_DIR) return process.env.FACTORY_PROJECTS_DIR;
  if (process.env.FACTORY_ENV === "/dev/null") return "specs";
  const envKey = process.env.FACTORY_ENV ?? "";
  if (cached !== undefined && cachedEnv === envKey) return cached;
  cachedEnv = envKey;
  const here = dirname(fileURLToPath(import.meta.url));
  for (const file of [join(here, "factory-env.sh"), join(here, "../../beerfac_factory/scripts/factory-env.sh")]) {
    if (!existsSync(file)) continue;
    try {
      const out = execFileSync("bash", ["-c", 'source "$1"; load_factory_env; factory_projects_root', "_", file],
        { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
      if (out) return (cached = out);
    } catch { /* unreadable .env: the default applies */ }
    break;
  }
  return (cached = "specs");
}

// The folder of one PROJ: <projects>/PROJ-<X>-<theme>
export const projDir = (projX, theme) => join(projectsRoot(), `PROJ-${projX}-${theme}`);

// The PROJ event log of a PROJ folder (log.mjs writes it, every reader resolves it here): <folder>/logs/events.jsonl,
// except for a PROJ folder inside a PROJ worktree (single-repo layout: the projects folder is the checkout's specs/).
// The worktree record is the folder's own state.json .worktree or, for another PROJ's folder checked out in that
// worktree, the record of the PROJ that owns the worktree (a sibling PROJ folder's state.json). When a record's
// .worktree.path contains the folder and its .worktree.control_path is an existing, different directory, the log is
// the control checkout's copy, <control_path>/<the folder's path inside the worktree>/logs/events.jsonl: one log per
// PROJ in the checkout that outlives the worktree, never split and never removed with it. Missing control checkout:
// the local file (`factory worktree cleanup` absorbs it). A projects folder outside the worktree (multi-repo) is never
// redirected.
function worktreeRecords(folder) {
  try {
    const state = JSON.parse(readFileSync(join(folder, "state.json"), "utf8"));
    const records = [];
    if (state?.worktree) records.push(state.worktree);
    if (Array.isArray(state?.dev?.spaces)) records.push(...state.dev.spaces);
    return records;
  } catch { return []; }
}
function redirected(real, wt) {
  const controlPath = wt?.control_path ?? wt?.control;
  if (!wt || typeof wt !== "object" || typeof wt.path !== "string" || typeof controlPath !== "string" || !wt.path || !controlPath) return null;
  try {
    const tree = realpathSync(wt.path), control = realpathSync(controlPath), inside = relative(tree, real);
    if (control === tree || !statSync(control).isDirectory()) return null;
    if (!inside || inside === ".." || inside.startsWith(`..${sep}`) || isAbsolute(inside)) return null;
    return join(control, inside, "logs", "events.jsonl");
  } catch { return null; }
}
export function eventsFile(folder) {
  const local = join(folder, "logs", "events.jsonl");
  let real;
  try { real = realpathSync(folder); } catch { return local; }
  for (const wt of worktreeRecords(folder)) {
    const own = redirected(real, wt);
    if (own) return own;
  }
  let siblings = [];
  try { siblings = readdirSync(dirname(real), { withFileTypes: true }); } catch { return local; }
  for (const entry of siblings) {
    if (!entry.isDirectory() || !entry.name.startsWith("PROJ-") || join(dirname(real), entry.name) === real) continue;
    for (const wt of worktreeRecords(join(dirname(real), entry.name))) {
      const other = redirected(real, wt);
      if (other) return other;
    }
  }
  return local;
}
