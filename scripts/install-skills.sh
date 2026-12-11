#!/usr/bin/env bash
# Render skills/ for one provider and install it:
#   install-skills.sh <claude|codex|antigravity> [--global | --project <dir>]
#
#   --global (default)  the user's skills folder: ${CLAUDE_HOME:-~/.claude}/skills,
#                       ${AGENTS_HOME:-~/.agents}/skills (the folder the Codex docs list;
#                       older versions of this installer used ~/.codex/skills) or
#                       ${ANTIGRAVITY_HOME:-~/.gemini/config}/skills (the folder the Antigravity
#                       docs list; ANTIGRAVITY_HOME is this installer's override, not Antigravity's)
#   --project <dir>     that project only: <dir>/.claude/skills (Claude) or <dir>/.agents/skills
#                       (Codex and Antigravity: the repo-level folder both docs list)
#
# The skills' own commands are rendered with the folder they were installed into, so a
# custom CLAUDE_HOME/AGENTS_HOME/ANTIGRAVITY_HOME or a project install runs its own copy. A global
# install also links this checkout's .env as <home>/beerfac.env (see factory-env.sh).
# A project install writes <dest>/.factory-provider naming the provider. Codex and Antigravity share
# <dir>/.agents/skills, so a project holding the other one's copy is refused (exit 2): a marker naming
# it, or beerfac_* folders without a marker (an install from before the marker: Codex, the only
# provider that used that folder then). Remove that copy with uninstall.sh --project first.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/requirements.sh" # RETIRED_SKILLS
usage() { echo "usage: install-skills.sh <claude|codex|antigravity> [--global | --project <dir>]" >&2; exit 2; }
[ $# -ge 1 ] || usage
PROVIDER="$1"; shift
PROJECT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --global) PROJECT=""; shift ;;
    --project) [ $# -ge 2 ] || usage; PROJECT="$2"; shift 2 ;;
    *) usage ;;
  esac
done
case "$PROVIDER" in
  claude) GLOBAL_DEST="${CLAUDE_HOME:-$HOME/.claude}/skills"; PROJECT_SUB=".claude/skills"; DEFAULT_DEST="$HOME/.claude/skills"; LABEL=Claude ;;
  codex) GLOBAL_DEST="${AGENTS_HOME:-$HOME/.agents}/skills"; PROJECT_SUB=".agents/skills"; DEFAULT_DEST="$HOME/.agents/skills"; LABEL=Codex ;;
  antigravity) GLOBAL_DEST="${ANTIGRAVITY_HOME:-$HOME/.gemini/config}/skills"; PROJECT_SUB=".agents/skills"; DEFAULT_DEST="$HOME/.gemini/config/skills"; LABEL=Antigravity ;;
  *) echo "install-skills.sh: unknown provider $PROVIDER" >&2; exit 2 ;;
esac

RENDER_ARGS=()
PROVIDER_MARKER=.factory-provider
if [ -n "$PROJECT" ]; then
  [ -d "$PROJECT" ] || { echo "install-skills.sh: project folder not found: $PROJECT" >&2; exit 2; }
  DEST="$(cd "$PROJECT" && pwd -P)/$PROJECT_SUB"
  RENDER_ARGS=(--skills-home "$DEST")
  # Codex and Antigravity both read <dir>/.agents/skills: one provider's copy per project.
  if [ "$PROJECT_SUB" = .agents/skills ] && [ -d "$DEST" ]; then
    owner=""
    if [ -f "$DEST/$PROVIDER_MARKER" ]; then owner="$(tr -d '[:space:]' <"$DEST/$PROVIDER_MARKER")"
    else
      for skill in "$DEST"/beerfac_*; do
        if [ -d "$skill" ]; then owner=codex; break; fi # a copy from before the marker
      done
    fi
    if [ -n "$owner" ] && [ "$owner" != "$PROVIDER" ]; then
      echo "install-skills.sh: $DEST already holds the $owner skills; Codex and Antigravity share that folder, so one project holds only one of them." >&2
      echo "install-skills.sh: remove the $owner copy first with ./uninstall.sh --project $PROJECT; $PROVIDER can use its global install meanwhile." >&2
      exit 2
    fi
  fi
else
  DEST="$GLOBAL_DEST"
  # the default location keeps the readable ~/.<provider>/skills in the skills' text
  if [ "$DEST" != "$DEFAULT_DEST" ]; then RENDER_ARGS=(--skills-home "$DEST"); fi
