#!/usr/bin/env bash
# review-with-codex.sh — Codex adapter for the cross-review gate (CONCEPT.md §4/§7).
#
# Invokes an isolated `codex exec` worker on a self-contained rendered prompt
# normalizes the output to the findings JSON-lines contract (findings.mjs):
# only lines that parse as objects with severity+summary survive, each
# stamped with "provider":"codex". The invocation runs as its own process
# group and is killed whole (TERM then KILL) on timeout — no orphans.
#
# Usage: review-with-codex.sh --prompt <file> [--model M] [--timeout S] [--resource-config FILE]
#        --model defaults to the CODEX_MODEL environment variable (unset: the Codex default).
# Exit:  0 valid finding lines on stdout · 1 CLI failed/timeout/zero valid lines · 75 provider quota/capacity unavailable · 77 resource pressure · 64 usage/config
set -euo pipefail
_compat_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ ! -f "$_compat_dir/compat.sh" ]; then _compat_dir="$_compat_dir/../../beerfac_4-dev/scripts"; fi
source "$_compat_dir/compat.sh"

RESOURCE_CONFIG="${FACTORY_RESOURCE_CONFIG:-.framework/wave-gate-config.json}"
PROMPT="" MODEL="" TIMEOUT=600
while [ $# -gt 0 ]; do
  case "$1" in
    --resource-config) RESOURCE_CONFIG="${2:?}"; shift 2 ;;
    --prompt)  PROMPT="${2:?}"; shift 2 ;;
    --model)   MODEL="${2:?}"; shift 2 ;;
    --timeout) TIMEOUT="${2:?}"; shift 2 ;;
    *) echo "review-with-codex.sh: unknown option $1" >&2; exit 64 ;;
  esac
done
[ -n "$PROMPT" ] && [ -f "$PROMPT" ] || { echo "review-with-codex.sh: --prompt <file> required" >&2; exit 64; }
[[ "$TIMEOUT" =~ ^[1-9][0-9]*$ ]] || { echo "review-with-codex.sh: --timeout must be a positive integer" >&2; exit 64; }
[ -n "$MODEL" ] || MODEL="${CODEX_MODEL:-}" # empty keeps the Codex default
command -v codex >/dev/null 2>&1 || { echo "review-with-codex.sh: codex CLI not found" >&2; exit 1; }

RAW="$(mktemp)"
RESOURCE_LOG="$(mktemp)"
trap 'rm -f "$RAW" "$RESOURCE_LOG"' EXIT

kill_tree() { # whole process group (or pid when SETSID_GROUP=false), TERM then KILL
  local pid="$1" target="$1" until
  if [ "${SETSID_GROUP:-true}" = true ]; then
    target="-$1"
  else
    pkill -TERM -P "$pid" 2>/dev/null || true
  fi
  kill -TERM -- "$target" 2>/dev/null || true
  # Allow resource_run's _resource_cancel (2s grace + cleanup) to finish before SIGKILL.
  until=$((SECONDS + 4))
  while kill -0 "$pid" 2>/dev/null && [ "$SECONDS" -lt "$until" ]; do sleep 0.1; done
  if kill -0 "$pid" 2>/dev/null; then
    [ "${SETSID_GROUP:-true}" = true ] || pkill -KILL -P "$pid" 2>/dev/null || true
    kill -KILL -- "$target" 2>/dev/null || true
  fi
  wait "$pid" 2>/dev/null || true
}

MODEL_ARGS=()
[ -n "$MODEL" ] && MODEL_ARGS=(--model "$MODEL")
# Mirror the official plugin's independent-worker model while preserving this
# gate's stronger artifact-embedding contract. Stdin avoids command-line size
# limits; JSON events distinguish Codex runtime chatter from its final answer.
# User config/rules and persisted sessions are deliberately excluded so a local
# customization cannot change a supposedly deterministic review gate.
"${SETSID_BIN[@]}" bash -c 'source "$1"; cfg="$2"; raw="$3"; shift 3; provider_command() { "$@" >"$raw" 2>&1; }; resource_run "$cfg" provider-review provider_command "$@"' _ \
  "$_compat_dir/compat.sh" "$RESOURCE_CONFIG" "$RAW" codex exec --skip-git-repo-check --ephemeral --ignore-user-config \
  --ignore-rules --json ${MODEL_ARGS[@]+"${MODEL_ARGS[@]}"} - \
  <"$PROMPT" >"$RESOURCE_LOG" 2>&1 &
PID=$!
trap 'kill_tree "$PID"; exit 1' INT TERM

DEADLINE=$((SECONDS + TIMEOUT))
while kill -0 "$PID" 2>/dev/null; do
  if [ "$SECONDS" -ge "$DEADLINE" ]; then
    kill_tree "$PID"
    echo "review-with-codex.sh: timed out after ${TIMEOUT}s (process group killed)" >&2
    exit 1
  fi
  sleep "${FACTORY_POLL_SECONDS:-2}"
