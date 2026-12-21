# Debt Collector: Tests — Promote Mode

Promote turns a user-selected, **large or architectural test-infrastructure** opportunity from `<projects>/_debt-collector-tests/TDEBT-.../` directly into an architecture-ready PROJ (`0_context/seed.md` + validated `2_PRDs/PROJ-<X>-PRD-*.md`), skipping `beerfac_concept` and handing off to `beerfac_architecture` (Step 3).

**Hard rules in Promote Mode:**
- Never edit production code, tests, test configs, schemas, package files, or `docs/`.
- Author all newly created PROJ artifacts (`0_context/seed.md`, `2_PRDs/PROJ-<X>-PRD-*.md`) in English; converse with the user in their language. Preserve identifiers, file paths, and verbatim evidence.
- Never write `state.json` or `findings.json` manually; use `factory state` and `factory findings` / `factory review`.
- Never auto-invoke `beerfac_architecture` or `/compact` at the end; stop at the session boundary with a copyable start prompt.

---

## Step 1 — Validate Selection & Test-Architecture Boundary

1. Locate the target run folder under `<projects>/_debt-collector-tests/TDEBT-.../`. If the user did not specify one and multiple runs exist, list them and ask which run to promote from.
2. Read the run's source files:
   - `debt-collector-report.md`
   - `pipeline-input.md` (when present)
   - `orientation.md`
   - `baseline.md`
   - `adr-candidates.md`
   - `fitness-functions.md`
   - `evidence-index.md`
