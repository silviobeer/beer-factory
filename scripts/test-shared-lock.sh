#!/usr/bin/env bash
# Real flock concurrency checks; no database, browser or external service.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
HELPER="$ROOT/skills/beerfac_4-dev/scripts/worktree.sh"
source "$ROOT/skills/beerfac_4-dev/scripts/compat.sh"
TEST_DIR=$(mktemp -d)
children=()
cleanup() {
  touch "$TEST_DIR/release"
  for pid in "${children[@]}"; do wait "$pid" 2>/dev/null || true; done
  rm -rf "$TEST_DIR"
}
trap cleanup EXIT
fail() { echo "shared-lock test: $*" >&2; exit 1; }
await_file() {
  for ((i=0; i<250; i++)); do [ ! -e "$1" ] || return 0; sleep .02; done
  fail "timed out waiting for $1"
}
expect_contention() {
  local mode="$1" rc=0
  (cd "$TEST_DIR/other" && bash "$HELPER" with-shared-lock $mode --timeout 0 -- touch "$TEST_DIR/should-not-run") >"$TEST_DIR/timeout.log" 2>&1 || rc=$?
  [ "$rc" -eq 73 ] || fail "expected contention exit 73, got $rc"
  [ ! -e "$TEST_DIR/should-not-run" ] || fail "blocked command ran"
  grep -q '^FACTORY_LOCK_WAIT ' "$TEST_DIR/timeout.log" || fail "missing early wait diagnostic"
  grep -q '^FACTORY_LOCK_TIMEOUT ' "$TEST_DIR/timeout.log" || fail "missing timeout diagnostic"
}
git init -q "$TEST_DIR/repo"
git -C "$TEST_DIR/repo" -c user.name=test -c user.email=test@example.invalid commit --allow-empty -qm init
git -C "$TEST_DIR/repo" worktree add -qb other "$TEST_DIR/other"
# Without flock the lock is exclusive-only (a shared request degrades to exclusive): one shared holder.
locations=(repo other); command -v flock >/dev/null 2>&1 || locations=(repo)
for location in "${locations[@]}"; do
  (cd "$TEST_DIR/$location" && "${TIMEOUT_BIN[@]}" 10 bash "$HELPER" with-shared-lock --shared --timeout 0 -- bash -c 'touch "$1"; while [ ! -e "$2" ]; do sleep .02; done' _ "$TEST_DIR/$location-ready" "$TEST_DIR/release") >"$TEST_DIR/$location.log" 2>&1 &
  children+=("$!")
done
await_file "$TEST_DIR/repo-ready"
[ ! -d "$TEST_DIR/other" ] || [ "${#locations[@]}" -lt 2 ] || await_file "$TEST_DIR/other-ready"
expect_contention ""
touch "$TEST_DIR/release"
for pid in "${children[@]}"; do wait "$pid" || fail "shared holder failed"; done
children=()
(cd "$TEST_DIR/repo" && bash "$HELPER" with-shared-lock --timeout 0 -- true) || fail "exclusive lock not released"
unlink "$TEST_DIR/release"
(cd "$TEST_DIR/repo" && "${TIMEOUT_BIN[@]}" 10 bash "$HELPER" with-shared-lock -- bash -c 'touch "$1"; while [ ! -e "$2" ]; do sleep .02; done' _ "$TEST_DIR/exclusive-ready" "$TEST_DIR/release") >"$TEST_DIR/exclusive.log" 2>&1 &
children+=("$!")
await_file "$TEST_DIR/exclusive-ready"
expect_contention "--shared"
expect_contention ""
touch "$TEST_DIR/release"
wait "${children[0]}"
children=()
rc=0
(cd "$TEST_DIR/repo" && bash "$HELPER" with-shared-lock --shared -- bash -c 'exit 17') || rc=$?
[ "$rc" -eq 17 ] || fail "child exit code lost"

