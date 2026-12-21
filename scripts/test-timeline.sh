#!/usr/bin/env bash
# factory timeline: per-phase time table, review rounds, counter-metrics and recorded stop reasons;
# factory state transition ... blocked --reason: every stop keeps its cause in .stops;
# the transition telemetry (phase.changed, step.changed; no loop.closed: only the wave gate closes loops) in logs/events.jsonl;
# the telemetry sections, the evidence-file fallback labels and the --all overview on the fixtures under scripts/fixtures/timeline.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results
export FACTORY_LOG_STRICT=1 # every transition event must be valid and written

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-timeline: $*" >&2; exit 1; }
FACTORY="bash $ROOT/skills/beerfac_factory/scripts/factory"
NOW=2026-11-02T18:00:00+00:00

cd "$TMP"; git init -q; git config user.email t@example.invalid; git config user.name t
mkdir -p specs/PROJ-1-demo/3-4_plan specs/PROJ-1-demo/5_progress
echo a >a; git add -A; git commit -qm init; base="$(git rev-parse HEAD)"
$FACTORY state init 1 demo >/dev/null
set_state() { $FACTORY state set 1 demo "$1" "$2" >/dev/null; }

# --- state transition --reason ------------------------------------------------
for p in "CP1 running" "CP1 approved" "P0 running"; do $FACTORY state transition 1 demo $p >/dev/null; done
$FACTORY state transition 1 demo P0 blocked --reason "supabase CLI missing" >/dev/null
[ "$($FACTORY state get 1 demo '.stop.reason')" = "supabase CLI missing" ] || fail "--reason must set .stop.reason"
$FACTORY state transition 1 demo P0 running >/dev/null
set_state .stop '{"reason":"set first","at":"2026-11-02T10:00:00+00:00"}'
$FACTORY state transition 1 demo P0 blocked >/dev/null
$FACTORY state transition 1 demo P0 running >/dev/null
$FACTORY state transition 1 demo P0 blocked >/dev/null
[ "$($FACTORY state get 1 demo '.stops | map(.reason // "none") | join("|")')" = "supabase CLI missing|set first|none" ] \
  || fail "stops must keep every cause: a reused .stop is not recorded twice, a missing cause stays null"
rc=0; $FACTORY state transition 1 demo P0 running --reason x >/dev/null 2>&1 || rc=$?; [ "$rc" = 1 ] || fail "--reason outside blocked must exit 1, got $rc"
rc=0; $FACTORY state transition 1 demo P0 blocked --reason >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "bare --reason must exit 64, got $rc"

# --- state append ----------------------------------------------------------
rc=0; $FACTORY state append 1 demo .history '{}' >/dev/null 2>&1 || rc=$?; [ "$rc" = 1 ] || fail "append to .history must be refused"
set_state .scalar '"s"'
rc=0; $FACTORY state append 1 demo .scalar '1' >/dev/null 2>&1 || rc=$?; [ "$rc" = 1 ] || fail "append to a non-array must fail"

# --- timeline fixture (deterministic history through the state writer) --------
set_state .base_sha "\"$base\""
set_state .waves '{"current":1,"total":1,"stories":{"US-1":"done","US-2":"done"}}'
jq '.history = [{"from":"CP1:pending","to":"CP1:running","at":"2026-11-02T09:00:00+00:00"},{"from":"CP1:running","to":"CP1:approved","at":"2026-11-02T10:00:00+00:00"},{"from":"CP1:approved","to":"P0:running","at":"2026-11-02T10:30:00+00:00"},{"from":"P0:running","to":"P0:blocked","at":"2026-11-02T10:40:00+00:00"},{"from":"P0:blocked","to":"P0:running","at":"2026-11-02T11:40:00+00:00"},{"from":"P0:running","to":"P0:blocked","at":"2026-11-02T11:50:00+00:00"},{"from":"P0:blocked","to":"P0:running","at":"2026-11-02T11:55:00+00:00"},{"from":"P0:running","to":"P0:done","at":"2026-11-02T12:00:00+00:00"},{"from":"P0:done","to":"P5:running","at":"2026-11-02T12:10:00+00:00"},{"from":"P5:running","to":"P5:done","at":"2026-11-02T16:10:00+00:00"},{"from":"P5:done","to":"P6:running","at":"2026-11-02T16:30:00+00:00"}]
  | .stops = [{"phase":"P0","from":"P0:running","at":"2026-11-02T11:50:00+00:00","reason":"design token drift | not wired","stop_at":null}]' \
  specs/PROJ-1-demo/state.json >specs/PROJ-1-demo/state.tmp && mv specs/PROJ-1-demo/state.tmp specs/PROJ-1-demo/state.json
set_state .cross_review '[{"mode":"plan","round":1,"reviewer_provider":"codex","findings_added":5,"at":"2026-11-02T09:30:00+00:00"},{"mode":"plan","round":2,"reviewer_provider":"codex","findings_added":0,"at":"2026-11-02T09:50:00+00:00"},{"mode":"docs","round":1,"reviewer_provider":"claude","degraded_fallback":true,"findings_added":2,"at":"2026-11-02T17:00:00+00:00"}]'
set_state .lanes '[{"provider":"claude","role":"writer","phase":"P5","started_at":"2026-11-02T12:10:00+00:00","ended_at":"2026-11-02T14:10:00+00:00","exit_code":1,"tokens":12345},{"provider":"claude","role":"peer","phase":"P5","started_at":"2026-11-02T12:10:00+00:00","ended_at":"2026-11-02T12:40:00+00:00","exit_code":0}]'
printf '%s\n' '{"source":"qa","severity":"high","summary":"x","file":"a"}' '{"source":"review","severity":"low","summary":"y","file":"b"}' | $FACTORY findings add 1 demo >/dev/null
echo b >b; git add -A; GIT_AUTHOR_DATE="2026-11-02T13:00:00+00:00" git commit -qm "feat: thing"
echo c >c; git add -A; GIT_AUTHOR_DATE="2026-11-02T14:00:00+00:00" git commit -qm "fix(api): oops"
echo d >d; git add -A; GIT_AUTHOR_DATE="2026-11-02T09:00:00+00:00" git commit -qm "fix: before approval"

# lifecycle: one finding fixed, then re-reported open (reopened), one fixed and kept
id="$(jq -r '.findings[] | select(.source == "qa") | .id' specs/PROJ-1-demo/5_progress/findings.json)"
$FACTORY findings set-status 1 demo "$id" fixed >/dev/null
printf '%s\n' '{"source":"qa","severity":"high","summary":"x","file":"a"}' | $FACTORY findings add 1 demo >/dev/null
$FACTORY findings set-status 1 demo "$id" fixed >/dev/null
# first-pass yield: 3 ACs passed, one only after a retry; a fourth never passed
echo '{"version":2,"wave":"1","commands":[{"id":"AC-1","status":"passed","attempts":1},{"id":"AC-2","status":"passed","attempts":1},{"id":"AC-3","status":"passed","attempts":2},{"id":"AC-4","status":"failed","attempts":3}]}' >specs/PROJ-1-demo/5_progress/ralph-wave-1.json
# gate command durations: the AC fixture above has none (older evidence must not break); add a regression list with durations,
# executed and reused results, more than five entries to prove the top-5 cut
jq '.commands[0] += {duration_seconds:45,reused:false} | .commands[1] += {duration_seconds:0,reused:true}
  | .regressions = [{label:"web suite",status:"passed",duration_seconds:782,reused:false},{label:"api suite",status:"passed",duration_seconds:120,reused:false},{label:"lint",status:"passed",duration_seconds:3,reused:false},{label:"types",status:"passed",duration_seconds:59,reused:false},{label:"e2e",status:"passed",duration_seconds:60,reused:false},{label:"cached suite",status:"passed",duration_seconds:0,reused:true},{label:"legacy suite",status:"passed"}]' \
  specs/PROJ-1-demo/5_progress/ralph-wave-1.json >"$TMP/ralph.tmp" && mv "$TMP/ralph.tmp" specs/PROJ-1-demo/5_progress/ralph-wave-1.json