3. Confirm which Opportunity `<N>` (or cohesive bundle of closely coupled opportunities) the user selected, and propose a short kebab-case `<theme>` slug for the new PROJ (e.g., `e2e-db-isolation`, `test-runner-migration`).
4. **Product-behavior & scope gate:** Verify `Product behavior change: none (test-only)` or `Product behavior change: none (test-architecture)` on every selected opportunity, with no unapproved production-code changes and no product-bug fix bundled in.
   - If the opportunity alters observable user behavior, UI flows, or product acceptance criteria (or depends on unresolved product/AC ambiguity), **stop promotion immediately** (do not allocate a PROJ number or write PRDs). Ask the user whether to:
     - **(a)** route it to `beerfac_concept` (using the Concept Seed in `pipeline-input.md` if it covers the selected opportunity, or deriving a concise Concept Seed from that opportunity's section in `debt-collector-report.md`), or
     - **(b)** narrow the scope to a purely test-only or test-architecture slice first.
   - If the opportunity's primary work is fixing a product bug or refactoring production code for testability, **stop promotion immediately** and redirect to `beerfac_bugfixing` (for product defects) or `beerfac_debt-collector_code` (for production-code refactors).
   - **Small-scope check:** If the selected opportunity is actually a small, bounded test-only task that passes all five **Execute** eligibility criteria (`Product behavior change: none (test-only)` with zero production-code edits; single repo disjoint from active worktrees/branches; no test-runner/framework replacement, new external/containerized test service, or `docs/ARCHITECTURE.md` baseline override; protected items explicitly flagged and held for user confirmation; test and coverage commands available in the repo), remind the user they can run **Execute** directly without PROJ overhead and confirm they still want a full PROJ before allocating one.
5. Confirm there are **no blocking product open questions** and **no unresolved protected-item decisions**. If any touched protected item (tied to a decision record, regression guard, sole AC proof, or reasoned `skip`/`fixme`) still awaits the user's decision, resolve it with the user before promoting.

---

## Step 2 — Allocate PROJ & Initialize State

Sync the projects repository and fetch the next available PROJ number before creating any folder:

```bash
FACTORY=@SKILLS_HOME@/beerfac_factory/scripts/factory
bash "$FACTORY" projects pull
bash "$FACTORY" projects next
```

- If `factory projects pull` exits `1` (offline, diverged branch, or dirty worktree), show its message and let the user decide before allocating any PROJ number.
- Once `<X>` and `<theme>` are confirmed, create the directories and initialize `state.json` via `factory state init` (`concept` is the valid initial lifecycle before implementation starts; never create or edit `state.json` by hand):

```bash
mkdir -p <projects>/PROJ-<X>-<theme>/0_context <projects>/PROJ-<X>-<theme>/2_PRDs
bash "$FACTORY" state init <X> <theme> concept
```

---

## Step 3 — Author `0_context/seed.md` and `2_PRDs/PROJ-<X>-PRD-1-<slug>.md`

### 3a. Context Seed (`0_context/seed.md`)

Write `<projects>/PROJ-<X>-<theme>/0_context/seed.md` as a compact architecture context pack linking the source run folder (`_debt-collector-tests/TDEBT-.../`):

```markdown
# PROJ-<X> Context Seed — <Test-Architecture Initiative Title>

> Promoted from `beerfac_debt-collector_tests` as a test-architecture initiative — intentionally skips `1_concept/`; PRDs in `2_PRDs/` are authoritative.

- **Source Run:** `_debt-collector-tests/<run-id>/`
- **Promoted Opportunity:** Opportunity <N> — <Name>

## Baseline Metrics & Problem Evidence
- <concise summary of wall-clock durations, top bottlenecks, pass/fail/skip counts, coverage summary, and key evidence paths from `baseline.md`, `orientation.md`, and `debt-collector-report.md`>

## Target Test Architecture
- <intended runner/harness shape, isolation/DB strategy, sharding, or verification architecture>

## Protected Invariants & Protected Items
- <product-behavior preservation guarantee, critical-module coverage floors, AC proofs, and explicit dispositions for any touched protected items>

## Related ADR Candidates
- <copied or summarized entries from `adr-candidates.md`, or `None.`>

## Proposed Fitness Functions
- <copied or summarized suite-health guards from `fitness-functions.md`, or `None.`>

## Migration, Verification & Rollback Constraints
- <phased cutover plan, 3–5× flake stress-run expectations, CI parity constraints, and rollback path>
```

### 3b. Test-Architecture PRD (`2_PRDs/PROJ-<X>-PRD-1-<slug>.md`)

Write one focused PRD by default (`PROJ-<X>-PRD-1-<slug>.md`, using a short kebab-case `<slug>`). Split into `PRD-2` only if the user bundled two independent test-infrastructure initiatives that can be implemented and verified independently.

Every promoted PRD **must** pass `factory check prds` strictly:

- **Filename:** `PROJ-<X>-PRD-1-<slug>.md` (kebab-case `<slug>`).
- **Single H1:** `# PROJ-<X>-PRD-1: <Test-Architecture Title>` — must match the PROJ and PRD numbers in the filename, and no other `# ` heading may appear outside fenced code blocks.
- **Status section:** `## Status: Draft` — inline text directly after `Status:` is required by the validator. Update to `## Status: Approved` only after explicit user sign-off in Step 5.
- **User Stories (`## User Stories`):** 1 to 5 focused stories using exact `### US-<N>: <Title>` headings (`US-1`, `US-2`, …). Every story must contain:
  - Non-empty `**Given**`, `**When**`, and `**Then**` lines (plus optional `**And**`).
  - Its own uniquely numbered `- [ ] AC-<N>: Positive — ...` and `- [ ] AC-<N>: Negative — ...` criteria (`AC-1`, `AC-2`, … unique across the entire PRD; **no orphan ACs outside stories**).
  - Typical test-architecture story breakdown:
    - `US-1`: Preserve baseline protection, AC proofs, and critical-module coverage throughout the migration
    - `US-2`: Establish the target test architecture, runner/harness, or isolation model
    - `US-3`: Execute safe incremental migration with CI parity, flake stress runs, and rollback *(if applicable)*
    - `US-4`: Enforce automated suite-health fitness functions *(if applicable)*
- **Required non-empty sections:** `## Edge Cases`, `## Dependencies`, `## Technical Requirements`.
- **Technical Requirements boundary:** Record protected invariants, runtime budgets, isolation and coverage guarantees, fitness expectations, and ADR candidate questions for `beerfac_architecture` to settle. Write **WHAT** and **WHY** only — **no code snippets or implementation HOW**, leaving concrete technical design to `beerfac_architecture`.
- **Open Questions (`## Open Questions`):** Write `None.` or `- [ ] Q-<X>-<nn> · ask: <role> · <question>` (middle dot `·` with spaces; `<nn>` two+ digits from `01`; valid roles: `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security`, `ops`). Only non-blocking architecture or implementation questions may remain here; blocking product or protected-item questions block promotion.

Compliant PRD template:

```markdown
# PROJ-<X>-PRD-1: <Test-Architecture Initiative Title>

## Status: Draft

## User Stories

### US-1: Preserve baseline test protection and coverage guarantees
**Given** the measured baseline suite timings, test cases, AC proofs, and critical-module coverage in `baseline.md`
**When** the test-architecture migration runs across affected suites
**Then** observable product behaviour remains untouched and existing protection on critical code paths and acceptance criteria is preserved

**Acceptance Criteria:**
- [ ] AC-1: Positive — All existing distinct test cases and mapped acceptance-criteria proofs remain verified after migration with zero weakened assertions
- [ ] AC-2: Negative — Critical-module coverage does not drop below the measured baseline unless an explicit exception was approved for dead code

### US-2: Establish <target test architecture, runner/harness, or isolation model>
**Given** the current test bottlenecks and harness constraints documented in `orientation.md` and `baseline.md`
**When** <target runner, DB/template isolation, container service, or suite boundary> is introduced
**Then** the affected suites meet the target runtime and determinism goals locally and in CI

**Acceptance Criteria:**
- [ ] AC-3: Positive — <Target wall-clock runtime or structural test-architecture outcome is measurably met against `baseline.md`>
- [ ] AC-4: Negative — A duplicate runner configuration fails the configuration check.

### US-3: Complete incremental cutover with flake-free verification *(include if applicable)*
**Given** multiple test suites depend on the current test setup and CI jobs
**When** suites cut over incrementally to the new test architecture
**Then** every intermediate phase stays runnable in CI, passes repeated stress runs, and can roll back cleanly

**Acceptance Criteria:**
- [ ] AC-5: Positive — Changed and newly parallelised suites pass 3–5 consecutive stress runs with zero intermittent failures
- [ ] AC-6: Negative — A failing cutover restores the prior test harness without disrupting unrelated suites.

### US-4: Enforce suite-health fitness functions *(include if applicable)*
**Given** the target test architecture is in place
**When** automated checks run locally and in CI
**Then** runtime regressions, coverage drops on critical modules, fixed sleeps, or hidden retries are caught automatically

**Acceptance Criteria:**
- [ ] AC-7: Positive — Automated suite-health fitness check(s) enforce <runtime budget / coverage ratchet / hygiene rule> and pass on the migrated suite
- [ ] AC-8: Negative — A deliberate violation of the protected rule fails the automated check.

## Edge Cases
- <Parallel worker contention, port/DB collisions, CI environment differences, pre-existing classified failures, or partial-migration rollback>

## Dependencies
- <Test runners, DB/container services, CI workflows, sibling PROJs, or `None.`>

## Technical Requirements
- **Protected invariants:** <zero product-behavior changes, preserved AC proofs, explicit handling of protected items>
- **Non-functional constraints:** <per-suite wall-clock budgets, determinism under 3–5× parallel stress runs, local/CI parity>
- **Fitness expectations:** <lightweight runtime, coverage, or hygiene guards that architecture must place>
- **Architecture questions / ADR candidates to settle:** <open test-architecture decisions from `adr-candidates.md` — no implementation code>

## Open Questions
None.
```

---

## Step 4 — Structure Gate & Automatic Cross-Review (Same Turn)

Run the PRD structure gate immediately after writing and after every edit (including review reconciliation). A non-zero exit blocks cross-review and handoff:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check prds <projects>/PROJ-<X>-<theme>/2_PRDs --strict
```

Once the structure gate passes, run automatic opposite-provider requirements cross-review in the **same turn** without asking the user first:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review requirements <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-*.md \
  --ground-truth <projects>/PROJ-<X>-<theme>/0_context/seed.md \
    <projects>/_debt-collector-tests/<run-id>/debt-collector-report.md \
    <projects>/_debt-collector-tests/<run-id>/baseline.md \
    <projects>/_debt-collector-tests/<run-id>/adr-candidates.md \
    <projects>/_debt-collector-tests/<run-id>/fitness-functions.md \
    docs/ARCHITECTURE.md docs/GUIDELINES.md \
<!-- only:claude,codex -->
  --author-provider <current-writer> --round 1
<!-- /only -->
<!-- only:antigravity -->
  --author-provider antigravity --author-model "<session-model>" --round 1
<!-- /only -->
```

- Drop any nonexistent `--ground-truth` path before running (missing files exit `1`); **never** drop a PRD from `--artifacts`.
- Findings live in `2_PRDs/findings.json` via `factory findings`.
- Reconcile findings cleanly within the promoted test-architecture scope (rewrite affected sections directly without narrated-diff notes), update reconciled finding statuses via `factory findings`, re-run `factory check prds`, and then re-run `factory review requirements` with `--round 2`, then `--round 3` while findings remain. Stop early when no open findings remain; exit `0` may still include Medium/Low.
- Remaining Critical/High findings after round 3, or exit `1` (review did not run), **block handoff**.
- If review uncovers a product or AC decision that violates the test-only / test-architecture boundary, stop promotion and ask the user whether to narrow scope or route to `beerfac_concept`.

---

## Step 5 — User Approval, Commit & Handoff to `beerfac_architecture`

1. Present a concise summary of the promoted PRD(s) — stories, key ACs, protected invariants, baseline targets, any non-blocking open architecture questions — and the cross-review result for explicit user approval.
2. If the user requests changes, edit the PRD(s) (and `0_context/seed.md` if affected), re-run `factory check prds`, and automatically re-run `factory review requirements` before presenting again.
3. After explicit user approval:
   - Update `## Status: Draft` to `## Status: Approved` in each promoted PRD and re-run `factory check prds`.
   - Commit the promoted PROJ artifacts in `<projects>`:

```bash
git -C <projects> add PROJ-<X>-<theme> && git -C <projects> commit -m "docs(PROJ-<X>): promote test-debt opportunity to test-architecture PRD"
```

4. **Stop at the session boundary.** Do not auto-invoke `beerfac_architecture` or `/compact`, and do not write a separate session-context file. End with this copyable start prompt for a new user-started session:

```text
Use beerfac_architecture for PROJ-<X>-<theme>.
Workspace: <repo-path>
PRD directory: <projects>/PROJ-<X>-<theme>/2_PRDs
Context seed: <projects>/PROJ-<X>-<theme>/0_context/seed.md
Source debt-collector run: <projects>/_debt-collector-tests/<run-id>/
Note: Promoted directly from beerfac_debt-collector_tests as a test-architecture initiative (no 1_concept/ by design; PRDs in 2_PRDs/ are authoritative).
```
