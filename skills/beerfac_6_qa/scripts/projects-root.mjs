// projects-root.mjs — the projects folder for the Node helpers: FACTORY_PROJECTS_DIR from
// the factory .env (resolved by factory-env.sh), else `specs` in the repo the helper runs in.
// It holds one folder per PROJ (PROJ-<X>-<theme>/) and the shared clarification and intake files.
import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { dirname, join } from "node:path";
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
