#!/usr/bin/env bash
# state.sh — the SOLE write path to <projects>/PROJ-<X>-<theme>/state.json (<projects>: factory projects).
#
# state.json is the machine-readable state of a PROJ: its project status (.lifecycle,
# .depends_on) from the day the folder exists, and the state machine of its run
# (CONCEPT.md §5); progress.md stays the human-readable view. Agents and
# scripts never edit state.json with ad-hoc jq — every read/write goes
# through this helper so writes are validated and transitions stay legal.
#
# Usage:
#   state.sh init       <proj-x> <theme> [planned|concept]
#                                                         create minimal state.json (phase CP1, pending; .lifecycle as
#                                                         given, default concept); idempotent
#   state.sh get        <proj-x> <theme> <jq-path>        print a value, e.g. state.sh get 3 payments .phase
#   state.sh set        <proj-x> <theme> <jq-path> <json> set a value (JSON or bare string); .phase/.status refused — use transition
#   state.sh append     <proj-x> <theme> <jq-path> <json> append one element to an array (created when absent), atomically; refuses
#                                                         .phase/.status/.history/.stops (those move only via transition)
#   state.sh transition <proj-x> <theme> <phase> <status> [--reason <text>]
#                                                         legal phase/status transition; appends to .history.
#                                                         A transition to 'blocked' also appends to .stops (phase, at,
#                                                         reason) and, with --reason, sets .stop.reason/.stop.at — so every
#                                                         stop keeps its cause, not just the latest (factory timeline reads it)
#   state.sh show       <proj-x> <theme>                  pretty-print the whole state
#
# Phases:  CP1 -> P0 -> P5 -> P6 -> P7 -> P8 -> done
# Status:  pending -> running -> done|approved|blocked; blocked -> running (resume)
#          'approved' is legal only in CP1. Next phase opens only from done/approved.
#
# Project status (.lifecycle): planned | concept | building | shipped | dropped — what the PROJ is
# for the product, next to where its run stands. init writes planned or concept; the transition
# to CP1:approved moves planned/concept to building; shipped, dropped and a later concept are
# written with `set <proj-x> <theme> .lifecycle <value>`. .depends_on lists the PROJs that must be
# shipped first, e.g. `set 3 payments .depends_on '["PROJ-1"]'`. `factory projects list` reads both.
#
# Telemetry: every transition emits phase.changed (data: from, to as phase:status, reason) and, when the pipeline
# step's own status changes, step.changed (data: step, status running|done|blocked, from, to, reason) to
# <projects>/PROJ-<X>-<theme>/logs/events.jsonl via log.mjs (next to this file). CP1 running to P5 is Step 5, P6..P8
# are Steps 6..8; a pending phase has not started its step. A transition to P6:done or P6:blocked also closes the
# P6 fix loop: loop.closed kind p6_qa_fix, derived from 6_qa/findings.json (read-only) and the P6 rounds (see
# p6_loop_close). Best-effort: a failed event only warns and never changes the exit code (FACTORY_LOG_STRICT=1:
# exit 1 after the state write).
#
# Exit codes:
#   0  ok
#   1  validation failed / illegal transition (nothing written)
#   2  state.json missing (run 'state.sh init' — owned by the checkpoint subskill of beerfac_5_implementing at CP1)
#   64 usage error
set -euo pipefail

PHASES=(CP1 P0 P5 P6 P7 P8 done)

usage() {
  cat >&2 <<'EOF'
Usage:
  state.sh init       <proj-x> <theme> [planned|concept]
  state.sh get        <proj-x> <theme> <jq-path>
  state.sh set        <proj-x> <theme> <jq-path> <json-value>
  state.sh append     <proj-x> <theme> <jq-path> <json-element>
  state.sh transition <proj-x> <theme> <phase> <status> [--reason <text>]   (--reason only with status blocked)
  state.sh show       <proj-x> <theme>
Phases: CP1 P0 P5 P6 P7 P8 done · Status: pending running approved blocked done
Project status (.lifecycle, via set): planned concept building shipped dropped
Exit: 0 ok · 1 invalid/illegal · 2 state.json missing · 64 usage
EOF
  exit 64
}