# CI cycles through the state writer
$FACTORY state append 1 demo .pr.ci_rounds '{"at":"2026-11-02T17:10:00+00:00","result":"red","failing":["lint"]}'
$FACTORY state append 1 demo .pr.ci_rounds '{"at":"2026-11-02T17:40:00+00:00","result":"green"}'
# attention: CP1 decision log
printf '## CP1\n\n### D-1-01: a\n### D-1-02: b\n' >specs/PROJ-1-demo/decisions.md
set_state .decision_log specs/PROJ-1-demo/decisions.md
set_state .cross_review "$($FACTORY state get 1 demo '.cross_review + [{"mode":"plan","round":4,"reviewer_provider":"codex","findings_added":1,"at":"2026-11-02T09:55:00+00:00"}]')"

out="$($FACTORY timeline 1 demo --now "$NOW")"
has() { grep -qF -- "$1" <<<"$out" || { printf '%s\n' "$out" >&2; fail "output lacks: $1"; }; }
has "| CP1 | 2026-11-02 09:00 | 1h 30m | 1h 0m | 0m | 30m | plan r1: +5, plan r2: +0, plan r4: +1 |"
has "| P0 | 2026-11-02 10:30 | 1h 40m | 25m | 1h 5m | 10m |"
has "| P6 (open) | 2026-11-02 16:30 | 1h 30m | 1h 30m | 0m | 0m | docs r1: +2 |"
has "2 (2h 30m, 1 failed, 12,345)"
has "Tokens: 1 of 2 lanes reported usage"
has "QA findings: 1 (0.5 per story, 2 stories)"
has "Rework commits after CP1 approval: 1"
has "fix(api): oops"
has "degraded (same-provider) fallback: 1"
has "| P0 | 2026-11-02 10:40 | 1h 0m | not recorded |"
has "| P0 | 2026-11-02 11:50 | 5m | design token drift \\| not wired |"

has "Finding lifecycle: 1 fixed, median time to fix 0m (over 1), 1 reopened after a fix"
has "First-pass yield: 2/3 ACs passed on attempt 1 (67%)"
has "wave 1: 2/3 first pass, 1 not passed"
has "Slowest gate commands: web suite (wave 1) 13m02s, api suite (wave 1) 2m00s, e2e (wave 1) 1m00s, types (wave 1) 59s, AC-1 (wave 1) 45s; 2 reused results not counted"
has "CI (P8): 2 polls, 1 red, first poll to green 30m"
has "Human attention: 2 stops, 2 resumes, 2 CP1 decisions, 1 manually requested review rounds"

# --all: one row per PROJ
all="$($FACTORY timeline --all specs --now "$NOW")"
grep -qF "| PROJ-1 demo |" <<<"$all" || { printf '%s\n' "$all" >&2; fail "--all lacks the PROJ row"; }
[ "$($FACTORY timeline --all specs --now "$NOW" --json | jq length)" = 1 ] || fail "--all json must list one PROJ"
rc=0; $FACTORY timeline --all nowhere >/dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || fail "--all with a missing dir should exit 2, got $rc"

# the P0 blocked at 10:40 predates .stops: it must read "not recorded", never a guess
json="$($FACTORY timeline 1 demo --now "$NOW" --json)"
[ "$(jq '.counter_metrics.stops | length' <<<"$json")" = 2 ] || fail "json: expected two stops"
[ "$(jq -r '.counter_metrics.stops[0].reason' <<<"$json")" = null ] || fail "json: oldest stop must have no reason"
[ "$(jq '.phases[] | select(.phase == "P0") | .stops' <<<"$json")" = 2 ] || fail "json: P0 stop count"
[ "$(jq -c '.counter_metrics.gate_commands | [.executed, .reused, (.slowest | length), .slowest[0].name, .slowest[0].kind, .slowest[0].duration_seconds]' <<<"$json")" = '[6,2,5,"web suite","regression",782]' ] || fail "json: gate_commands"
# evidence without any duration (older runs) must still produce a report
echo '{"version":2,"wave":"1","commands":[{"id":"AC-1","status":"passed","attempts":1}]}' >specs/PROJ-1-demo/5_progress/ralph-wave-1.json
$FACTORY timeline 1 demo --now "$NOW" | grep -qF "Slowest gate commands: n/a" || fail "older evidence must read n/a"
[ "$($FACTORY timeline 1 demo --now "$NOW" --json | jq -c '.counter_metrics.gate_commands')" = '{"executed":0,"reused":0,"slowest":[]}' ] || fail "json: gate_commands without durations"

