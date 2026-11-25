#!/usr/bin/env bash
# install-claude.sh / install-codex.sh / uninstall.sh: --global (default, honours
# CLAUDE_HOME/AGENTS_HOME) versus --project <dir>, and the install.sh scope flags.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-install-scope: $*" >&2; exit 1; }
H="$TMP/home"; mkdir -p "$H"
# a project path with a space exercises the quoting
P="$TMP/my project"; mkdir -p "$P"
run() { env -u CLAUDE_HOME -u CODEX_HOME -u AGENTS_HOME HOME="$H" "$@"; }

# --- global default: ~/.claude and ~/.agents (the Codex docs' folder), readable ~ paths in the text ---
# copies from before every skill got the beerfac_ prefix (and a skill that is not ours) are already there
mkdir -p "$H/.claude/skills/1_concept" "$H/.claude/skills/chain" "$H/.agents/skills/5_executing" "$H/.claude/skills/mine"
run bash "$ROOT/scripts/install-claude.sh" >/dev/null
run bash "$ROOT/scripts/install-codex.sh" >/dev/null
[ ! -e "$H/.claude/skills/1_concept" ] && [ ! -e "$H/.claude/skills/chain" ] && [ ! -e "$H/.agents/skills/5_executing" ] || fail "install left the unprefixed skill folders"
[ -d "$H/.claude/skills/mine" ] || fail "install removed a skill it does not ship"
[ -f "$H/.claude/skills/beerfac_5_executing/SKILL.md" ] || fail "global claude install missing"
[ -f "$H/.agents/skills/beerfac_5_executing/SKILL.md" ] || fail "global codex install missing"
[ ! -e "$H/.codex" ] || fail "global codex install wrote into ~/.codex"
grep -rqF '~/.claude/skills/' "$H/.claude/skills/beerfac_cross-review/SKILL.md" || fail "default claude text lost ~/.claude/skills"
grep -rqF '~/.agents/skills/' "$H/.agents/skills/beerfac_cross-review/SKILL.md" || fail "default codex text lost ~/.agents/skills"
[ -f "$H/.claude/skills/beerfac_5_executing/runner/run-phase.sh" ] || fail "runner not shipped"

# --- CLAUDE_HOME / AGENTS_HOME: the skills' text names the folder really used ---
H2="$TMP/custom"; mkdir -p "$H2"
env HOME="$H" CLAUDE_HOME="$H2/c" bash "$ROOT/scripts/install-claude.sh" >/dev/null
env HOME="$H" AGENTS_HOME="$H2/x" bash "$ROOT/scripts/install-codex.sh" >/dev/null
grep -qF "$H2/c/skills/beerfac_chain/scripts/chain" "$H2/c/skills/beerfac_cross-review/SKILL.md" || fail "CLAUDE_HOME not rendered into the text"
grep -qF "$H2/x/skills/beerfac_chain/scripts/chain" "$H2/x/skills/beerfac_cross-review/SKILL.md" || fail "AGENTS_HOME not rendered into the text"
! grep -rqF '~/.claude/skills' "$H2/c/skills/beerfac_cross-review/SKILL.md" || fail "custom claude home still names ~/.claude"
# an explicit --global behaves like no flag
env HOME="$H" CLAUDE_HOME="$H2/g" bash "$ROOT/scripts/install-claude.sh" --global >/dev/null
[ -f "$H2/g/skills/beerfac_0_chain-guide/SKILL.md" ] || fail "--global ignored"

# --- old installs: chain copies in ~/.codex/skills would be listed twice by Codex ---
H6="$TMP/home6"; mkdir -p "$H6/.codex/skills/beerfac_0_chain-guide" "$H6/.codex/skills/mine"
env -u AGENTS_HOME -u CODEX_HOME HOME="$H6" bash "$ROOT/scripts/install-codex.sh" >"$TMP/o6" 2>"$TMP/e6"
grep -q 'old chain copies still in' "$TMP/e6" && grep -q 'beerfac_0_chain-guide' "$TMP/e6" || fail "no warning about the old Codex folder: $(cat "$TMP/e6")"
[ -d "$H6/.codex/skills/beerfac_0_chain-guide" ] || fail "the installer must not delete the old copies itself"
# the same directory behind a symlink is not a second copy
H7="$TMP/home7"; mkdir -p "$H7/.codex" "$H7/.agents"
env -u AGENTS_HOME -u CODEX_HOME HOME="$H7" bash "$ROOT/scripts/install-codex.sh" >/dev/null 2>&1
mv "$H7/.agents/skills" "$H7/.codex/skills"; ln -s "$H7/.codex/skills" "$H7/.agents/skills"
env -u AGENTS_HOME -u CODEX_HOME HOME="$H7" bash "$ROOT/scripts/install-codex.sh" >/dev/null 2>"$TMP/e7"
! grep -q 'old chain copies' "$TMP/e7" || fail "symlinked folder reported as an old copy: $(cat "$TMP/e7")"

