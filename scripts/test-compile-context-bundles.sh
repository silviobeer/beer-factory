#!/usr/bin/env bash
# compile-context.mjs: one file per worker (story files with the slice,
# role files per wave, contract/fan-out splits, cleanup, show,
# fail-before-write), the implementer view of the ONE PROJ architecture
# document (wave filter, dropped diagrams, strict item parsing, scope reuse),
# the pre-CP1 `check` and the refusal of an architecture without Summary lines; the initial-load telemetry
# (5_progress/context-load.json and one context.compiled event per compiled wave).
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results
export FACTORY_LOG_STRICT=1 # a telemetry write that fails must fail the compile here (in production it only warns)

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL="$ROOT/skills/beerfac_5_implementing"
. "$ROOT/scripts/lib-rendered.sh"
. "$ROOT/scripts/lib-portable.sh"
COMPILE="$SKILL/scripts/compile-context.mjs"
CASE="$(mktemp -d)"
trap 'rm -rf "$CASE"' EXIT
die() { echo "compile-context-bundles: $*" >&2; exit 1; }

# SC-01: before P0 use installed roles; after sync validate project roles.
node --input-type=module - "$RENDERED_ROOT" <<'JS'
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const root = process.argv[2];
for (const provider of ["codex", "claude"]) {
  const base = `${root}/${provider}/skills`;
  const home = provider === "codex" ? "~/.agents/skills" : "~/.claude/skills"; // the provider's default skills folder
  const installed = `bash ${home}/beerfac_factory/scripts/factory render context check <X> <theme> --roles-dir ${home}/beerfac_5_implementing/manifests/roles`;
  for (const file of ["beerfac_4_plan-implementation/SKILL.md", "beerfac_5_implementing/subskills/checkpoint.md"]) {
    assert.ok(readFileSync(`${base}/${file}`, "utf8").includes(installed), `${provider}/${file}: pre-P0 check must explicitly use installed roles`);
  }
  const setup = readFileSync(`${base}/beerfac_5_implementing/subskills/setup.md`, "utf8");
  const sync = setup.indexOf(`bash ${home}/beerfac_factory/scripts/factory sync`);
  const localCheck = setup.indexOf("bash scripts/factory render context check <X> <theme>\n");
  const compile = setup.indexOf("bash scripts/factory render context compile <X> <theme>");
  assert.ok(sync >= 0 && localCheck > sync && compile > localCheck, `${provider}/setup: check synchronized project roles without an override before compile`);
}
JS

P="$CASE/specs/PROJ-1-demo"
mkdir -p "$P/3-4_plan" "$CASE/docs"
echo "# Product" >"$CASE/docs/PRODUCT.md"
printf "## Antipatterns\nCHECKLIST_CONTENT_SENTINEL\n## Known Debt\n" >"$CASE/docs/review-checklist.md"
# read by path, never injected: they count only as referenced files in the initial load
awk 'BEGIN { print "# Components"; for (i = 0; i < 40; i++) print "- Button" i ": registered component REGISTRY_SENTINEL" }' >"$CASE/docs/components.md"
mkdir -p "$P/1d_prototypes"; printf '# Handoff\nHANDOFF_SENTINEL screen notes\n' >"$P/1d_prototypes/implementation-handoff.md"
cat >"$P/3-4_plan/PROJ-1-architecture.md" <<'ARCH'
# PROJ-1 Architecture — demo

## Overview
Adds invoices.

## PRDs Covered
- PROJ-1-PRD-1: invoices

## Repositories Touched
| Repository | Change | PRDs | Baseline | Depends on |
|---|---|---|---|---|
| billing-api | REPO_ROW_SENTINEL | PRD-1 | own | - |

## Implementation on the Current System
### PRD-1: invoices
- **Builds on:** SYSTEM_FIT_SENTINEL

## System Boundaries
```mermaid
flowchart LR
  APP-->DIAGRAM_NODE
```

## Quality Attributes
| Lens | Applies | Risks | Answer |
|---|---|---|---|
| Security | no | QUALITY_TABLE_SENTINEL | n/a: no new entry point |
| Scalability | no | - | n/a: not touched |
| Performance | no | - | n/a: not touched |
| Reliability | no | - | n/a: not touched |
| Observability | no | - | n/a: not touched |
| Operational Excellence | no | - | n/a: not touched |
| Data Migration | no | - | n/a: not touched |
| Cost | no | - | n/a: not touched |

## Data Model
- Invoice: owned by PRD-1

## Key Flows
### Flow 1: Invoice export
**Affects:** PRD-2
**Summary:** Export enqueues first, then polls (FLOW_ONE_RULE).
```mermaid
sequenceDiagram
  APP->>FLOW_DIAGRAM: export
```

## Cross-Cutting Tech Decisions
### Decision 1: Server-side totals
**Affects:** PRD-1
**Summary:** Totals are computed on the server (one rounding rule).
FULL_RATIONALE_ONE spans several sentences.

### Decision 2: Export queue
**Affects:** PRD-2
**Summary:** Exports run through a queue (long jobs).

### Decision 3: Auth on every route
**Affects:** all
**Changes baseline:** docs/ARCHITECTURE.md § Invariants
**Summary:** Every route checks the session.

## UI Implementation Constraints
- UI_ONLY_CONSTRAINT
ARCH
cat >"$P/3-4_plan/PROJ-1-wave-1-plan.md" <<'PLAN'
# Wave 1

**PRDs involved:** PROJ-1-PRD-1

## User Stories in this Wave

| US ID | Scope | Agent Type | Complexity | Can start when |
|---|---|---|---|---|
| PROJ-1-PRD-1-US-1 | backend | backend-implementer | sonnet | immediately |
| PROJ-1-PRD-1-US-2 | full-stack | implementer | opus | US-1 merged |
| PROJ-1-PRD-1-US-3 | full-stack | factory-implementer | sonnet | immediately |

## PROJ-1-PRD-1-US-1: Create invoice
**Scope:** backend → backend-implementer

- [ ] PROJ-1-PRD-1-US-1-AC-1: STORY_ONE_AC

## PROJ-1-PRD-1-US-2: Invoice form
**Scope:** full-stack → implementer
**Split:** `contract`

## PROJ-1-PRD-1-US-3: Bulk edit
**Scope:** full-stack
**Split:** `fan-out` + disjoint file sets
PLAN
cat >"$P/3-4_plan/PROJ-1-wave-2-plan.md" <<'PLAN'
# Wave 2

**PRDs involved:** PROJ-1-PRD-2

## User Stories in this Wave

| US ID | Scope | Agent Type | Complexity | Can start when |
|---|---|---|---|---|
| PROJ-1-PRD-2-US-1 | frontend | frontend-implementer | sonnet | immediately |

## PROJ-1-PRD-2-US-1: Export invoices
**Scope:** frontend
PLAN