# --- Outer Ralph rounds (.rounds of ralph-wave-N.json) ---------------------------------------------------------
# wave 1: three ac-only rounds and a full gate; wave 2: older evidence without rounds; wave 3: an infrastructure stop first.
runs() { jq -nc --argjson bad "$1" '[range(0;8) | {id:("AC-"+(.+1|tostring)), status:(if . < $bad then "failed" else "passed" end), duration_seconds:5}]'; }
round() { # <n> <mode> <outcome> <seconds> <run> <reused> <failed-json> <bad-count>
  jq -nc --argjson n "$1" --arg mode "$2" --arg outcome "$3" --argjson dur "$4" --argjson run "$5" --argjson reused "$6" --argjson failed "$7" --argjson runs "$(runs "$8")" \
    '{round:$n,mode:$mode,outcome:$outcome,duration_seconds:$dur,acs:{total:8,run:$run,reused:$reused,shared_failed:0,failed:$failed,deferred:[],runs:$runs}}'
}
ac8() { jq -nc '[range(0;8) | {id:("AC-"+(.+1|tostring)),status:"passed",attempts:2}]'; }
printf '%s\n' "$(jq -nc --argjson c "$(ac8)" --argjson r "[$(round 1 ac-only failed 412 8 0 '["AC-1","AC-2"]' 2),$(round 2 ac-only failed 188 8 0 '["AC-1"]' 1),$(round 3 ac-only passed 95 3 5 '[]' 0),$(round 4 full passed 640 0 8 '[]' 0)]" '{version:2,wave:"1",commands:$c,rounds:$r}')" >specs/PROJ-1-demo/5_progress/ralph-wave-1.json
echo '{"version":2,"wave":"2","commands":[{"id":"AC-1","status":"passed","attempts":1},{"id":"AC-2","status":"passed","attempts":3}]}' >specs/PROJ-1-demo/5_progress/ralph-wave-2.json
printf '%s\n' "$(jq -nc --argjson c "$(ac8)" --argjson r "[$(round 1 ac-only infrastructure_failed 7 1 0 '[]' 0),$(round 2 ac-only passed 60 8 0 '[]' 0)]" '{version:2,wave:"3",commands:$c,rounds:$r}')" >specs/PROJ-1-demo/5_progress/ralph-wave-3.json
out="$($FACTORY timeline 1 demo --now "$NOW")"
has "wave 1: 3 ac-only rounds (6m52s, 3m08s, 1m35s) + full 10m40s; ACs run/reused/failed 8/0/2 → 8/0/1 → 3/5/0"
has "Outer Ralph rounds: 6 gate rounds (5 ac-only, 1 full)"
has "wave 3: 2 ac-only rounds (7s infrastructure_failed, 1m00s); ACs run/reused/failed 1/0/0 → 8/0/0"
has "wave 1: 6/8 passed in round 1"
has "wave 3: 8/8 passed in round 1 (first round with a verdict: 2)"
has "wave 2: 1/2 first pass"
has "ACs passed in round 1 (waves with round evidence) or on attempt 1 (older evidence)"
json="$($FACTORY timeline 1 demo --now "$NOW" --json)"
[ "$(jq -c '.counter_metrics.outer_ralph | [.recorded, (.waves | map(.wave)), .totals.rounds, .totals.ac_only_rounds, .totals.full_rounds, .totals.duration_seconds]' <<<"$json")" = '[true,[1,3],6,5,1,1402]' ] || fail "json: outer_ralph $(jq -c .counter_metrics.outer_ralph.totals <<<"$json")"
[ "$(jq -c '.counter_metrics.first_pass_yield.waves | map([.wave, .basis, .first_pass, .acs])' <<<"$json")" = '[[1,"round",6,8],[2,"attempt",1,2],[3,"round",8,8]]' ] || fail "json: first_pass_yield waves $(jq -c .counter_metrics.first_pass_yield.waves <<<"$json")"
# evidence without any rounds (every older run) keeps the old reading
echo '{"version":2,"wave":"1","commands":[{"id":"AC-1","status":"passed","attempts":1},{"id":"AC-2","status":"passed","attempts":1},{"id":"AC-3","status":"passed","attempts":2},{"id":"AC-4","status":"failed","attempts":3}]}' >specs/PROJ-1-demo/5_progress/ralph-wave-1.json
rm specs/PROJ-1-demo/5_progress/ralph-wave-2.json specs/PROJ-1-demo/5_progress/ralph-wave-3.json
out="$($FACTORY timeline 1 demo --now "$NOW")"
has "First-pass yield: 2/3 ACs passed on attempt 1 (67%)"
has "Outer Ralph rounds: n/a (no rounds in the ralph-wave evidence)"
[ "$($FACTORY timeline 1 demo --now "$NOW" --json | jq -c '.counter_metrics.outer_ralph')" = '{"recorded":false,"waves":[],"totals":{"rounds":0,"ac_only_rounds":0,"full_rounds":0,"duration_seconds":0}}' ] || fail "json: outer_ralph without rounds"
# deferred ACs (ac_only_defer_after_red) were never run: they count neither as passed nor as run, in the report or in the yield
jq -nc '{version:2,wave:"1",commands:[{id:"AC-1",status:"failed",attempts:1},{id:"AC-2",status:"deferred",attempts:1},{id:"AC-3",status:"deferred",attempts:1}],
  rounds:[{round:1,mode:"ac-only",outcome:"failed",duration_seconds:100,acs:{total:3,run:3,reused:0,shared_failed:0,failed:["AC-1"],deferred:[],runs:[{id:"AC-1",status:"failed"},{id:"AC-2",status:"passed"},{id:"AC-3",status:"passed"}]}},
          {round:2,mode:"ac-only",outcome:"failed",duration_seconds:20,acs:{total:3,run:1,reused:0,shared_failed:0,failed:["AC-1"],deferred:["AC-2","AC-3"],runs:[{id:"AC-1",status:"failed"}]}}]}' >specs/PROJ-1-demo/5_progress/ralph-wave-1.json
out="$($FACTORY timeline 1 demo --now "$NOW")"
has "wave 1: 2 ac-only rounds (1m40s, 20s); ACs run/reused/failed 3/0/1 → 1/0/1 (+2 deferred)"
has "wave 1: 2/3 passed in round 1"
has "First-pass yield: 2/3 ACs passed in round 1 (67%)"
# malformed round entries must not break the report
echo '{"version":2,"wave":"1","commands":[{"id":"AC-1","status":"passed","attempts":1}],"rounds":["x",null,{"mode":"ac-only"}]}' >specs/PROJ-1-demo/5_progress/ralph-wave-1.json
$FACTORY timeline 1 demo --now "$NOW" >/dev/null || fail "malformed rounds broke the report"

# --- transition telemetry (state.sh -> log.mjs) ---------------------------------------------------------------
mkdir -p specs/PROJ-2-tele specs/PROJ-3-clean
EV=specs/PROJ-2-tele/logs/events.jsonl
ev() { jq -se "$1" "$EV" >/dev/null || { cat "$EV" >&2; fail "telemetry: $2"; }; }
$FACTORY state init 2 tele >/dev/null
[ ! -e "$EV" ] || fail "init must not log a transition"
for p in "CP1 running" "CP1 approved" "P0 running" "P0 done" "P5 running" "P5 done" "P6 running"; do $FACTORY state transition 2 tele $p >/dev/null; done
ev '[.[] | select(.type == "phase.changed") | .data.to] == ["CP1:running","CP1:approved","P0:running","P0:done","P5:running","P5:done","P6:running"]
  and ([.[] | select(.type == "phase.changed")][0] | .data.from == "CP1:pending" and .phase == "CP1" and .status == "ok")' "phase.changed per transition"
ev '[.[] | select(.type == "step.changed") | [.step, .data.status, .data.to]] == [["5","running","CP1:running"],["5","done","P5:done"],["6","running","P6:running"]]' \
  "step.changed only when the step's own status moves"
# A P6 stop carries its reason; the P6 fix loop writes no loop.closed / loop.iteration (only the wave gate closes loops).
printf '%s\n' '{"source":"qa","severity":"high","summary":"h","file":"h"}' | $FACTORY findings add 2 tele --stage qa >/dev/null
$FACTORY state transition 2 tele P6 blocked --reason "F-PROJ-2-001 failed three repairs" >/dev/null
ev '(map(select(.type == "phase.changed"))[-1] | .status == "blocked" and .data.reason == "F-PROJ-2-001 failed three repairs")
  and (map(select(.type == "step.changed"))[-1] | .step == "6" and .data.status == "blocked" and .data.reason == "F-PROJ-2-001 failed three repairs")' \
  "a stop carries its reason"