[ $# -ge 3 ] || usage
CMD="$1"; PROJ="$2"; THEME="$3"; shift 3

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/compat.sh"

# The projects folder (factory-env.sh): FACTORY_PROJECTS_DIR from the factory .env, else specs/ in this repo.
_factory_env="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/factory-env.sh"
[ -f "$_factory_env" ] || _factory_env="$(dirname "$_factory_env")/../../beerfac_factory/scripts/factory-env.sh"
if [ -f "$_factory_env" ]; then source "$_factory_env"; load_factory_env; fi
PROJECTS_ROOT="${FACTORY_PROJECTS_DIR:-specs}"
BASE="${PROJECTS_ROOT}/PROJ-${PROJ}-${THEME}"
STATE="${BASE}/state.json"
NOW="$(now_iso)"

fail() { echo "state.sh: $*" >&2; exit 1; }

# --- telemetry (best-effort; never part of the state contract) --------------------------------------------------
LOG_MJS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/log.mjs"
# The P6 fix loop: round 1 is the QA run with its persona panel, every later round one fix batch with its fresh
# re-verification (runner/prompts/p6-controller.md). The cap is that first round plus the three fix attempts a
# finding may take before it is a stop condition (§8).
P6_FIX_ATTEMPT_CAP=3
log_event() { # <log.mjs args…>
  [ -f "$LOG_MJS" ] && command -v node >/dev/null 2>&1 || return 0
  node "$LOG_MJS" "$@" >/dev/null && return 0
  if [ "${FACTORY_LOG_STRICT:-}" = 1 ]; then echo "state.sh: event not recorded (FACTORY_LOG_STRICT=1)" >&2; exit 1; fi
  return 0
}

# step_of <phase> <status>: "<step> <running|done|blocked>" of the pipeline step, or nothing when no step runs.
step_of() {
  local step
  case "$1" in CP1|P0|P5) step=5 ;; P6|P7|P8) step="${1#P}" ;; *) return 0 ;; esac
  case "$2" in
    running|approved) echo "$step running" ;;
    blocked) echo "$step blocked" ;;
    done) if [ "$1" = CP1 ] || [ "$1" = P0 ]; then echo "$step running"; else echo "$step done"; fi ;;
  esac
}