# PRD and progress.md never reach a worker file
mkdir -p "$P/2_PRDs" "$P/5_progress"
printf '# PRD\nNEVER-INJECT-MARKER-PRD full requirement text.\n' >"$P/2_PRDs/PROJ-1-PRD-1.md"
printf '# Progress\nNEVER-INJECT-MARKER-PROGRESS wave log.\n' >"$P/5_progress/PROJ-1-progress.md"
cp "$P/3-4_plan/PROJ-1-architecture.md" "$CASE/arch.keep"
cd "$CASE"
run() { node "$COMPILE" "$@" --roles-dir "$SKILL/manifests/roles"; }
CTX="specs/PROJ-1-demo/context"
snap() { find "$CTX" .claude -type f 2>/dev/null | sort | xargs -r "${SHA256SUM[@]}"; }
rc() { local r=0; "$@" >/dev/null 2>"$CASE/err" || r=$?; echo "$r"; } # exit code; stderr in $CASE/err

mkdir -p .claude/agents   # foreign agent files, one named like a role: compile must not touch them
printf 'mine\n' >.claude/agents/my-agent.md
printf 'mine\n' >.claude/agents/implementer.md
"${SHA256SUM[@]}" .claude/agents/my-agent.md .claude/agents/implementer.md >"$CASE/foreign.sha"
run compile 1 demo --wave 1 >/dev/null
B="$CTX/roles/wave-1/backend-implementer.md"
F="$CTX/roles/wave-1/frontend-implementer.md"
grep -qF 'Decision 1: Server-side totals** (Affects: PRD-1) — Totals are computed' "$B" || die "wave-1 decision missing"
grep -qF 'Decision 3: Auth on every route' "$B" || die "'all' decision missing"
grep -qF 'Overrides the baseline: docs/ARCHITECTURE.md § Invariants' "$B" || die "Changes baseline pointer missing"
grep -q 'Decision 1: Server-side totals.*(one rounding rule)\.$' "$B" || die "a decision without Changes baseline must not get the override note"
grep -qF 'Decision 2' "$B" && die "wave-2 decision leaked into wave 1"
grep -qF 'FLOW_ONE_RULE' "$B" && die "wave-2 key flow leaked into wave 1"
grep -qF 'FLOW_DIAGRAM' "$B" && die "key flow diagram leaked"
grep -qF 'FULL_RATIONALE_ONE' "$B" && die "decision body leaked (only Summary belongs in the file)"
grep -qF 'DIAGRAM_NODE' "$B" && die "Mermaid diagram leaked"
grep -qF 'Invoice: owned by PRD-1' "$B" || die "data model section missing"
grep -qF 'REPO_ROW_SENTINEL' "$B" || die "repositories touched section missing"
grep -qF 'SYSTEM_FIT_SENTINEL' "$B" && die "per-PRD system fit leaked (the planner reads it, workers do not)"
grep -qF 'QUALITY_TABLE_SENTINEL' "$B" && die "quality attributes table leaked (the approver reads it, workers do not)"
grep -qF 'UI_ONLY_CONSTRAINT' "$B" && die "UI constraints leaked into a backend file"
grep -qF 'UI_ONLY_CONSTRAINT' "$F" || die "UI constraints missing from the frontend file"
[ -e "$CTX/roles/wave-2" ] && die "--wave 1 compiled wave 2"

# story file: header, role from the table, slice byte-exact at the end
W="$CTX/workers/wave-1/PROJ-1-PRD-1-US-1.md"
PLAN1="specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-1-plan.md"
[ "$(head -1 "$W")" = "Generated from $PLAN1 @ $("${SHA256SUM[@]}" "$PLAN1" | cut -c1-12) · role backend-implementer · wave 1" ] || die "story file header wrong: $(head -1 "$W")"
bash "$ROOT/skills/beerfac_factory/scripts/factory" render slice "$PLAN1" PROJ-1-PRD-1-US-1 >"$CASE/slice.out"
sed '1,/^## Your Story$/d' "$W" | tail -n +2 | cmp - "$CASE/slice.out" || die "story part is not the slice byte for byte"
[ "$(tail -n +3 "$W" | sed '/^## Your Story$/,$d')" = "$(tail -n +3 "$B")" ] || die "story file role context differs from the role file"
grep -qF 'STORY_ONE_AC' "$B" && die "story leaked into the role file"
# Split: contract -> two files with the side roles; fan-out -> one shared file
for side in backend frontend; do
  head -1 "$CTX/workers/wave-1/PROJ-1-PRD-1-US-2.$side.md" | grep -qF "role $side-implementer" || die "contract $side file missing or wrong role"
done
[ -e "$CTX/workers/wave-1/PROJ-1-PRD-1-US-2.md" ] && die "contract story also got an unsplit file"
head -1 "$CTX/workers/wave-1/PROJ-1-PRD-1-US-3.md" | grep -qF 'role implementer' || die "fan-out story must be one implementer file"
[ "$(ls "$CTX"/workers/wave-1/PROJ-1-PRD-1-US-3* | wc -l)" -eq 1 ] || die "fan-out story must give exactly one file"
grep -qF 'Design system (docs/DESIGN-SYSTEM.md)' "$CTX/workers/wave-1/PROJ-1-PRD-1-US-3.md" || die "implementer file lacks the design system"
grep -qF 'Security baseline' "$CTX/workers/wave-1/PROJ-1-PRD-1-US-3.md" || die "implementer file lacks the security baseline"
# agent files: path pointer for roles with an inject list only
grep -qF 'Dein vollständiger Auftrag steht in der Datei aus dem Spawn-Prompt. Lies sie zuerst vollständig. Fehlt der Pfad oder ist die Datei nicht lesbar, brich ab und melde das.' .claude/agents/factory-implementer.md \
  || die "implementer agent file lacks the path pointer"
grep -qF 'Spawn-Prompt' .claude/agents/factory-micro-fixer.md && die "micro-fixer agent file got a path pointer"
grep -qF 'SubagentStart' .claude/agents/factory-*.md && die "agent files still mention the hook"
[ -e .claude/agents/factory-explore.md ] && die "explore got an agent file"
[ -e "$CTX/roles/wave-1/micro-fixer.md" ] || [ -e "$CTX/roles/wave-1/explore.md" ] && die "tier 0/explore got a role file"
[ -z "$(find "$CTX" \( -name 'micro-fixer*' -o -name 'explore*' \))" ] || die "tier 0/explore got a worker or role file"
# only factory-<manifest>.md agent files are written; foreign ones stay byte-identical
"${SHA256SUM[@]}" -c --quiet "$CASE/foreign.sha" || die "compile touched a foreign agent file"
[ "$(ls .claude/agents | tr '\n' ' ')" = "factory-backend-implementer.md factory-frontend-implementer.md factory-implementer.md factory-micro-fixer.md factory-reviewer.md implementer.md my-agent.md " ] \
  || die "unexpected agent files: $(ls .claude/agents | tr '\n' ' ')"