# Lock-wait friction: a wait above FACTORY_LOG_LOCK_WAIT_MS and every timeout become a gate.friction event in the named
# PROJ's log; without FACTORY_PROJ/FACTORY_THEME nothing is written. Telemetry never changes the exit code.
EVENTS="$TEST_DIR/repo/specs/PROJ-1-test/logs/events.jsonl"
mkdir -p "$TEST_DIR/repo/specs/PROJ-1-test"
friction_count() { if [ -f "$EVENTS" ]; then jq -s '[.[] | select(.type=="gate.friction" and .data.kind=="lock_wait")] | length' "$EVENTS"; else echo 0; fi; }
hold_lock() { # holds the exclusive lock until $TEST_DIR/release exists
  rm -f "$TEST_DIR/release" "$TEST_DIR/hold-ready"
  (cd "$TEST_DIR/repo" && "${TIMEOUT_BIN[@]}" 10 bash "$HELPER" with-shared-lock -- bash -c 'touch "$1"; while [ ! -e "$2" ]; do sleep .02; done' _ "$TEST_DIR/hold-ready" "$TEST_DIR/release") >/dev/null 2>&1 &
  children+=("$!"); await_file "$TEST_DIR/hold-ready"
}
release_lock() { touch "$TEST_DIR/release"; for pid in "${children[@]}"; do wait "$pid" || true; done; children=(); }
export FACTORY_LOG_STRICT=1
# 1. Not named: no event, even for a timeout.
hold_lock
rc=0; (cd "$TEST_DIR/repo" && bash "$HELPER" with-shared-lock --timeout 0 -- true) >/dev/null 2>&1 || rc=$?
release_lock
[ "$rc" -eq 73 ] && [ "$(friction_count)" -eq 0 ] || fail "lock wait without FACTORY_PROJ must time out (73) and write no event (rc=$rc, events=$(friction_count))"
# 2. Named, a wait above the threshold: one event with the measured wait; the command still runs and keeps its exit code.
#    When FACTORY_GATE_ROUND_ID is set, lock_wait links to the gate round via parent_span_id, refs.round_id, and data.round_id.
hold_lock
# Start the timer only once the contender actually reports waiting.
(
  for ((i=0; i<250; i++)); do
    if grep -q '^FACTORY_LOCK_WAIT ' "$TEST_DIR/wait.log" 2>/dev/null; then break; fi
    sleep .02
  done
  sleep .2
  touch "$TEST_DIR/release"
) &
rc=0; (cd "$TEST_DIR/repo" && FACTORY_PROJ=1 FACTORY_THEME=test WAVE=2 FACTORY_GATE_ROUND_ID=rnd_1700000000000-42 FACTORY_LOG_LOCK_WAIT_MS=100 bash "$HELPER" with-shared-lock --timeout 5 -- bash -c 'exit 5') >"$TEST_DIR/wait.log" 2>&1 || rc=$?
wait "$!" 2>/dev/null || true; release_lock
[ "$rc" -eq 5 ] || fail "lock-wait telemetry changed the command's exit code (rc=$rc)"
[ "$(friction_count)" -eq 1 ] || fail "expected one lock_wait event, got $(friction_count)"
jq -s -e 'map(select(.type=="gate.friction")) | .[0] | .proj=="PROJ-1" and .theme=="test" and .wave==2 and .status=="degraded"
  and .parent_span_id=="rnd_1700000000000-42" and .refs.round_id=="rnd_1700000000000-42" and .data.round_id=="rnd_1700000000000-42"
  and .data.kind=="lock_wait" and .data.wait_ms>=100 and .data.mode=="exclusive" and .data.timeout_s==5 and .data.timed_out==false
  and (.data.lock|endswith("factory-shared-resources.lock")) and .actor.kind=="script"' "$EVENTS" >/dev/null \
  || fail "lock_wait event wrong: $(cat "$EVENTS")"
# 3. Named, a short wait below the default threshold (1000 ms): nothing.
hold_lock
( sleep .2; touch "$TEST_DIR/release" ) &
(cd "$TEST_DIR/repo" && FACTORY_PROJ=1 FACTORY_THEME=test bash "$HELPER" with-shared-lock --timeout 5 -- true) >/dev/null 2>&1 || fail "short wait failed"
wait "$!" 2>/dev/null || true; release_lock
[ "$(friction_count)" -eq 1 ] || fail "a wait below the threshold was reported"
# 4. Named timeout: always reported (status failed, timed_out true), exit stays 73.
hold_lock
rc=0; (cd "$TEST_DIR/repo" && FACTORY_PROJ=1 FACTORY_THEME=test bash "$HELPER" with-shared-lock --timeout 0 -- true) >/dev/null 2>&1 || rc=$?
release_lock
[ "$rc" -eq 73 ] || fail "lock timeout exit code changed by telemetry (rc=$rc)"
jq -s -e 'map(select(.type=="gate.friction")) | length==2 and (.[1] | .status=="failed" and .data.timed_out==true and (has("wave")|not) and (has("parent_span_id")|not) and ((.data | has("round_id"))|not))' "$EVENTS" >/dev/null \
  || fail "lock timeout not reported: $(cat "$EVENTS")"
# 5. An unwritable log (a symlinked events file) only loses the event, never the command.
rm -f "$EVENTS"; ln -s "$TEST_DIR/nowhere" "$EVENTS"
hold_lock
( sleep .3; touch "$TEST_DIR/release" ) &
rc=0; (cd "$TEST_DIR/repo" && FACTORY_PROJ=1 FACTORY_THEME=test FACTORY_LOG_LOCK_WAIT_MS=0 bash "$HELPER" with-shared-lock --timeout 5 -- bash -c 'exit 6') >/dev/null 2>&1 || rc=$?
wait "$!" 2>/dev/null || true; release_lock
[ "$rc" -eq 6 ] && [ ! -e "$TEST_DIR/nowhere" ] || fail "a failed event write changed the outcome (rc=$rc)"
unset FACTORY_LOG_STRICT
echo "shared-lock concurrency and diagnostics: PASS"
