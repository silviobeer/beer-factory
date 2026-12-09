#!/usr/bin/env bash
# wave-gate.sh — evidence-based Wave Completion Gate
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/compat.sh"

STATUS_ONLY=false
AUTH_BUDGET_NEGATIVE_CONTROL=false
AC_ONLY=false
AC_ONLY_FAILED=false
EXTERNAL_BLOCKED=false
case "${1:-}" in
  --status) STATUS_ONLY=true; shift ;;
  --auth-budget-negative-control) AUTH_BUDGET_NEGATIVE_CONTROL=true; shift ;;
  --ac-only) AC_ONLY=true; shift ;;
esac
WAVE="${1:-}"; PROJ="${2:-}"; THEME="${3:-}"
if [[ -z "$WAVE" || -z "$PROJ" || -z "$THEME" ]]; then
  echo "Usage: $0 [--status|--auth-budget-negative-control|--ac-only] <wave-number> <proj-x> <theme>" >&2
  exit 64
fi

# The projects folder (factory-env.sh): FACTORY_PROJECTS_DIR from the factory .env, else specs/ in this repo.
_factory_env="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/factory-env.sh"
[ -f "$_factory_env" ] || _factory_env="$(dirname "$_factory_env")/../../beerfac_factory/scripts/factory-env.sh"
if [ -f "$_factory_env" ]; then source "$_factory_env"; load_factory_env; fi
PROJECTS_ROOT="${FACTORY_PROJECTS_DIR:-specs}"
BASE="${PROJECTS_ROOT}/PROJ-${PROJ}-${THEME}"
PROGRESS="${BASE}/5_progress/PROJ-${PROJ}-progress.md"
CFG="${BASE}/3-4_plan/wave-gate-config.json"
RALPH_STATE="${BASE}/5_progress/ralph-wave-${WAVE}.json"
RALPH_PID="${BASE}/5_progress/ralph-wave-${WAVE}.pid"
RALPH_HEARTBEAT="${BASE}/5_progress/ralph-wave-${WAVE}.heartbeat"
export FACTORY_RESOURCE_HEARTBEAT_FILE="$RALPH_HEARTBEAT"
WAVE_KEY=".waves[\"${WAVE}\"]"
DEV_PID=""
BUILD_PID=""
CR_PID=""
BROWSER_SESSION=""
DEV_PROCESS_GROUP=false
OWNS_RALPH=false
# Round bookkeeping (see write_round): a round is one invocation past config validation and lock claim, --ac-only or full.
ROUND_OPEN=false; ROUND_STARTED_AT=""; ROUND_START=0; INFRA_FAILED=false
WAVE_ID=""; PASS_ID=""; ROUND_ID=""; CONFIGURED_AC_IDS='[]'
AC_VISITED=(); PREVIOUSLY_FAILED_JSON='[]'
STATIC_RUN=(); STATIC_REUSED=(); STATIC_FAILED_KINDS=(); STATIC_SKIPPED_REASON=""; STATIC_RUNS=()
# Round telemetry (rounds[].regressions/coderabbit/friction/stages and the event log); only what this invocation measured, null otherwise.
REG_STAGE_REACHED=false; REG_RUNS=(); REG_SAME=(); REG_CROSS=()
CR_MODE=""; REVIEW_FALLBACK_REASON=""; CR_FILES_IN_SCOPE=null; CR_DURATION=null; CR_RAW_FINDINGS=null
BUILD_DURATION=null; DEV_READY_S=null
AUTH_PACING_SLEPT=0; RATE_LIMIT_RETRIES=0; RATE_LIMIT_SLEPT=0; HEADROOM_WARNINGS=()
ROUND_RECORDED=false
# Outer Ralph: the first --ac-only verification plus the four recovery stages, each ending in a rerun (SKILL.md item 6).
OUTER_RALPH_CAP=5

fail() { echo "❌ Wave ${WAVE} Gate FAILED: $1" >&2; exit 1; }
infra_fail() {
  local message="$1" code="${2:-70}" tmp
  INFRA_FAILED=true
  if [[ -f "$RALPH_STATE" ]]; then
    tmp=$(mktemp "${RALPH_STATE}.tmp.XXXXXX")
    jq --arg message "$message" --argjson code "$code" --arg updated "$(now_iso)" '
      .ralph_status="infrastructure_failed"
      | .infrastructure_failure={message:$message,exit_code:$code,at:$updated}
      | .updated_at=$updated
    ' "$RALPH_STATE" >"$tmp" && mv "$tmp" "$RALPH_STATE" || rm -f "$tmp"
  fi
  echo "🏗️ Wave ${WAVE} Gate INFRASTRUCTURE FAILED: $message" >&2
  exit "$code"
}
# Stage timings: step() closes the previous stage with bash's $SECONDS; the label is the step text before its first " (".
GATE_START=$SECONDS; ROUND_START=$GATE_START; ROUND_STARTED_AT=$(now_iso)
STAGE_LABEL=""; STAGE_START=$SECONDS; STAGE_TIMINGS=""; STAGE_SECS=()
fmt_duration() {
  local t="$1"
  if [[ "$t" -lt 60 ]]; then printf '%ss' "$t"; else printf '%sm%02ds' $((t / 60)) $((t % 60)); fi
}
# The field of rounds[].stages a step label is recorded under (empty: not recorded).
stage_key() {
  case "$1" in
    Pre-checks*) echo prechecks_s ;;
    "0/6 "*) echo selection_s ;;
    "Migration drift"*) echo migration_drift_s ;;
    "1/6 "*) echo acs_s ;;
    "1b/6 "*) echo static_checks_s ;;
    "2/6 "*) echo regressions_s ;;
    "3/6 "*) echo smoke_s ;;
    "4/6 "*) echo registry_s ;;
    "5–6/6 "*) echo build_review_s ;;
  esac
}
stage_close() {
  [[ -n "$STAGE_LABEL" ]] || return 0
  local secs=$((SECONDS - STAGE_START)) key
  STAGE_TIMINGS+="${STAGE_TIMINGS:+ · }${STAGE_LABEL} $(fmt_duration "$secs")"
  key=$(stage_key "$STAGE_LABEL"); [[ -z "$key" ]] || STAGE_SECS+=("${key}=${secs}")
  STAGE_LABEL=""
}
step() { stage_close; STAGE_LABEL="${1%% (*}"; STAGE_START=$SECONDS; echo "→ [$(date +%H:%M:%S)] $1"; }
# Warns when a command used >= 80% of its timeout: a slow machine flips it to a failure without any code change.
warn_headroom() {
  local label="$1" secs="$2" timeout="$3" pct
  [[ "$secs" =~ ^[0-9]+$ && "$timeout" =~ ^[0-9]+$ && "$timeout" -gt 0 ]] || return 0
  pct=$((secs * 100 / timeout))
  if [[ "$pct" -ge 80 ]]; then
    echo "   ⚠ ${label} took $(fmt_duration "$secs") of its $(fmt_duration "$timeout") timeout (${pct}%) — raise the timeout before it flips to a failure"
    HEADROOM_WARNINGS+=("$(jq -nc --arg label "$label" --argjson s "$secs" --argjson t "$timeout" --argjson pct "$pct" '{label:$label,seconds:$s,timeout_s:$t,pct:$pct}')")
  fi
}
# Reads and removes a duration file a background job wrote for itself; prints the seconds or null.
read_duration() {
  local file="$1" value=""
  if [[ -f "$file" ]]; then value=$(tr -cd '0-9' <"$file"); fi
  rm -f "$file"
  echo "${value:-null}"
}
# Background wrapper: takes one host slot through resource_run and writes its own duration (seconds) to $2.
TIMED_RESOURCE_RUN='source "$1"; dur_file="$2"; shift 2; started=$SECONDS; rc=0; resource_run "$@" || rc=$?; printf "%s\n" "$((SECONDS - started))" >"$dur_file"; exit "$rc"'
heartbeat() { date +%s > "$RALPH_HEARTBEAT"; }

# A persistent worktree is a separate process tree from wherever secrets were
# exported (control checkout's shell, CI, ...), so the ambient env can't be
# relied on for ANY of them here — not just CodeRabbit.
source "$SCRIPT_DIR/env-local.sh"

