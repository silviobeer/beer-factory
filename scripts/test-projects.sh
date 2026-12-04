#!/usr/bin/env bash
# `factory projects next|list` and the project status in state.json: the PROJ folders are the only
# record of the numbers (900 and up reserved), every PROJ folder carries a state.json, and its
# .lifecycle / .depends_on replace the roadmap file.
set -euo pipefail
export FACTORY_ENV=/dev/null # never the developer's projects folder
unset FACTORY_PROJECTS_DIR

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-projects: $*" >&2; exit 1; }
FACTORY="$ROOT/skills/beerfac_factory/scripts/factory"
factory() { bash "$FACTORY" "$@"; }

repo="$TMP/repo"; mkdir -p "$repo"; git init -q "$repo"; cd "$repo"

# --- next: read from the folders, nothing else ---
[ "$(factory projects next)" = 1 ] || fail "no projects folder yet should give 1"
mkdir -p specs/PROJ-1-auth specs/PROJ-3-stock specs/PROJ-007-reports specs/PROJ-900-demo specs/PROJ-901-example \
  specs/_clarification specs/PROJ-x-not-a-number specs/PROJ-12
touch specs/PROJ-50-a-file
[ "$(factory projects next)" = 8 ] || fail "next should be highest below 900 plus one (8), got $(factory projects next)"
[ "$(cd specs/PROJ-1-auth && factory projects next)" = 8 ] || fail "next must not depend on the current folder inside the repo"
ext="$TMP/shared projects"; mkdir -p "$ext/PROJ-41-elsewhere"
[ "$(FACTORY_PROJECTS_DIR="$ext" factory projects next)" = 42 ] || fail "FACTORY_PROJECTS_DIR not used for next"
mkdir -p "$ext/PROJ-899-last"
rc=0; FACTORY_PROJECTS_DIR="$ext" factory projects next >/dev/null 2>"$TMP/err" || rc=$?
[ "$rc" = 1 ] && grep -q 'no free PROJ number below 900' "$TMP/err" || fail "exhausted range should exit 1: rc=$rc $(cat "$TMP/err")"
rc=0; factory projects nxt >/dev/null 2>"$TMP/err" || rc=$?
[ "$rc" = 64 ] && grep -q "unknown action 'nxt'" "$TMP/err" || fail "a mistyped action must not print the folder: rc=$rc $(cat "$TMP/err")"
[ "$(factory projects)" = "$(pwd -P)/specs" ] || fail "bare 'factory projects' must still print the folder: $(factory projects)"

# --- state.json: project status next to the run ---
factory state init 1 auth >/dev/null
[ "$(factory state get 1 auth .lifecycle)" = concept ] || fail "init should default to concept"
factory state init 3 stock planned >/dev/null
[ "$(factory state get 3 stock '.lifecycle + " " + .phase + ":" + .status')" = "planned CP1:pending" ] || fail "init planned"
rc=0; factory state init 007 reports building >/dev/null 2>&1 || rc=$?; [ "$rc" = 1 ] || fail "init must refuse a status other than planned/concept"
[ ! -e specs/PROJ-007-reports/state.json ] || fail "refused init wrote a file"
factory state set 3 stock .depends_on '["PROJ-1"]'
rc=0; factory state set 3 stock .depends_on '["auth"]' 2>/dev/null || rc=$?; [ "$rc" = 1 ] || fail "depends_on must hold PROJ ids"
rc=0; factory state set 3 stock .lifecycle done 2>/dev/null || rc=$?; [ "$rc" = 1 ] || fail "unknown project status must be refused"
[ "$(factory state get 3 stock '.lifecycle + " " + (.depends_on | join(","))')" = "planned PROJ-1" ] || fail "refused writes changed the file"
# Checkpoint 1 approval is what makes a PROJ `building`; shipped and dropped are never overwritten
factory state transition 1 auth CP1 running >/dev/null
[ "$(factory state get 1 auth .lifecycle)" = concept ] || fail "running must not change the project status"
factory state transition 1 auth CP1 approved >/dev/null
[ "$(factory state get 1 auth .lifecycle)" = building ] || fail "CP1 approved should set building"
factory state set 3 stock .lifecycle dropped
factory state transition 3 stock CP1 running >/dev/null; factory state transition 3 stock CP1 approved >/dev/null
[ "$(factory state get 3 stock .lifecycle)" = dropped ] || fail "a dropped PROJ must stay dropped"
factory state set 3 stock .lifecycle planned