# Initial load (level 1): the snapshot and one context.compiled event per compiled wave, cross-checked against the files.
grep -rqE 'REGISTRY_SENTINEL|HANDOFF_SENTINEL' "$CTX" .claude && die "a read-by-path file was injected"
load() { # waves expected in the snapshot, then the number of context.compiled events expected
  node --input-type=module - "$@" <<'JS'
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const [waves, eventCount] = [process.argv[2].split(","), Number(process.argv[3])];
const base = "specs/PROJ-1-demo", ctx = `${base}/context`;
const tokens = (s) => Math.ceil(s.length / 4);
const snapshot = JSON.parse(readFileSync(`${base}/5_progress/context-load.json`, "utf8"));
assert.equal(snapshot.estimator, "ceil(chars / 4)");
assert.deepEqual(Object.keys(snapshot.waves), waves, "the snapshot holds every compiled wave, the latest compile each");
const events = readFileSync(`${base}/logs/events.jsonl`, "utf8").trim().split("\n").map((line) => JSON.parse(line)).filter((e) => e.type === "context.compiled");
assert.equal(events.length, eventCount, "one context.compiled event per compiled wave");
for (const [w, load] of Object.entries(snapshot.waves)) {
  const event = events.filter((e) => e.wave === Number(w)).at(-1);
  assert.match(load.compile_id, /^cmp_\d+_[0-9a-f]{8}$/, `wave ${w}: compile_id format`);
  assert.equal(load.wave_id, `PROJ-1-w${w}`, `wave ${w}: wave_id`);
  assert.equal(event.span_id, load.compile_id, `wave ${w}: event span_id matches compile_id`);
  assert.equal(event.data.compile_id, load.compile_id, `wave ${w}: event data.compile_id`);
  assert.equal(event.data.wave_id, load.wave_id, `wave ${w}: event data.wave_id`);
  assert.deepEqual({ ...event.data, estimator: undefined }, { ...load, estimator: undefined }, `wave ${w}: event and snapshot agree`);
  assert.equal(event.refs.log, `${base}/5_progress/context-load.json`);
  assert.equal(load.plan, `${base}/3-4_plan/PROJ-1-wave-${w}-plan.md`);
  assert.deepEqual(load.roles.map((r) => r.role), ["backend-implementer", "frontend-implementer", "implementer", "reviewer"], "roles with an inject list only");
  for (const r of load.roles) {
    const file = readFileSync(`${ctx}/roles/wave-${w}/${r.role}.md`, "utf8"), agent = readFileSync(`.claude/agents/factory-${r.role}.md`, "utf8");
    assert.equal(r.total_tokens, tokens(file.split("\n").slice(2).join("\n")), `${r.role}: total is the budgeted role context`);
    assert.equal(r.budget_pct, Math.round((r.total_tokens / r.budget_tokens) * 1000) / 10);
    assert.equal(r.agent_file_tokens, tokens(agent), `${r.role}: agent file tokens`);
    assert.ok(r.preamble_duplicated_tokens > 0 && r.preamble_duplicated_tokens < r.agent_file_tokens, `${r.role}: the preamble repeated in the agent file is visible`);
    const manifest = readFileSync(`${process.env.SKILL}/manifests/roles/${r.role}.md`, "utf8");
    const inject = manifest.split("\ninject:\n")[1].split(/\n(?! {2}- )/)[0].split("\n").map((l) => l.replace(/^ {2}- /, ""));
    assert.deepEqual(Object.keys(r.sources), ["preamble", ...inject], `${r.role}: one source per inject id`);
    const parts = Object.values(r.sources).reduce((n, t) => n + t, 0);
    assert.ok(Math.abs(parts - r.total_tokens) <= inject.length + 1, `${r.role}: the sources add up to the total (${parts} vs ${r.total_tokens})`);
  }
  assert.deepEqual(load.roles.find((r) => r.role === "reviewer").referenced_files_tokens, { "docs/review-checklist.md": tokens(readFileSync("docs/review-checklist.md", "utf8")) });
  assert.deepEqual(load.roles.find((r) => r.role === "backend-implementer").referenced_files_tokens, {});
  for (const worker of load.workers) {
    const file = readFileSync(`${ctx}/workers/wave-${w}/${worker.worker_id}.md`, "utf8"), role = load.roles.find((r) => r.role === worker.role);
    assert.equal(worker.compiled_initial_tokens, tokens(file), `${worker.worker_id}: compiled file tokens`);
    assert.equal(worker.role_tokens, role.total_tokens);
    assert.equal(worker.story_tokens, tokens(file.split("\n## Your Story\n\n")[1]));
    const expected = { "docs/review-checklist.md": tokens(readFileSync("docs/review-checklist.md", "utf8")) };
    if (worker.role !== "backend-implementer") Object.assign(expected, { "docs/components.md": tokens(readFileSync("docs/components.md", "utf8")),
      "1d_prototypes/implementation-handoff.md": tokens(readFileSync(`${base}/1d_prototypes/implementation-handoff.md`, "utf8")) });
    assert.deepEqual(Object.keys(worker.referenced_files_tokens).sort(), Object.keys(expected).sort(), `${worker.worker_id}: files read by path`);
    for (const [k, v] of Object.entries(expected)) assert.equal(worker.referenced_files_tokens[k], v);
    assert.equal(worker.effective_initial_load_tokens, worker.compiled_initial_tokens + Object.values(expected).reduce((n, t) => n + t, 0));
    assert.equal(worker.agent_file_tokens, role.agent_file_tokens); assert.equal(worker.preamble_duplicated_tokens, role.preamble_duplicated_tokens);
  }
  if (w === "1") assert.deepEqual(load.workers.map((x) => [x.worker_id, x.story_id, x.role, x.complexity]), [
    ["PROJ-1-PRD-1-US-1", "PROJ-1-PRD-1-US-1", "backend-implementer", "sonnet"],
    ["PROJ-1-PRD-1-US-2.backend", "PROJ-1-PRD-1-US-2", "backend-implementer", "opus"],
    ["PROJ-1-PRD-1-US-2.frontend", "PROJ-1-PRD-1-US-2", "frontend-implementer", "opus"],
    ["PROJ-1-PRD-1-US-3", "PROJ-1-PRD-1-US-3", "implementer", "sonnet"]]);
}
JS
}
SKILL="$SKILL" load 1 1 || die "initial load after compile --wave 1"

# role matrix over the file contents; sections are told apart by their titles
# (preambles mention "design system" and "security baseline" in prose)
T_PRODUCT='Product (docs/PRODUCT.md)'; T_ARCH='Architecture overview (docs/ARCHITECTURE.md)'; T_PROJ='PROJ architecture ('
T_GUIDE='Guidelines (docs/GUIDELINES.md)'; T_DS='Design system (docs/DESIGN-SYSTEM.md)'; T_COMP='Component registry (docs/components.md)'
T_API='API contracts — own wave only'; T_SEC='Security baseline (docs/security-baseline.md)'; T_TEST='Test conventions (docs/test-conventions.md)'
T_CHECK='Review checklist (docs/review-checklist.md)'; T_GROUND='Validated assumptions ('; T_CRIT='Review criteria'; T_DIFF='Diff scope'; T_STORY='Your Story'
sections() { # file, then +title (must have a "## title..." line) / -title (must not)
  local f="$1" spec t; shift
  for spec in "$@"; do
    t="${spec:1}"
    if awk -v t="## $t" 'index($0, t) == 1 { found = 1 } END { exit !found }' "$f"; then [ "${spec:0:1}" = "+" ] || die "$f must not have a '## $t' section"
    else [ "${spec:0:1}" = "-" ] || die "$f lacks a '## $t' section"; fi
  done
}
CORE=("-$T_CHECK" "+$T_PRODUCT" "+$T_ARCH" "+$T_PROJ" "+$T_GUIDE" "+$T_API" "+$T_TEST" "+$T_GROUND" "-$T_CRIT" "-$T_DIFF")
for f in "$CTX/roles/wave-1/frontend-implementer.md" "$CTX/workers/wave-1/PROJ-1-PRD-1-US-2.frontend.md"; do
  sections "$f" "${CORE[@]}" "+$T_DS" "+$T_COMP" "-$T_SEC"
