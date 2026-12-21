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
#   state.sh set        <proj-x> <theme> <jq-path> <json> set a value (JSON or bare string); .phase/.status/.history/.stops/.updated_at refused
#   state.sh append     <proj-x> <theme> <jq-path> <json> append one element to an array (created when absent), atomically; refuses
#                                                         .phase/.status/.history/.stops (those move only via transition)
#   state.sh dev-save   <proj-x> <theme>                  save .dev cursor from stdin JSON (version: 1)
#   state.sh transition <proj-x> <theme> <phase> <status> [--reason <text>] [--dev]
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
# are Steps 6..8; a pending phase has not started its step. Best-effort: a failed event only warns and never
# changes the exit code (FACTORY_LOG_STRICT=1: exit 1 after the state write).
#
# Exit codes:
#   0  ok
#   1  validation failed / illegal transition (nothing written)
#   2  state.json missing (run 'state.sh init' — owned by the checkpoint subskill of beerfac_4-dev at CP1)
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
  state.sh dev-save   <proj-x> <theme>
  state.sh transition <proj-x> <theme> <phase> <status> [--reason <text>] [--dev]   (--reason only with status blocked)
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

# emit_transition_events: phase.changed always, step.changed when the step's own status moved.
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
    and ($s.theme | type == "string")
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
    and ((($s | has("dev")) | not) or (
      ($s.dev | type == "object")
      and ($s.dev.version == 1)
      and (["checkpoint","plan","setup","implement","gate","integrate","validate","document","delivery","cleanup","done"] | index($s.dev.action) != null)
      and ((($s.dev | has("approval")) | not) or ($s.dev.approval | type == "string" and test("^[a-f0-9]{64}$")))
      and ((($s.dev | has("wave")) | not) or ($s.dev.wave | type == "number" and floor == . and . >= 0))
      and ((($s.dev | has("attempts")) | not) or (
        ($s.dev.attempts | type == "object")
        and all($s.dev.attempts[]; type == "number" and floor == . and . >= 0 and . <= 3)
      ))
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

require_state() { [ -f "$STATE" ] || { echo "state.sh: $STATE missing (create it via 'state.sh init' — owned by the checkpoint subskill of beerfac_4-dev)" >&2; exit 2; }; }

DEV_UPDATE_FILTER='if ($dev | length) == 1 and $dev[0].version == 1 then .dev = $dev[0] | (if .dev.action == "done" then .lifecycle = "shipped" else . end) else error("invalid cursor") end'

dev_input() {
  DEV_INPUT="$(mktemp "${BASE}/.dev.XXXXXX")"
  trap 'rm -f "$DEV_INPUT"' EXIT
  cat >"$DEV_INPUT"
}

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
    tmp="$(mktemp "${BASE}/.state.XXXXXX")"
    if ! jq -n --arg proj "PROJ-${PROJ}" --arg theme "$THEME" --arg now "$NOW" --arg lifecycle "$LIFECYCLE" '{
      proj: $proj, theme: $theme,
      lifecycle: $lifecycle,
      phase: "CP1", status: "pending",
      updated_at: $now,
      degraded: false,
      lanes: [], authorship: {}, history: []
    }' >"$tmp"; then
      rm -f "$tmp"; fail "initial state generation failed"
    fi
    validate "$tmp" || { rm -f "$tmp"; fail "initial state invalid (bug)"; }
    mv "$tmp" "$STATE"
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
      .phase|.status|.history|.stops) fail "$PATH_EXPR changes only via 'transition', not 'set'" ;;
      .updated_at) fail ".updated_at is managed by state.sh" ;;
    esac
    # jq -s -e 'length == 1': accepts false/null/0, rejects "", whitespace, and multi-token strings like "123 456"
    if jq -s -e 'length == 1' >/dev/null 2>&1 <<<"$VALUE"; then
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
    jq -s -e 'length == 1' >/dev/null 2>&1 <<<"$2" || fail "append value is not valid JSON"
    write "(${1} // []) as \$cur | if (\$cur | type) == \"array\" then ${1} = (\$cur + [\$v]) else error(\"not an array\") end" --argjson v "$2"
    ;;

  dev-save)
    [ $# -eq 0 ] || usage
    require_state
    # Keep large receipts off the command line. A phase change and its resume
    # cursor must survive interruption together.
    dev_input
    lock_state
    write "$DEV_UPDATE_FILTER" --slurpfile dev "$DEV_INPUT"
    ;;

  transition)
    [ $# -ge 2 ] || usage
    TO_PHASE="$1"; TO_STATUS="$2"; shift 2
    HAS_REASON=false; REASON=""; HAS_DEV=false
    while [ $# -gt 0 ]; do
      case "$1" in
        --reason)
          [ $# -ge 2 ] && [ -n "$2" ] || usage
          [ "$HAS_REASON" = false ] || usage
          HAS_REASON=true; REASON="$2"; shift 2
          ;;
        --dev)
          [ "$HAS_DEV" = false ] || usage
          HAS_DEV=true; shift
          ;;
        *)
          usage
          ;;
      esac
    done
    [ "$HAS_REASON" = false ] || [ "$TO_STATUS" = "blocked" ] || fail "--reason is only valid for a transition to blocked"
    require_state
    DEV_FILTER='.'
    DEV_ARGS=()
    if [ "$HAS_DEV" = true ]; then
      dev_input
      DEV_FILTER="$DEV_UPDATE_FILTER"
      DEV_ARGS=(--slurpfile dev "$DEV_INPUT")
    fi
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
        | ($has or ((($st.reason // null) != null) and ((($st.at // null) == null) or (((.stops // []) | map(.stop_at) | index($st.at)) == null)))) as $fresh
        | (if $fresh and (($st.at // null) == null) then .stop.at = $now else . end)
        | .stops = ((.stops // []) + [{phase: $tp, from: ($fp + ":" + $fs), at: $now,
            reason: (if $fresh then $st.reason else null end),
            stop_at: (if $fresh then ($st.at // $now) else null end)}])'
    fi
    write ".phase = \$tp | .status = \$ts
           | .history += [{from: (\$fp + \":\" + \$fs), to: (\$tp + \":\" + \$ts), at: \$now}]
           | (.lifecycle // \"concept\") as \$lc
           | (if \$tp == \"CP1\" and \$ts == \"approved\" and (\$lc == \"planned\" or \$lc == \"concept\") then .lifecycle = \"building\" else . end)
           | ${STOPS_FILTER} | ${DEV_FILTER}" "${DEV_ARGS[@]}" \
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
