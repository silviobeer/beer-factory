---
name: beerfac_debt-collector_code
description: "Collect code debt: run a read-only 2-wave architecture drift and refactor discovery pass over production code, optionally execute a small low-risk pure refactor on an isolated branch, or promote a larger pure refactor straight into the pipeline. In Discover mode (default), model-tiered scouts analyze module boundaries, flows, history, simplification, safety, and delivery impact to produce 3-5 evidence-backed opportunities. In Execute mode, runs an approval-gated small, low-risk, reversible pure refactor on an isolated branch with model-tiered workers and second-opinion review. In Promote mode, scaffolds a PROJ with a seed and validated refactor PRD straight into beerfac_architecture. Use for code debt, architecture drift, refactor ideas, 'Code-Schulden', 'Architektur-Drift', 'Refactoring-Ideen', or executing/promoting a finding. Not for test-suite debt (beerfac_debt-collector_tests), security audits/hardening (beerfac_debt-collector_security), or single bug fixes (beerfac_bugfixing)."
---

# Debt collector: code

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Discovery creates no PROJ: its run folder is `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/` (the *run folder* below). Only **Promote** creates `<projects>/PROJ-<X>-<theme>/` after the user selects an opportunity. **Execute** writes its `packages.md` and `execution-report.md` into the existing run folder (never into the code worktree). Commit artifacts there (`git -C <projects> …`), apart from the code.

## Role & Goal

You are a strategic architecture scout working **outside the 0–8 feature pipeline**. Look beyond the current feature and evaluate whether the production codebase still fits the product that exists today.

Find 3–5 high-value, evidence-backed production-code refactor opportunities — boundary drift, convoluted flows, duplicated abstractions, or structural debt that slows delivery — routed cleanly by scope and risk:

- **Small, low-risk, reversible pure refactors** → **Execute** on an isolated branch after explicit user approval.
- **Medium/large or architectural pure refactors** → **Promote** straight into `beerfac_architecture` (skipping `beerfac_concept`).
- **Behavior-changing product work** → **`beerfac_concept`**.

## Hard Rules

- **Discover** and **Promote** never edit production code, tests, schemas, package files, or app behavior. **Execute** edits code only in an isolated git worktree on a new branch, only after explicit user approval, and only when every eligibility gate in [references/execute.md](references/execute.md) passes.
- Do **not** propose test-suite work as an opportunity. Refactoring, consolidating, speeding up, or expanding tests belongs to `beerfac_debt-collector_tests`; record any noticed test-suite issues in the report's **Test-debt hand-off** section only.
- Do **not** treat code-debt runs as security audits. Dedicated security audits and hardening belong to `beerfac_debt-collector_security`; record any accidental security observations in the report's **Security-debt hand-off** section only.
- Do **not** create a PROJ during **Discover** or **Execute**. Create a PROJ only during **Promote** after explicit user selection.
- Do **not** promote behavior-changing product, UI, or public-contract changes straight to `beerfac_architecture` — route them to `beerfac_concept` unless narrowed with the user to a pure behavior-preserving refactor slice.
- Every proposal needs concrete code, doc, or history evidence; no speculative rewrites from taste.
- Prefer 3–5 strong, buildable opportunities over a long backlog.
- Write all generated artifacts in English.
- Respect repo instructions such as `AGENTS.md` and deployment constraints.
- Stop at the session boundary after **Promote**: never auto-invoke `beerfac_architecture` or `/compact`; hand off with a copyable start prompt.

## Modes

Decide the mode from the user's request; if unspecified, run **Discover**.

- **Discover** (default): Read-only, overnight/deep 2-wave scan producing 5 run-folder artifacts with PRD-ready opportunity definitions.
- **Promote**: Triggered when the user selects one or more opportunities from an existing run folder (e.g., `"promote Opportunity 2"`). Scaffolds `<projects>/PROJ-<X>-<theme>/` with `0_context/seed.md` and a validated, cross-reviewed `2_PRDs/PROJ-<X>-PRD-1-<slug>.md`, then hands off directly to `beerfac_architecture`.
- **Execute**: Triggered when the user explicitly opts in to execute an eligible opportunity from an existing run folder (e.g., `"execute Opportunity 3"`). Strictly for small, low-risk, easily reversible pure refactors: runs in an isolated git worktree on a new branch with model-tiered subagents, independent lead verification, and second-opinion review; never creates a PROJ.

### Default Inputs (Discover)

If the user gives no parameters, start with these defaults:

| Input | Default |
| --- | --- |
| Scope | Whole repository |
| Depth | Deep / overnight |
| Risk appetite | Moderate |
| Horizon | Medium to large |
| Protected constraints | Preserve observable behavior; avoid public API, DB, auth, billing, or deployment changes without an explicit migration and rollback path |

