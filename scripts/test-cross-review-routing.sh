#!/usr/bin/env bash
# Cross-review routing against PATH-shimmed claude/codex: opposite-provider
# routing in both directions, Antigravity authors (Gemini or Claude model), six separate QA persona workers, the fast-panel
# escalation call, auth preflight, degraded fallbacks, pre-P0 runs without state.json, the requirements size
# cap, manual rounds, same-model refusal and the degraded flag in the morning
# report. No provider calls.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results
export FACTORY_ENV=/dev/null # the developer's factory .env must not change the results
export FACTORY_POLL_SECONDS=0.02 # stubs return instantly; production default stays

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILLS="$ROOT/skills"
CASE="$(mktemp -d)"
trap 'rm -rf "$CASE"' EXIT
die() { echo "cross-review-routing: $*" >&2; exit 1; }

FIX="$CASE/repo"
mkdir -p "$FIX"/{docs,scripts,templates,specs/PROJ-96-stage2}
cd "$FIX"
git init -q -b main; git config user.email t@local; git config user.name t
printf '# Architecture\nsrc/queue.js implements exponential backoff with a dead-letter queue for failed events.\n' >docs/ARCHITECTURE.md
printf '# Rules\n- rule 1\n' >AGENTS.md
for s in beerfac_factory/scripts/factory beerfac_5_implementing/scripts/render.mjs beerfac_5_implementing/scripts/state.sh beerfac_5_implementing/scripts/compat.sh beerfac_factory/scripts/factory-env.sh beerfac_5_implementing/scripts/compile-context.mjs beerfac_5_implementing/scripts/document-parser.mjs beerfac_5_implementing/scripts/resolve-inputs.mjs beerfac_5_implementing/scripts/integration-status.mjs beerfac_5_implementing/scripts/architecture-parser.mjs \
         beerfac_6_qa/scripts/findings.mjs beerfac_6_qa/scripts/findings-store.mjs beerfac_6_qa/scripts/projects-root.mjs beerfac_cross-review/scripts/cross-review.sh beerfac_cross-review/scripts/review-with-claude.sh \
         beerfac_cross-review/scripts/review-with-codex.sh; do
  cp "$SKILLS/$s" scripts/
done
cp "$SKILLS/beerfac_cross-review/templates/cross-review-prompt.md.tmpl" "$SKILLS"/beerfac_5_implementing/templates/{morning,stop}-report.md.tmpl templates/
chmod +x scripts/*.sh scripts/factory
git add -A; git commit -qm base
factory() { bash scripts/factory "$@"; }
factory state init 96 stage2 >/dev/null

STUB="$CASE/stub"; mkdir -p "$STUB"
cat >"$STUB/claude" <<'EOS'
#!/bin/sh
[ "${1:-}" != auth ] || { [ "${CLAUDE_AUTH_FAIL:-0}" -eq 0 ]; exit; }
if [ "${CLAUDE_QUOTA_FAIL:-0}" -eq 1 ]; then
  echo '{"is_error":true,"error":"rate_limit_exceeded"}'
  exit 1
fi
[ -z "${QA_STUB_LOG:-}" ] || printf 'claude\n' >> "$QA_STUB_LOG"
input="$(cat)"
[ -z "${QA_PERSONA_LOG:-}" ] || printf '%s\n' "$input" | sed -n 's/^You are \(.*\) — .*/\1/p' >> "$QA_PERSONA_LOG"
case "$input" in
  *"## Artifact under review:"*) ;;
  *) exit 9 ;;
esac
if [ "${REQUIREMENTS_STUB:-0}" -eq 1 ]; then
  case "$input" in
    *"Testability:"*"Cross-PRD consistency:"*) ;;
    *) exit 10 ;;
  esac
  case "$input" in
    *END-OF-LARGE-ARTIFACT*) ;;
    *) exit 11 ;;
  esac