done
set +e; wait "$PID" 2>/dev/null; RC=$?; set -e
trap 'rm -f "$RAW" "$RESOURCE_LOG"' EXIT
cat "$RESOURCE_LOG" >&2
# Inspect error envelopes only: a finding about rate limits is not provider failure.
PROVIDER_ERRORS="$(jq -Rsc '. as $raw | [(try ($raw | fromjson) catch ($raw | split("\n")[] | fromjson?)) | select(type == "object" and (.is_error == true or .type == "error" or .type == "turn.failed" or .error? != null))]' "$RAW" 2>/dev/null || true)"
if [ "$RC" -ne 0 ] && [ -n "$PROVIDER_ERRORS" ] && grep -Eqi 'usage_limit_reached|insufficient_quota|rate_limit_exceeded|overloaded_error|quota[ _-]*(exhausted|exceeded)|usage limit|rate limit|(HTTP|Error)[ /:_-]*429|"status(Code)?"[[:space:]]*:[[:space:]]*429' <<<"$PROVIDER_ERRORS"; then
  echo "review-with-codex.sh: provider-unavailable (quota/rate limit/capacity); no review completed" >&2
  exit 75
fi
if [ "$RC" -eq 64 ] || [ "$RC" -eq 77 ]; then
  cat "$RAW" >&2
  exit "$RC"
fi
if [ "$RC" -ne 0 ]; then
  echo "review-with-codex.sh: codex exited $RC" >&2
  tail -n 5 "$RAW" >&2 || true
  exit 1
fi

# A JSON response after Codex failed before it could read anything is not a
# review. Treat its known infrastructure markers as a hard failure, without
# false-tripping on finding summaries that mention those words.
SANDBOX_TEXT="$(jq -Rr '
  def non_finding_text:
    split("\n")[]
    | ((try fromjson catch null) as $f
       | if ($f | type) == "object" and ($f.is_error != true) and ($f.severity? != null) and ($f.summary? != null) then empty
         else . end);
  (try fromjson catch null) as $j
  | if ($j | type) != "object" then .
    elif ($j.is_error != true) and ($j.severity? != null) and ($j.summary? != null) then empty
    elif $j.type == "item.completed" and ($j.item | type) == "object" and $j.item.type == "agent_message" and ($j.item.text | type) == "string" then ($j.item.text | non_finding_text)
    else ($j | tojson) end
' "$RAW" 2>/dev/null || cat "$RAW")"
if grep -Eqi 'review-blocked|bubblewrap|user namespaces|sandbox[[:space:]]+(error|failed)|failed[[:space:]]+to.*sandbox' <<<"$SANDBOX_TEXT"; then
  echo "review-with-codex.sh: sandbox/infrastructure failure — reviewer did not reliably read the embedded material" >&2
  tail -n 10 "$RAW" >&2 || true
  exit 1
fi

# Codex --json wraps the final response in item.completed/agent_message. Keep
# direct JSON findings as a compatibility path for deterministic CLI stubs.
CANDIDATES="$(while IFS= read -r line || [ -n "$line" ]; do
  event="$(jq -c . <<<"$line" 2>/dev/null || true)"
  [ -n "$event" ] || continue
  if jq -e 'type == "object" and .is_error != true and (.severity == "critical" or .severity == "high" or .severity == "medium" or .severity == "low") and (.category | type == "string" and length > 0) and (.summary | type == "string" and length > 0)' >/dev/null 2>&1 <<<"$event"; then
    printf '%s\n' "$event"
  elif jq -e 'type == "object" and .type == "item.completed" and (.item | type == "object") and .item.type == "agent_message" and (.item.text | type == "string")' >/dev/null 2>&1 <<<"$event"; then
    jq -r '.item.text' <<<"$event"
  fi
done <"$RAW")"
NORMALIZED="$(printf '%s\n' "$CANDIDATES" | jq -Rc '
  fromjson?
  | select(
      type == "object"
      and .is_error != true
      and (.severity == "critical" or .severity == "high" or .severity == "medium" or .severity == "low")
      and (.category | type == "string" and length > 0)
      and (.summary | type == "string" and length > 0)
    )
' 2>/dev/null | jq -cs '
  map(. + {provider: "codex"})
  | unique_by([(.category // ""), (.file // ""), (.line // 0), .summary])[]
' 2>/dev/null || true)"
VALID="$(printf '%s\n' "$NORMALIZED" | grep -c '^{' || true)"

if [ "$VALID" -eq 0 ]; then
  echo "review-with-codex.sh: zero valid finding lines — a clean review must emit the review-clean line" >&2
  tail -n 5 "$RAW" >&2 || true
  exit 1
fi

CLEAN="$(printf '%s\n' "$NORMALIZED" | jq -s '[.[] | select(.category == "review-clean")] | length')"
FINDINGS="$(printf '%s\n' "$NORMALIZED" | jq -s '[.[] | select(.category != "review-clean")] | length')"
if [ "$CLEAN" -gt 0 ] && [ "$FINDINGS" -gt 0 ]; then
  echo "review-with-codex.sh: review-clean and findings appeared together — output contract violated" >&2
  exit 1
fi
printf '%s\n' "$NORMALIZED"