$FACTORY state transition 2 tele P6 running >/dev/null
$FACTORY findings set-status 2 tele F-PROJ-2-001 fixed abc >/dev/null
$FACTORY state transition 2 tele P6 done >/dev/null
ev 'map(select(.type == "loop.closed" or .type == "loop.iteration")) == []' "P6 transitions must not close a loop"
$FACTORY state init 3 clean >/dev/null
for p in "CP1 running" "CP1 approved" "P0 running" "P0 done" "P5 running" "P5 done" "P6 running" "P6 done"; do $FACTORY state transition 3 clean $p >/dev/null; done
[ "$(jq -s 'map(select(.type == "loop.closed")) | length' specs/PROJ-3-clean/logs/events.jsonl)" = 0 ] || fail "a clean P6 must not close a loop"
# Telemetry never blocks a transition: FACTORY_LOG=off writes nothing; a broken log only warns unless strict.
lines="$(wc -l <specs/PROJ-3-clean/logs/events.jsonl)"
FACTORY_LOG=off $FACTORY state transition 3 clean P7 pending >/dev/null
[ "$(wc -l <specs/PROJ-3-clean/logs/events.jsonl)" = "$lines" ] || fail "FACTORY_LOG=off still logged"
mv specs/PROJ-3-clean/logs specs/PROJ-3-clean/logs.bak; printf 'x' >specs/PROJ-3-clean/logs
FACTORY_LOG_STRICT= $FACTORY state transition 3 clean P7 running >/dev/null 2>"$TMP/warn" || fail "a failed event must not fail the transition"
grep -q 'event not recorded' "$TMP/warn" || fail "a failed event must warn"
rc=0; $FACTORY state transition 3 clean P7 done >/dev/null 2>&1 || rc=$?
[ "$rc" = 1 ] && [ "$($FACTORY state get 3 clean '.phase + ":" + .status')" = "P7:done" ] || fail "strict mode must fail after the state write (rc $rc)"
# A slow event-log lock never holds the state lock: while a transition waits for logs/.events.lock, another lane's
# state mutation goes through at once (the transition only warns).
rm -f specs/PROJ-3-clean/logs; mv specs/PROJ-3-clean/logs.bak specs/PROJ-3-clean/logs
mkdir specs/PROJ-3-clean/logs/.events.lock
FACTORY_LOG_STRICT= FACTORY_LOG_LOCK_TIMEOUT_MS=3000 $FACTORY state transition 3 clean P8 running >/dev/null 2>&1 & tpid=$!
for _ in $(seq 50); do [ "$($FACTORY state get 3 clean .phase)" = P8 ] && break; sleep 0.1; done
started=$SECONDS
FACTORY_LOG=off $FACTORY state set 3 clean .notes '"parallel lane"' >/dev/null || fail "a state mutation failed while a transition waited for the event log"
[ $((SECONDS - started)) -lt 2 ] || fail "a waiting transition held the state lock for $((SECONDS - started))s"
wait "$tpid" || fail "a transition with a busy event log must not fail outside strict mode"
rmdir specs/PROJ-3-clean/logs/.events.lock

# --- telemetry sections (scripts/fixtures/timeline) --------------------------------------------------------------------
# PROJ-901-telemetry: a run with a full event log and no ralph-wave/quality evidence (events are the primary source);
# PROJ-902-legacy: an old run without any telemetry, its expected output captured before the telemetry sections existed;
# PROJ-903-evidence: no event log, but the new evidence fields (context-load.json, rounds[].stages, timed quality records).
FIX="$ROOT/scripts/fixtures/timeline"
FX="$TMP/fx"; mkdir -p "$FX"; cp -R "$FIX/projects/." "$FX/"
LOG_MJS="$ROOT/skills/beerfac_4-dev/scripts/log.mjs" EVENTS="$FX/PROJ-901-telemetry/logs/events.jsonl" node --input-type=module -e '
  import { readFileSync } from "node:fs";
  const { validateEvent } = await import(process.env.LOG_MJS);
  const lines = readFileSync(process.env.EVENTS, "utf8").split("\n").filter(Boolean);
  for (const [i, line] of lines.entries()) { const e = validateEvent(JSON.parse(line)); if (e.length) { console.error(`line ${i + 1}: ${e.join("; ")}`); process.exit(1); } }
' || fail "fixture events.jsonl must be schema-valid"
TL() { FACTORY_PROJECTS_DIR="$FX" $FACTORY timeline "$@"; }
TNOW=2026-11-11T12:00:00Z
out="$(TL 901 telemetry --now "$TNOW")"
has "## Worker Initial Load & Token Usage"
has "| 1 | PROJ-901-PRD-1-US-1 | frontend-implementer | standard | claude-sonnet-4-6 | 6,080 (proj-architecture 1,400) | 9,800 → 16,400 | 61,200 | 485,600 | 88% | 34 | \$1.84 | yes |"
has "| 1 | PROJ-901-PRD-1-US-2.backend | backend-implementer | strong | gpt-5.1-codex | 5,130 (proj-architecture 1,400) | 11,200 → 17,900 | 88,000 | 782,000 | 84% | 41 | unavailable (Codex) | no |"
has "| 1 | PROJ-901-PRD-1-US-2.frontend | frontend-implementer | standard | gemini-3-pro | 6,230 (proj-architecture 1,400) | – | – | – | – | – | – | no |"
# Every total states its coverage; a Codex worker's cost is unavailable, never 0.
has "- Totals (only the workers that reported them): tokens 1,537,800 (3 of 4 workers with usage); cost \$2.76 (2 of 4 workers with a cost; unavailable for 1 Codex worker, Codex reports no cost)"
has "- Coverage by provider: claude: 2 matched, 0 partial, 1 missing; codex: 0 matched, 1 partial (cost unavailable), 0 missing"
has "- Duplicated Claude preamble: 4 workers with agent file (1,360 tokens repeated across compiled briefs; Claude only)"
has "## Loops & Convergence"
has "| outer_ralph | 1 | 2/5 | 1→0 (solved) | 1 | 0 | 0 | 0 | 0 | resolved |"
has "| wave_gate | 1 | 1/– | 0 (solved) | 0 | 0 | 0 | 0 | 0 | first_pass |"
has "- Clean resolution: 4 of 4 loops closed first pass or resolved; 0 hit their cap"
for gone in inner_ralph cross_review quality_mutation quality_sonar p6_qa_fix p8_ci "Review findings P0/P1/P2/P3" "evidence files"; do
  grep -qF -- "$gone" <<<"$out" && { printf '%s\n' "$out" >&2; fail "901 must not show: $gone"; }
done
has "## Gate & Quality Gate Breakdown"
has "| 1 | 3 | full | passed | 21m50s | 11s | 2s | 7s | 4s | 5s | 10m10s | 45s | 6s | 9m20s |"
has "| all | 6 | | | 58m05s |"
has "- Nested work (measured inside a stage above, not additive):"
has "  - wave 1 round 3: Dev server 38s (in Smoke), Build 3m10s + CodeRabbit 5m40s (in Build + review)"
has "- Reuse: ACs 8 run / 13 reused (62% reused); regressions 6 run / 3 reused (2 same code, 1 cross-wave); static checks 4 run / 8 reused"
has "- CodeRabbit: 2 reviews (full, incremental), 29 files in scope, 5 raw findings, 7m40s"
has "| mutation | 2 | 2 | 0 | 2 | 48m20s | failed, exit 1, 3/120 survivors |"
has "| sonar-issues | 1 | 0 | 0 | 1 | 2s | ok, exit 0, 2 open issues |"
has "- Timeout headroom warnings: 1 (worst PROJ-901-PRD-1-US-2-AC-3 4m10s of 5m00s, 83%)"
has "- Waits (included inside stage wall time, not additive):"
has "  - Lock waits: 1, 4s in total (longest 4s on build; 0 timed out)"
has "  - Rate limits: 1 retry, 1m00s backoff"
# Root causes case by case, no counts or rankings.
has "## Root-Cause & Attribution"
has "| F-PROJ-901-001 | high | qa | fixed | PROJ-901-PRD-1-US-2 | implementation | spec | backend-implementer · gpt-5.1-codex |"
has "| F-PROJ-901-004 | medium | review | fixed | PROJ-901-PRD-1-US-2 | implementation | standards | frontend-implementer |"
has "  - wave 1 stage 1: missing-migration (ac-red: PROJ-901-PRD-1-US-2-AC-1), resolved"
has "  - wave 2 stage 2: stale-fixture (regression-red: web suite), resolved"
grep -qF "Stories with the most findings" <<<"$out" && fail "attribution must not rank stories"
# Without ralph-wave evidence the counter-metrics read the gate.round events.
has "- First-pass yield: 6/7 ACs passed in round 1 (86%)"
has "  - wave 2: 1 ac-only round (1m00s) + 2 full rounds (15m00s, 11m40s); ACs run/reused/failed 2/0/0"
json="$(TL 901 telemetry --now "$TNOW" --json)"
[ "$(jq -c '.telemetry | [.events, (.workers | length), (.loops | map(.kind) | unique), (.gate.rounds | length), .gate.friction.lock_wait.count, .gate.reuse.regressions.reused_cross_wave, (.attribution.findings | map(.id)), (.attribution.recoveries | map(.root_cause)), .record_sources, (.gate | has("review_axes"))]' <<<"$json")" \
  = '[54,4,["outer_ralph","wave_gate"],6,1,1,["F-PROJ-901-004","F-PROJ-901-001","F-PROJ-901-002","F-PROJ-901-003"],["missing-migration","stale-fixture"],{"workers":"events","quality":"events"},false]' ] \
  || fail "json: telemetry $(jq -c '.telemetry | keys' <<<"$json")"