# p6_loop_close <done|blocked>: loop.closed kind p6_qa_fix from the QA ledger (6_qa/findings.json, read only).
#   iterations: the P6 rounds since P6 opened — the highest qa review round in .cross_review (the persona panel is
#               round 1, each fix batch's re-verification the next), the highest p6_qa_fix loop.iteration event, or
#               1 + the most fix attempts any finding took; at least 1. cap: 1 + P6_FIX_ATTEMPT_CAP.
#   convergence: the blocking findings per round from the p6_qa_fix loop.iteration events (cross-review.sh, mode qa);
#               without them [blocking at entry, blocking open now].
#   buckets:    deferred = deferred findings; escalated = open Critical/High (a stop); carried_forward = open
#               Medium/Low (P8 auto-defers them); fixed / false-positive / reopen_count as recorded.
#   outcome:    blocked -> escalated; done -> carried_forward, resolved_with_deferred, first_pass (one round, nothing
#               fixed) or resolved.
p6_loop_close() {
  local to_status="$1" ledger="${BASE}/6_qa/findings.json" findings='[]' events='[]' args
  if [ -f "$ledger" ] && [ ! -L "$ledger" ]; then findings="$(jq -c '.findings // []' "$ledger" 2>/dev/null || echo '[]')"; fi
  [ -n "$findings" ] || findings='[]'
  if [ -f "$LOG_MJS" ] && command -v node >/dev/null 2>&1; then
    events="$(node "$LOG_MJS" query "$PROJ" "$THEME" --type loop.iteration --json 2>/dev/null || echo '[]')"
    [ -n "$events" ] || events='[]'
  fi
  mapfile -t args < <(jq -r --argjson f "$findings" --argjson ev "$events" --arg to "$to_status" --argjson attempts "$P6_FIX_ATTEMPT_CAP" '
    def epoch: if type != "string" then null else
      (first(capture("^(?<d>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2})(?:\\.[0-9]+)?(?<z>Z|[+-][0-9]{2}:[0-9]{2})$")) // null) as $c
      | if $c == null then null else ($c.d + "Z" | fromdateiso8601)
          - (if $c.z == "Z" then 0 else (($c.z[0:1] + "1") | tonumber) * (($c.z[1:3] | tonumber) * 3600 + ($c.z[4:6] | tonumber) * 60) end) end end;
    def blocking: .severity == "critical" or .severity == "high";
    def item($bucket; $reason): {bucket: $bucket, id, severity, summary: (.summary | tostring | .[0:200])} + (if $reason then {reason: $reason} else {} end);
    (first((.history // [])[] | select(.to | startswith("P6:")) | .at | epoch) // 0) as $start
    | ([(.cross_review // [])[] | select(.mode == "qa" and ((.at | epoch) // 0) >= $start) | .round] | max // 0) as $qa_rounds
    | ([$ev[] | select(.data.kind == "p6_qa_fix" and ((.ts | epoch) // 0) >= $start)]
        | group_by(.data.iteration) | map(last) | sort_by(.data.iteration)) as $iters
    | ([$f[] | .fix_attempts // 0] | max // 0) as $max_attempts
    | ([1, $qa_rounds, ($iters | map(.data.iteration) | max // 0), (if $max_attempts > 0 then 1 + $max_attempts else 0 end)] | max) as $used
    | ([$f[] | select(blocking)] | length) as $entered_blocking
    | ([$f[] | select(.status == "open" and blocking)]) as $open_blocking
    | ([$f[] | select(.status == "open" and (blocking | not))]) as $open_advisory
    | ([$f[] | select(.status == "deferred")]) as $deferred
    | ([$f[] | select(.status == "fixed")] | length) as $fixed
    | ([$f[] | select(.status == "false-positive")] | length) as $false_positive
    | (if ($iters | length) > 0 then [$iters[] | .data.blocking // 0]
       elif $used > 1 then [$entered_blocking, ($open_blocking | length)]
       else [($open_blocking | length)] end) as $convergence
    | (if $to == "blocked" then "escalated"
       elif ($open_advisory | length) > 0 then "carried_forward"
       elif ($deferred | length) > 0 then "resolved_with_deferred"
       elif $used == 1 and $fixed == 0 then "first_pass"
       else "resolved" end) as $outcome
    | ([$open_blocking[] | item("escalated"; (if (.fix_attempts // 0) >= $attempts then "fix attempt cap reached" else "open at P6 stop" end))]
       + [$open_advisory[] | item("carried_forward"; "open Medium/Low, auto-deferred in P8")]
       + [$deferred[] | item("deferred"; null)]) as $leftover
    | "--kind", "p6_qa_fix", "--cap", "\(1 + $attempts)", "--iterations", "\($used)", "--outcome", $outcome,
      "--convergence", ($convergence | map(tostring) | join(",")),
      "--entered-blocking", "\($entered_blocking)", "--entered-advisory", "\(($f | length) - $entered_blocking)",
      "--fixed", "\($fixed)", "--false-positive", "\($false_positive)",
      "--reopened", "\([$f[] | .reopen_count // 0] | add // 0)",
      "--leftover-json", ($leftover | tojson)
  ' "$STATE" 2>/dev/null)
  [ "${#args[@]}" -gt 0 ] || { [ "${FACTORY_LOG_STRICT:-}" != 1 ] || fail "p6_qa_fix loop could not be derived"; echo "state.sh: warning: p6_qa_fix loop not recorded" >&2; return 0; }
  log_event loop "$PROJ" "$THEME" close "${args[@]}" --phase P6 --actor '{"kind":"script","provider":"local"}'
}

# emit_transition_events: phase.changed always, step.changed when the step's own status moved, P6 loop.closed.
emit_transition_events() {
  local from="${FROM_PHASE}:${FROM_STATUS}" to="${TO_PHASE}:${TO_STATUS}" reason="" status=ok data old_step new_step
  [ "$TO_STATUS" != blocked ] || { status=blocked; reason="$(jq -r '.stops[-1].reason // empty' "$STATE" 2>/dev/null || true)"; }
  data="$(jq -cn --arg from "$from" --arg to "$to" --arg reason "$reason" '{from: $from, to: $to} + (if $reason != "" then {reason: $reason} else {} end)')"
  log_event emit "$PROJ" "$THEME" phase.changed --phase "$TO_PHASE" --status "$status" --data "$data"
  old_step="$(step_of "$FROM_PHASE" "$FROM_STATUS")"; new_step="$(step_of "$TO_PHASE" "$TO_STATUS")"
  if [ -n "$new_step" ] && [ "$new_step" != "$old_step" ]; then
    data="$(jq -cn --arg step "${new_step% *}" --arg st "${new_step#* }" --arg from "$from" --arg to "$to" --arg reason "$reason" \
      '{step: $step, status: $st, from: $from, to: $to} + (if $reason != "" then {reason: $reason} else {} end)')"
    log_event emit "$PROJ" "$THEME" step.changed --step "${new_step% *}" --phase "$TO_PHASE" --status "$status" --data "$data"
  fi
  if [ "$TO_PHASE" = P6 ] && { [ "$TO_STATUS" = done ] || [ "$TO_STATUS" = blocked ]; }; then p6_loop_close "$TO_STATUS"; fi
  return 0
}

phase_index() {
  local p="$1" i
  for i in "${!PHASES[@]}"; do
    [ "${PHASES[$i]}" = "$p" ] && { echo "$i"; return 0; }
  done
  return 1
}

# Validation mirrors runner/schemas/state.schema.json for the fields the
# machine depends on — including the container types, so e.g. a string
# written into .lanes fails at write time, not at render time.
validate() {
  jq -e '
    . as $s
    | ($s | type == "object")
    and ($s | has("proj") and has("theme") and has("phase") and has("status") and has("updated_at"))
    and ($s.proj | type == "string" and test("^PROJ-[0-9]+$"))
    and (["CP1","P0","P5","P6","P7","P8","done"] | index($s.phase) != null)
    and (["pending","running","approved","blocked","done"] | index($s.status) != null)
    and (($s.status != "approved") or ($s.phase == "CP1"))
    and ((($s | has("lifecycle")) | not) or (["planned","concept","building","shipped","dropped"] | index($s.lifecycle) != null))
    and (($s.depends_on // []) | type == "array" and all(.[]; type == "string" and test("^PROJ-[0-9]+$")))
    and (($s.lanes // []) | type == "array")
    and (($s.history // []) | type == "array")
    and (($s.authorship // {}) | type == "object")
    and (($s.waves // {}) | type == "object")
    and (($s.preflight // {}) | type == "object")
    and (($s.stop // {}) | type == "object")
    and (($s.stops // []) | type == "array")
    and (($s.pr // {}) | type == "object")
    and (($s.degraded // false) | type == "boolean")
    and (($s.context // {}) | type == "object")
    and (($s.cross_review // []) | type == "array")
    and ($s.summary_visual == null or ($s.summary_visual | type == "string"))
    and ($s.evidence == null or (
      ($s.evidence | type == "array")
      and all($s.evidence[]; type == "object"
        and (.claim | type == "string") and (.before | type == "string") and (.after | type == "string")
        and ((has("ref") | not) or (.ref | type == "string")))
    ))
    and ($s.merge_danger == null or (
      ($s.merge_danger | type == "object")
      and ((($s.merge_danger | has("door")) | not) or (["one-way","two-way"] | index($s.merge_danger.door) != null))
      and ((($s.merge_danger | has("blast_radius")) | not) or ($s.merge_danger.blast_radius | type == "string"))
      and ((($s.merge_danger | has("notes")) | not) or ($s.merge_danger.notes | type == "string"))
    ))
    and ((($s | has("worktree")) | not) or (
      ($s.worktree | type == "object")
      and (["control_path","path","branch","env_link_status","database_mode","dev_port","dependency_install","cleanup_status","cleanup_reason"]
           | all(. as $k | $s.worktree | has($k)))
      and ($s.worktree.control_path | type == "string")
      and ($s.worktree.path | type == "string")
      and ($s.worktree.branch | type == "string" and test("^proj/PROJ-[0-9]+$"))
      and (["linked","not_present"] | index($s.worktree.env_link_status) != null)
      and ($s.worktree.database_mode == "shared")
      and (($s.worktree.dev_port == null) or
           ($s.worktree.dev_port | type == "number" and floor == . and . >= 1 and . <= 65535))
      and (["installed","not_applicable"] | index($s.worktree.dependency_install) != null)
      and (["pending","retained","removed"] | index($s.worktree.cleanup_status) != null)
      and (($s.worktree.cleanup_reason == null) or ($s.worktree.cleanup_reason | type == "string"))
    ))
    and ([($s.lanes // [])[] | select((.provider? // "") as $p | ["claude","codex"] | index($p) | not)] | length == 0)
  ' "$1" >/dev/null 2>&1
}

# Mutations serialize on a lock file: a concurrent read-modify-write from
# two lanes must not lose either write (released on process exit).
lock_state() {
  local rc=0
  lock_acquire 9 exclusive 10 "${BASE}/.state.lock" || rc=$?
  [ "$rc" -ne 2 ] || fail "cannot create ${BASE}/.state.lock"
  [ "$rc" -eq 0 ] || fail "could not acquire state lock within 10s (stale run?)"
}
# Release the state lock once the write is done, before any telemetry: a slow event-log lock must never hold up
# another lane's state mutation.
unlock_state() {
  exec 9>&-
  _compat_unlock; _COMPAT_LOCK_DIRS=()
}

# Atomic, validated write: $1 = jq filter, remaining args passed to jq.
write() {
  local filter="$1"; shift
  local tmp
  tmp="$(mktemp "${BASE}/.state.XXXXXX")"
  if ! jq --arg now "$NOW" "$@" "${filter} | .updated_at = \$now" "$STATE" >"$tmp" 2>/dev/null; then
    rm -f "$tmp"; fail "jq filter failed — nothing written"
  fi
  if ! validate "$tmp"; then
    rm -f "$tmp"; fail "resulting state.json would be invalid — nothing written"
  fi
  mv "$tmp" "$STATE"
}

require_state() { [ -f "$STATE" ] || { echo "state.sh: $STATE missing (create it via 'state.sh init' — owned by the checkpoint subskill of beerfac_5_implementing)" >&2; exit 2; }; }

case "$CMD" in
  init)
    [ $# -le 1 ] || usage
    LIFECYCLE="${1:-concept}"
    case "$LIFECYCLE" in planned|concept) ;; *) fail "init takes planned or concept, not '$LIFECYCLE'" ;; esac
    [ -d "$BASE" ] || fail "$BASE does not exist — wrong proj/theme?"
    lock_state
    if [ -f "$STATE" ]; then
      echo "state.sh: $STATE already exists — init is a no-op"
      exit 0
    fi
    jq -n --arg proj "PROJ-${PROJ}" --arg theme "$THEME" --arg now "$NOW" --arg lifecycle "$LIFECYCLE" '{
      proj: $proj, theme: $theme,
      lifecycle: $lifecycle,
      phase: "CP1", status: "pending",
      updated_at: $now,
      degraded: false,
      lanes: [], authorship: {}, history: []
    }' >"$STATE"
    validate "$STATE" || { rm -f "$STATE"; fail "initial state invalid (bug)"; }
    echo "state.sh: created $STATE ($LIFECYCLE, CP1:pending)"
    ;;

  get)
    [ $# -eq 1 ] || usage
    require_state
    jq -r "$1" "$STATE"
    ;;

  set)
    [ $# -eq 2 ] || usage
    require_state
    lock_state
    PATH_EXPR="$1"; VALUE="$2"
    case "$PATH_EXPR" in
      .phase|.status) fail ".phase/.status are changed via 'transition', not 'set'" ;;
    esac
    # jq empty (not -e): 'false' and 'null' are valid JSON but exit 1 under -e
    if jq empty >/dev/null 2>&1 <<<"$VALUE"; then
      write "${PATH_EXPR} = \$v" --argjson v "$VALUE"
    else
      write "${PATH_EXPR} = \$v" --arg v "$VALUE"
    fi
    ;;

  append)
    [ $# -eq 2 ] || usage
    require_state
    lock_state
    case "$1" in
      .phase|.status|.history|.stops) fail "$1 changes only via 'transition'" ;;
    esac
    jq -e . >/dev/null 2>&1 <<<"$2" || fail "append value is not valid JSON"
    write "(${1} // []) as \$cur | if (\$cur | type) == \"array\" then ${1} = (\$cur + [\$v]) else error(\"not an array\") end" --argjson v "$2"
    ;;

  transition)
    [ $# -ge 2 ] || usage
    TO_PHASE="$1"; TO_STATUS="$2"; shift 2
    HAS_REASON=false; REASON=""
    if [ $# -gt 0 ]; then
      [ $# -eq 2 ] && [ "$1" = "--reason" ] && [ -n "$2" ] || usage
      HAS_REASON=true; REASON="$2"
      [ "$TO_STATUS" = "blocked" ] || fail "--reason is only valid for a transition to blocked"
    fi
    require_state
    lock_state
    FROM_PHASE="$(jq -r '.phase' "$STATE")"
    FROM_STATUS="$(jq -r '.status' "$STATE")"
    FI="$(phase_index "$FROM_PHASE")" || fail "current phase '$FROM_PHASE' unknown"
    TI="$(phase_index "$TO_PHASE")" || fail "target phase '$TO_PHASE' unknown (phases: ${PHASES[*]})"

    legal=0
    if [ "$TI" -eq "$FI" ]; then
      case "${FROM_STATUS}>${TO_STATUS}" in
        "pending>running") legal=1 ;;
        "running>done"|"running>blocked"|"pending>blocked") legal=1 ;;
        "done>blocked") legal=1 ;;   # a post-seal gate (P6 ledger / P7 caps+cross-review) parks a sealed phase
        "running>approved") [ "$TO_PHASE" = "CP1" ] && legal=1 ;;
        "blocked>running") legal=1 ;;
      esac
    elif [ "$TI" -eq $((FI + 1)) ]; then
      if [ "$FROM_STATUS" = "done" ] || [ "$FROM_STATUS" = "approved" ]; then
        if [ "$TO_PHASE" = "done" ]; then
          [ "$TO_STATUS" = "done" ] && legal=1
        else
          case "$TO_STATUS" in pending|running) legal=1 ;; esac
        fi
      fi
    fi
    [ "$legal" -eq 1 ] || fail "illegal transition ${FROM_PHASE}:${FROM_STATUS} -> ${TO_PHASE}:${TO_STATUS}"

    # The approved build shows as building (.lifecycle, in the write below); shipped and dropped stay.

    # Entering 'blocked' records the stop in .stops (append-only; .stop keeps only the latest).
    # Without --reason the cause is taken from a .stop written since the last stop (callers that
    # still set .stop first); otherwise it is null and factory timeline reports it as not recorded.
    STOPS_FILTER='.'
    if [ "$TO_STATUS" = "blocked" ]; then
      STOPS_FILTER='(if $has then .stop = ((.stop // {}) + {reason: $reason, at: $now}) else . end)
        | (.stop // {}) as $st
        | ((($st.reason // null) != null) and (((.stops // []) | map(.stop_at) | index($st.at // "")) == null)) as $fresh
        | .stops = ((.stops // []) + [{phase: $tp, from: ($fp + ":" + $fs), at: $now,
            reason: (if $fresh then $st.reason else null end), stop_at: (if $fresh then ($st.at // null) else null end)}])'
    fi
    write ".phase = \$tp | .status = \$ts
           | .history += [{from: (\$fp + \":\" + \$fs), to: (\$tp + \":\" + \$ts), at: \$now}]
           | (.lifecycle // \"concept\") as \$lc
           | (if \$tp == \"CP1\" and \$ts == \"approved\" and (\$lc == \"planned\" or \$lc == \"concept\") then .lifecycle = \"building\" else . end)
           | ${STOPS_FILTER}" \
      --arg tp "$TO_PHASE" --arg ts "$TO_STATUS" \
      --arg fp "$FROM_PHASE" --arg fs "$FROM_STATUS" \
      --argjson has "$HAS_REASON" --arg reason "$REASON"
    echo "state.sh: ${FROM_PHASE}:${FROM_STATUS} -> ${TO_PHASE}:${TO_STATUS}"
    unlock_state
    emit_transition_events
    ;;

  show)
    require_state
    jq . "$STATE"
    ;;

  *)
    usage
    ;;
esac
