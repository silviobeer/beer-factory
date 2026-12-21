#!/usr/bin/env bash
# check-setup.sh after a pull: up to date passes; a raised minimum in requirements.sh, a
# changed / new skill in the checkout, a retired folder still installed, or no install
# at all fails with the reason; foreign skills are ignored; Antigravity (optional) is compared only
# when its skills folder exists;
# nothing on the machine is changed. "Pulls" are edits to a copied checkout. PATH is a
# farm of real tools plus fake claude/codex with fixed versions. Also unit-tests version_ge.
set -euo pipefail
export FACTORY_FORGE="${FACTORY_FORGE-gitlab}" # these harnesses fake glab; test-forge.sh covers GitHub
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/lib-portable.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-check-setup: $*" >&2; exit 1; }

# version_ge: numeric per part, missing parts are 0, unknown is below any minimum.
(
  . "$ROOT/scripts/requirements.sh"
  for ok in "1.10 1.9" "22 22" "24.14.0 22" "4.4 4.4" "5.2.21 4.4" "2.0 2" "2 2.0"; do
    # shellcheck disable=SC2086 # two arguments
    version_ge $ok || fail "version_ge $ok should hold"
  done
  for no in "1.9 1.10" "18.20.0 22" "4.3.48 4.4"; do
    # shellcheck disable=SC2086
    ! version_ge $no || fail "version_ge '$no' should not hold"
  done
  ! version_ge "" 1 || fail "an unknown version must not meet a minimum"
)

CO="$TMP/checkout" H="$TMP/home" BIN="$TMP/bin"
mkdir -p "$CO" "$BIN"
cp -R "$ROOT/skills" "$ROOT/runner" "$ROOT/scripts" "$CO/"
for tool in bash env sh dirname basename mkdir mktemp rm cp ls cat grep sed head tr diff jq git node perl; do
  ln -s "$(command -v "$tool")" "$BIN/$tool"
done
printf '#!/bin/sh\necho "2.1.220 (Claude Code)"\n' >"$BIN/claude"
printf '#!/bin/sh\necho "codex-cli 0.163.0"\n' >"$BIN/codex"
printf '#!/bin/sh\necho "glab 1.60.0 (test)"\n' >"$BIN/glab" # the pipeline image has no glab
chmod +x "$BIN/claude" "$BIN/codex" "$BIN/glab"

install_all() { # install_all: both skill sets from the checkout into a fresh scratch home
  rm -rf "$H"; mkdir -p "$H"
  HOME="$H" CLAUDE_HOME="$H/.claude" bash "$CO/scripts/install-claude.sh" >/dev/null
  HOME="$H" AGENTS_HOME="$H/.agents" bash "$CO/scripts/install-codex.sh" >/dev/null
}
run() { # run: check-setup from the checkout; exit code in $rc, output in $TMP/out
  rc=0
  env -i FACTORY_FORGE="$FACTORY_FORGE" PATH="$BIN" HOME="$H" CLAUDE_HOME="$H/.claude" AGENTS_HOME="$H/.agents" ANTIGRAVITY_HOME="$H/.gemini/config" \
    "$(command -v bash)" "$CO/scripts/check-setup.sh" >"$TMP/out" 2>&1 || rc=$?
}
has_line() { grep -qF -- "$1" "$TMP/out" || fail "expected '$1' in: $(cat "$TMP/out")"; }
total="$(find "$CO/skills" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')"

# Up to date, with a foreign skill next to the factory's skills: passes, and changes nothing.
install_all; mkdir -p "$H/.claude/skills/synced"
# -A, not -a: the ".." entry is $TMP itself, which run() writes to (its size changes on APFS).
snapshot() { (cd "$TMP" && ls -lAR home); }
before="$(snapshot)"
run
[ "$rc" = 0 ] || fail "up-to-date setup should exit 0, got $rc: $(cat "$TMP/out")"
has_line "  ✓ codex 0.163.0"; has_line "  ✓ glab 1.60.0 (>= 1.53)"; has_line "  ✓ claude: $total skills match"; has_line "  ✓ codex: $total skills match"
has_line "Setup is up to date with this checkout."
! grep -q 'antigravity' "$TMP/out" || fail "antigravity compared although not installed: $(cat "$TMP/out")"
after="$(snapshot)"
[ "$after" = "$before" ] || fail "check-setup changed the machine: $(diff <(echo "$before") <(echo "$after"))"

