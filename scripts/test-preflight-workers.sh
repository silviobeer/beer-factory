#!/usr/bin/env bash
# Behavior tests for P0 preflight's host-cores / resources.test_workers information lines.
# The lines are informational only: they never change the verdict or the exit code.
# PREFLIGHT_CORES_OVERRIDE (used by preflight for this info line only) replaces the detected
# core count so the hint can be asserted independent of the host.
set -euo pipefail
export FACTORY_FORGE="${FACTORY_FORGE-gitlab}" # these harnesses fake glab; test-forge.sh covers GitHub
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }

# Fake bin: glab/claude/npx stubs, as in test-preflight-coderabbit.sh.
FAKE_BIN="$TMP/bin"
mkdir -p "$FAKE_BIN"
for command_name in glab claude; do
  printf '#!/usr/bin/env bash\nexit 0\n' >"$FAKE_BIN/$command_name"
  chmod +x "$FAKE_BIN/$command_name"
done
printf '#!/usr/bin/env bash\nexit 1\n' >"$FAKE_BIN/npx"
chmod +x "$FAKE_BIN/npx"
CLEAN_PATH=$(IFS=:; out=""; for d in $PATH; do [[ -x "$d/coderabbit" ]] || out+="${out:+:}$d"; done; printf '%s' "$out")

# run_case <config-json|-> <cores-override|-> ; sets RC and OUT (the plan folder is empty, so the exit code
# is whatever the unrelated checks produce; it must be the same with and without the info lines' inputs)
run_case() {
  local config="$1" cores="$2" work
  work="$(mktemp -d "$TMP/case.XXXXXX")"
  mkdir -p "$work/specs/PROJ-1-w/3-4_plan"
  [[ "$config" == - ]] || printf '%s\n' "$config" >"$work/specs/PROJ-1-w/3-4_plan/wave-gate-config.json"
  local -a envs=(PATH="$FAKE_BIN:$CLEAN_PATH" PREFLIGHT_SKIP_LIVE_PROBE=1 PREFLIGHT_CODEX_INACTIVE=1)
  [[ "$cores" == - ]] || envs+=(PREFLIGHT_CORES_OVERRIDE="$cores")
  set +e
  OUT=$(cd "$work" && env "${envs[@]}" bash "$ROOT/skills/beerfac_5_implementing/scripts/preflight.sh" 1 w 2>&1)
  RC=$?
  set -e
}

HINT='uses a fraction of the'

# (a) no config at all: host line with unset value, no hint, preflight still runs
run_case - 12
BASE_RC=$RC
grep -qF "ℹ host: 12 cores; resources.test_workers=unset (the test runner's own default)" <<<"$OUT" || fail "no-config host line missing: $OUT"
! grep -qF "$HINT" <<<"$OUT" || fail "hint printed without test_workers"

# (b) config without test_workers: unset
run_case '{"resources":{"max_parallel_commands":2}}' 12
grep -qF "resources.test_workers=unset" <<<"$OUT" || fail "unset value not reported: $OUT"
! grep -qF "$HINT" <<<"$OUT" || fail "hint printed without test_workers"
[[ "$RC" -eq "$BASE_RC" ]] || fail "exit code changed by a config without test_workers ($RC vs $BASE_RC)"

# (c) test_workers=8: value reported; 8*4 >= 12 so no hint
run_case '{"resources":{"test_workers":8}}' 12
grep -qF "ℹ host: 12 cores; resources.test_workers=8" <<<"$OUT" || fail "value 8 not reported: $OUT"
! grep -qF "$HINT" <<<"$OUT" || fail "hint printed for test_workers=8 on 12 cores"
[[ "$RC" -eq "$BASE_RC" ]] || fail "exit code changed by test_workers=8 ($RC vs $BASE_RC)"

# (d) test_workers=2 on 12 cores: 2*4 < 12 -> hint
run_case '{"resources":{"test_workers":2}}' 12
grep -qF "ℹ host: 12 cores; resources.test_workers=2" <<<"$OUT" || fail "value 2 not reported: $OUT"
grep -qF "ℹ test_workers=2 uses a fraction of the 12 cores; measure a higher value (beerfac_4_plan-implementation/references/wave-gate-config.md)" <<<"$OUT" || fail "hint missing for test_workers=2 on 12 cores: $OUT"
[[ "$RC" -eq "$BASE_RC" ]] || fail "exit code changed by the hint ($RC vs $BASE_RC)"