[ "$(jq -c '.telemetry.workers[] | select(.worker_id == "PROJ-901-PRD-1-US-2.backend") | [.tier, .story_verdict, .first_pass, .cost_usd, .cache_hit, .turns]' <<<"$json")" = '["strong","fail",false,null,0.8421,41]' ] || fail "json: worker row"
[ "$(jq -c '.telemetry.worker_totals' <<<"$json")" = '{"workers":4,"tokens":{"total":1537800,"workers_reporting":3},"cost_usd":{"total":2.76,"workers_reporting":2,"codex_unavailable":1},"by_provider":{"claude":{"workers":3,"matched":2,"partial":0,"missing":1,"tokens":755800,"cost_usd":2.76},"codex":{"workers":1,"matched":0,"partial":1,"missing":0,"tokens":782000,"cost_usd":null}},"duplicated_preamble":{"workers_with_agent_file":4,"tokens_per_worker_max":350,"total_tokens":1360}}' ] || fail "json: worker_totals $(jq -c '.telemetry.worker_totals' <<<"$json")"
[ "$(TL 901 telemetry --now "$TNOW" --format json)" = "$json" ] || fail "--format json must equal --json for one PROJ"
# The fallback sources: no event log, the same fields from the evidence files (records before the timing fields are left out).
out="$(TL 903 evidence --now 2026-11-20T12:00:00Z)"
# A story with an AC result passes; one with no worker start and no AC result is untested, never a pass.
has "| 1 | PROJ-903-PRD-1-US-1 | implementer | – | – | 3,630 (proj-architecture 1,700) | – | – | – | – | – | – | yes |"
has "| 1 | PROJ-903-PRD-1-US-2 | implementer | – | – | 3,430 (proj-architecture 1,700) | – | – | – | – | – | – | untested |"
has "- Totals (only the workers that reported them): tokens – (0 of 2 workers with usage); cost – (0 of 2 workers with a cost)"
has "- Coverage by provider: unknown: 0 matched, 0 partial, 2 missing"
grep -qF "Duplicated Claude preamble" <<<"$out" && fail "903 must not show duplicated Claude preamble when 0"
# Every fallback record is labelled as coming from the evidence files.
has "_Compiled load from evidence files (5_progress/context-load.json, latest records per wave): no context.compiled events._"
has "_From evidence files (ralph-wave-N.json .rounds), no gate.round event: wave 1 rounds 1, 2 (with their friction)._"
has "_Quality streams from evidence files (5_progress/quality-*.json, latest records: one run per stream, earlier runs not kept): no quality.run events._"
has "| 1 | 2 | full | passed | 6m40s | 4s | 1s | 2s | 1s | 3m00s | 20s | 3s | 3m00s |"
has "  - wave 1 round 2: Dev server 15s (in Smoke), Build 1m20s + CodeRabbit 1m35s (in Build + review)"
has "| lint | 1 | 0 | 0 | 2 | 9s | ok, exit 0 |"
has "- Timeout headroom warnings: 1 (worst web suite 2m50s of 3m20s, 85%)"
has "- Waits (included inside stage wall time, not additive):"
has "  - Auth pacing: 30s slept"
has "| F-PROJ-903-001 | high | review | open | PROJ-903-PRD-1-US-1 | plan | spec | implementer |"
grep -qF "Review findings" <<<"$out" && fail "the review-axis counts are gone"
[ "$(TL 903 evidence --now 2026-11-20T12:00:00Z --json | jq -c '.telemetry | [.record_sources, [.workers[] | [.story_verdict, .first_pass]]]')" \
  = '[{"workers":"evidence_files","quality":"evidence_files"},[["pass",true],["untested",null]]]' ] || fail "json: 903 sources and story verdicts"
grep -qF "| coverage |" <<<"$out" && fail "an untimed quality record must not be shown"
grep -qF "## Loops & Convergence" <<<"$out" && fail "no loop.closed: no loops section"
# A logged round never hides the evidence rounds of the same wave it has no event for (a missed emit, a resumed run).
mkdir -p "$TMP/mixed" && cp -R "$FX/PROJ-903-evidence" "$TMP/mixed/"
FACTORY_PROJECTS_DIR="$TMP/mixed" FACTORY_LOG_STRICT=1 $FACTORY log emit 903 evidence gate.round --phase P5 --wave 1 --status ok \
  --data '{"round":3,"mode":"full","outcome":"passed","stages":{"acs_s":1}}' >/dev/null || fail "mixed: emit failed"
[ "$(FACTORY_PROJECTS_DIR="$TMP/mixed" $FACTORY timeline 903 evidence --now 2026-11-20T12:00:00Z --json | jq -c '[.telemetry.gate.rounds[] | [.round, .source]]')" \
  = '[[1,"file"],[2,"file"],[3,"event"]]' ] || fail "mixed: one logged round hid the evidence rounds of its wave"
# Event-only first-pass yield: acs.run already excludes reused and blocked_external ACs, so only the executed reds
# (failed - shared_failed) come off it. Wave 2: 3 run (1 red), 1 reused green, 1 shared red, 1 blocked external -> 3 of 6.
FACTORY_PROJECTS_DIR="$TMP/mixed" FACTORY_LOG_STRICT=1 $FACTORY log emit 903 evidence gate.round --phase P5 --wave 2 --status failed \
  --data '{"round":1,"mode":"ac-only","outcome":"failed","acs":{"total":6,"run":3,"reused":1,"shared_failed":1,"failed":["X-AC-1","X-AC-2"],"deferred":0,"blocked_external":["X-AC-3"]}}' >/dev/null || fail "yield: emit failed"
[ "$(FACTORY_PROJECTS_DIR="$TMP/mixed" $FACTORY timeline 903 evidence --now 2026-11-20T12:00:00Z --json | jq -c '.counter_metrics.first_pass_yield.waves[] | select(.wave == 2) | [.first_pass, .acs]')" = '[3,6]' ] \
  || fail "event-only yield must not subtract shared failures or external blocks from acs.run"
