#!/usr/bin/env bash
# render.mjs must reproduce the documents the two retired renderers (render-pr-body.mjs,
# render-report.mjs) produced for the same fixture, and keep their exit codes.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FIX="$ROOT/scripts/fixtures/render"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-render: $*" >&2; exit 1; }
norm() { sed -E "s/[0-9]{4}-[0-9]{2}-[0-9]{2}(T[0-9:.]+Z)?//g; s#$ROOT/runner#@RUNNER@#g"; }

for provider in claude codex; do
  FACTORY="$ROOT/skills/beerfac_factory/scripts/factory"
  W="$TMP/$provider"; mkdir -p "$W"; (cd "$W" && bash "$FIX/make-fixture.sh" "$W")
  cd "$W"
  bash "$FACTORY" render pr 1 demo | norm | cmp - "$FIX/expected-pr.txt" || fail "$provider pr body differs"
  bash "$FACTORY" render report stop 1 demo --reason boom >/dev/null
  norm <specs/PROJ-1-demo/5_progress/stop-report.md | cmp - "$FIX/expected-stop.txt" || fail "$provider stop report differs"
  bash "$FACTORY" render report morning specs >/dev/null
  norm <specs/morning-report-*.md | cmp - "$FIX/expected-morning.txt" || fail "$provider morning report differs"

  # the P8 resume command names the runner the caller points at
  FACTORY_RUNNER_DIR="$ROOT/runner" bash "$FACTORY" render report stop 1 demo --reason boom >/dev/null
  grep -qF "$ROOT/runner/run-phase.sh" specs/PROJ-1-demo/5_progress/stop-report.md || fail "$provider resume command lost the runner path"
  # an explicit template path wins; usage and missing-input exit codes stay
  printf '{{PROJ}} {{THEME}}\n' >"$TMP/t.tmpl"
  [ "$(bash "$FACTORY" render pr 1 demo "$TMP/t.tmpl")" = "PROJ-1 demo" ] || fail "$provider custom template ignored"
  rc=0; bash "$FACTORY" render pr >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "$provider usage should exit 64, got $rc"
  rc=0; bash "$FACTORY" render pr 9 none >/dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || fail "$provider missing state should exit 2, got $rc"
  rc=0; bash "$FACTORY" render report bogus >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "$provider unknown report mode should exit 64, got $rc"
  bash "$FACTORY" render pr --selftest >/dev/null || fail "$provider selftest failed"
  # Preserve recorded degradation reasons without inventing provider/model attribution.
  bash "$FACTORY" state set 1 demo .degraded_reason '"same-provider/same-model override after earlier Claude reviews"' >/dev/null
  bash "$FACTORY" render pr 1 demo >"$W/degraded-pr.txt"
  grep -qF 'Provider degradation: same-provider/same-model override after earlier Claude reviews' "$W/degraded-pr.txt" || fail "$provider degradation reason changed"
  ! grep -qE 'single-provider run|model-opposite fallback' "$W/degraded-pr.txt" || fail "$provider invented fallback attribution"
  bash "$FACTORY" state set 1 demo .degraded_reason null >/dev/null
  bash "$FACTORY" render report morning specs >/dev/null
  grep -qF 'Provider degradation: reason not recorded' specs/morning-report-*.md || fail "$provider missing-reason attribution is not neutral"
  # Multiline ledger summaries must stay inside one Markdown table row.
  printf '%s\n' '{"source":"debt","severity":"low","status":"deferred","summary":"first | pipe\r\nsecond\rthird\nfourth","file":"src/debt.ts"}' | bash "$FACTORY" findings add 1 demo >/dev/null
  bash "$FACTORY" render pr 1 demo >"$W/multiline-pr.txt"
  grep -qF 'first \| pipe<br>second<br>third<br>fourth |' "$W/multiline-pr.txt" || fail "$provider multiline debt broke its table row"
  # The architecture's Release Plan becomes the PR checklist: code steps listed, the rest checkboxes in phase order.
  printf '%s\n' '# PROJ-1 Architecture — demo' '' '## Release Plan' '| Step | Phase | Where | Action | Owner | Verify | Rollback |' '|---|---|---|---|---|---|---|' \
    '| R1 | code | api | Add flag | agent | flag test | remove flag |' '| R2 | post-deploy | prod | Turn flag on | ops | read flag back | turn it off |' \
    '| R3 | pre-deploy | ssm | Create the key | ops | get-parameter returns it | delete it |' '| R4 | post-deploy | prod | Count rows | ops | `wc -l \| grep 0` | none needed |' >specs/PROJ-1-demo/3-4_plan/PROJ-1-architecture.md
  bash "$FACTORY" render pr 1 demo >"$W/release-pr.txt"
  grep -qF 'Shipped in this PR: R1.' "$W/release-pr.txt" || fail "$provider code steps not listed"
  grep -A1 -F -- '- [ ] **R3** pre-deploy · ssm · ops: Create the key — verify: get-parameter returns it; rollback: delete it' "$W/release-pr.txt" \
    | grep -qF -- '- [ ] **R2** post-deploy · prod · ops: Turn flag on — verify: read flag back; rollback: turn it off' \
    || { cat "$W/release-pr.txt" >&2; fail "$provider release checklist wrong or out of phase order"; }
  grep -qF -- 'verify: `wc -l | grep 0`; rollback: none needed' "$W/release-pr.txt" || { cat "$W/release-pr.txt" >&2; fail "$provider escaped pipe not rendered as one cell"; }
  # The summary shows the changed files as a tree and the merge-danger section flags hard-to-undo paths.
  git -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
  base="$(git rev-parse HEAD)"
  mkdir -p src/auth supabase/migrations
  printf 'a\nb\n' >src/auth/login.ts; printf 'c\n' >supabase/migrations/001_users.sql; printf '{}\n' >package.json
  git add src supabase package.json; git -c user.name=t -c user.email=t@t commit -q -m change
  bash "$FACTORY" state set 1 demo .base_sha "\"$base\"" >/dev/null
  bash "$FACTORY" render pr 1 demo >"$W/diff-pr.txt"
  grep -qF '3 files changed, +4 −0' "$W/diff-pr.txt" || fail "$provider changed-file total missing"
  grep -qF '├── src/auth/' "$W/diff-pr.txt" && grep -qF '└── login.ts  # +2 −0' "$W/diff-pr.txt" || fail "$provider changed-file tree missing a file"
  grep -qF -- '- database migration — hard to roll back: `supabase/migrations/001_users.sql`' "$W/diff-pr.txt" || fail "$provider migration signal missing"
  grep -qF 'Recorded as two-way, but the diff touches migrations' "$W/diff-pr.txt" || fail "$provider two-way vs migration warning missing"
  bash "$FACTORY" state set 1 demo .merge_danger '{"door":"one-way","blast_radius":"data"}' >/dev/null
  bash "$FACTORY" render pr 1 demo >"$W/diff-pr.txt"
  ! grep -qF 'Recorded as two-way' "$W/diff-pr.txt" || fail "$provider warned although the door is one-way"
  # A bad door, a bad visual and unfinished evidence fail before a partial body is emitted; the state validator refuses them first.
  ! bash "$FACTORY" state set 1 demo .merge_danger '{"door":"sideways"}' >/dev/null 2>&1 || fail "$provider state accepted a bad door"
  ! bash "$FACTORY" state set 1 demo .evidence '[{"claim":"x"}]' >/dev/null 2>&1 || fail "$provider state accepted incomplete evidence"
  bash "$FACTORY" state set 1 demo .summary_visual '"not fenced"' >/dev/null
  rc=0; bash "$FACTORY" render pr 1 demo >"$W/bad-visual.txt" 2>"$W/bad-visual.err" || rc=$?
  [ "$rc" = 1 ] && [ ! -s "$W/bad-visual.txt" ] && grep -q 'summary_visual must be one fenced code block' "$W/bad-visual.err" || fail "$provider unfenced visual was rendered"
  bash "$FACTORY" state set 1 demo .summary_visual '"```mermaid\nsequenceDiagram\n  A->>B: hi\n```"' >/dev/null
  bash "$FACTORY" render pr 1 demo >"$W/visual-pr.txt"
  grep -qF 'sequenceDiagram' "$W/visual-pr.txt" || fail "$provider fenced visual missing"
  bash "$FACTORY" state set 1 demo .summary_visual null >/dev/null
  # Invalid external inputs fail before emitting a PR body, with a concise diagnostic.
  node --input-type=module <<'JS'
