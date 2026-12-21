# Debt Collector: Security — Promote Mode

Promote turns a user-selected, **behavior-preserving security hardening** opportunity from `<projects>/_debt-collector-security/SDEBT-.../` directly into an architecture-ready PROJ (`0_context/seed.md` + validated `2_PRDs/PROJ-<X>-PRD-*.md`), skipping `beerfac_concept` and handing off to `beerfac_architecture` (Step 3).

**Hard rules in Promote Mode:**
- Never edit production code, tests, schemas, workflows, package files, or `docs/`.
- Never include raw secrets, tokens, real PII, or weaponized exploit payloads in any promoted artifact.
- Author all newly created PROJ artifacts (`0_context/seed.md`, `2_PRDs/PROJ-<X>-PRD-*.md`) in English; converse with the user in their language. Preserve identifiers, file paths, and redacted verbatim evidence.
- Never write `state.json` or `findings.json` manually; use `factory state` and `factory findings` / `factory review`.
- Never auto-invoke `beerfac_architecture` or `/compact` at the end; stop at the session boundary with a copyable start prompt.

---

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
4. **Product-behavior & scope gate:** Verify `Product behavior change: none (behavior-preserving hardening)` on every selected opportunity and check routing boundaries before allocating a PROJ:
   - **Product / UX / contract change:** If the opportunity alters observable UX/UI, user-visible RBAC roles/permissions, privacy/deletion UX, or breaking public API/auth contracts without an already-approved contract, **stop promotion immediately** (do not allocate a PROJ number or write PRDs). Ask the user whether to:
     - **(a)** route it to `beerfac_concept` (using the Concept Seed in `pipeline-input.md` if it covers the selected opportunity, or deriving a concise Concept Seed from that opportunity's section in `debt-collector-report.md`), or
     - **(b)** narrow the scope to a purely behavior-preserving hardening slice first.
   - **Urgent active incident:** If the opportunity is an urgent active Critical/High vulnerability or an exposed/committed secret, **stop promotion immediately** and route it to `beerfac_bugfixing` (and remind the user of manual secret rotation/revocation where applicable) instead of queuing it behind a multi-step PROJ.
   - **Non-security code or test debt:** If the opportunity's primary work is a non-security production-code refactor or general test-suite cleanup/optimization, **stop promotion immediately** and redirect to `beerfac_debt-collector_code` or `beerfac_debt-collector_tests`.
   - **Small Execute-eligible fix:** If the selected opportunity actually passes all 8 **Execute** eligibility criteria (small effort, low risk, easy reversibility, single repo, disjoint file set, no active Critical/High incident, no auth/RLS/service/baseline redesign, no breaking major dependency upgrade, green automated verification, positive + negative controls), remind the user they can run **Execute** directly without PROJ overhead and confirm they still want a full PROJ before proceeding.
5. Confirm there are **no blocking product open questions** and **zero raw secrets or weaponized exploit payloads** in any text to be promoted. If product-level scope, UX, or contract trade-offs remain unsettled, stop promotion and route to `beerfac_concept`.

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

Write `<projects>/PROJ-<X>-<theme>/0_context/seed.md` as a compact security-architecture context pack linking the source run folder (`_debt-collector-security/<run-id>/`):

```markdown
# PROJ-<X> Context Seed — <Security Hardening Title>

> Promoted from `beerfac_debt-collector_security` as a behavior-preserving security hardening initiative — intentionally skips `1_concept/`; PRDs in `2_PRDs/` are authoritative.

- **Source Run:** `_debt-collector-security/<run-id>/`
- **Promoted Opportunity:** Opportunity <N> — <Name>

## Threat Surface & Redacted Evidence
- <concise summary of affected entry points, trust boundaries, verified reachability, and key file paths from `threat-surface.md`, `debt-collector-report.md`, and `evidence-index.md` — zero raw secrets or exploit scripts>

## Target Security Controls
- <simplest centralized control, single enforcement point, fail-closed default, or isolation boundary>

## Protected Invariants
- <observable UX, public API/auth contracts, legitimate caller flows, data integrity, and zero-downtime deployment invariants that must not change>

## Related ADR Candidates
- <copied or summarized security-architecture entries from `adr-candidates.md`, or `None.`>

## Proposed Security Fitness Functions
- <copied or summarized automated drift guards from `fitness-functions.md`, or `None.`>

## Security-Baseline & Rule Candidates
- <copied or summarized proposals for `docs/security-baseline.md`, `docs/review-checklist.md`, or `AGENTS.md`, or `None.`>

## Migration, Verification & Rollback Constraints
- <positive-control + negative-control test expectations, role-switched RLS verification where applicable, phased cutover plan, and rollback path>
```

### 3b. Security Hardening PRD (`2_PRDs/PROJ-<X>-PRD-1-<slug>.md`)

Write one focused PRD by default (`PROJ-<X>-PRD-1-<slug>.md`, using a short kebab-case `<slug>`). Split into `PRD-2` only if the user bundled two independent security boundaries that can be verified and deployed independently.

Every promoted PRD **must** pass `factory check prds` strictly:

- **Filename:** `PROJ-<X>-PRD-1-<slug>.md` (kebab-case `<slug>`).
- **Single H1:** `# PROJ-<X>-PRD-1: <Security Hardening Title>` — must match the PROJ and PRD numbers in the filename, and no other `# ` heading may appear outside fenced code blocks.
- **Status section:** `## Status: Draft` — inline text directly after `Status:` is required by the validator. Update to `## Status: Approved` only after explicit user sign-off in Step 5.
- **User Stories (`## User Stories`):** 1 to 5 focused security hardening stories using exact `### US-<N>: <Title>` headings (`US-1`, `US-2`, …). Every story must contain:
  - Non-empty `**Given**`, `**When**`, and `**Then**` lines (plus optional `**And**`).
  - Its own uniquely numbered `- [ ] AC-<N>: Positive — ...` and `- [ ] AC-<N>: Negative — ...` criteria (`AC-1`, `AC-2`, … unique across the entire PRD; **no orphan ACs outside stories**).
  - Typical security hardening story breakdown:
    - `US-1`: Positive-control & negative-control security regression safety net (proves the gap before hardening and locks legitimate caller behavior)
    - `US-2`: Target security control & single enforcement point (closes the trust-boundary weakness fail-closed while preserving legitimate callers)
    - `US-3`: Phased migration / cutover & rollback safety *(if applicable)*
    - `US-4`: Automated security fitness functions preventing control bypass or drift *(if applicable)*
- **Required non-empty sections:** `## Edge Cases`, `## Dependencies`, `## Technical Requirements`.
- **Technical Requirements boundary:** Record protected invariants, fail-closed and compliance constraints, role-switched RLS verification expectations (when applicable), fitness expectations, and security ADR candidate questions for `beerfac_architecture` to settle. Write **WHAT** and **WHY** only — **no code snippets or implementation HOW**, leaving concrete technical design to `beerfac_architecture`.
- **Open Questions (`## Open Questions`):** Write `None.` or `- [ ] Q-<X>-<nn> · ask: <role> · <question>` (middle dot `·` with spaces; `<nn>` two+ digits from `01`; valid roles: `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security`, `ops`). Only non-blocking security-architecture or implementation questions may remain here; blocking product questions block promotion.

Compliant PRD template:

```markdown
# PROJ-<X>-PRD-1: <Security Hardening Title>

## Status: Draft

## User Stories

### US-1: Lock positive and negative security controls behind an automated safety net
**Given** the current <entry point / trust boundary> behavior for both authorized and untrusted callers
**When** automated positive-control and negative-control security regression tests are run before and after hardening
**Then** unsafe, unauthorized, or malformed requests are demonstrably rejected while legitimate callers retain identical observable behavior

**Acceptance Criteria:**
- [ ] AC-1: Negative — Negative-control tests verify that <unsafe, unauthorized, cross-tenant, or malformed case> is rejected fail-closed without leaking sensitive details
- [ ] AC-2: Positive — Positive-control tests verify that legitimate <caller/role/flow> requests continue to succeed with unchanged public contracts and error semantics

### US-2: Enforce <target security control> at a single enforcement point
**Given** the current trust-boundary gap across <affected routes, modules, or policies>
**When** <target security control> is enforced centrally across all in-scope entry points
**Then** no bypass path remains open within scope and every request passes through the hardened control

**Acceptance Criteria:**
- [ ] AC-3: Positive — All in-scope entry points enforce <target security control> consistently with fail-closed defaults
- [ ] AC-4: Negative — A denied request via a legacy route is rejected without a state change.

### US-3: Execute phased hardening cutover and rollback safely *(include if applicable)*
**Given** active callers and live data currently rely on <existing boundary or policy>
**When** the hardened control rolls out across bounded migration phases
**Then** each phase remains deployable, observable, and reversible without locking out legitimate callers or widening exposure

**Acceptance Criteria:**
- [ ] AC-5: Positive — Phased rollout and rollback criteria are defined and verified for each cutover stage without data loss or legitimate-traffic breakage
- [ ] AC-7: Negative — A failed rollout check stops cutover and restores the last verified state without data loss.

### US-4: Enforce automated security fitness functions *(include if applicable)*
**Given** the hardened security control is active
**When** automated checks run locally and in CI
**Then** any reintroduced unsafe sink, missing guard, unpinned action, or policy bypass fails the check automatically

**Acceptance Criteria:**
- [ ] AC-6: Positive — Automated security fitness check(s) guard against recurrence of <control bypass or unsafe pattern> and pass on the hardened codebase
- [ ] AC-8: Negative — A deliberate violation of the protected rule fails the automated check.

## Edge Cases
- <Auth/session expiry, spoofed headers, cross-tenant ID tampering, malformed/oversized payloads, fail-closed fallback, or partial-migration rollback edge case>

## Dependencies
- <Internal modules, auth/DB roles, CI workflows, sibling PROJs, or `None.`>

## Technical Requirements
- **Protected invariants:** <observable UX, public API/auth contracts, legitimate caller compatibility, and zero-downtime constraints>
- **Security & fail-closed constraints:** <single enforcement point expectation, least-privilege defaults, redacted logging, and role-switched non-superuser RLS verification where DB policies apply>
- **Fitness expectations:** <lightweight security drift guards that architecture must place in CI/lint/tests>
- **Security architecture questions / ADR candidates to settle:** <open structural security decisions from `adr-candidates.md` — no implementation code>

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
    <projects>/_debt-collector-security/<run-id>/debt-collector-report.md \
    <projects>/_debt-collector-security/<run-id>/threat-surface.md \
    <projects>/_debt-collector-security/<run-id>/adr-candidates.md \
    <projects>/_debt-collector-security/<run-id>/fitness-functions.md \
    docs/security-baseline.md docs/ARCHITECTURE.md docs/GUIDELINES.md \
<!-- only:claude,codex -->
  --author-provider <current-writer> --round 1
<!-- /only -->
<!-- only:antigravity -->
  --author-provider antigravity --author-model "<session-model>" --round 1
<!-- /only -->
```

- Drop any nonexistent `--ground-truth` path before running (missing files exit `1`); **never** drop a PRD from `--artifacts`.
- Findings live in `2_PRDs/findings.json` via `factory findings`.
- Reconcile findings cleanly within the promoted security-hardening scope (rewrite affected sections directly without narrated-diff notes), update reconciled finding statuses via `factory findings`, re-run `factory check prds`, and then re-run `factory review requirements` with `--round 2`, then `--round 3` while findings remain. Stop early when no open findings remain; exit `0` may still include Medium/Low.
- Remaining Critical/High findings after round 3, or exit `1` (review did not run), **block handoff**.
- If review uncovers a product, UX, or contract decision that violates the behavior-preserving hardening boundary, stop promotion and ask the user whether to narrow scope or route to `beerfac_concept`.

---

## Step 5 — User Approval, Commit & Handoff to `beerfac_architecture`

1. Present a concise summary of the promoted PRD(s) — stories, key positive/negative-control ACs, protected invariants, any non-blocking open security-architecture questions — and the cross-review result for explicit user approval.
2. If the user requests changes, edit the PRD(s) (and `0_context/seed.md` if affected), re-run `factory check prds`, and automatically re-run `factory review requirements` before presenting again.
3. After explicit user approval:
   - Update `## Status: Draft` to `## Status: Approved` in each promoted PRD and re-run `factory check prds`.
   - Commit the promoted PROJ artifacts in `<projects>`:

```bash
git -C <projects> add PROJ-<X>-<theme> && git -C <projects> commit -m "docs(PROJ-<X>): promote security-debt opportunity to hardening PRD"
```

4. **Stop at the session boundary.** Do not auto-invoke `beerfac_architecture` or `/compact`, and do not write a separate session-context file. End with this copyable start prompt for a new user-started session:

```text
Use beerfac_architecture for PROJ-<X>-<theme>.
Workspace: <repo-path>
PRD directory: <projects>/PROJ-<X>-<theme>/2_PRDs
Context seed: <projects>/PROJ-<X>-<theme>/0_context/seed.md
Source debt-collector run: <projects>/_debt-collector-security/<run-id>/
Note: Promoted directly from beerfac_debt-collector_security as a behavior-preserving security hardening initiative (no 1_concept/ by design; PRDs in 2_PRDs/ are authoritative).
```