# A history ending at P8:done is delivered: nothing stays open, and a later --now adds no idle time.
mkdir -p "$TMP/delivered" && cp -R "$FX/PROJ-901-telemetry" "$TMP/delivered/"
jq '.status = "done" | .history += [{"from":"P8:running","to":"P8:done","at":"2026-11-11T11:00:00+00:00"}]' "$FX/PROJ-901-telemetry/state.json" >"$TMP/delivered/PROJ-901-telemetry/state.json"
p8() { FACTORY_PROJECTS_DIR="$TMP/delivered" $FACTORY timeline 901 telemetry --now "$1" --json | jq -c '[(.phases[] | select(.phase == "P8") | [.wall_ms, .idle_ms, .open]), .wall, .idle]'; }
[ "$(p8 2026-11-11T12:00:00Z)" = "$(p8 2027-12-01T00:00:00Z)" ] && [ "$(p8 2027-12-01T00:00:00Z)" = '[[5400000,0,false],97200000,50700000]' ] \
  || fail "P8:done must close at its own timestamp: $(p8 2026-11-11T12:00:00Z) vs $(p8 2027-12-01T00:00:00Z)"
FACTORY_PROJECTS_DIR="$TMP/delivered" $FACTORY timeline 901 telemetry --now 2027-12-01T00:00:00Z | grep -qF "| P8 | 2026-11-11 09:30 | 1h 30m | 1h 30m | 0m | 0m |" || fail "P8:done md row"
# --- upgraded telemetry: provider coverage, scope reconciliation, explicit verdicts, separated stages/waits, loop reasons, dropped lifecycle ---
UPG="$TMP/upg"; mkdir -p "$UPG/PROJ-904-upgraded"
U() { FACTORY_PROJECTS_DIR="$UPG" $FACTORY "$@"; }
U state init 904 upgraded >/dev/null
jq '.phase = "P5" | .status = "running" | .history = [{"from":"CP1:pending","to":"CP1:running","at":"2026-12-01T08:00:00+00:00"},{"from":"CP1:running","to":"CP1:approved","at":"2026-12-01T08:30:00+00:00"},{"from":"CP1:approved","to":"P5:running","at":"2026-12-01T09:00:00+00:00"}]' "$UPG/PROJ-904-upgraded/state.json" >"$UPG/PROJ-904-upgraded/state.tmp" && mv "$UPG/PROJ-904-upgraded/state.tmp" "$UPG/PROJ-904-upgraded/state.json"
U state set 904 upgraded .lanes '[{"provider":"claude","role":"writer","phase":"P5","started_at":"2026-12-01T09:00:00+00:00","ended_at":"2026-12-01T10:00:00+00:00","exit_code":0,"tokens":100000,"cost_usd":1.5},{"provider":"codex","role":"peer","phase":"P5","started_at":"2026-12-01T09:00:00+00:00","ended_at":"2026-12-01T09:30:00+00:00","exit_code":0,"tokens":50000},{"provider":"claude","role":"review","phase":"P5","started_at":"2026-12-01T09:30:00+00:00","ended_at":"2026-12-01T09:45:00+00:00","exit_code":0}]' >/dev/null
U log emit 904 upgraded context.compiled --phase P5 --wave 1 --status ok --data '{
  "compile_id":"cmp_1","wave_id":"wave-1","roles":[{"role":"impl","sources":{"proj-architecture":1000}}],
  "workers":[
    {"worker_id":"PROJ-904-PRD-1-US-1","story_id":"PROJ-904-PRD-1-US-1","role":"impl","compiled_initial_tokens":2000,"effective_initial_load_tokens":2200,"preamble_duplicated_tokens":400},
    {"worker_id":"PROJ-904-PRD-1-US-2","story_id":"PROJ-904-PRD-1-US-2","role":"impl","compiled_initial_tokens":2000,"effective_initial_load_tokens":2200,"preamble_duplicated_tokens":350},
    {"worker_id":"PROJ-904-PRD-1-US-3","story_id":"PROJ-904-PRD-1-US-3","role":"impl","compiled_initial_tokens":2000,"effective_initial_load_tokens":2200,"preamble_duplicated_tokens":0},
    {"worker_id":"PROJ-904-PRD-1-US-4","story_id":"PROJ-904-PRD-1-US-4","role":"impl","compiled_initial_tokens":2000,"effective_initial_load_tokens":2200,"preamble_duplicated_tokens":0},
    {"worker_id":"PROJ-904-PRD-1-US-5","story_id":"PROJ-904-PRD-1-US-5","role":"impl","compiled_initial_tokens":2000,"effective_initial_load_tokens":2200}
  ]}' >/dev/null
# US-1: claude matched (two attempts), US-2: claude partial (no cost), US-3: codex partial, US-4: gemini missing, US-5: unknown missing.
U log worker 904 upgraded start --wave 1 --id PROJ-904-PRD-1-US-1 --role impl --provider claude --model claude-sonnet-4-6 --attempt att_1 --session-id sess_1 >/dev/null
U log worker 904 upgraded start --wave 1 --id PROJ-904-PRD-1-US-1 --role impl --provider claude --model claude-sonnet-4-6 --attempt att_2 --session-id sess_2 >/dev/null
U log worker 904 upgraded end --wave 1 --id PROJ-904-PRD-1-US-1 --role impl --provider claude --model claude-sonnet-4-6 --attempt att_2 --outcome ok >/dev/null
U log worker 904 upgraded start --wave 1 --id PROJ-904-PRD-1-US-2 --role impl --provider claude --model claude-sonnet-4-6 --attempt att_3 >/dev/null
U log worker 904 upgraded end --wave 1 --id PROJ-904-PRD-1-US-2 --role impl --provider claude --model claude-sonnet-4-6 --attempt att_3 --outcome ok >/dev/null
U log worker 904 upgraded start --wave 1 --id PROJ-904-PRD-1-US-3 --role impl --provider codex --model gpt-5.1-codex --attempt att_4 >/dev/null
U log worker 904 upgraded end --wave 1 --id PROJ-904-PRD-1-US-3 --role impl --provider codex --model gpt-5.1-codex --attempt att_4 --outcome ok >/dev/null
U log worker 904 upgraded start --wave 1 --id PROJ-904-PRD-1-US-4 --role impl --provider gemini --model gemini-3-pro --attempt att_5 >/dev/null
U log worker 904 upgraded end --wave 1 --id PROJ-904-PRD-1-US-4 --role impl --provider gemini --model gemini-3-pro --attempt att_5 --outcome ok >/dev/null
U log emit 904 upgraded worker.usage --phase P5 --wave 1 --status ok --refs '{"transcript_id":"claude:s2","session_id":"sess_2"}' \
  --data '{"worker_id":"PROJ-904-PRD-1-US-1","role":"impl","kind":"story","provider":"claude","source":"claude-transcript","matched_by":"session-id","attempt_id":"att_2","session_id":"sess_2","model":"claude-sonnet-4-6","turn1_context_tokens":5000,"post_brief_context_tokens":8000,"brief_delta_tokens":3000,"peak_context_tokens":20000,"totals":{"input":1000,"cache_read":8000,"cache_creation":1000,"output":500,"turns":10,"cost_usd":0.75},"compiled_initial_tokens":2000,"overhead_ratio":4}' >/dev/null
U log emit 904 upgraded worker.usage --phase P5 --wave 1 --status ok --refs '{"transcript_id":"claude:s3"}' \
  --data '{"worker_id":"PROJ-904-PRD-1-US-2","role":"impl","kind":"story","provider":"claude","source":"claude-transcript","matched_by":"attempt-id","attempt_id":"att_3","model":"claude-sonnet-4-6","turn1_context_tokens":5000,"post_brief_context_tokens":8000,"brief_delta_tokens":3000,"peak_context_tokens":20000,"totals":{"input":1000,"cache_read":7000,"cache_creation":500,"output":500,"turns":8,"cost_usd":null},"compiled_initial_tokens":2000,"overhead_ratio":4}' >/dev/null
