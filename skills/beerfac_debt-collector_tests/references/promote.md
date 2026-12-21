# Debt Collector: Tests — Promote Mode

Check the selected opportunity read-only. Leave project allocation, the technical concept, PRDs and joint approval to `beerfac_tech-concept`. Preserve the original run and redact sensitive evidence.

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

## Step 2 — Hand off the selected work

Confirm the scope, exclusions and protected items with the user. Do not allocate a project, write artifacts, launch another skill or use `/compact`. Give this filled-in prompt for a new session.

> Use beerfac_tech-concept in <workspace> for Opportunity <N> from <projects>/_debt-collector-tests/<run-id>/. Apply the selection rules in @SKILLS_HOME@/beerfac_debt-collector_tests/references/promote.md. Review <evidence paths and revisions>. Preserve <invariants and protected items>. Scope and exclusions are <agreed bounds>. Suggested theme or existing project is <theme or exact ID>. Open decisions are <list or none>.
