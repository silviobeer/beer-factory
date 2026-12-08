#!/usr/bin/env bash
# Behavior tests for the shared-local-Supabase-DB migration drift guard.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GUARD="$ROOT/skills/beerfac_5_implementing/scripts/migration-drift-check.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }

fake_supabase() { # <workdir> <json-body>
  local work="$1" json="$2" bin="$1/bin"
  mkdir -p "$bin"
  cat >"$bin/supabase" <<EOF
#!/usr/bin/env bash
echo '$json'
EOF
  chmod +x "$bin/supabase"
}

run_guard() { # <workdir> -> stdout+stderr combined, sets RC
  local work="$1"
  set +e
  OUTPUT="$(cd "$work" && PATH="$work/bin:$PATH" bash "$GUARD" 2>&1)"
  RC=$?
  set -e
}

# --- no supabase/migrations dir: agnostic no-op, never touches PATH -------
noop="$TMP/noop"
mkdir -p "$noop"
run_guard "$noop"
[[ "$RC" -eq 0 ]] || fail "no-op case: expected exit 0, got $RC ($OUTPUT)"

# --- clean match: every migration applied and on disk ----------------------
clean="$TMP/clean"
mkdir -p "$clean/supabase/migrations"
touch "$clean/supabase/migrations/20260101000000_init.sql"
fake_supabase "$clean" '{"migrations":[{"local":"20260101000000","remote":"20260101000000","time":"t"}],"message":"ok"}'
run_guard "$clean"
[[ "$RC" -eq 0 ]] || fail "clean match: expected exit 0, got $RC ($OUTPUT)"

# --- pending local migration (not yet applied): NOT drift -------------------
pending="$TMP/pending"
mkdir -p "$pending/supabase/migrations"
touch "$pending/supabase/migrations/20260101000000_init.sql"
fake_supabase "$pending" '{"migrations":[{"local":"20260101000000","remote":"","time":"t"}],"message":"ok"}'
run_guard "$pending"
[[ "$RC" -eq 0 ]] || fail "pending local migration must not be treated as drift, got $RC ($OUTPUT)"

# --- drift: DB has a migration this worktree's folder does not have --------
drift="$TMP/drift"
mkdir -p "$drift/supabase/migrations"
touch "$drift/supabase/migrations/20260101000000_init.sql"
fake_supabase "$drift" '{"migrations":[{"local":"20260101000000","remote":"20260101000000","time":"t"},{"local":"","remote":"20990101000000","time":"t2"}]}'
run_guard "$drift"
[[ "$RC" -eq 1 ]] || fail "drift case: expected exit 1, got $RC ($OUTPUT)"
grep -q "20990101000000" <<<"$OUTPUT" || fail "drift message must name the unexpected migration version: $OUTPUT"
grep -q "supabase db reset" <<<"$OUTPUT" || fail "drift message must name the fix command: $OUTPUT"

# --- supabase CLI unreachable: skip, not a failure --------------------------
unreachable="$TMP/unreachable"
mkdir -p "$unreachable/supabase/migrations" "$unreachable/bin"
touch "$unreachable/supabase/migrations/20260101000000_init.sql"
cat >"$unreachable/bin/supabase" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
cat >"$unreachable/bin/npx" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
chmod +x "$unreachable/bin/supabase" "$unreachable/bin/npx"
run_guard "$unreachable"
[[ "$RC" -eq 0 ]] || fail "unreachable DB: expected skip (exit 0), got $RC ($OUTPUT)"


# --- check.completed: with <proj-x> <theme> one event in the PROJ's event log; output and exit code as with logging off
PROJECTS="$TMP/projects"; EVENTS="$PROJECTS/PROJ-1-demo/logs/events.jsonl"; mkdir -p "$PROJECTS/PROJ-1-demo"
logged_guard() { # <workdir> <expected-rc> [args…] — strict logging, compared with a run with logging off
  local work="$1" want="$2" on off out_on out_off; shift 2
  set +e
  out_off="$(cd "$work" && PATH="$work/bin:$PATH" FACTORY_PROJECTS_DIR="$PROJECTS" FACTORY_LOG=off bash "$GUARD" "$@" 2>&1)"; off=$?
  out_on="$(cd "$work" && PATH="$work/bin:$PATH" FACTORY_PROJECTS_DIR="$PROJECTS" FACTORY_LOG_STRICT=1 bash "$GUARD" "$@" 2>&1)"; on=$?
  set -e
  [[ "$on" -eq "$want" && "$off" -eq "$want" ]] || fail "check.completed $work $*: exit $on (logging on) / $off (off), expected $want ($out_on)"
  [[ "$out_on" == "$out_off" ]] || fail "check.completed $work $*: logging changed the output: $out_on"
}
count() { if [[ -f "$EVENTS" ]]; then wc -l <"$EVENTS" | tr -d ' '; else echo 0; fi; }
expect_event() { # <count> <jq condition on the last event>
  [[ "$(count)" -eq "$1" ]] || fail "check.completed: expected $1 event(s), found $(count)"
  jq -e --slurp ".[-1] | .type == \"check.completed\" and .proj == \"PROJ-1\" and .theme == \"demo\" and .step == \"5\"
    and .data.check == \"migration-drift\" and .data.step == \"5\" and (.data.duration_ms | type == \"number\") and $2" "$EVENTS" >/dev/null \
    || fail "check.completed: last event does not match $2: $(cat "$EVENTS")"
}
logged_guard "$clean" 0 1 demo
expect_event 1 '.status == "ok" and .data.ok == true and .data.exit_code == 0 and .data.errors == 0'
logged_guard "$drift" 1 1 demo
expect_event 2 '.status == "failed" and .data.ok == false and .data.exit_code == 1 and .data.errors == 1'
logged_guard "$unreachable" 0 1 demo
expect_event 3 '.status == "skipped" and .data.ok == true and .data.exit_code == 0'
# nothing recorded: no PROJ arguments (old callers), no supabase/migrations, an unknown PROJ folder
logged_guard "$drift" 1; logged_guard "$noop" 0 1 demo; logged_guard "$clean" 0 2 other
[[ "$(count)" -eq 3 ]] || fail "check.completed: recorded without PROJ arguments, migrations folder or PROJ folder"


echo "migration drift guard tests: PASS"
