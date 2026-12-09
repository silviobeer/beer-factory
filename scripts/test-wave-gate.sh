#!/usr/bin/env bash
# Deterministic end-to-end controls for both platform wave-gate variants.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
# Agent homes of the tests only: the telemetry suite plants a worker transcript there that the gate must never scan.
export CLAUDE_CONFIG_DIR="$TMP/claude-home" CODEX_HOME="$TMP/codex-home"

fail() { echo "FAIL: $*" >&2; exit 1; }
expect_fail() { set +e; "$@" >"$GATE_OUT" 2>&1; local rc=$?; set -e; [[ "$rc" -ne 0 ]] || fail "$LABEL: expected failure"; }
expect_rc() { local expected="$1"; shift; set +e; "$@" >"$GATE_OUT" 2>&1; local rc=$?; set -e; [[ "$rc" -eq "$expected" ]] || fail "$LABEL: got rc=$rc, expected $expected"; }

case_dir() {
  local name="$1"
  CASE="$TMP/$PLATFORM-$name"; LABEL="$PLATFORM/$name"; CASE_LOG="$TMP/$PLATFORM-$name-counter"; GATE_OUT="$TMP/$PLATFORM-$name.out"
  mkdir -p "$CASE/specs/PROJ-1-test/3-4_plan" "$CASE/specs/PROJ-1-test/5_progress" "$CASE/bin" "$CASE/scripts"
  printf '# Progress\n' >"$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md"
  printf '%s\n' '#!/usr/bin/env bash' '[[ -z "${CR_CALL_LOG:-}" ]] || printf "called\n" >>"$CR_CALL_LOG"' '[[ -z "${CR_FIXTURE:-}" ]] || command cat "$CR_FIXTURE"' 'exit "${CR_RC:-0}"' >"$CASE/bin/coderabbit"
  printf '%s\n' '#!/usr/bin/env bash' \
    '[[ -z "${BROWSER_CALL_LOG:-}" ]] || printf "called\n" >>"$BROWSER_CALL_LOG"' \
    'while [[ "${1:-}" == --* ]]; do case "$1" in --session) SESSION="$2"; shift 2;; --state) [[ -f "$2" ]] || exit 9; shift 2;; *) shift;; esac; done' \
    'STATE="${BROWSER_STATE_DIR:?}/${SESSION:-default}"; cmd="${1:-}"; shift || true' \
    '[[ "$cmd" != "${BROWSER_STALL_COMMAND:-}" ]] || sleep 3' \
    'case "$cmd" in open) printf "%s\n" "${BROWSER_FINAL_URL:-$1}" >"$STATE";; get) [[ "${1:-}" == url ]] && command cat "$STATE";; snapshot) printf "%s\n" "${BROWSER_TEXT:-Welcome}";; errors) exit 0;; close) rm -f "$STATE";; *) exit 2;; esac' >"$CASE/bin/agent-browser"
  printf '%s\n' '#!/usr/bin/env bash' '[[ "${CURL_ALWAYS_READY:-1}" == 1 || -f "${READY_FILE:-/nonexistent}" ]]' >"$CASE/bin/curl"
  printf '%s\n' '#!/usr/bin/env bash' \
    '[[ "${1:-}" == with-shared-lock ]] || exit 64' \
    'shift; [[ "${1:-}" == -- ]] || exit 64; shift' \
    '[[ -z "${WORKTREE_LOCK_LOG:-}" ]] || printf "locked\n" >>"$WORKTREE_LOCK_LOG"' \
    'exec "$@"' >"$CASE/scripts/worktree.sh"
  chmod +x "$CASE/bin/coderabbit" "$CASE/bin/agent-browser" "$CASE/bin/curl" "$CASE/scripts/worktree.sh"
  printf '.scannerwork/\n' >"$CASE/.gitignore"
  git -C "$CASE" init -q
  git -C "$CASE" config user.email test@example.invalid
  git -C "$CASE" config user.name test
  mkdir -p "$TMP/$PLATFORM-browser"; BROWSER_STATE_DIR="$TMP/$PLATFORM-browser"; export BROWSER_STATE_DIR CASE_LOG
}

default_config() {
  printf '%s' '{"coderabbit":{"enabled":true},"build_cmd":"true","sonar_cmd":"mkdir -p .scannerwork && date +%s > .scannerwork/report-task.txt","timeouts":{"ac_seconds":5,"build_seconds":5,"coderabbit_seconds":5,"browser_seconds":5,"sonar_seconds":5},"waves":{"1":{"advisory_severities":[],"ac_commands":[{"id":"AC-1","task":"T-1","command":"printf '\''Running 1 test\\n1 passed\\n'\''; printf x >> \"$CASE_LOG\"","test_files":["tests/ac.test.ts"],"auth_consuming":false}],"regression_commands":[{"label":"broad","command":"printf '\''Running 2 tests\\n2 passed\\n'\''","test_files":["tests/regression.test.ts"],"auth_consuming":false,"require_non_empty_selection":true}]}}}'
}

write_config() { printf '%s\n' "$1" >"$CASE/specs/PROJ-1-test/3-4_plan/wave-gate-config.json"; }
commit_case() { git -C "$CASE" add .; git -C "$CASE" commit -qm fixture; git -C "$CASE" tag -f wave-1-start-PROJ-1 >/dev/null; }
run_gate() { (cd "$CASE" && PATH="$CASE/bin:$PATH" bash "$GATE" 1 1 test); }
ac_only_gate() { (cd "$CASE" && PATH="$CASE/bin:$PATH" bash "$GATE" --ac-only 1 1 test); }
status_gate() { (cd "$CASE" && PATH="$CASE/bin:$PATH" bash "$GATE" --status 1 1 test); }
auth_control_gate() { (cd "$CASE" && PATH="$CASE/bin:$PATH" bash "$GATE" --auth-budget-negative-control 1 1 test); }

group_config() { # $1 = cap (or null), $2 = command A, $3 = command B
  default_config | jq --arg a "$2" --arg b "$3" --argjson cap "$1" '
    .waves["1"].regression_commands = [
      {label:"suite A",command:$a,test_files:["tests/a.test.ts"],auth_consuming:false,parallel_group:"g"},
      {label:"suite B",command:$b,test_files:["tests/b.test.ts"],auth_consuming:false,parallel_group:"g"}]
    | if $cap == null then . else .resources={max_parallel_commands:$cap} end'
}
ac_entry() { # <id> <letter appended to CASE_LOG> <kind>
  local body
  case "$3" in
    pass) body='printf "Running 1 test\n1 passed\n"' ;;
    exit2) body='printf "Running 1 test\n"; exit 2' ;;
    exit3) body='printf "Running 1 test\n"; exit 3' ;;
    empty) body='printf "Running 0 tests\n"' ;;
    sleep) body='sleep 10' ;;
    rc73) body='exit 73' ;;
    fixable) body='if [[ -f src/fix.ts ]]; then printf "Running 1 test\n1 passed\n"; else printf "Running 1 test\n"; exit 2; fi' ;;
  esac
  jq -nc --arg id "$1" --arg cmd "printf $2 >> \"\$CASE_LOG\"; $body" --arg tests "tests/$2.ts" '{id:$id,task:("T-"+$id),command:$cmd,test_files:[$tests],auth_consuming:false}'
}
ac_config() { local acs; acs=$(printf '%s\n' "$@" | jq -sc .); default_config | jq --argjson acs "$acs" '.waves["1"].ac_commands=$acs'; }
prog_dir() { printf '%s' "$CASE/specs/PROJ-1-test/5_progress"; }
cnt() { if [[ -e "$1" ]]; then wc -c <"$1" | tr -d ' '; else echo 0; fi; }

run_suite_core1() {
  GATE="$1"; PLATFORM="$2"

  case_dir build-review-resource-pressure
  export FACTORY_MEMINFO_FILE="$TMP/$PLATFORM-build-mem" FACTORY_PSI_FILE="$TMP/$PLATFORM-build-psi" FACTORY_CGROUP_DIR="$TMP/$PLATFORM-no-cgroup" FACTORY_RESOURCE_LOCK_DIR="$TMP/$PLATFORM-resource-locks"
  printf 'MemAvailable: 4194304 kB\n' >"$FACTORY_MEMINFO_FILE"
  printf 'full avg10=0.00\n' >"$FACTORY_PSI_FILE"
  export CR_CALL_LOG="$TMP/$PLATFORM-resource-review"
  write_config "$(default_config | jq '.resources={wait_seconds:0} | .build_cmd="touch \"$CASE_LOG-build\"" | .waves["1"].regression_commands[0].command += "; printf \"MemAvailable: 100 kB\\n\" > \"$FACTORY_MEMINFO_FILE\""')"; commit_case
  expect_rc 77 run_gate
  [[ ! -e "$CASE_LOG-build" && ! -e "$CR_CALL_LOG" ]] || fail "$LABEL: build/reviewer started under memory pressure"
  jq -e '.ralph_status=="infrastructure_failed" and .infrastructure_failure.exit_code==77' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: missing infrastructure evidence"
  [[ ! -e "$CASE/specs/PROJ-1-test/5_progress/quality-build.json" ]] || fail "$LABEL: refused build received quality evidence"
  unset FACTORY_MEMINFO_FILE FACTORY_PSI_FILE FACTORY_CGROUP_DIR CR_CALL_LOG
  case_dir single-capacity-build-review
  export CR_CALL_LOG="$TMP/$PLATFORM-single-review"
  write_config "$(default_config | jq '.resources={max_parallel_commands:1,wait_seconds:0} | .build_cmd="sleep 0.2; true"')"; commit_case
  expect_rc 0 run_gate
  [[ -s "$CR_CALL_LOG" ]] || fail "$LABEL: review did not run after sequential build"
  unset CR_CALL_LOG
  [[ "${SC_RESOURCE_ONLY:-0}" != 1 ]] || return 0

  case_dir final-guidance
  write_config "$(default_config)"; commit_case
  expect_rc 0 run_gate
  grep -Fq 'NEXT ACTION: Start the PROJ-end Quality Gate, then hand off to QA.' "$GATE_OUT" || fail "$LABEL: final guidance differs from current execution/QA contract"
  ! grep -q 'Takahashi\|minimalism review' "$GATE_OUT" || fail "$LABEL: retired persona procedure emitted"

  case_dir wrapped-lock-timeout
  write_config "$(default_config | jq '.waves["1"].ac_commands[0].command="echo FACTORY_LOCK_TIMEOUT pid=123 waited_seconds=1 path=/test-lock >&2; exit 1"')"; commit_case
  expect_rc 73 ac_only_gate
  jq -e '.ralph_status=="infrastructure_failed"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: lock contention counted as failed AC"
  case_dir lock-wait-is-not-timeout
  write_config "$(default_config | jq '.waves["1"].ac_commands[0].command="echo FACTORY_LOCK_WAIT pid=123 >&2; echo FACTORY_LOCK_ACQUIRED pid=123 >&2; exit 1"')"; commit_case
  expect_rc 1 ac_only_gate
  jq -e '.commands[0].status=="failed"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: earlier contention concealed a test failure"

  case_dir external-dependency
  mkdir -p "$CASE/tests"
  printf '// retained acceptance test\n' >"$CASE/tests/ac.test.ts"
  config=$(default_config | jq '.waves["1"].ac_commands[0].external_dependency={reason:"specialist sign-off of revision abc",decided_by:"product owner",decided_at:"2026-09-08T10:00:00Z",check_command:"exit 76"} | .waves["1"].ac_commands += [(.waves["1"].ac_commands[0] | .id="AC-2" | del(.external_dependency))]')
  write_config "$config"; commit_case
  expect_rc 76 ac_only_gate
  jq -e '.ralph_status=="blocked_external" and .commands[0].status=="blocked_external" and .commands[1].status=="passed"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: missing blocked/independent evidence"
  [[ $(wc -c <"$CASE_LOG") -eq 1 ]] || fail "$LABEL: blocked test ran or independent AC was skipped"
  expect_rc 76 run_gate
  ! grep -q 'Gate — PASSED' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: blocked wave certified"
  (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" state init 1 test >/dev/null)
  (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" render pr 1 test) >"$TMP/$PLATFORM-pr-body"
  (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" render report stop 1 test --reason "external prerequisite") >/dev/null
  (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" render report morning) >/dev/null
  for report in "$TMP/$PLATFORM-pr-body" "$CASE/specs/PROJ-1-test/5_progress/stop-report.md" "$CASE"/specs/morning-report-*.md; do
    grep -q 'specialist sign-off of revision abc' "$report" || fail "$LABEL: prerequisite missing from $report"
    grep -q 'product owner at 2026-09-08T10:00:00Z' "$report" || fail "$LABEL: decision metadata missing from $report"
  done
  write_config "$(printf '%s' "$config" | jq '.waves["1"].ac_commands[0].external_dependency.check_command="true"')"; commit_case
  ac_only_gate >"$GATE_OUT" 2>&1 || fail "$LABEL: readiness did not restore original test"
  jq -e 'all(.commands[]; .status=="passed")' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: stale blocked status"
  write_config "$(printf '%s' "$config" | jq '.waves["1"].ac_commands[0].external_dependency.check_command="exit 2"')"; commit_case
  expect_rc 74 ac_only_gate

  case_dir selection-preflight
  config=$(default_config | jq '.waves["1"].regression_commands[0].selection_check_cmd="printf '\''Running 0 tests\\n'\''"')
  write_config "$config"; commit_case
  expect_fail ac_only_gate
  [[ ! -e "$CASE_LOG" ]] || fail "$LABEL: expensive AC ran before empty selection detected"
  grep -q '0/6' "$GATE_OUT" || fail "$LABEL: missing early diagnostic"
  write_config "$(printf '%s' "$config" | jq '.waves["1"].regression_commands[0].selection_check_cmd="exit 2"')"; commit_case
  expect_fail ac_only_gate
  grep -q 'scenario selection preflight failed for broad rc=2 (log:' "$GATE_OUT" || fail "$LABEL: checker failure diagnostic lost"
  [[ ! -e "$CASE_LOG" ]] || fail "$LABEL: AC ran after discovery error"
  write_config "$(printf '%s' "$config" | jq '.waves["1"].regression_commands[0].selection_check_cmd="printf '\''Running 2 tests\\n'\''"')"; commit_case
  ac_only_gate >"$GATE_OUT" 2>&1 || fail "$LABEL: positive selection rejected"

  case_dir test-size-warning
  mkdir -p "$CASE/tests"
  awk 'BEGIN {for (i=0; i<801; i++) print "// test fixture"}' >"$CASE/tests/ac.test.ts"
  write_config "$(default_config)"; commit_case
  ac_only_gate >"$GATE_OUT" 2>&1 || fail "$LABEL: size warning blocked gate"
  grep -q '801 lines (>800)' "$GATE_OUT" || fail "$LABEL: oversized file was silent"

  case_dir parallel-build-review
  PARALLEL_DIR="$TMP/$PLATFORM-parallel-markers"; export PARALLEL_DIR
  mkdir -p "$PARALLEL_DIR"
  cat >"$CASE/build.sh" <<'EOF'
#!/usr/bin/env bash
touch "$PARALLEL_DIR/build-started"
for ((i=0; i<100; i++)); do
  if [[ -f "$PARALLEL_DIR/review-started" ]]; then echo build-output; exit 0; fi
  sleep .02
done
echo 'review did not overlap build' >&2
exit 9
EOF
  cat >"$CASE/bin/coderabbit" <<'EOF'
#!/usr/bin/env bash
touch "$PARALLEL_DIR/review-started"
for ((i=0; i<100; i++)); do [[ -f "$PARALLEL_DIR/build-started" ]] && break; sleep .02; done   # up to 2s: loaded CI runners start slowly
[[ -f "$PARALLEL_DIR/build-started" ]] || exit 9
echo review-diagnostic >&2
EOF
  write_config "$(default_config | jq '.build_cmd="bash build.sh"')"; commit_case
  run_gate >"$GATE_OUT" 2>&1 || { cat "$GATE_OUT"; fail "$LABEL: build/review did not overlap"; }
  grep -q build-output "$CASE/specs/PROJ-1-test/5_progress/build-wave-1-attempt-1.log" || fail "$LABEL: build output not retained"
  grep -q review-diagnostic "$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-1-attempt-1.stderr.log" || fail "$LABEL: review stderr not separate"
  unset PARALLEL_DIR

  case_dir passed-lists-stories
  printf '## User Stories in this Wave\n\n| US ID | Scope |\n|---|---|\n| PROJ-1-PRD-2-US-1 | backend |\n| PROJ-1-PRD-1-US-1 | backend |\n\n## PROJ-1-PRD-9-US-9: not in the table\n' >"$CASE/specs/PROJ-1-test/3-4_plan/PROJ-1-wave-1-plan.md"
  write_config "$(default_config)"; commit_case; run_gate >"$GATE_OUT" 2>&1
  grep -qx -- '- \[x\] Stories: PROJ-1-PRD-1-US-1, PROJ-1-PRD-2-US-1' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: PASSED block missing the Stories line"
  case_dir passed-without-plan
  write_config "$(default_config)"; commit_case; run_gate >"$GATE_OUT" 2>&1
  grep -q 'Stories: n/a' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: missing plan must not break the gate"

  case_dir final-wave-build-reuse
  printf 'out/\n' >>"$CASE/.gitignore"
  config=$(default_config | jq '.build_cmd="mkdir -p out; echo output > out/build" | .build_artifacts=["out"]')
  write_config "$config"; commit_case; run_gate >"$GATE_OUT" 2>&1
  (cd "$CASE" && PATH="$CASE/bin:$PATH" bash "$ROOT/skills/beerfac_factory/scripts/factory" quality 1 test run build) >"$GATE_OUT" 2>&1
  grep -q 'reused build' "$GATE_OUT" || fail "$LABEL: PROJ gate did not reuse valid wave build"

  for failure in build-failure review-failure build-timeout review-timeout; do
    case_dir "parallel-$failure"
    PARALLEL_DIR="$TMP/$PLATFORM-$failure-markers"; export PARALLEL_DIR
    BROWSER_CALL_LOG="$PARALLEL_DIR/browser"; export BROWSER_CALL_LOG
    mkdir -p "$PARALLEL_DIR"
    build='sleep .1; touch "$PARALLEL_DIR/build-done"'
    review='sleep .1; touch "$PARALLEL_DIR/review-done"'
    case "$failure" in
      build-failure) build='exit 7' ;;
      review-failure) review='exit 8' ;;
      build-timeout) build='sleep 20' ;;
      review-timeout) review='sleep 20' ;;
    esac
    printf '#!/usr/bin/env bash\n%s\n' "$review" >"$CASE/bin/coderabbit"
    config=$(default_config | jq --arg build "$build" '.build_cmd=$build | .timeouts.build_seconds=1 | .timeouts.coderabbit_seconds=1 | .frontend={"dev_url":"http://app.test","routes":[{"wave":1,"path":"/","expected_url":"/","expected_text":null,"protected":false}]}')
    write_config "$config"; commit_case; expect_fail run_gate
    [[ -e "$BROWSER_CALL_LOG" ]] || fail "$LABEL: smoke did not run before build/review"
    ! grep -q "Gate — PASSED" "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: wave certified after parallel failure"
    case "$failure" in
      build-*) [[ -f "$PARALLEL_DIR/review-done" ]] || fail "$LABEL: review was not collected"; grep -q 'build .*\(exit 7\|timed out\)' "$GATE_OUT" || fail "$LABEL: build failure lost" ;;
      review-*) [[ -f "$PARALLEL_DIR/build-done" ]] || fail "$LABEL: build was not collected"; grep -q 'CodeRabbit .*\(rc=8\|timed out\)' "$GATE_OUT" || fail "$LABEL: review failure lost" ;;
    esac
    unset PARALLEL_DIR BROWSER_CALL_LOG
  done

  case_dir parallel-interrupt
  PARALLEL_DIR="$TMP/$PLATFORM-interrupt-markers"; export PARALLEL_DIR
  mkdir -p "$PARALLEL_DIR"
  cat >"$CASE/bin/coderabbit" <<'EOF'
#!/usr/bin/env bash
sleep 30 & echo $! >"$PARALLEL_DIR/review-child"
wait
EOF
  write_config "$(default_config | jq '.build_cmd="sleep 30 & echo $! >\"$PARALLEL_DIR/build-child\"; wait"')"; commit_case
  (cd "$CASE" && exec env PATH="$CASE/bin:$PATH" bash "$GATE" 1 1 test) >"$GATE_OUT" 2>&1 & gate_pid=$!
  for ((i=0; i<100; i++)); do
    [[ ! -s "$PARALLEL_DIR/build-child" || ! -s "$PARALLEL_DIR/review-child" ]] || break
    sleep .05
  done
  kill -TERM "$gate_pid" 2>/dev/null || true
  interrupt_rc=0; wait "$gate_pid" || interrupt_rc=$?
  [[ "$interrupt_rc" -eq 143 ]] || fail "$LABEL: interruption exit status lost ($interrupt_rc)"
  for child in build-child review-child; do
    [[ -s "$PARALLEL_DIR/$child" ]] || fail "$LABEL: both commands did not start"
    child_pid=$(cat "$PARALLEL_DIR/$child")
    if ps -p "$child_pid" -o stat= | grep -q '^[[:space:]]*[^Z[:space:]]'; then fail "$LABEL: command descendant $child_pid survived interruption"; fi
  done
  unset PARALLEL_DIR
}

