#!/usr/bin/env bash
# uninstall.sh: shows the factory's skill folders and asks; declining keeps them; accepting
# removes only those folders (foreign skills and the skills directories stay); no provider
# CLI ever runs; an empty home is a no-op. Skills come from the real installers into a
# scratch home; claude/codex are fake CLIs that log their arguments, on a PATH farm so the
# host's real CLIs never count.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-uninstall: $*" >&2; exit 1; }

TOOLS="bash env sh dirname basename mkdir rm cp ls cat grep sed wc tr"
LOG="$TMP/cli.log" BIN="$TMP/bin" H="$TMP/home"
farm() { # farm: real TOOLS plus fake claude/codex
  local tool
  rm -rf "$BIN"; mkdir -p "$BIN"; : >"$LOG"
  for tool in $TOOLS claude codex; do
    case "$tool" in
      claude|codex) printf '#!/bin/sh\necho "%s $*" >>"$FAKE_LOG"\n' "$tool" >"$BIN/$tool"
                    chmod +x "$BIN/$tool" ;;
      *) ln -s "$(command -v "$tool")" "$BIN/$tool" ;;
    esac
  done
}
setup() { # setup [bare]: all three skill sets installed next to foreign skills
  rm -rf "$H"; mkdir -p "$H"
  [ "${1:-}" = bare ] && return 0
  HOME="$H" CLAUDE_HOME="$H/.claude" bash "$ROOT/scripts/install-claude.sh" >/dev/null
  HOME="$H" AGENTS_HOME="$H/.agents" bash "$ROOT/scripts/install-codex.sh" >/dev/null
  HOME="$H" ANTIGRAVITY_HOME="$H/.gemini/config" bash "$ROOT/scripts/install-antigravity.sh" >/dev/null
  mkdir -p "$H/.claude/skills/synced" "$H/.agents/skills/mine" "$H/.gemini/config/skills/own" "$H/.claude/skills/4a_checkpoint"
}
run() { # run [answer]...: one line per prompt (none: closed stdin); exit code in $rc, output in $TMP/out, $TMP/err
  rc=0
  { if [ $# -gt 0 ]; then printf '%s\n' "$@"; fi; } | env -i PATH="$BIN" HOME="$H" \
    FAKE_LOG="$LOG" "$(command -v bash)" "$ROOT/uninstall.sh" >"$TMP/out" 2>"$TMP/err" || rc=$?
}
sdir() { case "$1" in codex) echo "$H/.agents/skills" ;; antigravity) echo "$H/.gemini/config/skills" ;; *) echo "$H/.claude/skills" ;; esac; } # sdir <provider>
skill_count() { # skill_count <skills dir>: how many of the repo's skill folders are present
  local n=0 skill
  for skill in "$ROOT/skills"/*; do [ ! -d "$1/$(basename "$skill")" ] || n=$((n + 1)); done
  echo "$n"
}
total="$(find "$ROOT/skills" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')"

# Declined (closed stdin, then "n"): folders shown, nothing removed or run.
for answers in "" "n"; do
  farm; setup
  # shellcheck disable=SC2086 # split the answers into one line each
  run $answers
  [ "$rc" = 0 ] || fail "declining should exit 0, got $rc: $(cat "$TMP/err")"
  for p in claude codex antigravity; do [ "$(skill_count "$(sdir "$p")")" = "$total" ] || fail "declined '$answers': $p skills removed"; done
  grep -q "^    $H/.claude/skills/4a_checkpoint$" "$TMP/err" || fail "retired folder not listed: $(cat "$TMP/err")"
  grep -q "^    $H/.gemini/config/beerfac.env$" "$TMP/err" || fail "antigravity beerfac.env link not listed: $(cat "$TMP/err")"
  ! grep -q '/synced$\|/mine$\|/own$' "$TMP/err" || fail "foreign skills listed for removal"
  [ ! -s "$LOG" ] || fail "declined '$answers': a provider CLI ran: $(cat "$LOG")"
  grep -q 'skill folders kept' "$TMP/out" || fail "kept folders not reported"
done

# Accepted: every skill folder gone on all three providers, foreign skills and the directories stay.
farm; setup; run y
[ "$rc" = 0 ] || fail "uninstall should exit 0, got $rc"
for p in claude codex antigravity; do [ "$(skill_count "$(sdir "$p")")" = 0 ] || fail "$p factory skills left"; done
[ ! -e "$H/.claude/skills/4a_checkpoint" ] || fail "retired folder left"
[ -d "$H/.claude/skills/synced" ] && [ -d "$H/.agents/skills/mine" ] && [ -d "$H/.gemini/config/skills/own" ] || fail "foreign skills removed"
[ ! -L "$H/.gemini/config/beerfac.env" ] || fail "antigravity beerfac.env link left"
grep -q "removed $((total * 3 + 1)) skill folders" "$TMP/out" || fail "removal count wrong: $(cat "$TMP/out")"
[ ! -s "$LOG" ] || fail "a provider CLI ran: $(cat "$LOG")"

# Nothing installed: no prompt, exit 0.
farm; setup bare; run
[ "$rc" = 0 ] && grep -q 'nothing from the factory is installed' "$TMP/out" || fail "empty home not a no-op"
! grep -q '\[y/N\]' "$TMP/err" || fail "prompted with nothing installed"

# Older installs left the Codex skills in ~/.codex/skills: listed and removed with the rest, foreign skills stay.
farm; setup
mkdir -p "$H/.codex/skills/mine2"; for skill in beerfac_0_guide beerfac_5_implementing; do mkdir -p "$H/.codex/skills/$skill"; done
run y
[ "$rc" = 0 ] || fail "legacy cleanup should exit 0, got $rc: $(cat "$TMP/err")"
[ ! -e "$H/.codex/skills/beerfac_0_guide" ] && [ ! -e "$H/.codex/skills/beerfac_5_implementing" ] || fail "legacy Codex copies left"
[ -d "$H/.codex/skills/mine2" ] || fail "foreign skill in the legacy folder removed"
grep -q "removed $((total * 3 + 1 + 2)) skill folders" "$TMP/out" || fail "legacy removal count wrong: $(cat "$TMP/out")"

# ~/.agents/skills a symlink to ~/.codex/skills (one directory): listed once, not twice.
farm; setup bare
mkdir -p "$H/.codex" "$H/.agents"; HOME="$H" AGENTS_HOME="$H/.codex" bash "$ROOT/scripts/install-codex.sh" >/dev/null
ln -s "$H/.codex/skills" "$H/.agents/skills"
run n
[ "$(grep -c "/beerfac_5_implementing$" "$TMP/err")" = 1 ] || fail "symlinked folders listed twice: $(cat "$TMP/err")"

echo "test-uninstall: ok"
