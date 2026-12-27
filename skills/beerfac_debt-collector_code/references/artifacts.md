# Debt Collector: Code — Artifacts & Templates

Every Discovery run writes seven English files into one run folder:

```text
<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/
  debt-collector-report.md
  pipeline-input.md
  adr-candidates.md
  fitness-functions.md
  evidence-index.md
  architecture.json
  architecture.html
```

Use the [architecture guide](architecture.md) for the discovery graph and complete offline report. Execute and Promote still work with earlier Markdown-only runs.

Keep raw transcripts out of the report. Cite concrete file paths, commands, and metrics in `evidence-index.md`, and keep every opportunity concrete enough to promote directly into `beerfac_tech-concept` (pure refactor) or seed `beerfac_concept` (product/behavior change).

---

## 1. `debt-collector-report.md`

### Run Frame

Open `debt-collector-report.md` with the run frame before listing opportunities:

```markdown
# Code Debt Report — CDEBT-YYYYMMDD-HHMM-<scope-slug>

[Open the complete offline report](architecture.html)

## Run Frame

- **Scope:** <whole repository | specific modules, layers, or subsystems>
- **Assumptions:** <product/roadmap assumptions, risk appetite, refactor horizon>
- **Protected Constraints:** <observable behavior, public APIs, schemas, auth, billing, or deployment invariants that must hold>
- **Evidence Sources:** <repo instructions, docs, git history, Sonar evidence or local fallback, static searches, code inspection, scouts run>
- **What This Run Will Not Do:** <no code/schema/test edits, no automatic PROJ creation, no test-suite debt opportunities (`beerfac_debt-collector_tests`), no dedicated security audits (`beerfac_debt-collector_security`)>
```

### Refactoring register

Before the opportunity sections include every verified flag from the current map, including deferred work. Group repeated locations under the same ID. Use the exact heading below and one table row per ID with the plain ID in the first column. Record zero in prose without a table if none were verified. Keep coverage gaps separate.

```markdown
## Refactoring register

| Flag | Location(s) | Cost or risk | Behavior-preserving change | Disposition |
|---|---|---|---|---|
| R1 | <path:line, symbol> | <observed impact> | <specific remedy> | <Opportunity N, tracked reference or reason deferred> |
```

### Prioritization Rubric

Score each candidate opportunity from **1 to 5** across all seven dimensions (higher is always better):

| Dimension | 1 (Weakest) | 3 (Moderate) | 5 (Strongest) |
|---|---|---|---|
| **Delivery impact** | Negligible effect on feature speed | Noticeably eases changes in one active area | Unblocks or sharply accelerates upcoming delivery |
| **Maintenance impact** | Minor local cleanup | Reduces boilerplate or unclear ownership in a subsystem | Removes major cognitive load or multi-file change coupling |
| **Risk reduction** | Mostly cosmetic | Reduces localized fragility or duplicated logic | Eliminates recurring production risk or silent drift |
| **Evidence strength** | Sparse or inferred from one file | Multiple files/flows confirm the pattern | Backed by code paths, traced flows, docs, and git churn |
| **Testability** | Hard to protect or verify safely | Verifiable with targeted characterization tests | Straightforward characterization tests and automated checks |
| **Effort** *(lower is better)* | Large multi-phase overhaul | Medium bounded subsystem refactor | Small, tightly scoped change |
| **Reversibility** *(easier is better)* | Hard or costly to roll back | Reversible with a coordinated revert or dual-path step | Trivial or incremental rollback |

Include a summary scoring table at the top of the report. Mark an opportunity `recommended` only when it has strong evidence, a safe incremental migration path, and clear validation. Large refactors are acceptable only when broken into safe phases. Reject any opportunity that cannot be made buildable or validated.

### Opportunity Template (Architecture & PRD-Ready)

Every opportunity must carry enough structure and testable criteria to enter `beerfac_tech-concept` via Promote (for pure refactors) or `beerfac_concept` (when behavior changes):