done
for f in "$CTX/roles/wave-1/backend-implementer.md" "$CTX/workers/wave-1/PROJ-1-PRD-1-US-1.md" "$CTX/workers/wave-1/PROJ-1-PRD-1-US-2.backend.md"; do
  sections "$f" "${CORE[@]}" "-$T_DS" "-$T_COMP" "+$T_SEC"
done
for f in "$CTX/roles/wave-1/implementer.md" "$CTX/workers/wave-1/PROJ-1-PRD-1-US-3.md"; do
  sections "$f" "${CORE[@]}" "+$T_DS" "+$T_COMP" "+$T_SEC"
done
sections "$CTX/roles/wave-1/reviewer.md" "+$T_CHECK" "+$T_PRODUCT" "+$T_CRIT" "+$T_DIFF" "-$T_ARCH" "-$T_PROJ" "-$T_GUIDE" "-$T_DS" "-$T_COMP" "-$T_API" "-$T_SEC" "-$T_TEST" "-$T_GROUND" "-$T_STORY"
for f in "$CTX"/roles/wave-1/*.md; do sections "$f" "-$T_STORY"; done   # role files carry no story
for f in "$CTX"/workers/wave-1/*.md; do sections "$f" "+$T_STORY"; done  # every story file does
ls "$CTX"/workers/wave-1 | grep -q reviewer && die "reviewer got a worker file"
# the preambles agree with the file: story in the file, design system also for the full-stack role
for r in implementer frontend-implementer backend-implementer; do
  grep -qF 'are in the `## Your Story` section of this' "$CTX/roles/wave-1/$r.md" || die "$r preamble does not point to the story section"
  grep -qF 'arrive in the spawn prompt from the orchestrator' "$CTX/roles/wave-1/$r.md" && die "$r preamble still says the story is in the spawn prompt"
done
grep -qF 'stays with frontend-implementer' "$CTX/roles/wave-1/implementer.md" && die "implementer preamble still keeps the design system with the frontend"
[ "$(sed -n 's/^budget_tokens: //p' "$SKILL/manifests/roles/implementer.md")" = "$(sed -n 's/^budget_tokens: //p' "$SKILL/manifests/roles/frontend-implementer.md")" ] \
  || die "implementer budget must equal the frontend-implementer budget"

run compile 1 demo --wave 2 >/dev/null
SKILL="$SKILL" load 1,2 2 || die "compile --wave 2 must add wave 2 and keep wave 1 in the snapshot"
B2="$CTX/roles/wave-2/backend-implementer.md"
grep -qF 'Decision 2: Export queue' "$B2" || die "wave-2 decision missing"
grep -qF 'Decision 1' "$B2" && die "wave-1 decision leaked into wave 2"
grep -qF 'Flow 1: Invoice export** (Affects: PRD-2) — Export enqueues first' "$B2" || die "wave-2 key flow missing"
head -1 "$CTX/workers/wave-2/PROJ-1-PRD-2-US-1.md" | grep -qF 'role frontend-implementer · wave 2' || die "role must come from the table"
[ -e "$W" ] || die "--wave 2 removed wave-1 files"
# 'Affects: all' reaches every wave, in the role file and in the story files; the other wave's item never does
W2S="$CTX/workers/wave-2/PROJ-1-PRD-2-US-1.md"
grep -qF 'Decision 3: Auth on every route' "$B2" && grep -qF 'Decision 3: Auth on every route' "$W2S" || die "'all' decision missing from wave 2"
grep -qF 'Decision 2: Export queue' "$W2S" && ! grep -qF 'Decision 1' "$W2S" && grep -qF 'Decision 1' "$W" && ! grep -qF 'Decision 2' "$W" \
  || die "story files must hold only the decisions of their own wave"
sections "$W2S" "${CORE[@]}" "+$T_DS" "+$T_COMP" "-$T_SEC" "+$T_STORY"
# every story file ends in the slice of its own plan, byte for byte
n=0
for f in "$CTX"/workers/wave-*/*.md; do
  w="${f#*/workers/wave-}"; w="${w%%/*}"; id="$(basename "$f" .md)"; id="${id%.backend}"; id="${id%.frontend}"
  bash "$ROOT/skills/beerfac_factory/scripts/factory" render slice "specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-$w-plan.md" "$id" >"$CASE/slice.out"
  sed '1,/^## Your Story$/d' "$f" | tail -n +2 | cmp - "$CASE/slice.out" || die "$f: story part is not the slice byte for byte"
  n=$((n+1))
done
[ "$n" -eq 5 ] || die "expected 5 story files, found $n"

# compile without --wave compiles every wave on its own; a rerun is idempotent
rm -rf "$CTX"
run compile 1 demo >/dev/null
grep -qF 'Decision 1' "$B" && ! grep -qF 'Decision 2' "$B" && grep -qF 'Decision 2' "$B2" && ! grep -qF 'Decision 1' "$B2" \
  || die "compile without --wave must compile each wave separately"
[ "$(ls "$CTX" | tr '\n' ' ')" = "roles workers " ] && [ -z "$(find "$CTX/roles" "$CTX/workers" -mindepth 1 -maxdepth 1 ! -name 'wave-*')" ] \
  && [ "$(ls "$CTX/roles/wave-1" | tr '\n' ' ')" = "backend-implementer.md frontend-implementer.md implementer.md reviewer.md " ] \
  || die "context must hold only per-wave roles/ and workers/ directories (no cross-wave view)"
snap >"$CASE/full.snap"
run compile 1 demo --wave all >/dev/null
snap | cmp - "$CASE/full.snap" || die "rerun is not byte-identical"
rm -rf "$CTX" .claude/agents/factory-*.md
run compile 1 demo >/dev/null
snap | cmp - "$CASE/full.snap" || die "a compile from scratch does not reproduce every byte"
grep -rq 'NEVER-INJECT-MARKER' "$CTX" .claude && die "never-inject violated: PRD or progress.md content in a worker or agent file"

# All waves, every implementer role and story: no checklist path or body is injected.
for f in "$CTX"/roles/wave-*/*implementer.md "$CTX"/workers/wave-*/*.md; do
  grep -qE 'review-checklist|CHECKLIST_CONTENT_SENTINEL' "$f" && die "$f leaked checklist context"
