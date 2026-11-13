#!/usr/bin/env bash
# chain proto dev|build [npm-args…] — forwards to the npm script `dev` or `build` of the prototype hub's
# host app, which lives in <projects>/app (<projects> is what `chain projects` prints). Nothing else
# happens here: the host app owns the dev server and the build.
# Exit: the npm exit code; 2 when the host app is missing; 64 usage; 127 npm missing.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
verb="${1:-}"
case "$verb" in dev | build) shift ;; *) echo "Usage: chain proto dev|build [npm-args…]" >&2; exit 64 ;; esac

# The projects folder, resolved as `chain projects` does: factory-env.sh sits next to this script in a
# synchronized repo and in the sibling beer_chain skill of an installed tree.
for env_file in "$here/factory-env.sh" "$here/../../beer_chain/scripts/factory-env.sh"; do
  if [ -f "$env_file" ]; then source "$env_file"; break; fi
done
declare -F factory_projects_root >/dev/null || { echo "chain proto $verb: factory-env.sh not found (looked next to $here and in the beer_chain skill)" >&2; exit 2; }
load_factory_env
root="$(factory_projects_root)"
case "$root" in /*) ;; *) root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)/$root" ;; esac

app="$root/app"
if [ ! -f "$app/package.json" ]; then
  echo "chain proto $verb: no host app at $app (expected $app/package.json). The prototype hub app lives in the projects folder ($root); check FACTORY_PROJECTS_DIR (chain config) and that the app is checked out." >&2
  exit 2
fi
command -v npm >/dev/null || { echo "chain proto $verb: npm not found on PATH" >&2; exit 127; }
cd "$app"
node -e 'const s = JSON.parse(require("fs").readFileSync("package.json", "utf8")).scripts ?? {}; process.exit(s[process.argv[1]] ? 0 : 1)' "$verb" 2>/dev/null || \
  { echo "chain proto $verb: $app/package.json has no npm script '$verb'" >&2; exit 2; }
if [ "$#" -gt 0 ]; then exec npm run "$verb" -- "$@"; fi
exec npm run "$verb"
