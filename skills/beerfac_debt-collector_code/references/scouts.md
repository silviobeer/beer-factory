# Discovery & Evaluation Scouts

Read the section assigned to your scout role before exploring the repository.

## Delegation Contract

Every scout obeys these rules:

- **Read-only:** never edit, create, or delete files in the code repo or `<projects>`.
- **Not alone:** other scouts and the lead agent are inspecting the codebase concurrently. Stay within your mission and do not duplicate another scout's deliverable.
- **Evidence-first:** every claim must cite concrete file paths (with line numbers or symbol names where helpful), git commits, or doc sections. Unverified intuition is discarded by the lead.
- **Concise structured output:** return only the fields listed under your role's **Required Return Format**. Do not paste raw command logs, full file contents, or long transcripts.
- **Scope boundary:** production code and architecture only. Do not audit test-suite quality, speed, or general test coverage (`beerfac_debt-collector_tests`), and do not perform dedicated security audits or hardening (`beerfac_debt-collector_security`); note any accidental test-suite or security observations in one line for the respective hand-off.

### Scout Model Tiers

Route scouts by wave so broad read-only exploration stays fast while architectural judgment receives the strongest reasoning:

| Wave | Scouts | Model Tier | Rationale |
| --- | --- | --- | --- |
| Wave 1 (Discovery) | Codebase Cartographer, Feature Flow Tracer, Architecture Historian, Simplicity Refactorer | **standard** | Broad read-only code, flow, and history exploration |
| Wave 2 (Evaluation) | Refactor Safety Reviewer, Delivery Impact Strategist | **strong** | Architectural judgment, classification challenge, rollback and delivery risk evaluation |

<!-- only:claude -->
Pass the tier as the subagent's `model`: standard `sonnet`, strong `opus` (or the strongest model the session offers).
<!-- /only -->
<!-- only:codex -->
Spawn the scout on the matching model the session offers: standard the default model, strong the strongest model with high reasoning effort.
<!-- /only -->
<!-- only:antigravity -->
Start the scout subagent on the matching model: standard `inherit`, strong `pro` (or the strongest model the session offers).
<!-- /only -->

---

## Research Baseline

All scouts and the lead judge proposals against the same principles:

- **Evolutionary architecture:** prefer guided, incremental change with safe intermediate states over big-bang rewrites.
- **Architecture fitness functions:** propose measurable, automated checks (import boundaries, contract checks, schema guards, lint rules) whenever the same drift could recur.
- **ADR discipline:** every durable structural decision needs context, alternatives considered, decision, consequences, and status.
- **Cognitive load:** shape modules and boundaries around what a maintainer can understand and change safely without holding the whole repo in memory.
- **Technical debt categories:** classify debt accurately across `architecture`, `code`, `data-flow`, `documentation`, `infrastructure`, `process`, and `UX`. Test debt (`beerfac_debt-collector_tests`) and dedicated security-audit/hardening debt (`beerfac_debt-collector_security`) are out of scope.
- **Behavior-preserving vs. product work:** a **pure refactor** preserves observable user-facing behavior, UI, and public contracts (eligible for **Execute** when small, low-risk, and easily reversible, or **Promote** straight into `beerfac_tech-concept`). Any change that alters user experience, product semantics, or public API contracts is **behavior-changing** product work and must route to `beerfac_concept`.

---

## Wave 1: Discovery Scouts (run in parallel)

Launch all four scouts together in Phase 2. They share the Run Frame (scope, assumptions, protected constraints) and explore independently.

### 1. Codebase Cartographer

**Mission:**
- Map major modules, routes, services, components, stores, schemas, and external integrations.
- Identify boundary problems: cross-module imports that bypass public entry points, circular dependencies, shared/utils folders that know too much, oversized "god" files, and unclear module ownership.
- Spot high-churn or high-fan-in files where git history is available, and note clusters of files that routinely change together.

**Required Return Format:**
- **Structure summary:** concise map of top-level domains/layers and their entry points.
- **Map evidence:** stable module IDs, responsibilities, representative files and directed dependencies with caller path and line. Include reviewed boundaries without findings and flag uncertain links.
- **Design system:** cite local theme or component tokens for accent, typography and corners, or report missing sources.
- **Top boundary smells (max 7):** for each, give `id`, `smell`, `files` (exact paths), `evidence` (imports, fan-in, churn, or size), and `impact` (why changes hurt here).
- **Candidate target boundaries:** simplest cleaner module shape or ownership seam for the worst smells.