import fs from 'node:fs';
import { createHash } from 'node:crypto';
const base = 'specs/PROJ-1-demo';
const source = 'A1: Preserve source requirements.';
const acceptance = 'Accepted team revision.';
fs.writeFileSync(`${base}/source.txt`, source);
fs.writeFileSync(`${base}/acceptance.txt`, acceptance);
const requirement = 'product@v1:source:A1';
fs.writeFileSync(`${base}/external-handoff.json`, JSON.stringify({
  schemaVersion: 1, baseline: { id: 'product', version: 'v1' }, derivedFrom: 'product@v1',
  repository: 'app', repositories: ['app'],
  sources: [
    { id: 'source', path: 'source.txt', sha256: createHash('sha256').update(source).digest('hex') },
    { id: 'acceptance', path: 'acceptance.txt', sha256: createHash('sha256').update(acceptance).digest('hex') }
  ],
  team: { status: 'accepted', revision: 'a'.repeat(40), source: 'acceptance', evidence: acceptance },
  requirements: [{ id: requirement, source: 'source', sourceId: 'A1', sourceRange: { startLine: 1, endLine: 1 }, text: 'A1: Preserve source requirements.', repositories: ['app'] }],
  mappings: [{ requirement, repository: 'app', story: 'PROJ-1-PRD-1-US-1', ac: 'PROJ-1-PRD-1-US-1-AC-1' }],
  engineering: [], questions: [], responses: [], dependencies: [],
  prototype: { kind: 'none', reference: 'No prototype supplied.', simulated: [] }
}));
JS
  bash "$FACTORY" render pr 1 demo >"$W/external-pr.txt"
  grep -qF 'Shared integration: pending' "$W/external-pr.txt" || fail "$provider valid external inputs were not rendered"
  cp specs/PROJ-1-demo/external-handoff.json "$W/valid-marker.json"
  mkdir -p specs/PROJ-1-demo/refinement
  for invalid in marker integration; do
    if [ "$invalid" = marker ]; then
      printf '{' >specs/PROJ-1-demo/external-handoff.json
    else
      cp "$W/valid-marker.json" specs/PROJ-1-demo/external-handoff.json
      printf '{}' >specs/PROJ-1-demo/refinement/integration.json
    fi
    rc=0; bash "$FACTORY" render pr 1 demo >"$W/invalid-pr.txt" 2>"$W/invalid-pr.err" || rc=$?
    [ "$rc" = 1 ] || fail "$provider invalid $invalid should exit 1, got $rc"
    [ ! -s "$W/invalid-pr.txt" ] || fail "$provider invalid $invalid emitted a partial PR body"
    grep -q '^render.mjs: ' "$W/invalid-pr.err" || fail "$provider invalid $invalid has no concise renderer diagnostic"
    [ "$(wc -l <"$W/invalid-pr.err")" -eq 1 ] || fail "$provider invalid $invalid leaked a stack trace"
  done
done
echo "test-render: ok"
