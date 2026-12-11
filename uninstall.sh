#!/usr/bin/env bash
# Undo install.sh: remove the factory's skill folders (by name, so other skills in the same
# directories stay). They are shown first and confirmed; anything but "y" (or a
# non-interactive stdin) keeps them.
# Claude Code, Codex, the toolchain and helper copies synced into projects stay.
# Global: Claude's, Codex's and Antigravity's skill folders (${ANTIGRAVITY_HOME:-~/.gemini/config}/skills).
# --project <dir> removes the skills installed into that project (<dir>/.claude/skills and
# <dir>/.agents/skills, which holds the Codex or the Antigravity copy) with their .factory-provider marker.
# Keep this file bash-3.2-safe, like install.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$ROOT/scripts/requirements.sh"

project_dir=""
while [ $# -gt 0 ]; do
  case "$1" in
    --project)
      [ $# -ge 2 ] || { echo "usage: uninstall.sh [--project <dir>]" >&2; exit 2; }
      project_dir="$2"; shift 2 ;;
    *) echo "usage: uninstall.sh [--project <dir>]" >&2; exit 2 ;;
  esac
done
if [ -n "$project_dir" ]; then
  [ -d "$project_dir" ] || { echo "uninstall: project folder not found: $project_dir" >&2; exit 2; }
  project_dir="$(cd "$project_dir" && pwd -P)"
fi

# Skill folders: every name this repo ships, plus the folded-away ones the installers clear.
# Folders to clean: Claude's, Codex's (~/.agents/skills), Antigravity's (~/.gemini/config/skills) and,
# for a global run, the folder older installers used for Codex (~/.codex/skills) unless that is the
# same directory behind a symlink.
dests=""
if [ -n "$project_dir" ]; then
  dests="$project_dir/.claude/skills$NL$project_dir/.agents/skills"
else
  claude_dest="${CLAUDE_HOME:-$HOME/.claude}/skills"
  codex_dest="${AGENTS_HOME:-$HOME/.agents}/skills"
  antigravity_dest="${ANTIGRAVITY_HOME:-$HOME/.gemini/config}/skills"
  legacy_dest="${CODEX_HOME:-$HOME/.codex}/skills"
  dests="$claude_dest$NL$codex_dest$NL$antigravity_dest"
  if [ -d "$legacy_dest" ] && [ "$(cd "$legacy_dest" && pwd -P)" != "$( (cd "$codex_dest" 2>/dev/null && pwd -P) || echo "$codex_dest")" ]; then
    dests="$dests$NL$legacy_dest"
  fi
fi
skills=""
old_ifs="$IFS"
IFS="$NL"; set -f
for dest in $dests; do
  IFS="$old_ifs"; set +f
  for skill in "$ROOT/skills"/* $RETIRED_SKILLS; do
    name="$(basename "$skill")"
    if [ -d "$dest/$name" ]; then skills="$skills$NL$dest/$name"; fi
  done
done
# The marker a project install leaves naming its provider (install-skills.sh) goes with the skills.
markers=""
if [ -n "$project_dir" ]; then
  for marker in "$project_dir/.claude/skills/.factory-provider" "$project_dir/.agents/skills/.factory-provider"; do
    if [ -f "$marker" ]; then markers="$markers$NL$marker"; fi
  done
fi
skills="${skills#"$NL"}" markers="${markers#"$NL"}"
# The beerfac.env links a global install made to the checkout's .env (the .env itself stays), and the
# factory.env link of older installs, but only where it points at this checkout's .env: another skill
# factory uses that name too.
links=""
if [ -z "$project_dir" ]; then
  for home in "$(dirname "$claude_dest")" "$(dirname "$codex_dest")" "$(dirname "$antigravity_dest")"; do
    if [ -L "$home/beerfac.env" ]; then links="$links$NL$home/beerfac.env"; fi
    if [ -L "$home/factory.env" ] && [ "$(readlink "$home/factory.env")" = "$ROOT/.env" ]; then links="$links$NL$home/factory.env"; fi
  done
fi
links="${links#"$NL"}"

if [ -z "$skills$markers" ] && [ -z "$links" ]; then
  echo "uninstall: nothing from the factory is installed"
  exit 0
fi

echo "uninstall: factory skill folders (other skills in these directories stay):" >&2
if [ -n "$skills" ]; then show "$skills"; fi
if [ -n "$markers" ]; then echo "uninstall: and the provider markers of the project install:" >&2; show "$markers"; fi
if [ -n "$links" ]; then echo "uninstall: and the links to your factory .env (the .env itself stays):" >&2; show "$links"; fi
if ask "Remove these skill folders?"; then
  old_ifs="$IFS"; IFS="$NL"; set -f
  for dir in $skills; do rm -rf "$dir"; done
  for link in $links; do rm -f "$link"; done
  for marker in $markers; do rm -f "$marker"; done
  IFS="$old_ifs"; set +f
  if [ -n "$skills" ]; then echo "uninstall: removed $(printf '%s\n' "$skills" | wc -l | tr -d ' ') skill folders"; fi
  if [ -n "$links" ]; then echo "uninstall: removed the factory .env links"; fi
else
  echo "uninstall: skill folders kept"
fi