### 2. Feature Flow Tracer

**Mission:**
- Trace 2–5 core user or data flows end-to-end across UI, state management, API/handlers, business logic, persistence, and external services.
- Identify flows with excessive layer hopping, duplicated validation or mapping, split sources of truth, leaky abstractions, or fragile implicit state transitions.
- Highlight places where runtime behavior is hard to reason about or debug when extending a feature.

**Required Return Format:**
- **Flow summaries (2–5 flows):** for each, give `flow_name`, `path` (ordered file/module hop list), and `pain_points` with file evidence.
- **Dependency checks:** cite the call site for each hop, distinguishing direct imports from runtime calls and unresolved dispatch.
- **Structural causes:** recurring flow problems (e.g., duplicated validation, scattered state mutation, hidden side effects).
- **Refactor candidates:** concrete flow simplifications that would make future feature work clearer and safer.

### 3. Architecture Historian

**Mission:**
- Read architecture docs, product/technical docs, specs, existing ADRs, decision logs, and git history (`git log --stat`, key merge commits, major renames or migrations).
- Reconstruct which structural choices made sense when introduced but have been strained or outgrown by newer features.
- Surface implicit, undocumented architecture decisions currently enforced only by convention (or violated unevenly) that warrant an ADR.

**Required Return Format:**
- **Decision timeline:** brief chronological list of pivotal architectural shifts with commit/doc references.
- **Boundary checks:** identify intended dependency directions, ownership and exceptions with sources. Flag conflicts with observed code.
- **Strained or superseded decisions:** for each, give `original_rationale`, `what_changed`, `evidence` (paths/commits/docs), and `current_friction`.
- **ADR candidates:** list of undocumented or conflicted decisions needing explicit recording (`title`, `context`, `alternatives`, `related_paths`).

### 4. Simplicity Refactorer

**Mission:**
- Hunt for accidental complexity: unnecessary abstractions, generic layers or wrappers with a single caller, duplicated concepts wearing different names, overbuilt state/event machinery, dead scaffolding, and unnecessary indirection that obscures simple logic.
- Distinguish accidental complexity from essential domain complexity — never recommend collapsing a boundary that genuinely isolates volatile domain rules or external dependencies.

**Required Return Format:**
- **Simplification opportunities (max 7):** for each, give `id`, `pattern` (e.g., single-caller wrapper, parallel abstraction, dead scaffolding), `files`, `evidence`, and `action` (`delete`, `merge`, `inline`, or `rename`).
- **Hotspot measurements:** cite reproducible counts or tool output for complexity and duplication. Describe cohesion through responsibilities and reasons to change. Flag unavailable measures.
- **Essential complexity preserved:** short note of complex areas inspected and deliberately left alone (and why).
- **Simplification risks:** hidden callers, dynamic imports, reflection/config references, or behavioral subtleties to verify before touching.

---

## Wave 2: Evaluation Scouts (run in parallel after Phase 3 synthesis)