run_suite_core2a() {
  GATE="$1"; PLATFORM="$2"

  case_dir ac-only-cache-handoff
  REST_LOG="$TMP/$PLATFORM-ac-only-rest" CR_CALL_LOG="$TMP/$PLATFORM-ac-only-coderabbit" BROWSER_CALL_LOG="$TMP/$PLATFORM-ac-only-browser"
  export REST_LOG CR_CALL_LOG BROWSER_CALL_LOG
  config=$(default_config | jq '
    .auth_budget={"preflight_cmd":"true","exhausted_exit_code":75}
    | .waves["1"].ac_commands[0].auth_consuming=true
    | .waves["1"].regression_commands[0].command="printf R >> \"$REST_LOG\"; printf \"Running 2 tests\\n2 passed\\n\""
    | .build_cmd="printf B >> \"$REST_LOG\""
    | .frontend={"dev_url":"http://app.test","dev_cmd":"true","readiness":{"path":"/ready","timeout_seconds":2,"interval_seconds":1},"routes":[{"wave":1,"path":"/","expected_url":"/","expected_text":"Welcome","protected":false}]}
  ')
  write_config "$config"; commit_case
  ac_only_gate >/dev/null
  [[ $(wc -c <"$CASE_LOG") -eq 1 ]] || fail "$LABEL: AC-only did not execute the AC exactly once"
  [[ ! -e "$REST_LOG" && ! -e "$CR_CALL_LOG" && ! -e "$BROWSER_CALL_LOG" ]] || fail "$LABEL: AC-only executed a later gate phase"
  jq -e --arg head "$(git -C "$CASE" rev-parse HEAD)" '.ralph_status=="complete" and (.commands[0] | .id=="AC-1" and .verified_head==$head and .status=="passed")' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: AC-only did not persist canonical current-HEAD evidence"
  run_gate >/dev/null
  [[ $(wc -c <"$CASE_LOG") -eq 1 ]] || fail "$LABEL: full gate repeated the same-HEAD auth-consuming AC"
  [[ $(cat "$REST_LOG") == RB ]] || fail "$LABEL: full gate did not execute regression and build after AC-only"
  [[ -s "$CR_CALL_LOG" && -s "$BROWSER_CALL_LOG" ]] || fail "$LABEL: full gate did not execute CodeRabbit and browser after AC-only"
  unset REST_LOG CR_CALL_LOG BROWSER_CALL_LOG

  case_dir identical-ac-command
  config=$(default_config | jq '.waves["1"].ac_commands += [(.waves["1"].ac_commands[0] | .id="AC-2" | .task="T-2")]')
  write_config "$config"; commit_case; ac_only_gate >/dev/null
  [[ $(wc -c <"$CASE_LOG") -eq 1 ]] || fail "$LABEL: identical AC command executed twice"
  jq -e '(.commands | length)==2 and all(.commands[]; .status=="passed" and .selected==1) and .commands[0].log==.commands[1].log' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: reused command lost per-AC evidence"

  for failure in 'exit 2' 'true' 'sleep 10'; do
    case_dir "shared-failure-${failure// /-}"
    config=$(default_config | jq --arg failure "$failure" '.timeouts.ac_seconds=1 | .waves["1"].ac_commands[0].command=("printf x >> \"$CASE_LOG\"; " + $failure) | .waves["1"].ac_commands += [(.waves["1"].ac_commands[0] | .id="AC-2")]')
    write_config "$config"; commit_case
    expect_fail ac_only_gate
    [[ $(wc -c <"$CASE_LOG") -eq 1 ]] || fail "$LABEL: shared failing command repeated in one pass"
    jq -e '(.commands|length)==2 and .commands[0].log==.commands[1].log' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: missing per-AC failure evidence"
    expect_fail ac_only_gate
    [[ $(wc -c <"$CASE_LOG") -eq 2 ]] || fail "$LABEL: failure incorrectly reused across passes"
  done

  case_dir regression-reuse
  REST_LOG="$TMP/$PLATFORM-regression-reuse-rest"; export REST_LOG
  config=$(default_config | jq '.waves["1"].regression_commands[0] += {reuse_passed:true,command:"printf R >> \"$REST_LOG\"; printf \"Running 2 tests\\n2 passed\\n\""}')
  write_config "$config"; commit_case; run_gate >/dev/null; run_gate >/dev/null
  [[ $(cat "$REST_LOG") == R ]] || fail "$LABEL: deterministic regression repeated"
  jq '.regressions[0].config_hash="stale"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >"$CASE/ralph.tmp"
  mv "$CASE/ralph.tmp" "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  run_gate >/dev/null
  [[ $(cat "$REST_LOG") == RR ]] || fail "$LABEL: stale configuration reused regression evidence"
  mkdir -p "$CASE/src"; printf 'x\n' >"$CASE/src/changed.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm changed-code
  run_gate >/dev/null
  [[ $(cat "$REST_LOG") == RRR ]] || fail "$LABEL: changed code reused regression evidence"
  # A commit that only adds gate evidence/ledger/state/context leaves the code fingerprint unchanged: the green result is reused.
  mkdir -p "$CASE/specs/PROJ-1-test/context/workers"; printf 'x\n' >"$CASE/specs/PROJ-1-test/context/workers/w.md"; printf '{}\n' >"$CASE/specs/PROJ-1-test/state.json"
  printf 'e\n' >"$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-0-attempt-1.jsonl"; git -C "$CASE" add -A; git -C "$CASE" commit -qm evidence-only
  run_gate >"$TMP/$PLATFORM-evidence-only.out"
  [[ $(cat "$REST_LOG") == RRR ]] || fail "$LABEL: an evidence-only commit invalidated the regression result"
  grep -q 'same code, fingerprint' "$TMP/$PLATFORM-evidence-only.out" || fail "$LABEL: reuse for identical code was not reported"
  unset REST_LOG

  case_dir ac-context-mismatch
  config=$(default_config | jq '.auth_budget={preflight_cmd:"true"} | .waves["1"].ac_commands += [(.waves["1"].ac_commands[0] | .id="AC-2" | .test_files=["tests/other.ts"]), (.waves["1"].ac_commands[0] | .id="AC-3" | .auth_consuming=true)]')
  write_config "$config"; commit_case; ac_only_gate >/dev/null
  [[ $(wc -c <"$CASE_LOG") -eq 3 ]] || fail "$LABEL: AC command reused across different files/auth context"

  case_dir regression-reuse-auth-rejected
  config=$(default_config | jq '.waves["1"].regression_commands[0] += {reuse_passed:true,auth_consuming:true}')
  write_config "$config"; commit_case; expect_fail run_gate
  grep -q 'reuse_passed requires a non-auth deterministic command' "$GATE_OUT" || fail "$LABEL: auth regression reuse was accepted"

  case_dir ac-only-collects-failures
  config=$(default_config | jq '.waves["1"].ac_commands=[
    {"id":"AC-1","task":"T-1","command":"printf a >> \"$CASE_LOG\"; printf \"Running 1 test\\n\"; exit 2","test_files":["tests/a.ts"],"auth_consuming":false},
    {"id":"AC-2","task":"T-2","command":"printf b >> \"$CASE_LOG\"; printf \"Running 1 test\\n\"; exit 3","test_files":["tests/b.ts"],"auth_consuming":false}
  ]')
  write_config "$config"; commit_case; expect_fail ac_only_gate
  [[ $(cat "$CASE_LOG") == ab ]] || fail "$LABEL: AC-only did not execute both ordinary failing ACs"
  jq -e '.ralph_status=="failed" and (.commands | length)==2 and all(.commands[]; .status=="failed")' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: AC-only did not retain both ordinary failure records"

  case_dir full-gate-fails-fast
  write_config "$config"; commit_case; expect_fail run_gate
  [[ $(cat "$CASE_LOG") == a ]] || fail "$LABEL: full gate no longer fails fast on its first ordinary AC failure"

  case_dir cache
  write_config "$(default_config)"; commit_case
  run_gate >/dev/null; run_gate >/dev/null
  [[ $(wc -c <"$CASE_LOG") -eq 1 ]] || fail "$LABEL: unchanged AC cache was not reused"
  jq -e '.commands[0] | (.id=="AC-1" and (.command|contains("CASE_LOG")))' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: structured AC evidence missing"
  jq -e --arg head "$(git -C "$CASE" rev-parse HEAD)" '.commands[0] | .verified_head==$head and .selected==1 and .failed_empty_selection==false' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: verified_head/selection missing"

  case_dir command-mismatch
  write_config "$(default_config)"; commit_case
  head=$(git -C "$CASE" rev-parse HEAD)
  printf '%s\n' "{\"version\":2,\"wave\":\"1\",\"ralph_status\":\"complete\",\"commands\":[{\"index\":0,\"id\":\"AC-1\",\"command\":\"old command\",\"verified_head\":\"$head\",\"status\":\"passed\",\"rc\":0,\"selected\":1}]}" >"$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  run_gate >/dev/null
  [[ $(wc -c <"$CASE_LOG") -eq 1 ]] || fail "$LABEL: same-HEAD stale command was reused by index"

  # A type-confused selected count must not satisfy the cache predicate.
  jq '.commands[0].selected="1"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >"$CASE/ralph.tmp"
  mv "$CASE/ralph.tmp" "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  run_gate >/dev/null
  [[ $(wc -c <"$CASE_LOG") -eq 2 ]] || fail "$LABEL: string selected count was accepted as cache evidence"

  # A changed command at a new commit cannot reuse the old index result.
  jq '.waves["1"].ac_commands[0].command += "; printf y >> \"$CASE_LOG\""' "$CASE/specs/PROJ-1-test/3-4_plan/wave-gate-config.json" >"$CASE/config.tmp"
  mv "$CASE/config.tmp" "$CASE/specs/PROJ-1-test/3-4_plan/wave-gate-config.json"
  git -C "$CASE" add specs/PROJ-1-test/3-4_plan/wave-gate-config.json; git -C "$CASE" commit -qm changed-command
  run_gate >/dev/null
  [[ $(wc -c <"$CASE_LOG") -eq 4 ]] || fail "$LABEL: changed command was skipped"

  # An identical command on changed code must also rerun; on identical code (evidence-only commit) it is reused.
  mkdir -p "$CASE/src"; printf 'x\n' >"$CASE/src/changed.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm changed-code
  run_gate >/dev/null
  [[ $(wc -c <"$CASE_LOG") -eq 6 ]] || fail "$LABEL: changed code reused stale AC evidence"
  printf 'e\n' >"$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-0-attempt-1.jsonl"; git -C "$CASE" add -A; git -C "$CASE" commit -qm evidence-only
  run_gate >/dev/null
  [[ $(wc -c <"$CASE_LOG") -eq 6 ]] || fail "$LABEL: an evidence-only commit invalidated the AC evidence"
}

run_suite_core2b() {
  GATE="$1"; PLATFORM="$2"

  case_dir dirty
  write_config "$(default_config)"; commit_case; mkdir -p "$CASE/src"; printf dirty >"$CASE/src/uncommitted.ts"
  expect_fail run_gate; grep -q 'commit them before certification' "$GATE_OUT" || fail "$LABEL: dirty-tree failure was unclear"

  case_dir head-changed-by-build
  config=$(default_config | jq '.build_cmd="git commit --allow-empty -m slipped-head >/dev/null"')
  write_config "$config"; commit_case; expect_fail run_gate
  grep -q 'HEAD changed during gate verification' "$GATE_OUT" || fail "$LABEL: gate certified a commit created during build"

  case_dir sonar-not-run-by-wave-gate
  SONAR_CWD_LOG="$TMP/$PLATFORM-sonar-cwd"; export SONAR_CWD_LOG
  config=$(default_config | jq 'del(.sonar_cmd) | del(.timeouts.sonar_seconds)')
  write_config "$config"; commit_case; run_gate >/dev/null
  [[ ! -e "$SONAR_CWD_LOG" ]] || fail "$LABEL: wave gate must not run any sonar_cmd — that is PROJ-end only"
  unset SONAR_CWD_LOG

  case_dir regression-empty
  config=$(default_config | jq '.waves["1"].regression_commands[0].command="printf '\''Running 0 tests\\n'\''"')
  write_config "$config"; commit_case; expect_fail run_gate
  jq -e '.regressions[0].failed_empty_selection==true and .regressions[0].selected==0' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: empty regression selection was not evidenced"

  case_dir ac-empty
  config=$(default_config | jq '.waves["1"].ac_commands[0].command="printf '\''Running 0 tests\\n'\''"')
  write_config "$config"; commit_case; expect_fail run_gate
  jq -e '.commands[0].failed_empty_selection==true and .commands[0].selected==0' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: empty AC selection was not evidenced"

  case_dir loose-rate-limit
  config=$(default_config | jq '.waves["1"].ac_commands[0].command="printf '\''a test is rate limited server-side\\n'\''; exit 1"')
  write_config "$config"; commit_case; expect_fail run_gate
  jq -e '.commands[0].attempts==1 and .commands[0].status=="failed"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: loose rate-limit text was retried"

  case_dir provider-rate-limit
  RETRY_FILE="$TMP/$PLATFORM-retry"; export RETRY_FILE
  config=$(default_config | jq '.rate_limit_backoff_seconds=0 | .waves["1"].ac_commands[0].command="if [[ ! -f \"$RETRY_FILE\" ]]; then touch \"$RETRY_FILE\"; printf over_request_rate_limit; exit 1; fi; printf '\''Running 1 test\\n1 passed\\n'\''"')
  write_config "$config"; commit_case; run_gate >/dev/null
  jq -e '.commands[0].attempts==2 and .commands[0].status=="passed"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: exact provider rate limit did not retry once"
  unset RETRY_FILE

  # Browser output can hide the provider 429 in a separate server log. The
  # configured evidence command must make that failure pause and retry too.
  case_dir browser-provider-rate-limit
  RETRY_FILE="$TMP/$PLATFORM-browser-retry"; RATE_LIMIT_EVIDENCE_FILE="$TMP/$PLATFORM-server.log"; export RETRY_FILE RATE_LIMIT_EVIDENCE_FILE
  printf "status: 429, message: 'Request rate limit reached', type: 'signup'\n" >"$RATE_LIMIT_EVIDENCE_FILE"
  config=$(default_config | jq '.rate_limit_backoff_seconds=1 | .auth_budget={"preflight_cmd":"true","exhausted_exit_code":75,"rate_limit_evidence_cmd":"grep '\''Request rate limit reached'\'' \"$RATE_LIMIT_EVIDENCE_FILE\""} | .waves["1"].ac_commands[0].auth_consuming=true | .waves["1"].ac_commands[0].command="if [[ ! -f \"$RETRY_FILE\" ]]; then touch \"$RETRY_FILE\"; printf '\''unexpected value http://127.0.0.1:3000/anmelden\\n'\''; exit 1; fi; printf '\''Running 1 test\\n1 passed\\n'\''"')
  gate_output="$TMP/$PLATFORM-browser-gate-output"
  write_config "$config"; commit_case; started=$(date +%s); run_gate >"$gate_output"; elapsed=$(( $(date +%s) - started ))
  jq -e '.commands[0].attempts==2 and .commands[0].status=="passed"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: browser failure with provider evidence did not retry once"
  grep -q 'provider rate limit evidenced; pausing' "$gate_output" || fail "$LABEL: browser rate-limit pause was not observable"
  [[ "$elapsed" -ge 1 ]] || fail "$LABEL: browser rate-limit retry did not actually pause"
  [[ -s "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-ac-1-attempt-1-rate-limit-evidence.log" ]] || fail "$LABEL: browser rate-limit evidence was not retained"
  grep -q 'Request rate limit reached' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-ac-1-attempt-1-rate-limit-evidence.log" || fail "$LABEL: retained rate-limit log lacks provider evidence"
  unset RETRY_FILE RATE_LIMIT_EVIDENCE_FILE

  case_dir stall
  config=$(default_config | jq '.timeouts.ac_seconds=1 | .waves["1"].ac_commands[0].command="sleep 2"')
  write_config "$config"; commit_case; expect_fail run_gate
  jq -e '.commands[0].status=="stalled" and .commands[0].rc==124' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: stalled AC was not red"

  case_dir stale-status
  write_config "$(default_config)"; commit_case
  printf '{"ralph_status":"running","commands":[]}\n' >"$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  printf '%s\n' "$$" >"$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.pid"
  printf '%s\n' "$(( $(date +%s) - 10 ))" >"$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.heartbeat"
  expect_fail status_gate
  [[ -f "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.pid" ]] || fail "$LABEL: status check removed another Ralph process PID"

  case_dir auth-budget
  config=$(default_config | jq '.auth_budget={"preflight_cmd":"printf AUTH_BUDGET_EXHAUSTED; exit 75","exhausted_exit_code":75} | .waves["1"].ac_commands[0].auth_consuming=true')
  write_config "$config"; commit_case; WORKTREE_LOCK_LOG="$TMP/$PLATFORM-auth-lock"; export WORKTREE_LOCK_LOG
  expect_rc 75 run_gate; [[ -s "$WORKTREE_LOCK_LOG" ]] || fail "$LABEL: auth command did not use shared lock"
  grep -q 'INFRASTRUCTURE FAILED' "$GATE_OUT" || fail "$LABEL: auth exhaustion reported as a test failure"
  jq -e '.ralph_status=="infrastructure_failed" and .infrastructure_failure.exit_code==75 and (.infrastructure_failure.message|contains("auth budget exhausted"))' \
    "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: auth exhaustion infrastructure status was not persisted"
  unset WORKTREE_LOCK_LOG

  case_dir auth-hook-env
  config=$(default_config | jq '.auth_budget={"preflight_cmd":"test \"$WAVE\" = 1 && test -f \"$WAVE_GATE_CONFIG\" && test -f \"$RALPH_STATE\"","exhausted_exit_code":75} | .waves["1"].ac_commands[0].auth_consuming=true')
  write_config "$config"; commit_case; WORKTREE_LOCK_LOG="$TMP/$PLATFORM-auth-env-lock"; export WORKTREE_LOCK_LOG
  run_gate >/dev/null; [[ -s "$WORKTREE_LOCK_LOG" ]] || fail "$LABEL: successful auth hook did not use shared lock"
  unset WORKTREE_LOCK_LOG

  case_dir auth-negative-control
  config=$(default_config | jq '.auth_budget={"preflight_cmd":"if [[ \"${FACTORY_AUTH_BUDGET_NEGATIVE_CONTROL:-0}\" == 1 ]]; then printf AUTH_BUDGET_EXHAUSTED; exit 75; fi","exhausted_exit_code":75,"rate_limit_evidence_cmd":"if [[ \"${FACTORY_AUTH_BUDGET_NEGATIVE_CONTROL:-0}\" == 1 ]]; then printf '\''simulated provider rate-limit evidence\\n'\''; exit 0; fi; exit 1"} | .waves["1"].ac_commands[0].auth_consuming=true')
  write_config "$config"; commit_case; WORKTREE_LOCK_LOG="$TMP/$PLATFORM-auth-control-lock"; export WORKTREE_LOCK_LOG
  expect_rc 75 auth_control_gate
  grep -q 'auth budget negative control observed' "$GATE_OUT" || fail "$LABEL: auth negative control did not report the expected infrastructure failure"
  jq -e '.ralph_status=="infrastructure_failed" and .infrastructure_failure.exit_code==75' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: auth negative control did not persist infra_fail"
  [[ $(wc -l <"$WORKTREE_LOCK_LOG") -eq 2 ]] || fail "$LABEL: both configured auth hooks were not exercised under the shared lock"
  grep -q 'AUTH_BUDGET_EXHAUSTED' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-auth-preflight-negative-control.log" || fail "$LABEL: configured preflight negative evidence was not retained"
  grep -q 'simulated provider rate-limit evidence' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-rate-limit-evidence-negative-control.log" || fail "$LABEL: configured rate-limit negative evidence was not retained"
  unset WORKTREE_LOCK_LOG

  case_dir auth-negative-control-inactive
  config=$(default_config | jq '.auth_budget={"preflight_cmd":"true","exhausted_exit_code":75} | .waves["1"].ac_commands[0].auth_consuming=true')
  write_config "$config"; commit_case
  expect_rc 73 auth_control_gate
  grep -q 'preflight_cmd report exhaustion' "$GATE_OUT" || fail "$LABEL: inactive auth negative-control branch was not rejected clearly"

  case_dir legacy-ac
  config=$(default_config | jq '.waves["1"].ac_commands=["printf '\''Running 1 test\\n1 passed\\n'\''"]')
  write_config "$config"; commit_case; expect_fail run_gate
  grep -Fq 'legacy string entries are unsupported; replace each with {id, task, command, test_files, auth_consuming}' "$GATE_OUT" || fail "$LABEL: legacy AC did not stop with migration guidance"

  # Paced by 2 s, at least 1 s required between the two commands' own start times: under load the first
  # command starts slower than the second, so the gap they measure is shorter than the gate's pacing.
  case_dir auth-pacing
  AUTH_TIMES="$TMP/$PLATFORM-auth-times"; export AUTH_TIMES
  config=$(default_config | jq '.auth_budget={"preflight_cmd":"true","exhausted_exit_code":75} | .waves["1"].auth_pacing_seconds=2 | .waves["1"].ac_commands=[{"id":"AC-1","task":"T-1","command":"node -p '\''Date.now()'\'' >> \"$AUTH_TIMES\"; printf '\''Running 1 test\\n1 passed\\n'\''","test_files":["tests/a.ts"],"auth_consuming":true},{"id":"AC-2","task":"T-2","command":"node -p '\''Date.now()'\'' >> \"$AUTH_TIMES\"; printf '\''Running 1 test\\n1 passed\\n'\''","test_files":["tests/b.ts"],"auth_consuming":true}]')
  write_config "$config"; commit_case; run_gate >/dev/null
  mapfile -t auth_times <"$AUTH_TIMES"; [[ $((auth_times[1]-auth_times[0])) -ge 1000 ]] || fail "$LABEL: auth-consuming commands were not paced"
  unset AUTH_TIMES
}

run_suite_coderabbit() {
  GATE="$1"; PLATFORM="$2"

  case_dir coderabbit-archive
  config=$(default_config | jq '.waves["1"].advisory_severities=["high","low"]')
  write_config "$config"; cp "$ROOT/skills/beerfac_6_qa/scripts/"{findings,findings-store,projects-root}.mjs "$CASE/scripts/"; commit_case
  CR_FIXTURE="$TMP/$PLATFORM-coderabbit.jsonl"; export CR_FIXTURE
  printf '%s\n' \
    '{"type":"status","message":"reviewing"}' \
    '{"type":"finding","severity":"minor","fileName":"src/a.ts","line":307,"codegenInstructions":"**🤖 Prompt for AI Agents:** Verify each finding against the latest code and only fix it if needed. Fix A"}' \
    '{"type":"finding","severity":"major","fileName":"src/a.ts","line":307,"codegenInstructions":"Fix B"}' >"$CR_FIXTURE"
  run_gate >/dev/null; run_gate >/dev/null
  for attempt in 1 2; do
    [[ -s "$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-1-attempt-${attempt}.jsonl" ]] || fail "$LABEL: raw attempt ${attempt} missing"
    [[ $(wc -l <"$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-1-attempt-${attempt}-normalized.jsonl") -eq 2 ]] || fail "$LABEL: normalized attempt ${attempt} count wrong"
  done
  jq -e -s '.[0].file=="src/a.ts" and .[0].severity=="low" and .[0].category==null and (.[0].summary|startswith("Fix A"))' "$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-1-attempt-1-normalized.jsonl" >/dev/null || fail "$LABEL: CodeRabbit schema/prefix normalization wrong"
  jq -e '.findings | length==2 and ([.[].summary]|sort)==["Fix A","Fix B"] and ([.[].severity]|sort)==["high","low"]' "$CASE/specs/PROJ-1-test/5_progress/findings.json" >/dev/null || fail "$LABEL: different CodeRabbit concerns at one line collapsed or retained stale text"
  unset CR_FIXTURE

  case_dir coderabbit-command-failure
  write_config "$(default_config)"; commit_case; CR_RC=1; export CR_RC
  expect_fail run_gate; [[ -f "$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-1-attempt-1.jsonl" && -f "$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-1-attempt-1-normalized.jsonl" ]] || fail "$LABEL: failed CodeRabbit attempt was not archived"
  unset CR_RC

  case_dir standalone-blocking
  write_config "$(default_config)"; commit_case
  CR_FIXTURE="$TMP/$PLATFORM-coderabbit-blocking.jsonl"; export CR_FIXTURE
  printf '%s\n' '{"type":"finding","severity":"major","fileName":"src/a.ts","codegenInstructions":"blocking defect"}' >"$CR_FIXTURE"
  expect_fail run_gate; grep -q 'blocking finding' "$GATE_OUT" || fail "$LABEL: standalone current major did not block"
  unset CR_FIXTURE

  case_dir coderabbit-invalid
  write_config "$(default_config)"; commit_case
  CR_FIXTURE="$TMP/$PLATFORM-coderabbit-invalid.jsonl"; export CR_FIXTURE
  printf '%s\n' '{"type":"finding","severity":"major","fileName":"src/a.ts"}' >"$CR_FIXTURE"
  expect_fail run_gate; grep -q 'invalid finding records' "$GATE_OUT" || fail "$LABEL: invalid CodeRabbit record was not rejected"
  unset CR_FIXTURE

  case_dir coderabbit-invalid-optional-fields
  write_config "$(default_config)"; commit_case
  CR_FIXTURE="$TMP/$PLATFORM-coderabbit-invalid-optional.jsonl"; export CR_FIXTURE
  printf '%s\n' '{"type":"finding","severity":"major","category":{"name":"bug"},"fileName":"src/a.ts","line":1.5,"anchor":["symbol"],"codegenInstructions":"typed defect"}' >"$CR_FIXTURE"
  expect_fail run_gate; grep -q 'invalid finding records' "$GATE_OUT" || fail "$LABEL: malformed optional CodeRabbit fields were accepted"
  unset CR_FIXTURE

  case_dir coderabbit-blank-summary
  write_config "$(default_config)"; commit_case
  CR_FIXTURE="$TMP/$PLATFORM-coderabbit-blank-summary.jsonl"; export CR_FIXTURE
  printf '%s\n' '{"type":"finding","severity":"major","fileName":"src/a.ts","codegenInstructions":"   "}' >"$CR_FIXTURE"
  expect_fail run_gate; grep -q 'invalid finding records' "$GATE_OUT" || fail "$LABEL: whitespace-only CodeRabbit summary was accepted"
  unset CR_FIXTURE

  case_dir ledger-cumulative
  write_config "$(default_config)"; cp "$ROOT/skills/beerfac_6_qa/scripts/"{findings,findings-store,projects-root}.mjs "$CASE/scripts/"; commit_case
  printf '%s\n' '{"source":"review","severity":"high","summary":"earlier blocker","file":"src/old.ts"}' | (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" findings add 1 test) >/dev/null
  expect_fail run_gate; grep -q 'cumulative/current open blocking' "$GATE_OUT" || fail "$LABEL: earlier ledger blocker did not block a zero-finding review"
  grep -q 'already in the ledger' "$GATE_OUT" && [[ ! -e "$CASE_LOG" ]] || fail "$LABEL: ledger blocker was not caught in the pre-checks, before the AC stage"

  case_dir ledger-deferred
  config=$(default_config); write_config "$config"; cp "$ROOT/skills/beerfac_6_qa/scripts/"{findings,findings-store,projects-root}.mjs "$CASE/scripts/"; commit_case
  printf '%s\n' '{"source":"coderabbit","severity":"major","summary":"same defect","file":"src/a.ts"}' | (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" findings add 1 test) >/dev/null
  id=$(jq -r '.findings[0].id' "$CASE/specs/PROJ-1-test/5_progress/findings.json"); (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" findings set-status 1 test "$id" deferred) >/dev/null
  CR_FIXTURE="$TMP/$PLATFORM-coderabbit-deferred.jsonl"; export CR_FIXTURE
  printf '%s\n' '{"type":"finding","severity":"major","fileName":"src/a.ts","codegenInstructions":"same defect"}' >"$CR_FIXTURE"
  run_gate >/dev/null || fail "$LABEL: deferred re-report incorrectly blocked"
  [[ $(jq -r '.findings[0].status' "$CASE/specs/PROJ-1-test/5_progress/findings.json") == deferred ]] || fail "$LABEL: deferred finding was reopened"
  unset CR_FIXTURE

  # coderabbit is opt-in (the default_config above opts in so the review cases run): only enabled:true runs it; absent, {} and
  # enabled:false = loud skip, build stays; anything else = exit 64.
  case_dir coderabbit-enabled-explicit
  export CR_CALL_LOG="$TMP/$PLATFORM-cr-explicit"
  write_config "$(default_config | jq '.coderabbit={enabled:true}')"; commit_case
  expect_rc 0 run_gate
  [[ -s "$CR_CALL_LOG" ]] || fail "$LABEL: enabled:true did not run CodeRabbit"
  grep -q 'CodeRabbit: attempt 1 ingested' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: enabled:true checklist line changed"
  ! grep -q 'DISABLED' "$GATE_OUT" || fail "$LABEL: enabled:true reported a skip"
  for variant in 'del(.coderabbit)' '.coderabbit={}'; do
    case_dir coderabbit-default-off
    export CR_CALL_LOG="$TMP/$PLATFORM-cr-default-off"; rm -f "$CR_CALL_LOG"
    write_config "$(default_config | jq "$variant | del(.timeouts.coderabbit_seconds) | del(.waves[\"1\"].advisory_severities)")"; commit_case
    expect_rc 0 run_gate
    [[ ! -e "$CR_CALL_LOG" ]] || fail "$LABEL: $variant ran CodeRabbit without an opt-in"
    grep -Fq 'CodeRabbit: DISABLED (opt-in, coderabbit.enabled is not true in wave-gate-config)' "$GATE_OUT" || fail "$LABEL: $variant skip not logged loudly"
    ! grep -q 'ingested' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: $variant left fake CodeRabbit evidence"
    unset CR_CALL_LOG
  done
  for pair in 'del(.timeouts.coderabbit_seconds)|coderabbit_seconds missing' 'del(.waves["1"].advisory_severities)|advisory_severities missing'; do
    case_dir coderabbit-enabled-still-requires-config
    write_config "$(default_config | jq "${pair%%|*}")"; commit_case
    expect_fail run_gate; grep -q "${pair##*|}" "$GATE_OUT" || fail "$LABEL: ${pair%%|*} no longer required while enabled"
  done
  unset CR_CALL_LOG

  case_dir coderabbit-disabled
  rm -f "$CASE/bin/coderabbit"
  # PATH minus every directory that provides a real coderabbit (the gate must not need it)
  NOCR_PATH=$(IFS=:; out=""; for d in $PATH; do [[ -x "$d/coderabbit" ]] || out+="${out:+:}$d"; done; printf '%s' "$out")
  ! PATH="$CASE/bin:$NOCR_PATH" command -v coderabbit >/dev/null || fail "$LABEL: test setup still finds coderabbit"
  write_config "$(default_config | jq '.coderabbit={enabled:false} | .build_cmd="touch \"$CASE_LOG-build\"" | del(.timeouts.coderabbit_seconds) | del(.waves["1"].advisory_severities)')"; commit_case
  expect_rc 0 env PATH="$CASE/bin:$NOCR_PATH" bash -c 'cd "$1" && bash "$2" 1 1 test' _ "$CASE" "$GATE"
  [[ -e "$CASE_LOG-build" ]] || fail "$LABEL: build did not run"
  grep -Fq 'CodeRabbit: DISABLED (opt-in, coderabbit.enabled is not true in wave-gate-config)' "$GATE_OUT" || fail "$LABEL: skip not logged loudly"
  PROGRESS_FILE="$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md"
  grep -Fq -- '- [x] CodeRabbit: DISABLED (opt-in, coderabbit.enabled is not true in wave-gate-config)' "$PROGRESS_FILE" || fail "$LABEL: PASSED block does not say DISABLED"
  ! grep -q 'ingested' "$PROGRESS_FILE" || fail "$LABEL: fake CodeRabbit evidence in the PASSED block"
  ! compgen -G "$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-1-*" >/dev/null || fail "$LABEL: CodeRabbit evidence files created"
  [[ -s "$CASE/specs/PROJ-1-test/5_progress/build-wave-1-attempt-1.log" || -e "$CASE/specs/PROJ-1-test/5_progress/build-wave-1-attempt-1.log" ]] || fail "$LABEL: build log missing"
  grep -q 'Gate PASSED' "$GATE_OUT" || fail "$LABEL: gate not green"

  case_dir coderabbit-reenabled-keeps-build-log
  write_config "$(default_config | jq '.coderabbit={enabled:false} | .build_cmd="echo first-build"')"; commit_case
  expect_rc 0 env PATH="$CASE/bin:$NOCR_PATH" bash -c 'cd "$1" && bash "$2" 1 1 test' _ "$CASE" "$GATE"
  write_config "$(default_config | jq '.build_cmd="echo second-build"')"; git -C "$CASE" add -A; git -C "$CASE" commit -qm reenable
  expect_rc 0 run_gate
  grep -q first-build "$CASE/specs/PROJ-1-test/5_progress/build-wave-1-attempt-1.log" || fail "$LABEL: re-enabled run overwrote the earlier build log"
  grep -q second-build "$CASE/specs/PROJ-1-test/5_progress/build-wave-1-attempt-2.log" || fail "$LABEL: re-enabled run did not take a fresh attempt number"

  case_dir coderabbit-disabled-build-failure
  write_config "$(default_config | jq '.coderabbit={enabled:false} | .build_cmd="echo build-broke >&2; exit 3"')"; commit_case
  expect_fail env PATH="$CASE/bin:$NOCR_PATH" bash -c 'cd "$1" && bash "$2" 1 1 test' _ "$CASE" "$GATE"
  grep -q 'build failed with exit 3' "$GATE_OUT" || fail "$LABEL: build failure not reported while CodeRabbit is disabled"
  ! grep -q 'Gate — PASSED' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: failed build certified"

  case_dir coderabbit-disabled-ledger
  write_config "$(default_config | jq '.coderabbit={enabled:false}')"; cp "$ROOT/skills/beerfac_6_qa/scripts/"{findings,findings-store,projects-root}.mjs "$CASE/scripts/"; commit_case
  printf '%s\n' '{"source":"review","severity":"low","summary":"earlier finding","file":"src/old.ts"}' | (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" findings add 1 test) >/dev/null
  expect_fail env PATH="$CASE/bin:$NOCR_PATH" bash -c 'cd "$1" && bash "$2" 1 1 test' _ "$CASE" "$GATE"
  grep -q 'cumulative/current open blocking' "$GATE_OUT" || fail "$LABEL: open ledger finding did not block while CodeRabbit is disabled"
  [[ ! -e "$CASE_LOG" ]] || fail "$LABEL: ledger blocker was not caught before the AC stage while CodeRabbit is disabled"

  # advisory_severities is independent of CodeRabbit: honored when present even while it is off, strict when absent.
  case_dir advisory-without-coderabbit
  write_config "$(default_config | jq '.coderabbit={enabled:false} | .waves["1"].advisory_severities=["low"]')"; cp "$ROOT/skills/beerfac_6_qa/scripts/"{findings,findings-store,projects-root}.mjs "$CASE/scripts/"; commit_case
  printf '%s\n' '{"source":"review","severity":"low","summary":"old low finding","file":"src/old.ts"}' | (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" findings add 1 test) >/dev/null
  expect_rc 0 env PATH="$CASE/bin:$NOCR_PATH" bash -c 'cd "$1" && bash "$2" 1 1 test' _ "$CASE" "$GATE"
  case_dir advisory-without-coderabbit-high
  write_config "$(default_config | jq '.coderabbit={enabled:false} | .waves["1"].advisory_severities=["low"]')"; cp "$ROOT/skills/beerfac_6_qa/scripts/"{findings,findings-store,projects-root}.mjs "$CASE/scripts/"; commit_case
  printf '%s\n' '{"source":"review","severity":"high","summary":"old high finding","file":"src/old.ts"}' | (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" findings add 1 test) >/dev/null
  expect_fail env PATH="$CASE/bin:$NOCR_PATH" bash -c 'cd "$1" && bash "$2" 1 1 test' _ "$CASE" "$GATE"
  grep -q 'cumulative/current open blocking' "$GATE_OUT" || fail "$LABEL: non-advisory finding did not block while CodeRabbit is disabled"
  case_dir advisory-not-an-array
  write_config "$(default_config | jq '.coderabbit={enabled:false} | .waves["1"].advisory_severities="low"')"; commit_case
  expect_fail env PATH="$CASE/bin:$NOCR_PATH" bash -c 'cd "$1" && bash "$2" 1 1 test' _ "$CASE" "$GATE"
  grep -q 'advisory_severities must be an array' "$GATE_OUT" || fail "$LABEL: malformed advisory_severities was accepted"

  # Pre-check: the 150-file scope limit fails in seconds, before the AC stage; generated evidence does not count.
  case_dir scope-limit-early
  write_config "$(default_config)"; commit_case
  mkdir -p "$CASE/src/gen"; for i in $(seq 1 151); do printf 'x\n' >"$CASE/src/gen/f$i.ts"; done
  git -C "$CASE" add -A; git -C "$CASE" commit -qm 'wave work'
  expect_fail run_gate
  grep -q 'CodeRabbit scope 151 exceeds 150 files' "$GATE_OUT" && [[ ! -e "$CASE_LOG" ]] || fail "$LABEL: oversize scope was not caught before the AC stage"
  case_dir scope-excludes-evidence
  write_config "$(default_config)"; commit_case
  mkdir -p "$CASE/specs/PROJ-1-test/5_progress"; for i in $(seq 1 151); do printf 'x\n' >"$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-0-attempt-$i.jsonl"; done
  git -C "$CASE" add -A; git -C "$CASE" commit -qm 'previous wave evidence'
  expect_rc 0 run_gate
  grep -q 'CodeRabbit scope 0 files' "$GATE_OUT" || fail "$LABEL: previous-wave evidence was counted into the review scope"

  # The gate must not tag the next wave's base: its HEAD precedes this gate's own evidence commit.
  case_dir no-premature-next-tag
  write_config "$(default_config)"; printf '# wave 2\n' >"$CASE/specs/PROJ-1-test/3-4_plan/PROJ-1-wave-2-plan.md"; commit_case
  expect_rc 0 run_gate
  ! git -C "$CASE" rev-parse -q --verify "refs/tags/wave-2-start-PROJ-1" >/dev/null || fail "$LABEL: gate tagged wave 2's base before the evidence commit"
  grep -q 'git tag wave-2-start-PROJ-1' "$GATE_OUT" || fail "$LABEL: gate did not tell the controller to tag after the evidence commit"
}

run_suite_reuse_browser() {
  GATE="$1"; PLATFORM="$2"

  # --- Cross-wave reuse by declared inputs (reuse_passed + inputs) -------------------------------------------------
  run_wave() { (cd "$CASE" && PATH="$CASE/bin:$PATH" bash "$GATE" "$1" 1 test); }
  input_config() { # $1 = inputs JSON
    default_config | jq --argjson inputs "$1" '.waves["1"].regression_commands[0] += {label:"web suite",reuse_passed:true,inputs:$inputs,command:"printf W >> \"$REST_LOG\"; printf \"Running 2 tests\\n2 passed\\n\""} | .waves["2"]=.waves["1"]'
  }
  input_case() { # $1 = case name, $2 = inputs JSON, $3 = "with-wave-3-plan" to make wave 2 a non-final wave
    case_dir "$1"
    mkdir -p "$CASE/apps/web" "$CASE/src"; printf 'a\n' >"$CASE/apps/web/a.ts"; printf 'p\n' >"$CASE/package-lock.json"
    printf '# wave 2\n' >"$CASE/specs/PROJ-1-test/3-4_plan/PROJ-1-wave-2-plan.md"
    [[ "${3:-}" != with-wave-3-plan ]] || printf '# wave 3\n' >"$CASE/specs/PROJ-1-test/3-4_plan/PROJ-1-wave-3-plan.md"
    write_config "$(input_config "$2")"; commit_case; git -C "$CASE" tag -f wave-2-start-PROJ-1 >/dev/null
    REST_LOG="$TMP/$PLATFORM-$1-rest"; rm -f "$REST_LOG"; export REST_LOG
  }
  commit_all() { git -C "$CASE" add -A; git -C "$CASE" commit -qm "$1"; }

  input_case input-reuse '["apps/web"]' with-wave-3-plan
  expect_rc 0 run_wave 1; [[ $(cat "$REST_LOG") == W ]] || fail "$LABEL: wave 1 did not run the suite"
  printf 'x\n' >"$CASE/src/api.ts"; commit_all 'change outside the declared inputs'
  expect_rc 0 run_wave 2
  [[ $(cat "$REST_LOG") == W ]] || fail "$LABEL: wave 2 reran a suite whose declared inputs did not change"
  grep -q 'reused from wave 1' "$GATE_OUT" || fail "$LABEL: cross-wave reuse was not reported"
  grep -Fq 'web suite (wave 1) reused: declared inputs unchanged' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: PASSED block does not name the reused suite"
  printf 'b\n' >"$CASE/apps/web/a.ts"; commit_all 'change inside the declared inputs'
  expect_rc 0 run_wave 2; [[ $(cat "$REST_LOG") == WW ]] || fail "$LABEL: a changed declared input was reused"
  printf 'q\n' >"$CASE/package-lock.json"; commit_all 'lockfile'
  expect_rc 0 run_wave 2; [[ $(cat "$REST_LOG") == WWW ]] || fail "$LABEL: a changed root lockfile was reused"
  git -C "$CASE" commit --allow-empty -qm 'no code change'
  expect_rc 0 run_wave 2; [[ $(cat "$REST_LOG") == WWW ]] || fail "$LABEL: unchanged inputs were rerun"

  input_case input-reuse-final-wave '["apps/web"]'
  expect_rc 0 run_wave 1; commit_all 'wave 1 evidence'
  expect_rc 0 run_wave 2
  [[ $(cat "$REST_LOG") == WW ]] || fail "$LABEL: the final wave took a result over from an earlier wave"

  input_case input-reuse-changed-declaration '["apps/web"]' with-wave-3-plan
  expect_rc 0 run_wave 1
  write_config "$(input_config '["apps/web","package-lock.json"]')"; commit_all 'wider input list'
  expect_rc 0 run_wave 2; [[ $(cat "$REST_LOG") == WW ]] || fail "$LABEL: a changed inputs declaration was reused"

  input_case input-typo '["apps/nope"]'
  expect_fail run_wave 1; grep -q "matches no committed file" "$GATE_OUT" || fail "$LABEL: an input matching nothing did not fail the gate"
  [[ ! -e "$REST_LOG" ]] || fail "$LABEL: the suite ran despite an unusable inputs declaration"
  input_case input-without-reuse '["apps/web"]'
  write_config "$(input_config '["apps/web"]' | jq 'del(.waves["1"].regression_commands[0].reuse_passed)')"; commit_all 'no reuse flag'
  expect_fail run_wave 1; grep -q 'inputs only applies with reuse_passed' "$GATE_OUT" || fail "$LABEL: inputs without reuse_passed was accepted"
  unset REST_LOG

  # --- Concurrent regression suites (parallel_group) ----------------------------------------------------------------
  rendezvous() { printf 'touch "$GRP/%s"; for i in $(seq 1 60); do [ -e "$GRP/%s" ] && exit 0; sleep 0.1; done; exit 1' "$1" "$2"; }
  case_dir parallel-group
  export GRP="$TMP/$PLATFORM-grp"; rm -rf "$GRP"; mkdir -p "$GRP"
  write_config "$(group_config null "$(rendezvous a b)" "$(rendezvous b a)")"; commit_case
  expect_rc 0 run_gate
  grep -q 'running concurrently: suite A; suite B' "$GATE_OUT" || fail "$LABEL: the group did not run concurrently"
  jq -e '[.regressions[] | select(.status=="passed")] | length == 2' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: concurrent suites were not both recorded"

  case_dir parallel-group-one-fails
  write_config "$(group_config null 'exit 3' 'printf "Running 1 tests\n1 passed\n"')"; commit_case
  expect_fail run_gate; grep -q 'regression suite A failed rc=3' "$GATE_OUT" || fail "$LABEL: the failing member was not reported"
  jq -e '(.regressions | map(select(.label=="suite B" and .status=="passed")) | length == 1) and (.regressions | map(select(.label=="suite A" and .status=="failed")) | length == 1)' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: the passing member was not recorded next to the failing one"

  case_dir parallel-group-cap-one
  rm -rf "$GRP"; mkdir -p "$GRP"
  write_config "$(group_config 1 'printf "x" >>"$GRP/log"' 'printf "y" >>"$GRP/log"')"; commit_case
  expect_rc 0 run_gate
  ! grep -q 'running concurrently' "$GATE_OUT" || fail "$LABEL: max_parallel_commands=1 still ran concurrently"
  [[ $(cat "$GRP/log") == xy ]] || fail "$LABEL: group members did not run one after the other in plan order"

  case_dir parallel-group-auth
  write_config "$(group_config null 'true' 'true' | jq '.auth_budget={preflight_cmd:"true"} | .waves["1"].regression_commands[1].auth_consuming=true')"; commit_case
  expect_fail run_gate; grep -q 'parallel_group cannot run auth-consuming' "$GATE_OUT" || fail "$LABEL: an auth-consuming group member was accepted"
  unset GRP

  for invalid in '"false"' 'false' 'null' '[]' '{"enabled":"false"}' '{"enabled":null}' '{"enabled":0}' '{"enabled":false,"bogus":1}' '{"disabled":true}'; do
    case_dir coderabbit-invalid-config
    export CR_CALL_LOG="$TMP/$PLATFORM-cr-invalid"; rm -f "$CR_CALL_LOG"
    write_config "$(default_config | jq --argjson v "$invalid" '.coderabbit=$v | .build_cmd="touch \"$CASE_LOG-build\""')"; commit_case
    expect_rc 64 run_gate
    grep -q 'CONFIG ERROR' "$GATE_OUT" || fail "$LABEL: $invalid gave no config error message"
    [[ ! -e "$CASE_LOG-build" && ! -e "$CR_CALL_LOG" && ! -e "$CASE_LOG" ]] || fail "$LABEL: $invalid did not stop before any work"
    expect_rc 64 ac_only_gate
    unset CR_CALL_LOG
  done

  case_dir redirect
  config=$(default_config | jq '.frontend={"dev_url":"http://app.test","dev_cmd":"true","readiness":{"path":"/ready","timeout_seconds":2,"interval_seconds":1},"routes":[{"wave":1,"path":"/account","expected_url":"/account","expected_text":"Account","protected":false}]}')
  write_config "$config"; commit_case; BROWSER_FINAL_URL='http://app.test/login'; BROWSER_TEXT=Account; export BROWSER_FINAL_URL BROWSER_TEXT
  expect_fail run_gate; grep -q 'redirected/resolved' "$GATE_OUT" || fail "$LABEL: login redirect passed smoke"
  [[ ! -e "$BROWSER_STATE_DIR/factory-wave-1-route-0" ]] || fail "$LABEL: browser session leaked after failed smoke"
  unset BROWSER_FINAL_URL BROWSER_TEXT

  case_dir auth-state
  printf '{}\n' >"$CASE/auth.json"
  config=$(default_config | jq '.frontend={"dev_url":"http://app.test","dev_cmd":"true","readiness":{"path":"/ready","timeout_seconds":2,"interval_seconds":1},"routes":[{"wave":1,"path":"/account","expected_url":"/account","expected_text":"Account","protected":true,"auth_state":"auth.json"}]}')
  write_config "$config"; commit_case; BROWSER_TEXT=Account; export BROWSER_TEXT; run_gate >/dev/null; unset BROWSER_TEXT

  case_dir authenticated-e2e
  config=$(default_config | jq '.waves["1"].regression_commands[0].test_files=["tests/e2e/account.spec.ts"] | .frontend={"dev_url":"http://app.test","dev_cmd":"true","readiness":{"path":"/ready","timeout_seconds":2,"interval_seconds":1},"routes":[{"wave":1,"path":"/account","expected_url":"/account","expected_text":"Account","protected":true,"authenticated_e2e_test_files":["tests/e2e/account.spec.ts"]}]}')
  write_config "$config"; commit_case; BROWSER_FINAL_URL='http://app.test/login'; export BROWSER_FINAL_URL
  run_gate >/dev/null; unset BROWSER_FINAL_URL

  case_dir authenticated-ac-e2e
  config=$(default_config | jq '.waves["1"].ac_commands[0].test_files=["tests/e2e/account.spec.ts"] | .frontend={"dev_url":"http://app.test","routes":[{"wave":1,"path":"/account","expected_url":"/account","expected_text":"Account","protected":true,"authenticated_e2e_test_files":["tests/e2e/account.spec.ts"]}]}')
  write_config "$config"; commit_case; BROWSER_CALL_LOG="$TMP/$PLATFORM-ac-coverage-browser"; export BROWSER_CALL_LOG
  run_gate >/dev/null
  [[ ! -e "$BROWSER_CALL_LOG" ]] || fail "$LABEL: equivalent authenticated AC evidence still ran smoke"
  unset BROWSER_CALL_LOG

  case_dir browser-snapshot-timeout
  config=$(default_config | jq '.timeouts.browser_seconds=1 | .frontend={"dev_url":"http://app.test","routes":[{"wave":1,"path":"/","expected_text":"Welcome","protected":false}]}')
  write_config "$config"; commit_case; BROWSER_STALL_COMMAND=snapshot; export BROWSER_STALL_COMMAND
  expect_fail run_gate
  grep -q 'snapshot failed or timed out' "$GATE_OUT" || fail "$LABEL: stalled snapshot was not bounded"
  [[ ! -e "$BROWSER_STATE_DIR/factory-wave-1-route-0" ]] || fail "$LABEL: browser session leaked after timeout"
  unset BROWSER_STALL_COMMAND

  case_dir protected-without-auth-coverage
  config=$(default_config | jq '.frontend={"dev_url":"http://app.test","dev_cmd":"true","readiness":{"path":"/ready","timeout_seconds":2,"interval_seconds":1},"routes":[{"wave":1,"path":"/account","expected_url":"/account","expected_text":"Account","protected":true}]}')
  write_config "$config"; commit_case; expect_fail run_gate
  grep -q 'lacks auth_state or authenticated E2E coverage' "$GATE_OUT" || fail "$LABEL: protected route without auth evidence was accepted"

  case_dir dev-server
  DEV_PID_FILE="$TMP/$PLATFORM-dev-pid"; READY_FILE="$TMP/$PLATFORM-ready"; export DEV_PID_FILE READY_FILE; CURL_ALWAYS_READY=0; export CURL_ALWAYS_READY
  config=$(default_config | jq '.resources={max_parallel_commands:1,wait_seconds:3} | .frontend={"dev_url":"http://app.test","dev_cmd":"echo $$ > \"$DEV_PID_FILE\"; touch \"$READY_FILE\"; sleep 30","readiness":{"path":"/ready","timeout_seconds":3,"interval_seconds":1},"routes":[{"wave":1,"path":"/","expected_url":"/","expected_text":"Welcome","protected":false}]}')
  write_config "$config"; commit_case; run_gate >/dev/null
  [[ -f "$READY_FILE" && -s "$DEV_PID_FILE" ]] || fail "$LABEL: gate did not start configured dev server"
  pid=$(cat "$DEV_PID_FILE"); ! kill -0 "$pid" 2>/dev/null || fail "$LABEL: gate did not stop its dev server"
  unset DEV_PID_FILE READY_FILE CURL_ALWAYS_READY
}

run_suite_static_timings() {
  GATE="$1"; PLATFORM="$2"

  case_dir static-checks-unconfigured
  write_config "$(default_config)"; commit_case; run_gate >/dev/null
  grep -q 'Complexity: skipped (not configured)' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: unconfigured complexity not noted"
  grep -q 'Architecture rules: skipped (not configured)' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: unconfigured arch rules not noted"

  case_dir static-checks-pass
  config=$(default_config | jq '.complexity_cmd="echo base=$WAVE_BASE_SHA; echo Analysed 7 files" | .arch_rules_cmd="echo 3 modules cruised"')
  write_config "$config"; commit_case; ac_only_gate >"$GATE_OUT" 2>&1 || fail "$LABEL: passing static checks failed ac-only"
  grep -q "base=$(git -C "$CASE" rev-parse wave-1-start-PROJ-1)" "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-complexity-attempt-1.log" || fail "$LABEL: WAVE_BASE_SHA not passed to the tool"
  run_gate >"$GATE_OUT" 2>&1 || fail "$LABEL: passing static checks failed the full gate"
  grep -q 'Complexity: `echo base=$WAVE_BASE_SHA; echo Analysed 7 files` (7 files)' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: complexity line missing from PASSED block"
  grep -q 'Architecture rules: `echo 3 modules cruised` (3 files)' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: arch rules line missing from PASSED block"
  # The full gate reuses the check the ac-only pass already ran on this identical code and wave base.
  grep -q 'complexity (7 files) reused for this code' "$GATE_OUT" || fail "$LABEL: full gate did not reuse the passed complexity check"
  [[ ! -f "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-complexity-attempt-2.log" ]] || fail "$LABEL: reused static check still produced a new attempt log"

  case_dir static-check-noop
  write_config "$(default_config | jq '.complexity_cmd="echo Analysed 0 files"')"; commit_case
  expect_rc 1 ac_only_gate
  grep -q 'silent no-op' "$GATE_OUT" || fail "$LABEL: zero-file complexity run accepted"
  write_config "$(default_config | jq '.arch_rules_cmd="true"')"; commit_case
  expect_fail run_gate
  grep -q 'silent no-op' "$GATE_OUT" || fail "$LABEL: arch rules without a count accepted"

  case_dir static-check-failure
  write_config "$(default_config | jq '.complexity_cmd="echo \"src/a.ts: cognitive complexity 17 > 10\"; exit 3" | .arch_rules_cmd="echo Analysed 4 files"')"; commit_case
  expect_rc 1 ac_only_gate
  grep -q 'src/a.ts: cognitive complexity 17 > 10' "$GATE_OUT" || fail "$LABEL: tool output not printed verbatim"
  jq -e '.ralph_status=="failed"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: ralph status not failed"
  [[ -f "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-arch-rules-attempt-1.log" ]] || fail "$LABEL: second check skipped after first failed"
  expect_fail run_gate
  ! grep -q 'Gate — PASSED' "$CASE/specs/PROJ-1-test/5_progress/PROJ-1-progress.md" || fail "$LABEL: wave certified despite static failure"

  case_dir static-check-timeout
  write_config "$(default_config | jq '.timeouts.complexity_seconds=1 | .complexity_cmd="echo partial-output; sleep 3; echo Analysed 1 files"')"; commit_case
  expect_rc 1 ac_only_gate
  grep -q 'complexity timed out after 1s' "$GATE_OUT" || fail "$LABEL: complexity timeout not enforced"
  grep -q 'partial-output' "$GATE_OUT" || fail "$LABEL: partial output lost on timeout"

  case_dir static-check-reuse
  SC_COUNT="$TMP/$PLATFORM-static-count"; : >"$SC_COUNT"
  write_config "$(default_config | jq --arg c "printf x >> '$SC_COUNT'; echo Analysed 3 files" '.complexity_cmd=$c')"; commit_case
  P="$CASE/specs/PROJ-1-test/5_progress"
  expect_rc 0 ac_only_gate
  [[ $(wc -c <"$SC_COUNT") -eq 1 ]] || fail "$LABEL: static check did not run on the first attempt"
  jq -e '.static_checks | length==1 and .[0].kind=="complexity" and .[0].status=="passed" and .[0].count==3' "$P/ralph-wave-1.json" >/dev/null || fail "$LABEL: passed static check not recorded"
  # An evidence-only commit keeps the code fingerprint: the passed check is reused, not rerun.
  printf 'e\n' >"$P/coderabbit-wave-0-attempt-1.jsonl"; git -C "$CASE" add -A; git -C "$CASE" commit -qm evidence-only
  expect_rc 0 ac_only_gate
  [[ $(wc -c <"$SC_COUNT") -eq 1 ]] || fail "$LABEL: an evidence-only commit reran the static check"
  grep -q 'complexity (3 files) reused for this code' "$GATE_OUT" || fail "$LABEL: static check reuse was not reported"
  # Changed code reruns it (the wave base tag stays put).
  mkdir -p "$CASE/src"; printf 'x\n' >"$CASE/src/changed.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm changed-code
  expect_rc 0 ac_only_gate
  [[ $(wc -c <"$SC_COUNT") -eq 2 ]] || fail "$LABEL: changed code reused a stale static check"
  ! grep -q 'complexity (3 files) reused' "$GATE_OUT" || fail "$LABEL: changed code reported static check reuse"
  # Same code, moved wave base: the check can depend on WAVE_BASE_SHA, so it reruns.
  printf 'e2\n' >"$P/coderabbit-wave-0-attempt-2.jsonl"; git -C "$CASE" add -A; git -C "$CASE" commit -qm evidence-only-2
  git -C "$CASE" tag -f wave-1-start-PROJ-1 >/dev/null
  expect_rc 0 ac_only_gate
  [[ $(wc -c <"$SC_COUNT") -eq 3 ]] || fail "$LABEL: a moved wave base reused the static check"
  expect_rc 0 ac_only_gate
  [[ $(wc -c <"$SC_COUNT") -eq 3 ]] || fail "$LABEL: unchanged code and wave base did not reuse the static check"

  case_dir static-check-failure-not-cached
  SC_COUNT="$TMP/$PLATFORM-static-fail-count"; : >"$SC_COUNT"
  write_config "$(default_config | jq --arg c "printf x >> '$SC_COUNT'; echo Analysed 3 files; echo too complex; exit 3" '.complexity_cmd=$c')"; commit_case
  expect_rc 1 ac_only_gate
  expect_rc 1 ac_only_gate
  [[ $(wc -c <"$SC_COUNT") -eq 2 ]] || fail "$LABEL: a failed static check was not rerun"
  grep -q 'too complex' "$GATE_OUT" || fail "$LABEL: tool output not printed on rerun"
  jq -e '(.static_checks // []) | length==0' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: failed static check was cached"

  case_dir cache-invalidation-keeps-logs
  write_config "$(default_config)"; commit_case
  expect_rc 0 run_gate
  P="$CASE/specs/PROJ-1-test/5_progress"
  printf 'old-ac\n' >>"$P/ralph-wave-1-ac-1-attempt-1.log"; printf 'old-reg\n' >>"$P/ralph-wave-1-regression-1.log"
  old_ac=$(cat "$P/ralph-wave-1-ac-1-attempt-1.log"); old_reg=$(cat "$P/ralph-wave-1-regression-1.log")
  rm "$P/ralph-wave-1.json"
  expect_rc 0 run_gate
  [[ $(cat "$P/ralph-wave-1-ac-1-attempt-1.log") == "$old_ac" ]] || fail "$LABEL: AC log overwritten after cache invalidation"
  [[ $(cat "$P/ralph-wave-1-regression-1.log") == "$old_reg" ]] || fail "$LABEL: regression log overwritten after cache invalidation"
  [[ -f "$P/ralph-wave-1-ac-1-attempt-2.log" && -f "$P/ralph-wave-1-regression-1-attempt-2.log" ]] || fail "$LABEL: rerun did not allocate fresh log names"

  case_dir memory-pressure
  write_config "$(default_config | jq '.resources={wait_seconds:0,min_available_mb:1024}')"; commit_case
  printf 'MemAvailable:     204800 kB\n' >"$TMP/$PLATFORM-meminfo"
  expect_rc 77 env FACTORY_MEMINFO_FILE="$TMP/$PLATFORM-meminfo" bash -c 'cd "$1" && PATH="$1/bin:$PATH" bash "$2" 1 1 test' _ "$CASE" "$GATE"
  jq -e '.ralph_status=="infrastructure_failed" and .infrastructure_failure.exit_code==77' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: memory pressure not recorded as infrastructure"
  [[ ! -s "$CASE_LOG" ]] || fail "$LABEL: test command started under memory pressure"
  printf 'MemAvailable:    4194304 kB\n' >"$TMP/$PLATFORM-meminfo"
  printf 'some avg10=50.00 avg60=0.00 avg300=0.00 total=0\nfull avg10=35.50 avg60=0.00 avg300=0.00 total=0\n' >"$TMP/$PLATFORM-psi"
  expect_rc 77 env FACTORY_MEMINFO_FILE="$TMP/$PLATFORM-meminfo" FACTORY_PSI_FILE="$TMP/$PLATFORM-psi" bash -c 'cd "$1" && PATH="$1/bin:$PATH" bash "$2" 1 1 test' _ "$CASE" "$GATE"
  grep -q 'PSI full avg10=35' "$GATE_OUT" || fail "$LABEL: PSI pressure not reported"
  printf 'full avg10=0.00 avg60=0.00 avg300=0.00 total=0\n' >"$TMP/$PLATFORM-psi"
  expect_rc 0 env FACTORY_MEMINFO_FILE="$TMP/$PLATFORM-meminfo" FACTORY_PSI_FILE="$TMP/$PLATFORM-psi" bash -c 'cd "$1" && PATH="$1/bin:$PATH" bash "$2" --ac-only 1 1 test' _ "$CASE" "$GATE"

  # macOS: headroom comes from vm_stat (free + inactive + speculative pages x page size); no PSI there.
  printf 'Mach Virtual Memory Statistics: (page size of 16384 bytes)\nPages free:                               5000.\nPages active:                           900000.\nPages inactive:                           3000.\nPages speculative:                        1000.\n' >"$TMP/$PLATFORM-vmstat"
  expect_rc 77 env FACTORY_VMSTAT_FILE="$TMP/$PLATFORM-vmstat" bash -c 'cd "$1" && PATH="$1/bin:$PATH" bash "$2" 1 1 test' _ "$CASE" "$GATE"
  grep -q 'MemAvailable 140 MiB' "$GATE_OUT" || fail "$LABEL: vm_stat headroom not computed (expected 140 MiB)"
  printf 'Mach Virtual Memory Statistics: (page size of 16384 bytes)\nPages free:                              90000.\nPages inactive:                           3000.\nPages speculative:                        1000.\n' >"$TMP/$PLATFORM-vmstat"
  expect_rc 0 env FACTORY_VMSTAT_FILE="$TMP/$PLATFORM-vmstat" bash -c 'cd "$1" && PATH="$1/bin:$PATH" bash "$2" --ac-only 1 1 test' _ "$CASE" "$GATE"

  case_dir test-workers-budget
  write_config "$(default_config | jq '.resources={test_workers:2} | .waves["1"].ac_commands[0].command="printf \"Running 1 test\\n1 passed\\n\"; printf %s \"$VITEST_MAX_WORKERS\" >> \"$CASE_LOG\""')"; commit_case
  expect_rc 0 ac_only_gate
  [[ $(cat "$CASE_LOG") == 2 ]] || fail "$LABEL: test_workers budget not exported"

  case_dir static-check-after-red-ac
  write_config "$(default_config | jq '.waves["1"].ac_commands[0].command="exit 1" | .complexity_cmd="echo Analysed 1 files"')"; commit_case
  expect_rc 1 ac_only_gate
  [[ ! -e "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-complexity-attempt-1.log" ]] || fail "$LABEL: static check ran on red ACs"

  # --- Stage timings, command durations and the timeout headroom warning -------------------------------------------
  case_dir gate-timings
  write_config "$(default_config | jq '.waves["1"].regression_commands[0].reuse_passed=true')"; commit_case
  expect_rc 0 run_gate
  P="$CASE/specs/PROJ-1-test/5_progress"
  jq -e 'all(.commands[], .regressions[]; (.duration_seconds|type)=="number" and .duration_seconds>=0 and .reused==false)' "$P/ralph-wave-1.json" >/dev/null || fail "$LABEL: executed commands lack numeric duration_seconds / reused:false"
  grep -Eq '^- \[x\] Timings: .*1/6 Ralph: current AC verification [0-9]+s.* ; total ([0-9]+m[0-9]{2}s|[0-9]+s)$' "$P/PROJ-1-progress.md" || fail "$LABEL: PASSED block lacks the Timings line"
  grep -Eq 'Timings: .* ; total ' "$GATE_OUT" || fail "$LABEL: console lacks the Timings line"
  ! grep -q '⚠ .* took ' "$GATE_OUT" || fail "$LABEL: fast commands raised a headroom warning"
  grep -Eq '✓ broad \(2 selected\) — [0-9]+s' "$GATE_OUT" || fail "$LABEL: regression line lacks its duration"
  expect_rc 0 run_gate
  jq -e 'all(.commands[], .regressions[]; .reused==true and .duration_seconds==0)' "$P/ralph-wave-1.json" >/dev/null || fail "$LABEL: reused results must record duration 0 and reused:true"

  case_dir gate-headroom-warning
  write_config "$(default_config | jq '.waves["1"].regression_commands[0].command="sleep 4; printf \"Running 2 tests\\n2 passed\\n\""')"; commit_case
  expect_rc 0 run_gate
  grep -Eq '⚠ broad took [45]s of its 5s timeout \((80|100)%\) — raise the timeout before it flips to a failure' "$GATE_OUT" || fail "$LABEL: no headroom warning at 80% of the timeout"
  jq -e '.regressions[0].duration_seconds>=4' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: slow regression duration not recorded"
  case_dir gate-headroom-warning-ac
  write_config "$(default_config | jq '.waves["1"].ac_commands[0].command="sleep 4; printf \"Running 1 test\\n1 passed\\n\""')"; commit_case
  expect_rc 0 ac_only_gate
  grep -Eq '⚠ AC AC-1 took [45]s of its 5s timeout \((80|100)%\)' "$GATE_OUT" || fail "$LABEL: no headroom warning for a slow AC"

  case_dir gate-durations-concurrent
  write_config "$(group_config null 'sleep 1; printf "Running 1 tests\n1 passed\n"' 'printf "Running 1 tests\n1 passed\n"')"; commit_case
  expect_rc 0 run_gate
  grep -q 'running concurrently: suite A; suite B' "$GATE_OUT" || fail "$LABEL: the group did not run concurrently"
  jq -e '([.regressions[] | select(.label=="suite A")][0].duration_seconds >= 1) and ([.regressions[] | select(.label=="suite B")][0].duration_seconds >= 0) and all(.regressions[]; .reused==false)' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: concurrent suites did not record their own duration"
  [[ -z "$(find "$CASE/specs/PROJ-1-test/5_progress" -name '*.duration')" ]] || fail "$LABEL: duration side files were left behind"
}

run_suite_fp() {
  GATE="$1"; PLATFORM="$2"

  # --- Bundled --ac-only rounds: every AC runs, every red AC is reported together ------------------------------------
  case_dir round-bundles-all-red
  write_config "$(ac_config "$(ac_entry AC-1 a exit2)" "$(ac_entry AC-2 b pass)" "$(ac_entry AC-3 c exit3)")"; commit_case
  expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == abc ]] || fail "$LABEL: a red AC stopped the round before the later ACs ran"
  state_file="$(prog_dir)/ralph-wave-1.json"
  jq -e '.ralph_status=="failed" and ([.commands[] | .status] | join(","))=="failed,passed,failed" and ([.commands[].log] | unique | length)==3' "$state_file" >/dev/null || fail "$LABEL: statuses/logs of the bundled round are wrong"
  summary=$(grep '^✗ Round failed:' "$GATE_OUT") || fail "$LABEL: no round summary printed"
  [[ "$summary" == "✗ Round failed: AC-1 (log $(jq -r '.commands[0].log' "$state_file")), AC-3 (log $(jq -r '.commands[2].log' "$state_file"))" ]] || fail "$LABEL: summary does not list exactly the red ACs: $summary"
  [[ $(grep -c '^✗ Round failed:' "$GATE_OUT") -eq 1 ]] || fail "$LABEL: summary printed more than once"

  case_dir round-bundles-mixed-failures
  write_config "$(ac_config "$(ac_entry AC-1 a exit2)" "$(ac_entry AC-2 b empty)" "$(ac_entry AC-3 c sleep)" "$(ac_entry AC-4 d pass)" | jq '.timeouts.ac_seconds=1')"; commit_case
  expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == abcd ]] || fail "$LABEL: a failure type stopped the round: $(cat "$CASE_LOG")"
  jq -e '([.commands[] | .status] | join(","))=="failed,failed_empty_selection,stalled,passed"' "$(prog_dir)/ralph-wave-1.json" >/dev/null || fail "$LABEL: mixed failure types not all recorded"
  summary=$(grep '^✗ Round failed:' "$GATE_OUT") || fail "$LABEL: no round summary printed"
  [[ "$summary" == *"AC-1 (log "*"), AC-2 (log "*"), AC-3 (log "* && "$summary" != *AC-4* ]] || fail "$LABEL: summary wrong for mixed failures: $summary"

  case_dir round-skips-static-while-red
  SC_A="$TMP/$PLATFORM-round-static-a"; SC_B="$TMP/$PLATFORM-round-static-b"; rm -f "$SC_A" "$SC_B"
  write_config "$(ac_config "$(ac_entry AC-1 a exit2)" "$(ac_entry AC-2 b pass)" | jq --arg a "printf x >> '$SC_A'; echo Analysed 2 files" --arg b "printf x >> '$SC_B'; echo 3 modules cruised" '.complexity_cmd=$a | .arch_rules_cmd=$b')"; commit_case
  expect_rc 1 ac_only_gate
  [[ ! -e "$SC_A" && ! -e "$SC_B" ]] || fail "$LABEL: a static check executed while an AC was red"
  ! compgen -G "$(prog_dir)/ralph-wave-1-complexity-attempt-*" >/dev/null && ! compgen -G "$(prog_dir)/ralph-wave-1-arch-rules-attempt-*" >/dev/null || fail "$LABEL: static attempt logs exist"
  grep -Fq 'Static checks (complexity / architecture rules) NOT evaluated: ACs are red' "$GATE_OUT" || fail "$LABEL: the skipped static checks were not announced"
  jq -e '(.static_checks // []) | length==0' "$(prog_dir)/ralph-wave-1.json" >/dev/null || fail "$LABEL: static_checks recorded without a run"
  unset SC_A SC_B

  case_dir round-infra-stop-first-ac
  write_config "$(ac_config "$(ac_entry AC-1 a rc73)" "$(ac_entry AC-2 b pass)")"; commit_case
  expect_rc 73 ac_only_gate
  [[ $(cat "$CASE_LOG") == a ]] || fail "$LABEL: the second AC ran after an infrastructure stop"
  jq -e '.ralph_status=="infrastructure_failed"' "$(prog_dir)/ralph-wave-1.json" >/dev/null || fail "$LABEL: infrastructure stop not recorded"
  ! grep -q '^✗ Round failed:' "$GATE_OUT" || fail "$LABEL: an infrastructure stop was reported as a failed round"

  case_dir round-rerun-after-fix-commit
  write_config "$(ac_config "$(ac_entry AC-1 a fixable)" "$(ac_entry AC-2 b pass)")"; commit_case
  expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == ab ]] || fail "$LABEL: first round did not run both ACs"
  mkdir -p "$CASE/src"; printf 'fix\n' >"$CASE/src/fix.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'fix: code change'
  expect_rc 0 ac_only_gate
  [[ $(cat "$CASE_LOG") == abab ]] || fail "$LABEL: after a code-changing fix commit the rerun did not execute every AC again: $(cat "$CASE_LOG")"
  jq -e '.ralph_status=="complete" and all(.commands[]; .status=="passed")' "$(prog_dir)/ralph-wave-1.json" >/dev/null || fail "$LABEL: rerun not green"
  ! grep -q '^✗ Round failed:' "$GATE_OUT" || fail "$LABEL: a green round printed a failure summary"

  # --- Content fingerprint end to end: unchanged input is skipped, any changed input runs fresh -----------------------
  fp_case() { # <name>: a green --ac-only run on a config with both static checks, a regression and a build, each with its own marker file
    case_dir "$1"
    FP_A="$TMP/$PLATFORM-$1-static-a"; FP_B="$TMP/$PLATFORM-$1-static-b"; FP_REG="$TMP/$PLATFORM-$1-reg"; FP_BUILD="$TMP/$PLATFORM-$1-build"
    rm -f "$FP_A" "$FP_B" "$FP_REG" "$FP_BUILD"; FP_P="$CASE/specs/PROJ-1-test/5_progress"
    write_config "$(default_config | jq --arg a "printf x >> '$FP_A'; echo Analysed 2 files" --arg b "printf x >> '$FP_B'; echo 3 modules cruised" \
      --arg r "printf R >> '$FP_REG'; printf 'Running 2 tests\\n2 passed\\n'" --arg build "printf B >> '$FP_BUILD'" \
      '.complexity_cmd=$a | .arch_rules_cmd=$b | .waves["1"].regression_commands[0].command=$r | .build_cmd=$build')"; commit_case
    expect_rc 0 ac_only_gate
    [[ $(cnt "$CASE_LOG") -eq 1 && $(cnt "$FP_A") -eq 1 && $(cnt "$FP_B") -eq 1 ]] || fail "$LABEL: the first --ac-only run did not execute AC and both static checks once"
  }
  fp_counts() { printf 'ac=%s a=%s b=%s reg=%s build=%s' "$(cnt "$CASE_LOG")" "$(cnt "$FP_A")" "$(cnt "$FP_B")" "$(cnt "$FP_REG")" "$(cnt "$FP_BUILD")"; }
  fp_commit() { git -C "$CASE" add -A; git -C "$CASE" commit -qm "$1"; }

  # Positive: an evidence-only commit (context file, state.json, an earlier wave's review output, a ledger, the event log,
  # and .findings.lock/owner + .findings.lock.stale-* lock artifacts) reuses everything, and untracked lock/log files are not a dirty tree.
  fp_case fingerprint-evidence-only
  mkdir -p "$CASE/specs/PROJ-1-test/context/workers" "$CASE/specs/PROJ-1-test/logs" "$CASE/specs/PROJ-1-test/.findings.lock" "$CASE/specs/PROJ-1-test/.findings.lock.stale-99-abcd"
  printf 'x\n' >"$CASE/specs/PROJ-1-test/context/workers/w.md"
  printf '{}\n' >"$CASE/specs/PROJ-1-test/state.json"; printf '{"findings":[]}\n' >"$CASE/specs/PROJ-1-test/findings.json"
  printf '{"pid":1,"host":"test","token":"tok"}\n' >"$CASE/specs/PROJ-1-test/.findings.lock/owner"
  printf '{"pid":2,"host":"test","token":"old"}\n' >"$CASE/specs/PROJ-1-test/.findings.lock.stale-99-abcd/owner"
  printf '{}\n' >"$CASE/specs/PROJ-1-test/logs/events.jsonl"
  printf 'e\n' >"$FP_P/coderabbit-wave-0-attempt-1.jsonl"; fp_commit evidence-only
  printf '{}\n' >>"$CASE/specs/PROJ-1-test/logs/events.jsonl"
  printf '{"pid":3,"host":"test","token":"live"}\n' >"$CASE/specs/PROJ-1-test/.findings.lock/owner"
  mkdir -p "$CASE/specs/PROJ-1-test/.findings.lock.stale-100-ef01"
  printf '{"pid":4,"host":"test","token":"stale"}\n' >"$CASE/specs/PROJ-1-test/.findings.lock.stale-100-ef01/owner"
  expect_rc 0 run_gate
  [[ "$(fp_counts)" == 'ac=1 a=1 b=1 reg=1 build=1' ]] || fail "$LABEL: evidence-only commit: $(fp_counts) (AC and static checks must not rerun; regression and build must run)"
  grep -q 'AC AC-1 command already green for this code' "$GATE_OUT" || fail "$LABEL: AC reuse not reported"
  grep -q 'complexity (2 files) reused for this code' "$GATE_OUT" && grep -q 'architecture rules (3 files) reused for this code' "$GATE_OUT" || fail "$LABEL: static reuse not reported"
  grep -q 'Gate — PASSED' "$FP_P/PROJ-1-progress.md" && grep -q 'Complexity: `printf x' "$FP_P/PROJ-1-progress.md" && grep -q 'Architecture rules: `printf x' "$FP_P/PROJ-1-progress.md" || fail "$LABEL: PASSED block incomplete after reuse"
  grep -q 'Gate PASSED' "$GATE_OUT" || fail "$LABEL: gate did not pass"

  # Negative: code commit.
  fp_case fingerprint-code-change
  mkdir -p "$CASE/src"; printf 'x\n' >"$CASE/src/changed.ts"; fp_commit changed-code
  expect_rc 0 run_gate
  [[ "$(fp_counts)" == 'ac=2 a=2 b=2 reg=1 build=1' ]] || fail "$LABEL: changed code reused a result: $(fp_counts)"

  # Negative: committed config change (a key no command reads still changes the hash).
  fp_case fingerprint-config-change
  write_config "$(jq '.note="changed"' "$CASE/specs/PROJ-1-test/3-4_plan/wave-gate-config.json")"; fp_commit changed-config
  expect_rc 0 run_gate
  [[ "$(fp_counts)" == 'ac=2 a=2 b=2 reg=1 build=1' ]] || fail "$LABEL: a changed gate config reused a result: $(fp_counts)"

  # Negative: another Node version (shim outside the repo; every other node call reaches the real binary).
  fp_case fingerprint-node-version
  REAL_NODE=$(command -v node); NODE_SHIM="$TMP/$PLATFORM-node-shim"; mkdir -p "$NODE_SHIM"
  printf '%s\n' '#!/usr/bin/env bash' 'if [[ "${1:-}" == -v ]]; then echo v0.0.1-shim; exit 0; fi' "exec \"$REAL_NODE\" \"\$@\"" >"$NODE_SHIM/node"; chmod +x "$NODE_SHIM/node"
  [[ "$(PATH="$NODE_SHIM:$PATH" node -v)" == v0.0.1-shim && "$(PATH="$NODE_SHIM:$PATH" node -p 1)" == 1 ]] || fail "$LABEL: node shim does not work"
  expect_rc 0 env PATH="$NODE_SHIM:$CASE/bin:$PATH" bash -c 'cd "$1" && bash "$2" 1 1 test' _ "$CASE" "$GATE"
  [[ "$(fp_counts)" == 'ac=2 a=2 b=2 reg=1 build=1' ]] || fail "$LABEL: a different Node version reused a result: $(fp_counts)"
  # The same runtime again is reused (the hash is stable, not random).
  expect_rc 0 env PATH="$NODE_SHIM:$CASE/bin:$PATH" bash -c 'cd "$1" && bash "$2" 1 1 test' _ "$CASE" "$GATE"
  [[ "$(fp_counts)" == 'ac=2 a=2 b=2 reg=2 build=2' ]] || fail "$LABEL: the same Node version did not reuse: $(fp_counts)"

  # Moved wave base: static checks may read WAVE_BASE_SHA and rerun, the ACs do not depend on it and are reused.
  fp_case fingerprint-wave-base
  printf 'e\n' >"$FP_P/coderabbit-wave-0-attempt-1.jsonl"; fp_commit evidence-only; git -C "$CASE" tag -f wave-1-start-PROJ-1 >/dev/null
  expect_rc 0 run_gate
  [[ "$(fp_counts)" == 'ac=1 a=2 b=2 reg=1 build=1' ]] || fail "$LABEL: a moved wave base must rerun static checks but reuse ACs: $(fp_counts)"

  # Unusable static records rerun: missing log, count 0, a failed status.
  fp_case fingerprint-static-record-invalid
  static_log=$(jq -r '.static_checks[] | select(.kind=="complexity") | .log' "$FP_P/ralph-wave-1.json")
  [[ -f "$CASE/$static_log" ]] || fail "$LABEL: fixture has no static log to remove"
  mv "$CASE/$static_log" "$CASE/$static_log.removed"
  expect_rc 0 ac_only_gate
  [[ $(cnt "$FP_A") -eq 2 && $(cnt "$FP_B") -eq 1 && $(cnt "$CASE_LOG") -eq 1 ]] || fail "$LABEL: a record with a missing log was reused: $(fp_counts)"
  jq '(.static_checks[] | select(.kind=="complexity") | .count)=0' "$FP_P/ralph-wave-1.json" >"$CASE/r.tmp" && mv "$CASE/r.tmp" "$FP_P/ralph-wave-1.json"
  expect_rc 0 ac_only_gate
  [[ $(cnt "$FP_A") -eq 3 && $(cnt "$FP_B") -eq 1 ]] || fail "$LABEL: a record with count 0 was reused: $(fp_counts)"
  jq '(.static_checks[] | select(.kind=="complexity") | .status)="failed"' "$FP_P/ralph-wave-1.json" >"$CASE/r.tmp" && mv "$CASE/r.tmp" "$FP_P/ralph-wave-1.json"
  expect_rc 0 ac_only_gate
  [[ $(cnt "$FP_A") -eq 4 && $(cnt "$FP_B") -eq 1 ]] || fail "$LABEL: a record with a failed status was reused: $(fp_counts)"
  jq '(.static_checks[] | select(.kind=="arch-rules") | .count)="3"' "$FP_P/ralph-wave-1.json" >"$CASE/r.tmp" && mv "$CASE/r.tmp" "$FP_P/ralph-wave-1.json"
  expect_rc 0 ac_only_gate
  [[ $(cnt "$FP_B") -eq 2 ]] || fail "$LABEL: a record with a string count was reused: $(fp_counts)"

  # A failed static check is never reused, in --ac-only or in the full gate.
  case_dir fingerprint-static-failure
  FP_A="$TMP/$PLATFORM-fp-fail-a"; rm -f "$FP_A"
  write_config "$(default_config | jq --arg a "printf x >> '$FP_A'; echo Analysed 2 files; exit 3" '.complexity_cmd=$a')"; commit_case
  expect_rc 1 ac_only_gate; expect_rc 1 run_gate; expect_rc 1 run_gate
  [[ $(cnt "$FP_A") -eq 3 && $(cnt "$CASE_LOG") -eq 1 ]] || fail "$LABEL: a failed static check was skipped or the green AC reran: a=$(cnt "$FP_A") ac=$(cnt "$CASE_LOG")"

  # A dirty tree outside the evidence paths fails loudly before anything is reused or run.
  fp_case fingerprint-dirty-tree
  mkdir -p "$CASE/src"; printf 'dirty\n' >"$CASE/src/uncommitted.ts"
  expect_fail run_gate
  grep -q 'commit them before certification' "$GATE_OUT" || fail "$LABEL: dirty-tree failure was unclear"
  [[ "$(fp_counts)" == 'ac=1 a=1 b=1 reg=0 build=0' ]] || fail "$LABEL: the dirty tree still ran or reused work: $(fp_counts)"
  ! grep -q 'Gate — PASSED' "$FP_P/PROJ-1-progress.md" || fail "$LABEL: a dirty tree was certified"
}

run_suite_rounds() {
  GATE="$1"; PLATFORM="$2"

  # --- Per-round metrics: .rounds of ralph-wave-N.json -------------------------------------------------------------
  round_of() { jq -c ".rounds[$1]" "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"; }

  case_dir rounds-sequence
  write_config "$(ac_config "$(ac_entry AC-1 a fixable)" "$(ac_entry AC-2 b pass)" "$(ac_entry AC-3 c fixable)")"; commit_case
  state_file="$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  expect_rc 1 ac_only_gate
  mkdir -p "$CASE/src"; printf 'fix\n' >"$CASE/src/fix.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'fix: code change'
  expect_rc 0 ac_only_gate
  expect_rc 0 run_gate
  head=$(git -C "$CASE" rev-parse HEAD)
  jq -e '(.rounds | length)==3 and ([.rounds[].round] == [1,2,3]) and ([.rounds[].mode] == ["ac-only","ac-only","full"]) and ([.rounds[].outcome] == ["failed","passed","passed"]) and ([.rounds[].exit_code] == [1,0,0]) and ([.rounds[].pass_id] | unique | length)==3 and ([.rounds[].round_id] | unique | length)==3 and all(.rounds[]; (.round_id | startswith("rnd_")) and .wave_id=="PROJ-1-w1")' "$state_file" >/dev/null || fail "$LABEL: round numbers/ids/modes/outcomes wrong: $(jq -c '[.rounds[] | {round,round_id,wave_id,mode,outcome,exit_code}]' "$state_file")"
  jq -e --arg head "$head" '.rounds[0] | (.order==["AC-1","AC-2","AC-3"]) and .previously_failed==[] and .acs.total==3 and .acs.run==3 and .acs.reused==0 and .acs.shared_failed==0 and .acs.passed==["AC-2"] and .acs.failed==["AC-1","AC-3"] and .acs.deferred==[] and .acs.untested==[]
    and ([.acs.runs[] | .id]==["AC-1","AC-2","AC-3"]) and ([.acs.runs[] | .status]==["failed","passed","failed"]) and all(.acs.runs[]; (.duration_seconds|type)=="number")
    and (.duration_seconds|type)=="number" and (.started_at|type)=="string" and (.ended_at|type)=="string" and (.code_fp|length)>0 and (.config_hash|length)>0 and (.head|length)>0
    and (.static_checks | {run,reused,failed,skipped_reason})=={run:[],reused:[],failed:[],skipped_reason:null}' "$state_file" >/dev/null || fail "$LABEL: round 1 record wrong: $(round_of 0)"
  jq -e --arg head "$head" '.rounds[1] | .head==$head and .previously_failed==["AC-1","AC-3"] and .acs.run==3 and .acs.reused==0 and .acs.passed==["AC-1","AC-3","AC-2"] and .acs.failed==[] and .acs.untested==[]' "$state_file" >/dev/null || fail "$LABEL: round 2 record wrong: $(round_of 1)"
  jq -e '.rounds[2] | .mode=="full" and .acs.run==0 and .acs.reused==3 and .acs.passed==["AC-1","AC-2","AC-3"] and .acs.untested==[] and .previously_failed==[]' "$state_file" >/dev/null || fail "$LABEL: the full gate round did not record its reused ACs: $(round_of 2)"
  [[ "$(jq -r '.commands[0].duration_seconds' "$state_file")" == 0 ]] && jq -e '.rounds[0].acs.runs[0].duration_seconds >= 0' "$state_file" >/dev/null || fail "$LABEL: rounds must keep the duration record_ac overwrote"

  case_dir rounds-shared-failure
  write_config "$(ac_config "$(ac_entry AC-1 a exit2)" "$(ac_entry AC-1 a exit2 | jq -c '.id="AC-2"')" "$(ac_entry AC-3 c pass)")"; commit_case
  expect_rc 1 ac_only_gate
  jq -e '.rounds[0].acs | .total==3 and .run==2 and .shared_failed==1 and .reused==0 and .failed==["AC-1","AC-2"]' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: shared failure counted wrong: $(round_of 0)"

  case_dir rounds-survive-infra-fail
  write_config "$(ac_config "$(ac_entry AC-1 a rc73)" "$(ac_entry AC-2 b pass)")"; commit_case
  expect_rc 73 ac_only_gate
  state_file="$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  jq -e '.ralph_status=="infrastructure_failed" and (.rounds|length)==1 and .rounds[0].outcome=="infrastructure_failed" and .rounds[0].exit_code==73 and .rounds[0].order==["AC-1"] and .rounds[0].mode=="ac-only"' "$state_file" >/dev/null || fail "$LABEL: infrastructure failure did not leave its round: $(round_of 0)"
  write_config "$(ac_config "$(ac_entry AC-1 a pass)" "$(ac_entry AC-2 b pass)")"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'config: repaired'
  expect_rc 0 ac_only_gate
  jq -e '.ralph_status=="complete" and (.rounds|length)==2 and .rounds[1].round==2 and .rounds[1].outcome=="passed" and .rounds[0].outcome=="infrastructure_failed" and .infrastructure_failure.exit_code==73' "$state_file" >/dev/null || fail "$LABEL: the round after an infrastructure failure was not appended: $(jq -c '[.rounds[] | {round,outcome}]' "$state_file")"

  case_dir rounds-interrupted
  RMARK="$TMP/$PLATFORM-rounds-interrupt-mark"; rm -f "$RMARK"; export RMARK
  write_config "$(ac_config "$(ac_entry AC-1 a pass | jq -c '.command="touch \"$RMARK\"; sleep 3"')")"; commit_case
  (cd "$CASE" && exec env PATH="$CASE/bin:$PATH" bash "$GATE" --ac-only 1 1 test) >"$GATE_OUT" 2>&1 & gate_pid=$!
  for ((i=0; i<100; i++)); do [[ -e "$RMARK" ]] && break; sleep .05; done
  kill -TERM "$gate_pid" 2>/dev/null || true
  interrupt_rc=0; wait "$gate_pid" || interrupt_rc=$?
  [[ "$interrupt_rc" -eq 143 ]] || fail "$LABEL: interruption exit status lost ($interrupt_rc)"
  jq -e '(.rounds|length)==1 and .rounds[0].outcome=="interrupted" and .rounds[0].exit_code==143' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: interrupted round not recorded: $(round_of 0)"
  unset RMARK

  case_dir rounds-blocked-external
  mkdir -p "$CASE/tests"; printf '// retained\n' >"$CASE/tests/a.ts"
  write_config "$(ac_config "$(ac_entry AC-1 a pass | jq -c '.external_dependency={reason:"sign-off",decided_by:"po",decided_at:"2026-09-08T10:00:00Z",check_command:"exit 76"}')" | jq '.complexity_cmd="echo Analysed 1 files"')"; commit_case
  expect_rc 76 ac_only_gate
  jq -e '.rounds[0] | .outcome=="blocked_external" and .exit_code==76 and .acs.blocked_external==["AC-1"] and .acs.run==0 and .static_checks.skipped_reason=="acs_blocked_external" and .static_checks.run==[]' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: blocked round wrong: $(round_of 0)"

  case_dir rounds-static-checks
  SC_A="$TMP/$PLATFORM-rounds-static-a"; rm -f "$SC_A"
  write_config "$(ac_config "$(ac_entry AC-1 a fixable)" | jq --arg a "printf x >> '$SC_A'; echo Analysed 2 files" --arg b "echo 3 modules cruised" '.complexity_cmd=$a | .arch_rules_cmd=$b')"; commit_case
  state_file="$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  expect_rc 1 ac_only_gate
  mkdir -p "$CASE/src"; printf 'fix\n' >"$CASE/src/fix.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'fix: code change'
  expect_rc 0 ac_only_gate
  printf 'e\n' >"$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-0-attempt-1.jsonl"; git -C "$CASE" add -A; git -C "$CASE" commit -qm evidence-only
  expect_rc 0 run_gate
  jq -e '(.rounds[0].static_checks | {run,reused,failed,skipped_reason})=={run:[],reused:[],failed:[],skipped_reason:"acs_red"} and (.rounds[1].static_checks | {run,reused,failed,skipped_reason})=={run:["complexity","arch-rules"],reused:[],failed:[],skipped_reason:null} and (.rounds[2].static_checks | {run,reused,failed,skipped_reason})=={run:[],reused:["complexity","arch-rules"],failed:[],skipped_reason:null}' "$state_file" >/dev/null || fail "$LABEL: static check counts per round wrong: $(jq -c '[.rounds[].static_checks]' "$state_file")"
  case_dir rounds-static-failure
  write_config "$(default_config | jq '.complexity_cmd="echo Analysed 2 files; echo too complex; exit 3" | .arch_rules_cmd="echo 3 modules cruised"')"; commit_case
  expect_rc 1 ac_only_gate
  jq -e '.rounds[0] | .outcome=="failed" and .acs.failed==[] and (.static_checks | {run,reused,failed,skipped_reason})=={run:["arch-rules"],reused:[],failed:["complexity"],skipped_reason:null}' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: failed static check not recorded in the round: $(round_of 0)"

  case_dir rounds-full-gate-failure
  write_config "$(default_config | jq '.waves["1"].regression_commands[0].command="exit 4"')"; commit_case
  expect_rc 1 run_gate
  jq -e '.ralph_status=="running" and .rounds[0].mode=="full" and .rounds[0].outcome=="failed" and .rounds[0].exit_code==1 and .rounds[0].acs.run==1' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: failed full round wrong: $(round_of 0)"

  case_dir rounds-legacy-state
  write_config "$(default_config)"; commit_case
  head=$(git -C "$CASE" rev-parse HEAD)
  printf '%s\n' "{\"version\":2,\"wave\":\"1\",\"ralph_status\":\"complete\",\"commands\":[{\"index\":0,\"id\":\"AC-1\",\"command\":\"old command\",\"verified_head\":\"$head\",\"status\":\"passed\",\"rc\":0,\"selected\":1}]}" >"$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  expect_rc 0 ac_only_gate
  jq -e '(.rounds|length)==1 and .rounds[0].round==1 and .rounds[0].previously_failed==[]' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: a state file without rounds did not get its first round"

  case_dir rounds-only-for-started-rounds
  write_config "$(default_config)"; commit_case
  expect_rc 0 ac_only_gate
  printf 'dirty\n' >"$CASE/stray.txt"
  expect_fail ac_only_gate
  expect_rc 0 status_gate
  jq -e '(.rounds|length)==1' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: a gate that stopped before step 1 (dirty tree, --status) recorded a round"
}

run_suite_telemetry() {
  GATE="$1"; PLATFORM="$2"
  # --- Telemetry: rounds[] stages/regressions/coderabbit/friction and the gate.round, gate.friction and loop.closed events
  # the gate appends to logs/events.jsonl (log.mjs). FACTORY_LOG_STRICT=1 so a rejected event shows in the output.
  export FACTORY_LOG_STRICT=1
  EV_FILE() { printf '%s' "$CASE/specs/PROJ-1-test/logs/events.jsonl"; }
  ev_ok() { [[ -f "$(EV_FILE)" ]] && jq -s -e "$1" "$(EV_FILE)" >/dev/null; }
  ev_dump() { [[ -f "$(EV_FILE)" ]] && jq -sc "map({type,status,wave,data:(.data | {round,kind,outcome,iterations_used,convergence,red_acs,wait_ms})})" "$(EV_FILE)"; }
  valid_events() { # every line passes the writer's own validation (runner/schemas/events.schema.json mirror)
    node --input-type=module -e '
      import { readFileSync } from "node:fs";
      const { validateEvent } = await import(process.argv[2]); // argv[1] is not log.mjs, so importing it never runs its CLI
      const bad = readFileSync(process.argv[1], "utf8").split("\n").filter(Boolean).flatMap((l) => validateEvent(JSON.parse(l)));
      if (bad.length) { console.error(bad.join("\n")); process.exit(1); }' "$(EV_FILE)" "$ROOT/skills/beerfac_5_implementing/scripts/log.mjs" || fail "$LABEL: invalid events in $(EV_FILE)"
  }
  local state_file fp

  # 1. Outer Ralph red -> green, then the full gate; the gate's own events never invalidate its evidence.
  case_dir telemetry-loops
  write_config "$(ac_config "$(ac_entry AC-1 a fixable)" "$(ac_entry AC-2 b pass)" "$(ac_entry AC-3 c fixable)" | jq '.waves["1"].regression_commands[0].reuse_passed=true')"; commit_case
  state_file="$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  # A finished wave-1 worker transcript of this PROJ for this checkout (factory log collect-usage would match it): the gate
  # never scans transcripts, collect-usage is a manual diagnostic only.
  local transcripts
  transcripts="$CLAUDE_CONFIG_DIR/projects/$(cd "$CASE" && pwd -P | sed 's/[^A-Za-z0-9]/-/g')"
  mkdir -p "$transcripts"; cp -R "$ROOT/scripts/fixtures/log-usage/claude/session-0001" "$transcripts/"
  expect_rc 1 ac_only_gate
  ev_ok 'map(select(.type=="gate.round")) | length==1 and (.[0] | .status=="failed" and .wave==1 and .actor.kind=="script" and (.span_id | startswith("rnd_")) and .refs.round_id==.span_id and .data.round_id==.span_id and .data.wave_id=="PROJ-1-w1" and .data.round==1 and .data.mode=="ac-only" and .data.outcome=="failed" and .data.red_acs==2 and .data.acs.passed==["AC-2"] and .data.acs.failed==["AC-1","AC-3"] and .data.acs.untested==[] and (.duration_ms|type)=="number")' \
    || fail "$LABEL: gate.round of the red round wrong: $(ev_dump)"
  ev_ok 'map(select(.type=="loop.closed")) | length==0' || fail "$LABEL: a red round under the cap closed a loop: $(ev_dump)"
  jq -e '.rounds[0] | .regressions==null and .coderabbit==null and .friction=={auth_pacing_sleep_s:0,rate_limit_retries:0,rate_limit_backoff_s:0,headroom_warnings:[]}
    and (.stages | .acs_s>=0 and (.selection_s|type)=="number" and .prechecks_s==null and .regressions_s==null and .build_s==null)' "$state_file" >/dev/null \
    || fail "$LABEL: --ac-only round telemetry wrong: $(jq -c '.rounds[0]' "$state_file")"
  mkdir -p "$CASE/src"; printf 'fix\n' >"$CASE/src/fix.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'fix: code change'
  expect_rc 0 ac_only_gate
  ev_ok '([.[] | select(.type=="gate.round") | .span_id]) as $rids | map(select(.type=="loop.closed")) | length==1 and (.[0] | .status=="ok" and .wave==1 and (.data | .kind=="outer_ralph" and .outcome=="resolved" and .start_reason=="ac_verification_started" and .end_reason=="all_checks_passed" and .round_ids==$rids[0:2] and .cap==5 and .iterations_used==2 and .convergence==[2,0] and .convergence_shape=="solved" and .entered=={blocking:2,advisory:0} and .resolved.fixed==2 and .cap_hit==false and .first_pass==false and .leftover_items==[]))' \
    || fail "$LABEL: outer_ralph loop not closed as resolved: $(ev_dump)"
  expect_rc 0 run_gate
  jq -e '.rounds[2] | .mode=="full" and .outcome=="passed"
    and (.stages | (.prechecks_s|type)=="number" and (.selection_s|type)=="number" and .acs_s>=0 and .static_checks_s==null and (.regressions_s|type)=="number" and (.smoke_s|type)=="number"
      and .dev_server_ready_s==null and (.registry_s|type)=="number" and (.build_review_s|type)=="number" and (.build_s|type)=="number" and (.coderabbit_s|type)=="number" and .migration_drift_s==null)
    and .regressions.total==1 and .regressions.run==1 and .regressions.reused==0 and .regressions.reused_same_code==[] and .regressions.reused_cross_wave==[] and .regressions.failed==[]
    and ([.regressions.runs[] | {label,status}]==[{label:"broad",status:"passed"}]) and (.regressions.runs[0].duration_seconds|type)=="number"
    and (.coderabbit | .enabled==true and .mode=="full" and (.fallback_reason|test("no findings ledger")) and (.files_in_scope|type)=="number" and (.duration_s|type)=="number" and .raw_findings==0)
    and .static_checks.duration_seconds==null and .static_checks.runs==[]' "$state_file" >/dev/null \
    || fail "$LABEL: full round telemetry wrong: $(jq -c '.rounds[2]' "$state_file")"
  ev_ok '([.[] | select(.type=="gate.round") | .span_id]) as $rids | [.[] | select(.type=="loop.closed")] | length==2 and (.[1].data | .kind=="wave_gate" and .outcome=="first_pass" and .start_reason=="full_wave_gate_started" and .end_reason=="passed_first_round" and .round_ids==[$rids[2]] and .first_pass==true and .cap==0 and .iterations_used==1 and .convergence==[0])' \
    || fail "$LABEL: wave_gate loop not closed as first_pass: $(ev_dump)"
  ev_ok '[.[] | select(.type=="gate.round") | .data.round]==[1,2,3] and ([.[] | select(.type=="gate.round")][2].data | .stages.build_s>=0 and .regressions.total==1 and .coderabbit.enabled==true)' \
    || fail "$LABEL: gate.round events wrong: $(ev_dump)"
  jq -e '.loop_closures=={outer_ralph:2,wave_gate:3}' "$state_file" >/dev/null || fail "$LABEL: loop closures not recorded: $(jq -c '.loop_closures' "$state_file")"
  # The event log the gate just wrote is untracked: no dirty tree, nothing reruns but the uncached build.
  [[ -n "$(git -C "$CASE" status --porcelain --untracked-files=all -- specs/PROJ-1-test/logs)" ]] || fail "$LABEL: the gate wrote no event log"
  expect_rc 0 run_gate
  grep -q 'AC AC-1 command already green for this code' "$GATE_OUT" && grep -q 'broad: reused deterministic regression (same code' "$GATE_OUT" || fail "$LABEL: the gate's own uncommitted events invalidated its evidence"
  # Committed with the rest of the evidence, the log changes neither the code fingerprint nor the reuse.
  git -C "$CASE" add -A; git -C "$CASE" commit -qm 'evidence incl. event log'
  expect_rc 0 run_gate
  grep -q 'AC AC-1 command already green for this code' "$GATE_OUT" || fail "$LABEL: the committed event log invalidated the AC evidence"
  fp=$(jq -r '.rounds[2].code_fp' "$state_file")
  jq -e --arg fp "$fp" '(.rounds | length)==5 and all(.rounds[2:][]; .code_fp==$fp and .outcome=="passed") and .rounds[4].acs.reused==3 and .rounds[4].acs.run==0
    and .rounds[4].regressions.reused_same_code==["broad"] and .rounds[4].regressions.run==0 and .rounds[4].regressions.reused==1' "$state_file" >/dev/null \
    || fail "$LABEL: the event log changed the fingerprint or the reuse: $(jq -c '[.rounds[] | {round,code_fp,acs:.acs.reused,reg:.regressions.reused_same_code}]' "$state_file")"
  ev_ok '[.[] | select(.type=="loop.closed" and .data.kind=="wave_gate") | .data.outcome]==["first_pass","first_pass","first_pass"] and ([.[] | select(.type=="loop.closed" and .data.kind=="outer_ralph")] | length)==1' \
    || fail "$LABEL: later full rounds closed the wrong loops: $(ev_dump)"
  ev_ok 'map(select(.type=="worker.usage")) | length==0' \
    || fail "$LABEL: the gate scanned the agent transcripts (worker.usage): $(jq -sc 'map(.type) | unique' "$(EV_FILE)")"
  valid_events

  # 2. Outer Ralph cap: the fifth red --ac-only round closes the loop as escalated with the red ACs as leftovers.
  case_dir telemetry-escalated
  write_config "$(ac_config "$(ac_entry AC-1 a exit2)" "$(ac_entry AC-2 b pass)")"; commit_case
  for n in 1 2 3 4; do expect_rc 1 ac_only_gate; done
  ev_ok 'map(select(.type=="loop.closed")) | length==0' || fail "$LABEL: the loop closed before its cap: $(ev_dump)"
  expect_rc 1 ac_only_gate
  ev_ok 'map(select(.type=="loop.closed")) | length==1 and (.[0] | .status=="failed" and (.data | .kind=="outer_ralph" and .outcome=="escalated" and .start_reason=="ac_verification_started" and .end_reason=="outer_ralph_cap_reached" and (.round_ids | length)==5 and .cap==5 and .iterations_used==5 and .cap_hit==true
    and .convergence==[1,1,1,1,1] and .convergence_shape=="stagnation" and .escalated==1 and .resolved.fixed==0 and ([.leftover_items[] | {bucket,id}]==[{bucket:"escalated",id:"AC-1"}])))' \
    || fail "$LABEL: cap exhaustion not closed as escalated: $(ev_dump)"
  expect_rc 1 ac_only_gate
  ev_ok 'map(select(.type=="loop.closed")) | length==1' || fail "$LABEL: the round after an escalation closed another loop"
  valid_events

  # 3. blocked_external stops both loops; the waiting AC is the leftover.
  case_dir telemetry-blocked
  mkdir -p "$CASE/tests"; printf '// retained\n' >"$CASE/tests/a.ts"
  write_config "$(ac_config "$(ac_entry AC-1 a pass | jq -c '.external_dependency={reason:"sign-off",decided_by:"po",decided_at:"2026-09-08T10:00:00Z",check_command:"exit 76"}')")"; commit_case
  expect_rc 76 ac_only_gate
  expect_rc 76 run_gate
  ev_ok 'map(select(.type=="loop.closed")) | length==2 and all(.[]; .status=="blocked" and .data.outcome=="blocked_external" and .data.end_reason=="blocked_external_prerequisite" and (.data.round_ids | length)==1 and .data.iterations_used==1 and .data.convergence==[1]
    and .data.blocked_external==1 and ([.data.leftover_items[] | {bucket,id}]==[{bucket:"blocked_external",id:"AC-1"}])) and ([.[].data.kind]==["outer_ralph","wave_gate"])' \
    || fail "$LABEL: blocked_external did not stop both loops: $(ev_dump)"
  ev_ok 'map(select(.type=="gate.round")) | length==2 and all(.[]; .status=="blocked" and .data.outcome=="blocked_external")' || fail "$LABEL: blocked gate.round wrong: $(ev_dump)"
  valid_events

  # 4. Friction: auth pacing, a provider rate limit retry and a timeout-headroom warning, in the round and as events. The
  #    auth-consuming commands get the PROJ for the lock helper's own lock-wait telemetry.
  case_dir telemetry-friction
  RETRY_FILE="$TMP/$PLATFORM-telemetry-retry"; rm -f "$RETRY_FILE"; LOCK_ENV_LOG="$TMP/$PLATFORM-telemetry-lock-env"; rm -f "$LOCK_ENV_LOG"; export RETRY_FILE LOCK_ENV_LOG
  printf '%s\n' '#!/usr/bin/env bash' 'shift 2; printf "%s/%s/%s/%s\n" "${FACTORY_PROJ:-}" "${FACTORY_THEME:-}" "${WAVE:-}" "${FACTORY_GATE_ROUND_ID:-}" >>"$LOCK_ENV_LOG"; exec "$@"' >"$CASE/scripts/worktree.sh"
  write_config "$(default_config | jq '.rate_limit_backoff_seconds=0 | .auth_budget={preflight_cmd:"true",exhausted_exit_code:75} | .waves["1"].auth_pacing_seconds=1
    | .waves["1"].ac_commands=[
      {id:"AC-1",task:"T-1",command:"if [[ ! -f \"$RETRY_FILE\" ]]; then touch \"$RETRY_FILE\"; printf over_request_rate_limit; exit 1; fi; printf \"Running 1 test\\n1 passed\\n\"",test_files:["tests/a.ts"],auth_consuming:false},
      {id:"AC-2",task:"T-2",command:"printf \"Running 1 test\\n1 passed\\n\"",test_files:["tests/b.ts"],auth_consuming:true},
      {id:"AC-3",task:"T-3",command:"printf \"Running 1 test\\n1 passed\\n\" # second",test_files:["tests/c.ts"],auth_consuming:true},
      {id:"AC-4",task:"T-4",command:"sleep 4; printf \"Running 1 test\\n1 passed\\n\"",test_files:["tests/d.ts"],auth_consuming:false}]')"; commit_case
  expect_rc 0 ac_only_gate
  jq -e '.rounds[0].friction | .auth_pacing_sleep_s>=1 and .rate_limit_retries==1 and .rate_limit_backoff_s==0 and (.headroom_warnings | length==1 and .[0].label=="AC AC-4" and .[0].timeout_s==5 and .[0].pct>=80)' \
    "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: round friction wrong: $(jq -c '.rounds[0].friction' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json")"
  ev_ok '([.[] | select(.type=="gate.round")][0].span_id) as $rid | [.[] | select(.type=="gate.friction")] | (map(.data.kind) | sort)==["auth_pacing","rate_limit","timeout_headroom"]
    and all(.[]; .parent_span_id==$rid and .refs.round_id==$rid and .data.round_id==$rid and .data.round==1)
    and (map(select(.data.kind=="auth_pacing"))[0].data.wait_ms>=1000) and (map(select(.data.kind=="rate_limit"))[0].data | .retries==1 and .wait_ms==0)
    and (map(select(.data.kind=="timeout_headroom"))[0].data | .label=="AC AC-4" and .pct>=80)' || fail "$LABEL: gate.friction events wrong: $(ev_dump)"
  local friction_rid
  friction_rid=$(jq -r '.rounds[0].round_id' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json")
  [[ "$(sort -u "$LOCK_ENV_LOG")" == "1/test/1/${friction_rid}" ]] || fail "$LABEL: the lock helper did not get FACTORY_PROJ/FACTORY_THEME/WAVE/FACTORY_GATE_ROUND_ID: $(cat "$LOCK_ENV_LOG" 2>/dev/null)"
  valid_events
  unset RETRY_FILE LOCK_ENV_LOG

  # 5. Telemetry never decides: an unwritable log or FACTORY_LOG=off keeps exit codes and the round record.
  unset FACTORY_LOG_STRICT
  case_dir telemetry-unwritable
  write_config "$(ac_config "$(ac_entry AC-1 a exit2)")"; commit_case
  mkdir -p "$CASE/specs/PROJ-1-test/logs"; ln -s "$TMP/$PLATFORM-telemetry-nowhere" "$(EV_FILE)"
  expect_rc 1 ac_only_gate
  [[ ! -e "$TMP/$PLATFORM-telemetry-nowhere" ]] && jq -e '(.rounds|length)==1 and .rounds[0].outcome=="failed"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null \
    || fail "$LABEL: an unwritable event log changed the round"
  grep -q 'event not recorded' "$GATE_OUT" || fail "$LABEL: a lost event must warn"
  FACTORY_LOG_STRICT=1 expect_rc 1 ac_only_gate
  rm -f "$(EV_FILE)"
  FACTORY_LOG=off expect_rc 1 ac_only_gate
  [[ ! -e "$(EV_FILE)" ]] && jq -e '(.rounds|length)==3' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: FACTORY_LOG=off wrote events or lost a round"

  # 6. The migration drift check gets the PROJ (for its own check.completed event) and is timed as its own stage.
  case_dir telemetry-migration-drift
  DRIFT_ARGS="$TMP/$PLATFORM-telemetry-drift-args"; rm -f "$DRIFT_ARGS"; export DRIFT_ARGS
  mkdir -p "$CASE/supabase/migrations"; printf -- '-- m\n' >"$CASE/supabase/migrations/0001.sql"
  printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" "$*" >>"$DRIFT_ARGS"' >"$CASE/scripts/migration-drift-check.sh"; chmod +x "$CASE/scripts/migration-drift-check.sh"
  write_config "$(ac_config "$(ac_entry AC-1 a pass)")"; commit_case
  expect_rc 0 ac_only_gate
  [[ "$(cat "$DRIFT_ARGS")" == "1 test" ]] || fail "$LABEL: migration drift check did not get <proj-x> <theme>: $(cat "$DRIFT_ARGS" 2>/dev/null)"
  jq -e '.rounds[0].stages | (.migration_drift_s|type)=="number" and (.selection_s|type)=="number"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null \
    || fail "$LABEL: migration drift stage not timed: $(jq -c '.rounds[0].stages' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json")"
  unset DRIFT_ARGS

  # 7. Early Pre-check failure records a round + gate.round with all configured ACs under acs.untested;
  #    duplicate live Ralph PID exits 1 without mutating ralph-wave-1.json or recording a round.
  export FACTORY_LOG_STRICT=1
  case_dir telemetry-early-precheck-and-pid-guard
  write_config "$(ac_config "$(ac_entry AC-1 a pass)" "$(ac_entry AC-2 b pass)")"
  cp "$ROOT/skills/beerfac_6_qa/scripts/"{findings,findings-store,projects-root}.mjs "$CASE/scripts/"
  commit_case
  state_file="$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  printf '%s\n' '{"source":"review","severity":"high","summary":"precheck blocker","file":"src/old.ts"}' | (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" findings add 1 test) >/dev/null
  expect_rc 1 run_gate
  [[ ! -e "$CASE_LOG" ]] || fail "$LABEL: AC ran despite Pre-check failure"
  jq -e '(.rounds | length)==1 and (.rounds[0] | (.round_id | startswith("rnd_")) and .wave_id=="PROJ-1-w1" and .mode=="full" and .outcome=="failed" and .exit_code==1 and .acs.passed==[] and .acs.failed==[] and .acs.untested==["AC-1","AC-2"] and (.stages.prechecks_s|type)=="number")' "$state_file" >/dev/null \
    || fail "$LABEL: early Pre-check failure did not record round with untested ACs: $(jq -c '.rounds' "$state_file" 2>/dev/null)"
  ev_ok 'map(select(.type=="gate.round")) | length==1 and (.[0] | .status=="failed" and (.span_id | startswith("rnd_")) and .refs.round_id==.span_id and .data.round_id==.span_id and .data.wave_id=="PROJ-1-w1" and .data.acs.passed==[] and .data.acs.untested==["AC-1","AC-2"])' \
    || fail "$LABEL: early Pre-check gate.round wrong: $(ev_dump)"
  # Live Ralph PID: duplicate invocation fails without mutating the existing round list.
  printf '%s\n' "$$" >"$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.pid"
  printf '%s\n' "$(date +%s)" >"$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.heartbeat"
  expect_rc 1 ac_only_gate
  grep -q 'Ralph already running' "$GATE_OUT" || fail "$LABEL: duplicate Ralph PID not rejected"
  jq -e '(.rounds | length)==1' "$state_file" >/dev/null || fail "$LABEL: duplicate Ralph invocation mutated ralph-wave-1.json"
  ev_ok 'map(select(.type=="gate.round")) | length==1' || fail "$LABEL: duplicate Ralph invocation emitted a gate.round"
  rm -f "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.pid"
  valid_events
  unset FACTORY_LOG_STRICT
}

run_suite_order_defer() {
  GATE="$1"; PLATFORM="$2"

  # --- Fail-first order: red ACs first, then ACs without a record, then green ones; never a different verdict ----------
  fix_commit() { mkdir -p "$CASE/src"; printf 'fix\n' >"$CASE/src/fix.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'fix: code change'; }
  order_of() { jq -c ".rounds[$1].order" "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"; }

  case_dir order-red-first
  write_config "$(ac_config "$(ac_entry AC-1 a pass)" "$(ac_entry AC-2 b fixable)" "$(ac_entry AC-3 c pass)")"; commit_case
  state_file="$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == abc && "$(order_of 0)" == '["AC-1","AC-2","AC-3"]' ]] || fail "$LABEL: a first round without history must keep plan order: $(cat "$CASE_LOG") $(order_of 0)"
  ! grep -q 'fail-first order' "$GATE_OUT" || fail "$LABEL: plan order announced as fail-first"
  fix_commit
  expect_rc 0 ac_only_gate
  [[ $(cat "$CASE_LOG") == abcbac ]] || fail "$LABEL: the previously red AC did not run first (and every AC after it): $(cat "$CASE_LOG")"
  [[ "$(order_of 1)" == '["AC-2","AC-1","AC-3"]' ]] || fail "$LABEL: round order not recorded: $(order_of 1)"
  grep -q 'fail-first order: AC-2, AC-1, AC-3 (red in an earlier round: AC-2)' "$GATE_OUT" || fail "$LABEL: the changed order was not announced"
  jq -e '.rounds[1].previously_failed==["AC-2"] and .ralph_status=="complete" and all(.commands[]; .status=="passed") and ([.commands[] | {id,index}] | sort_by(.index) == [{id:"AC-1",index:0},{id:"AC-2",index:1},{id:"AC-3",index:2}])' "$state_file" >/dev/null || fail "$LABEL: record indexes must stay the plan positions"
  [[ -f "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-ac-2-attempt-2.log" && -f "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-ac-1-attempt-2.log" && -f "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1-ac-3-attempt-2.log" ]] || fail "$LABEL: log names changed with the order"
  [[ "$(jq -r '[.commands[] | select(.id=="AC-2") | .log] | .[0]' "$state_file")" == *ralph-wave-1-ac-2-attempt-2.log ]] || fail "$LABEL: AC-2 evidence points at another log"

  # The verdict is the same either way: a still-red AC stays red, every other AC still runs.
  case_dir order-verdict-unchanged
  write_config "$(ac_config "$(ac_entry AC-1 a pass)" "$(ac_entry AC-2 b exit2)" "$(ac_entry AC-3 c pass)")"; commit_case
  expect_rc 1 ac_only_gate
  mkdir -p "$CASE/src"; printf 'unrelated\n' >"$CASE/src/other.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'unrelated code change'
  expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == abcbac ]] || fail "$LABEL: a still-red AC changed which ACs ran: $(cat "$CASE_LOG")"
  jq -e '([.commands | sort_by(.index)[] | .status] == ["passed","failed","passed"]) and .rounds[1].acs.failed==["AC-2"] and .ralph_status=="failed"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: ordering changed a verdict"

  # Three groups: red (AC-2), no record (AC-3, added later), green (AC-1).
  case_dir order-three-groups
  write_config "$(ac_config "$(ac_entry AC-1 a pass)" "$(ac_entry AC-2 b fixable)")"; commit_case
  expect_rc 1 ac_only_gate
  write_config "$(ac_config "$(ac_entry AC-1 a pass)" "$(ac_entry AC-2 b fixable)" "$(ac_entry AC-3 c pass)")"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'config: third AC'
  expect_rc 1 ac_only_gate
  [[ "$(order_of 1)" == '["AC-2","AC-3","AC-1"]' ]] || fail "$LABEL: expected red, then no record, then green: $(order_of 1)"
  [[ $(cat "$CASE_LOG") == abbca ]] || fail "$LABEL: ran $(cat "$CASE_LOG")"

  # Records are matched on id AND command: a reordered or edited config can not take over another AC's history.
  case_dir order-reordered-config
  write_config "$(ac_config "$(ac_entry AC-1 a fixable)" "$(ac_entry AC-2 b pass)")"; commit_case
  expect_rc 1 ac_only_gate
  write_config "$(ac_config "$(ac_entry AC-2 b pass)" "$(ac_entry AC-1 a fixable)")"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'config: reordered'
  expect_rc 1 ac_only_gate
  [[ "$(order_of 1)" == '["AC-1","AC-2"]' ]] || fail "$LABEL: a swapped config took the failure over by index: $(order_of 1)"
  case_dir order-edited-config
  write_config "$(ac_config "$(ac_entry AC-1 a fixable)" "$(ac_entry AC-2 b pass)")"; commit_case
  expect_rc 1 ac_only_gate
  write_config "$(ac_config "$(ac_entry AC-2 b pass)" "$(ac_entry AC-1 a fixable | jq -c '.command += "; true"')")"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'config: reordered and edited'
  expect_rc 1 ac_only_gate
  [[ "$(order_of 1)" == '["AC-1","AC-2"]' && "$(jq -c '.rounds[1].previously_failed' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json")" == '[]' ]] || fail "$LABEL: an edited AC kept its old failure history: $(order_of 1)"

  # Unreadable history: warning, no guessing, nothing runs on top of broken evidence.
  case_dir order-unreadable-history
  write_config "$(ac_config "$(ac_entry AC-1 a pass)" "$(ac_entry AC-2 b pass)")"; commit_case
  printf '{ this is not json\n' >"$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  expect_fail ac_only_gate
  grep -q 'AC records in .* are unreadable' "$GATE_OUT" || fail "$LABEL: unreadable history was silent"
  [[ ! -e "$CASE_LOG" ]] || fail "$LABEL: an AC ran on top of unreadable evidence"

  # --- Opt-in deferral after a red AC (ac_only_defer_after_red, default off) ----------------------------------------------
  defer_config() { ac_config "$(ac_entry AC-1 a "${1:-fixable}")" "$(ac_entry AC-2 b pass)" "$(ac_entry AC-3 c pass)" | jq --argjson d "$2" 'if $d == null then . else .ac_only_defer_after_red=$d end'; }
  other_commit() { mkdir -p "$CASE/src"; printf '%s\n' "$1" >"$CASE/src/other-$1.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm "unrelated code change $1"; }

  # A deferred AC is not a pass, not reusable, not counted anywhere, and never lets the round succeed; the pass that clears the
  # red AC runs the rest in the same invocation; the full gate never defers.
  case_dir defer-sequence
  SC_A="$TMP/$PLATFORM-defer-static-a"; rm -f "$SC_A"
  write_config "$(defer_config fixable true | jq --arg a "printf x >> '$SC_A'; echo Analysed 2 files" '.complexity_cmd=$a')"; commit_case
  state_file="$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == abc ]] || fail "$LABEL: round 1 must never defer: $(cat "$CASE_LOG")"
  jq -e '([.commands | sort_by(.index)[] | .status]==["failed","passed","passed"]) and .rounds[0].acs.deferred==[]' "$state_file" >/dev/null || fail "$LABEL: round 1 deferred something"
  ! grep -q 'deferred' "$GATE_OUT" || fail "$LABEL: round 1 mentioned deferral"
  other_commit 1
  expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == abca ]] || fail "$LABEL: round 2 should run only the red AC again: $(cat "$CASE_LOG")"
  jq -e '([.commands | sort_by(.index)[] | .status]==["failed","deferred","deferred"]) and .ralph_status=="failed" and ([.commands[] | select(.status=="deferred") | .rc, .selected, .log] | unique == [-1,0,""])' "$state_file" >/dev/null || fail "$LABEL: deferred records wrong: $(jq -c '[.commands[] | {id,status,rc,selected,log}]' "$state_file")"
  [[ $(grep -c 'deferred, NOT run' "$GATE_OUT") -ge 3 ]] || fail "$LABEL: deferral not announced per AC and in the summary"
  grep -q '^✗ Round failed: AC-1 (log .*) \[deferred, NOT run: AC-2, AC-3\]$' "$GATE_OUT" || fail "$LABEL: summary lacks the deferred ACs: $(grep '^✗ Round failed' "$GATE_OUT")"
  jq -e '.rounds[1] | .outcome=="failed" and .exit_code==1 and .previously_failed==["AC-1"] and .acs.failed==["AC-1"] and .acs.deferred==["AC-2","AC-3"] and .acs.run==1 and .acs.reused==0 and ([.acs.runs[].id]==["AC-1"]) and .static_checks.skipped_reason=="acs_red"' "$state_file" >/dev/null || fail "$LABEL: round 2 record wrong: $(round_of 1)"
  [[ ! -e "$SC_A" ]] || fail "$LABEL: a static check ran in a deferral round"
  # A deferred record never satisfies the cache: with nothing changed the next round defers again, it does not "reuse" a pass.
  expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == abcaa ]] || fail "$LABEL: round 3 ran or reused a deferred AC: $(cat "$CASE_LOG")"
  jq -e '([.commands | sort_by(.index)[] | .status]==["failed","deferred","deferred"]) and .rounds[2].acs.reused==0 and .rounds[2].acs.deferred==["AC-2","AC-3"]' "$state_file" >/dev/null || fail "$LABEL: round 3 treated a deferred AC as a pass"
  # The full gate never defers: with the red AC still red it fails fast on it and records no deferral of its own.
  expect_rc 1 run_gate
  jq -e '.rounds[3].mode=="full" and .rounds[3].acs.deferred==[] and .rounds[3].outcome=="failed"' "$state_file" >/dev/null || fail "$LABEL: the full gate deferred: $(round_of 3)"
  # Fix the red AC: it runs first and is green, so the remaining ACs run in the same invocation.
  fix_commit
  expect_rc 0 ac_only_gate
  [[ $(cat "$CASE_LOG") == abcaaaabc ]] || fail "$LABEL: the clearing pass did not run every AC: $(cat "$CASE_LOG")"
  jq -e '.ralph_status=="complete" and all(.commands[]; .status=="passed") and .rounds[-1].acs.deferred==[] and .rounds[-1].acs.run==3 and .rounds[-1].outcome=="passed"' "$state_file" >/dev/null || fail "$LABEL: clearing round wrong: $(round_of 4)"
  [[ $(cnt "$SC_A") -eq 1 ]] || fail "$LABEL: static checks did not run once the ACs were green"

  # The full gate runs an AC that an earlier round deferred.
  case_dir defer-full-gate-runs-deferred
  write_config "$(defer_config fixable true)"; commit_case
  state_file="$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  expect_rc 1 ac_only_gate; other_commit 1; expect_rc 1 ac_only_gate
  jq -e '.commands | sort_by(.index) | .[1].status=="deferred"' "$state_file" >/dev/null || fail "$LABEL: setup did not defer AC-2"
  fix_commit
  expect_rc 0 run_gate
  [[ $(cat "$CASE_LOG") == abcaabc ]] || fail "$LABEL: the full gate skipped a deferred AC: $(cat "$CASE_LOG")"
  jq -e 'all(.commands[]; .status=="passed" and .reused==false) and .rounds[-1].mode=="full" and .rounds[-1].acs.run==3' "$state_file" >/dev/null || fail "$LABEL: deferred ACs were not executed by the full gate"
  grep -q 'Gate PASSED' "$GATE_OUT" || fail "$LABEL: gate did not pass"

  # Cached passes are still taken for free, never deferred (no code change between the rounds).
  case_dir defer-cached-passes
  write_config "$(defer_config fixable true)"; commit_case
  expect_rc 1 ac_only_gate
  printf 'e\n' >"$CASE/specs/PROJ-1-test/5_progress/coderabbit-wave-0-attempt-1.jsonl"; git -C "$CASE" add -A; git -C "$CASE" commit -qm evidence-only
  expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == abca ]] || fail "$LABEL: the cached ACs ran again or were skipped wrongly: $(cat "$CASE_LOG")"
  jq -e '([.commands | sort_by(.index)[] | .status]==["failed","passed","passed"]) and .rounds[1].acs.reused==2 and .rounds[1].acs.deferred==[]' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: cached passes were deferred instead of reused: $(round_of 1)"

  # Another previously red AC still runs (failures stay bundled); only the not-previously-red ACs are deferred.
  case_dir defer-keeps-bundling
  write_config "$(ac_config "$(ac_entry AC-1 a exit2)" "$(ac_entry AC-2 b pass)" "$(ac_entry AC-3 c exit3)" "$(ac_entry AC-4 d pass)" | jq '.ac_only_defer_after_red=true')"; commit_case
  expect_rc 1 ac_only_gate
  other_commit 1; expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == abcdac ]] || fail "$LABEL: the second previously red AC did not run: $(cat "$CASE_LOG")"
  jq -e '([.commands | sort_by(.index)[] | .status]==["failed","deferred","failed","deferred"]) and .rounds[1].order==["AC-1","AC-3","AC-2","AC-4"]' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: bundling or order wrong: $(round_of 1)"

  # Off by default: absent and false behave exactly like before (every AC runs in a rerun).
  for variant in absent false; do
    case_dir "defer-off-$variant"
    [[ "$variant" == absent ]] && write_config "$(defer_config exit2 null)" || write_config "$(defer_config exit2 false)"
    commit_case; expect_rc 1 ac_only_gate; other_commit 1; expect_rc 1 ac_only_gate
    [[ $(cat "$CASE_LOG") == abcabc ]] || fail "$LABEL: without the opt-in a rerun must run every AC: $(cat "$CASE_LOG")"
    jq -e 'all(.commands[]; .status!="deferred") and .rounds[1].acs.deferred==[] and .rounds[1].acs.run==3' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >/dev/null || fail "$LABEL: deferral happened while off"
    ! grep -q 'deferred' "$GATE_OUT" || fail "$LABEL: deferral mentioned while off"
  done

  # An edited failed AC has no history (id + command): nothing is deferred, everything runs.
  case_dir defer-unmatched-history
  write_config "$(defer_config exit2 true)"; commit_case
  expect_rc 1 ac_only_gate
  jq '(.commands[] | select(.id=="AC-1") | .command) = "something else"' "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json" >"$CASE/r.tmp" && mv "$CASE/r.tmp" "$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"
  other_commit 1; expect_rc 1 ac_only_gate
  [[ $(cat "$CASE_LOG") == abcabc ]] || fail "$LABEL: an AC without a readable failed record caused a deferral: $(cat "$CASE_LOG")"
  # Corrupt evidence: nothing is deferred and nothing runs on top of it.
  printf '{ not json\n' >"$CASE/specs/PROJ-1-test/5_progress/ralph-wave-1.json"; : >"$CASE_LOG"
  expect_fail ac_only_gate
  [[ ! -s "$CASE_LOG" ]] && ! grep -q 'deferred, NOT run' "$GATE_OUT" || fail "$LABEL: corrupt history deferred or ran ACs"

  # Config shape: only a boolean is accepted.
  case_dir defer-invalid-config
  write_config "$(defer_config pass '"yes"')"; commit_case
  expect_rc 64 ac_only_gate; expect_rc 64 run_gate
  grep -q 'ac_only_defer_after_red must be a boolean' "$GATE_OUT" || fail "$LABEL: invalid value gave no config error"
  [[ ! -e "$CASE_LOG" ]] || fail "$LABEL: an AC ran despite the config error"
}