fi
printf '{"is_error":false,"structured_output":{"findings":[{"severity":"%s","category":"claude-stale-claim","file":"docs/ARCHITECTURE.md","line":2,"summary":"stub claude finding"}]}}\n' "${CLAUDE_STUB_SEVERITY:-high}"
EOS
cat >"$STUB/codex" <<'EOS'
#!/bin/sh
[ "$1" = "login" ] && exit 0
[ -z "${QA_STUB_LOG:-}" ] || printf 'codex\n' >> "$QA_STUB_LOG"
input="$(cat)"
[ -z "${QA_PERSONA_LOG:-}" ] || printf '%s\n' "$input" | sed -n 's/^You are \(.*\) — .*/\1/p' >> "$QA_PERSONA_LOG"
case "$input" in
  *"## Artifact under review: docs/ARCHITECTURE.md"*) ;;
  *) exit 9 ;;
esac
echo '{"severity":"medium","category":"stale-claim","file":"docs/ARCHITECTURE.md","line":2,"summary":"stub codex finding"}'
EOS
chmod +x "$STUB/claude" "$STUB/codex"
codex_down() { printf '#!/bin/sh\nexit 1\n' >"$STUB/codex"; }
review() { PATH="$STUB:$PATH" bash scripts/factory review "$@"; }
xr() { jq -r "$1" specs/PROJ-96-stage2/state.json; }          # last cross_review record
workers() { wc -l <"$1" | tr -d ' '; }

factory state set 96 stage2 .authorship '{"docs-delta":{"author_provider":"claude","author_model":"opus"},"codex-delta":{"author_provider":"codex","author_model":"gpt-5.6"},"ag-gemini":{"author_provider":"antigravity","author_model":"gemini-3-pro"},"ag-claude":{"author_provider":"antigravity","author_model":"claude-opus-5-5"}}' >/dev/null

# Claude-authored -> Codex reviews; the round and the provider-stamped finding land in state and ledger.
review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-key docs-delta --round 1 >/dev/null 2>&1 || die 'claude-authored docs review failed'
[ "$(xr '.cross_review[-1].reviewer_provider')" = codex ] || die 'claude-authored review not routed to codex'
[ "$(jq -r '[.findings[] | select(.source == "cross-review" and .provider == "codex")] | length' specs/PROJ-96-stage2/7_documentation/findings.json)" -ge 1 ] \
  || die 'codex finding missing from the ledger with source=cross-review and provider'

# Codex-authored -> authenticated Claude reviews, is recorded and ingested.
CLAUDE_STUB_SEVERITY=medium review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-key codex-delta --round 1 >/dev/null 2>&1 || die 'codex-authored docs review failed'
[ "$(xr '.cross_review[-1].reviewer_provider')" = claude ] || die 'codex-authored review not routed to claude'
[ "$(jq -r '[.findings[] | select(.source == "cross-review" and .provider == "claude")] | length' specs/PROJ-96-stage2/7_documentation/findings.json)" -ge 1 ] \
  || die 'claude finding missing from the ledger'

# QA starts seven separate persona workers on the opposite provider (auth probes are no workers).
LOG="$CASE/qa-claude.log"
QA_STUB_LOG="$LOG" CLAUDE_STUB_SEVERITY=medium review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider codex --persist --personas --round 1 >/dev/null 2>&1 \
  || die 'codex-authored QA review failed'
[ "$(xr '.cross_review[-1] | .mode + ":" + .reviewer_provider')" = qa:claude ] && [ "$(workers "$LOG")" -eq 7 ] \
  || die "codex-authored QA must start seven claude personas, got $(workers "$LOG")"
LOG="$CASE/qa-codex.log"
QA_STUB_LOG="$LOG" review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider claude --persist --personas --round 1 >/dev/null 2>&1 \
  || die 'claude-authored QA review failed'
[ "$(xr '.cross_review[-1] | .mode + ":" + .reviewer_provider')" = qa:codex ] && [ "$(workers "$LOG")" -eq 7 ] \
  || die "claude-authored QA must start seven codex personas, got $(workers "$LOG")"