done
for f in "$CTX"/roles/wave-*/reviewer.md; do
  grep -qF 'Read `docs/review-checklist.md`' "$f" || die "$f lacks checklist path"
done
grep -rqF 'CHECKLIST_CONTENT_SENTINEL' "$CTX" && die "checklist must be read by path, not inlined"

# budget breach and parser error: exit != 0, nothing written or deleted
cp -r "$SKILL/manifests/roles" "$CASE/tight"
sed_i 's/^budget_tokens: .*/budget_tokens: 50/' "$CASE/tight/reviewer.md"
[ "$(rc node "$COMPILE" compile 1 demo --roles-dir "$CASE/tight")" -eq 1 ] || die "budget breach must exit 1"
node "$COMPILE" compile 1 demo --roles-dir "$CASE/tight" >"$CASE/budget.out" 2>&1 || true
grep -qE 'reviewer [0-9]+/50 tokens' "$CASE/budget.out" || die "budget breach must name role, tokens and budget"
snap | cmp - "$CASE/full.snap" || die "budget breach changed files"
cp "$PLAN1" "$CASE/plan1.bak"
sed_i 's/^| PROJ-1-PRD-1-US-1 | backend | backend-implementer/| PROJ-1-PRD-1-US-1 | backend | data-implementer/' "$PLAN1"
[ "$(rc run compile 1 demo)" -eq 2 ] || die "unsupported Agent Type must exit 2"
grep -qF "$PLAN1: PROJ-1-PRD-1-US-1: unsupported Agent Type" "$CASE/err" || die "parser error must name plan and story"
snap | cmp - "$CASE/full.snap" || die "parser error changed files"
[ "$(rc run check 1 demo)" -eq 2 ] && grep -qF "$PLAN1: PROJ-1-PRD-1-US-1: unsupported Agent Type" "$CASE/err" || die "check must exit 2 for an unassignable story, naming plan and story"
cp "$CASE/plan1.bak" "$PLAN1"

# write error (a file where the workers dir belongs): exit 1, rerun completes
rm -rf "$CTX/workers"; touch "$CTX/workers"
[ "$(rc run compile 1 demo)" -eq 1 ] || die "write error must exit 1"
rm "$CTX/workers"
run compile 1 demo >/dev/null
snap | cmp - "$CASE/full.snap" || die "rerun after a write error is incomplete"

# a rerun is a no-op; compile never touches .claude/settings.json
printf '{"hooks":{"PreToolUse":[]},"env":{"FOO":"1"}}\n' >.claude/settings.json
cp .claude/settings.json "$CASE/settings.before"
run compile 1 demo --wave 1 >/dev/null
for name in PROJ-1-PRD-1-US-1 PROJ-1-PRD-1-US-2.backend PROJ-1-PRD-1-US-2.frontend PROJ-1-PRD-1-US-3; do
  [ -s "$CTX/workers/wave-1/$name.md" ] || die "rerun: $name has no worker file"
done
for role in implementer frontend-implementer backend-implementer reviewer; do
  grep -qF 'Dein vollständiger Auftrag steht in der Datei aus dem Spawn-Prompt' ".claude/agents/factory-$role.md" || die "rerun: $role agent file lacks the path pointer"
done
cmp -s .claude/settings.json "$CASE/settings.before" || die "compile must leave .claude/settings.json alone"
snap >"$CASE/rerun.snap"
run compile 1 demo --wave 1 >/dev/null
snap | cmp - "$CASE/rerun.snap" || die "second compile changed something"
rm .claude/settings.json
run compile 1 demo --wave 1 >/dev/null
[ ! -e .claude/settings.json ] || die "compile created .claude/settings.json"

# show: story file, split suffix, role per wave; 64 lists candidates, 2 when not compiled
run show 1 demo PROJ-1-PRD-1-US-1 | cmp - "$W" || die "show US-ID"
run show 1 demo PROJ-1-PRD-1-US-2.frontend | cmp - "$CTX/workers/wave-1/PROJ-1-PRD-1-US-2.frontend.md" || die "show split suffix"
run show 1 demo --wave 2 backend-implementer | cmp - "$B2" || die "show --wave N role"
for args in "PROJ-1-PRD-1-US-2|PROJ-1-PRD-1-US-2.backend" "backend-implementer|--wave 1 backend-implementer" "PROJ-1-PRD-9-US-1|PROJ-1-PRD-2-US-1" "--wave 1 nobody|--wave 2 reviewer"; do
  [ "$(rc run show 1 demo ${args%%|*})" -eq 64 ] && grep -qF -- "${args#*|}" "$CASE/err" || die "show ${args%%|*}: want 64 listing ${args#*|}"
done
rm "$W"
[ "$(rc run show 1 demo PROJ-1-PRD-1-US-1)" -eq 2 ] && grep -qF 'run compile' "$CASE/err" || die "show of an uncompiled file: want 2 with a compile hint"

# cleanup: deleted story, story moved to another wave, lifted split, deleted wave
run compile 1 demo >/dev/null
sed_i '/^| PROJ-1-PRD-1-US-3 /d; /^## PROJ-1-PRD-1-US-3:/,$d' "$PLAN1"
sed_i 's/^\*\*Split:\*\* `contract`$/**Split:** none/' "$PLAN1"
run compile 1 demo --wave 1 >/dev/null
[ -e "$CTX/workers/wave-1/PROJ-1-PRD-1-US-3.md" ] && die "deleted story left its file"
[ -e "$CTX/workers/wave-1/PROJ-1-PRD-1-US-2.backend.md" ] && die "lifted split left its side files"
[ -e "$CTX/workers/wave-1/PROJ-1-PRD-1-US-2.md" ] || die "lifted split must give one file"
printf '| PROJ-1-PRD-1-US-1 | backend | backend-implementer | sonnet | immediately |\n\n## PROJ-1-PRD-1-US-1: Create invoice\n' >"$CASE/moved"
sed_i 's/^\*\*PRDs involved:\*\* PROJ-1-PRD-2$/**PRDs involved:** PROJ-1-PRD-1, PROJ-1-PRD-2/; /^| PROJ-1-PRD-2-US-1 /r '"$CASE/moved" specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-2-plan.md
sed_i '/^| PROJ-1-PRD-1-US-1 /d; /^## PROJ-1-PRD-1-US-1:/,/^## /{/^## PROJ-1-PRD-1-US-2/!d;}' "$PLAN1"
run compile 1 demo --wave 2 >/dev/null
[ -e "$CTX/workers/wave-2/PROJ-1-PRD-1-US-1.md" ] || die "moved story missing in its new wave"
[ -e "$CTX/workers/wave-1/PROJ-1-PRD-1-US-1.md" ] && die "moved story left its file in the old wave"
mv specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-2-plan.md "$CASE/wave2.bak"
run compile 1 demo --wave 1 >/dev/null
[ -e "$CTX/workers/wave-2" ] || [ -e "$CTX/roles/wave-2" ] && die "deleted wave left its directories"
mv "$CASE/wave2.bak" specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-2-plan.md
restore_plans() { cp "$CASE/plan1.bak" "$PLAN1"; printf '# Wave 2\n\n**PRDs involved:** PROJ-1-PRD-2\n\n## User Stories in this Wave\n\n| US ID | Scope | Agent Type | Complexity | Can start when |\n|---|---|---|---|---|\n| PROJ-1-PRD-2-US-1 | frontend | frontend-implementer | sonnet | immediately |\n\n## PROJ-1-PRD-2-US-1: Export invoices\n**Scope:** frontend\n' >specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-2-plan.md; }
restore_plans