# A pull raises a minimum: the tool is flagged with both versions.
cp "$CO/scripts/requirements.sh" "$CO/scripts/requirements.sh.bak"
sed_i 's/^REQ_CODEX=$/REQ_CODEX=0.200/' "$CO/scripts/requirements.sh"
run
[ "$rc" = 1 ] || fail "raised minimum should exit 1, got $rc"
has_line "  ✗ codex: found 0.163.0, need >= 0.200: macOS: brew install --cask codex; elsewhere: curl"
has_line "1 problem(s): run ./install.sh to fix them."
mv "$CO/scripts/requirements.sh.bak" "$CO/scripts/requirements.sh"

# A pull changes a skill: that folder is flagged for both providers, until each is reinstalled.
echo "pulled change" >>"$CO/skills/beerfac_4-dev/SKILL.md"
run
[ "$rc" = 1 ] || fail "changed skill should exit 1, got $rc"
has_line "  ✗ claude: changed in this checkout: beerfac_4-dev"; has_line "  ✗ codex: changed in this checkout: beerfac_4-dev"
HOME="$H" CLAUDE_HOME="$H/.claude" bash "$CO/scripts/install-claude.sh" >/dev/null
run
has_line "  ✓ claude: $total skills match"; has_line "  ✗ codex: changed in this checkout: beerfac_4-dev"
HOME="$H" AGENTS_HOME="$H/.agents" bash "$CO/scripts/install-codex.sh" >/dev/null
run; [ "$rc" = 0 ] || fail "reinstalling should clear the changed skill: $(cat "$TMP/out")"

# A pull adds a skill; a retired folder lingers.
mkdir -p "$CO/skills/zz_new"; echo '---' >"$CO/skills/zz_new/SKILL.md"
mkdir -p "$H/.claude/skills/4b_setup" "$H/.claude/skills/1_concept" # folded away; named before the beerfac_ prefix
run
[ "$rc" = 1 ] || fail "new and retired skills should exit 1, got $rc"
has_line "  ✗ codex: new in this checkout, not installed: zz_new"
has_line "  ✗ claude: retired, still installed: 4b_setup 1_concept"
has_line "  ✗ claude: new in this checkout, not installed: zz_new"
has_line "2 problem(s)"
rm -rf "$CO/skills/zz_new"

# Nothing installed: both providers say so.
rm -rf "$H"; mkdir -p "$H"; run
[ "$rc" = 1 ] || fail "no install should exit 1, got $rc"
has_line "  ✗ claude: not installed in $H/.claude/skills"; has_line "  ✗ codex: not installed in $H/.agents/skills"

# Foreign Antigravity skills alone (no factory install, no factory.env) must not be flagged.
install_all; mkdir -p "$H/.gemini/config/skills/my-own-skill"; run
[ "$rc" = 0 ] || fail "foreign antigravity skills alone must exit 0, got $rc: $(cat "$TMP/out")"
! grep -q 'antigravity' "$TMP/out" || fail "foreign antigravity skills should not trigger comparison: $(cat "$TMP/out")"

# Antigravity installed: compared like the others, a changed skill flagged until it is reinstalled.
install_all; HOME="$H" ANTIGRAVITY_HOME="$H/.gemini/config" bash "$CO/scripts/install-antigravity.sh" >/dev/null 2>&1
run
[ "$rc" = 0 ] || fail "up-to-date antigravity install should exit 0, got $rc: $(cat "$TMP/out")"
has_line "  ✓ antigravity: $total skills match"
echo "pulled change" >>"$CO/skills/beerfac_4-dev/SKILL.md"
HOME="$H" CLAUDE_HOME="$H/.claude" bash "$CO/scripts/install-claude.sh" >/dev/null
HOME="$H" AGENTS_HOME="$H/.agents" bash "$CO/scripts/install-codex.sh" >/dev/null
run
[ "$rc" = 1 ] || fail "changed antigravity skill should exit 1, got $rc"
has_line "  ✗ antigravity: changed in this checkout: beerfac_4-dev"; has_line "1 problem(s)"
rm -rf "$H/.gemini/config/skills"/*; run
has_line "  ✗ antigravity: not installed in $H/.gemini/config/skills"

# Old Codex copies in ~/.codex/skills (a second folder): warned, not a problem.
install_all; mkdir -p "$H/.codex/skills/beerfac_0_guide"; run
[ "$rc" = 0 ] || fail "old Codex copies must only warn, got $rc: $(cat "$TMP/out")"
has_line "  ! codex: old skill copies in $H/.codex/skills"
rm -rf "$H/.codex"

echo "test-check-setup: ok"
