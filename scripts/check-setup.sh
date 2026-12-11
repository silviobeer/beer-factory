#!/usr/bin/env bash
# Check this machine against the current checkout; run it after pulling. Read-only.
# Reports tools below the minimums in requirements.sh, installed skill copies that differ
# from this checkout (changed, missing or retired folders; Antigravity only when the factory is
# installed there, since it is optional). Exits 1 when
# ./install.sh is needed.
# Keep this file bash-3.2-safe so stock macOS reaches the bash hint, not a syntax error.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/requirements.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
problems=0

echo "Tools (minimums in scripts/requirements.sh):"
check_prereqs
if [ -n "$found" ]; then printf '%s\n' "${found#"$NL"}"; fi
if [ -n "$missing" ]; then printf '%s\n' "${missing#"$NL"}" | sed 's/^  - /  ✗ /'; fi
for t in $missing_cmds; do problems=$((problems + 1)); done

echo "Installed skills (compared with this checkout):"
for provider in claude codex antigravity; do
  # A fresh install of this checkout is the reference, so the installers' copy rules
  # (runner, excluded spikes) are not restated here.
  # The skills' text names the folder they were installed into, so the reference is rendered
  # with the folder under test, not with its scratch location.
  case "$provider" in
    claude) dest="${CLAUDE_HOME:-$HOME/.claude}/skills" default_dest="$HOME/.claude/skills" tilde='~/.claude/skills' home_var=CLAUDE_HOME ;;
    codex) dest="${AGENTS_HOME:-$HOME/.agents}/skills" default_dest="$HOME/.agents/skills" tilde='~/.agents/skills' home_var=AGENTS_HOME ;;
    antigravity) dest="${ANTIGRAVITY_HOME:-$HOME/.gemini/config}/skills" default_dest="$HOME/.gemini/config/skills" tilde='~/.gemini/config/skills' home_var=ANTIGRAVITY_HOME
      # Antigravity is optional: compared only when the factory is installed there (any factory/retired
      # skill folder or the beerfac.env link; foreign Antigravity skills alone do not count).
      ag_present=""
      if [ -L "$(dirname "$dest")/beerfac.env" ]; then ag_present=1
      elif [ -d "$dest" ]; then
        for _s in "$dest"/beerfac_*; do [ -d "$_s" ] && { ag_present=1; break; }; done
        if [ -z "$ag_present" ]; then
          for _s in $RETIRED_SKILLS; do [ -d "$dest/$_s" ] && { ag_present=1; break; }; done
        fi
      fi
      [ -n "$ag_present" ] || continue ;;
  esac
  home_text="$dest"; if [ "$dest" = "$default_dest" ]; then home_text="$tilde"; fi
  env FACTORY_SKILLS_HOME="$home_text" "$home_var=$TMP/$provider" bash "$ROOT/scripts/install-$provider.sh" >/dev/null
  total=0 changed="" absent="" retired=""
  for skill in "$TMP/$provider/skills"/*; do
    name="$(basename "$skill")"
    total=$((total + 1))
    if [ ! -d "$dest/$name" ]; then absent="$absent $name"
    elif ! diff -rq "$skill" "$dest/$name" >/dev/null 2>&1; then changed="$changed $name"
    fi
  done
  for name in $RETIRED_SKILLS; do
    if [ -d "$dest/$name" ]; then retired="$retired $name"; fi
  done
  absent_count=0
  for name in $absent; do absent_count=$((absent_count + 1)); done

  if [ "$absent_count" = "$total" ]; then
    echo "  ✗ $provider: not installed in $dest"
  elif [ -z "$changed$absent$retired" ]; then
    echo "  ✓ $provider: $total skills match"
  else
    if [ -n "$changed" ]; then echo "  ✗ $provider: changed in this checkout:$changed"; fi
    if [ -n "$absent" ]; then echo "  ✗ $provider: new in this checkout, not installed:$absent"; fi
    if [ -n "$retired" ]; then echo "  ✗ $provider: retired, still installed:$retired"; fi
  fi
  if [ -n "$changed$absent$retired" ]; then problems=$((problems + 1)); fi
done

# Older installers put the Codex skills in ~/.codex/skills, which Codex still reads: a second copy
# lists every skill twice (a warning only: install.sh/uninstall.sh clean it up).
legacy="${CODEX_HOME:-$HOME/.codex}/skills"
codex_dest="${AGENTS_HOME:-$HOME/.agents}/skills"
if [ -d "$legacy" ] && [ "$(cd "$legacy" && pwd -P)" != "$( (cd "$codex_dest" 2>/dev/null && pwd -P) || echo "$codex_dest")" ]; then
  legacy_found=""
  for skill in "$ROOT/skills"/* $UNPREFIXED_SKILLS; do # the old folder predates the beerfac_ prefix
    if [ -d "$legacy/$(basename "$skill")" ]; then legacy_found="$legacy_found $(basename "$skill")"; fi
  done
  if [ -n "$legacy_found" ]; then
    echo "  ! codex: old skill copies in $legacy (Codex reads both folders and lists these skills twice); remove them with ./uninstall.sh:"
    echo "      $legacy_found"
  fi
fi

echo
if [ "$problems" = 0 ]; then
  echo "Setup is up to date with this checkout."
  exit 0
fi
echo "$problems problem(s): run ./install.sh to fix them."
exit 1