# compile --wave 1 also drops files of stories deleted from plan 2 (and of unknown roles there);
# valid wave-2 files stay untouched (same bytes, same mtime, not regenerated)
PLAN2="specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-2-plan.md"
sed_i 's/^| PROJ-1-PRD-2-US-1 .*/&\
| PROJ-1-PRD-2-US-2 | frontend | frontend-implementer | sonnet | immediately |/' "$PLAN2"
printf '\n## PROJ-1-PRD-2-US-2: Print invoices\n**Scope:** frontend\n' >>"$PLAN2"
run compile 1 demo >/dev/null
[ -e "$CTX/workers/wave-2/PROJ-1-PRD-2-US-2.md" ] || die "second wave-2 story not compiled"
echo stale >"$CTX/roles/wave-2/retired-role.md"
wave2() { find "$CTX/workers/wave-2" "$CTX/roles/wave-2" -type f ! -name 'PROJ-1-PRD-2-US-2.md' ! -name 'retired-role.md' | sort | while IFS= read -r f; do printf '%s %s ' "$f" "$(mtime "$f")"; "${SHA256SUM[@]}" "$f"; done; }
wave2 >"$CASE/wave2.before"
restore_plans
run compile 1 demo --wave 1 >/dev/null
[ -e "$CTX/workers/wave-2/PROJ-1-PRD-2-US-2.md" ] && die "story deleted from plan 2 kept its file after compile --wave 1"
[ -e "$CTX/roles/wave-2/retired-role.md" ] && die "role file without manifest survived in a non-compiled wave"
wave2 | cmp - "$CASE/wave2.before" || die "valid wave-2 files changed during compile --wave 1"
# a role change in plan 2 drops that story's wave-2 file on compile --wave 1; a plan-hash change alone does not
sed_i 's/^| PROJ-1-PRD-2-US-1 .*/&\
| PROJ-1-PRD-2-US-3 | backend | backend-implementer | sonnet | immediately |/' "$PLAN2"
printf '\n## PROJ-1-PRD-2-US-3: Archive invoices\n**Scope:** backend\n' >>"$PLAN2"
run compile 1 demo >/dev/null
wave2() { find "$CTX/workers/wave-2" "$CTX/roles/wave-2" -type f ! -name 'PROJ-1-PRD-2-US-3.md' | sort | while IFS= read -r f; do printf '%s %s ' "$f" "$(mtime "$f")"; "${SHA256SUM[@]}" "$f"; done; }
wave2 >"$CASE/wave2.before"
printf '\n## Post-Wave Notes\nWave 2 shipped.\n' >>"$PLAN2"
run compile 1 demo --wave 1 >/dev/null
[ -e "$CTX/workers/wave-2/PROJ-1-PRD-2-US-3.md" ] || die "a plan-hash change alone removed a wave-2 file"
wave2 | cmp - "$CASE/wave2.before" || die "a plan-hash change alone touched wave-2 files"
sed_i 's/^| PROJ-1-PRD-2-US-3 | backend | backend-implementer/| PROJ-1-PRD-2-US-3 | full-stack | implementer/; s/^\*\*Scope:\*\* backend$/**Scope:** full-stack/' "$PLAN2"
run compile 1 demo --wave 1 >/dev/null
[ -e "$CTX/workers/wave-2/PROJ-1-PRD-2-US-3.md" ] && die "role change in a non-compiled wave left the old-role file"
wave2 | cmp - "$CASE/wave2.before" || die "role change touched the other wave-2 files"
printf 'no header\n' >"$CTX/workers/wave-2/PROJ-1-PRD-2-US-3.md"
run compile 1 demo --wave 1 >/dev/null
[ -e "$CTX/workers/wave-2/PROJ-1-PRD-2-US-3.md" ] && die "worker file without a parseable header survived"
restore_plans

# role change and a new split rewrite the story's files and leave no stale ones; the story size is no budget
run compile 1 demo >/dev/null
workers() { (cd "$CTX/workers" && find . -type f | sort | tr '\n' ' '); }
WORKER_SET="./wave-1/PROJ-1-PRD-1-US-1.md ./wave-1/PROJ-1-PRD-1-US-2.backend.md ./wave-1/PROJ-1-PRD-1-US-2.frontend.md ./wave-1/PROJ-1-PRD-1-US-3.md ./wave-2/PROJ-1-PRD-2-US-1.md "
[ "$(workers)" = "$WORKER_SET" ] || die "unexpected worker file set: $(workers)"
U1="$CTX/workers/wave-1/PROJ-1-PRD-1-US-1.md"
sed_i 's/^| PROJ-1-PRD-1-US-1 | backend | backend-implementer/| PROJ-1-PRD-1-US-1 | full-stack | implementer/; s/^\*\*Scope:\*\* backend → backend-implementer$/**Scope:** full-stack → implementer/' "$PLAN1"
run compile 1 demo --wave 1 >/dev/null
head -1 "$U1" | grep -qF 'role implementer · wave 1' && sections "$U1" "+$T_DS" "+$T_SEC" || die "role change did not rewrite the story file"
sed_i 's/^\*\*Scope:\*\* full-stack → implementer$/&\
**Split:** `contract`/' "$PLAN1"
run compile 1 demo --wave 1 >/dev/null
[ -e "$U1" ] && die "a newly split story kept its unsplit file"
head -1 "$CTX/workers/wave-1/PROJ-1-PRD-1-US-1.frontend.md" | grep -qF 'role frontend-implementer' && [ -e "$CTX/workers/wave-1/PROJ-1-PRD-1-US-1.backend.md" ] || die "new split gave no side files"
cp "$CASE/plan1.bak" "$PLAN1"
run compile 1 demo --wave 1 >/dev/null
[ "$(workers)" = "$WORKER_SET" ] \
  || die "restoring the plan left stale or missing files: $(workers)"
sections "$U1" "-$T_DS" "+$T_SEC"
awk 'BEGIN { for (i = 0; i < 3000; i++) print "A long implementation note in the slice, counted as story tokens, never as role budget." }' >>"$PLAN1"
run compile 1 demo --wave 1 >"$CASE/big.out" && grep -qE 'PROJ-1-PRD-1-US-3 \(implementer, story [0-9]{4,} tokens\)' "$CASE/big.out" || die "a large story must compile and report its tokens (no story budget)"
restore_plans

