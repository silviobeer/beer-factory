# shellcheck shell=bash
# Source to get RENDERED_ROOT, holding <provider>/skills for claude and codex as the
# installers would write them (scripts/render-skills.mjs). validate.sh renders once and
# exports FACTORY_RENDERED; a test run on its own renders into a fresh temp dir.
_lib_rendered_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [ -n "${FACTORY_RENDERED:-}" ] && [ -d "$FACTORY_RENDERED/claude/skills" ] && [ -d "$FACTORY_RENDERED/codex/skills" ]; then
  RENDERED_ROOT="$FACTORY_RENDERED"
else
  RENDERED_ROOT="$(mktemp -d)"
  for _p in claude codex; do
    node "$_lib_rendered_root/scripts/render-skills.mjs" "$_p" "$RENDERED_ROOT/$_p/skills"
  done
fi
unset _lib_rendered_root _p
