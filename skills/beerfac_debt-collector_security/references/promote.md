# Debt Collector: Security — Promote Mode

Check the selected opportunity read-only. Leave project allocation, the technical concept, PRDs and joint approval to `beerfac_tech-concept`. Preserve the original run and redact sensitive evidence.

## Step 1 — Validate Selection & Security-Hardening Boundary

1. Locate the target run folder under `<projects>/_debt-collector-security/SDEBT-.../`. If the user did not specify one and multiple runs exist, list them and ask which run to promote from.
2. Read the run's source files:
   - `debt-collector-report.md`
   - `pipeline-input.md` (when present)
   - `threat-surface.md`
   - `adr-candidates.md`
   - `fitness-functions.md`
   - `evidence-index.md`
3. Confirm which Opportunity `<N>` (or cohesive bundle of closely coupled opportunities) the user selected, and propose a short kebab-case `<theme>` slug for the new PROJ (e.g., `tenant-rls-enforcement`, `central-auth-middleware`, `csp-rate-limiting`).
4. **Product-behavior & scope gate:** Verify `Product behavior change: none (behavior-preserving hardening)` on every selected opportunity and check routing boundaries before handing off to the technical concept owner:
   - **Product / UX / contract change:** If the opportunity alters observable UX/UI, user-visible RBAC roles/permissions, privacy/deletion UX, or breaking public API/auth contracts without an already-approved contract, **stop promotion immediately** (do not allocate a PROJ number or write PRDs). Ask the user whether to:
     - **(a)** route it to `beerfac_concept` (using the Concept Seed in `pipeline-input.md` if it covers the selected opportunity, or deriving a concise Concept Seed from that opportunity's section in `debt-collector-report.md`), or
     - **(b)** narrow the scope to a purely behavior-preserving hardening slice first.
   - **Urgent active incident:** If the opportunity is an urgent active Critical/High vulnerability or an exposed/committed secret, **stop promotion immediately** and route it to `beerfac_bugfixing` (and remind the user of manual secret rotation/revocation where applicable) instead of queuing it behind a multi-step PROJ.
   - **Non-security code or test debt:** If the opportunity's primary work is a non-security production-code refactor or general test-suite cleanup/optimization, **stop promotion immediately** and redirect to `beerfac_debt-collector_code` or `beerfac_debt-collector_tests`.
   - **Small Execute-eligible fix:** If the selected opportunity actually passes all 8 **Execute** eligibility criteria (small effort, low risk, easy reversibility, single repo, disjoint file set, no active Critical/High incident, no auth/RLS/service/baseline redesign, no breaking major dependency upgrade, green automated verification, positive + negative controls), remind the user they can run **Execute** directly without PROJ overhead and confirm they still want a full PROJ before proceeding.
5. Confirm there are **no blocking product open questions** and **zero raw secrets or weaponized exploit payloads** in any text to be promoted. If product-level scope, UX, or contract trade-offs remain unsettled, stop promotion and route to `beerfac_concept`.

---

## Step 2 — Hand off the selected work

Confirm the scope, exclusions and protected items with the user. Do not allocate a project, write artifacts, launch another skill or use `/compact`. Give this filled-in prompt for a new session.

> Use beerfac_tech-concept in <workspace> for Opportunity <N> from <projects>/_debt-collector-security/<run-id>/. Apply the selection rules in @SKILLS_HOME@/beerfac_debt-collector_security/references/promote.md. Review <evidence paths and revisions>. Preserve <invariants and protected items>. Scope and exclusions are <agreed bounds>. Suggested theme or existing project is <theme or exact ID>. Open decisions are <list or none>.
