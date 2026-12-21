# Debt Collector: Code — Promote Mode

Promote turns a user-selected, **behavior-preserving** refactor opportunity from `<projects>/_debt-collector-code/CDEBT-.../` directly into an architecture-ready PROJ (`0_context/seed.md` + validated `2_PRDs/PROJ-<X>-PRD-*.md`), skipping `beerfac_concept` and handing off to `beerfac_architecture` (Step 3).

**Hard rules in Promote Mode:**
- Never edit production code, tests, schemas, package files, or `docs/`.
- Author all newly created PROJ artifacts (`0_context/seed.md`, `2_PRDs/PROJ-<X>-PRD-*.md`) in English; converse with the user in their language. Preserve identifiers, file paths, and verbatim evidence.
- Never write `state.json` or `findings.json` manually; use `factory state` and `factory findings` / `factory review`.
- Never auto-invoke `beerfac_architecture` or `/compact` at the end; stop at the session boundary with a copyable start prompt.

---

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

Write `<projects>/PROJ-<X>-<theme>/0_context/seed.md` as a compact architecture context pack linking the source run folder (`_debt-collector-code/CDEBT-.../`):

```markdown
# PROJ-<X> Context Seed — <Refactor Title>

> Promoted from `beerfac_debt-collector_code` as a behavior-preserving refactor — intentionally skips `1_concept/`; PRDs in `2_PRDs/` are authoritative.

- **Source Run:** `_debt-collector-code/<run-id>/`
- **Promoted Opportunity:** Opportunity <N> — <Name>

## Problem & Evidence
- <concise problem summary with key file paths and metrics from `debt-collector-report.md` and `evidence-index.md`>

## Target Structural Direction
- <simplest target boundary, ownership, or data-flow shape>

## Protected Invariants
- <observable user behavior, API/schema contracts, auth/security, and deployment invariants that must not change>

## Related ADR Candidates
- <copied or summarized entries from `adr-candidates.md`, or `None.`>

## Proposed Fitness Functions
- <copied or summarized drift checks from `fitness-functions.md`, or `None.`>

## Migration & Rollback Constraints
- <phased cutover expectations, characterization safety net, and rollback path>
```

### 3b. Refactor PRD (`2_PRDs/PROJ-<X>-PRD-1-<slug>.md`)

Write one focused PRD by default (`PROJ-<X>-PRD-1-<slug>.md`, using a short kebab-case `<slug>`). Split into `PRD-2` only if the user bundled two independent architectural units that can be tested and deployed independently.

Every promoted PRD **must** pass `factory check prds` strictly:

- **Filename:** `PROJ-<X>-PRD-1-<slug>.md` (kebab-case `<slug>`).
- **Single H1:** `# PROJ-<X>-PRD-1: <Refactor Title>` — must match the PROJ and PRD numbers in the filename, and no other `# ` heading may appear outside fenced code blocks.
- **Status section:** `## Status: Draft` — inline text directly after `Status:` is required by the validator. Update to `## Status: Approved` only after explicit user sign-off in Step 5.
- **User Stories (`## User Stories`):** 1 to 5 focused refactor stories using exact `### US-<N>: <Title>` headings (`US-1`, `US-2`, …). Every story must contain:
  - Non-empty `**Given**`, `**When**`, and `**Then**` lines (plus optional `**And**`).
  - Its own uniquely numbered `- [ ] AC-<N>: Positive — ...` and `- [ ] AC-<N>: Negative — ...` criteria (`AC-1`, `AC-2`, … unique across the entire PRD; **no orphan ACs outside stories**).
  - Typical pure-refactor story breakdown:
    - `US-1`: Characterization safety net & behavioral preservation (existing flows and contracts remain unchanged)
    - `US-2`: Target structural boundary, consolidation, or data-flow simplification
    - `US-3`: Migration / cutover safety and cleanup of superseded paths *(if applicable)*
    - `US-4`: Architecture fitness functions preventing drift recurrence *(if applicable)*
- **Required non-empty sections:** `## Edge Cases`, `## Dependencies`, `## Technical Requirements`.
- **Technical Requirements boundary:** Record protected invariants, non-functional constraints, fitness function expectations, and ADR candidate questions for `beerfac_architecture` to settle. Write **WHAT** and **WHY** only — **no code snippets or implementation HOW**, leaving concrete technical design to `beerfac_architecture`.
- **Open Questions (`## Open Questions`):** Write `None.` or `- [ ] Q-<X>-<nn> · ask: <role> · <question>` (middle dot `·` with spaces; `<nn>` two+ digits from `01`; valid roles: `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security`, `ops`). Only non-blocking architecture or implementation questions may remain here; blocking product questions block promotion.

Compliant PRD template:

