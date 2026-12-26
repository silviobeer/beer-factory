#!/usr/bin/env bash
# Deterministic behavior tests for findings ingestion, dedupe, reopen and the debt: marker harvest.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results
export FACTORY_LOG_STRICT=1 # a finding.lifecycle event that cannot be written fails the command

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }

run_suite() {
  local ledger="$1" label="$2" work
  work="$TMP/$label"
  mkdir -p "$work/specs/PROJ-1-test"

  set +e
  (cd "$work" && node "$ledger" add 1 test </dev/null) >"$work/empty.out" 2>&1
  local rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label: empty stdin returned $rc, expected 1"
  [[ ! -e "$work/specs/PROJ-1-test/5_progress/findings.json" ]] || fail "$label: empty stdin wrote a ledger"

  set +e
  printf '%s\n' '{"source":"coderabbit","severity":"major","category":{"name":"review"},"summary":"Bad category","file":"src/a.ts","line":1.5,"anchor":["symbol"]}' \
    | (cd "$work" && node "$ledger" add 1 test) >"$work/invalid.out" 2>&1
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label: invalid optional field types returned $rc, expected 1"
  [[ ! -e "$work/specs/PROJ-1-test/5_progress/findings.json" ]] || fail "$label: invalid optional field types wrote a ledger"

  set +e
  printf '%s\n' '{"source":"coderabbit","severity":"major","summary":"   "}' \
    | (cd "$work" && node "$ledger" add 1 test) >"$work/blank-summary.out" 2>&1
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label: whitespace-only summary returned $rc, expected 1"
  [[ ! -e "$work/specs/PROJ-1-test/5_progress/findings.json" ]] || fail "$label: whitespace-only summary wrote a ledger"

  set +e
  printf '%s\n' '{"source":"coderabbit","severity":"major","summary":"Bad wave"}' \
    | (cd "$work" && node "$ledger" add 1 test --wave nope) >"$work/invalid-wave.out" 2>&1
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label: invalid wave returned $rc, expected 1"
  [[ ! -e "$work/specs/PROJ-1-test/5_progress/findings.json" ]] || fail "$label: invalid wave wrote a ledger"

  printf '%s\n' \
    '{"source":"coderabbit","severity":"major","category":"review","summary":"First issue","file":"src/a.ts"}' \
    '{"source":"coderabbit","severity":"major","category":"review","summary":"Second issue","file":"src/a.ts"}' \
    | (cd "$work" && node "$ledger" add 1 test) >/dev/null
  [[ $(jq '.findings | length' "$work/specs/PROJ-1-test/5_progress/findings.json") -eq 2 ]] \
    || fail "$label: distinct unanchored findings collapsed"

  printf '%s\n' '{"source":"coderabbit","severity":"major","category":"review","summary":"  FIRST   issue ","file":"src/a.ts"}' \
    | (cd "$work" && node "$ledger" add 1 test) >/dev/null
  [[ $(jq '.findings | length' "$work/specs/PROJ-1-test/5_progress/findings.json") -eq 2 ]] \
    || fail "$label: genuine duplicate was added"

  local id
  id=$(jq -r '.findings[] | select(.summary == "First issue") | .id' "$work/specs/PROJ-1-test/5_progress/findings.json")
  (cd "$work" && node "$ledger" set-status 1 test "$id" fixed abc123) >/dev/null
  printf '%s\n' '{"source":"coderabbit","severity":"critical","category":"review","summary":"First issue","file":"src/a.ts"}' \
    | (cd "$work" && node "$ledger" add 1 test) >"$work/reopen.out"
  jq -e --arg id "$id" '.findings[] | select(.id == $id) | .status == "open" and .severity == "critical"' \
    "$work/specs/PROJ-1-test/5_progress/findings.json" >/dev/null || fail "$label: fixed finding was not reopened/escalated"
  grep -q 'REOPENED' "$work/reopen.out" || fail "$label: reopen was not reported"

  # A line identifies a location, not a concern: preserve distinct review text there.
  printf '%s\n' \
    '{"source":"coderabbit","severity":"minor","summary":"Validate regular image file","file":"src/catalog.tsx","line":307}' \
    '{"source":"coderabbit","severity":"major","summary":"Require manual browser provenance","file":"src/catalog.tsx","line":307}' \
    | (cd "$work" && node "$ledger" add 1 test) >/dev/null
  jq -e '[.findings[] | select(.file=="src/catalog.tsx")] | length==2 and ([.[].summary]|sort)==["Require manual browser provenance","Validate regular image file"] and ([.[].severity]|sort)==["high","low"]' \
    "$work/specs/PROJ-1-test/5_progress/findings.json" >/dev/null || fail "$label: different concerns at one line collapsed"
  printf '%s\n' '{"source":"coderabbit","severity":"critical","summary":"  VALIDATE regular   image file ","file":"src/catalog.tsx","line":307}' \
    | (cd "$work" && node "$ledger" add 1 test) >/dev/null
  jq -e '[.findings[] | select(.file=="src/catalog.tsx")] | length==2 and ([.[]|select(.summary=="Validate regular image file")][0].severity=="critical")' \
    "$work/specs/PROJ-1-test/5_progress/findings.json" >/dev/null || fail "$label: same-line genuine duplicate did not merge/escalate"

  # harvest: debt: markers become deferred debt findings; idempotent; quiet when there is nothing to do
  local hv="$TMP/$label-harvest"
  mkdir -p "$hv/specs/PROJ-1-test" "$hv/src/deep" "$hv/node_modules/x" "$hv/specs/PROJ-1-test/notes"
  printf 'a\n// debt: global lock, per-account locks if throughput matters\nb\n' >"$hv/src/a.ts"
  printf '# debt:no space note\n' >"$hv/src/deep/b.py"
  printf '// debt: ignored, vendored\n' >"$hv/node_modules/x/c.js"
  printf 'debt: ignored, a spec note\n' >"$hv/specs/PROJ-1-test/notes/n.md"
  (cd "$hv" && node "$ledger" harvest 1 test) >"$hv/out" || fail "$label: harvest failed"
  [[ $(jq '.findings | length' "$hv/specs/PROJ-1-test/5_progress/findings.json") -eq 2 ]] || fail "$label: harvest should find exactly the two src markers"
  jq -e '[.findings[] | select(.file == "src/a.ts")] | length == 1 and .[0].line == 2 and .[0].status == "deferred" and .[0].severity == "low" and .[0].source == "debt"
         and .[0].summary == "debt: global lock, per-account locks if throughput matters"
         and .[0].debt_marker == "global lock, per-account locks if throughput matters"' \
    "$hv/specs/PROJ-1-test/5_progress/findings.json" >/dev/null || fail "$label: harvested finding has the wrong shape"
  jq -e '[.findings[] | select(.file == "src/deep/b.py")][0].summary == "debt: no space note"' "$hv/specs/PROJ-1-test/5_progress/findings.json" >/dev/null \
    || fail "$label: marker without a space after the colon not harvested"
  (cd "$hv" && node "$ledger" harvest 1 test) >/dev/null
  [[ $(jq '.findings | length' "$hv/specs/PROJ-1-test/5_progress/findings.json") -eq 2 ]] || fail "$label: harvest is not idempotent"
  (cd "$hv" && node "$ledger" harvest 1 test nowhere) | grep -q 'does not exist' || fail "$label: a missing search root should be reported, not fatal"
  (cd "$hv" && node "$ledger" harvest 1 test src/a.ts) | grep -q 'does not exist' || fail "$label: a file as search root should be reported like a missing directory"
  mkdir "$hv/empty"; (cd "$hv" && node "$ledger" harvest 1 test empty) | grep -q 'no debt: markers' || fail "$label: no markers should be reported, not fatal"
  [[ $(jq '.findings | length' "$hv/specs/PROJ-1-test/5_progress/findings.json") -eq 2 ]] || fail "$label: an empty harvest changed the ledger"
  (cd "$hv" && node "$ledger" harvest 1 test .) >/dev/null
  [[ $(jq '[.findings[] | select(.file | startswith("node_modules") or startswith("specs"))] | length' "$hv/specs/PROJ-1-test/5_progress/findings.json") -eq 0 ]] \
    || fail "$label: harvest of the repo root must still skip node_modules and specs"
  mkdir -p "$hv/specs/PROJ-1-test/3-4_plan" "$hv/app/src"
  printf '{"app_root":"app"}\n' >"$hv/specs/PROJ-1-test/3-4_plan/wave-gate-config.json"
  printf '// debt: nested app debt\n' >"$hv/app/src/nested.ts"
  (cd "$hv" && node "$ledger" harvest 1 test --stage delivery) >/dev/null
  jq -e '.findings | length == 1 and .[0].file == "app/src/nested.ts"' "$hv/specs/PROJ-1-test/8_delivery/findings.json" >/dev/null || fail "$label: default harvest ignored configured app_root"
  for invalid_root in '../escape' '..\escape' '/tmp' ' '; do
    jq -n --arg app_root "$invalid_root" '{app_root:$app_root}' >"$hv/specs/PROJ-1-test/3-4_plan/wave-gate-config.json"
    if (cd "$hv" && node "$ledger" harvest 1 test >/dev/null 2>&1); then fail "$label: harvest accepted unsafe app_root '$invalid_root'"; fi
  done
  (cd "$hv" && node "$ledger" harvest 1 test empty) >/dev/null || fail "$label: explicit harvest root must override app_root"
  before=$(jq '.findings | length' "$hv/specs/PROJ-1-test/5_progress/findings.json")
  mkdir "$hv/huge"; yes 'x debt: filler marker text to make the grep output large' | head -c 60000000 >"$hv/huge/big.txt" || true
  set +e; (cd "$hv" && node "$ledger" harvest 1 test huge) >/dev/null 2>&1; rc=$?; set -e
  [[ "$rc" -eq 1 ]] || fail "$label: an oversized harvest must fail instead of truncating (got $rc)"
  [[ $(jq '.findings | length' "$hv/specs/PROJ-1-test/5_progress/findings.json") -eq "$before" ]] || fail "$label: a failed harvest changed the ledger"
  set +e; (cd "$hv" && node "$ledger" harvest 1) >/dev/null 2>&1; rc=$?; set -e
  [[ "$rc" -eq 64 ]] || fail "$label: harvest without a theme returned $rc, expected 64"
}