# --personas <list>: only the chosen workers run, in canonical order (the first is the probe), the record names them;
# no list stays seven with no `personas` field; unknown names are invalid use.
LOG="$CASE/qa-subset.log"; PLOG="$CASE/qa-subset.personas"; : >"$PLOG"
QA_STUB_LOG="$LOG" QA_PERSONA_LOG="$PLOG" review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider claude --persist --personas Takahashi,weber,marcus --round 1 >/dev/null 2>&1 \
  || die 'subset QA review failed'
[ "$(workers "$LOG")" -eq 2 ] && [ "$(sed -n 1p "$PLOG")" = 'Marcus Weber' ] && [ "$(sed -n 2p "$PLOG")" = 'Ken Takahashi' ] \
  || die "subset QA must run weber then takahashi only, got $(tr '\n' ',' <"$PLOG")"
[ "$(xr '.cross_review[-1] | .mode + ":" + .reviewer_provider + ":" + (.personas | join(","))')" = qa:codex:weber,takahashi ] \
  || die 'subset QA record must carry the personas array'
LOG="$CASE/qa-subset-claude.log"
QA_STUB_LOG="$LOG" CLAUDE_STUB_SEVERITY=medium review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider codex --persist --personas chen --round 1 >/dev/null 2>&1 \
  || die 'single-persona QA review failed'
[ "$(workers "$LOG")" -eq 1 ] && [ "$(xr '.cross_review[-1].personas | join(",")')" = chen ] || die 'single-persona QA must start one worker and record it'
LOG="$CASE/qa-gruber.log"; PLOG="$CASE/qa-gruber.personas"; : >"$PLOG"
QA_STUB_LOG="$LOG" QA_PERSONA_LOG="$PLOG" review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider claude --persist --personas Greta --round 1 >/dev/null 2>&1 \
  || die 'standards persona QA review failed'
[ "$(workers "$LOG")" -eq 1 ] && [ "$(sed -n 1p "$PLOG")" = 'Greta Gruber' ] && [ "$(xr '.cross_review[-1].personas | join(",")')" = gruber ] \
  || die 'first name must select the standards persona (Greta Gruber) and record gruber'
LOG="$CASE/qa-explicit-seven.log"
QA_STUB_LOG="$LOG" review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider claude --persist --personas chen,weber,sharma,mueller,rodriguez,takahashi,gruber --round 1 >/dev/null 2>&1 \
  || die 'explicit seven-persona QA review failed'
[ "$(workers "$LOG")" -eq 7 ] && [ "$(xr '.cross_review[-1] | has("personas")')" = false ] || die 'a full explicit list equals the default: seven workers, no personas field'
LOG="$CASE/qa-badname.log"; : >"$LOG"
for bad in 'bogus' 'weber,nobody' ',' 'weber,'; do
  rc=0; QA_STUB_LOG="$LOG" review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider claude --persist --personas "$bad" >"$CASE/badname.out" 2>&1 || rc=$?
  [ "$rc" -eq 64 ] || die "--personas '$bad' must exit 64 (rc=$rc)"
done
[ ! -s "$LOG" ] || die 'an invalid persona list must stop before any worker runs'
rc=0; review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-key docs-delta --personas weber >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 64 ] || die "--personas must stay invalid outside qa (rc=$rc)"
rc=0; review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider claude --joint --personas weber >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 64 ] || die "--personas must stay invalid with --joint (rc=$rc)"

# Panel escalation (beerfac_6_qa § QA Profile): a fast panel that exits 3 is followed by one more call for the skipped personas.
# Persona-aware stub: only the persona named in PANEL_HIGH reports a high finding, everyone else is clean.
PSTUB="$CASE/panel-stub"; mkdir -p "$PSTUB"
cat >"$PSTUB/claude" <<'EOS'
#!/bin/sh
[ "${1:-}" != auth ] || exit 0
input="$(cat)"
who="$(printf '%s\n' "$input" | sed -n 's/^You are \(.*\) — .*/\1/p' | head -1)"
case "$who" in
  *"${PANEL_HIGH:-@@none@@}"*) printf '{"is_error":false,"structured_output":{"findings":[{"severity":"high","category":"panel-high","file":"docs/ARCHITECTURE.md","line":2,"summary":"%s finding"}]}}\n' "$who" ;;
  *) printf '{"is_error":false,"structured_output":{"findings":[{"severity":"low","category":"review-clean","file":"docs/ARCHITECTURE.md","line":1,"summary":"no findings"}]}}\n' ;;