run_suite() {
  run_suite_core1 "$1" "$2"
  [[ "${SC_RESOURCE_ONLY:-0}" != 1 ]] || return 0
  run_suite_core2a "$1" "$2"
  run_suite_core2b "$1" "$2"
  run_suite_coderabbit "$1" "$2"
  run_suite_reuse_browser "$1" "$2"
  run_suite_static_timings "$1" "$2"
  run_suite_fp "$1" "$2"
  run_suite_rounds "$1" "$2"
  run_suite_order_defer "$1" "$2"
  run_suite_telemetry "$1" "$2"
}

# CodeRabbit review range on retries: first attempt = full wave; a retry after a COMPLETED, ingested review = fix diff only;
# anything doubtful = full wave with a loud reason; the verdict always comes from the cumulative ledger.
review_range_init() {
  GATE="$1"; PLATFORM="$2"
  printf '%s\n' '{"type":"review_context","workingDirectory":"/x"}' '{"type":"status","message":"reviewing"}' >"$TMP/range-ok.jsonl"
  printf '%s\n' '{"type":"review_context","workingDirectory":"/x"}' '{"type":"finding","severity":"major","fileName":"src/a.ts","codegenInstructions":"blocking defect from the first review"}' >"$TMP/range-blocking.jsonl"
  printf '%s\n' '{"type":"error","message":"not authenticated"}' >"$TMP/range-unauth.jsonl"
  : >"$TMP/range-empty.jsonl"
  unset CR_FIXTURE CR_RC CR_SLEEP CR_INJECT CR_CALL_LOG
  range_case() { # <name> [jq filter for the config]
    case_dir "$1"; P="$CASE/specs/PROJ-1-test/5_progress"
    write_config "$(default_config | jq "${2:-.}")"
    cp "$ROOT/skills/beerfac_6_qa/scripts/"{findings,findings-store,projects-root}.mjs "$CASE/scripts/"
    printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" "$*" >>"$CR_ARGS_LOG"' \
      '[[ -z "${CR_INJECT:-}" ]] || printf "%s\n" "$CR_INJECT" | node scripts/findings.mjs add 1 test --wave 1 >/dev/null' \
      '[[ -z "${CR_SLEEP:-}" ]] || sleep "$CR_SLEEP"' '[[ -z "${CR_FIXTURE:-}" ]] || command cat "$CR_FIXTURE"' 'exit "${CR_RC:-0}"' >"$CASE/bin/coderabbit"
    commit_case; WB=$(git -C "$CASE" rev-parse HEAD)
    mkdir -p "$CASE/src"; printf 'a\n' >"$CASE/src/a.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'wave work'
    CR_ARGS_LOG="$TMP/$PLATFORM-$1-args"; : >"$CR_ARGS_LOG"; export CR_ARGS_LOG CR_FIXTURE="$TMP/range-ok.jsonl"
  }
  head_sha() { git -C "$CASE" rev-parse HEAD; }
  fix_commit() { printf '%s\n' "$1" >"$CASE/src/$1.ts"; git -C "$CASE" add -A; git -C "$CASE" commit -qm "fix $1"; }
  calls() { wc -l <"$CR_ARGS_LOG" | tr -d ' '; }
  last_base() { tail -1 "$CR_ARGS_LOG" | awk '{print $NF}'; }
  recorded() { jq -r '.reviewed_head' "$P/coderabbit-wave-1-reviewed.json"; }
  assert_full() { # <expected calls> : the last review used WAVE_BASE
    [[ "$(calls)" -eq "$1" && "$(last_base)" == "$WB" ]] || fail "$LABEL: expected a full-wave review from the wave base (calls=$(calls), base=$(last_base))"
  }
}