```markdown
# PROJ-<X>-PRD-1: <Refactor Title>

## Status: Draft

## User Stories

### US-1: Preserve existing behavior behind a characterization safety net
**Given** the current <module/flow> behavior and contracts in production
**When** characterization tests and E2E checks lock the observable inputs, outputs, and side effects before structural edits
**Then** all existing user flows, API/schema contracts, and error semantics remain unchanged throughout the refactor

**Acceptance Criteria:**
- [ ] AC-1: Positive — Characterization tests cover the existing <flows/contracts> and pass before and after structural changes
- [ ] AC-2: Negative — Rejected input returns the original error and leaves persisted data unchanged.

### US-2: Establish <target structural boundary or simplified data flow>
**Given** the current coupling across <existing modules/files>
**When** responsibilities are consolidated behind <target boundary/ownership>
**Then** future changes to <domain capability> stay isolated within the target boundary without multi-module ripple

**Acceptance Criteria:**
- [ ] AC-3: Positive — <Target structural outcome is verifiable against the touched modules>
- [ ] AC-4: Negative — Attempting to import the retired duplicate path fails the boundary check.

### US-3: Execute safe incremental cutover and rollback *(include if applicable)*
**Given** callers currently depend on the legacy path
**When** callers migrate incrementally to the target boundary
**Then** each migration phase remains deployable and reversible without downtime or data loss

**Acceptance Criteria:**
- [ ] AC-5: Positive — Cutover completes in bounded phases with verified rollback steps at each phase
- [ ] AC-7: Negative — A failed rollout check stops cutover and restores the last verified state without data loss.

### US-4: Enforce architecture fitness functions *(include if applicable)*
**Given** the refactored boundary is in place
**When** automated checks run locally and in CI
**Then** any reintroduced forbidden dependency, bypass, or structural drift fails the check

**Acceptance Criteria:**
- [ ] AC-6: Positive — Automated fitness check(s) enforce <boundary/import/contract rule> and pass on the refactored codebase
- [ ] AC-8: Negative — A deliberate violation of the protected rule fails the automated check.

## Edge Cases
- <Boundary, migration, concurrency, partial-failure, or rollback edge case>

## Dependencies
- <Internal modules, external integrations, sibling PROJs, or `None.`>

## Technical Requirements
- **Protected invariants:** <observable behavior, public contracts, tenancy/security, and deployment constraints>
- **Non-functional constraints:** <performance, memory, latency, or zero-downtime migration constraints>
- **Fitness expectations:** <drift checks that architecture must place and keep lightweight>
- **Architecture questions / ADR candidates to settle:** <open structural decisions from `adr-candidates.md` — no implementation code>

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
    <projects>/_debt-collector-code/<run-id>/debt-collector-report.md \
    <projects>/_debt-collector-code/<run-id>/adr-candidates.md \
    <projects>/_debt-collector-code/<run-id>/fitness-functions.md \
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
- Reconcile findings cleanly within the promoted refactor scope (rewrite affected sections directly without narrated-diff notes), update reconciled finding statuses via `factory findings`, re-run `factory check prds`, and then re-run `factory review requirements` with `--round 2`, then `--round 3` while findings remain. Stop early when no open findings remain; exit `0` may still include Medium/Low.
- Remaining Critical/High findings after round 3, or exit `1` (review did not run), **block handoff**.
- If review uncovers a product or contract decision that violates the pure-refactor boundary, stop promotion and ask the user whether to narrow scope or route to `beerfac_concept`.

---

## Step 5 — User Approval, Commit & Handoff to `beerfac_architecture`

1. Present a concise summary of the promoted PRD(s) — stories, key ACs, protected invariants, any non-blocking open architecture questions — and the cross-review result for explicit user approval.
2. If the user requests changes, edit the PRD(s) (and `0_context/seed.md` if affected), re-run `factory check prds`, and automatically re-run `factory review requirements` before presenting again.
3. After explicit user approval:
   - Update `## Status: Draft` to `## Status: Approved` in each promoted PRD and re-run `factory check prds`.
   - Commit the promoted PROJ artifacts in `<projects>`:

```bash
git -C <projects> add PROJ-<X>-<theme> && git -C <projects> commit -m "docs(PROJ-<X>): promote code-debt opportunity to refactor PRD"
```

4. **Stop at the session boundary.** Do not auto-invoke `beerfac_architecture` or `/compact`, and do not write a separate session-context file. End with this copyable start prompt for a new user-started session:

```text
Use beerfac_architecture for PROJ-<X>-<theme>.
Workspace: <repo-path>
PRD directory: <projects>/PROJ-<X>-<theme>/2_PRDs
Context seed: <projects>/PROJ-<X>-<theme>/0_context/seed.md
Source debt-collector run: <projects>/_debt-collector-code/<run-id>/
Note: Promoted directly from beerfac_debt-collector_code as a behavior-preserving refactor (no 1_concept/ by design; PRDs in 2_PRDs/ are authoritative).
```
