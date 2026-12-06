---
name: beerfac_plan-implementation
description: "Create wave-based implementation plans (one plan file per wave), wave-gate-config.json, and optional api-contracts.md from the PROJ architecture and PRDs. Use when: (1) the PROJ architecture is approved and PRDs exist, (2) user stories across PRDs need to be grouped into parallel execution waves, (3) before any code is written. Not for: high-level design (use beerfac_architecture), requirements gathering, or direct implementation."
---

# Plan Implementation (Step 4)

Turn the PROJ architecture and PRDs into **one plan file per wave** (`3-4_plan/PROJ-<X>-wave-<N>-plan.md`), `3-4_plan/wave-gate-config.json`, and optional `api-contracts.md`. A wave groups independent user stories (possibly across PRDs) whose prerequisites are complete. Plans state **WHAT** and in what order; workers derive **HOW** (DRY, YAGNI, TDD, frequent commits).

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Every artifact path below lives inside it, one `PROJ-<X>-<theme>/` folder per PROJ; if omitted, ask which PROJ to use instead of guessing. Commit artifacts there (`git -C <projects> …`), apart from code.

## Core Rules

- **English artifacts:** Write all newly authored artifacts (plans, configs, contracts, findings, prompts) in English; converse in the user's language. Preserve identifiers, paths, verbatim source evidence, and required product UI/localization language. Before CP1 approval, return non-English canonical PRD ACs to `beerfac_write-prd` for an approved English revision before verbatim copying (external received ACs stay in their source language as immutable quoted evidence). On resume after CP1 is sealed, preserve approved PRD/plan ACs verbatim; a newer language policy alone must not reopen approval (change sealed ACs only via explicit user-authorized revision + owning review, never silent translation).
- **Behaviour, not code:** Give exact file paths and observable behaviour with concrete inputs/outputs (e.g., "reject empty X with 400 and message Y"). No pre-written test, implementation, or literal SQL/DDL code — cite `migration-design.md` by decision. Keep each task body ≤ 55 non-blank lines; never include narrated-diff text (`Post-cross-review`, `an earlier draft`). ACs must be deterministically verifiable for the wave gate's verification loop.
- **Source-of-truth boundaries:** Cite architecture decisions by ID (`per architecture Decision 4`) without restating rationale. Never silently alter PRDs, architecture, or received external files — return defects to their owning skill (`beerfac_write-prd`, `beerfac_architecture`, `beerfac_handoff-refinement`, or `beerfac_review-reconcile`) and its cross-review.
- **Current PROJ only (sibling PROJs):** Plan only the current PROJ's stories. Sibling PROJs are prerequisites, external contracts, or future dependents — never plan waves for them. Respect cross-PROJ prerequisites: if a prerequisite sibling is incomplete, mark dependent stories blocked and do not plan those waves. Shared design language may be referenced, but UI tasks map to current-PROJ PRDs and mockups.
- **Session boundary:** Finish validation, cross-review, and blocker reporting in this session, then stop (never auto-invoke Step 5; `/compact` is not a new session; write no separate session-context file). End with a copyable start prompt naming the next skill, PROJ, input paths, and any blockers.

## Inputs & Preconditions

Under `<projects>/PROJ-<X>-<theme>/` (plus `agent.md` in the code repo):

| Source | Owns |
|---|---|
| `3-4_plan/PROJ-<X>-architecture.md` | repositories touched, current-system fit per PRD, cross-cutting decisions, dependencies, release plan |
| `2_PRDs/PROJ-<X>-PRD-*.md` (or `external-handoff.json`) | user stories and ACs |
| `1d_prototypes/implementation-handoff.md` (UI PROJs with prototypes) | project mode, reuse, new component candidates, tokens, interaction contract, mockup tolerance (compact-track fallback: PRD `UI Implementation Notes`) |
| `3-4_plan/PROJ-<X>-migration-design.md` (if present) | migration SQL/trigger detail — cite by decision, never copy |
| `src/features/<feature>/agent.md` (code repo, if present) | feature gotchas to carry into tasks |

**Structure gates (mandatory before planning):**

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check prds <projects>/PROJ-<X>-<theme>/2_PRDs
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check architecture \
  <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md \
  <projects>/PROJ-<X>-<theme>/2_PRDs