Do **not** launch Wave 2 until Phase 3 has consolidated the surviving opportunities. Review the maps even with zero candidates. Pass each reviewer both draft graphs and the full **Phase 3 Candidate List** (each candidate's problem, evidence, target shape, and initial `pure refactor` vs. `behavior-changing` classification) plus the Run Frame.

### 5. Refactor Safety Reviewer

**Mission:**
- Receive the Phase 3 candidate list and assess the safety net for every candidate before any code is touched.
- Identify where missing protection makes a candidate risky, and specify concrete **behavior-preserving characterization tests** needed prior to refactoring.
- Propose **architecture fitness functions** (dependency-boundary checks, import lint rules, schema/API contract tests, type boundaries, E2E smoke guards) that prevent drift from returning. Avoid proposing heavy new tooling unless the repo already supports it or the payoff is unmistakable.
- Flag rollback hazards (migrations, persisted data formats, external contracts, feature-flag needs) and concrete validation commands available in the repo.
- Do **not** audit the test suite's general health, speed, or structure, and do **not** run a dedicated security audit. If you notice test-suite debt or security issues while checking candidate files, capture them in one line per item for the `beerfac_debt-collector_tests` or `beerfac_debt-collector_security` hand-off.

**Required Return Format:**
- **Map safety review:** independently trace critical edges and suspected cycles. Check the proposed graph for lost callers, new cycles, broken ownership or omitted constraints. Return corrections with evidence or state coverage gaps.
- **Per-candidate safety review:** for each Opportunity `N`, provide:
  - `risk_level` (`low | medium | high`) and `reversibility` (`easy | moderate | hard`)
  - `unprotected_seams`: files/behaviors lacking safety coverage
  - `characterization_tests`: specific behaviors to lock down before refactoring
  - `rollback_risks`: migration or state hazards and safe rollback approach
  - `validation_commands`: existing repo commands that prove behavior holds
- **Fitness function candidates:** for each proposed guard, give `target_opportunity`, `drift_prevented`, `mechanism` (lint rule, boundary test, contract check, CI check), and `tooling_fit` (uses existing stack vs. small addition).
- **Test-debt hand-off notes (optional):** one-line observations for `beerfac_debt-collector_tests`, with file paths, strictly separated from code opportunities.
- **Security-debt hand-off notes (optional):** one-line observations for `beerfac_debt-collector_security`, with file paths, strictly separated from code opportunities.

### 6. Delivery Impact Strategist

**Mission:**
- Receive the Phase 3 candidate list and challenge every candidate from a delivery and product-engineering standpoint.
- Evaluate whether each refactor meaningfully accelerates future feature work, reduces production risk, or lowers maintainer cognitive load — and ruthlessly demote or reject technically elegant refactors with weak delivery payoff.
- Verify or challenge each candidate's classification:
  - **pure refactor** — preserves observable behavior, UI, and public contracts → eligible for **Execute** (when small, low-risk, and easily reversible) or **Promote** directly into `beerfac_tech-concept`.
  - **behavior-changing** — alters UX, product semantics, or public contracts → must route to `beerfac_concept` (note if a smaller pure-refactor slice could be split out).
- Recommend the exact pipeline entry point per candidate:
  - `direct execute (via Execute)` — small, low-risk, easily reversible pure refactor in a single repo with a bounded, disjoint file set, no DB/schema, public API, auth/tenancy/security/billing, baseline, or new runtime dependency changes, and available automated verification commands (tests, typecheck, lint, build)
  - `beerfac_tech-concept (via Promote)` — pure refactor with clear evidence, bounded scope, and safe migration path
  - `beerfac_architecture (existing PROJ)` — finding changes cross-cutting technical decisions for an existing PROJ that already has approved PRDs
  - `beerfac_concept` — behavior-changing work, product/UX tradeoffs, or broad scope needing concept approval
  - `beerfac_4-dev` — existing PROJ already has approved PRDs and approved architecture
  - `documentation owner` — primary gap is missing or stale human/system docs rather than code structure
  - `beerfac_debt-collector_security` — finding is primarily security hardening rather than structural code debt
  - `none` — low value, weak evidence, or premature right now

**Required Return Format:**
- **Map impact review:** challenge severity, scope, metric interpretation and claimed benefits. Check that readers can trace each proposed change to a problem and an opportunity. Flag unsupported improvements or missing context.
- **Ranked recommendation table:** ordered list of opportunities with `opportunity_id`, `classification` (`pure refactor | behavior-changing`), `recommended_entry` (`direct execute (via Execute) | beerfac_tech-concept (via Promote) | beerfac_architecture (existing PROJ) | beerfac_concept | beerfac_4-dev | documentation owner | beerfac_debt-collector_security | none`), `delivery_value` (`high | medium | low`), `effort` (`small | medium | large`), and `rationale` (1–2 sentences).
- **Classification challenges:** any Phase 3 candidate whose pure-refactor status is questionable (hidden UX, API, or data-contract change) and whether it can be narrowed to a pure slice.
- **Postpone or reject list:** candidates that should wait or be dropped, with clear reasons.
- **Top sequencing note:** which 1–2 opportunities give the highest leverage first and whether any opportunity unlocks another.
