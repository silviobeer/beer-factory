# Debt Collector: Code — Promote Mode

Check the selected opportunity read-only. Leave project allocation, the technical concept, PRDs and joint approval to `beerfac_tech-concept`. Preserve the original run and redact sensitive evidence.

## Step 1 — Validate Selection & Refactor Boundary

1. Locate the target run folder under `<projects>/_debt-collector-code/CDEBT-.../`. If the user did not specify one and multiple runs exist, list them and ask which run to promote from.
2. Read the run's source files:
   - `debt-collector-report.md`
   - `pipeline-input.md` (when present)
   - `adr-candidates.md`
   - `fitness-functions.md`
   - `evidence-index.md`
3. Confirm which Opportunity `<N>` (or cohesive bundle of closely coupled opportunities) the user selected, and propose a short kebab-case `<theme>` slug for the new PROJ (e.g., `order-boundary`, `state-store-cleanup`).
4. **Behavior-preservation & scope gate:** Verify `Behavior change: none (pure refactor)` on every selected opportunity and confirm it is structural code debt (not security hardening or test-suite debt).
   - If the opportunity alters observable user behavior, UI flows, or breaking public APIs/schemas without an already-approved contract, **stop promotion immediately** (do not allocate a PROJ number or write PRDs). Ask the user whether to:
     - **(a)** route it to `beerfac_concept` (using the Concept Seed in `pipeline-input.md` if it covers the selected opportunity, or deriving a concise Concept Seed from that opportunity's section in `debt-collector-report.md`), or
     - **(b)** narrow the scope to a purely behavior-preserving preparatory refactor slice first.
   - If the opportunity is primarily security hardening or test-suite debt rather than structural production-code refactoring, **stop promotion immediately** and redirect to `beerfac_debt-collector_security` or `beerfac_debt-collector_tests`.
5. Confirm there are **no blocking product open questions**. If product-level scope, UX, or contract trade-offs remain unsettled, stop promotion and route to `beerfac_concept`.

---

## Step 2 — Hand off the selected work

Confirm the scope, exclusions and protected items with the user. Do not allocate a project, write artifacts, launch another skill or use `/compact`. Give this filled-in prompt for a new session.

> Use beerfac_tech-concept in <workspace> for Opportunity <N> from <projects>/_debt-collector-code/<run-id>/. Apply the selection rules in @SKILLS_HOME@/beerfac_debt-collector_code/references/promote.md. Review <evidence paths and revisions>. Preserve <invariants and protected items>. Scope and exclusions are <agreed bounds>. Suggested theme or existing project is <theme or exact ID>. Open decisions are <list or none>.