```markdown
## Opportunity <N>: <Name>

**Status:** candidate | recommended | postpone
**Type:** architecture | code | data-flow | documentation | infrastructure | process | UX
**Behavior change:** none (pure refactor) | yes (product/contract change)
**Scope:** <modules/files/features>
**Effort:** small | medium | large
**Risk:** low | medium | high
**Reversibility:** easy | moderate | hard
**Recommended pipeline entry:** <one value from the pipeline routing table below>

### Problem
<What no longer fits the current product/codebase and why it slows delivery or raises risk.>

### Evidence
- `<path>`: <specific code, flow, churn, or doc evidence>
- `<path>`: <specific code, flow, churn, or doc evidence>

### Why The Old Shape May Have Made Sense
<Fair interpretation of the original design and what changed since then.>

### Target Shape
<The simplest future data structure, boundary, ownership, or data flow that makes upcoming work easier.>

### Migration Strategy
1. <Safe incremental step — e.g., add characterization tests around current behavior>
2. <Introduce or consolidate the target boundary alongside the old path>
3. <Cut over callers incrementally and remove superseded code>

### PRD-Ready Story & AC Draft

#### US-1: <Refactor or simplification story title>
**Given** <current system state, callers, or existing behavior>
**When** <the structural change or cutover is applied>
**Then** <observable behavior remains unchanged while the target boundary/invariant holds>
**And** <automated fitness checks guard against regression or drift>

**Acceptance Criteria:**
- [ ] AC-1: Positive — <Behavior preservation — existing user flows, outputs, and public contracts remain unchanged>
- [ ] AC-2: Positive — <Structural target — target boundary, ownership, or simplified data flow is in place and superseded paths are removed>
- [ ] AC-3: Negative — <Fitness function — automated check fails if the old coupling or drift returns>

*(Add `US-2`, `US-3`, … when the refactor naturally separates characterization safety net, structural cutover, cleanup, and fitness checks.)*

- **Edge Cases:** <boundary inputs, in-flight state, error/retry paths, concurrency, partial-migration rollback>
- **Dependencies:** <internal modules, external integrations, sibling PROJs, or `None.`>
- **Technical Requirements:** <protected invariants, non-functional constraints, fitness expectations — WHAT/WHY only, no implementation code>

### Safety Net
- **Characterization tests:** <existing flows/contracts to lock before touching production code>
- **E2E checks:** <critical user/API journeys that must stay green>
- **Fitness functions:** <concrete boundary, import, schema, or contract checks>
- **Rollback:** <how to revert safely at each phase>

### Success Criteria
- <Measurable structural or delivery outcome>
```

### Test-Debt Hand-Off

End `debt-collector-report.md` with a short hand-off section for `beerfac_debt-collector_tests`. Never turn test-suite problems into opportunities in this report:

```markdown
## Test-Debt Hand-Off

- `<path or suite>`: <one-line test-suite observation — slow, flaky, redundant, or missing general coverage — for `beerfac_debt-collector_tests`>
```

If scouts noticed no test-suite issues, write the single line `None observed.` under `## Test-Debt Hand-Off`.

### Security-Debt Hand-Off

Follow with a short hand-off section for `beerfac_debt-collector_security`. Never turn dedicated security-audit or hardening findings into code-debt opportunities in this report:

```markdown
## Security-Debt Hand-Off

- `<path or surface>`: <one-line security observation — auth/authz gap, injection/secret risk, unsafe default, or missing hardening — for `beerfac_debt-collector_security`>
```

If scouts noticed no security issues, write the single line `None observed.` under `## Security-Debt Hand-Off`.

---

## 2. `pipeline-input.md`

`pipeline-input.md` is the concise, actionable handoff summary for the next step. Keep it short enough to read in one glance or paste directly into the next skill.

### Recommended Next Action Rules

| Condition | Recommended Pipeline Entry | Action |
|---|---|---|
| Small, low-risk, easily reversible pure refactor (single repo, bounded disjoint file set, no DB, stored or serialized format, API, auth, tenancy, security, billing or baseline changes, no new runtime dependencies, green automated verification) | `direct execute (via Execute)` | Say `Execute Opportunity <N>` to run approved, model-tiered refactor packages on an isolated git worktree branch without PROJ overhead. |
| Medium/large or architectural behavior-preserving production-code refactor (**default**) | `beerfac_tech-concept (via Promote)` | Confirm eligibility and hand off the selected evidence for joint concept and PRD review. |
| Changes observable user/product behavior, UI, or breaking public contracts, or needs product-level scope/trade-off approval | `beerfac_concept` | Start `beerfac_concept` with the Concept Seed below. |
| Existing PROJ already has approved PRDs and the finding changes cross-cutting technical decisions | `beerfac_architecture (existing PROJ)` | Feed the finding into `beerfac_architecture` for that PROJ. |
| Existing PROJ already has approved PRDs and approved architecture | `beerfac_4-dev` | Feed into wave planning for that PROJ. |
| Main gap is missing or outdated documentation | `documentation owner` | Ask the documentation owner to bring docs in sync. |
| Finding is primarily security hardening rather than structural code debt | `beerfac_debt-collector_security` | Hand off to `beerfac_debt-collector_security` (do not run as a code-debt refactor). |
| Evidence does not justify the effort or risk | `none` | Do not pursue; record why in the report. |