review_range_suite() {
  review_range_suite_part1 "$1" "$2"
  review_range_suite_part2 "$1" "$2"
}

review_range_suite_part1() {
  review_range_init "$1" "$2"

  # (a) first attempt = full wave, recorded, stated in the output and in the PASSED block
  range_case range-first-full
  h1=$(head_sha); expect_rc 0 run_gate
  assert_full 1
  grep -q 'CodeRabbit range: FULL WAVE' "$GATE_OUT" || fail "$LABEL: range not stated in the gate output"
  grep -Fq -- "range reviewed: full wave ${WB:0:12}..${h1:0:12} [full]" "$P/PROJ-1-progress.md" || fail "$LABEL: PASSED block does not state the full wave range"
  [[ "$(recorded)" == "$h1" ]] || fail "$LABEL: reviewed commit not recorded"
  jq -e '.completed==true and .mode=="full" and .wave==1 and (.scope_fingerprint|length>0)' "$P/coderabbit-wave-1-reviewed.json" >/dev/null || fail "$LABEL: record incomplete"

  # (b) retry after a completed review = fix diff only; the record advances
  fix_commit one; h2=$(head_sha); expect_rc 0 run_gate
  [[ "$(calls)" -eq 2 && "$(last_base)" == "$h1" ]] || fail "$LABEL: retry did not review only the fix diff (calls=$(calls), base=$(last_base))"
  grep -q 'CodeRabbit range: FIX DIFF' "$GATE_OUT" || fail "$LABEL: fix-diff range not stated in the gate output"
  grep -Fq -- "range reviewed: fix diff ${h1:0:12}..${h2:0:12} [fix]" "$P/PROJ-1-progress.md" || fail "$LABEL: PASSED block does not state the fix diff range"
  [[ "$(recorded)" == "$h2" ]] || fail "$LABEL: record did not advance to the reviewed fix commit"
  # an evidence-only retry has an empty fix diff: full review, never "nothing to review"
  git -C "$CASE" add -A; git -C "$CASE" commit -qm 'gate evidence'; expect_rc 0 run_gate
  assert_full 3
  grep -q 'FULL WAVE .*the fix diff would be empty' "$GATE_OUT" || fail "$LABEL: empty fix diff not stated"
  [[ "$(recorded)" == "$(head_sha)" ]] || fail "$LABEL: record did not advance after the full review"
  h2=$(head_sha)
  fix_commit two; expect_rc 0 run_gate
  [[ "$(calls)" -eq 4 && "$(last_base)" == "$h2" ]] || fail "$LABEL: next retry did not continue from the last reviewed commit"

  # (c) a review that did not complete never counts as reviewed -> the retry reviews the full wave
  for variant in exit-1 timeout unauthenticated ingest-fails; do
    range_case "range-incomplete-$variant"
    first_ok=false
    case "$variant" in
      exit-1) CR_RC=1; export CR_RC ;;
      timeout) CR_SLEEP=3; export CR_SLEEP; write_config "$(default_config | jq '.timeouts.coderabbit_seconds=1')"; git -C "$CASE" add -A; git -C "$CASE" commit -qm cfg; WB=$(git -C "$CASE" rev-parse HEAD); git -C "$CASE" tag -f wave-1-start-PROJ-1 >/dev/null ;;
      unauthenticated) CR_FIXTURE="$TMP/range-unauth.jsonl" ;;
      ingest-fails) CR_FIXTURE="$TMP/range-blocking.jsonl"; printf '%s\n' 'if (process.argv[2]==="list") console.log("{\"findings\":[]}"); else process.exit(1);' >"$CASE/scripts/findings.mjs"; git -C "$CASE" add -A; git -C "$CASE" commit -qm stub ;;
    esac
    expect_fail run_gate
    [[ ! -e "$P/coderabbit-wave-1-reviewed.json" ]] || fail "$LABEL: an incomplete review was recorded as reviewed"
    unset CR_RC CR_SLEEP; CR_FIXTURE="$TMP/range-ok.jsonl"
    fix_commit retry; expect_rc 0 run_gate
    assert_full 2
    grep -q 'CodeRabbit range: FULL WAVE (first completed review' "$GATE_OUT" || fail "$LABEL: retry after an incomplete review not stated as full"
  done
  # a review without any output is not evidence of a completed review either
  range_case range-incomplete-no-output; CR_FIXTURE="$TMP/range-empty.jsonl"
  expect_rc 0 run_gate; [[ ! -e "$P/coderabbit-wave-1-reviewed.json" ]] || fail "$LABEL: output-less review was recorded"
  grep -q 'produced no output' "$GATE_OUT" || fail "$LABEL: output-less review not flagged"
  CR_FIXTURE="$TMP/range-ok.jsonl"; fix_commit retry; expect_rc 0 run_gate; assert_full 2
  unset CR_ARGS_LOG CR_FIXTURE
}