fi

# check-setup installs a reference copy elsewhere but needs the text of the real folder
if [ -n "${FACTORY_SKILLS_HOME:-}" ]; then RENDER_ARGS=(--skills-home "$FACTORY_SKILLS_HOME"); fi

RENDERED="$(mktemp -d)"
trap 'rm -rf "$RENDERED"' EXIT
node "$ROOT/scripts/render-skills.mjs" "$PROVIDER" "$RENDERED" ${RENDER_ARGS[@]+"${RENDER_ARGS[@]}"}

mkdir -p "$DEST"

# Skills an earlier version shipped under a name this one no longer uses; a leftover copy would still be discoverable.
retired_paths=()
for retired in $RETIRED_SKILLS; do
  [ -e "${DEST:?}/$retired" ] && retired_paths+=("$DEST/$retired")
done
[ ${#retired_paths[@]} -eq 0 ] || rm -rf "${retired_paths[@]}"

old_skills=() new_skills=()
for skill in "$RENDERED"/*; do
  [ -d "$skill" ] || continue
  name="${skill##*/}"
  [ -e "${DEST:?}/$name" ] && old_skills+=("$DEST/$name")
  new_skills+=("$skill")
done
[ ${#old_skills[@]} -eq 0 ] || rm -rf "${old_skills[@]}"
[ ${#new_skills[@]} -eq 0 ] || cp -R "${new_skills[@]}" "$DEST/"

# The phase runner ships next to its skill, so unattended runs work in any project.
rm -rf "${DEST:?}/beerfac_5_implementing/runner"
cp -R "$ROOT/runner" "$DEST/beerfac_5_implementing/runner"
rm -f "$DEST"/beerfac_5_implementing/runner/spike-*.sh

if [ -n "$PROJECT" ]; then echo "$PROVIDER" >"$DEST/$PROVIDER_MARKER"; fi

echo "Installed $LABEL skills to $DEST"

# The developer's settings stay in this checkout's gitignored .env (template: .env.example). A global
# install links it next to the skills folder, where factory-env.sh and beerfac_update find the checkout
# (not check-setup's reference copy, which only renders for comparison).
if [ -z "$PROJECT" ] && [ -z "${FACTORY_SKILLS_HOME:-}" ]; then
  LINK="$(dirname "$DEST")/beerfac.env"
  if [ -e "$LINK" ] && [ ! -L "$LINK" ]; then
    echo "install: $LINK is a file, not this checkout's link; left as is" >&2
  else
    ln -sfn "$ROOT/.env" "$LINK"
  fi
  # Older installs linked it as factory.env, a name another skill factory uses too: drop that link
  # only where it points at this checkout's .env, never another factory's.
  OLD_LINK="$(dirname "$DEST")/factory.env"
  if [ -L "$OLD_LINK" ] && [ "$(readlink "$OLD_LINK")" = "$ROOT/.env" ]; then rm -f "$OLD_LINK"; fi
  [ -f "$ROOT/.env" ] || echo "install: no .env in $ROOT yet; run ./install.sh or copy .env.example to .env to set the projects and docs folders (defaults apply until then)" >&2
fi

# Older installs put the Codex skills in ~/.codex/skills, which Codex still reads: both folders would
# list every skill twice. Say so; uninstall.sh removes the old copies (same folder via a symlink is fine).
if [ "$PROVIDER" = codex ] && [ -z "$PROJECT" ]; then
  LEGACY="${CODEX_HOME:-$HOME/.codex}/skills"
  if [ -d "$LEGACY" ] && [ "$(cd "$LEGACY" && pwd -P)" != "$(cd "$DEST" && pwd -P)" ]; then
    legacy_found=""
    for skill in "$ROOT/skills"/* $UNPREFIXED_SKILLS; do # the old folder predates the beerfac_ prefix
      [ -d "$LEGACY/$(basename "$skill")" ] && legacy_found="$legacy_found $(basename "$skill")"
    done
    if [ -n "$legacy_found" ]; then
      echo "install: old skill copies still in $LEGACY:$legacy_found" >&2
      echo "install: Codex reads both folders and would list these skills twice; run ./uninstall.sh to remove the old copies." >&2
    fi
  fi
fi
