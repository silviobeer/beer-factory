#!/usr/bin/env bash
# factory timeline: per-phase time table, review rounds, counter-metrics and recorded stop reasons;
# factory state transition ... blocked --reason: every stop keeps its cause in .stops.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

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
set_state .history '[{"from":"CP1:pending","to":"CP1:running","at":"2026-11-02T09:00:00+00:00"},{"from":"CP1:running","to":"CP1:approved","at":"2026-11-02T10:00:00+00:00"},{"from":"CP1:approved","to":"P0:running","at":"2026-11-02T10:30:00+00:00"},{"from":"P0:running","to":"P0:blocked","at":"2026-11-02T10:40:00+00:00"},{"from":"P0:blocked","to":"P0:running","at":"2026-11-02T11:40:00+00:00"},{"from":"P0:running","to":"P0:blocked","at":"2026-11-02T11:50:00+00:00"},{"from":"P0:blocked","to":"P0:running","at":"2026-11-02T11:55:00+00:00"},{"from":"P0:running","to":"P0:done","at":"2026-11-02T12:00:00+00:00"},{"from":"P0:done","to":"P5:running","at":"2026-11-02T12:10:00+00:00"},{"from":"P5:running","to":"P5:done","at":"2026-11-02T16:10:00+00:00"},{"from":"P5:done","to":"P6:running","at":"2026-11-02T16:30:00+00:00"}]'
set_state .stops '[{"phase":"P0","from":"P0:running","at":"2026-11-02T11:50:00+00:00","reason":"design token drift | not wired","stop_at":null}]'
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

rc=0; $FACTORY timeline >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "usage should exit 64, got $rc"
rc=0; $FACTORY timeline 9 none >/dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || fail "missing state should exit 2, got $rc"
echo "test-timeline: ok"