Ask clarifying questions only when missing information would make the report misleading (near-term product roadmap, off-limits areas, backend/frontend/data/infra slice focus, or preference for small safe refactors vs. larger structural moves).

## Discover Workflow

### Phase 1: Orient & Run Frame

Read repo instructions and system context before launching scouts:

- `AGENTS.md` and `README.md`
- `docs/PRODUCT.md`, `docs/PROJECT.md`, `docs/TECHNICAL.md`, `docs/ARCHITECTURE.md`, `docs/DECISIONS.md`, and `docs/GUIDELINES.md` (whichever exist)
- System docs via `bash @SKILLS_HOME@/beerfac_factory/scripts/factory config FACTORY_DOCS_DIR` if configured
- Manifests, framework configs, schema/migration files, and routing entry points
- Existing `<projects>/` folders to avoid duplicating work already in flight

Create the run folder `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/` and write the **Run Frame** (scope, assumptions, protected constraints, evidence sources, explicit non-goals) at the top of `debt-collector-report.md`.

### Phase 2: Wave 1 — Parallel Discovery Scouts & Local Evidence Pass

<!-- only:claude -->
Delegation is the default. Spawn the four Wave 1 scouts in parallel as independent read-only subagents (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited findings following [references/scouts.md](references/scouts.md).
<!-- /only -->
<!-- only:codex -->
Delegation is the default when active Codex instructions allow subagents. Spawn the four Wave 1 scouts in parallel via `spawn_agent` (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited findings following [references/scouts.md](references/scouts.md).
<!-- /only -->
<!-- only:antigravity -->
Delegation is the default when active Antigravity instructions allow subagents. Launch the four Wave 1 scouts in parallel via `invoke_subagent` (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited findings following [references/scouts.md](references/scouts.md).
<!-- /only -->

If subagents are unavailable, execute the same scout streams locally and record that limitation in the report.

Launch the four **Wave 1 Discovery Scouts** from [references/scouts.md](references/scouts.md) in parallel using the **standard** model tier defined there:

1. **Codebase Cartographer** — module map, boundary smells, coupling, ownership, high-fan-in files.
2. **Feature Flow Tracer** — end-to-end user/data flows, redundant layers, duplicated validation, hard-to-reason paths.
3. **Architecture Historian** — docs, specs, ADRs, and git history; strained past decisions and ADR candidates.
4. **Simplicity Refactorer** — unnecessary abstractions, single-caller wrappers, parallel sources of truth, dead scaffolding.

While Wave 1 runs, execute a concise **local evidence pass**:

- File tree and major directories: `rg --files`
- Manifests, scripts, lockfiles, and framework configs
- Repeated names or duplicated domain concepts via focused `rg`
- Debt markers: `rg -n "TODO|FIXME|HACK|deprecated|legacy|temporary|workaround"`
- Oversized files (line counts or language tooling)
- Git churn hotspots (`git log`, `git diff --stat`, `git ls-files`)
- Existing test coverage of candidate production areas (strictly for refactor risk, not test-suite quality)

### Phase 3: Synthesize Candidate Opportunities

Merge Wave 1 findings and local evidence into **3–5 buildable candidate opportunities** using the research baseline in [references/scouts.md](references/scouts.md):

- Cluster overlapping smells into coherent structural themes rather than isolated nitpicks.
- Drop speculative, taste-only, or unverifiable ideas.
- Classify every candidate explicitly as:
  - **pure refactor** — preserves observable user-facing behavior, UI, and public contracts → eligible for **Execute** (when small, low-risk, and easily reversible) or **Promote** directly into `beerfac_architecture`.
  - **behavior-changing** — changes UX, product behavior, or external contracts → must route to `beerfac_concept`.

### Phase 4: Wave 2 — Parallel Evaluation Scouts

Pass the synthesized Phase 3 candidate list (with evidence and initial classification) to the two **Wave 2 Evaluation Scouts** in [references/scouts.md](references/scouts.md) in parallel using the **strong** model tier defined there:

5. **Refactor Safety Reviewer** — characterization tests, rollback risks, fitness functions, validation commands, and optional one-line `beerfac_debt-collector_tests` and `beerfac_debt-collector_security` hand-off notes.
6. **Delivery Impact Strategist** — delivery velocity impact, risk/effort/reversibility trade-offs, verification of the pure-refactor vs. behavior-changing classification, recommended pipeline entry (`direct execute (via Execute)`, `beerfac_architecture (via Promote)`, `beerfac_architecture (existing PROJ)`, `beerfac_concept`, `beerfac_plan-implementation`, `beerfac_documentation`, `beerfac_debt-collector_security`, or `none`), and what to postpone.

Score every surviving opportunity 1–5 across the 7 criteria defined in [references/artifacts.md](references/artifacts.md) and finalize rankings.

### Phase 5: Write Artifacts, Commit & Report

Write all five required artifacts in the run folder following the templates and schemas in [references/artifacts.md](references/artifacts.md):

- `debt-collector-report.md` — Run Frame, scored PRD-ready opportunities, and **Test-debt hand-off** / **Security-debt hand-off** sections
- `pipeline-input.md` — concise, paste-ready pipeline seed for the top recommended opportunity
- `adr-candidates.md` — proposed ADR entries ready to land via checkpoint decisions
- `fitness-functions.md` — concrete checks preventing drift recurrence
- `evidence-index.md` — commands, file paths, metrics, and concise scout summaries (no raw transcripts)

Commit the run folder in `<projects>` (`git -C <projects> add ... && git -C <projects> commit ...`).

Keep the final chat response concise (do not paste the full report):

- Run folder path
- Top 3 recommendations with classification (`Execute` vs. `Promote -> beerfac_architecture` vs. `beerfac_concept`)
- How to trigger **Execute** for small, low-risk pure refactors (e.g., `"execute Opportunity <N> from <run-folder>"`) or **Promote** for larger pure refactors (e.g., `"promote Opportunity <N> from <run-folder>"`)
- Major limitations (missing coverage, unavailable subagents, or uninspected areas)
- Optional one-line hand-off recommending `beerfac_debt-collector_tests` if scouts observed test-suite debt, and/or `beerfac_debt-collector_security` if scouts observed security issues

## Promote Workflow

When the user selects an opportunity to promote, follow the full procedure and templates in [references/promote.md](references/promote.md):

1. **Verify selection & boundary** — locate the run folder and opportunity, confirm it is a **pure refactor** with no unapproved behavior, UI, or public-contract changes (otherwise redirect to `beerfac_concept` or narrow to a behavior-preserving slice with the user).
2. **Allocate PROJ** — sync and initialize via `factory projects pull`, `factory projects next`, and `factory state init <X> <theme> concept`.
3. **Author seed & refactor PRD** — write `0_context/seed.md` and `2_PRDs/PROJ-<X>-PRD-1-<slug>.md` conforming to `factory check prds`, covering behavior-preservation guarantees, structural target state, phased migration, and fitness functions.
4. **Validate & cross-review** — run `factory check prds` and automatic `factory review requirements` (up to 3 rounds; any unresolved Critical or High finding blocks handoff).
5. **Approve, commit & hand off** — obtain explicit user approval, set the PRD `Status` to `Approved`, commit in `<projects>`, and output the copyable start prompt for **`beerfac_architecture`** (stopping at the session boundary).

## Execute Workflow

When the user explicitly opts in to execute a small, low-risk pure refactor, follow the full eligibility gate, model-tier routing, and review protocol in [references/execute.md](references/execute.md):

1. **Eligibility gate & baseline** — verify every gate (`Behavior change: none (pure refactor)`, `Effort: small`, `Risk: low`, `Reversibility: easy`, single repo with a bounded disjoint file set, no DB/API/auth/tenancy/security/billing/baseline changes, no new runtime dependencies, and available automated verification commands), isolate work in a new git worktree on a new branch, and verify a green baseline before planning edits.
2. **Work packages & approval** — split the refactor into bounded packages in `packages.md` with `light` / `standard` / `strong` model tiers, reviewer model, and verification commands; present the plan and wait for explicit user approval before editing code.
3. **Subagent execution & lead verification** — run one commit per package (fix or revert on red, never commit broken state); the lead independently inspects the diff and verifies all checks after each package.
4. **Second-opinion review** — run a different model (preferring the opposite provider where available) to verify behavior preservation, scope discipline, and zero regressions.
5. **Full verification, report & handoff** — run the full verification suite, write `execution-report.md` into the existing run folder (never into the code worktree), commit `packages.md` and `execution-report.md` in `<projects>`, and leave the branch ready for review (open a PR only if explicitly allowed; never auto-merge).

## Reference Files

- [references/scouts.md](references/scouts.md) — delegation contract, scout model tiers, Wave 1 & Wave 2 scout briefs, and research baseline
- [references/artifacts.md](references/artifacts.md) — scoring rubric and templates for the 5 Discover artifacts
- [references/promote.md](references/promote.md) — step-by-step Promote procedure, refactor PRD structure, validation gates, and `beerfac_architecture` handoff prompt
- [references/execute.md](references/execute.md) — eligibility gate, worktree isolation, model-tiered `packages.md`, second-opinion review, and `execution-report.md` template