U log emit 904 upgraded worker.usage --phase P5 --wave 1 --status ok --refs '{"transcript_id":"codex:s4"}' \
  --data '{"worker_id":"PROJ-904-PRD-1-US-3","role":"impl","kind":"story","provider":"codex","source":"codex-rollout","matched_by":"attempt-id","attempt_id":"att_4","model":"gpt-5.1-codex","turn1_context_tokens":6000,"post_brief_context_tokens":9000,"brief_delta_tokens":3000,"peak_context_tokens":25000,"totals":{"input":2000,"cache_read":10000,"cache_creation":0,"output":1000,"turns":12,"cost_usd":null},"compiled_initial_tokens":2000,"overhead_ratio":4.5}' >/dev/null
# Explicit verdicts (pass, fail, blocked, untested), nested stages, and round-linked vs unlinked lock_wait.
U log emit 904 upgraded gate.friction --phase P5 --wave 1 --status degraded --parent rnd_w1_r1 --refs '{"round_id":"rnd_w1_r1"}' \
  --data '{"kind":"lock_wait","wait_ms":5200,"lock":"build","mode":"exclusive","timeout_s":600,"timed_out":false}' >/dev/null
U log emit 904 upgraded gate.friction --phase P5 --wave 1 --status degraded \
  --data '{"kind":"lock_wait","wait_ms":9000,"lock":"other","mode":"exclusive","timeout_s":600,"timed_out":false}' >/dev/null
U log emit 904 upgraded gate.round --phase P5 --wave 1 --status failed --span rnd_w1_r1 --refs '{"round_id":"rnd_w1_r1"}' --data '{
  "round":1,"round_id":"rnd_w1_r1","wave_id":"wave-1","mode":"full","outcome":"failed","duration_s":300,
  "acs":{"total":6,"run":5,"reused":0,"shared_failed":0,"passed":["PROJ-904-PRD-1-US-1-AC-1","PROJ-904-PRD-1-US-1-AC-2"],"failed":["PROJ-904-PRD-1-US-2-AC-1"],"blocked_external":["PROJ-904-PRD-1-US-3-AC-1"],"untested":["PROJ-904-PRD-1-US-4-AC-1"],"deferred":[]},
  "friction":{"auth_pacing_sleep_s":15,"rate_limit_retries":1,"rate_limit_backoff_s":30,"headroom_warnings":[]},
  "stages":{"prechecks_s":5,"acs_s":100,"smoke_s":40,"dev_server_ready_s":25,"build_review_s":155,"build_s":70,"coderabbit_s":80}
}' >/dev/null
U log loop 904 upgraded close --phase P5 --wave 1 --kind outer_ralph --cap 3 --iterations 3 --outcome escalated --convergence 2,2,1 \
  --entered-blocking 2 --fixed 1 --escalated 1 --start-reason wave_ac_red --end-reason cap_exhausted --round-ids rnd_w1_r1,rnd_w1_r2 >/dev/null

out="$(U timeline 904 upgraded --now 2026-12-01T11:00:00Z)"
json="$(U timeline 904 upgraded --now 2026-12-01T11:00:00Z --json)"
# 1. Provider coverage (claude matched+partial, codex partial, gemini missing, unknown missing) & preamble duplication
has "- Coverage by provider: claude: 1 matched, 1 partial, 0 missing; codex: 0 matched, 1 partial (cost unavailable), 0 missing; gemini: 0 matched, 0 partial, 1 missing; unknown: 0 matched, 0 partial, 1 missing"
has "- Duplicated Claude preamble: 2 workers with agent file (750 tokens repeated across compiled briefs; Claude only)"
[ "$(jq -c '.telemetry.worker_totals | [.by_provider, .duplicated_preamble]' <<<"$json")" \
  = '[{"claude":{"workers":2,"matched":1,"partial":1,"missing":0,"tokens":19500,"cost_usd":0.75},"codex":{"workers":1,"matched":0,"partial":1,"missing":0,"tokens":13000,"cost_usd":null},"gemini":{"workers":1,"matched":0,"partial":0,"missing":1,"tokens":null,"cost_usd":null},"unknown":{"workers":1,"matched":0,"partial":0,"missing":1,"tokens":null,"cost_usd":null}},{"workers_with_agent_file":2,"tokens_per_worker_max":400,"total_tokens":750}]' ] \
  || fail "904: by_provider/duplicated_preamble mismatch $(jq -c '.telemetry.worker_totals' <<<"$json")"
[ "$(jq -c '.telemetry.workers[] | select(.worker_id == "PROJ-904-PRD-1-US-1") | [.attempt_id, .attempts, .session_id, .preamble_duplicated_tokens]' <<<"$json")" = '["att_2",2,"sess_2",400]' ] \
  || fail "904: worker attempt/session tracking"
# 2. Scope reconciliation: lanes and workers kept separate (never summed)
has "- Scope reconciliation: runner lanes (3 lanes, 150,000 tokens (2/3), \$1.50 (1/3)) and worker transcripts (5 workers, 32,500 tokens (3/5), \$0.75 (1/5)) measure separate scopes and are not summed together."
[ "$(jq -c '.telemetry.usage_scope | [.reconciliation, .lanes.total, .lanes.tokens, .lanes.cost_usd, .lanes.by_provider.claude.matched, .lanes.by_provider.claude.missing, .lanes.by_provider.codex.partial, .workers.tokens, .workers.cost_usd]' <<<"$json")" \
  = '["separate_scopes_not_summed",3,150000,1.5,1,1,1,32500,0.75]' ] || fail "904: usage_scope json"
# 3. Explicit verdicts & exact event-only first-pass yield from acs.passed
has "| 1 | PROJ-904-PRD-1-US-1 | impl | – | claude-sonnet-4-6 | 2,000 (proj-architecture 1,000) | 5,000 → 8,000 | 20,000 | 10,500 | 80% | 10 | \$0.75 | yes |"
has "| 1 | PROJ-904-PRD-1-US-2 | impl | – | claude-sonnet-4-6 | 2,000 (proj-architecture 1,000) | 5,000 → 8,000 | 20,000 | 9,000 | 82% | 8 | – | no |"
has "| 1 | PROJ-904-PRD-1-US-3 | impl | – | gpt-5.1-codex | 2,000 (proj-architecture 1,000) | 6,000 → 9,000 | 25,000 | 13,000 | 83% | 12 | unavailable (Codex) | blocked |"
has "| 1 | PROJ-904-PRD-1-US-4 | impl | – | gemini-3-pro | 2,000 (proj-architecture 1,000) | – | – | – | – | – | – | untested |"
has "| 1 | PROJ-904-PRD-1-US-5 | impl | – | – | 2,000 (proj-architecture 1,000) | – | – | – | – | – | – | untested |"
[ "$(jq -c '[.telemetry.workers[] | [.worker_id, .story_verdict, .first_pass]]' <<<"$json")" \
  = '[["PROJ-904-PRD-1-US-1","pass",true],["PROJ-904-PRD-1-US-2","fail",false],["PROJ-904-PRD-1-US-3","blocked",false],["PROJ-904-PRD-1-US-4","untested",null],["PROJ-904-PRD-1-US-5","untested",null]]' ] \
  || fail "904: explicit story verdicts"
[ "$(jq -c '.counter_metrics.first_pass_yield | [.first_pass, .acs]' <<<"$json")" = '[2,6]' ] \
  || fail "904: event-only first-pass yield must use explicit acs.passed"