```

Failure blocks planning; return malformed inputs to the owning skill + review, then re-run. Older documents require explicit correction of missing fields — no auto-rewrite or bypass.

**UI component registry:** For any UI work (`frontend.routes` or `frontend-implementer`), regenerate `docs/components.md` first — even on greenfield (writes an empty registry):

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory render registry
# nested app root: bash @SKILLS_HOME@/beerfac_factory/scripts/factory render registry <app> --out docs/components.md
```

Fix undocumented components in code, never by editing `docs/components.md`.

### External handoff mode (when `external-handoff.json` exists)

- Read [the receiving input contract](../beerfac_2e_handoff-refinement/references/input-contract.md) first; use its resolved inventory instead of `2_PRDs/` in gates and cross-review (never pass an absent `2_PRDs/` glob; follow `beerfac_cross-review`'s external-ground-truth rules).
- Never rewrite received files: route product gaps and missing/mis-split engineering stories to `beerfac_handoff-refinement` (not `beerfac_write-prd`), and product-owned revisions to `beerfac_review-reconcile`.
- Preserve source IDs and verbatim AC text (using ```` ```external-ac ```` blocks when needed per the input contract); use inventory local story/AC aliases and keep `ENG-AC-*` separately identified.
- Plan only this repo's assigned scope. Record pinned external dependencies, ownership, integration tests, and release ordering; verify aggregate source coverage in the coordination location rather than duplicating every product requirement into every repo. Carry approved responses and engineering constraints into worker context.
- Optional declared engineering stories use `PROJ-<X>-ENG-US-<N>` with `ENG-AC-*` criteria and normal task/test/gate mappings in the same wave graph. Keep a technical task inside its product story when it has no independently verifiable outcome.
- New or changed inputs invalidate affected plans, reviews, and compiled contexts — reconcile and rerun gates before handoff. Existing linear plans need no new manifest or re-approval.

## Workflow

### 1. Extract stories

- Extract every story and AC verbatim: `PROJ-<X>-PRD-<Y>-US-<Z>` and `PROJ-<X>-PRD-<Y>-US-<Z>-AC-<N>` (`<N>` = PRD AC number; never renumber).
- Copy each AC verbatim starting after `- [ ] AC-<N>:`. Multi-line ACs run until the next AC, heading, `---`, or label line (`**Smoke Test:**`, etc.); indented code blocks stay inside the AC. `factory check plan` compares against `2_PRDs/` (ignoring only line endings, trailing spaces, and trailing blank lines; legacy projects without `2_PRDs/` print a note and skip comparison).
- Fix wrong ACs in `beerfac_write-prd`, never in the plan. Inspect the codebase for files, patterns, and conventions.

### 2. Build the dependency graph and waves

- Build one cross-PRD dependency graph; a wave = stories with no mutual dependency whose prerequisites are done. Put the dependency analysis into Wave 1's plan as a reference.
- **Vertical stories:** Every story yields one independently verifiable outcome across all needed layers (schema/API/UI are tasks, not separate stories; backend-only/enabling stories qualify when their contract is testable). Return stories without a standalone outcome to `beerfac_write-prd` (+ cross-review, then re-check architecture).
- **Wide migrations** without a vertical slice: use `expand → migrate (bounded batches, explicit blocking edges) → contract`. Missing stage stories/ACs → `beerfac_write-prd` (never invent plan-only stories). Every wave must pass AC + regression gates — if intermediate waves cannot stay green, return to `beerfac_architecture` (+ cross-review); never waive gates.
- **Plans are the wave shape:** `beerfac_implementing` (Step 5) reads `## User Stories in this Wave` and `## Execution` via `factory render slice` (and JSON via `factory check plan --stories <plan>`). Never copy the wave shape into another file.

### 3. Author wave plans (and `api-contracts.md`)

Each task = one testable, committable unit of behaviour under its story. Put foundational work (schema, routing) in the earliest story that needs it. Save to `3-4_plan/PROJ-<X>-wave-<N>-plan.md`:

````markdown
# PROJ-<X> Wave <N> Implementation Plan

**Goal:** [one sentence]
**Architecture Reference:** `3-4_plan/PROJ-<X>-architecture.md`
**PRDs involved:** PROJ-<X>-PRD-1, PROJ-<X>-PRD-2, …

## Wave Position
- **Previous waves:** Wave <N-1> — [completed / in progress]
- **Next waves:** Wave <N+1>, … (depend on this wave)

## User Stories in this Wave

| US ID | Scope | Agent Type | Complexity | Can start when |
|---|---|---|---|---|
| PROJ-<X>-PRD-1-US-1 | backend | backend-implementer | sonnet | immediately |
| PROJ-<X>-PRD-2-US-1 | backend | backend-implementer | opus (migration) | immediately |

## Execution
- **Mode:** `parallel` | `sequential`
- **Runtime constraints:** `none` | [shared process / external mutable service / test harness, and its owner]

---

## PROJ-<X>-PRD-1-US-1: [verbatim from PRD]
**Scope:** backend → backend-implementer
**Split:** `none` | `contract` | `fan-out` [+ disjoint file sets when not `none`]

**Acceptance Criteria:**
- [ ] PROJ-<X>-PRD-1-US-1-AC-1: [exact PRD wording]

**Smoke Test:** (frontend/full-stack only)
- Route: `/path`
- Verify: "[what agent-browser checks]"

**UI Implementation Notes:** (frontend/full-stack only)
- Project mode: greenfield | brownfield | hybrid
- Mockup reference: [screen/source + preview location from implementation-handoff.md]
- Selected direction: [from Wireframing / handoff]
- Reuse: [handoff + `docs/components.md`]
- Create new: [candidates + one-line justification]
- Design tokens: [tokens/fonts/spacing to preserve]
- Interaction contract: [panels/modals/drawers/tabs/states/responsive]
- Implementation tolerance: existing app components and tokens beat mockup approximations; keep the selected layout direction.

### Task PROJ-<X>-PRD-1-US-1-T1: [Component Name]
**Fulfills:** PROJ-<X>-PRD-1-US-1-AC-1

**Files:**
- Create: `exact/path/to/file.ts`
- Modify: `exact/path/to/existing.ts`
- Test: `tests/exact/path/to/test.ts`

**Gate commands:**
- `PROJ-<X>-PRD-1-US-1-AC-1`: `npm test -- tests/exact/path/to/test.ts`

**What to build:** [1-2 sentences, observable behaviour, concrete inputs/outputs]

**Components:** (UI tasks only)
- Reuse: [from registry]
- Create new: [name — semantic neighbours checked and why none fit, e.g. `PriceBadge — Badge is status-only, Chip is interactive; no monetary primitive`]

**UI handoff constraints:** (UI tasks only)
- Follow: [handoff interaction/tokens/reuse notes]
- May approximate: [non-pixel-perfect details]
- Must not change without user approval: [layout direction / interaction container]

**TDD cycle:**
- RED: test that [observable behaviour]
- GREEN: implement [minimal thing]
- REFACTOR: [concern, or "standard cleanup"]
- COMMIT: `feat(PROJ-<X>-PRD-1): implement [task name]`

> ⚠️ **Gotcha:** [only from agent.md]

### Post-Wave Notes (reserved for documentation harvest)
- Deviations from plan: —
- Surprising gotchas: —
- New dependencies: —
````

#### Wave & story metadata

- **`PRDs involved`:** Machine-read by the context compiler for `Affects` filtering; list every PRD owning a story in the wave.
- **`Complexity`:** Step 5 selects the worker model: `sonnet` default (CRUD, forms, standard UI/routes/services, test refactors, polish); `opus` for architecture-sensitive work (state machines, concurrency, cross-feature contracts, DB migrations, auth/session, money, crypto) — note the reason when non-obvious. No `haiku`.
- **`Agent Type`:** Canonical names only — `implementer` (full-stack), `frontend-implementer`, `backend-implementer` — one per story (no `A then B` or `A + B`; use `Split: contract` for backend + frontend). One table row per story; table `Scope`, `**Scope:** → agent`, and `**Split:**` must agree (`contract` contradicts single-sided `frontend`/`backend`). Missing, duplicate, or unsupported entries exit 2 in context check/compile.
- **`Split`:** `none`, `contract` (backend + frontend workers against `api-contracts.md`), or `fan-out` (same-shaped units over disjoint files, parallelized after the first unit).
- **UI stories/tasks:** Frontend/full-stack stories need `Smoke Test` + `UI Implementation Notes`; UI tasks need explicit `Components` + `UI handoff constraints` (never raw mockup interpretation).
- **`Post-Wave Notes`:** Stay empty (`beerfac_documentation` fills them after QA).
- **`Commits`:** `feat(PROJ-<X>-PRD-<Y>): implement [task name]` (`Y` = story's PRD).

#### Architecture & platform alignment

- **Libraries:** Match architecture `## Dependencies` (package, existing code, or platform feature) in `GREEN`; plan hand-built code only where recorded. Uncovered generic capability → `beerfac_architecture`.
- **Current system:** Extend parts in `## Implementation on the Current System` (never a parallel one) within `## Repositories Touched`. Where `decoupled`, keep new code in the named module/service and edit existing code only at the named contract. Violations → `beerfac_architecture`.
- **Release Plan:** Every `code` step in `## Release Plan` lands in the earliest needing story's task and is cited in `**What to build:**` as `Release Plan R<n>` (multiple: `Release Plan R1, R2`); `factory check plan` fails on uncited `code` steps. Non-`code` phases go to the PR body via `factory render pr`. Unassignable `code` step → `beerfac_architecture`.
- **Platform authority:** Every deployment/platform value (region, runtime, API feature, env setting) names the platform query, CLI, or deployment response that validates it. Mutating commands (e.g., `config:push`) are not verification without read-back and comparison.

#### Execution mode & isolation

- **Execution mode:** `parallel` only with no dependency **and** no shared runtime hazard; `sequential` when contending on dev server/port, hosted DB/mutable service, browser profile, cache, or shared harness. Name the owner in `Runtime constraints`; keep file contact in cross-US notes. `Execution` (not `Can start when`) governs concurrent dispatch.
- **DB/browser isolation:** State the real fixture namespace and lock layer. Prefer run/scenario/retry-scoped projects and row IDs over one shared mutable fixture where RLS, global state, and teardown allow. Remote browser fixtures are committed and cleaned up (never hidden in an outer rollback). Plan a small isolation proof before parallelizing a shared harness. Independent lifecycles may use `factory worktree with-shared-lock --shared`; migrations/resets and overlapping fixtures stay exclusive on the same lock file. Budget lock wait separately from test time; measure browser startup before proposing session reuse (see `beerfac_implementing`'s `references/worker-lifecycle.md`).

#### `api-contracts.md`

Write `<projects>/PROJ-<X>-<theme>/api-contracts.md` whenever any story uses `Split: contract` or parallel stories share an interface. Add one `## Wave <N>: <interface>` section per wave (request/response shape, implementer, consumer, error cases; no code). The context compiler injects only sections whose heading names the running wave.

### 4. Write `wave-gate-config.json`

Write `3-4_plan/wave-gate-config.json` per [references/wave-gate-config.md](references/wave-gate-config.md); the validator enforces structure. `coderabbit` is opt-in and off by default — set `coderabbit: { "enabled": true }` only on explicit user request, never automatically.

### 5. Validate and self-review

Run both validators (failure blocks cross-review and handoff; re-run after every edit):

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check plan \
  <projects>/PROJ-<X>-<theme>/3-4_plan
bash @SKILLS_HOME@/beerfac_factory/scripts/factory render context check <X> <theme> --roles-dir @SKILLS_HOME@/beerfac_5_implementing/manifests/roles
```

- `factory check plan` validates structure, AC↔task↔command↔test mapping, exact PRD AC wording, 55-line cap, no SQL/DDL, `Release Plan` citations, and no narrated-diff text.
- `factory render context check` compiles all waves in memory (writes nothing). Pre-P0 uses installed roles via `--roles-dir` (project roles may await sync); a green installed-role check does **not** authorize implementation until P0 reconciles sync conflicts and passes without `--roles-dir`.
- Exit `1` = P0 token budget exceeded (tighten `Summary`/verbatim sections or move a PRD while architecture is open); exit `2` = role-assignment error. Malformed decisions, key flows, or unreferenced `Affects` PRDs → `beerfac_architecture`.

Fresh-eyes checklist:

1. No TBD/TODO; concrete inputs/outputs in every `What to build`; tasks < 1h.
2. Vertical outcomes; wide migrations keep intermediate waves green.
3. **Story size:** One story = one worker (tasks don't parallelize inside a story). ~2× siblings or >~6 tasks → own wave or valid `Split` (`contract` + `api-contracts.md`, or `fan-out` + disjoint files); still too big → split in `beerfac_write-prd` (+ cross-review), then replan.
4. Accurate file paths, valid wave/cross-PROJ ordering, and same-wave shared-file flags.
5. UI tasks check `Reuse:`/`Create new:` against fresh `docs/components.md` naming semantic neighbours (Badge/Chip/Tag, Card/Panel, Drawer/Sheet); UI stories/tasks have `Smoke Test`, `UI Implementation Notes`, and `UI handoff constraints`.
6. Complete `Execution`, `**PRDs involved:**`, empty `Post-Wave Notes`, and `Platform authority` read-backs.

Fix plan-only issues inline and re-validate; return PRD/architecture defects to their owning skill + cross-review before regenerating.

### 6. Cross-review (automatic)

Immediately after validation passes, in the same turn and without asking, review the **complete** set:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review plan <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-wave-*-plan.md \
    <projects>/PROJ-<X>-<theme>/3-4_plan/wave-gate-config.json \
    <projects>/PROJ-<X>-<theme>/api-contracts.md \
  --ground-truth <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md \
    <projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-*.md docs/GUIDELINES.md \
<!-- only:claude,codex -->
  --author-provider <current-writer> --persist --round 1
<!-- /only -->
<!-- only:antigravity -->
  --author-provider antigravity --author-model "<session-model>" --persist --round 1
<!-- /only -->
```

- External handoff mode: replace `2_PRDs/` with `external-handoff.json` and referenced scoped baseline/response/engineering inputs per `beerfac_cross-review`.
- Drop non-existent paths (missing files fail). If the context cap rejects input, drop ground truth before any wave plan and tell the user.
- Reconcile/re-review through round 3 while findings remain (stop early when clean). Escalate remaining Critical/High before execution; ask only about unresolved product decisions. Manual extra rounds are unlimited.
- `--persist` is required for CP1's fast path (`.cross_review[]` in `state.json` + ledger).

### 7. Hand off to Step 5 (`beerfac_implementing`)

Present waves, stories per wave, execution mode, and cross-review result. Do **not** ask for approval — CP1 approves architecture and plans together (auto-approving when both cross-reviews are clean), and the session boundary adds no new gate. Report a blocker (owning skill + issue) only if Critical/High remain after round 3, a product decision is open, a PRD/architecture handback is unresolved, or the user wants to review first.

Say once, include the copyable start prompt, and **end the turn**:

> Plans complete in `<projects>/PROJ-<X>-<theme>/3-4_plan/` (wave plans + `wave-gate-config.json`). Open a new session, then `/beerfac_5_implementing`: it runs CP1 and P0 (branch + preflight) through the Step 5 subskills; the setup subskill installs the gate scripts and preflights `jq`, `coderabbit` (when `coderabbit.enabled=true`), and browser tooling in the PROJ worktree. Quality Gate and QA follow the last wave automatically.
>
> Once P0 is done, Step 5 asks whether to run P5 to a PR unattended or continue interactively.

```text
/beerfac_5_implementing PROJ-<X>-<theme>
Inputs:
- <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md
- <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-wave-*-plan.md
- <projects>/PROJ-<X>-<theme>/3-4_plan/wave-gate-config.json
- <projects>/PROJ-<X>-<theme>/api-contracts.md (if present)
Blockers: none (or list any unresolved blockers and their owning skill)
```

## Git Commit

`docs(PROJ-<X>): Add wave-<N> implementation plan` — one per wave file, or all together.

Legacy PROJ folders: see `beerfac_0_guide/references/legacy-layout.md`.
