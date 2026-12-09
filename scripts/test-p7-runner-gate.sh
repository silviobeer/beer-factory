#!/usr/bin/env bash
# P7 runner gate: stubbed writer lanes seal P7:done; the runner re-verifies and
# parks the run when a curation gate is red (caps, review evidence, open
# Critical/High cross-review finding) and lets green gates pass. No provider calls.
set -euo pipefail
export FACTORY_FORGE="${FACTORY_FORGE-gitlab}" # these harnesses fake glab; test-forge.sh covers GitHub
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results
export FACTORY_ENV=/dev/null # the developer's factory .env must not change the results
export FACTORY_POLL_SECONDS=0.02 # stubs return instantly; production default stays

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILLS="$ROOT/skills"
source "$SKILLS/beerfac_5_implementing/scripts/compat.sh"
CASE="$(mktemp -d)"
trap 'rm -rf "$CASE"' EXIT
die() { echo "p7-runner-gate: $*" >&2; exit 1; }

FIX="$CASE/repo"
mkdir -p "$FIX"/{docs,scripts,bin,specs/PROJ-96-stage2}
cd "$FIX"
git init -q -b main; git config user.email t@local; git config user.name t
for d in PRODUCT ARCHITECTURE GUIDELINES DESIGN-SYSTEM security-baseline test-conventions; do printf '# %s\n- one line\n' "$d" >"docs/$d.md"; done
printf '# Components\n- Button\n' >docs/components.md
printf '# Rules\n- rule 1\n' >AGENTS.md
for s in beerfac_factory/scripts/factory beerfac_5_implementing/scripts/render.mjs beerfac_5_implementing/scripts/state.sh beerfac_5_implementing/scripts/log.mjs beerfac_5_implementing/scripts/compat.sh beerfac_5_implementing/scripts/compile-context.mjs beerfac_5_implementing/scripts/document-parser.mjs beerfac_5_implementing/scripts/architecture-parser.mjs \
         beerfac_6_qa/scripts/findings.mjs beerfac_6_qa/scripts/findings-store.mjs beerfac_6_qa/scripts/projects-root.mjs beerfac_factory/scripts/factory-env.sh beerfac_7_documentation/scripts/curation.sh; do
  cp "$SKILLS/$s" scripts/
