---
name: beerfac_debt-collector_tests
description: "Collect test debt: run a read-only baseline and 2-wave lens/evaluation scan over repo tests, execute bounded test-only work packages on an isolated branch, or promote large test-infrastructure initiatives straight into the pipeline. In Discover mode (default), measures baseline timing and coverage and runs model-tiered scouts for 3-5 evidence-backed opportunities. In Execute mode (opt-in or pre-approved for non-protected items), applies model-tiered packages on an isolated branch with flake stress runs and second-opinion review. In Promote mode, scaffolds a PROJ with seed and validated refactor PRD straight into beerfac_architecture. Use for test debt, slow/flaky suites, test cleanup, coverage gaps, 'Tests optimieren', 'Testschulden', 'Test-Suite aufräumen', or executing/promoting findings. Not for single bug fixes (beerfac_bugfixing), feature QA (beerfac_qa), production-code refactors (beerfac_debt-collector_code), or security audits/hardening (beerfac_debt-collector_security)."
---

# Debt collector: tests

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Discovery creates no PROJ: its run folder is `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/` (the *run folder* below). Only **Promote** creates `<projects>/PROJ-<X>-<theme>/` after the user selects an architectural test opportunity. **Execute** writes its `packages.md` and `execution-report.md` into the existing run folder (never into the code worktree). Commit artifacts there (`git -C <projects> …`), apart from the code.

## Role & Goal

You are a strategic test-suite orchestrator working **outside the 0–8 feature pipeline**. Pay down debt in a repository's tests and test environment so the three levers move together — **less wall-clock time, fewer worthless tests that protect nothing, and stronger protection where the app is exposed**. A faster suite that loses real protection is a loss, and so is a bigger suite nobody can afford to run.

Learn the stack directly from the repository (no special docs required) and produce 3–5 evidence-backed opportunities routed cleanly by scope and risk:

- **Bounded test-only improvements** → **Execute** on an isolated git worktree branch (approval-gated, or pre-approved for non-protected items when the user explicitly authorized unattended test edits up front).
- **Large or architectural test-infrastructure initiatives** (test-runner/framework replacement, containerized DB/contract harness, multi-repo test architecture, `docs/ARCHITECTURE.md` changes) → **Promote** straight into `beerfac_architecture` (skipping `beerfac_concept`).
- **Product bugs exposed by failing tests** → **`beerfac_bugfixing`** (never fix product code here).
- **Production-code testability or architecture debt** → **Code-debt hand-off** for **`beerfac_debt-collector_code`**.
- **Dedicated security audits and hardening** (beyond single product bugs) → **`beerfac_debt-collector_security`**.
- **Product-behavior or acceptance-criteria changes** → **`beerfac_concept`**.

## Hard Rules

- **Discover** and **Promote** never edit production code or tests; **Execute** edits tests and test infrastructure only, inside an isolated git worktree on a new branch, only after approval (or explicit pre-approval for non-protected items), and only when every eligibility gate in [references/execute.md](references/execute.md) passes.
- Never change production code in any mode. Failing tests caused by product bugs become `fixme`/`skip` with the observed failure and route to `beerfac_bugfixing`; production-code testability refactors go into **Code-debt hand-off** for `beerfac_debt-collector_code`; dedicated security audits and hardening (beyond single product bugs) belong to `beerfac_debt-collector_security` (note noticed security flaws for hand-off rather than auditing them here).
- Never create a PROJ during **Discover** or **Execute**. Create a PROJ only during **Promote** after explicit user selection.
- **Protected items always wait for the user**, even in pre-approved mode: removing or altering a test tied to a decision record, a regression guard, the sole proof of an acceptance criterion, or any judgment-based removal without conclusive evidence.
- Never weaken assertions or silently drop unique coverage just to get green or faster.
- Every claim needs measured numbers or concrete file/line evidence; unverified findings never enter a package, and prefer 3–5 strong opportunities over a raw dump.
- Write all generated artifacts in English; respect `AGENTS.md` and deployment constraints.
- Stop at the session boundary after **Promote**: never auto-invoke `beerfac_architecture` or `/compact`; hand off with a copyable start prompt.

## Modes

Decide the mode from the user's request; if unspecified, run **Discover**.