review_range_suite_part2() {
  review_range_init "$1" "$2"

  # (d) rewritten history: the last reviewed commit is no ancestor of HEAD -> full review, loud reason
  range_case range-rewritten-history
  expect_rc 0 run_gate; old=$(recorded)
  printf 'amended\n' >"$CASE/src/a.ts"; git -C "$CASE" add src; git -C "$CASE" commit -q --amend -m amended
  [[ "$(head_sha)" != "$old" ]] || fail "$LABEL: fixture did not rewrite history"
  expect_rc 0 run_gate
  assert_full 2
  grep -q 'FULL WAVE .*not an ancestor of HEAD (history rewritten)' "$GATE_OUT" || fail "$LABEL: rewritten history not stated"

  # (e) changed gate config / .coderabbit.yaml / wave base -> full review
  range_case range-config-changed
  expect_rc 0 run_gate
  write_config "$(default_config | jq '.timeouts.build_seconds=6')"; fix_commit cfg; expect_rc 0 run_gate
  assert_full 2; grep -q 'FULL WAVE .*config.* changed' "$GATE_OUT" || fail "$LABEL: changed config not stated"
  range_case range-yaml-changed
  expect_rc 0 run_gate
  printf 'reviews:\n  profile: chill\n' >"$CASE/.coderabbit.yaml"; fix_commit yaml; expect_rc 0 run_gate
  assert_full 2; grep -q 'FULL WAVE .*changed since the last review' "$GATE_OUT" || fail "$LABEL: changed .coderabbit.yaml not stated"
  range_case range-base-retagged
  expect_rc 0 run_gate
  fix_commit one; git -C "$CASE" tag -f wave-1-start-PROJ-1 >/dev/null; WB=$(head_sha); expect_rc 0 run_gate
  assert_full 2; grep -q 'FULL WAVE' "$GATE_OUT" || fail "$LABEL: moved wave base not treated as a scope change"

  # (f) the verdict is the cumulative ledger, never the narrow diff
  range_case range-ledger-blocks
  CR_FIXTURE="$TMP/range-blocking.jsonl"; expect_fail run_gate
  grep -q 'blocking finding' "$GATE_OUT" || fail "$LABEL: first review's blocking finding did not block"
  [[ -f "$P/coderabbit-wave-1-reviewed.json" ]] || fail "$LABEL: a completed, ingested review that found blockers must still be recorded"
  h1=$(recorded); CR_FIXTURE="$TMP/range-ok.jsonl"; fix_commit unrelated
  expect_fail run_gate
  grep -q 'already in the ledger' "$GATE_OUT" && [[ "$(calls)" -eq 1 ]] || fail "$LABEL: open blocking finding did not stop the retry before any narrow review"
  id=$(jq -r '.findings[0].id' "$P/findings.json")
  (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" findings set-status 1 test "$id" fixed) >/dev/null
  git -C "$CASE" add -A; git -C "$CASE" commit -qm 'ledger: fixed'; expect_rc 0 run_gate
  [[ "$(calls)" -eq 2 && "$(last_base)" == "$h1" ]] || fail "$LABEL: retry after the fix was not a fix-diff review"
  jq -e '.findings|length==1 and .[0].status=="fixed"' "$P/findings.json" >/dev/null || fail "$LABEL: earlier finding lost from the ledger"
  range_case range-ledger-injected
  expect_rc 0 run_gate; fix_commit one
  CR_INJECT='{"source":"coderabbit","severity":"high","summary":"found while the narrow review ran","file":"src/a.ts"}'; export CR_INJECT
  expect_fail run_gate; unset CR_INJECT
  [[ "$(calls)" -eq 2 ]] && grep -q 'open blocking finding(s) remain after review ingestion' "$GATE_OUT" || fail "$LABEL: a clean narrow review output overrode an open blocking ledger finding"
  ! grep -q 'Gate — PASSED' <(sed -n '/fix one/,$p' "$P/PROJ-1-progress.md") || fail "$LABEL: wave certified"

  # (g) empty / garbage / foreign records never become "nothing to review": full review, loud reason, fresh record
  i=0
  for record in '' 'not json {' '{}' '[]' '{"version":1,"completed":true,"reviewed_head":"zzz","scope_fingerprint":"x"}' '{"version":1,"completed":false,"reviewed_head":"0123456789012345678901234567890123456789","scope_fingerprint":"x"}'; do
    i=$((i+1)); range_case "range-garbage-record-$i"
    printf '%s' "$record" >"$P/coderabbit-wave-1-reviewed.json"
    expect_rc 0 run_gate; assert_full 1
    grep -q 'FULL WAVE .*empty or unreadable' "$GATE_OUT" || fail "$LABEL: garbage record not reported"
    [[ "$(recorded)" == "$(head_sha)" ]] || fail "$LABEL: garbage record not replaced by a real one"
  done
  range_case range-unknown-commit
  printf '%s' '{"version":1,"completed":true,"reviewed_head":"0123456789012345678901234567890123456789","scope_fingerprint":"x"}' >"$P/coderabbit-wave-1-reviewed.json"
  expect_rc 0 run_gate; assert_full 1
  grep -q 'FULL WAVE .*does not exist in this repository' "$GATE_OUT" || fail "$LABEL: unknown commit not reported"
  range_case range-directory-record
  mkdir "$P/coderabbit-wave-1-reviewed.json"
  expect_fail run_gate; [[ "$(calls)" -eq 0 ]] && grep -q 'is a directory' "$GATE_OUT" || fail "$LABEL: directory in place of the record was not rejected loudly before any review"
  range_case range-no-ledger
  rm -f "$CASE/scripts/findings.mjs" "$CASE/scripts/findings-store.mjs"; git -C "$CASE" add -A; git -C "$CASE" commit -qm 'no ledger'
  expect_rc 0 run_gate; [[ ! -e "$P/coderabbit-wave-1-reviewed.json" ]] || fail "$LABEL: record written without a ledger to inherit findings from"
  fix_commit one; expect_rc 0 run_gate; assert_full 2

  # (i) the 150-file limit stays wave-wide: a small retry diff does not hide an oversized wave
  range_case range-limit-wave-wide
  expect_rc 0 run_gate
  mkdir -p "$CASE/src/gen"; for n in $(seq 1 150); do printf 'x\n' >"$CASE/src/gen/f$n.ts"; done
  git -C "$CASE" add -A; git -C "$CASE" commit -qm 'many files'
  expect_fail run_gate; grep -q 'CodeRabbit scope 151 exceeds 150 files' "$GATE_OUT" && [[ "$(calls)" -eq 1 ]] || fail "$LABEL: retry fix-diff size bypassed the wave-wide scope limit"
  unset CR_ARGS_LOG CR_FIXTURE
}

WG_GATE="$ROOT/skills/beerfac_5_implementing/scripts/wave-gate.sh"
SHARD=""
if [[ "${1:-}" == --shard ]]; then SHARD="${2:?missing shard name}"; fi
case "$SHARD" in
  "")
    [[ "${SC_RANGE_ONLY:-0}" == 1 ]] || run_suite "$WG_GATE" shared
    review_range_suite "$WG_GATE" shared
    ;;
  core1) run_suite_core1 "$WG_GATE" shared ;;
  core2a) run_suite_core2a "$WG_GATE" shared ;;
  core2b) run_suite_core2b "$WG_GATE" shared ;;
  coderabbit) run_suite_coderabbit "$WG_GATE" shared ;;
  reuse-browser) run_suite_reuse_browser "$WG_GATE" shared ;;
  static-timings) run_suite_static_timings "$WG_GATE" shared ;;
  fp) run_suite_fp "$WG_GATE" shared ;;
  rounds) run_suite_rounds "$WG_GATE" shared; run_suite_telemetry "$WG_GATE" shared ;; # validate.sh runs the rounds shard
  order-defer) run_suite_order_defer "$WG_GATE" shared ;;
  telemetry) run_suite_telemetry "$WG_GATE" shared ;;
  range1) review_range_suite_part1 "$WG_GATE" shared ;;
  range2) review_range_suite_part2 "$WG_GATE" shared ;;
  *) fail "unknown shard '$SHARD'" ;;
esac

echo "wave-gate behavior tests${SHARD:+ ($SHARD)}: PASS"