# Attribution fields and finding.lifecycle telemetry.
attribution_suite() {
  local ledger="$1" work="$TMP/attribution" events qa rc
  mkdir -p "$work/specs/PROJ-2-attr"
  events="$work/specs/PROJ-2-attr/logs/events.jsonl"; qa="$work/specs/PROJ-2-attr/6_qa/findings.json"
  run() { (cd "$work" && node "$ledger" "$@"); }

  # Flags fill every record that does not carry the field itself; a record's own value wins.
  printf '%s\n' \
    '{"source":"qa","severity":"high","summary":"Leaks token","file":"src/auth.ts","review_axis":"security"}' \
    '{"source":"qa","severity":"low","summary":"Slow list","file":"src/list.ts"}' \
    | run add 2 attr --stage qa --story PROJ-2-PRD-1-US-3 --author-role backend-implementer --author-model opus \
        --axis spec --root-cause implementation --wave 2 >/dev/null
  jq -e '.findings | length == 2
    and all(.[]; .story_id == "PROJ-2-PRD-1-US-3" and .author_role == "backend-implementer" and .author_model == "opus"
                 and .root_cause_phase == "implementation" and .wave == 2)
    and ([.[] | .review_axis] == ["security", "spec"])' "$qa" >/dev/null || fail "attribution: flags or record fields not stored: $(cat "$qa")"
  jq -se 'length == 2 and all(.[]; .type == "finding.lifecycle" and .data.action == "add" and .data.to_status == "open"
      and .data.stage == "qa" and .step == "6" and .wave == 2 and .refs.story_id == "PROJ-2-PRD-1-US-3"
      and (.refs.finding_id | test("^F-PROJ-2-00[12]$")) and .data.author_role == "backend-implementer"
      and (has("data") and (.data | has("from_status") | not)))' "$events" >/dev/null || fail "attribution: add events wrong: $(cat "$events")"

  # A merge keeps the recorded attribution and fills only missing fields.
  printf '%s\n' '{"source":"review","severity":"high","summary":"Leaks token","file":"src/auth.ts","story_id":"PROJ-2-PRD-9-US-9","root_cause_phase":"prd"}' \
    | run add 2 attr --stage qa >/dev/null
  jq -e '.findings[0] | .story_id == "PROJ-2-PRD-1-US-3" and .root_cause_phase == "implementation"' "$qa" >/dev/null \
    || fail "attribution: a merge overwrote recorded attribution"
  [ "$(jq -sr '.[-1] | .data.action + " " + .data.reported_by + " " + .data.from_status' "$events")" = "merge review open" ] \
    || fail "attribution: merge event missing"

  # set-status records the root cause once it is known; the lifecycle carries from/to, the commit ref and attempts.
  run record-attempt 2 attr F-PROJ-2-001 >/dev/null
  run set-status 2 attr F-PROJ-2-001 fixed abc123 --root-cause architecture >/dev/null
  jq -e '.findings[0].root_cause_phase == "architecture"' "$qa" >/dev/null || fail "attribution: set-status --root-cause not stored"
  jq -se '.[-2].data.action == "record-attempt" and .[-2].data.fix_attempts == 1
    and (.[-1] | .data.action == "set-status" and .data.from_status == "open" and .data.to_status == "fixed"
      and .data.root_cause_phase == "architecture" and .refs.commit == "abc123" and .data.severity == "high")' "$events" >/dev/null \
    || fail "attribution: set-status/record-attempt events wrong"
  printf '%s\n' '{"source":"qa","severity":"high","summary":"Leaks token","file":"src/auth.ts"}' | run add 2 attr --stage qa >/dev/null
  jq -se '.[-1] | .data.action == "reopen" and .data.from_status == "fixed" and .data.to_status == "open" and .data.reopen_count == 1' \
    "$events" >/dev/null || fail "attribution: reopen event wrong"
  run auto-defer 2 attr >/dev/null
  jq -se '.[-1] | .type == "finding.lifecycle" and .status == "deferred" and .data.action == "auto-defer"
    and .data.from_status == "open" and .data.to_status == "deferred" and .data.severity == "low"' "$events" >/dev/null \
    || fail "attribution: auto-defer event wrong"

  # Validation: bad values fail before anything is written; flags only where they belong.
  local before; before="$(wc -l <"$events")"
  for bad in "--axis style" "--root-cause qa" "--author-role Frontend" "--story US/1"; do
    rc=0; printf '%s\n' '{"source":"qa","severity":"high","summary":"z"}' | run add 2 attr --stage qa $bad >/dev/null 2>&1 || rc=$?
    [ "$rc" -ne 0 ] || fail "attribution: '$bad' was accepted"
  done
  rc=0; printf '%s\n' '{"source":"qa","severity":"high","summary":"z","review_axis":"style"}' | run add 2 attr --stage qa >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || fail "attribution: an unknown review_axis in a record was accepted"
  rc=0; run auto-defer 2 attr --axis spec >/dev/null 2>&1 || rc=$?; [ "$rc" -eq 64 ] || fail "attribution: flags on auto-defer must be a usage error ($rc)"
  [ "$(jq '.findings | length' "$qa")" -eq 2 ] && [ "$(wc -l <"$events")" -eq "$before" ] || fail "attribution: a refused call wrote something"

  # Without a state.json the stage names the step; FACTORY_LOG=off writes no event and still writes the ledger.
  printf '%s\n' '{"source":"cross-review","severity":"low","summary":"concept gap"}' | FACTORY_LOG=off run add 2 attr --stage concept >/dev/null
  [ "$(wc -l <"$events")" -eq "$before" ] || fail "attribution: FACTORY_LOG=off still wrote an event"
  printf '%s\n' '{"source":"cross-review","severity":"low","summary":"concept gap 2"}' | run add 2 attr --stage concept >/dev/null
  jq -se '.[-1] | .step == "1" and .data.stage == "concept"' "$events" >/dev/null || fail "attribution: pre-run step not taken from the stage"
  # A log that cannot be written never blocks the ledger unless FACTORY_LOG_STRICT=1.
  rm -f "$events"; mkdir -p "$events"
  printf '%s\n' '{"source":"qa","severity":"low","summary":"after broken log"}' | FACTORY_LOG_STRICT= run add 2 attr --stage qa >/dev/null 2>"$work/warn" \
    || fail "attribution: a failed event must not fail the ledger write"
  grep -q 'event not recorded' "$work/warn" || fail "attribution: a failed event must warn"
  jq -e '[.findings[] | select(.summary == "after broken log")] | length == 1' "$qa" >/dev/null || fail "attribution: ledger not written"
  rc=0; printf '%s\n' '{"source":"qa","severity":"low","summary":"strict broken log"}' | run add 2 attr --stage qa >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || fail "attribution: FACTORY_LOG_STRICT=1 must surface a failed event ($rc)"
}

run_suite "$ROOT/skills/beerfac_4-dev/scripts/findings.mjs" shared
attribution_suite "$ROOT/skills/beerfac_4-dev/scripts/findings.mjs"

echo 'findings behavior tests: PASS'