# --- list: status, run, dependencies; a state.json from before the field; a folder without one ---
jq -n '{proj:"PROJ-900", theme:"demo", phase:"P5", status:"running", updated_at:"2026-01-01T00:00:00Z"}' >specs/PROJ-900-demo/state.json
jq -n '{proj:"PROJ-901", theme:"example", phase:"done", status:"done", updated_at:"2026-01-01T00:00:00Z"}' >specs/PROJ-901-example/state.json
out="$(factory projects list 2>"$TMP/err")" || fail "list failed: $(cat "$TMP/err")"
row() { printf '%s\n' "$out" | awk -v p="$1" '$1 == p { print $2, $3, $4, $5, $6 }'; }
[ "$(row PROJ-1)" = "auth building CP1:approved - -" ] || fail "row PROJ-1: $(row PROJ-1)"
[ "$(row PROJ-3)" = "stock planned CP1:approved PROJ-1 PROJ-1" ] || fail "row PROJ-3 (waits for PROJ-1): $(row PROJ-3)"
[ "$(row PROJ-007)" = "reports - - - -" ] || fail "row PROJ-007 (no state.json, number as the folder spells it): $(row PROJ-007)"
[ "$(row PROJ-900)" = "demo building? P5:running - -" ] || fail "row PROJ-900 (status implied by the run): $(row PROJ-900)"
[ "$(row PROJ-901)" = "example shipped? done:done - -" ] || fail "row PROJ-901: $(row PROJ-901)"
[ "$(printf '%s\n' "$out" | awk 'NR > 1 { print $1 }' | tr '\n' ' ')" = "PROJ-1 PROJ-3 PROJ-007 PROJ-900 PROJ-901 " ] || fail "list order or stray folders: $out"
grep -q 'no state.json in: PROJ-007-reports' "$TMP/err" || fail "missing state.json not reported: $(cat "$TMP/err")"
rc=0; factory projects list --check >/dev/null 2>&1 || rc=$?; [ "$rc" = 1 ] || fail "--check should exit 1 while a PROJ folder has no state.json"
factory state set 1 auth .lifecycle shipped
[ "$(factory projects list --json 2>/dev/null | jq -c '[.[] | select(.proj == "PROJ-3") | .lifecycle, .depends_on, .waits_for]')" = '["planned",["PROJ-1"],[]]' ] \
  || fail "a shipped dependency must no longer be waited for"
factory state init 007 reports planned >/dev/null
# a dependency is the PROJ with that number, however its folder spells it; a dropped one is marked, not hidden
factory state set 3 stock .depends_on '["PROJ-7","PROJ-1"]'
[ "$(factory projects list --json | jq -c '.[] | select(.proj == "PROJ-3") | .waits_for')" = '["PROJ-7"]' ] || fail "PROJ-7 must be found as PROJ-007 and wait while it is planned"
factory state set 007 reports .lifecycle shipped
[ "$(factory projects list --json | jq -c '.[] | select(.proj == "PROJ-3") | .waits_for')" = '[]' ] || fail "a shipped PROJ-007 must release the PROJ that depends on PROJ-7"
factory state set 007 reports .lifecycle dropped
[ "$(factory projects list | awk '$1 == "PROJ-3" { print $6 }')" = "PROJ-7(dropped)" ] || fail "a dropped dependency must be marked: $(factory projects list | awk '$1 == "PROJ-3"')"
factory state set 3 stock .depends_on '["PROJ-1"]'
factory projects list --check >/dev/null 2>"$TMP/err" || fail "--check should pass once every PROJ folder has a state.json: $(cat "$TMP/err")"
[ ! -s "$TMP/err" ] || fail "nothing to report expected: $(cat "$TMP/err")"
[ "$(FACTORY_PROJECTS_DIR="$TMP/none" factory projects list)" = "No PROJ folder in $TMP/none" ] || fail "empty list message"
# two folders with one number: reported, and --check fails
mkdir -p specs/PROJ-3-twin; factory state init 3 twin >/dev/null
rc=0; factory projects list --check >/dev/null 2>"$TMP/err" || rc=$?
[ "$rc" = 1 ] && grep -q 'one PROJ number on more than one folder: PROJ-3-stock = PROJ-3-twin' "$TMP/err" || fail "a doubled number must fail --check: rc=$rc $(cat "$TMP/err")"
rm -rf specs/PROJ-3-twin
rc=0; factory projects list --nope >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "unknown list option should exit 64, got $rc"