When no candidate survives, record the evidence gaps and `none` in the seed, with no execution or promotion prompt. Otherwise use **Template A** or **Template B** matching the top recommended opportunity (if a run recommends both a pure refactor and a product-changing opportunity, use the template for the primary recommendation and note the secondary entry briefly). When the top recommendation is `direct execute (via Execute)`, Template A can still be used (adjusting `Recommended Next Action` to `Execute Opportunity <N>`) so the scope, invariants, and verification commands are ready in one place.

### Template A — Refactor Seed (for Promote -> `beerfac_tech-concept`)

```markdown
# Pipeline Input — CDEBT-YYYYMMDD-HHMM-<scope-slug>

## Recommended Next Action

Promote Opportunity <N> into `beerfac_tech-concept` because this is a behavior-preserving production-code refactor with strong evidence and no product-behavior changes.
Say `Promote Opportunity <N>` to verify eligibility and prepare the handoff to `beerfac_tech-concept`.

## Refactor Seed

- **Opportunity ID & Proposed PROJ Theme Slug:** Opportunity <N> — `<short-kebab-theme>`
- **Desired Structural Outcome:** <what structural problem is resolved and what future work gets easier>
- **Protected Behavioral Invariants:**
  - <observable user behavior, public API/schema, auth, or deployment invariant that must not change>
- **Candidate Scope:**
  - **Include:** <modules, boundaries, flows>
  - **Exclude:** <explicit non-goals and untouched areas>
- **Story & AC Summary:**
  - `US-1`: <short summary + key behavior-preservation / structural / fitness ACs>
  - `US-2`: <short summary if applicable>
- **Key Edge Cases & Dependencies:**
  - <critical edge case or rollback constraint>
  - <internal/external/sibling-PROJ dependency, or `None.`>
- **Technical Constraints & Fitness Functions:**
  - <non-functional constraint, migration rule, or drift check to enforce>
- **Open Architecture Questions:**
  - <technical design question for `beerfac_architecture` to settle, or `None.`>
- **Risks To Carry Forward:**
  - <migration, coupling, or verification risk>
- **Source Artifacts:**
  - `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/debt-collector-report.md`
  - `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/adr-candidates.md`
  - `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/fitness-functions.md`
  - `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/evidence-index.md`
```

### Template B — Concept Seed (for `beerfac_concept`, only when behavior changes)

```markdown
# Pipeline Input — CDEBT-YYYYMMDD-HHMM-<scope-slug>

## Recommended Next Action

Use `beerfac_concept` next because Opportunity <N> changes observable user behavior, UI, or a breaking public contract (or needs product-level scope/trade-off approval).

## Concept Seed

- **Desired Outcome:** <what should be true for the product and maintainers after this project>
- **Problem:** <current architecture/codebase pain framed in product-delivery terms>
- **Current Evidence:**
  - `<path>`: <short evidence>
  - `<path>`: <short evidence>
- **Target State:** <plain-language description of the intended future state>
- **Non-Goals:**
  - <what the pipeline must not expand into>
- **Protected Constraints:**
  - <behavior, API, data, security, or deployment constraints>
- **Success Metrics:**
  - <measurable delivery, reliability, or product outcome>
- **Candidate Scope:**
  - **Include:** <areas in scope>
  - **Exclude:** <areas out of scope>
- **Suggested PRD Themes:**
  - <theme 1>
  - <theme 2>
- **Architecture Questions:**
  - <technical question the pipeline should settle>
- **Risks To Carry Forward:**
  - <migration, contract, or user-impact risk>
- **Source Artifacts:**
  - `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/debt-collector-report.md`
  - `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/adr-candidates.md`
  - `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/fitness-functions.md`
  - `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/evidence-index.md`
```

---

## 3. `adr-candidates.md`

Record each cross-cutting or load-bearing architecture decision uncovered by the run. If no durable decision is needed, write `No ADR candidates identified in this run.`