done
chmod +x scripts/*.sh scripts/factory
git add -A; git commit -qm base
factory() { bash scripts/factory "$@"; }
state() { factory state get 96 stage2 '.phase + ":" + .status'; }

factory state init 96 stage2 >/dev/null
factory state set 96 stage2 .base_sha "\"$(git rev-parse HEAD)\"" >/dev/null
# advance the fixture state to P6:done so P7 is the legal next phase
for t in "CP1 running" "CP1 approved" "P0 running" "P0 done" "P5 running" "P5 done" "P6 running" "P6 done"; do
  factory state transition 96 stage2 $t >/dev/null
done

# Two writer stubs: one seals WITHOUT any cross-review evidence, one records a
# docs cross-review round (as the real beerfac_documentation skill would) first.
write_stub_writer() { # <with-evidence: 0|1>
  if [ "$1" -eq 1 ]; then
    cat >bin/claude <<'EOF'
#!/bin/sh
bash scripts/factory state transition 96 stage2 P7 running >/dev/null 2>&1
CUR="$(bash scripts/factory state get 96 stage2 '.cross_review // []')"
UPD="$(printf '%s' "$CUR" | jq -c --arg at "$(date -Iseconds)" '. + [{mode:"docs",round:1,reviewer_provider:"codex",reviewer_model:"codex-default",degraded_fallback:false,findings_added:0,at:$at}]')"
bash scripts/factory state set 96 stage2 .cross_review "$UPD" >/dev/null 2>&1
bash scripts/factory state transition 96 stage2 P7 done >/dev/null 2>&1
# claude -p --output-format json: one result object (the runner splits text and usage)
case " $* " in
  *" --output-format json "*) printf '%s\n' '{"type":"result","subtype":"success","is_error":false,"duration_ms":1200,"num_turns":7,"result":"P7 sealed by the stub writer","total_cost_usd":0.42,"usage":{"input_tokens":11,"output_tokens":222,"cache_read_input_tokens":3333,"cache_creation_input_tokens":444},"session_id":"stub"}' ;;
  *) echo "stub writer: --output-format json missing" ;;
esac
exit 0
EOF
  else
    cat >bin/claude <<'EOF'
#!/bin/sh
# stub P7 writer: seals the phase without running any curation gate
bash scripts/factory state transition 96 stage2 P7 running >/dev/null 2>&1
bash scripts/factory state transition 96 stage2 P7 done >/dev/null 2>&1
exit 0
EOF
  fi
  chmod +x bin/claude
}
cat >bin/codex <<'EOF'
#!/bin/sh
case "$1" in login) exit 0 ;; esac
echo '{"source":"review","severity":"low","category":"note","summary":"stub peer note"}'
printf 'tokens used\n1,234\n'
EOF
chmod +x bin/codex
run_p7() { # <out-file>; prints the runner's exit code
  local rc=0
  PATH="$FIX/bin:$PATH" "${TIMEOUT_BIN[@]}" --foreground 120 "$ROOT/runner/run-phase.sh" P7 96 stage2 --timeout 60 >"$1" 2>&1 || rc=$?
  echo "$rc"
}
mark_open_xr_fixed() {
  for id in $(factory findings list 96 stage2 | jq -r '.findings[] | select(.status=="open" and (.source=="cross-review" or ((.sources // []) | index("cross-review")))) | .id'); do
    factory findings set-status 96 stage2 "$id" fixed deadbeef >/dev/null 2>&1
  done
}

# gate 1: caps red -> parked (checked before evidence and findings)
write_stub_writer 0
seq 1 31 >docs/PRODUCT.md
rc="$(run_p7 "$CASE/a.out")"
[ "$rc" -eq 1 ] && [ "$(state)" = "P7:blocked" ] && grep -q "curation caps FAIL" "$CASE/a.out" \
  || die "caps gate: rc=$rc state=$(state)"
git checkout -q docs/PRODUCT.md

# gate 2: caps green but NO cross-review ever ran -> parked (a skipped review
# must not look like a clean one)
factory state transition 96 stage2 P7 running >/dev/null
rc="$(run_p7 "$CASE/b.out")"
[ "$rc" -eq 1 ] && [ "$(state)" = "P7:blocked" ] && grep -q "NO docs cross-review" "$CASE/b.out" \
  || die "evidence gate: rc=$rc state=$(state)"

# gate 3: evidence present, an open Critical OR High cross-review finding -> parked (distinct
# findings: the ledger merges identical ones, which would hide the second severity)
write_stub_writer 1
for severity in critical high; do
  printf '{"source":"cross-review","severity":"%s","category":"stale-claim-%s","file":"docs/ARCHITECTURE.md","line":2,"provider":"codex","summary":"%s blocking finding"}\n' "$severity" "$severity" "$severity" \
    | factory findings add 96 stage2 >/dev/null
  factory state transition 96 stage2 P7 running >/dev/null
  rc="$(run_p7 "$CASE/c-$severity.out")"
  [ "$rc" -eq 1 ] && [ "$(state)" = "P7:blocked" ] && grep -q "cross-review finding" "$CASE/c-$severity.out" \
    || die "truth gate ($severity): rc=$rc state=$(state)"
  mark_open_xr_fixed
done

# gate 4: evidence + clean ledger + caps green -> phase completes
factory state transition 96 stage2 P7 running >/dev/null
rc="$(run_p7 "$CASE/d.out")"
[ "$rc" -eq 0 ] && [ "$(state)" = "P7:done" ] || die "green path: rc=$rc state=$(state)"

# Lane usage: the claude writer's JSON result is split into answer text (.out) and usage (.out.usage.json), recorded
# in state.json .lanes[] and as a lane.completed event; the codex peer keeps plain output and its "tokens used" footer.
writer_lane="$(factory state get 96 stage2 '[.lanes[] | select(.provider == "claude" and .role == "writer")] | last')"
jq -e '.tokens_in == 11 and .tokens_out == 222 and .cache_read_tokens == 3333 and .cache_creation_tokens == 444
  and .cost_usd == 0.42 and .num_turns == 7 and .tokens == 4010 and .session_id == "stub"' <<<"$writer_lane" >/dev/null || die "claude lane usage/session_id not recorded: $writer_lane"
writer_out="$(jq -r .output_file <<<"$writer_lane")"
grep -qx 'P7 sealed by the stub writer' "$writer_out" || die "claude answer text not extracted into $writer_out"
if grep -q '"type":"result"' "$writer_out"; then die "raw JSON result leaked into the text output $writer_out"; fi
jq -e '.input_tokens == 11 and .total_cost_usd == 0.42 and .num_turns == 7 and .session_id == "stub"' "$writer_out.usage.json" >/dev/null || die "usage file missing"
peer_lane="$(factory state get 96 stage2 '[.lanes[] | select(.provider == "codex")] | last')"
jq -e '.tokens == 1234 and (has("tokens_in") | not) and (has("cost_usd") | not) and (has("session_id") | not)' <<<"$peer_lane" >/dev/null || die "codex lane usage: $peer_lane"
events="specs/PROJ-96-stage2/logs/events.jsonl"
jq -s -e 'any(.[]; .type == "lane.completed" and .phase == "P7" and .status == "ok" and .actor.kind == "runner"
  and (.run_id | type == "string" and length > 0)
  and .data.lane == "claude:writer" and .data.session_id == "stub" and .refs.session_id == "stub"
  and .data.tokens_in == 11 and .data.cost_usd == 0.42 and (.duration_ms | type) == "number")' "$events" >/dev/null \
  || die "lane.completed (claude) missing or lacks session_id/run_id in $events"
jq -s -e 'any(.[]; .type == "lane.completed" and .data.lane == "codex:peer" and .data.tokens == 1234 and ((.data | has("session_id")) | not))' "$events" >/dev/null \
  || die "lane.completed (codex) missing in $events"
# FACTORY_RUN_ID exported by run-phase.sh must propagate into child lanes (e.g. phase.changed written by bin/claude).
jq -s -e '([.[] | select(.type == "lane.completed" and .data.lane == "claude:writer")] | last | .run_id) as $rid
  | ($rid | type == "string" and length > 0)
  and any(.[]; .type == "phase.changed" and .data.to == "P7:done" and .run_id == $rid)' "$events" >/dev/null \
  || die "FACTORY_RUN_ID did not propagate from run-phase.sh into child lane events in $events"
echo "p7-runner-gate: ok"