esac
EOS
chmod +x "$PSTUB/claude"; cp "$STUB/codex" "$PSTUB/codex"
panel() { PATH="$PSTUB:$PATH" bash scripts/factory review qa "$1" "$2" --artifacts docs/ARCHITECTURE.md --author-provider codex --persist --round 1 "${@:3}"; }
qa_records() { jq -c "[.cross_review[] | select(.mode == \"qa\")] | $1" "specs/PROJ-$2/state.json"; }
mkdir -p specs/PROJ-99-panel specs/PROJ-98-panel-clean; factory state init 99 panel >/dev/null; factory state init 98 panel-clean >/dev/null
# Fast panel (weber,takahashi,gruber) reports a High -> exit 3; the escalation call runs the complementary four.
rc=0; PANEL_HIGH=Weber panel 99 panel --personas weber,takahashi,gruber >"$CASE/panel1.out" 2>&1 || rc=$?
[ "$rc" -eq 3 ] && grep -q '1 open Critical/High' "$CASE/panel1.out" || die "fast panel with an open High must exit 3 with one blocking finding (rc=$rc)"
grep -q 'this call: 1 Critical/High' "$CASE/panel1.out" || die 'the fast panel must report its own High as this call: 1'
rc=0; panel 99 panel --personas chen,sharma,mueller,rodriguez >"$CASE/panel2.out" 2>&1 || rc=$?
[ "$(qa_records 'length' 99-panel)" -eq 2 ] || die 'both panel calls must land in .cross_review[]'
[ "$(qa_records '[.[].personas[]] | sort | join(",")' 99-panel)" = '"chen,gruber,mueller,rodriguez,sharma,takahashi,weber"' ] \
  && [ "$(qa_records '.[0].personas + .[1].personas | length - (unique | length)' 99-panel)" -eq 0 ] \
  || die 'the two panel records must name disjoint personas that together cover all seven'
[ "$(qa_records '.[1].findings_added' 99-panel)" -eq 0 ] || die 'the escalation panel found nothing and must record findings_added 0'
# Known property, pinned on purpose: the exit code and BLOCKING count come from the whole ledger, not from this call.
# The escalation call exits 3 even though its own personas were clean, because the first panel's High is still open.
# The separate `this call:` line is how the controller tells that apart: 0 here, ledger 1.
[ "$rc" -eq 3 ] && grep -q '1 open Critical/High' "$CASE/panel2.out" || die "the escalation call counts the first panel's open High (rc=$rc)"
grep -q 'this call: 0 Critical/High' "$CASE/panel2.out" || die 'a clean escalation panel must report this call: 0 next to the ledger count'
rc=0; PANEL_HIGH=Sharma panel 99 panel --personas sharma >"$CASE/panel3.out" 2>&1 || rc=$?
[ "$rc" -eq 3 ] && grep -q '2 open Critical/High' "$CASE/panel3.out" || die "a High from the escalation panel must add to the ledger count (rc=$rc)"
grep -q 'this call: 1 Critical/High' "$CASE/panel3.out" || die 'the escalation panel High must show as this call: 1 (ledger 2)'
# Control: a clean fast panel leaves nothing open, so the complementary call exits 0 as well.
rc=0; panel 98 panel-clean --personas weber,takahashi,gruber >/dev/null 2>&1 || rc=$?; [ "$rc" -eq 0 ] || die "clean fast panel must exit 0 (rc=$rc)"
rc=0; panel 98 panel-clean --personas chen,sharma,mueller,rodriguez >"$CASE/panel-clean2.out" 2>&1 || rc=$?; [ "$rc" -eq 0 ] || die "clean escalation panel must exit 0 (rc=$rc)"
grep -q 'this call: 0 Critical/High' "$CASE/panel-clean2.out" || die 'a clean panel must report this call: 0'
[ "$(qa_records 'length' 98-panel-clean)" -eq 2 ] || die 'clean panels must both be recorded'
# The non-persisted stage path prints the same per-call line (stderr) before its ledger-wide verdict.
PANEL_HIGH=Weber PATH="$PSTUB:$PATH" bash scripts/factory review qa 98 panel-clean --artifacts docs/ARCHITECTURE.md --author-provider codex --personas weber >"$CASE/stage-nopersist.out" 2>&1 || true
grep -q 'this call: 1 Critical/High' "$CASE/stage-nopersist.out" || die 'a non-persisted review must report this call: 1 for its own High'