# one story ID in two wave plans: compile (even --wave N), check and show exit 2 before any change
run compile 1 demo >/dev/null
snap >"$CASE/dup.snap"
PLAN2="specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-2-plan.md"
cp "$PLAN2" "$CASE/plan2.bak"
sed_i 's/PROJ-1-PRD-2-US-1/PROJ-1-PRD-1-US-1/g; s/^\*\*PRDs involved:\*\* PROJ-1-PRD-2$/**PRDs involved:** PROJ-1-PRD-1/' "$PLAN2"
for args in "compile 1 demo --wave 1" "check 1 demo" "show 1 demo PROJ-1-PRD-1-US-1"; do
  [ "$(rc run $args)" -eq 2 ] && grep -qF "PROJ-1-PRD-1-US-1 is a story in two wave plans: $PLAN1 and $PLAN2" "$CASE/err" \
    || die "$args: duplicate story across waves must exit 2 naming ID and both plans"
done
snap | cmp - "$CASE/dup.snap" || die "duplicate story across waves changed files"
cp "$CASE/plan2.bak" "$PLAN2"

# CRLF plan (with a fenced ## line) and CRLF architecture compile like LF
printf '\n```md\n## not a story heading\n```\n' >>"$PLAN1"
sed_i $'s/$/\r/' "$PLAN1" "$P/3-4_plan/PROJ-1-architecture.md"
run compile 1 demo --wave 1 >/dev/null || die "CRLF plan failed to compile"
bash "$ROOT/skills/beerfac_factory/scripts/factory" render slice "$PLAN1" PROJ-1-PRD-1-US-3 >"$CASE/slice.out"
sed '1,/^## Your Story$/d' "$CTX/workers/wave-1/PROJ-1-PRD-1-US-3.md" | tail -n +2 | cmp - "$CASE/slice.out" || die "CRLF story part is not the slice byte for byte"
grep -qF 'Decision 1: Server-side totals' "$B" || die "CRLF architecture lost its decisions"
restore_plans; cp "$CASE/arch.keep" "$P/3-4_plan/PROJ-1-architecture.md"

# a manifest name becomes a file name: anything but ^[a-z][a-z0-9-]*$ is refused
cp -r "$SKILL/manifests/roles" "$CASE/badname"
sed_i 's|^name: reviewer$|name: ../reviewer|' "$CASE/badname/reviewer.md"
[ "$(rc node "$COMPILE" compile 1 demo --roles-dir "$CASE/badname")" -eq 1 ] && grep -qF "manifest name '../reviewer'" "$CASE/err" \
  || die "invalid manifest name must exit 1"

# Local manifests cannot bypass reviewer-only routing.
cp -r "$SKILL/manifests/roles" "$CASE/leaky"
for role in implementer frontend-implementer backend-implementer; do
  cp "$SKILL/manifests/roles/$role.md" "$CASE/leaky/$role.md"
  sed_i 's/^inject:$/&\
  - review-checklist/' "$CASE/leaky/$role.md"
  [ "$(rc node "$COMPILE" compile 1 demo --roles-dir "$CASE/leaky")" -eq 2 ] && grep -qF 'review-checklist is reserved for reviewers' "$CASE/err" || die "$role accepted checklist injection"
  cp "$SKILL/manifests/roles/$role.md" "$CASE/leaky/$role.md"
done

# missing plan wave, plan without a story, missing plan folder: exit 2
[ "$(rc run compile 1 demo --wave 9)" -eq 2 ] || die "unknown wave must exit 2"
printf '# Wave 3\n\n**PRDs involved:** PROJ-1-PRD-1\n' >specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-3-plan.md
[ "$(rc run compile 1 demo)" -eq 2 ] || die "plan without a story must exit 2"
rm specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-3-plan.md
# Agent Type table with head and separator but no rows, and no story section: exit 2, nothing written
run compile 1 demo >/dev/null
snap >"$CASE/empty.snap"
printf '# Wave 3\n\n**PRDs involved:** PROJ-1-PRD-1\n\n## User Stories in this Wave\n\n| US ID | Scope | Agent Type | Complexity | Can start when |\n|---|---|---|---|---|\n' >specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-3-plan.md
for args in "compile 1 demo" "compile 1 demo --wave 1" "check 1 demo"; do
  [ "$(rc run $args)" -eq 2 ] && grep -qF 'PROJ-1-wave-3-plan.md' "$CASE/err" && grep -qiF 'no story' "$CASE/err" \
    || die "$args: empty story table must exit 2 naming the plan"
done
snap | cmp - "$CASE/empty.snap" || die "empty story table changed files"
rm specs/PROJ-1-demo/3-4_plan/PROJ-1-wave-3-plan.md
mkdir -p specs/PROJ-3-noplan
[ "$(rc run compile 3 noplan)" -eq 2 ] || die "missing plan folder must exit 2"