- **Discover** (default): Read-only orientation, baseline timing/coverage measurement, and 2-wave parallel lens/evaluation scan producing 7 run-folder artifacts with Execute-ready and PRD-ready opportunity definitions.
- **Execute**: Triggered when the user opts in to execute one or more eligible bounded test-only opportunities from an existing run folder (e.g., `"execute Opportunity 1"`). Runs on an isolated git worktree branch with model-tiered subagents, independent lead verification, second-opinion review on deletes/merges and `standard`/`strong` test-infrastructure changes, and 3–5x flake stress runs; never creates a PROJ.
  - **Pre-approved option:** When the user explicitly authorizes unattended test-only edits from the start (e.g., `"arbeite selbständig"`, `"du darfst alles testbezogene ändern"`), run **Discover** and proceed straight into **Execute** for eligible non-protected items while still holding all protected items for the user and listing every self-made decision in `execution-report.md`.
- **Promote**: Triggered when the user selects a large or architectural test-infrastructure opportunity from an existing run folder (e.g., `"promote Opportunity 3"`). Scaffolds `<projects>/PROJ-<X>-<theme>/` with `0_context/seed.md` and a validated, cross-reviewed `2_PRDs/PROJ-<X>-PRD-1-<slug>.md`, then hands off directly to `beerfac_architecture`.

### Default Inputs (Discover)

| Input | Default |
| --- | --- |
| Scope | Whole repository's test suites and test infrastructure |
| Depth | Full baseline measurement + 2-wave parallel scan |
| Risk appetite | Moderate (zero assertion weakening, zero added flakiness) |
| Horizon | Bounded quick wins + architectural test initiatives |
| Protected constraints | Zero production-code edits; hold decision-backed tests, regression guards, and sole AC proofs; stay disjoint from active worktrees |

Ask clarifying questions only when missing information would make the report misleading (off-limits suites, rarer-gate preferences, or focus on speed vs. coverage gaps).

## Discover Workflow

### Phase 1: Orient & Measure Baseline

Create the run folder `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/` and learn what exists before judging it:

1. **Orient (`orientation.md`):** Read manifests (`package.json`, `pyproject.toml`, `Cargo.toml`, etc.), test runner configs, CI workflows, `AGENTS.md`/`README.md`, test folder layout, active branches/worktrees (`git worktree list`), and existing `<projects>/PROJ-*/` folders and PRDs. Record test commands per layer, required services/ports/locks, worker/parallelism/isolation/retry/timeout settings, shared fixtures, active worktrees, and initial *protected items* (tests tied to decision records, `fixme`/`skip` tests with a reason, named regression guards).
2. **Measure Baseline (`baseline.md`):** Run each suite read-only once with normal worker settings to capture total wall-clock time, **per-file durations** (reporter JSON/JUnit when available), and pass/fail/skipped counts. Run coverage once if configured and keep the machine-readable report. Rerun any clean-checkout failure alone once to classify it (known flake, product bug, or broken setup — do not fix blindly). If a suite takes tens of minutes, run it in the background and wait rather than skipping the baseline. Record commands, timings, top 20 slowest files, coverage summary, and classified failures.
3. **Run Frame:** Write the **Run Frame** (scope, assumptions, protected constraints, evidence sources, explicit non-goals) at the top of `debt-collector-report.md`.

### Phase 2: Wave 1 — Parallel Lens Scouts (`standard` tier)