```markdown
# ADR Candidates — CDEBT-YYYYMMDD-HHMM-<scope-slug>

## ADR Candidate: <Title>

**Status:** proposed
**Context:** <why this decision exists now and what evidence/forces triggered it>
**Decision:** <recommended architectural direction>
**Alternatives Considered:**
- <alternative 1 and its trade-off>
- <alternative 2 and its trade-off>
**Consequences:**
- Positive: <expected benefit>
- Negative: <cost, constraint, or migration overhead>
**Supersedes:** <existing ADR, doc section, or implicit convention, or `None`>
**Landing:** accepted candidates become D-<X>-<NN> entries via the checkpoint decision log, then docs/DECISIONS.md at P7 — no separate ADR files
**Related Opportunity:** Opportunity <N>
```

---

## 4. `fitness-functions.md`

Propose concrete, repeatable checks that stop the same architectural drift from returning after the refactor.

**Tooling rule:** Do not invent heavy tooling unless justified. Prefer the repository's existing test runner, linter, type checker, or a small dependency-free script; propose a dedicated new tool only when the repo already has a place for it or the prevented risk clearly outweighs the maintenance cost.

Draw from these categories as applicable:

- **Dependency-boundary tests** — forbid imports across module/layer boundaries or enforce one-way dependency flow.
- **Import rules** — linter or static checks blocking direct access to internal modules or deprecated wrappers.
- **Contract tests** — lock API, event, or cross-module interface shapes across callers and providers.
- **Characterization tests** — pin current observable behavior before and during an incremental refactor.
- **E2E smoke tests** — verify critical end-to-end user or system flows survive structural cutover.
- **Schema/data-flow validation** — assert canonical data ownership, single-source-of-truth validation, or migration invariants.
- **Justified complexity/file-size thresholds** — propose caps only when size or complexity directly correlates with a proven change-coupling or defect risk.
- **Doc freshness checks** — verify architecture-critical docs stay aligned with routes, modules, or exported contracts.

Use this entry structure:

```markdown
# Fitness Functions — CDEBT-YYYYMMDD-HHMM-<scope-slug>

## FF-<N>: <Check Name>

- **Category:** dependency-boundary | import-rule | contract | characterization | e2e-smoke | schema-data-flow | complexity-threshold | doc-freshness
- **Related Opportunity:** Opportunity <N>
- **Drift Prevented:** <exact coupling, duplication, or regression this check catches>
- **Target Files / Scope:** `<paths or globs>`
- **Command / Enforcement:** `<concrete command or CI/lint hook>`
- **Tooling Fit:** <reuses existing runner/linter, or explicit justification if new tooling is proposed>
```

---

## 5. `evidence-index.md`

Provide a compact, traceable index of everything supporting the report. Do not dump raw transcripts or full command logs.

```markdown
# Evidence Index — CDEBT-YYYYMMDD-HHMM-<scope-slug>

## Files Inspected
- `<path>` — <why it mattered>

## Commands Run
- `<exact read-only command>` — <short takeaway or count>

## Key Metrics
- **Sonar:** <reused, partial or unavailable, with project, revision, branch or PR, scope, source references and any fallback reason as applicable>
- <hotspots, git churn counts, large file line counts, fan-in/fan-out, or coverage of touched production code>

## Architecture Coverage
- <data structures inspected, definitions, writers, readers, conversions, justified complexity and unverified consumers>
- <grouped caller → callee sites with both source locations, sampled flows, excluded callers and unresolved dispatch>
- <mapped boundaries, exclusions, unresolved dynamic links and evidence gaps>
- <metric definitions, commands and scope, separating measurements from projections>
- <design token source paths or reason for fallback>
- <review challenges to current and proposed maps, resulting corrections and remaining dissent>

## Scout Summaries
- **Codebase Cartographer:** <concise findings and top paths>
- **Feature Flow Tracer:** <flow summaries, interface hotspots and affected callers>
- **Architecture Historian:** <concise decision timeline and strained decisions>
- **Simplicity Refactorer:** <data structure findings, alternatives and risks>
- **Refactor Safety Reviewer:** <flag IDs checked, duplicates, contract preservation checks, safety net, fitness candidates, and any test-debt or security-debt hand-off notes>
- **Delivery Impact Strategist:** <missing or unjustified flags, verified change coupling, ranking rationale and recommended entry>
- **Execution note:** <roles delegated, batched or completed locally and any limitations>
```