# --- --project: only the project, nothing global ---
H3="$TMP/home3"; mkdir -p "$H3"
env HOME="$H3" bash "$ROOT/scripts/install-claude.sh" --project "$P" >/dev/null
env HOME="$H3" bash "$ROOT/scripts/install-codex.sh" --project "$P" >/dev/null
[ -f "$P/.claude/skills/beerfac_5_executing/SKILL.md" ] || fail "project claude install missing"
[ -f "$P/.agents/skills/beerfac_5_executing/SKILL.md" ] || fail "project codex install missing"
[ -f "$P/.claude/skills/beerfac_5_executing/runner/run-phase.sh" ] || fail "project install has no runner"
[ -z "$(ls -A "$H3")" ] || fail "--project wrote into HOME: $(ls -A "$H3")"
real="$(cd "$P" && pwd -P)"
grep -qF "$real/.claude/skills/beerfac_chain/scripts/chain" "$P/.claude/skills/beerfac_cross-review/SKILL.md" || fail "project claude text does not name the project folder"
grep -qF "$real/.agents/skills/beerfac_chain/scripts/chain" "$P/.agents/skills/beerfac_cross-review/SKILL.md" || fail "project codex text does not name the project folder"
! grep -rqF '~/.claude' "$P/.claude/skills/beerfac_cross-review/SKILL.md" || fail "project claude text still names ~/.claude"
# other skills in the project folder survive a re-install
mkdir -p "$P/.claude/skills/mine"; echo keep >"$P/.claude/skills/mine/SKILL.md"
env HOME="$H3" bash "$ROOT/scripts/install-claude.sh" --project "$P" >/dev/null
[ -f "$P/.claude/skills/mine/SKILL.md" ] || fail "re-install removed a foreign skill"

# --- argument errors exit 2 and install nothing ---
for args in "--project" "--project $TMP/does-not-exist" "--bogus" "extra"; do
  rc=0; # shellcheck disable=SC2086
  env HOME="$TMP/home4" bash "$ROOT/scripts/install-claude.sh" $args >/dev/null 2>&1 || rc=$?
  [ "$rc" = 2 ] || fail "install-claude.sh $args should exit 2, got $rc"
done
[ ! -e "$TMP/home4" ] || fail "a rejected call installed something"

# --- uninstall --project removes only the project's chain folders ---
printf 'y\n' | env HOME="$H3" bash "$ROOT/scripts/uninstall.sh" --project "$P" >/dev/null 2>&1 || fail "uninstall --project failed"
[ ! -e "$P/.claude/skills/beerfac_5_executing" ] && [ ! -e "$P/.agents/skills/beerfac_5_executing" ] || fail "uninstall --project left chain folders"
[ -f "$P/.claude/skills/mine/SKILL.md" ] || fail "uninstall --project removed a foreign skill"
[ -f "$H/.claude/skills/beerfac_5_executing/SKILL.md" ] || fail "uninstall --project touched the global install"
rc=0; env HOME="$H3" bash "$ROOT/scripts/uninstall.sh" --project "$TMP/does-not-exist" >/dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] || fail "uninstall --project <missing> should exit 2, got $rc"

# --- install.sh rejects bad scope arguments before it touches anything ---
for args in "--project" "--project $TMP/does-not-exist" "--bogus"; do
  rc=0; # shellcheck disable=SC2086
  env HOME="$TMP/home5" bash "$ROOT/scripts/install.sh" $args >/dev/null 2>&1 </dev/null || rc=$?
  [ "$rc" = 2 ] || fail "install.sh $args should exit 2, got $rc"
done
[ ! -e "$TMP/home5" ] || fail "install.sh created HOME content on a bad argument"

echo "test-install-scope: ok"