# A Codex author has no same-provider fallback: fail before any reviewer runs when Claude auth is gone.
! out="$(CLAUDE_AUTH_FAIL=1 review docs 97 pre-p0 --artifacts docs/ARCHITECTURE.md --author-provider codex 2>&1)" \
  && grep -q 'Claude is required.*unavailable or unauthenticated' <<<"$out" || die 'codex author without Claude auth must fail closed with a clear message'

# Antigravity author: a Gemini model goes to Claude (strongest), or to Codex when Claude is out, never degraded;
# a Claude model routes like a Claude author (Codex first). An unknown provider stays invalid use.
route() { xr '.cross_review[-1] | .reviewer_provider + ":" + .reviewer_model + ":" + (.degraded_fallback | tostring)'; }
rc=0; CLAUDE_STUB_SEVERITY=medium review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-key ag-gemini >/dev/null 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; } && [ "$(route)" = claude:fable:false ] || die "antigravity/gemini author must go to the strongest claude, not degraded (rc=$rc, $(route))"
rc=0; CLAUDE_AUTH_FAIL=1 review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider antigravity --author-model "Gemini 4 Neon" --persist >"$CASE/ag-codex.out" 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; } && [ "$(route)" = codex:codex-default:false ] && grep -q 'goes to Codex (another vendor, not degraded)' "$CASE/ag-codex.out" \
  || die "antigravity/gemini author without Claude must go to codex, not degraded (rc=$rc, $(route))"
# Runtime quota exhaustion (exit 75) on a single-reviewer Gemini-authored review retries on Codex, not degraded.
rc=0; CLAUDE_QUOTA_FAIL=1 review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider antigravity --author-model "Gemini 4 Neon" --persist >"$CASE/ag-quota.out" 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; } && [ "$(route)" = codex:codex-default:false ] && grep -q 'runtime provider unavailable; retrying with codex (another vendor, not degraded)' "$CASE/ag-quota.out" \
  || die "antigravity/gemini author on runtime Claude exit 75 must retry on codex, not degraded (rc=$rc, $(route))"
rc=0; review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider antigravity --author-model gemini-3-pro --persist --require-provider codex >/dev/null 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; } && [ "$(route)" = codex:codex-default:false ] || die "antigravity/gemini author with --require-provider codex must select codex (rc=$rc)"
rc=0; review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-key ag-claude >/dev/null 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; } && [ "$(route)" = codex:codex-default:false ] || die "antigravity/claude-model author must go to codex (rc=$rc, $(route))"
LOG="$CASE/qa-ag-claude.log"
QA_STUB_LOG="$LOG" CLAUDE_STUB_SEVERITY=medium review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider antigravity --author-model gemini-3-pro --persist --personas --round 1 >/dev/null 2>&1 \
  || die 'antigravity/gemini-authored QA review failed'
[ "$(xr '.cross_review[-1] | .mode + ":" + .reviewer_provider + ":" + (.degraded_fallback | tostring)')" = qa:claude:false ] && [ "$(workers "$LOG")" -eq 7 ] \
  || die "antigravity/gemini-authored QA must start seven claude personas, got $(workers "$LOG")"