# project-local manifests win; the old preamble or an implementer without design system exits 2
mkdir -p templates/roles
cp "$SKILL"/manifests/roles/*.md templates/roles/
node "$COMPILE" compile 1 demo --wave 1 >/dev/null || die "unchanged local manifests rejected"
sed_i 's/^Your story and its ACs are in the `## Your Story` section of this$/Your US, ACs, and tasks arrive in the spawn prompt from the orchestrator./' templates/roles/frontend-implementer.md
snap >"$CASE/before.snap"
[ "$(rc node "$COMPILE" compile 1 demo --wave 1)" -eq 2 ] && grep -qF 'templates/roles/frontend-implementer.md' "$CASE/err" || die "old local preamble: want 2 naming the file"
[ "$(rc node "$COMPILE" check 1 demo)" -eq 2 ] || die "check must report the old local preamble"
"${SHA256SUM[@]}" templates/roles/*.md >"$CASE/stale-roles.sha"
run check 1 demo >"$CASE/installed-check.out" || die "pre-P0 installed-role check must bypass stale local roles"
grep -q '^wave 2:' "$CASE/installed-check.out" || die "installed-role check must cover every wave"
"${SHA256SUM[@]}" -c "$CASE/stale-roles.sha" >/dev/null || die "pre-P0 check changed local roles"
cp "$SKILL"/manifests/roles/*.md templates/roles/
node "$COMPILE" check 1 demo >/dev/null || die "post-sync default check must accept the six current project roles"
snap | cmp - "$CASE/before.snap" || die "manifest error changed files"
cp "$SKILL/manifests/roles/frontend-implementer.md" templates/roles/
# Retired heading references must fail before writing mismatched worker files.
sed_i 's/## Your Story/## Deine Story/g' templates/roles/frontend-implementer.md
snap >"$CASE/before.snap"
[ "$(rc node "$COMPILE" compile 1 demo --wave 1)" -eq 2 ] && grep -qF 'retired German story heading' "$CASE/err" || die "old heading must request a manifest refresh"
snap | cmp - "$CASE/before.snap" || die "old heading error changed files"
cp "$SKILL/manifests/roles/frontend-implementer.md" templates/roles/
sed_i '/^  - design-system$/d' templates/roles/implementer.md
[ "$(rc node "$COMPILE" compile 1 demo --wave 1)" -eq 2 ] && grep -qF 'design-system' "$CASE/err" || die "local implementer without design system: want 2"
rm -rf templates

# check: compiles every wave in memory, writes nothing, exits 1 on a breach
rm -rf specs/PROJ-1-demo/context
cp specs/PROJ-1-demo/logs/events.jsonl "$CASE/events.before"; cp specs/PROJ-1-demo/5_progress/context-load.json "$CASE/load.before"
run check 1 demo >"$CASE/check.out" || die "check failed on a fitting PROJ"
cmp -s specs/PROJ-1-demo/logs/events.jsonl "$CASE/events.before" && cmp -s specs/PROJ-1-demo/5_progress/context-load.json "$CASE/load.before" || die "check must record no telemetry"
grep -q '^wave 2:' "$CASE/check.out" || die "check must cover every wave"
[ -e specs/PROJ-1-demo/context ] && die "check must not write"
[ "$(rc node "$COMPILE" check 1 demo --roles-dir "$CASE/tight")" -eq 1 ] && grep -qE 'reviewer [0-9]+/50 tokens' "$CASE/err" || die "check must exit 1 on a budget breach naming the role"

# The header must cover real story sections before it can filter decisions.
PLAN="$P/3-4_plan/PROJ-1-wave-1-plan.md"
cp "$PLAN" "$CASE/plan.bak"
for header in '**PRDs involved:** PROJ-1-PRD-2' '**PRDs involved:**' ''; do
  printf '# Wave 1\n\n%s\n\n## User Stories in this Wave\n\n| US ID | Scope | Agent Type | Complexity | Can start when |\n|---|---|---|---|---|\n| PROJ-1-PRD-1-US-1 | full-stack | implementer | sonnet | immediately |\n\n## PROJ-1-PRD-1-US-1: Create invoice\n' "$header" >"$PLAN"
  for command in 'compile 1 demo --wave 1' 'check 1 demo'; do
    if run $command >"$CASE/prds.out" 2>&1; then die "$command accepted a header omitting PRD-1"; fi
    grep -qF 'PRDs involved' "$CASE/prds.out" && grep -qF 'PRD-1' "$CASE/prds.out" \
      || die "missing PRD rejection must identify the header and omitted PRD"
  done
done
cat >"$PLAN" <<'PLAN'
# Wave 1
**PRDs involved:** PROJ-1-PRD-1, PROJ-1-PRD-2

## User Stories in this Wave

| US ID | Scope | Agent Type | Complexity | Can start when |
|---|---|---|---|---|
| PROJ-1-PRD-1-US-1 | full-stack | implementer | sonnet | immediately |
| PROJ-1-PRD-2-US-2 | full-stack | implementer | sonnet | immediately |

## PROJ-1-PRD-1-US-1: Create invoice
## PROJ-1-PRD-2-US-2: Export invoices
````markdown
## PROJ-1-PRD-3-US-1: Example only
```not-a-closing-fence
## PROJ-1-PRD-4-US-1: Still an example
````
~~~markdown
## PROJ-1-PRD-5-US-1: Another example
~~~
PLAN
run compile 1 demo --wave 1 >/dev/null
grep -qF 'Decision 1: Server-side totals' "$B" && grep -qF 'Decision 2: Export queue' "$B" \
  || die "complete mixed-PRD header must include both decisions"
run check 1 demo >/dev/null 2>&1 || die "check rejected a complete header or counted fenced examples"
cp "$CASE/plan.bak" "$PLAN"

# malformed items fail loudly instead of vanishing from (or corrupting) the file
A="$P/3-4_plan/PROJ-1-architecture.md"
cp "$A" "$CASE/arch.bak"
rejects() { # sed-expression reason
  cp "$CASE/arch.bak" "$A"; sed_i "$1" "$A"
  if run check 1 demo >/dev/null 2>&1; then die "accepted: $2"; fi
}
rejects '/^\*\*Summary:\*\* Exports run/d' "decision without Summary"
rejects 's/^### Decision 2: Export queue/### Decision 2 — Export queue/' "malformed decision heading"
rejects 's/^\*\*Affects:\*\* PRD-2$/**Affects:** PRD-2\
**Affects:** PRD-1/' "doubled Affects line"
rejects 's/^\*\*Affects:\*\* PRD-2$/**Affects:** US-4 (exports)/' "Affects without a PRD"
rejects 's/^\*\*Affects:\*\* PRD-2$/**Affects:** PRD-9/' "Affects reaching no wave"
rejects '/^### Flow 1/d' "key flow content without a Flow item"
cp "$CASE/arch.bak" "$A"

# Explicit document validation rejects mixed Affects grammar; the compiler matches tokens without re-validating.
node --input-type=module - "$ROOT" "$A" <<'JS'
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
const { validateArchitecture } = await import(pathToFileURL(`${process.argv[2]}/skills/beerfac_3_architecture/scripts/validate-architecture.mjs`));
const text = readFileSync(process.argv[3], "utf8").replace("- PROJ-1-PRD-1: invoices", "- PROJ-1-PRD-1: invoices\n- PROJ-1-PRD-2: exports");
const prds = ["PROJ-1-PRD-1", "PROJ-1-PRD-2"];
validateArchitecture(text, process.argv[3], prds);
assert.throws(() => validateArchitecture(text.replaceAll("**Affects:** PRD-2", "**Affects:** PRD-2, all"), process.argv[3], prds), /all alone/);
JS
sed_i 's/^\*\*Affects:\*\* PRD-2$/**Affects:** PRD-2, all/' "$A"
run check 1 demo >/dev/null || die "compiler must match Affects tokens without re-validating"
cp "$CASE/arch.bak" "$A"

# an architecture without Summary lines is refused, nothing written
sed_i '/^\*\*Summary:\*\*/d' "$P/3-4_plan/PROJ-1-architecture.md"
snap >"$CASE/nosummary.snap"
[ "$(rc run compile 1 demo)" -eq 2 ] && grep -qF 'no **Summary:** lines' "$CASE/err" || die "architecture without Summary lines must exit 2"
snap | cmp - "$CASE/nosummary.snap" || die "refused architecture changed files"
cp "$CASE/arch.bak" "$P/3-4_plan/PROJ-1-architecture.md"

# Telemetry never blocks a compile: an unwritable event log only warns (strict: exit 1, the context is written all the same).
rm -rf specs/PROJ-1-demo/context specs/PROJ-1-demo/logs; touch specs/PROJ-1-demo/logs
FACTORY_LOG_STRICT=0 run compile 1 demo >/dev/null 2>"$CASE/err" || die "a failing event log must not fail the compile"
grep -qF 'warning: event not recorded' "$CASE/err" && [ -s "$CTX/workers/wave-1/PROJ-1-PRD-1-US-1.md" ] || die "non-strict: warn and compile"
rm -rf "$CTX"
[ "$(rc run compile 1 demo)" -eq 1 ] && grep -qF 'context.compiled not recorded' "$CASE/err" && [ -s "$CTX/workers/wave-1/PROJ-1-PRD-1-US-1.md" ] || die "strict: exit 1 after writing the context"
rm specs/PROJ-1-demo/logs

echo "compile-context-bundles: ok"
