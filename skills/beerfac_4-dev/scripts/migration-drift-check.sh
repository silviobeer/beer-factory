#!/usr/bin/env bash
# migration-drift-check.sh — guards against a stale shared local Supabase DB.
#
# Every git worktree of a repo shares the SAME local Supabase Postgres
# instance (one Docker stack, keyed by supabase/config.toml's project_id,
# which is identical across every branch/worktree of the same repo).
# A migration applied from ANY worktree silently changes the schema every
# OTHER worktree's code and grants assume — with no error until a query the
# old schema allowed stops working (e.g. a revoked grant behind a new RPC).
# worktree.sh's with-shared-lock only serializes CONCURRENT migrations; it
# does nothing about this SEQUENTIAL drift between worktrees.
#
# Compares the local DB's applied migrations against THIS worktree's
# supabase/migrations/*.sql via `supabase migration list --local`. Fails
# only when the DB has a migration this worktree's folder does not know
# about — that is the case that produces silently-wrong runtime behavior.
# A worktree having migration files not yet applied is the normal
# `supabase migration up` case and is not treated as drift.
#
# No-ops (exit 0) when this repo has no supabase/migrations directory
# (keeps the factory database-agnostic) or when the local DB/CLI is
# unreachable — tool presence is preflight's job, not this check's.
#
# With <proj-x> <theme> (preflight, wave gate) it records one check.completed event in that PROJ's event log
# (status ok, failed or skipped for undetermined; best-effort, never changes output or exit code).
#
# Usage: migration-drift-check.sh [<proj-x> <theme>]
# Exit: 0 clean, no-op, or undetermined · 1 drift detected
set -euo pipefail

[ -d supabase/migrations ] || exit 0

# check.completed telemetry (best-effort): a silent no-op without the PROJ arguments, the PROJ folder or log.mjs.
# FACTORY_LOG_STRICT=1 only: an event that could not be written fails an otherwise passing check.
CHECK_PROJ="${1:-}" CHECK_THEME="${2:-}" CHECK_ERRORS=0 CHECK_STATUS=""
_check_ms() { local t="${EPOCHREALTIME:-}"; t="${t/[.,]/}"; if [ -n "$t" ]; then echo $((10#$t / 1000)); else echo $((SECONDS * 1000)); fi; }
CHECK_STARTED="$(_check_ms)"
emit_check() { # EXIT trap: the script's exit status stays as it was
  local rc=$? here env projects log ok=false ms
  [ -n "$CHECK_PROJ" ] && [ -n "$CHECK_THEME" ] || return 0
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  env="$here/factory-env.sh"; [ -f "$env" ] || env="$here/../../beerfac_factory/scripts/factory-env.sh"
  projects="$( (if [ -f "$env" ]; then source "$env"; load_factory_env; fi; echo "${FACTORY_PROJECTS_DIR:-specs}") 2>/dev/null || true)"
  [ -n "$projects" ] && [ -d "$projects/PROJ-$CHECK_PROJ-$CHECK_THEME" ] || return 0
  for log in "$here/log.mjs" "$here/../../beerfac_4-dev/scripts/log.mjs" ""; do [ -f "$log" ] && break; done
  [ -n "$log" ] || return 0
  if [ "$rc" -eq 0 ]; then ok=true; CHECK_STATUS="${CHECK_STATUS:-ok}"; else CHECK_STATUS=failed; [ "$CHECK_ERRORS" -gt 0 ] || CHECK_ERRORS=1; fi
  ms=$(( $(_check_ms) - CHECK_STARTED ))
  if ! node "$log" emit "$CHECK_PROJ" "$CHECK_THEME" check.completed --step 5 --status "$CHECK_STATUS" --duration-ms "$ms" \
      --data "{\"check\":\"migration-drift\",\"ok\":$ok,\"exit_code\":$rc,\"errors\":$CHECK_ERRORS,\"warnings\":0,\"duration_ms\":$ms,\"step\":\"5\"}" >/dev/null \
      && [ "${FACTORY_LOG_STRICT:-}" = 1 ] && [ "$rc" -eq 0 ]; then
    exit 1
  fi
}
trap emit_check EXIT

# A global `supabase` binary can predate --output-format json (added in a
# later CLI release) while `npx supabase` resolves the version this repo
# actually pins in package.json — try both rather than trusting whichever
# happens to be on PATH first.
run_supabase() {
  if [ "$1" = npx ]; then
    shift
    npx --no-install supabase "$@" </dev/null 2>/dev/null
  else
    shift
    supabase "$@" </dev/null 2>/dev/null
  fi
}

CANDIDATES=()
command -v supabase >/dev/null 2>&1 && CANDIDATES+=("supabase")
command -v npx >/dev/null 2>&1 && npx --no-install supabase --version </dev/null >/dev/null 2>&1 && CANDIDATES+=("npx")
[ "${#CANDIDATES[@]}" -gt 0 ] || {
  echo "– migration-drift-check: supabase CLI unavailable — skip" >&2
  CHECK_STATUS=skipped
  exit 0
}

LIST_JSON=""
for candidate in "${CANDIDATES[@]}"; do
  output="$(run_supabase "$candidate" migration list --local --output-format json)" || continue
  jq -e '.migrations' >/dev/null 2>&1 <<<"$output" || continue
  LIST_JSON="$output"
  break
done
[ -n "$LIST_JSON" ] || {
  echo "– migration-drift-check: no available supabase CLI returned parseable JSON — skip (local DB down via \`supabase start\`, or every available CLI predates --output-format json)" >&2
  CHECK_STATUS=skipped
  exit 0
}

DRIFT="$(jq -r '.migrations[] | select(((.local // "") == "") and ((.remote // "") != "")) | .remote' <<<"$LIST_JSON")"
[ -z "$DRIFT" ] && exit 0
CHECK_ERRORS="$(grep -c . <<<"$DRIFT")"

echo "❌ migration drift: the local Supabase DB has migration(s) this worktree's supabase/migrations/ has no file for:" >&2
while IFS= read -r version; do
  echo "   - $version" >&2
done <<<"$DRIFT"
echo "→ Another worktree of this repo applied these to the ONE shared local Postgres instance (worktrees share it by design)." >&2
echo "→ FIX: run \`supabase db reset\` from THIS worktree to rebuild the local DB from this worktree's own supabase/migrations/ (wipes local dev data)." >&2
exit 1