# Appends this round to .rounds of ralph-wave-N.json (mktemp + mv). Called from the EXIT trap, so a failed, infrastructure-failed,
# blocked or interrupted round is recorded too; it never changes the exit status. record_ac overwrites per AC index, so
# rounds[].acs.runs is the only lossless duration history of an AC across rounds.
write_round() {
  local rc="$1" outcome mode tmp order static_run static_reused static_failed ended stages static_runs static_dur regressions coderabbit friction
  [[ "$ROUND_OPEN" == true && -f "$RALPH_STATE" ]] || return 0
  ROUND_OPEN=false
  stage_close # the stage a failed round stopped in counts up to the exit
  stages=$(printf '%s\n' ${STAGE_SECS[@]+"${STAGE_SECS[@]}"} | jq -Rn --argjson dev "$DEV_READY_S" --argjson build "$BUILD_DURATION" --argjson cr "$CR_DURATION" '
    ([inputs | select(length>0) | split("=") | {key:.[0], value:(.[1] | tonumber)}] | group_by(.key) | map({key:.[0].key, value:(map(.value) | add)}) | from_entries) as $s
    | {prechecks_s:null, selection_s:null, migration_drift_s:null, acs_s:null, static_checks_s:null, regressions_s:null, smoke_s:null,
       dev_server_ready_s:$dev, registry_s:null, build_review_s:null, build_s:$build, coderabbit_s:$cr} + $s') || stages=null
  static_runs=$(printf '%s\n' ${STATIC_RUNS[@]+"${STATIC_RUNS[@]}"} | jq -sc .) || static_runs='[]'
  static_dur=$(jq -c '.static_checks_s // null' <<<"$stages" 2>/dev/null) || static_dur=null
  regressions=null
  if [[ "$REG_STAGE_REACHED" == true ]]; then
    regressions=$(jq -nc --argjson total "${REG_COUNT:-0}" --argjson runs "$(printf '%s\n' ${REG_RUNS[@]+"${REG_RUNS[@]}"} | jq -sc .)" \
      --argjson same "$(jq -nc '$ARGS.positional' --args ${REG_SAME[@]+"${REG_SAME[@]}"})" --argjson cross "$(printf '%s\n' ${REG_CROSS[@]+"${REG_CROSS[@]}"} | jq -sc .)" '
      {total:$total, run:($runs | length), reused:(($same | length) + ($cross | length)), reused_same_code:$same, reused_cross_wave:$cross,
       failed:[$runs[] | select(.status != "passed") | .label], runs:$runs}') || regressions=null
  fi
  coderabbit=null
  if [[ "$AC_ONLY" != true ]]; then
    coderabbit=$(jq -nc --argjson enabled "$CODERABBIT_ENABLED" --arg mode "$CR_MODE" --arg why "$REVIEW_FALLBACK_REASON" --argjson files "$CR_FILES_IN_SCOPE" \
      --argjson dur "$CR_DURATION" --argjson raw "$CR_RAW_FINDINGS" '
      {enabled:$enabled, mode:(if $mode == "" then null else $mode end), fallback_reason:(if $why == "" then null else $why end),
       files_in_scope:$files, duration_s:$dur, raw_findings:$raw}') || coderabbit=null
  fi
  friction=$(printf '%s\n' ${HEADROOM_WARNINGS[@]+"${HEADROOM_WARNINGS[@]}"} | jq -sc --argjson pacing "$AUTH_PACING_SLEPT" --argjson retries "$RATE_LIMIT_RETRIES" --argjson backoff "$RATE_LIMIT_SLEPT" '
    {auth_pacing_sleep_s:$pacing, rate_limit_retries:$retries, rate_limit_backoff_s:$backoff, headroom_warnings:.}') || friction=null
  if [[ "$rc" -eq 0 ]]; then outcome=passed
  elif [[ "$INFRA_FAILED" == true ]]; then outcome=infrastructure_failed
  elif [[ "$rc" -eq 130 || "$rc" -eq 143 ]]; then outcome=interrupted
  elif [[ "$rc" -eq 76 && "$EXTERNAL_BLOCKED" == true ]]; then outcome=blocked_external
  else outcome=failed; fi
  mode=full; [[ "$AC_ONLY" != true ]] || mode=ac-only
  order=$(jq -nc '$ARGS.positional' --args ${AC_VISITED[@]+"${AC_VISITED[@]}"})
  static_run=$(jq -nc '$ARGS.positional' --args ${STATIC_RUN[@]+"${STATIC_RUN[@]}"})
  static_reused=$(jq -nc '$ARGS.positional' --args ${STATIC_REUSED[@]+"${STATIC_REUSED[@]}"})
  static_failed=$(jq -nc '$ARGS.positional' --args ${STATIC_FAILED_KINDS[@]+"${STATIC_FAILED_KINDS[@]}"})
  ended=$(now_iso)
  tmp=$(mktemp "${RALPH_STATE}.tmp.XXXXXX") || return 0
  jq --arg mode "$mode" --arg pass "${PASS_ID:-}" --arg round_id "${ROUND_ID:-}" --arg wave_id "${WAVE_ID:-}" \
    --arg started "$ROUND_STARTED_AT" --arg ended "$ended" --argjson duration "$((SECONDS - ROUND_START))" \
    --arg head "${VERIFIED_HEAD:-}" --arg fp "${CODE_FP:-}" --arg config "${CONFIG_HASH:-}" --arg outcome "$outcome" --argjson rc "$rc" \
    --argjson order "$order" --argjson prev "$PREVIOUSLY_FAILED_JSON" --argjson total "${AC_COUNT:-0}" --argjson configured "${CONFIGURED_AC_IDS:-[]}" \
    --argjson static_run "$static_run" --argjson static_reused "$static_reused" --argjson static_failed "$static_failed" --arg skipped "$STATIC_SKIPPED_REASON" \
    --argjson static_runs "$static_runs" --argjson static_dur "$static_dur" --argjson stages "$stages" --argjson regressions "$regressions" \
    --argjson coderabbit "$coderabbit" --argjson friction "$friction" '
      def red: (.status=="failed" or .status=="failed_empty_selection" or .status=="stalled");
      def executed: ((.reused // false) | not) and (.status | IN("passed","failed","failed_empty_selection","stalled","rate_limited"));
      def pos: (. as $id | ($order | index($id)) // 1000000);
      ([(.commands // [])[] | select(.pass_id==$pass)] | sort_by(.index)) as $mine
      | ([$mine[] | select(.status=="passed") | .id] | sort_by(pos)) as $passed
      | ([$mine[] | select(red) | .id] | sort_by(pos)) as $failed
      | ([$mine[] | select(.status=="blocked_external") | .id] | sort_by(pos)) as $blocked
      | ([$configured[] | select(. as $id | (($passed + $failed + $blocked) | index($id)) == null)]) as $untested
      | (.rounds // []) as $rounds
      | .updated_at=$ended
      | .rounds=($rounds + [{
          round:(($rounds | length) + 1), round_id:$round_id, wave_id:$wave_id, mode:$mode, pass_id:$pass, started_at:$started, ended_at:$ended, duration_seconds:$duration,
          head:$head, code_fp:$fp, config_hash:$config, outcome:$outcome, exit_code:$rc, order:$order, previously_failed:$prev,
          acs:{total:$total,
            run:([$mine[] | select(executed)] | length),
            reused:([$mine[] | select((.reused // false) and .status=="passed")] | length),
            shared_failed:([$mine[] | select((.reused // false) and red)] | length),
            passed:$passed,
            failed:$failed,
            deferred:([$mine[] | select(.status=="deferred") | .id] | sort_by(pos)),
            blocked_external:$blocked,
            untested:$untested,
            runs:([$mine[] | select(executed) | {id,status,duration_seconds}] | sort_by(.id | pos))},
          static_checks:{run:$static_run,reused:$static_reused,failed:$static_failed,skipped_reason:(if $skipped=="" then null else $skipped end),
            duration_seconds:$static_dur,runs:$static_runs},
          regressions:$regressions, coderabbit:$coderabbit, friction:$friction, stages:$stages}])
    ' "$RALPH_STATE" >"$tmp" && mv "$tmp" "$RALPH_STATE" && ROUND_RECORDED=true || rm -f "$tmp"
  return 0
}

# --- Telemetry: logs/events.jsonl through `factory log` (log.mjs). Best-effort: it runs after the verdict, never changes the
# exit code, and a failed write only warns (FACTORY_LOG_STRICT=1 shows it; the exit code still stays the gate's own).
FACTORY_CMD="$SCRIPT_DIR/factory"; [[ -f "$FACTORY_CMD" ]] || FACTORY_CMD="$SCRIPT_DIR/../../beerfac_factory/scripts/factory"
factory_log() { [[ -f "$FACTORY_CMD" ]] || return 0; bash "$FACTORY_CMD" log "$@" >/dev/null || true; }
SCRIPT_ACTOR='{"kind":"script","provider":"local"}'
LOG_WAVE=(); [[ ! "$WAVE" =~ ^[1-9][0-9]*$ ]] || LOG_WAVE=(--wave "$WAVE")

# gate.round for the round just recorded, plus one gate.friction per friction it saw (pacing, rate limit, timeout headroom).
emit_round_events() {
  local round data status duration line round_id span_args=() parent_args=() refs_args=()
  round=$(jq -c '.rounds[-1] // empty' "$RALPH_STATE" 2>/dev/null) || return 0
  [[ -n "$round" ]] || return 0
  round_id=$(jq -r '.round_id // empty' <<<"$round" 2>/dev/null) || round_id=""
  if [[ -n "$round_id" ]]; then
    span_args=(--span "$round_id")
    parent_args=(--parent "$round_id")
    refs_args=(--refs "$(jq -nc --arg r "$round_id" '{round_id:$r}')")
  fi
  data=$(jq -c '{round, round_id, wave_id, mode, outcome, exit_code, pass_id, code_fp, duration_s:.duration_seconds,
      red_acs:((.acs.failed // []) | length),
      acs:{total:.acs.total, run:.acs.run, reused:.acs.reused, shared_failed:.acs.shared_failed,
        passed:(.acs.passed // []), failed:.acs.failed,
        deferred:((.acs.deferred // []) | length), blocked_external:.acs.blocked_external,
        untested:(.acs.untested // [])},
      static_checks:(.static_checks | {run, reused, failed, skipped_reason, duration_seconds}),
      regressions:(.regressions | if . == null then null else {total, run, reused_same_code:(.reused_same_code | length),
        reused_cross_wave:(.reused_cross_wave | length), failed} end),
      coderabbit, friction, stages}
      | if (.round_id // "") == "" then del(.round_id) else . end
      | if (.wave_id // "") == "" then del(.wave_id) else . end' <<<"$round") || return 0
  case "$(jq -r '.outcome' <<<"$round")" in
    passed) status=ok ;; failed) status=failed ;; interrupted) status=skipped ;; *) status=blocked ;;
  esac
  duration=$(jq -r '(.duration_seconds // 0) * 1000 | floor' <<<"$round")
  factory_log emit "$PROJ" "$THEME" gate.round ${LOG_WAVE[@]+"${LOG_WAVE[@]}"} --status "$status" --duration-ms "$duration" \
    ${span_args[@]+"${span_args[@]}"} ${refs_args[@]+"${refs_args[@]}"} --actor "$SCRIPT_ACTOR" --data "$data"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    factory_log emit "$PROJ" "$THEME" gate.friction ${LOG_WAVE[@]+"${LOG_WAVE[@]}"} --status degraded \
      ${parent_args[@]+"${parent_args[@]}"} ${refs_args[@]+"${refs_args[@]}"} --actor "$SCRIPT_ACTOR" --data "$line"
  done < <(jq -c '.round as $r | (.round_id // "") as $rid | (if $rid != "" then {round_id:$rid} else {} end) as $extra | .friction // {} |
      (select((.auth_pacing_sleep_s // 0) > 0) | ({kind:"auth_pacing", round:$r, wait_ms:(.auth_pacing_sleep_s * 1000), sleep_s:.auth_pacing_sleep_s} + $extra)),
      (select((.rate_limit_retries // 0) > 0) | ({kind:"rate_limit", round:$r, wait_ms:(.rate_limit_backoff_s * 1000), retries:.rate_limit_retries, backoff_s:.rate_limit_backoff_s} + $extra)),
      ((.headroom_warnings // [])[] | ({kind:"timeout_headroom", round:$r} + . + $extra))' <<<"$round" 2>/dev/null)
}

# loop.closed for outer_ralph (the --ac-only rounds) and wave_gate (the full rounds) once the round just recorded ends that loop.
# A loop spans its kind's rounds after the round that closed it last (.loop_closures in ralph-wave-N.json); infrastructure
# failures and interruptions are no iterations and never close a loop. convergence = open blocking items per round: red plus
# blocked-external ACs, for wave_gate also failed static checks and regressions (a failed full round with none of these, e.g.
# a red build, smoke, registry or review verdict, counts as 1).
#   outer_ralph closes on: an --ac-only round that passed (first_pass | resolved), blocked_external, the cap of OUTER_RALPH_CAP
#     red rounds (escalated: the blocked path), or a passed or blocked full round while --ac-only rounds are still open.
#   wave_gate (no cap) closes on a full round that passed (first_pass | resolved) or any blocked_external round.
close_loops() {
  local closures line kind tmp args
  closures=$(jq -c --argjson cap "$OUTER_RALPH_CAP" '
    def red_ids: ((.acs.failed // []) + (.acs.blocked_external // []));
    def items(kind): (red_ids | length) as $acs
      | if kind == "outer_ralph" then $acs
        else ($acs + ((.static_checks.failed // []) | length) + ((.regressions.failed // []) | length)) as $n
          | if .outcome == "failed" and $n == 0 then 1 else $n end end;
    def green_ids: red_ids as $r | [(.order // [])[] | select(. as $id | ($r | index($id)) == null)] - (.acs.deferred // []);
    (.rounds // []) as $rounds | ($rounds[-1] // null) as $last | (.loop_closures // {}) as $closed
    | select($last != null and ($last.outcome | IN("passed", "failed", "blocked_external")))
    | ({kind:"outer_ralph", mode:"ac-only", cap:$cap}, {kind:"wave_gate", mode:"full", cap:0}) as $loop
    | [$rounds[] | select(.round > ($closed[$loop.kind] // 0) and .mode == $loop.mode and (.outcome | IN("passed", "failed", "blocked_external")))] as $mine
    | ($mine | length) as $n
    | select($n > 0)
    | (if $last.outcome == "blocked_external" then "blocked_external"
       elif $last.outcome == "passed" and ($last.mode == $loop.mode or $loop.kind == "outer_ralph") then (if $n == 1 and $last.mode == $loop.mode then "first_pass" else "resolved" end)
       elif $loop.kind == "outer_ralph" and $last.mode == "ac-only" and $last.outcome == "failed" and $n >= $cap then "escalated"
       else empty end) as $outcome
    | [$mine[] | items($loop.kind)] as $conv
    | ([$mine[] | red_ids[]] | unique) as $ids
    | ([($ids | length), $conv[0]] | max) as $entered
    | ([$mine[] | {red:red_ids, green:green_ids}]) as $seq
    | ([$ids[] as $id | [$seq[] | if (.red | index($id)) != null then "r" elif (.green | index($id)) != null then "g" else empty end]
        | join("") | select(test("r+g+r"))] | length) as $reopened
    | ($mine[-1]) as $end
    | (if $outcome == "escalated" then [($end.acs.failed // [])[] | {bucket:"escalated", id:., reason:"still red after the last Outer Ralph recovery stage"}]
       elif $outcome == "blocked_external" then [($end.acs.blocked_external // [])[] | {bucket:"blocked_external", id:., reason:"awaits its declared external prerequisite"}]
         + [($end.acs.failed // [])[] | {bucket:"carried_forward", id:., reason:"red when the run stopped on the external prerequisite"}]
       else [] end) as $leftover
    | (if $loop.kind == "outer_ralph" then "ac_verification_started" else "full_wave_gate_started" end) as $start_reason
    | (if $outcome == "first_pass" then "passed_first_round"
       elif $outcome == "resolved" and $last.mode == $loop.mode then "all_checks_passed"
       elif $outcome == "resolved" and $last.mode != $loop.mode then "resolved_by_full_gate"
       elif $outcome == "blocked_external" then "blocked_external_prerequisite"
       else "outer_ralph_cap_reached" end) as $end_reason
    | ([$mine[] | (.round_id // .pass_id // empty) | select(length > 0)] | join(",")) as $round_ids
    | {kind:$loop.kind, cap:$loop.cap, iterations:$n, outcome:$outcome, convergence:($conv | map(tostring) | join(",")),
       entered:$entered, fixed:([$entered - $conv[-1], 0] | max), reopened:$reopened, leftover:$leftover, round:$last.round,
       start_reason:$start_reason, end_reason:$end_reason, round_ids:$round_ids}
  ' "$RALPH_STATE" 2>/dev/null) || return 0
  [[ -n "$closures" ]] || return 0
  # Mark the loops closed first: a lost event never makes the next round close the same loop again.
  tmp=$(mktemp "${RALPH_STATE}.tmp.XXXXXX") || return 0
  jq --argjson c "$(jq -sc . <<<"$closures")" '.loop_closures = ((.loop_closures // {}) + ($c | map({key:.kind, value:.round}) | from_entries))' "$RALPH_STATE" >"$tmp" \
    && mv "$tmp" "$RALPH_STATE" || { rm -f "$tmp"; return 0; }
  local start_reason end_reason round_ids
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    start_reason=$(jq -r '.start_reason // empty' <<<"$line")
    end_reason=$(jq -r '.end_reason // empty' <<<"$line")
    round_ids=$(jq -r '.round_ids // empty' <<<"$line")
    args=(--kind "$(jq -r .kind <<<"$line")" --cap "$(jq -r .cap <<<"$line")" --iterations "$(jq -r .iterations <<<"$line")"
      --outcome "$(jq -r .outcome <<<"$line")" --convergence "$(jq -r .convergence <<<"$line")" --entered-blocking "$(jq -r .entered <<<"$line")"
      --fixed "$(jq -r .fixed <<<"$line")" --reopened "$(jq -r .reopened <<<"$line")" --leftover-json "$(jq -c .leftover <<<"$line")")
    [[ -z "$start_reason" ]] || args+=(--start-reason "$start_reason")
    [[ -z "$end_reason" ]] || args+=(--end-reason "$end_reason")
    [[ -z "$round_ids" ]] || args+=(--round-ids "$round_ids")
    factory_log loop "$PROJ" "$THEME" close "${args[@]}" ${LOG_WAVE[@]+"${LOG_WAVE[@]}"} --actor "$SCRIPT_ACTOR"
  done <<<"$closures"
}

round_telemetry() {
  [[ "$ROUND_RECORDED" == true ]] || return 0
  ROUND_RECORDED=false
  emit_round_events || true
  close_loops || true
}

cleanup() {
  local rc=$? pid
  write_round "$rc" || true
  if [[ -n "$BROWSER_SESSION" ]]; then
    "${TIMEOUT_BIN[@]}" --foreground "$BROWSER_TIMEOUT" agent-browser --session "$BROWSER_SESSION" close >/dev/null 2>&1 || true
  fi
  for pid in "$BUILD_PID" "$CR_PID" ${REG_PIDS[@]+"${REG_PIDS[@]}"}; do
    [[ -n "$pid" ]] || continue
    # Background timeout commands own separate process groups, including children.
    kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  done
  [[ "$OWNS_RALPH" == false ]] || rm -f "$RALPH_PID"
  stop_dev_server
  round_telemetry || true # last: after the verdict and every process is gone; never changes the exit code
}
stop_dev_server() {
  [[ -n "$DEV_PID" ]] || return 0
  if kill -0 "$DEV_PID" 2>/dev/null; then
    if [[ "$DEV_PROCESS_GROUP" == true ]]; then kill -- "-$DEV_PID" 2>/dev/null || true; else kill "$DEV_PID" 2>/dev/null || true; fi
    wait "$DEV_PID" 2>/dev/null || true
  fi
  DEV_PID=""
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

run_with_timeout() {
  local secs="$1" label="$2"; shift 2
  local started rc elapsed
  started=$(date +%s)
  set +e
  wave_resource_run "$label" "${TIMEOUT_BIN[@]}" --foreground "$secs" "$@"
  rc=$?
  set -e
  elapsed=$(( $(date +%s) - started ))
  [[ "$rc" -eq 124 ]] && fail "${label} timed out after ${secs}s (elapsed ${elapsed}s)"
  [[ "$rc" -eq 0 ]] || fail "${label} failed with exit ${rc} (elapsed ${elapsed}s)"
  echo "   ✓ ${label} done in ${elapsed}s"
}

[[ -f "$CFG" ]] || fail "config missing: $CFG"
[[ -f "$PROGRESS" ]] || fail "progress missing: $PROGRESS"
command -v jq >/dev/null || fail "jq not installed"
command -v git >/dev/null || fail "git not installed"
# Validate and read all scalar config fields in one jq pass.
# CodeRabbit and ac_only_defer_after_red are opt-in (default off); invalid shapes exit 64.
_cfg_vars=$(jq -r --arg w "$WAVE" --arg cfg "$CFG" '
  if (.waves[$w] // null) == null then "fail:wave \($w) not configured in \($cfg)"
  elif (has("coderabbit") and ((.coderabbit | type == "object" and ((keys - ["enabled"]) | length == 0) and ((has("enabled") | not) or (.enabled | type == "boolean"))) | not)) then "cfgerr:coderabbit must be an object with an optional boolean '\''enabled'\''"
  elif (has("ac_only_defer_after_red") and ((.ac_only_defer_after_red | type == "boolean") | not)) then "cfgerr:ac_only_defer_after_red must be a boolean"
  else
    (.coderabbit.enabled | if type=="boolean" then . else false end) as $cr_en
    | if (.timeouts.ac_seconds // null) == null or .timeouts.ac_seconds == false then "fail:timeouts.ac_seconds missing"
      elif (.timeouts.build_seconds // null) == null or .timeouts.build_seconds == false then "fail:timeouts.build_seconds missing"
      elif $cr_en and ((.timeouts.coderabbit_seconds // null) == null or .timeouts.coderabbit_seconds == false) then "fail:timeouts.coderabbit_seconds missing"
      elif (.timeouts.browser_seconds // null) == null or .timeouts.browser_seconds == false then "fail:timeouts.browser_seconds missing"
      else
        "CODERABBIT_ENABLED=\($cr_en | tostring | @sh)\n" +
        "AC_TIMEOUT=\(.timeouts.ac_seconds | tostring | @sh)\n" +
        "BUILD_TIMEOUT=\(.timeouts.build_seconds | tostring | @sh)\n" +
        "CODERABBIT_TIMEOUT=\((if $cr_en then .timeouts.coderabbit_seconds else (.timeouts.coderabbit_seconds // 1) end) | tostring | @sh)\n" +
        "BROWSER_TIMEOUT=\(.timeouts.browser_seconds | tostring | @sh)\n" +
        "RALPH_STALL_SECONDS=\((.timeouts.ralph_stall_seconds // .timeouts.ac_seconds) | tostring | @sh)\n" +
        "COMPLEXITY_TIMEOUT=\((.timeouts.complexity_seconds // .timeouts.ac_seconds) | tostring | @sh)\n" +
        "ARCH_RULES_TIMEOUT=\((.timeouts.arch_rules_seconds // .timeouts.ac_seconds) | tostring | @sh)\n" +
        "RATE_LIMIT_BACKOFF_SECONDS=\((.waves[$w].rate_limit_backoff_seconds // .rate_limit_backoff_seconds // 330) | tostring | @sh)\n" +
        "AUTH_PACING_SECONDS=\((.waves[$w].auth_pacing_seconds // 0) | tostring | @sh)\n" +
        "DEFER_AFTER_RED=\((.ac_only_defer_after_red // false) | tostring | @sh)\n" +
        "AUTH_PREFLIGHT_CMD=\((.auth_budget.preflight_cmd // "") | @sh)\n" +
        "AUTH_RATE_LIMIT_EVIDENCE_CMD=\((.auth_budget.rate_limit_evidence_cmd // "") | @sh)\n" +
        "AUTH_EXHAUSTED_RC=\((.auth_budget.exhausted_exit_code // 75) | tostring | @sh)"
      end
  end
' "$CFG") || fail "invalid config JSON: $CFG"
case "$_cfg_vars" in
  cfgerr:*) echo "❌ Wave ${WAVE} Gate CONFIG ERROR: ${_cfg_vars#cfgerr:} ($CFG)" >&2; exit 64 ;;
  fail:*)   fail "${_cfg_vars#fail:}" ;;
esac
eval "$_cfg_vars"
for pair in "ac:$AC_TIMEOUT" "build:$BUILD_TIMEOUT" "coderabbit:$CODERABBIT_TIMEOUT" "browser:$BROWSER_TIMEOUT" "stall:$RALPH_STALL_SECONDS" "backoff:$RATE_LIMIT_BACKOFF_SECONDS" "pacing:$AUTH_PACING_SECONDS" "complexity:$COMPLEXITY_TIMEOUT" "arch-rules:$ARCH_RULES_TIMEOUT"; do
  value="${pair#*:}"
  [[ "$value" =~ ^[0-9]+$ ]] || fail "invalid timeout/pacing ${pair}"
done
for value in "$AC_TIMEOUT" "$BUILD_TIMEOUT" "$CODERABBIT_TIMEOUT" "$BROWSER_TIMEOUT"; do
  [[ "$value" -gt 0 ]] || fail "required timeouts must be greater than zero"
done
[[ "$AUTH_EXHAUSTED_RC" =~ ^[0-9]+$ && "$AUTH_EXHAUSTED_RC" -gt 0 && "$AUTH_EXHAUSTED_RC" -lt 256 ]] \
  || fail "auth_budget.exhausted_exit_code must be 1..255"

sleep_with_heartbeat() {
  local remaining="$1" chunk
  while [[ "$remaining" -gt 0 ]]; do
    chunk=$((remaining > 30 ? 30 : remaining)); sleep "$chunk"; remaining=$((remaining - chunk)); heartbeat
  done
}

init_ralph_state() {
  [[ -f "$RALPH_STATE" ]] && return
  local tmp started
  started=$(now_iso); tmp=$(mktemp "${RALPH_STATE}.tmp.XXXXXX")
  jq -n --arg wave "$WAVE" --arg started "$started" \
    '{version:2,wave:$wave,started_at:$started,updated_at:$started,ralph_status:"running",commands:[],regressions:[]}' >"$tmp"
  mv "$tmp" "$RALPH_STATE"
}

record_ac() {
  local index="$1" id="$2" task="$3" command="$4" tests="$5" auth="$6" attempts="$7" rc="$8" selected="$9" status="${10}" log="${11}" verified_head="${12}" duration="${13:-null}" reused="${14:-false}" tmp
  tmp=$(mktemp "${RALPH_STATE}.tmp.XXXXXX")
  jq --argjson duration "$duration" --argjson reused "$reused" --argjson index "$index" --arg id "$id" --arg task "$task" --arg command "$command" --argjson tests "$tests" \
    --argjson attempts "$attempts" --argjson rc "$rc" --argjson selected "$selected" --arg status "$status" \
    --arg pass "${PASS_ID:-}" --arg log "$log" --arg head "$verified_head" --arg fp "$CODE_FP" --arg config "$CONFIG_HASH" --argjson auth "$auth" --arg updated "$(now_iso)" '
      .updated_at=$updated |
      .commands=((.commands // []) | map(select(.index != $index)) + [{pass_id:$pass,index:$index,id:$id,task:($task | if .=="" then null else . end),command:$command,test_files:$tests,config_hash:$config,auth_consuming:$auth,attempts:$attempts,rc:$rc,selected:$selected,failed_empty_selection:($status=="failed_empty_selection"),status:$status,log:$log,verified_head:$head,code_fp:$fp,duration_seconds:$duration,reused:$reused,updated_at:$updated}])
    ' "$RALPH_STATE" >"$tmp" && mv "$tmp" "$RALPH_STATE"
}

record_regression() {
  local label="$1" command="$2" tests="$3" auth="$4" rc="$5" selected="$6" status="$7" log="$8" head="$9" duration="${10:-null}" reused="${11:-false}" tmp
  tmp=$(mktemp "${RALPH_STATE}.tmp.XXXXXX")
  jq --argjson duration "$duration" --argjson reused "$reused" --arg label "$label" --arg command "$command" --argjson tests "$tests" --argjson rc "$rc" --argjson selected "$selected" \
    --arg status "$status" --arg log "$log" --arg head "$head" --arg fp "$CODE_FP" --arg config "$CONFIG_HASH" --argjson auth "$auth" --arg updated "$(now_iso)" '
      .updated_at=$updated |
      .regressions=((.regressions // []) | map(select(.label != $label)) + [{label:$label,command:$command,test_files:$tests,config_hash:$config,auth_consuming:$auth,rc:$rc,selected:$selected,failed_empty_selection:($status=="failed_empty_selection"),status:$status,log:$log,verified_head:$head,code_fp:$fp,duration_seconds:$duration,reused:$reused,updated_at:$updated}])
    ' "$RALPH_STATE" >"$tmp" && mv "$tmp" "$RALPH_STATE"
}

selected_count() {
  local log="$1" match
  match=$(grep -Eo 'Running[[:space:]]+[0-9]+[[:space:]]+tests?' "$log" 2>/dev/null | head -1 || true)
  [[ -n "$match" ]] && { grep -Eo '[0-9]+' <<<"$match" | head -1; return; }
  match=$(grep -Eo 'Tests[[:space:]]+[0-9]+[[:space:]]+passed' "$log" 2>/dev/null | head -1 || true)
  [[ -n "$match" ]] && { grep -Eo '[0-9]+' <<<"$match" | head -1; return; }
  match=$(grep -Eo '^#[[:space:]]+tests[[:space:]]+[0-9]+' "$log" 2>/dev/null | head -1 || true)
  [[ -n "$match" ]] && { grep -Eo '[0-9]+' <<<"$match" | tail -1; return; }
  match=$(grep -Eo '(^|[^0-9])[0-9]+[[:space:]]+passed([[:space:]]|$)' "$log" 2>/dev/null | head -1 || true)
  [[ -n "$match" ]] && { grep -Eo '[0-9]+' <<<"$match" | head -1; return; }
  echo 0
}

# Positive control for static checks: the command must print how many files it analysed
# ("Analysed 12 files", "12 files checked", "42 modules cruised"); 0 or unparseable is a silent no-op.
analysed_count() {
  local log="$1" match
  match=$(grep -Eio '(analy[sz]ed|checked|cruised|scanned|linted)[[:space:]]+[0-9]+[[:space:]]+(files?|modules?)|[0-9]+[[:space:]]+(files?|modules?)[[:space:]]+(analy[sz]ed|checked|cruised|scanned|linted)' "$log" 2>/dev/null | head -1 || true)
  [[ -n "$match" ]] && { grep -Eo '[0-9]+' <<<"$match" | head -1; return; }
  echo 0
}

# Resolves the wave base once; static checks and CodeRabbit scope from the same SHA.
resolve_wave_base() {
  [[ -z "${WAVE_BASE:-}" ]] || return 0
  WAVE_BASE="${WAVE_BASE_SHA:-}"
  if [[ -n "$WAVE_BASE" ]]; then git rev-parse --verify "${WAVE_BASE}^{commit}" >/dev/null 2>&1 || fail "invalid WAVE_BASE_SHA"; else WAVE_BASE=$(git rev-parse --verify "wave-${WAVE}-start-PROJ-${PROJ}^{commit}" 2>/dev/null || true); fi
  [[ -n "$WAVE_BASE" ]] || fail "missing wave base SHA/tag"
}

# Records a passed static check (one entry per kind) so identical code and wave base reuse it.
record_static_check() {
  local kind="$1" command="$2" count="$3" log="$4" tmp
  tmp=$(mktemp "${RALPH_STATE}.tmp.XXXXXX")
  jq --arg kind "$kind" --arg command "$command" --arg base "$WAVE_BASE" --arg fp "$CODE_FP" --arg config "$CONFIG_HASH" \
    --argjson count "$count" --arg log "$log" --arg head "$VERIFIED_HEAD" --arg updated "$(now_iso)" '
      .updated_at=$updated |
      .static_checks=((.static_checks // []) | map(select(.kind != $kind)) + [{kind:$kind,command:$command,wave_base:$base,code_fp:$fp,config_hash:$config,status:"passed",count:$count,log:$log,verified_head:$head,updated_at:$updated}])
    ' "$RALPH_STATE" >"$tmp" && mv "$tmp" "$RALPH_STATE"
}

# Runs one optional static check (complexity / arch-rules), sets STATIC_COUNT, returns 1 on a
# gate failure after printing the tool output verbatim for recovery workers. Every attempt keeps its own log.
# A passed result is reused for identical code, config, command and wave base; failures are never cached.
run_static_check() {
  local kind="$1" label="$2" command="$3" timeout_secs="$4" attempt=1 log rc cached cached_log
  resolve_wave_base
  cached=$(jq -c --arg kind "$kind" --arg command "$command" --arg base "$WAVE_BASE" --arg fp "$CODE_FP" --arg config "$CONFIG_HASH" '
    [.static_checks[]? | select(.kind==$kind and .command==$command and .wave_base==$base and .code_fp==$fp and .config_hash==$config and .status=="passed" and ((.count|type)=="number") and .count>0)][0] // empty' "$RALPH_STATE")
  if [[ -n "$cached" ]]; then
    cached_log=$(jq -r '.log // empty' <<<"$cached")
    if [[ -n "$cached_log" && -f "$cached_log" ]]; then
      STATIC_COUNT=$(jq -r '.count' <<<"$cached")
      echo "   ✓ ${label} (${STATIC_COUNT} files) reused for this code (fingerprint ${CODE_FP:0:12})"
      STATIC_REUSED+=("$kind")
      assert_verified_head; assert_clean_worktree
      return 0
    fi
  fi
  while [[ -e "${BASE}/5_progress/ralph-wave-${WAVE}-${kind}-attempt-${attempt}.log" ]]; do attempt=$((attempt+1)); done
  log="${BASE}/5_progress/ralph-wave-${WAVE}-${kind}-attempt-${attempt}.log"
  local started=$SECONDS duration
  heartbeat; set +e
  WAVE_BASE_SHA="$WAVE_BASE" wave_resource_run "$label" "${TIMEOUT_BIN[@]}" --foreground "$timeout_secs" bash -c "$command" >"$log" 2>&1; rc=$?
  set -e; heartbeat; duration=$((SECONDS - started))
  assert_verified_head; assert_clean_worktree
  STATIC_COUNT=$(analysed_count "$log")
  local why=""
  if [[ "$rc" -eq 124 ]]; then why="timed out after ${timeout_secs}s"
  elif [[ "$rc" -ne 0 ]]; then why="failed rc=${rc}"
  elif [[ "$STATIC_COUNT" -le 0 ]]; then why="analysed 0 files or printed no analysed-file count — treated as a silent no-op"; fi
  STATIC_RUNS+=("$(jq -nc --arg kind "$kind" --arg status "$([[ -z "$why" ]] && echo passed || echo failed)" --argjson d "$duration" --argjson n "$STATIC_COUNT" --argjson rc "$rc" '{kind:$kind,status:$status,duration_seconds:$d,count:$n,rc:$rc}')")
  if [[ -n "$why" ]]; then STATIC_FAILED_KINDS+=("$kind"); echo "   ✗ ${label} ${why} (log: $log) — tool output follows" >&2; cat "$log" >&2; return 1; fi
  record_static_check "$kind" "$command" "$STATIC_COUNT" "$log"
  STATIC_RUN+=("$kind")
  echo "   ✓ ${label} (${STATIC_COUNT} files)"
}

provider_rate_limited() {
  grep -Eiq 'over_request_rate_limit|Request[[:space:]]+rate[[:space:]]+limit[[:space:]]+reached|HTTP(/[0-9.]+)?[[:space:]]+429([^0-9]|$)|"status"[[:space:]]*:[[:space:]]*429([^0-9]|$)|status[[:space:]]*=[[:space:]]*429([^0-9]|$)' "$1"
}

is_evidence_path() {
  case "$1" in
    "$BASE/5_progress/quality-"*|"$BASE/5_progress/reuse-cache.jsonl"|"$PROGRESS"|"$BASE/findings.json"|"$BASE/"*/findings.json|"$BASE/.findings.lock"|"$BASE/.findings.lock/"*|"$BASE/.findings.lock.stale-"*|"$BASE/logs/"*|"$BASE/5_progress/ralph-wave-${WAVE}"*|"$BASE/5_progress/coderabbit-wave-${WAVE}-attempt-"*|"$BASE/5_progress/coderabbit-wave-${WAVE}-reviewed.json"*|"$BASE/5_progress/build-wave-${WAVE}-attempt-"*|"$BASE/5_progress/dev-server-wave-${WAVE}.log") return 0 ;;
    *) return 1 ;;
  esac
}

assert_clean_worktree() {
  local line path dirty=()
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    path="${line:3}"; path="${path#* -> }"
    is_evidence_path "$path" || dirty+=("$line")
  done < <(git status --porcelain=v1 --untracked-files=all)
  [[ "${#dirty[@]}" -eq 0 ]] || fail "working tree contains non-gate changes; commit them before certification: ${dirty[*]}"
}

assert_verified_head() {
  local current
  current=$(git rev-parse --verify HEAD)
  [[ "$current" == "$VERIFIED_HEAD" ]] || fail "HEAD changed during gate verification (${VERIFIED_HEAD} -> ${current}); rerun all evidence on the new committed HEAD"
}

ralph_status() {
  [[ -f "$RALPH_STATE" ]] || fail "no Ralph state recorded: $RALPH_STATE"
  local pid="" heartbeat_at="" age="unknown" status
  [[ -f "$RALPH_PID" ]] && pid=$(tr -cd '0-9' <"$RALPH_PID")
  [[ -f "$RALPH_HEARTBEAT" ]] && heartbeat_at=$(tr -cd '0-9' <"$RALPH_HEARTBEAT")
  [[ -n "$heartbeat_at" ]] && age=$(( $(date +%s) - heartbeat_at ))
  jq --arg pid "$pid" --arg age "$age" '. + {pid:($pid|if .=="" then null else tonumber end),heartbeat_age_seconds:($age|if .=="unknown" then null else tonumber end)}' "$RALPH_STATE"
  if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
    [[ "$age" == unknown || "$age" -le "$RALPH_STALL_SECONDS" ]] || fail "Ralph PID ${pid} is stalled (${age}s)"
    return
  fi
  status=$(jq -r '.ralph_status // "running"' "$RALPH_STATE")
  [[ -z "$pid" && "$status" == complete ]] && return
  fail "Ralph state is ${status} without a live PID; rerun the gate to resume"
}

if [[ "$STATUS_ONLY" == true ]]; then ralph_status; exit 0; fi

# Resource admission failures are infrastructure, never green test/build evidence.
wave_resource_run() {
  local label="$1" rc=0; shift
  resource_run "$CFG" "$label" "$@" || rc=$?
  [[ "$rc" -ne 77 ]] || infra_fail "host resources unavailable before ${label}; command not started" 77
  return "$rc"
}

resource_logged_command() { local log="$1"; shift; "$@" >"$log" 2>&1; }

# Runs an auth-budget preflight and the test under the shared-project lock.
# Return codes 73/74 and the configured exhausted code are infrastructure, not test failures.
run_test_command() {
  local auth="$1" command="$2" timeout_secs="$3" log="$4" hook_log="$5" rc
  if [[ "$auth" != true ]]; then
    wave_resource_run "$(basename "$log")" resource_logged_command "$log" "${TIMEOUT_BIN[@]}" --foreground "$timeout_secs" bash -c "$command"; rc=$?
    return "$rc"
  fi
  [[ -n "$AUTH_PREFLIGHT_CMD" ]] || infra_fail "auth-consuming command has no auth_budget.preflight_cmd"
  [[ -x scripts/worktree.sh ]] || infra_fail "auth-consuming command requires executable scripts/worktree.sh"
  wave_resource_run "$(basename "$log")" env WAVE="$WAVE" WAVE_GATE_CONFIG="$CFG" RALPH_STATE="$RALPH_STATE" FACTORY_PROJ="$PROJ" FACTORY_THEME="$THEME" \
    scripts/worktree.sh with-shared-lock -- bash -c '
      source "$7"
      set +e
      bash -c "$1" >"$2" 2>&1
      hook_rc=$?
      set -e
      if grep -q "AUTH_BUDGET_EXHAUSTED" "$2" || [[ "$hook_rc" -eq "$3" ]]; then exit "$3"; fi
      [[ "$hook_rc" -eq 0 ]] || exit 74
      "${TIMEOUT_BIN[@]}" --foreground "$4" bash -c "$5" >"$6" 2>&1
    ' _ "$AUTH_PREFLIGHT_CMD" "$hook_log" "$AUTH_EXHAUSTED_RC" "$timeout_secs" "$command" "$log" "$SCRIPT_DIR/compat.sh"
  rc=$?
  return "$rc"
}

run_auth_budget_negative_control() {
  local preflight_log="${BASE}/5_progress/ralph-wave-${WAVE}-auth-preflight-negative-control.log"
  local evidence_log="${BASE}/5_progress/ralph-wave-${WAVE}-rate-limit-evidence-negative-control.log"
  local rc observed="configured preflight exhaustion"
  [[ -n "$AUTH_PREFLIGHT_CMD" ]] || infra_fail "auth budget negative control requires auth_budget.preflight_cmd" 73
  [[ -x scripts/worktree.sh ]] || infra_fail "auth budget negative control requires executable scripts/worktree.sh" 73
  init_ralph_state

  set +e
  env FACTORY_AUTH_BUDGET_NEGATIVE_CONTROL=1 WAVE="$WAVE" WAVE_GATE_CONFIG="$CFG" RALPH_STATE="$RALPH_STATE" FACTORY_PROJ="$PROJ" FACTORY_THEME="$THEME" \
    scripts/worktree.sh with-shared-lock -- bash -c "$AUTH_PREFLIGHT_CMD" >"$preflight_log" 2>&1
  rc=$?
  set -e
  if ! grep -q 'AUTH_BUDGET_EXHAUSTED' "$preflight_log" && [[ "$rc" -ne "$AUTH_EXHAUSTED_RC" ]]; then
    infra_fail "auth budget negative control did not make preflight_cmd report exhaustion (rc=${rc})" 73
  fi

  if [[ -n "$AUTH_RATE_LIMIT_EVIDENCE_CMD" ]]; then
    set +e
    env FACTORY_AUTH_BUDGET_NEGATIVE_CONTROL=1 WAVE="$WAVE" WAVE_GATE_CONFIG="$CFG" RALPH_STATE="$RALPH_STATE" FACTORY_PROJ="$PROJ" FACTORY_THEME="$THEME" \
      AC_ID="negative-control" AC_LOG="$preflight_log" \
      scripts/worktree.sh with-shared-lock -- bash -c "$AUTH_RATE_LIMIT_EVIDENCE_CMD" >"$evidence_log" 2>&1
    rc=$?
    set -e
    [[ "$rc" -eq 0 ]] || infra_fail "auth budget negative control rate_limit_evidence_cmd failed with exit ${rc}" 74
    grep -q '[^[:space:]]' "$evidence_log" || infra_fail "auth budget negative control rate_limit_evidence_cmd produced no evidence" 74
    observed+=" and rate-limit evidence"
  fi

  infra_fail "auth budget negative control observed ${observed}" "$AUTH_EXHAUSTED_RC"
}

if [[ "$AUTH_BUDGET_NEGATIVE_CONTROL" == true ]]; then run_auth_budget_negative_control; fi

# advisory_severities classifies every open ledger finding, not just CodeRabbit's: it is honored whenever present, so
# switching CodeRabbit on or off never changes which severities block a wave. It stays required while CodeRabbit is
# enabled (an explicit per-wave decision); without it the ledger check is strict (every open finding blocks).
if jq -e "${WAVE_KEY} | has(\"advisory_severities\")" "$CFG" >/dev/null; then
  jq -e "${WAVE_KEY}.advisory_severities | type == \"array\"" "$CFG" >/dev/null || fail "advisory_severities must be an array"
  ADVISORY_JSON=$(jq -c "${WAVE_KEY}.advisory_severities | map(ascii_downcase)" "$CFG")
  ADVISORY_LABEL=$(jq -r "${WAVE_KEY}.advisory_severities | if length==0 then \"none\" else join(\",\") end" "$CFG")
elif [[ "$CODERABBIT_ENABLED" == true ]]; then
  fail "advisory_severities missing"
else
  ADVISORY_JSON='[]'; ADVISORY_LABEL=none
fi
VERIFIED_HEAD=$(git rev-parse --verify HEAD)
# The config hash covers the whole gate config (ACs, regressions, static checks, coverage) and the Node runtime: a different
# `node -v` never takes over a result recorded under another runtime.
CONFIG_HASH=$(printf '%s\nnode=%s\n' "$(git hash-object "$CFG")" "$(node -v 2>/dev/null || true)" | git hash-object --stdin)

# Content fingerprint of the committed code: the HEAD tree minus the PROJ's generated artifacts (progress, review output,
# context bundles, ledgers, state, the event log). Evidence is keyed on it instead of on the commit id, so a commit that only adds
# evidence, a ledger entry or a compiled context file does not invalidate green results for identical code.
code_listing() {
  git -c core.quotepath=off ls-tree -r HEAD | awk -F'\t' -v b="${BASE}/" '
    index($2, b) == 1 { r = substr($2, length(b) + 1)
      if (r ~ /^(5_progress|context|logs)\// || r == "state.json" || r ~ /^\.findings\.lock(\/|$|\.stale-)/ || r ~ /(^|\/)findings\.json$/) next }
    { print }'
}
CODE_LISTING=$(code_listing)
CODE_FP=$(printf '%s\n' "$CODE_LISTING" | git hash-object --stdin)

# Fingerprint of the declared inputs of one regression suite: every file under the listed repo-relative paths plus the
# root-level dependency, runtime and test-runner files (lockfiles, package.json, tsconfig*, vitest/vite/jest/babel config,
# .nvmrc ...). An input matching no committed file fails the gate: a typo must never freeze the fingerprint.
input_fingerprint() {
  local inputs="$1" prefix prefixes
  prefixes=$(jq -r '.[] | sub("/(\\*\\*)?$"; "") | sub("^\\./"; "")' <<<"$inputs")
  while IFS= read -r prefix; do
    [[ -n "$prefix" ]] || fail "regression inputs must not contain an empty path"
    [[ "$prefix" == . ]] && continue
    printf '%s\n' "$CODE_LISTING" | awk -F'\t' -v pre="$prefix" '$2 == pre || index($2, pre "/") == 1 { f = 1; exit } END { exit !f }' \
      || fail "regression input '${prefix}' matches no committed file (inputs are repo-relative paths, no globs)"
  done <<<"$prefixes"
  # prefixes holds one path per line: through the environment, since BSD awk rejects a newline in a -v value
  printf '%s\n' "$CODE_LISTING" | PREFIXES="$prefixes" awk -F'\t' '
    BEGIN { n = split(ENVIRON["PREFIXES"], P, "\n") }
    { p = $2
      keep = (p ~ /^(package\.json|package-lock\.json|npm-shrinkwrap\.json|pnpm-lock\.yaml|pnpm-workspace\.yaml|yarn\.lock|bun\.lockb?|\.nvmrc|\.node-version|\.tool-versions|\.npmrc|tsconfig[^\/]*\.json|(vitest|vite|jest|babel)\.[^\/]*|\.babelrc[^\/]*)$/)
      for (i = 1; i <= n && !keep; i++) if (P[i] == "." || p == P[i] || index(p, P[i] "/") == 1) keep = 1
      if (keep) print }' | git hash-object --stdin
}
# The final wave never takes results over from an earlier wave.
LAST_WAVE=true
[[ ! -f "${BASE}/3-4_plan/PROJ-${PROJ}-wave-$((WAVE+1))-plan.md" ]] || LAST_WAVE=false
assert_clean_worktree

# Pre-checks: verdicts that depend only on the committed HEAD and the ledger, so they fail in seconds instead of after
# the test stages. Nothing the stages do can change them (HEAD is verified, only the review adds findings, and it adds).
# --ac-only certifies nothing and skips them.
LEDGER_AVAILABLE=false
if [[ -f scripts/findings.mjs ]] && command -v node >/dev/null; then LEDGER_AVAILABLE=true; fi
count_open_blocking() {
  node scripts/findings.mjs list "$PROJ" "$THEME" | jq --argjson advisory "$ADVISORY_JSON" '[.findings[] | select(.status=="open") | .severity as $s | select(($advisory | index($s) | not))] | length'
}
# Files of a review range that count as reviewed code: generated evidence (progress, review output, ledgers, event log) is not.
count_review_files() {
  local range_base="$1" changed n=0
  while IFS= read -r changed; do
    case "$changed" in "$BASE/5_progress/"*|"$BASE/logs/"*|"$BASE/findings.json"|"$BASE/"*/findings.json) continue ;; esac
    n=$((n+1))
  done < <(git diff --name-only "${range_base}..HEAD")
  echo "$n"
}

# Which range does this attempt's CodeRabbit review cover? Sets REVIEW_MODE (full | fix), REVIEW_BASE and
# REVIEW_LABEL (printed in the gate output and the PASSED block, so the range is auditable).
#   full: WAVE_BASE..HEAD, as for the first attempt of a wave and whenever anything is doubtful (a loud line says why).
#   fix:  <last reviewed commit>..HEAD, only on a retry whose previous review COMPLETED and was ingested into the ledger.
# An empty fix diff (only evidence changed since the last review) is doubtful too and gets the full review: the gate never
# certifies on "nothing to review".
# The verdict never depends on the range: it is decided by the cumulative ledger (pre-check and after ingestion), where the
# findings of the earlier review stay open until someone fixes, defers or accepts them.
# The record (REVIEW_RECORD) is written only after a completed, ingested review, so a timed-out, crashed, unauthenticated
# or half-ingested review leaves the old record (or none) and the next attempt covers the whole span again.
REVIEW_RECORD="${BASE}/5_progress/coderabbit-wave-${WAVE}-reviewed.json"
REVIEW_MODE=full; REVIEW_BASE=""; REVIEW_LABEL=""
# Everything that changes WHAT gets reviewed or HOW: wave base, the whole gate config (conservative: any edit invalidates),
# the CodeRabbit config files that hold path filters and instructions, and the version of the evidence-exclusion rules above.
review_scope_fingerprint() {
  local f
  { echo "scope-rules:1"; echo "base:${WAVE_BASE}"; echo "config:${CONFIG_HASH}"
    for f in .coderabbit.yaml .coderabbit.yml; do
      if [[ -f "$f" ]]; then echo "${f}:$(git hash-object "$f")"; else echo "${f}:absent"; fi
    done; } | git hash-object --stdin
}
decide_review_range() {
  local why="" last="" fp
  REVIEW_MODE=full; REVIEW_BASE="$WAVE_BASE"
  [[ ! -d "$REVIEW_RECORD" ]] || fail "review record path ${REVIEW_RECORD} is a directory; remove it so the gate can record its reviews"
  if [[ "$LEDGER_AVAILABLE" != true ]]; then
    why="no findings ledger available: a narrow review could not inherit the earlier review's findings"
  elif [[ ! -e "$REVIEW_RECORD" && ! -L "$REVIEW_RECORD" ]]; then
    REVIEW_LABEL="full wave ${WAVE_BASE:0:12}..${VERIFIED_HEAD:0:12}"
    echo "   ✓ CodeRabbit range: FULL WAVE (first completed review of wave ${WAVE}; no review record yet)"
    return 0
  elif ! jq -e 'type=="object" and .version==1 and (.reviewed_head|type=="string" and test("^[0-9a-f]{40}$")) and (.scope_fingerprint|type=="string" and length>0) and .completed==true' "$REVIEW_RECORD" >/dev/null 2>&1; then
    why="review record ${REVIEW_RECORD} is empty or unreadable"
  else
    last=$(jq -r '.reviewed_head' "$REVIEW_RECORD"); fp=$(review_scope_fingerprint)
    if ! git cat-file -e "${last}^{commit}" 2>/dev/null; then why="last reviewed commit ${last:0:12} does not exist in this repository"
    elif ! git merge-base --is-ancestor "$last" HEAD 2>/dev/null; then why="last reviewed commit ${last:0:12} is not an ancestor of HEAD (history rewritten)"
    elif ! git merge-base --is-ancestor "$WAVE_BASE" "$last" 2>/dev/null; then why="wave base ${WAVE_BASE:0:12} is not an ancestor of the last reviewed commit ${last:0:12}"
    elif [[ "$(jq -r '.scope_fingerprint' "$REVIEW_RECORD")" != "$fp" ]]; then why="wave base, gate config, .coderabbit.yaml or review scope rules changed since the last review"
    fi
  fi
  if [[ -n "$why" ]]; then
    REVIEW_LABEL="full wave ${WAVE_BASE:0:12}..${VERIFIED_HEAD:0:12}"; REVIEW_FALLBACK_REASON="$why"
    echo "   ⚠ CodeRabbit range: FULL WAVE ${WAVE_BASE:0:12}..HEAD instead of a fix-diff review — ${why}"
    return 0
  fi
  if [[ "$(count_review_files "$last")" -eq 0 ]]; then
    REVIEW_LABEL="full wave ${WAVE_BASE:0:12}..${VERIFIED_HEAD:0:12}"; REVIEW_FALLBACK_REASON="nothing reviewable changed since the last completed review (empty fix diff)"
    echo "   ⚠ CodeRabbit range: FULL WAVE ${WAVE_BASE:0:12}..HEAD instead of a fix-diff review — nothing reviewable changed since the completed review of ${last:0:12} (the fix diff would be empty)"
    return 0
  fi
  REVIEW_BASE="$last"; REVIEW_MODE=fix
  REVIEW_LABEL="fix diff ${last:0:12}..${VERIFIED_HEAD:0:12}"
  echo "   ✓ CodeRabbit range: FIX DIFF ${last:0:12}..${VERIFIED_HEAD:0:12} (retry; the previous review of ${last:0:12} completed and was ingested; its findings stay in the ledger and still block)"
}
# Open the round once config is validated, the tree is clean, and the Ralph lock is claimed — before Pre-checks,
# Selection, and Migration drift — so every stage shares one wall-clock boundary and early exits still record a round.
AC_COUNT=$(jq -r "${WAVE_KEY}.ac_commands | length" "$CFG")
[[ "$AC_COUNT" -gt 0 ]] || fail "no ac_commands defined"
CONFIGURED_AC_IDS=$(jq -c "${WAVE_KEY}.ac_commands | to_entries | map(if (.value | type) == \"object\" and ((.value.id // \"\") != \"\") then .value.id else \"legacy-\(.key + 1)\" end)" "$CFG")
if [[ -f "$RALPH_PID" ]]; then
  previous_pid=$(tr -cd '0-9' <"$RALPH_PID")
  if [[ -n "$previous_pid" ]] && kill -0 "$previous_pid" 2>/dev/null; then ralph_status; fail "Ralph already running"; fi
  rm -f "$RALPH_PID"
fi
init_ralph_state
printf '%s\n' "$$" >"$RALPH_PID"; OWNS_RALPH=true; heartbeat
LAST_AUTH="${BASE}/5_progress/ralph-wave-${WAVE}.auth-last"
WAVE_ID="PROJ-${PROJ}-w${WAVE}"
# Failed results live only for this invocation; never suppress a recovery retry.
PASS_ID="$(now_ms)-$$"
ROUND_ID="rnd_${PASS_ID}"
export FACTORY_GATE_ROUND_ID="$ROUND_ID"
ROUND_OPEN=true

if [[ "$AC_ONLY" != true ]]; then
  step "Pre-checks: ledger and review scope (seconds; before any test stage)"
  if [[ "$LEDGER_AVAILABLE" == true ]]; then
    PRE_BLOCKING=$(count_open_blocking)
    [[ "$PRE_BLOCKING" -eq 0 ]] || fail "${PRE_BLOCKING} cumulative/current open blocking finding(s) already in the ledger (advisory: ${ADVISORY_LABEL}); fix, defer or accept them first — no test stage can clear them"
  fi
  if [[ "$CODERABBIT_ENABLED" == true ]]; then
    command -v coderabbit >/dev/null || fail "coderabbit not installed"
    resolve_wave_base
    # The 150-file limit applies to the WHOLE wave scope (WAVE_BASE..HEAD), also on a retry that will only review the fix
    # diff. Reasons (conservative on purpose): the limit is a sanity check that the wave is of reviewable size and that its
    # base tag is not stale; it must not depend on how many retries happened or which commit the last review covered, and a
    # wave that grew past it must be split no matter how small the latest fix is.
    FILES_CHANGED=$(count_review_files "$WAVE_BASE"); CR_FILES_IN_SCOPE="$FILES_CHANGED"
    [[ "$FILES_CHANGED" -le 150 ]] || fail "CodeRabbit scope ${FILES_CHANGED} exceeds 150 files (${WAVE_BASE:0:12}..HEAD, evidence excluded); split the wave or re-tag its base"
    echo "   ✓ CodeRabbit scope ${FILES_CHANGED} files, ledger clean"
    decide_review_range; CR_MODE="$REVIEW_MODE"
  fi
fi
echo "=== Wave ${WAVE} Completion Gate — current ACs + declared regressions (PROJ-${PROJ}-${THEME}) ==="

step "0/6 Scenario selection preflight"
while IFS= read -r entry; do
  label=$(jq -r '.label' <<<"$entry")
  check=$(jq -r '.selection_check_cmd' <<<"$entry")
  [[ -n "$check" && "$check" != null ]] || fail "regression ${label}: selection_check_cmd must be non-empty"
  log="${BASE}/5_progress/ralph-wave-${WAVE}-selection-$(jq -r '.index' <<<"$entry").log"
  selection_rc=0
  wave_resource_run "selection check" "${TIMEOUT_BIN[@]}" --foreground "$BROWSER_TIMEOUT" bash -c "$check" >"$log" 2>&1 || selection_rc=$?
  [[ "$selection_rc" -eq 0 ]] || fail "scenario selection preflight failed for ${label} rc=${selection_rc} (log: $log)"
  [[ $(selected_count "$log") -gt 0 ]] || fail "scenario selection preflight: ${label} selected no tests (log: $log)"
done < <(jq -c "${WAVE_KEY}.regression_commands | to_entries[] | select(.value | has(\"selection_check_cmd\")) | .value + {index:.key}" "$CFG")
# Advisory only: existing runs keep their paths and evidence history.
while IFS= read -r file; do
  [[ -f "$file" ]] || continue
  lines=$(wc -l <"$file")
  [[ "$lines" -le 800 ]] || echo "⚠ test file ${file}: ${lines} lines (>800); consider splitting at a planned boundary"
done < <(jq -r "[${WAVE_KEY}.ac_commands[]?.test_files[]?, ${WAVE_KEY}.regression_commands[]?.test_files[]?] | unique[]" "$CFG")

# Every wave re-trusts the ONE shared local Supabase DB; another worktree of
# this repo may have advanced its schema since this worktree last checked
# (with-shared-lock only serializes concurrent migrations, not this
# sequential drift). P0 preflight checked this once at PROJ start; re-check
# here since a wave gate can run long after that, in a repo already advanced
# by another worktree.
if [[ -d supabase/migrations ]]; then
  if [[ -x scripts/migration-drift-check.sh ]]; then
    step "Migration drift check"
    scripts/migration-drift-check.sh "$PROJ" "$THEME" \
      || fail "local Supabase DB has migrations this worktree's supabase/migrations/ doesn't (see message above) — run \`supabase db reset\` from this worktree"
  else
    fail "supabase/migrations/ present but scripts/migration-drift-check.sh is missing (copy the beerfac_5_implementing helper set into scripts/)"
  fi
fi

step "1/6 Ralph: current AC verification"

# What earlier rounds left for each configured AC, matched on id AND command (never on the index alone, so an edited or
# reordered config cannot mix records up): failed | passed | none. A record that is missing or of another status counts as none.
# Unreadable evidence yields no history at all (a warning, never a guess). Used to report and to order ACs.
AC_PRIOR=(); AC_IDS=(); PREVIOUSLY_FAILED=(); PRIOR_READABLE=true
load_prior_states() {
  local acs state id i
  acs=$(jq -c "${WAVE_KEY}.ac_commands" "$CFG")
  if ! jq -e '(.commands // []) | type=="array" and all(.[]; type=="object")' "$RALPH_STATE" >/dev/null 2>&1; then
    PRIOR_READABLE=false
    echo "   ⚠ AC records in ${RALPH_STATE} are unreadable — no failure history is used (plan order, nothing deferred)"
    return 0
  fi
  while IFS=$'\t' read -r state id; do
    AC_PRIOR+=("$state"); AC_IDS+=("$id")
  done < <(jq -r --argjson acs "$acs" '
    (.commands // []) as $c
    | $acs | to_entries[]
    | (.value | if type=="object" then {id:(.id // null), command:(.command // null)} else {id:null,command:null} end) as $k
    | ([$c[] | select(.id==$k.id and .command==$k.command)] | sort_by(.updated_at // "") | last) as $r
    | (if $r==null then "none"
       elif ($r.status | IN("failed","failed_empty_selection","stalled","rate_limited")) then "failed"
       elif $r.status=="passed" then "passed" else "none" end) + "\t" + ($k.id // "")' "$RALPH_STATE")
  for ((i=0; i<${#AC_PRIOR[@]}; i++)); do [[ "${AC_PRIOR[$i]}" != failed ]] || PREVIOUSLY_FAILED+=("${AC_IDS[$i]}"); done
  PREVIOUSLY_FAILED_JSON=$(jq -nc '$ARGS.positional' --args ${PREVIOUSLY_FAILED[@]+"${PREVIOUSLY_FAILED[@]}"})
}
load_prior_states

# Fail-first ORDER (never a selection): ACs that were red in an earlier round run first, then ACs without a usable record,
# then ACs that were green, each group in plan order. Every AC still runs or is reused exactly as before, so the order cannot
# change a verdict; it only puts the red ACs first in the log (it saves no wall time on its own). Anything unclear = plan order.
# The index stays the plan position: record_ac and the ac-<index+1> log names do not depend on the order.
AC_ORDER=()
if [[ "$PRIOR_READABLE" == true && "${#AC_PRIOR[@]}" -eq "$AC_COUNT" ]]; then
  for class in failed none passed; do
    for ((i=0; i<AC_COUNT; i++)); do [[ "${AC_PRIOR[$i]}" != "$class" ]] || AC_ORDER+=("$i"); done
  done
else
  [[ "$PRIOR_READABLE" != true ]] || echo "   ⚠ AC history does not match the ${AC_COUNT} configured ACs — plan order"
  for ((i=0; i<AC_COUNT; i++)); do AC_ORDER+=("$i"); done
fi
if [[ "${#PREVIOUSLY_FAILED[@]}" -gt 0 ]]; then
  order_text=""; for i in "${AC_ORDER[@]}"; do order_text+="${order_text:+, }${AC_IDS[$i]}"; done
  echo "   ↳ fail-first order: ${order_text} (red in an earlier round: $(IFS=,; echo "${PREVIOUSLY_FAILED[*]}" | sed 's/,/, /g'))"
fi

# Deferral after a red AC (opt-in via ac_only_defer_after_red, default off). Only a --ac-only RERUN can defer: a previously red AC
# (matched on id and command) must exist and the history must be readable. Once a previously red AC is red again, the ACs that
# were NOT red before and are not cached are recorded as `deferred` (never run, never passed) instead of being executed; cached
# passes are still taken for free, other previously red ACs still run so their failures stay bundled, static checks stay
# skipped and the round fails. The pass that clears every previously red AC runs the rest in the same invocation.
DEFER_POSSIBLE=false; DEFER_ACTIVE=false
if [[ "$AC_ONLY" == true && "$DEFER_AFTER_RED" == true && "$PRIOR_READABLE" == true && "${#PREVIOUSLY_FAILED[@]}" -gt 0 && "${#AC_PRIOR[@]}" -eq "$AC_COUNT" ]]; then DEFER_POSSIBLE=true; fi

for index in "${AC_ORDER[@]}"; do
  # Previously red ACs come first (fail-first order), so the first other AC sees whether one of them is red again.
  if [[ "$DEFER_POSSIBLE" == true && "$DEFER_ACTIVE" == false && "$AC_ONLY_FAILED" == true && "${AC_PRIOR[$index]}" != failed ]]; then DEFER_ACTIVE=true; fi
  entry=$(jq -c "${WAVE_KEY}.ac_commands[$index]" "$CFG")
  if [[ $(jq -r type <<<"$entry") == string ]]; then
    fail "legacy string entries are unsupported; replace each with {id, task, command, test_files, auth_consuming}"
  else
    command=$(jq -r '.command // empty' <<<"$entry"); id=$(jq -r ".id // \"legacy-$((index+1))\"" <<<"$entry")
    task=$(jq -r '.task // empty' <<<"$entry"); tests=$(jq -c '.test_files // []' <<<"$entry"); auth=$(jq -r '.auth_consuming // false' <<<"$entry")
  fi
  [[ -n "$command" && -n "$id" ]] || fail "AC $((index+1)) has empty id/command"
  AC_VISITED+=("$id")
  [[ "$auth" == true || "$auth" == false ]] || fail "AC ${id} auth_consuming must be boolean"
  if jq -e 'has("external_dependency")' <<<"$entry" >/dev/null; then
    jq -e '.external_dependency | type=="object" and all(.reason,.decided_by,.decided_at,.check_command; type=="string" and test("\\S"))' <<<"$entry" >/dev/null \
      || fail "AC ${id}: external_dependency requires reason, decided_by, decided_at, check_command"
    jq -e '.test_files | type=="array" and length>0 and all(.[]; type=="string" and test("\\S"))' <<<"$entry" >/dev/null \
      || fail "AC ${id}: external dependency requires retained test_files"
    while IFS= read -r file; do
      [[ -f "$file" ]] || fail "AC ${id}: external dependency must retain test file $file"
    done < <(jq -r '.test_files[]' <<<"$entry")
    log="${BASE}/5_progress/ralph-wave-${WAVE}-ac-$((index+1))-dependency.log"
    check=$(jq -r '.external_dependency.check_command' <<<"$entry")
    set +e
    wave_resource_run "dependency check" "${TIMEOUT_BIN[@]}" --foreground "$AC_TIMEOUT" bash -c "$check" >"$log" 2>&1
    dependency_rc=$?
    set -e
    assert_verified_head; assert_clean_worktree
    case "$dependency_rc" in
      0) ;; # Check readiness before cache lookup; external state may have changed.
      76)
        record_ac "$index" "$id" "$task" "$command" "$tests" "$auth" 0 76 0 blocked_external "$log" "$VERIFIED_HEAD"
        EXTERNAL_BLOCKED=true
        echo "   ⏸ AC ${id}: $(jq -r '.external_dependency.reason' <<<"$entry")"
        continue ;;
      *) infra_fail "external dependency check for AC ${id} failed rc=${dependency_rc} (log: $log)" 74 ;;
    esac
  fi
  cached=$(jq -c --arg command "$command" --arg head "$VERIFIED_HEAD" --arg fp "$CODE_FP" --arg config "$CONFIG_HASH" --argjson tests "$tests" --argjson auth "$auth" '
    [.commands[]? | select(.command==$command and .test_files==$tests and .auth_consuming==$auth and .config_hash==$config and (if has("code_fp") then .code_fp==$fp else .verified_head==$head end) and .status=="passed" and .rc==0 and ((.selected|type)=="number") and .selected>0)][0] // empty' "$RALPH_STATE")
  # An external prerequisite can change without a commit; always rerun its AC.
  if jq -e 'has("external_dependency")' <<<"$entry" >/dev/null; then cached=""; fi
  if [[ -n "$cached" && -f $(jq -r '.log // empty' <<<"$cached") ]]; then
    assert_verified_head
    record_ac "$index" "$id" "$task" "$command" "$tests" "$auth" "$(jq -r '.attempts' <<<"$cached")" 0 "$(jq -r '.selected' <<<"$cached")" passed "$(jq -r '.log' <<<"$cached")" "$VERIFIED_HEAD" 0 true
    echo "   ✓ AC ${id} command already green for this code (fingerprint ${CODE_FP:0:12}) at ${VERIFIED_HEAD}; reused"
    continue
  fi
  failed=$(jq -c --arg pass "$PASS_ID" --arg command "$command" --argjson tests "$tests" --argjson auth "$auth" '
    [.commands[]? | select(.pass_id==$pass and .command==$command and .test_files==$tests and .auth_consuming==$auth and (.status=="failed" or .status=="failed_empty_selection" or .status=="stalled"))][0] // empty' "$RALPH_STATE")
  if [[ "$AC_ONLY" == true && -n "$failed" ]]; then
    assert_verified_head; assert_clean_worktree
    record_ac "$index" "$id" "$task" "$command" "$tests" "$auth" "$(jq -r '.attempts' <<<"$failed")" "$(jq -r '.rc' <<<"$failed")" "$(jq -r '.selected' <<<"$failed")" "$(jq -r '.status' <<<"$failed")" "$(jq -r '.log' <<<"$failed")" "$VERIFIED_HEAD" 0 true
    AC_ONLY_FAILED=true
    echo "   ✗ AC ${id} shares a failed command from this pass (log: $(jq -r '.log' <<<"$failed"))"
    continue
  fi
  if [[ "$DEFER_ACTIVE" == true && "${AC_PRIOR[$index]}" != failed ]]; then
    assert_verified_head; assert_clean_worktree
    record_ac "$index" "$id" "$task" "$command" "$tests" "$auth" "$(jq -r --arg id "$id" '[.commands[]? | select(.id==$id)][0].attempts // 0' "$RALPH_STATE")" -1 0 deferred "" "$VERIFIED_HEAD"
    echo "   ⏭ AC ${id} deferred, NOT run — a previously red AC is red again (ac_only_defer_after_red); it runs once those are green"
    continue
  fi
  if [[ "$auth" == true && "$AUTH_PACING_SECONDS" -gt 0 && -f "$LAST_AUTH" ]]; then
    last=$(tr -cd '0-9' <"$LAST_AUTH"); [[ ${#last} -ge 13 ]] || last=$((last * 1000))
    wait_for=$(( (AUTH_PACING_SECONDS * 1000 - ($(now_ms) - last) + 999) / 1000 ))
    if [[ "$wait_for" -gt 0 ]]; then sleep_with_heartbeat "$wait_for"; AUTH_PACING_SLEPT=$((AUTH_PACING_SLEPT + wait_for)); fi
  fi
  attempts=$(jq -r --arg id "$id" '[.commands[]? | select(.id==$id)][0].attempts // 0' "$RALPH_STATE")
  for retry in 1 2; do
    attempts=$((attempts+1))
    # Skip retained logs (e.g. after the state JSON was archived): old evidence stays untouched.
    while [[ -e "${BASE}/5_progress/ralph-wave-${WAVE}-ac-$((index+1))-attempt-${attempts}.log" ]]; do attempts=$((attempts+1)); done
    log="${BASE}/5_progress/ralph-wave-${WAVE}-ac-$((index+1))-attempt-${attempts}.log"; hook_log="${log%.log}-auth-preflight.log"; rate_limit_log="${log%.log}-rate-limit-evidence.log"
    [[ "$auth" == true ]] && now_ms >"$LAST_AUTH"
    heartbeat; ac_started=$SECONDS; set +e; run_test_command "$auth" "$command" "$AC_TIMEOUT" "$log" "$hook_log"; rc=$?; set -e; ac_dur=$((SECONDS - ac_started)); selected=$(selected_count "$log"); heartbeat
    if [[ "$rc" -eq 73 ]] || { [[ "$rc" -ne 0 ]] && grep -q '^FACTORY_LOCK_TIMEOUT ' "$log" "$hook_log" 2>/dev/null; }; then
      infra_fail "shared-resource lock unavailable for AC ${id} (log: $log; preflight: $hook_log)" 73
    fi
    [[ "$rc" -eq 74 ]] && infra_fail "auth-budget preflight failed for AC ${id} (log: $hook_log)" 74
    if [[ "$auth" == true ]] && { [[ "$rc" -eq "$AUTH_EXHAUSTED_RC" ]] || grep -q 'AUTH_BUDGET_EXHAUSTED' "$log" "$hook_log" 2>/dev/null; }; then infra_fail "auth budget exhausted before/during AC ${id}" "$AUTH_EXHAUSTED_RC"; fi
    [[ "$rc" -eq 124 ]] || warn_headroom "AC ${id}" "$ac_dur" "$AC_TIMEOUT"
    if [[ "$rc" -eq 0 && "$selected" -gt 0 ]]; then record_ac "$index" "$id" "$task" "$command" "$tests" "$auth" "$attempts" 0 "$selected" passed "$log" "$VERIFIED_HEAD" "$ac_dur"; break; fi
    if [[ "$rc" -eq 0 ]]; then
      record_ac "$index" "$id" "$task" "$command" "$tests" "$auth" "$attempts" 0 0 failed_empty_selection "$log" "$VERIFIED_HEAD" "$ac_dur"
      if [[ "$AC_ONLY" == true ]]; then AC_ONLY_FAILED=true; break; else fail "AC ${id} selected 0 tests"; fi
    fi
    if [[ "$rc" -eq 124 ]]; then
      record_ac "$index" "$id" "$task" "$command" "$tests" "$auth" "$attempts" "$rc" "$selected" stalled "$log" "$VERIFIED_HEAD" "$ac_dur"
      if [[ "$AC_ONLY" == true ]]; then AC_ONLY_FAILED=true; break; else fail "AC ${id} timed out"; fi
    fi
    rate_limited=false
    provider_rate_limited "$log" && rate_limited=true
    if [[ "$rate_limited" == false && "$auth" == true && -n "$AUTH_RATE_LIMIT_EVIDENCE_CMD" ]]; then
      set +e
      wave_resource_run "rate-limit evidence" env WAVE="$WAVE" WAVE_GATE_CONFIG="$CFG" RALPH_STATE="$RALPH_STATE" AC_ID="$id" AC_LOG="$log" \
        "${TIMEOUT_BIN[@]}" --foreground "$AC_TIMEOUT" bash -c "$AUTH_RATE_LIMIT_EVIDENCE_CMD" >"$rate_limit_log" 2>&1
      evidence_rc=$?
      if [[ "$evidence_rc" -eq 0 ]] && ! grep -q '[^[:space:]]' "$rate_limit_log"; then
        evidence_rc=74
        printf 'rate-limit evidence command exited 0 without evidence output\n' >>"$rate_limit_log"
      fi
      printf 'exit_code=%s\n' "$evidence_rc" >>"$rate_limit_log"
      set -e
      case "$evidence_rc" in 0) rate_limited=true ;; 1) ;; *) infra_fail "rate-limit evidence hook failed for AC ${id} rc=${evidence_rc} (log: $rate_limit_log)" "$evidence_rc" ;; esac
    fi
    if [[ "$rate_limited" == true && "$retry" -eq 1 ]]; then echo "   ↻ provider rate limit evidenced; pausing"; record_ac "$index" "$id" "$task" "$command" "$tests" "$auth" "$attempts" "$rc" "$selected" rate_limited "$log" "$VERIFIED_HEAD" "$ac_dur"; sleep_with_heartbeat "$RATE_LIMIT_BACKOFF_SECONDS"; RATE_LIMIT_RETRIES=$((RATE_LIMIT_RETRIES + 1)); RATE_LIMIT_SLEPT=$((RATE_LIMIT_SLEPT + RATE_LIMIT_BACKOFF_SECONDS)); continue; fi
    record_ac "$index" "$id" "$task" "$command" "$tests" "$auth" "$attempts" "$rc" "$selected" failed "$log" "$VERIFIED_HEAD" "$ac_dur"
    if [[ "$AC_ONLY" == true ]]; then AC_ONLY_FAILED=true; break; else fail "AC ${id} failed rc=${rc}, selected=${selected} (log: $log)"; fi
  done
  assert_verified_head
  assert_clean_worktree
done

# A deferred AC is never evidence of anything: it can only exist in a --ac-only round that is red.
if jq -e --arg pass "$PASS_ID" '[.commands[]? | select(.pass_id==$pass and .status=="deferred")] | length > 0' "$RALPH_STATE" >/dev/null; then
  [[ "$AC_ONLY" == true && "$AC_ONLY_FAILED" == true ]] || fail "internal error: an AC was deferred in a round without a red AC"
fi

# Static checks run last in the AC pass, once the ACs are green: a fix commit then reruns the
# ACs on the new HEAD, which proves behaviour was preserved. They run before build + CodeRabbit.
COMPLEXITY_CMD=$(jq -r '.complexity_cmd // empty' "$CFG")
ARCH_RULES_CMD=$(jq -r '.arch_rules_cmd // empty' "$CFG")
COMPLEXITY_LINE="skipped (not configured)"; ARCH_RULES_LINE="skipped (not configured)"
if [[ "$AC_ONLY_FAILED" == false && "$EXTERNAL_BLOCKED" == false && ( -n "$COMPLEXITY_CMD" || -n "$ARCH_RULES_CMD" ) ]]; then
  step "1b/6 Static checks: complexity + architecture rules"
  STATIC_FAILED=false
  if [[ -n "$COMPLEXITY_CMD" ]]; then
    if run_static_check complexity "complexity" "$COMPLEXITY_CMD" "$COMPLEXITY_TIMEOUT"; then COMPLEXITY_LINE="\`${COMPLEXITY_CMD}\` (${STATIC_COUNT} files)"; else STATIC_FAILED=true; fi
  else echo "   (complexity_cmd not configured — skipped)"; fi
  if [[ -n "$ARCH_RULES_CMD" ]]; then
    if run_static_check arch-rules "architecture rules" "$ARCH_RULES_CMD" "$ARCH_RULES_TIMEOUT"; then ARCH_RULES_LINE="\`${ARCH_RULES_CMD}\` (${STATIC_COUNT} files)"; else STATIC_FAILED=true; fi
  else echo "   (arch_rules_cmd not configured — skipped)"; fi
  if [[ "$STATIC_FAILED" == true ]]; then
    if [[ "$AC_ONLY" == true ]]; then AC_ONLY_FAILED=true; else fail "static check failed (output above; fix and rerun the gate)"; fi
  fi
elif [[ -n "$COMPLEXITY_CMD" || -n "$ARCH_RULES_CMD" ]]; then
  # Never silent: a skipped check is not a passed check.
  if [[ "$AC_ONLY_FAILED" == true ]]; then
    STATIC_SKIPPED_REASON=acs_red
    echo "   ⚠ Static checks (complexity / architecture rules) NOT evaluated: ACs are red; they run once every AC is green"
  else
    STATIC_SKIPPED_REASON=acs_blocked_external
    echo "   ⚠ Static checks (complexity / architecture rules) NOT evaluated: an AC is blocked on an external prerequisite"
  fi
fi

if [[ "$AC_ONLY" == true || "$EXTERNAL_BLOCKED" == true ]]; then
  rm -f "$RALPH_PID"; OWNS_RALPH=false
  status=complete; rc=0
  if [[ "$EXTERNAL_BLOCKED" == true ]]; then
    status=blocked_external; rc=76
    echo "⏸ Wave ${WAVE} BLOCKED EXTERNAL — retained ACs await prerequisites; no completion certificate"
  fi
  if [[ "$AC_ONLY_FAILED" == true ]]; then
    status=failed; rc=1
    # One bundle for the recovery worker: every red AC of this round with its own log, plus a failed static check.
    red_acs=$(jq -r --arg pass "$PASS_ID" '[.commands[]? | select(.pass_id==$pass and (.status=="failed" or .status=="failed_empty_selection" or .status=="stalled")) | "\(.id) (log \(.log))"] | join(", ")' "$RALPH_STATE")
    round_failed="$red_acs"
    deferred_acs=$(jq -r --arg pass "$PASS_ID" '[.commands[]? | select(.pass_id==$pass and .status=="deferred") | .id] | join(", ")' "$RALPH_STATE")
    if [[ -n "$deferred_acs" ]]; then round_failed+="${round_failed:+ }[deferred, NOT run: ${deferred_acs}]"; fi
    if [[ "${#STATIC_FAILED_KINDS[@]}" -gt 0 ]]; then round_failed+="${round_failed:+; }static check failed: $(IFS=', '; echo "${STATIC_FAILED_KINDS[*]}")"; fi
    echo "✗ Round failed: ${round_failed}"
  fi
  tmp=$(mktemp "${RALPH_STATE}.tmp.XXXXXX"); jq --arg status "$status" --arg updated "$(now_iso)" '.ralph_status=$status|.updated_at=$updated' "$RALPH_STATE" >"$tmp" && mv "$tmp" "$RALPH_STATE"
  exit "$rc"
fi

step "2/6 Declared broad regression suite"
REG_COUNT=$(jq -r "${WAVE_KEY}.regression_commands // [] | length" "$CFG"); REG_STAGE_REACHED=true
[[ "$REG_COUNT" -gt 0 ]] || fail "wave ${WAVE} has no declared broad regression_commands"
REG_CAP=$(jq -r '.resources.max_parallel_commands // 2' "$CFG"); [[ "$REG_CAP" =~ ^[1-9][0-9]*$ ]] || REG_CAP=1
REUSE_CACHE="${BASE}/5_progress/reuse-cache.jsonl"
REG_REUSED=(); REG_PIDS=(); REG_SOFT_FAILED=false; BATCH_WHY=""
R_LABEL=(); R_CMD=(); R_TESTS=(); R_AUTH=(); R_REQ=(); R_GROUP=(); R_INPUTS=(); R_KEY=(); R_FP=(); R_DONE=(); R_LOG=(); R_HOOK=(); R_RC=(); R_DUR=()

regression_log_path() {
  local index="$1" reg_attempt
  REG_LOG="${BASE}/5_progress/ralph-wave-${WAVE}-regression-$((index+1)).log"
  for reg_attempt in $(seq 2 1000); do [[ -e "$REG_LOG" ]] || break; REG_LOG="${BASE}/5_progress/ralph-wave-${WAVE}-regression-$((index+1))-attempt-${reg_attempt}.log"; done
  R_LOG[$index]="$REG_LOG"; R_HOOK[$index]="${REG_LOG%.log}-auth-preflight.log"
}

# Decides one executed regression: infrastructure verdicts first, then the evidence record and the pass/fail verdict.
# soft=true (one member of a concurrent batch) records a failure and flags it instead of exiting, so the members that
# passed are still recorded and a retry does not rerun them.
regression_finish() {
  local i="$1" rc="$2" soft="${3:-false}" selected why="" label log hook_log dur
  label="${R_LABEL[$i]}"; log="${R_LOG[$i]}"; hook_log="${R_HOOK[$i]}"; dur="${R_DUR[$i]:-null}"
  selected=$(selected_count "$log")
  [[ "$rc" -ne 77 ]] || infra_fail "host resources unavailable before regression ${label}; command not started" 77
  if [[ "$rc" -eq 73 ]] || { [[ "$rc" -ne 0 ]] && grep -q '^FACTORY_LOCK_TIMEOUT ' "$log" "$hook_log" 2>/dev/null; }; then
    infra_fail "shared-resource lock unavailable for regression ${label} (log: $log; preflight: $hook_log)" 73
  fi
  [[ "$rc" -ne 74 ]] || infra_fail "auth-budget preflight failed for regression ${label}" 74
  if [[ "${R_AUTH[$i]}" == true ]] && { [[ "$rc" -eq "$AUTH_EXHAUSTED_RC" ]] || grep -q 'AUTH_BUDGET_EXHAUSTED' "$log" "$hook_log" 2>/dev/null; }; then infra_fail "auth budget exhausted before/during regression ${label}" "$AUTH_EXHAUSTED_RC"; fi
  [[ "$rc" -eq 124 ]] || warn_headroom "$label" "$dur" "$AC_TIMEOUT"
  local reg_status=passed
  if [[ "$rc" -ne 0 ]]; then
    reg_status=failed; [[ "$rc" -ne 124 ]] || reg_status=stalled
    record_regression "$label" "${R_CMD[$i]}" "${R_TESTS[$i]}" "${R_AUTH[$i]}" "$rc" "$selected" failed "$log" "$VERIFIED_HEAD" "$dur"; why="regression ${label} failed rc=${rc}"
  elif [[ "${R_REQ[$i]}" == true && "$selected" -le 0 ]]; then
    reg_status=failed_empty_selection
    record_regression "$label" "${R_CMD[$i]}" "${R_TESTS[$i]}" "${R_AUTH[$i]}" 0 0 failed_empty_selection "$log" "$VERIFIED_HEAD" "$dur"; why="regression ${label} selected 0 tests"
  fi
  REG_RUNS+=("$(jq -nc --arg label "$label" --arg status "$reg_status" --argjson d "$dur" --argjson rc "$rc" '{label:$label,status:$status,duration_seconds:$d,rc:$rc}')")
  if [[ -n "$why" ]]; then
    [[ "$soft" == true ]] || fail "$why"
    REG_SOFT_FAILED=true; [[ -n "$BATCH_WHY" ]] || BATCH_WHY="$why"; echo "   ✗ ${label} failed (rc=${rc})" >&2
    return 0
  fi
  record_regression "$label" "${R_CMD[$i]}" "${R_TESTS[$i]}" "${R_AUTH[$i]}" 0 "$selected" passed "$log" "$VERIFIED_HEAD" "$dur"
  if [[ -n "${R_INPUTS[$i]}" ]]; then
    jq -nc --arg k "${R_KEY[$i]}" --arg fp "${R_FP[$i]}" --arg label "$label" --arg wave "$WAVE" --arg head "$VERIFIED_HEAD" --arg log "$log" --argjson selected "$selected" --arg at "$(now_iso)" \
      '{entry_key:$k,input_fp:$fp,label:$label,wave:$wave,verified_head:$head,selected:$selected,log:$log,at:$at}' >>"$REUSE_CACHE"
  fi
  local took=""; [[ "$dur" == null ]] || took=" — $(fmt_duration "$dur")"
  if [[ "${R_REQ[$i]}" == true ]]; then echo "   ✓ ${label} (${selected} selected)${took}"; else echo "   ✓ ${label}${took}"; fi
}

run_regression_one() {
  local i="$1" rc started
  regression_log_path "$i"
  started=$SECONDS
  set +e; run_test_command "${R_AUTH[$i]}" "${R_CMD[$i]}" "$AC_TIMEOUT" "${R_LOG[$i]}" "${R_HOOK[$i]}"; rc=$?; set -e
  R_DUR[$i]=$((SECONDS - started))
  regression_finish "$i" "$rc"
  assert_verified_head
  assert_clean_worktree
}

# Independent suites of one parallel_group run side by side (at most max_parallel_commands; each takes one host slot
# through resource_run, so admission and memory limits still apply). Never auth-consuming commands.
run_regression_batch() {
  local i n rc pids=() labels=""
  REG_SOFT_FAILED=false; BATCH_WHY=""
  for i in "$@"; do
    regression_log_path "$i"; labels+="${R_LABEL[$i]}; "
    "${SETSID_BIN[@]}" bash -c "$TIMED_RESOURCE_RUN" _ "$SCRIPT_DIR/compat.sh" "${R_LOG[$i]}.duration" "$CFG" "$(basename "${R_LOG[$i]}")" "${TIMEOUT_BIN[@]}" --kill-after=5s "$AC_TIMEOUT" bash -c "${R_CMD[$i]}" >"${R_LOG[$i]}" 2>&1 &
    pids+=("$!"); REG_PIDS+=("$!")
  done
  echo "   ⇉ running concurrently: ${labels%; }"
  n=0
  for i in "$@"; do
    rc=0; wait "${pids[$n]}" || rc=$?; R_RC[$i]=$rc; R_DUR[$i]=$(read_duration "${R_LOG[$i]}.duration"); n=$((n+1))
  done
  REG_PIDS=()
  assert_verified_head; assert_clean_worktree
  for i in "$@"; do regression_finish "$i" "${R_RC[$i]}" true; done
  [[ "$REG_SOFT_FAILED" == false ]] || fail "$BATCH_WHY"
}

# Pass 1: read every entry and take over results that are still valid for this exact code (same wave, same
# fingerprint) or, with declared inputs, for these inputs (an earlier wave; never in the final wave).
for ((index=0; index<REG_COUNT; index++)); do
  entry=$(jq -c "${WAVE_KEY}.regression_commands[$index]" "$CFG")
  label=$(jq -r ".label // \"regression-$((index+1))\"" <<<"$entry"); command=$(jq -r '.command // empty' <<<"$entry")
  tests=$(jq -c '.test_files // []' <<<"$entry"); auth=$(jq -r '.auth_consuming // false' <<<"$entry"); require_selection=$(jq -r '.require_non_empty_selection // false' <<<"$entry")
  [[ -n "$command" ]] || fail "regression ${label} command is empty"
  reuse=$(jq -r '.reuse_passed // false' <<<"$entry")
  [[ "$reuse" == true || "$reuse" == false ]] || fail "regression ${label} reuse_passed must be boolean"
  [[ "$reuse" != true || "$auth" == false ]] || fail "regression ${label}: reuse_passed requires a non-auth deterministic command"
  group=$(jq -r '.parallel_group // empty' <<<"$entry")
  [[ -z "$group" || "$auth" == false ]] || fail "regression ${label}: parallel_group cannot run auth-consuming commands concurrently"
  inputs=""; input_fp=""; entry_key=""
  if jq -e 'has("inputs")' <<<"$entry" >/dev/null; then
    [[ "$reuse" == true ]] || fail "regression ${label}: inputs only applies with reuse_passed: true"
    inputs=$(jq -c '.inputs' <<<"$entry")
    jq -e 'type=="array" and length>0 and all(.[]; type=="string" and length>0 and (startswith("/")|not) and (test("(^|/)\\.\\.(/|$)")|not))' <<<"$inputs" >/dev/null \
      || fail "regression ${label}: inputs must be a non-empty array of repo-relative paths"
    input_fp=$(input_fingerprint "$inputs")
    # The key covers the whole declaration and the runtime: a changed command, selection, input list or Node version never reuses.
    entry_key=$(printf '%s\nnode=%s\n' "$(jq -S -c '{label,command,test_files,require_non_empty_selection,inputs}' <<<"$entry")" "$(node -v 2>/dev/null || true)" | git hash-object --stdin)
  fi
  R_LABEL[$index]="$label"; R_CMD[$index]="$command"; R_TESTS[$index]="$tests"; R_AUTH[$index]="$auth"; R_REQ[$index]="$require_selection"
  R_GROUP[$index]="$group"; R_INPUTS[$index]="$inputs"; R_KEY[$index]="$entry_key"; R_FP[$index]="$input_fp"; R_DONE[$index]=0
  [[ "$reuse" == true ]] || continue
  cached=$(jq -c --arg label "$label" --arg command "$command" --arg head "$VERIFIED_HEAD" --arg fp "$CODE_FP" --arg config "$CONFIG_HASH" --argjson tests "$tests" --argjson required "$require_selection" '
    [.regressions[]? | select(.label==$label and .command==$command and .test_files==$tests and .auth_consuming==false and .config_hash==$config and (if has("code_fp") then .code_fp==$fp else .verified_head==$head end) and .status=="passed" and .rc==0 and ((.selected|type)=="number") and ($required==false or .selected>0))][0] // empty' "$RALPH_STATE")
  if [[ -n "$cached" && -f $(jq -r '.log // empty' <<<"$cached") ]]; then
    echo "   ✓ ${label}: reused deterministic regression (same code, fingerprint ${CODE_FP:0:12}) at ${VERIFIED_HEAD}"
    record_regression "$label" "$command" "$tests" false 0 "$(jq -r '.selected' <<<"$cached")" passed "$(jq -r '.log' <<<"$cached")" "$VERIFIED_HEAD" 0 true
    REG_SAME+=("$label")
    R_DONE[$index]=1; assert_verified_head; assert_clean_worktree
    continue
  fi
  if [[ -n "$inputs" && "$LAST_WAVE" == false && -f "$REUSE_CACHE" ]]; then
    cached=$(jq -sc --arg k "$entry_key" --arg fp "$input_fp" --argjson required "$require_selection" '
      [.[] | select(.entry_key==$k and .input_fp==$fp and ((.selected|type)=="number") and ($required==false or .selected>0))] | last // empty' "$REUSE_CACHE" 2>/dev/null || true)
    if [[ -n "$cached" && -f $(jq -r '.log // empty' <<<"$cached") ]]; then
      echo "   ✓ ${label}: reused from wave $(jq -r '.wave' <<<"$cached") — declared inputs unchanged (fingerprint ${input_fp:0:12}; log $(jq -r '.log' <<<"$cached"))"
      record_regression "$label" "$command" "$tests" false 0 "$(jq -r '.selected' <<<"$cached")" passed "$(jq -r '.log' <<<"$cached")" "$VERIFIED_HEAD" 0 true
      REG_REUSED+=("${label} (wave $(jq -r '.wave' <<<"$cached"))")
      REG_CROSS+=("$(jq -c --arg label "$label" '{label:$label, wave:(.wave | tonumber? // .), input_fp}' <<<"$cached")")
      R_DONE[$index]=1; assert_verified_head; assert_clean_worktree
    fi
  fi
done

# Pass 2: run what is left, in plan order; entries of one parallel_group run together in chunks of REG_CAP.
for ((index=0; index<REG_COUNT; index++)); do
  [[ "${R_DONE[$index]}" != 1 ]] || continue
  members=("$index")
  if [[ -n "${R_GROUP[$index]}" ]]; then
    members=()
    for ((j=index; j<REG_COUNT; j++)); do
      if [[ "${R_DONE[$j]}" != 1 && "${R_GROUP[$j]}" == "${R_GROUP[$index]}" ]]; then members+=("$j"); fi
    done
  fi
  for ((chunk_start=0; chunk_start<${#members[@]}; chunk_start+=REG_CAP)); do
    chunk=("${members[@]:chunk_start:REG_CAP}")
    if [[ "${#chunk[@]}" -eq 1 ]]; then run_regression_one "${chunk[0]}"; else run_regression_batch "${chunk[@]}"; fi
    for j in "${chunk[@]}"; do R_DONE[$j]=1; done
  done
done
rm -f "$RALPH_PID"; OWNS_RALPH=false
tmp=$(mktemp "${RALPH_STATE}.tmp.XXXXXX"); jq --arg updated "$(now_iso)" '.ralph_status="complete"|.updated_at=$updated' "$RALPH_STATE" >"$tmp" && mv "$tmp" "$RALPH_STATE"

step "3/6 Browser smoke test"
ROUTES_JSON=$(jq -c --arg wave "$WAVE" '[.frontend.routes[]? | select((.wave|tostring)==$wave)]' "$CFG")
ROUTE_COUNT=$(jq 'length' <<<"$ROUTES_JSON"); ROUTES_STR=backend-only
if [[ "$ROUTE_COUNT" -eq 0 ]]; then echo "   (backend-only wave — skipped)"; else
  ROUTES_STR=$(jq -r '[.[].path]|join(" ")' <<<"$ROUTES_JSON")
  for ((index=0; index<ROUTE_COUNT; index++)); do
    route=$(jq -c ".[$index]" <<<"$ROUTES_JSON"); path=$(jq -r '.path' <<<"$route"); protected=$(jq -r '.protected // false' <<<"$route"); auth_state=$(jq -r '.auth_state // empty' <<<"$route")
    if [[ "$protected" == true && -z "$auth_state" ]]; then
      coverage=$(jq -c '.authenticated_e2e_test_files // []' <<<"$route")
      [[ $(jq 'length' <<<"$coverage") -gt 0 ]] || fail "protected route ${path} lacks auth_state or authenticated E2E coverage"
      jq -e --argjson coverage "$coverage" --arg head "$VERIFIED_HEAD" --arg fp "$CODE_FP" --arg config "$CONFIG_HASH" '
        ([.commands[]?, .regressions[]?] | map(select((if has("code_fp") then .code_fp==$fp else .verified_head==$head end) and .config_hash==$config and .status=="passed" and .rc==0 and ((.selected|type)=="number") and .selected>0)) | [.[].test_files[]?] | unique) as $files
        | ($coverage - $files | length)==0' "$RALPH_STATE" >/dev/null || fail "protected route ${path} lacks auth_state or successful authenticated E2E coverage"
      echo "   ✓ protected ${path}: covered by current-wave authenticated AC/regression"
    fi
  done
  SMOKE_ROUTES_JSON=$(jq -c '[.[] | select((.protected // false)==false or ((.auth_state // "")|length)>0)]' <<<"$ROUTES_JSON")
  SMOKE_COUNT=$(jq 'length' <<<"$SMOKE_ROUTES_JSON")
  if [[ "$SMOKE_COUNT" -eq 0 ]]; then
    echo "   (all protected routes covered by authenticated AC/regression — browser smoke skipped)"
  else
    command -v agent-browser >/dev/null || fail "agent-browser not installed but smoke routes are configured"
    command -v curl >/dev/null || fail "curl not installed but smoke routes are configured"
    DEV_URL=$(jq -r '.frontend.dev_url // "http://localhost:3000"' "$CFG"); DEV_CMD=$(jq -r '.frontend.dev_cmd // empty' "$CFG")
    READY_PATH=$(jq -r '.frontend.readiness.path // "/"' "$CFG"); READY_TIMEOUT=$(jq -r '.frontend.readiness.timeout_seconds // .timeouts.browser_seconds' "$CFG"); READY_INTERVAL=$(jq -r '.frontend.readiness.interval_seconds // 1' "$CFG")
    READY_URL="${DEV_URL%/}/${READY_PATH#/}"
    DEV_READY_S=0 # already serving: ready at once
    if ! curl -fsS --max-time 2 "$READY_URL" >/dev/null 2>&1; then
      [[ -n "$DEV_CMD" ]] || fail "dev server not ready at ${READY_URL} and frontend.dev_cmd is missing"
      DEV_READY_S=null; dev_started=$SECONDS
      DEV_LOG="${BASE}/5_progress/dev-server-wave-${WAVE}.log"
      resource_check "$CFG" "dev server" || { rc=$?; [[ "$rc" != 77 ]] || infra_fail "dev server resource admission failed" 77; exit "$rc"; }
      "${SETSID_BIN[@]}" bash -c "$DEV_CMD" >"$DEV_LOG" 2>&1 & DEV_PID=$!; DEV_PROCESS_GROUP=$SETSID_GROUP
      deadline=$(( $(date +%s) + READY_TIMEOUT ))
      until curl -fsS --max-time 2 "$READY_URL" >/dev/null 2>&1; do kill -0 "$DEV_PID" 2>/dev/null || fail "dev server exited before readiness (log: $DEV_LOG)"; [[ $(date +%s) -lt "$deadline" ]] || fail "dev server readiness timed out (log: $DEV_LOG)"; sleep "$READY_INTERVAL"; done
      DEV_READY_S=$((SECONDS - dev_started))
    fi
    for ((index=0; index<SMOKE_COUNT; index++)); do
      route=$(jq -c ".[$index]" <<<"$SMOKE_ROUTES_JSON"); path=$(jq -r '.path' <<<"$route"); auth_state=$(jq -r '.auth_state // empty' <<<"$route")
      [[ -z "$auth_state" || -f "$auth_state" ]] || fail "auth_state missing for ${path}: ${auth_state}"
      target="${DEV_URL%/}/${path#/}"; expected=$(jq -r '.expected_url // .path' <<<"$route"); [[ "$expected" =~ ^https?:// ]] || expected="${DEV_URL%/}/${expected#/}"
      expected_text=$(jq -r '.expected_text // empty' <<<"$route"); session="factory-wave-${WAVE}-route-${index}"
      browser=(agent-browser --session "$session"); [[ -z "$auth_state" ]] || browser+=(--state "$auth_state")
      BROWSER_SESSION="$session"
      run_with_timeout "$BROWSER_TIMEOUT" "smoke ${path}" "${browser[@]}" open "$target"
      actual=$(wave_resource_run browser "${TIMEOUT_BIN[@]}" --foreground "$BROWSER_TIMEOUT" "${browser[@]}" get url) || { rc=$?; [[ "$rc" != 77 ]] || infra_fail "browser resource admission failed" 77; fail "smoke ${path}: get url failed or timed out"; }; [[ "$actual" == "$expected" ]] || fail "smoke ${path} redirected/resolved to '${actual}', expected '${expected}'"
      text_out=$(wave_resource_run browser "${TIMEOUT_BIN[@]}" --foreground "$BROWSER_TIMEOUT" "${browser[@]}" snapshot) || { rc=$?; [[ "$rc" != 77 ]] || infra_fail "browser resource admission failed" 77; fail "smoke ${path}: snapshot failed or timed out"; }; [[ -z "$expected_text" ]] || grep -Fq "$expected_text" <<<"$text_out" || fail "smoke ${path} missing expected_text '${expected_text}'"
      wave_resource_run browser "${TIMEOUT_BIN[@]}" --foreground "$BROWSER_TIMEOUT" "${browser[@]}" errors >/dev/null || fail "browser errors or timeout on ${path}"
      "${TIMEOUT_BIN[@]}" --foreground "$BROWSER_TIMEOUT" "${browser[@]}" close >/dev/null 2>&1 || true
      BROWSER_SESSION=""
    done
  fi
fi
stop_dev_server
assert_verified_head; assert_clean_worktree

step "4/6 Component registry"
APP_ROOT="$(jq -r 'if (.app_root | type) == "string" then .app_root else "." end' "$CFG" 2>/dev/null || echo .)"
case "$APP_ROOT" in ''|/*|..|../*|*/..|*/../*) fail "invalid app_root '$APP_ROOT' in wave-gate-config.json" ;; esac
if [[ -f scripts/gen-component-registry.mjs && ( -d "$APP_ROOT/src/components" || -d "$APP_ROOT/src/features" ) ]]; then
  REG_ARGS=(); [[ "$APP_ROOT" == . ]] || REG_ARGS=("$APP_ROOT" --out docs/components.md)
  set +e; node scripts/gen-component-registry.mjs "${REG_ARGS[@]}" --check; REG_RC=$?; set -e
  [[ "$REG_RC" -eq 0 || "$REG_RC" -eq 3 ]] || fail "component registry out of date"
else echo "   (component registry unavailable/not applicable — skipped)"; fi

step "5–6/6 Build and CodeRabbit wave review (last so environmental smoke failures cost no review)"
BUILD_CMD=$(jq -r '.build_cmd // empty' "$CFG"); [[ -n "$BUILD_CMD" ]] || fail "build_cmd missing"
if [[ "$CODERABBIT_ENABLED" == true ]]; then
  resolve_wave_base # tool and scope were already checked in the pre-checks
else
  echo "⚠ CodeRabbit: DISABLED (opt-in, coderabbit.enabled is not true in wave-gate-config) — no automatic wave code review runs; build still runs"
fi
# An attempt number is free only if neither CodeRabbit nor build evidence uses it (a disabled run leaves only a build log).
attempt=1
while [[ -e "${BASE}/5_progress/coderabbit-wave-${WAVE}-attempt-${attempt}.jsonl" || -e "${BASE}/5_progress/coderabbit-wave-${WAVE}-attempt-${attempt}-normalized.jsonl" || -e "${BASE}/5_progress/build-wave-${WAVE}-attempt-${attempt}.log" ]]; do attempt=$((attempt+1)); done
CR_RAW="${BASE}/5_progress/coderabbit-wave-${WAVE}-attempt-${attempt}.jsonl"
CR_NORMALIZED="${BASE}/5_progress/coderabbit-wave-${WAVE}-attempt-${attempt}-normalized.jsonl"
BUILD_LOG="${BASE}/5_progress/build-wave-${WAVE}-attempt-${attempt}.log"
CR_STDERR="${BASE}/5_progress/coderabbit-wave-${WAVE}-attempt-${attempt}.stderr.log"
# Commands overlap when capacity permits; the coordinator checks results and writes the ledger.
# Without --foreground, timeout contains each command's children in its own group.
BUILD_INPUTS=$(node "$SCRIPT_DIR/quality.mjs" "$PROJ" "$THEME" snapshot)
started=$(date +%s)
COMMAND_CAP=$(jq -r '.resources.max_parallel_commands // 2' "$CFG")
"${SETSID_BIN[@]}" bash -c "$TIMED_RESOURCE_RUN" _ "$SCRIPT_DIR/compat.sh" "${BUILD_LOG}.duration" "$CFG" build "${TIMEOUT_BIN[@]}" --kill-after=5s "$BUILD_TIMEOUT" bash -c "$BUILD_CMD" >"$BUILD_LOG" 2>&1 & BUILD_PID=$!
BUILD_RC=0
if [[ "$COMMAND_CAP" == 1 ]]; then wait "$BUILD_PID" || BUILD_RC=$?; BUILD_PID=""; fi
if [[ "$CODERABBIT_ENABLED" == true ]]; then
  echo "   CodeRabbit range: ${REVIEW_LABEL} [${REVIEW_MODE}]"
  "${SETSID_BIN[@]}" bash -c "$TIMED_RESOURCE_RUN" _ "$SCRIPT_DIR/compat.sh" "${CR_RAW}.duration" "$CFG" review "${TIMEOUT_BIN[@]}" --kill-after=5s "$CODERABBIT_TIMEOUT" coderabbit review --agent --base-commit "$REVIEW_BASE" >"$CR_RAW" 2>"$CR_STDERR" & CR_PID=$!
fi
if [[ -n "$BUILD_PID" ]]; then wait "$BUILD_PID" || BUILD_RC=$?; BUILD_PID=""; fi
CR_RC=0
if [[ -n "$CR_PID" ]]; then wait "$CR_PID" || CR_RC=$?; CR_PID=""; fi
BUILD_DURATION=$(read_duration "${BUILD_LOG}.duration")
[[ "$CODERABBIT_ENABLED" != true ]] || CR_DURATION=$(read_duration "${CR_RAW}.duration")
[[ "$BUILD_RC" != 77 && "$CR_RC" != 77 ]] || infra_fail "build/review resource admission failed" 77
[[ "$BUILD_RC" -eq 124 ]] || warn_headroom "build" "$BUILD_DURATION" "$BUILD_TIMEOUT"
if [[ "$CODERABBIT_ENABLED" == true ]]; then
  echo "   Build exit ${BUILD_RC}; CodeRabbit exit ${CR_RC}; build/review phase $(( $(date +%s) - started ))s"
  [[ ! -s "$CR_STDERR" ]] || cat "$CR_STDERR" >&2
else
  echo "   Build exit ${BUILD_RC}; CodeRabbit DISABLED (not run); build phase $(( $(date +%s) - started ))s"
fi
assert_verified_head; assert_clean_worktree
[[ "$BUILD_RC" -ne 124 ]] || fail "build timed out (log: $BUILD_LOG)"
[[ "$BUILD_RC" -eq 0 ]] || { cat "$BUILD_LOG" >&2; fail "build failed with exit ${BUILD_RC} (log: $BUILD_LOG)"; }
node "$SCRIPT_DIR/quality.mjs" "$PROJ" "$THEME" record-build "$BUILD_LOG" "$VERIFIED_HEAD" "$BUILD_INPUTS"
if [[ "$CODERABBIT_ENABLED" == true ]]; then
  : >"$CR_NORMALIZED"
  if ! jq -c 'select(.type=="finding") | {source:"coderabbit",severity:((.severity // null)|if type=="string" then ascii_downcase | if .=="blocker" then "critical" elif .=="major" then "high" elif .=="minor" or .=="trivial" or .=="info" then "low" elif .=="moderate" then "medium" else . end else . end),category:(.category // null),summary:((.codegenInstructions // null)|if type=="string" then gsub("^(\\*\\*)?🤖?[[:space:]]*Prompt for AI Agents:?\\*\\*?[[:space:]]*";"") | sub("^Verify each finding against the latest code and only fix it if needed\\.[[:space:]]*";"") else . end),file:(.fileName // null),line:(.line // .startLine // null),anchor:(.anchor // null)}' "$CR_RAW" >"$CR_NORMALIZED"; then
    if [[ "$CR_RC" -eq 124 ]]; then
      fail "CodeRabbit timed out and its output is not valid JSONL (raw: $CR_RAW)"
    else
      fail "CodeRabbit output is not valid JSONL (raw: $CR_RAW)"
    fi
  fi
  RAW_FINDINGS=$(jq -s '[.[]|select(.type=="finding")]|length' "$CR_RAW"); CR_RAW_FINDINGS="$RAW_FINDINGS"
  NORMALIZED_FINDINGS=$(jq -s 'length' "$CR_NORMALIZED")
  [[ "$RAW_FINDINGS" -eq "$NORMALIZED_FINDINGS" ]] || fail "CodeRabbit finding count mismatch raw=${RAW_FINDINGS}, normalized=${NORMALIZED_FINDINGS}"
  jq -e -s 'all(.[]; (.source=="coderabbit") and (.severity|type=="string") and (.severity|IN("critical","high","medium","low")) and (.summary|type=="string" and test("\\S")) and ((.category==null) or (.category|type=="string")) and ((.file==null) or (.file|type=="string")) and ((.line==null) or ((.line|type)=="number" and (.line|floor)==.line)) and ((.anchor==null) or (.anchor|type=="string")))' "$CR_NORMALIZED" >/dev/null \
    || fail "CodeRabbit emitted invalid finding records (normalized: $CR_NORMALIZED)"
  [[ "$CR_RC" -eq 124 ]] && fail "CodeRabbit timed out (raw: $CR_RAW)"
  [[ "$CR_RC" -eq 0 ]] || fail "CodeRabbit errored rc=${CR_RC} (raw: $CR_RAW)"
  if jq -e 'select(.type=="error")' "$CR_RAW" >/dev/null; then fail "CodeRabbit emitted an error event (raw: $CR_RAW)"; fi
  CR_SCRUBBED=$(mktemp "${CR_RAW}.tmp.XXXXXX")
  jq -c 'if .type=="review_context" then del(.workingDirectory) else . end' "$CR_RAW" >"$CR_SCRUBBED" && mv "$CR_SCRUBBED" "$CR_RAW"
fi

if [[ "$CODERABBIT_ENABLED" == true && "$RAW_FINDINGS" -gt 0 && "$LEDGER_AVAILABLE" == true ]]; then
  node scripts/findings.mjs add "$PROJ" "$THEME" --wave "$WAVE" <"$CR_NORMALIZED" >/dev/null || fail "ledger ingestion failed"
fi
# Record the reviewed commit only now: the review exited 0 without an error event, its output was valid and non-empty, and its
# findings are in the ledger (a failed attempt never gets here, and the verdict below may still fail on them). Not without a
# ledger (the next review could not inherit this one's findings).
if [[ "$CODERABBIT_ENABLED" == true && "$LEDGER_AVAILABLE" == true ]]; then
  if [[ -s "$CR_RAW" ]]; then
    REVIEW_TMP=$(mktemp "${REVIEW_RECORD}.tmp.XXXXXX")
    jq -n --arg head "$VERIFIED_HEAD" --arg base "$WAVE_BASE" --arg fp "$(review_scope_fingerprint)" --arg config "$CONFIG_HASH" --arg label "$REVIEW_LABEL" --arg mode "$REVIEW_MODE" --argjson wave "$WAVE" --argjson attempt "$attempt" --arg at "$(now_iso)" \
      '{version:1,wave:$wave,completed:true,reviewed_head:$head,wave_base:$base,scope_fingerprint:$fp,config_hash:$config,range:$label,mode:$mode,attempt:$attempt,completed_at:$at}' >"$REVIEW_TMP" \
      && mv "$REVIEW_TMP" "$REVIEW_RECORD" || { rm -f "$REVIEW_TMP"; fail "could not write the review record ${REVIEW_RECORD}"; }
  else
    echo "   ⚠ CodeRabbit produced no output at all: not recorded as reviewed, the next attempt reviews the full wave" >&2
  fi
fi
CUMULATIVE_BLOCKING=0
if [[ "$LEDGER_AVAILABLE" == true ]]; then
  CUMULATIVE_BLOCKING=$(count_open_blocking)
elif [[ "$LEDGER_AVAILABLE" == false && "$CODERABBIT_ENABLED" == true ]]; then
  CUMULATIVE_BLOCKING=$(jq -s --argjson advisory "$ADVISORY_JSON" '[.[] | .severity as $s | select(($advisory | index($s) | not))] | length' "$CR_NORMALIZED")
fi
[[ "$CUMULATIVE_BLOCKING" -eq 0 ]] || fail "${CUMULATIVE_BLOCKING} cumulative/current open blocking finding(s) remain after review ingestion"
assert_verified_head; assert_clean_worktree
TS=$(now_iso)
if [[ "$CODERABBIT_ENABLED" == true ]]; then
  CODERABBIT_LINE="CodeRabbit: attempt ${attempt} ingested; range reviewed: ${REVIEW_LABEL} [${REVIEW_MODE}]; cumulative open blocking findings after ledger status: 0"
else
  CODERABBIT_LINE="CodeRabbit: DISABLED (opt-in, coderabbit.enabled is not true in wave-gate-config) — no automatic wave code review ran"
fi
REG_REUSED_NOTE=""
if [[ "${#REG_REUSED[@]}" -gt 0 ]]; then REG_REUSED_NOTE=" ($(IFS=','; echo "${REG_REUSED[*]}") reused: declared inputs unchanged)"; fi
stage_close
TIMINGS_LINE="Timings: ${STAGE_TIMINGS} ; total $(fmt_duration $((SECONDS - GATE_START)))"
WAVE_PLAN="${BASE}/3-4_plan/PROJ-${PROJ}-wave-${WAVE}-plan.md"
STORIES=$({ [[ -f "$WAVE_PLAN" ]] && awk '/^## /{p=($0=="## User Stories in this Wave")} p' "$WAVE_PLAN" | grep -oE 'PROJ-[A-Za-z0-9-]+-(PRD-[0-9]+|ENG)-US-[0-9]+' | sort -u -t- -k2,2n -k4,4n -k6,6n | paste -sd, - | sed 's/,/, /g'; } || true)
cat >>"$PROGRESS" <<EOF

### Wave ${WAVE} Gate — PASSED ($TS)
- [x] Stories: ${STORIES:-n/a (no stories table in the wave plan)}
- [x] Current ACs: ${AC_COUNT} commands green at ${VERIFIED_HEAD}
- [x] Declared broad regressions: ${REG_COUNT} commands green${REG_REUSED_NOTE}
- [x] Complexity: ${COMPLEXITY_LINE}
- [x] Architecture rules: ${ARCH_RULES_LINE}
- [x] Build: \`${BUILD_CMD}\`
- [x] ${CODERABBIT_LINE}
- [x] Component registry: checked
- [x] Smoke/authenticated E2E: ${ROUTES_STR}
- [x] ${TIMINGS_LINE}
EOF
echo "   ${TIMINGS_LINE}"
echo "✅ Wave ${WAVE} Gate PASSED — current ACs plus declared regressions verified (not every historical AC command)"

# The next wave's base tag is deliberately NOT set here: this HEAD precedes the commit of this gate's own evidence
# (progress, review output, ledger), so a tag at it would pull wave ${WAVE}'s evidence into wave N+1's review scope.
# The wave-start step tags the HEAD after that commit.
NEXT=$((WAVE+1))
NEXT_PLAN="${BASE}/3-4_plan/PROJ-${PROJ}-wave-${NEXT}-plan.md"
if [[ -f "$NEXT_PLAN" ]]; then
  echo "→ NEXT ACTION: Commit this gate's evidence, then start Wave ${NEXT}: tag that commit as its base (git tag wave-${NEXT}-start-PROJ-${PROJ}) before spawning workers."
else
  echo "→ NEXT ACTION: Start the PROJ-end Quality Gate, then hand off to QA."
fi
