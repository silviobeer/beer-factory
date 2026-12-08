// projects-root.mjs — the projects folder for the Node helpers: FACTORY_PROJECTS_DIR from
// the factory .env (resolved by factory-env.sh), else `specs` in the repo the helper runs in.
// It holds one folder per PROJ (PROJ-<X>-<theme>/) and the shared clarification and intake files.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, realpathSync, statSync } from "node:fs";
import { dirname, isAbsolute, join, relative, sep } from "node:path";
import { fileURLToPath } from "node:url";

let cached;
export function projectsRoot() {
  if (cached !== undefined) return cached;
  if (process.env.FACTORY_PROJECTS_DIR) return (cached = process.env.FACTORY_PROJECTS_DIR);
  if (process.env.FACTORY_ENV === "/dev/null") return (cached = "specs");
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
// except for a PROJ folder inside its own PROJ worktree (single-repo layout: the projects folder is the checkout's
// specs/). When the folder's state.json records .worktree.path and the folder lies inside that path, and
// .worktree.control_path is an existing directory, the log is the control checkout's copy,
// <control_path>/<the folder's path inside the worktree>/logs/events.jsonl: one log per PROJ in the checkout that
// outlives the worktree, never split and never removed with it. Missing control checkout: the local file
// (`factory worktree cleanup` absorbs it). A projects folder outside the worktree (multi-repo) is never redirected.
export function eventsFile(folder) {
  const local = join(folder, "logs", "events.jsonl");
  let wt;
  try { wt = JSON.parse(readFileSync(join(folder, "state.json"), "utf8"))?.worktree; } catch { return local; }
  if (!wt || typeof wt !== "object" || typeof wt.path !== "string" || typeof wt.control_path !== "string" || !wt.path || !wt.control_path) return local;
  try {
    const tree = realpathSync(wt.path), control = realpathSync(wt.control_path), inside = relative(tree, realpathSync(folder));
    if (control === tree || !statSync(control).isDirectory()) return local;
    if (!inside || inside === ".." || inside.startsWith(`..${sep}`) || isAbsolute(inside)) return local;
    return join(control, inside, "logs", "events.jsonl");
  } catch { return local; }
}