# 4. Separated top-level vs nested gate stages and round-linked waits (15 auth + 30 rate + 5 linked lock = 50; unlinked 9s excluded)
has "| 1 | 1 | full | failed | 5m00s | 5s | 1m40s | 40s | 2m35s |"
has "  - wave 1 round 1: Dev server 25s (in Smoke), Build 1m10s + CodeRabbit 1m20s (in Build + review)"
[ "$(jq -c '.telemetry.gate.rounds[0] | [.round_id, .waits_s, (.stages | has("dev_server_ready_s")), (.stages | has("build_s")), .nested_stages]' <<<"$json")" \
  = '["rnd_w1_r1",50,false,false,{"dev_server_ready_s":25,"build_s":70,"coderabbit_s":80}]' ] \
  || fail "904: separated stages & round waits $(jq -c '.telemetry.gate.rounds[0]' <<<"$json")"
# 5. loop.closed start_reason, end_reason, round_ids
has "| outer_ralph | 1 | 3/3 | 2→2→1 (improving) | 1 | 0 | 0 | 0 | 1 | escalated (cap_exhausted), cap hit |"
[ "$(jq -c '.telemetry.loops[0] | [.start_reason, .end_reason, .round_ids]' <<<"$json")" = '["wave_ac_red","cap_exhausted",["rnd_w1_r1","rnd_w1_r2"]]' ] \
  || fail "904: loop reasons & round_ids"
# 6. usage_scope falls back to lane.completed events when state.lanes is empty
U state set 904 upgraded .lanes '[]' >/dev/null
U log emit 904 upgraded lane.completed --phase P5 --status ok --actor '{"kind":"runner","provider":"claude"}' \
  --data '{"lane":"claude:writer","provider":"claude","tokens":42000,"cost_usd":0.88}' >/dev/null
[ "$(U timeline 904 upgraded --now 2026-12-01T11:00:00Z --json | jq -c '.telemetry.usage_scope.lanes | [.total, .tokens, .cost_usd, .by_provider.claude.matched]')" = '[1,42000,0.88,1]' ] \
  || fail "904: lane.completed fallback in usage_scope"
# 7. lifecycle: dropped closes the last phase so a later --now adds no idle/running time
U state set 904 upgraded .lifecycle '"dropped"' >/dev/null
drop_snap() { U timeline 904 upgraded --now "$1" --json | jq -c '[(.phases[] | select(.phase == "P5") | [.wall_ms, .running_ms, .open]), .wall, .idle]'; }
[ "$(drop_snap 2026-12-01T11:00:00Z)" = "$(drop_snap 2027-12-01T00:00:00Z)" ] && [ "$(drop_snap 2027-12-01T00:00:00Z)" = '[[0,0,false],3600000,1800000]' ] \
  || fail "dropped lifecycle must close the last phase: $(drop_snap 2026-12-01T11:00:00Z) vs $(drop_snap 2027-12-01T00:00:00Z)"
U timeline 904 upgraded --now 2027-12-01T00:00:00Z | grep -qF "| P5 (open) |" && fail "dropped PROJ must not show an open phase"

# An old PROJ reads byte for byte as before, alone or in --all; without log.mjs the log is still read.
TL 902 legacy --now 2026-10-05T15:00:00Z | cmp -s - "$FIX/expected/legacy.md" || fail "legacy md output changed"
TL 902 legacy --now 2026-10-05T15:00:00Z --json | cmp -s - "$FIX/expected/legacy.json" || fail "legacy json output changed"
mkdir -p "$TMP/legacy-only" && cp -R "$FX/PROJ-902-legacy" "$TMP/legacy-only/"
$FACTORY timeline --all "$TMP/legacy-only" --now 2026-10-05T15:00:00Z | cmp -s - "$FIX/expected/legacy-all.md" || fail "legacy --all md output changed"
$FACTORY timeline --all "$TMP/legacy-only" --now 2026-10-05T15:00:00Z --json | cmp -s - "$FIX/expected/legacy-all.json" || fail "legacy --all --json output changed"
mkdir -p "$TMP/nolog"; cp "$ROOT/skills/beerfac_4-dev/scripts/"{timeline.mjs,findings-store.mjs,projects-root.mjs} "$TMP/nolog/"
[ "$(FACTORY_PROJECTS_DIR="$FX" node "$TMP/nolog/timeline.mjs" 901 telemetry --now "$TNOW")" = "$(TL 901 telemetry --now "$TNOW")" ] || fail "without log.mjs the event log must still be read"

# --all: the overview only (no scorecard), --last N, --format json rows whose partial sums carry their coverage; no csv.
all="$($FACTORY timeline --all "$FX" --now "$TNOW")"
[ "$(head -3 <<<"$all")" = "$(head -3 "$FIX/expected/legacy-all.md")" ] || fail "--all must keep the overview header"
grep -qF "| PROJ-901 telemetry | P8:running | 1d 4h 0m | 13h 55m | 0m | 14h 5m | 2 | 3 | n/a | 86% | 1 | 0 |" <<<"$all" || { printf '%s\n' "$all" >&2; fail "--all lacks the PROJ-901 row"; }
[ "$(wc -l <<<"$all")" = 7 ] || { printf '%s\n' "$all" >&2; fail "--all must print the overview table only"; }
grep -qF "Scorecard" <<<"$all" && fail "the scorecard is gone"
rows="$($FACTORY timeline --all "$FX" --now "$TNOW" --format json)"
[ "$rows" = "$($FACTORY timeline --all "$FX" --now "$TNOW" --format json)" ] || fail "--format json must be deterministic"
[ "$(jq -S . <<<"$rows")" = "$(jq . <<<"$rows")" ] || fail "--format json keys must be sorted"
[ "$(jq -c 'keys' <<<"$rows")" = '["projects"]' ] || fail "--format json prints the rows only"
[ "$(jq -c '.projects[] | select(.proj == "PROJ-901") | [.workers, .worker_tokens, .worker_cost_usd, .lane_tokens, .loops_closed, .first_pass_yield]' <<<"$rows")" \
  = '[4,{"total":1537800,"workers_reporting":3},{"codex_unavailable":1,"total":2.76,"workers_reporting":2},{"lanes":0,"lanes_reporting":0,"total":null},4,0.86]' ] \
  || fail "--format json: PROJ-901 row $(jq -c '.projects[0]' <<<"$rows")"
[ "$(jq -c '.projects[] | select(.proj == "PROJ-902") | .lane_tokens' <<<"$rows")" = '{"lanes":2,"lanes_reporting":1,"total":50210}' ] || fail "--format json: lane token coverage"
[ "$($FACTORY timeline --all "$FX" --now "$TNOW" --format json --last 2 | jq -c '.projects | map(.proj)')" = '["PROJ-902","PROJ-903"]' ] || fail "--last 2"
[ "$($FACTORY timeline --all "$FX" --now "$TNOW" --last 1 --json | jq -r 'map(.proj) | join(",")')" = PROJ-903 ] || fail "--last with --json"
for bad in "--all --format csv" "901 telemetry --format csv" "--all --last 0" "--all --last x" "901 telemetry --last 2" "--all --json --format json" "--all --format xml" "--all --format"; do
  rc=0; TL $bad >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "'timeline $bad' must exit 64, got $rc"
done

rc=0; $FACTORY timeline >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "usage should exit 64, got $rc"
rc=0; $FACTORY timeline 9 none >/dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || fail "missing state should exit 2, got $rc"
echo "test-timeline: ok"