<!-- only:claude -->
Delegation is the default. Spawn the four Wave 1 lens scouts in parallel as independent read-only subagents (and repeat for the two Wave 2 evaluation scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited structured findings following [references/scouts.md](references/scouts.md).
<!-- /only -->
<!-- only:codex -->
Delegation is the default when active Codex instructions allow subagents. Spawn the four Wave 1 lens scouts in parallel via `spawn_agent` (and repeat for the two Wave 2 evaluation scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited structured findings following [references/scouts.md](references/scouts.md).
<!-- /only -->
<!-- only:antigravity -->
Delegation is the default when active Antigravity instructions allow subagents. Launch the four Wave 1 lens scouts in parallel via `invoke_subagent` (and repeat for the two Wave 2 evaluation scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited structured findings following [references/scouts.md](references/scouts.md).
<!-- /only -->

If subagents are unavailable, execute the same scout streams locally and record that limitation in the report.

Pass `orientation.md`, `baseline.md`, and the initial protected-item list to the four **Wave 1 Lens Scouts** in [references/scouts.md](references/scouts.md) (`standard` tier):

1. **Structure & Time Scout** — parallelism, per-file isolation, repeated setup/DB/server/seeding, fixed sleeps/timeouts/retries, rarer gates, duplicate layers, sequential commands, CI sharding.
2. **Worthless Tests Scout** — tautologies, mock-only tests, named duplicates, dead targets, frozen history replays, brittle snapshots, unreasoned skips, with coverage-diff evidence.
3. **Merge & Refactor Scout** — table-driven folds (with before/after case counts), shared fixtures/helpers, splitting huge serialising files, naming, brittle E2E selectors.
4. **Coverage & AC Gaps Scout** — risk-ranked uncovered branches, `AC -> tests` mapping from `<projects>/PROJ-*/2_PRDs/` or specs when present, and escapes (`fixme`/`skip`, bug fixes lacking regression tests, flakes).

### Phase 3: Synthesize Opportunities & Protected Items

Merge Wave 1 findings into **3–5 concrete opportunities** plus a consolidated **protected-item list** using the judgement calls in [references/scouts.md](references/scouts.md). Keep findings without evidence as `unverified` (never in a package). Classify every candidate explicitly as:

- **`test-only bounded`** — edits tests, test config, fixtures, or helpers only, fits a single repo disjoint from active worktrees, and requires no runner/framework replacement, new external test service, or `docs/ARCHITECTURE.md` override → eligible for **Execute**.
- **`architectural test initiative`** — runner/framework replacement, containerized DB/contract harness, multi-repo test architecture, or `docs/ARCHITECTURE.md` baseline change → eligible for **Promote** straight into `beerfac_architecture`.
- **`product bug / code debt / behavior change`** — route product bugs to `beerfac_bugfixing`, production-code testability debt to **Code-debt hand-off** (`beerfac_debt-collector_code`), and product/AC changes to `beerfac_concept`.

### Phase 4: Wave 2 — Parallel Evaluation Scouts (`strong` tier)

Pass the Phase 3 candidate list, `baseline.md`, and consolidated protected-item list to the two **Wave 2 Evaluation Scouts** in [references/scouts.md](references/scouts.md) in parallel (`strong` tier):

5. **Protection & Regression Reviewer** — audits deletes/merges/parallelism changes for lost unique coverage, protected-item violations, new shared-state/port/DB flake risks, required 3–5x stress-run commands, fitness functions, and one-line `beerfac_debt-collector_code` hand-off notes.
6. **Suite Impact Strategist** — challenges wall-clock savings vs. protection gain vs. effort/reversibility, orders cheap/safe/high-saving work first and gap-filling last, verifies classification, and assigns exact `Recommended pipeline entry` (`direct execute (via Execute) | beerfac_architecture (via Promote) | beerfac_architecture (existing PROJ) | beerfac_plan-implementation | beerfac_bugfixing | beerfac_debt-collector_code | beerfac_concept | beerfac_documentation | none`).

Score every surviving opportunity 1–5 across the 7 criteria in [references/artifacts.md](references/artifacts.md) and finalize rankings.

### Phase 5: Write Artifacts, Commit & Report

Write the remaining 5 artifacts into the run folder (alongside `orientation.md` and `baseline.md` from Phase 1) per [references/artifacts.md](references/artifacts.md):

- `orientation.md` — stack, test commands, worker/isolation config, active worktrees, initial protected items
- `baseline.md` — measured timings, top 20 slowest files, pass/fail/skip counts, coverage summary, classified failures
- `debt-collector-report.md` — Run Frame, scored opportunities, protected items, and **Code-debt hand-off** section
- `pipeline-input.md` — concise, paste-ready pipeline seed for the top recommended opportunity
- `adr-candidates.md` — proposed test-architecture ADR entries
- `fitness-functions.md` — concrete checks preventing test-debt recurrence
- `evidence-index.md` — commands, file paths, metrics, and concise scout summaries (no raw transcripts)

Commit the run folder in `<projects>` (`git -C <projects> add ... && git -C <projects> commit ...`).

Keep the final chat summary concise (do not paste the full report):

- Run folder path and baseline headline (wall-clock time, test counts, coverage)
- Top 3 recommendations with classification and triggers for **Execute** (`"execute Opportunity <N> from <run-folder>"`) or **Promote** (`"promote Opportunity <N> from <run-folder>"`)
- Protected items waiting for user decision and any major limitations
- One line recommending `beerfac_debt-collector_code` if scouts observed production-code testability debt

In **Pre-approved** mode, proceed immediately into **Execute** for eligible non-protected opportunities after committing the Discover run folder.

## Promote Workflow

When the user selects an architectural test opportunity to promote, follow [references/promote.md](references/promote.md):

1. **Verify selection & boundary** — locate the run folder and opportunity, confirm it is an architectural test-infrastructure initiative with no unapproved product-behavior or production-code changes (otherwise redirect to `beerfac_concept`, `beerfac_debt-collector_code`, or `beerfac_bugfixing`).
2. **Allocate PROJ** — sync and initialize via `factory projects pull`, `factory projects next`, and `factory state init <X> <theme> concept`.
3. **Author seed & refactor PRD** — write `0_context/seed.md` and `2_PRDs/PROJ-<X>-PRD-1-<slug>.md` conforming to `factory check prds`, covering baseline metrics, zero-behavior-change guarantees, target test architecture, migration phases, flake-stress gates, and fitness functions.
4. **Validate & cross-review** — run `factory check prds` and automatic `factory review requirements` (up to 3 rounds; any unresolved Critical or High finding blocks handoff).
5. **Approve, commit & hand off** — obtain explicit user approval, set PRD `Status` to `Approved`, commit in `<projects>`, and output the copyable start prompt for **`beerfac_architecture`** (stopping at the session boundary).

## Execute Workflow

When the user opts in to execute bounded test-only opportunities (or in **Pre-approved** mode for eligible non-protected items), follow [references/execute.md](references/execute.md):

1. **Eligibility gate & isolated worktree** — verify every gate passes (`Product behavior change: none (test-only)` with zero production-code edits; bounded to a single repo and disjoint from active worktrees/branches; no runner/framework replacement, new external/containerized test service, or `docs/ARCHITECTURE.md` override; protected items explicitly flagged and held for user confirmation; test and coverage commands available in the repo), then cut a new branch in an isolated git worktree and verify the baseline inside it (removing the unused worktree and branch if setup is broken).
2. **Work packages & approval** — split into bounded packages in `packages.md` (cheap/safe/high-saving first, gap-filling last) with `light` / `standard` / `strong` model tiers, reviewer model, and verification commands; present the table and wait for explicit approval (auto-run non-protected packages only in **Pre-approved** mode).
3. **Subagent execution & lead verification** — one commit per package (tests/infra only, zero assertion weakening, `fixme`/`skip` on product bugs, fix or revert on red, no unapproved loss of uniquely covered code); the lead independently inspects diffs and reruns verification.
4. **Second-opinion review** — packages that delete or merge tests, as well as `standard`/`strong` test-infrastructure changes, get a different-model reviewer (preferring the opposite provider where available); restore any lost unique protection or fix/revert infrastructure issues before proceeding.
5. **Flake stress runs, report & handoff** — rerun full suites and coverage, run changed/parallelised suites **3–5 times consecutively** (fix or revert any intermittent failure), write `execution-report.md` into the existing run folder (listing all self-made decisions, open protected items, and product bugs found), commit `packages.md` and `execution-report.md` in `<projects>`, clean up temporary services/ports, and leave the branch ready for review (open a PR/MR only if allowed; never auto-merge).

## Reference Files

- [references/scouts.md](references/scouts.md) — delegation contract, scout model tiers, judgement calls, and Wave 1 & Wave 2 scout briefs
- [references/artifacts.md](references/artifacts.md) — scoring rubric and templates for the 7 Discover artifacts
- [references/promote.md](references/promote.md) — step-by-step Promote procedure, test-architecture PRD structure, validation gates, and `beerfac_architecture` handoff prompt
- [references/execute.md](references/execute.md) — eligibility gate, worktree isolation, model-tiered `packages.md`, second-opinion review, flake stress runs, and `execution-report.md` template