LOG="$CASE/qa-ag-codex.log"; rc=0
QA_STUB_LOG="$LOG" CLAUDE_AUTH_FAIL=1 review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider antigravity --author-model gemini-3-pro --persist --personas --round 1 >/dev/null 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; } && [ "$(xr '.cross_review[-1] | .mode + ":" + .reviewer_provider + ":" + (.degraded_fallback | tostring)')" = qa:codex:false ] && [ "$(workers "$LOG")" -eq 7 ] \
  || die "antigravity/gemini-authored QA without Claude must start seven codex personas, not degraded (rc=$rc)"
for bad in gemini agy; do
  rc=0; review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider "$bad" >"$CASE/badprovider.out" 2>&1 || rc=$?
  [ "$rc" -eq 64 ] && grep -q 'must be claude, codex or antigravity' "$CASE/badprovider.out" || die "--author-provider $bad must exit 64 (rc=$rc)"
done

# Claude-authored QA with Codex down: seven Claude personas, rc 3, degraded fallback recorded and announced.
codex_down
LOG="$CASE/qa-fallback.log"; rc=0
QA_STUB_LOG="$LOG" review qa 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider claude --persist --personas >"$CASE/fallback.out" 2>&1 || rc=$?
[ "$rc" -eq 3 ] && [ "$(xr '.cross_review[-1] | .reviewer_provider + ":" + (.degraded_fallback | tostring)')" = claude:true ] && [ "$(workers "$LOG")" -eq 7 ] \
  && grep -q 'opposite provider unavailable; continuing seven QA personas with claude' "$CASE/fallback.out" \
  || die "missing codex must degrade to seven claude personas (rc=$rc)"

# Model-opposite fallback is flagged in state; the reviewer is never the author model.
before="$(xr '.cross_review | length')"; rc=0
CLAUDE_REVIEW_MODEL=sonnet review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-key docs-delta --round 2 >/dev/null 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; } && [ "$(xr '.cross_review | length')" -eq $((before + 1)) ] \
  && [ "$(xr '.cross_review[-1] | .mode + ":" + (.round|tostring) + ":" + (.degraded_fallback|tostring) + ":" + .reviewer_model')" = docs:2:true:sonnet ] \
  || die "degraded model-opposite fallback not recorded as a new docs round 2 record (rc=$rc)"
rc=0; CLAUDE_REVIEW_MODEL=opus review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-key docs-delta >"$CASE/same.out" 2>&1 || rc=$?
[ "$rc" -eq 1 ] && grep -q 'fallback reviewer equals author model' "$CASE/same.out" || die "reviewer model == author model must be refused (rc=$rc)"
# An Antigravity author on a Claude model takes the same model-opposite fallback (never its own model, flagged degraded),
# including capitalized display names like "Claude Fable".
rc=0; review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-key ag-claude >/dev/null 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; } && [ "$(route)" = claude:fable:true ] || die "antigravity/claude-model author without codex must fall back to another claude model, degraded (rc=$rc, $(route))"
rc=0; review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider antigravity --author-model "Claude Fable" --persist >/dev/null 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; } && [ "$(route)" = claude:opus:true ] || die "antigravity capitalized Claude display name must exclude its own model case-insensitively (rc=$rc, $(route))"
rc=0; CLAUDE_REVIEW_MODEL=fable review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-provider antigravity --author-model "Claude Fable" --persist >"$CASE/ag-same-cap.out" 2>&1 || rc=$?
[ "$rc" -eq 1 ] && grep -q 'fallback reviewer equals author model' "$CASE/ag-same-cap.out" || die "antigravity alias override matching capitalized author model must be refused (rc=$rc)"
rc=0; CLAUDE_REVIEW_MODEL=claude-opus-5-5 review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-key ag-claude >"$CASE/ag-same.out" 2>&1 || rc=$?
[ "$rc" -eq 1 ] && grep -q 'fallback reviewer equals author model' "$CASE/ag-same.out" || die "antigravity reviewer model == author model must be refused (rc=$rc)"
# Gemini author with neither reviewer available fails closed.
rc=0; CLAUDE_AUTH_FAIL=1 review docs 97 pre-p0 --artifacts docs/ARCHITECTURE.md --author-provider antigravity --author-model gemini-3-pro >"$CASE/ag-none.out" 2>&1 || rc=$?
[ "$rc" -eq 1 ] && grep -q 'Claude is required.*unavailable or unauthenticated' "$CASE/ag-none.out" || die "antigravity/gemini author without any reviewer must fail closed (rc=$rc)"