# (e) boundary: 3*4 = 12 is not below 12 -> no hint; invalid values (rejected earlier by the resource policy check) never hint
run_case '{"resources":{"test_workers":3}}' 12
! grep -qF "$HINT" <<<"$OUT" || fail "hint printed at the 3x4=12 boundary"
for bad in '"2"' 0 -1 null; do
  run_case "{\"resources\":{\"test_workers\":$bad}}" 12
  ! grep -qF "$HINT" <<<"$OUT" || fail "hint printed for test_workers=$bad"
done

# (f) detected core count (no override) is a number or '?'
run_case - -
grep -Eq 'ℹ host: ([0-9]+|\?) cores;' <<<"$OUT" || fail "detected core count malformed: $OUT"

# Note: without jq the shared resource policy check (compat.sh) stops preflight before this info line,
# so the jq-less path is not reachable here; the info line itself degrades to 'unset' when jq is absent.

# check.completed: preflight records one event in <projects>/PROJ-<X>-<theme>/logs/events.jsonl on every exit (strict
# logging, so a lost event fails); report and exit code equal a run with logging off. No PROJ folder: nothing, silently.
logged_case() { # <projects> <proj-x> <theme> -> sets RC; fails when logging changed the output or the exit code
  local projects="$1" work_on work_off on off out_on out_off # one fresh work folder per run: preflight writes into it
  work_on="$(mktemp -d "$TMP/case.XXXXXX")" work_off="$(mktemp -d "$TMP/case.XXXXXX")"
  local -a envs=(PATH="$FAKE_BIN:$CLEAN_PATH" PREFLIGHT_SKIP_LIVE_PROBE=1 PREFLIGHT_CODEX_INACTIVE=1 PREFLIGHT_CORES_OVERRIDE=12 FACTORY_PROJECTS_DIR="$projects")
  set +e
  out_off=$(cd "$work_off" && env "${envs[@]}" FACTORY_LOG=off bash "$ROOT/skills/beerfac_5_implementing/scripts/preflight.sh" "$2" "$3" 2>&1 | grep -v '^waiting '); off=${PIPESTATUS[0]}
  out_on=$(cd "$work_on" && env "${envs[@]}" FACTORY_LOG_STRICT=1 bash "$ROOT/skills/beerfac_5_implementing/scripts/preflight.sh" "$2" "$3" 2>&1 | grep -v '^waiting '); on=${PIPESTATUS[0]}
  set -e
  [[ "$on" -eq "$off" ]] || fail "check.completed: exit $on with logging, $off without ($out_on)"
  [[ "$out_on" == "$out_off" ]] || fail "check.completed: logging changed the preflight report: $(diff <(echo "$out_off") <(echo "$out_on"))"
  RC=$on
}
PROJECTS="$TMP/projects"; EVENTS="$PROJECTS/PROJ-1-w/logs/events.jsonl"; mkdir -p "$PROJECTS/PROJ-1-w/3-4_plan"
logged_case "$PROJECTS" 1 w
[[ "$(wc -l <"$EVENTS")" -eq 1 ]] || fail "check.completed: expected one event: $(cat "$EVENTS")"
if [[ "$RC" -eq 0 ]]; then want='.status == "ok" and .data.ok == true and .data.errors == 0'; else want='.status == "failed" and .data.ok == false and .data.errors >= 1'; fi
jq -e --argjson rc "$RC" ".type == \"check.completed\" and .proj == \"PROJ-1\" and .theme == \"w\" and .step == \"5\" and .data.check == \"preflight\"
  and .data.step == \"5\" and .data.exit_code == \$rc and (.data.warnings | type == \"number\") and (.data.duration_ms | type == \"number\") and $want" "$EVENTS" >/dev/null \
  || fail "check.completed: event does not match (exit $RC): $(cat "$EVENTS")"
logged_case "$PROJECTS" 2 missing
[[ ! -e "$PROJECTS/PROJ-2-missing" && "$(wc -l <"$EVENTS")" -eq 1 ]] || fail "check.completed: recorded without a PROJ folder"

echo 'preflight test_workers info tests: PASS'