# --- pull: fast-forward the repository that holds the configured projects folder, never more ---
git -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init
[ "$(factory projects pull)" = "factory projects: no projects folder is configured (FACTORY_PROJECTS_DIR), nothing to pull" ] \
  || fail "without a configured folder the developer's own repo must not be pulled: $(factory projects pull)"
[ "$(FACTORY_PROJECTS_DIR="$TMP/none" factory projects pull)" = "factory projects: $TMP/none is not in a git repository, nothing to pull" ] || fail "pull without a repository"
grep -q 'has no upstream, nothing to pull' <<<"$(FACTORY_PROJECTS_DIR="$repo/specs" factory projects pull)" || fail "pull without an upstream should be a no-op"
g() { git -c user.name=t -c user.email=t@example.invalid -c init.defaultBranch=main "$@"; }
g init -q --bare "$TMP/remote.git"
g clone -q "$TMP/remote.git" "$TMP/alice" 2>/dev/null; g clone -q "$TMP/remote.git" "$TMP/bob" 2>/dev/null
( cd "$TMP/alice" && mkdir PROJ-1-first && touch PROJ-1-first/.keep && g add -A && g commit -q -m one && g push -q origin HEAD 2>/dev/null )
branch="$(git -C "$TMP/alice" symbolic-ref --short HEAD)"
( cd "$TMP/bob" && git symbolic-ref HEAD "refs/heads/$branch" && git config "branch.$branch.remote" origin && git config "branch.$branch.merge" "refs/heads/$branch" )
bob() { ( cd "$TMP/bob" && FACTORY_PROJECTS_DIR="$TMP/bob" "$@" ); }
[ "$(bob bash "$FACTORY" projects next)" = 1 ] || fail "bob should not see alice's PROJ before the pull"
grep -q '^factory projects: pulled .*/bob (branch ' <<<"$(bob bash "$FACTORY" projects pull)" || fail "pull into a fresh clone"
[ "$(bob bash "$FACTORY" projects next)" = 2 ] || fail "after the pull the next number must count alice's PROJ"
grep -q 'is up to date' <<<"$(bob bash "$FACTORY" projects pull)" || fail "second pull should report up to date"
# a diverged branch is reported and left alone
( cd "$TMP/alice" && mkdir PROJ-2-second && touch PROJ-2-second/.keep && g add -A && g commit -q -m two && g push -q origin HEAD 2>/dev/null )
( cd "$TMP/bob" && mkdir PROJ-2-mine && touch PROJ-2-mine/.keep && g add -A && g commit -q -m mine )
head="$(git -C "$TMP/bob" rev-parse HEAD)"
rc=0; bob bash "$FACTORY" projects pull >/dev/null 2>"$TMP/err" || rc=$?
[ "$rc" = 1 ] && grep -q 'could not pull' "$TMP/err" || fail "a diverged branch should exit 1: rc=$rc $(cat "$TMP/err")"
[ "$(git -C "$TMP/bob" rev-parse HEAD)" = "$head" ] && [ -d "$TMP/bob/PROJ-2-mine" ] || fail "a failed pull must leave the checkout alone"
# a branch that is not on the remote yet has nothing to pull; an unreachable remote is a failure
( cd "$TMP/bob" && git checkout -q -b local-only && git config branch.local-only.remote origin && git config branch.local-only.merge refs/heads/local-only )
grep -q 'is not on origin yet, nothing to pull' <<<"$(bob bash "$FACTORY" projects pull)" || fail "a never-pushed branch should be a no-op: $(bob bash "$FACTORY" projects pull 2>&1)"
git -C "$TMP/bob" remote set-url origin "$TMP/gone.git"
rc=0; bob bash "$FACTORY" projects pull >/dev/null 2>"$TMP/err" || rc=$?
[ "$rc" = 1 ] && grep -q 'could not pull' "$TMP/err" || fail "an unreachable remote should exit 1: rc=$rc"
rc=0; factory projects pull extra >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "pull takes no argument"

echo "test-projects: ok"