# Restore a healthy codex for the remaining controls.
cat >"$STUB/codex" <<'EOS'
#!/bin/sh
[ "$1" = "login" ] && exit 0
echo '{"severity":"medium","category":"stale-claim","file":"docs/ARCHITECTURE.md","line":2,"summary":"stub codex finding"}'
EOS

# Before P0, persist concept findings without creating runtime state.
mkdir -p specs/PROJ-97-pre-p0
OUT="$(review concept 97 pre-p0 --artifacts docs/ARCHITECTURE.md --author-provider claude 2>/dev/null)" || die 'pre-P0 review failed'
printf '%s\n' "$OUT" | jq -e 'select(.provider == "codex" and .source == "cross-review")' >/dev/null \
  && [ -e specs/PROJ-97-pre-p0/1_concept/findings.json ] && [ ! -e specs/PROJ-97-pre-p0/state.json ] \
  || die 'pre-P0 review must save a local ledger without state.json'

# A free-standing review outside any PROJ must not create project files.
OUT="$(review concept 98 standalone --artifacts docs/ARCHITECTURE.md --author-provider claude 2>/dev/null)" || die 'standalone review failed'
printf '%s\n' "$OUT" | jq -e 'select(.source == "cross-review")' >/dev/null || die 'standalone findings missing'
[ ! -e specs/PROJ-98-standalone ] || die 'standalone review created a PROJ directory'

# Requirements mode: a prompt above the former 128 KiB default streams to Claude; an explicit cap still bites.
{ awk 'BEGIN { for (i = 0; i < 150000; i++) printf "x" }'; echo END-OF-LARGE-ARTIFACT; } >docs/large-requirements.md
rc=0; REQUIREMENTS_STUB=1 review requirements 97 pre-p0 --artifacts docs/large-requirements.md --author-provider codex >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 3 ] || die "requirements review above 128 KiB must reach the provider with the whole artifact, end marker included (rc=$rc)"
: >"$CASE/capped.log"; rc=0
QA_STUB_LOG="$CASE/capped.log" CROSS_REVIEW_MAX_CONTEXT_BYTES=1024 review requirements 97 pre-p0 --artifacts docs/large-requirements.md --author-provider codex >"$CASE/capped.out" 2>&1 || rc=$?
[ "$rc" -eq 1 ] && grep -q 'above configured limit 1024' "$CASE/capped.out" && [ ! -s "$CASE/capped.log" ] \
  || die "an explicit context cap must stop the review before any provider call (rc=$rc)"

# Manual rounds beyond the automatic limit run and persist.
for round in 3 4; do
  rc=0; review docs 96 stage2 --artifacts docs/ARCHITECTURE.md --author-key docs-delta --round "$round" >/dev/null 2>&1 || rc=$?
  { [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; } && [ "$(xr '.cross_review[-1].round')" -eq "$round" ] || die "round $round did not run or persist (rc=$rc)"
done

# The degraded flag renders in the morning report.
factory state set 96 stage2 .degraded true >/dev/null
factory state set 96 stage2 .degraded_reason '"codex unavailable at P7"' >/dev/null
factory render report morning specs >/dev/null 2>&1
grep -rq 'Provider degradation: codex unavailable at P7' specs/morning-report-*.md || die 'morning report lacks the degradation flag'
echo "cross-review-routing: ok"
