# Debt Collector: Tests — Artifacts & Templates

Every Discover run writes nine English files into one run folder:

```text
<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/
  orientation.md
  baseline.md
  debt-collector-report.md
  pipeline-input.md
  adr-candidates.md
  fitness-functions.md
  evidence-index.md
  test-map.json
  test-map.html
```

Follow the [test map guide](map.md) for the discovery graph and complete offline report. Execute and Promote still accept older Markdown-only runs.

Keep raw transcripts out of the report. Save machine-readable reporter and coverage files alongside the run folder (or record their exact paths in `baseline.md` and `evidence-index.md`), and keep every opportunity concrete enough to run via **Execute** (bounded test-only improvements), promote directly into `beerfac_tech-concept` via **Promote** (large or architectural test-infrastructure initiatives), or seed `beerfac_concept` (product behavior or acceptance-criteria ambiguity).

---

## 1. `orientation.md`

Record what exists in the repository's test setup before measuring or judging it:

```markdown
# Test Orientation — TDEBT-YYYYMMDD-HHMM-<repo-slug>

## Test Commands & Layers

| Layer | Command | Dependencies (DB, built app, ports, locks) | CI Invocation |
| --- | --- | --- | --- |
| Unit | `<cmd>` | <none / fixture setup> | `<workflow / job or none>` |
| Integration | `<cmd>` | <local DB, port, lock> | `<workflow / job or none>` |
| E2E | `<cmd>` | <built app, browser, seeded DB> | `<workflow / job or none>` |
| Scale / Load *(if any)* | `<cmd>` | <requirements> | `<workflow / job or manual>` |
| Coverage | `<cmd>` | <reporter format & output path> | `<workflow / job or none>` |

## Runner & Harness Configuration

- **Test runner(s) & config files:** `<paths>`
- **Workers & parallelism:** <worker count, sharding, serial flags>
- **Isolation:** <per-file isolation, module reset, DB/container strategy>
- **Retries & timeouts:** <retry counts, global/per-test timeouts>
- **Shared fixtures & setup files:** `<paths and brief summary of what runs globally or per file>`

## Protected Items

Items that must **always** wait for explicit user confirmation before removal, weakening, or major change:

| Item (File / Test) | Protection Reason | Source Reference |
| --- | --- | --- |
| `<path>:<line or test name>` | decision record \| regression guard \| sole AC proof \| reasoned skip/fixme | `<D-X-NN, PRD AC-N, issue/commit, or comment>` |

*(If none were found during orientation, write `None identified during orientation — scouts will flag any discovered during analysis.`)*

## Active Branches & Worktrees

Output summary of `git worktree list` (and active branches) so Discover and Execute stay out of the way of in-flight PROJs:

- `<worktree-path>` — `<branch>` (`<note on touched area if known>`)
```

---

## 2. `baseline.md`

Record the measured pre-change numbers on a clean checkout with the repository's normal worker settings. Every later speed or coverage claim must trace back to this file.

```markdown
# Test Baseline — TDEBT-YYYYMMDD-HHMM-<repo-slug>

- **Commit:** `<base-sha>`
- **Date:** `<YYYY-MM-DD>`
- **Environment:** `<OS, CPU cores, runtime versions, normal worker settings>`

## Suite Summary

| Suite | Exact Command | Wall-Clock Duration | Pass | Fail | Skipped | Reporter Artifact |
| --- | --- | --- | --- | --- | --- | --- |
| Unit | `<cmd>` | `<Xs>` | `<N>` | `<N>` | `<N>` | `<path or n/a>` |
| Integration | `<cmd>` | `<Xs>` | `<N>` | `<N>` | `<N>` | `<path or n/a>` |
| E2E | `<cmd>` | `<Xs>` | `<N>` | `<N>` | `<N>` | `<path or n/a>` |
| **Total** | — | `<Xs>` | `<N>` | `<N>` | `<N>` | — |

## Top 20 Slowest Test Files

*(Extracted from reporter JSON/JUnit when available; if the runner does not emit per-file timings, state that and list the slowest measured groups.)*

| Rank | Test File | Duration | Suite | Notes |
| --- | --- | --- | --- | --- |
| 1 | `<path>` | `<Xs>` | `<suite>` | `<setup cost, serial lock, sleeps, etc.>` |

## Coverage Summary

- **Command:** `<exact coverage command>`
- **Machine-readable report:** `<path to lcov / json-summary / cobertura report, or n/a>`
- **Overall:** `<lines / branches / functions / statements percentages>`
- **Notable uncovered critical modules:**
  - `<path>`: `<coverage %>` — `<business rules, permissions, mutations, or error paths exposed>`

## Pre-Existing Failures (Classified)

Every test that failed on the clean baseline was rerun alone once and classified (never blindly fixed):

| Test (`path:name`) | Isolated Rerun Result | Classification | Evidence / Note |
| --- | --- | --- | --- |
| `<path>:<test>` | pass \| fail | known flake \| product bug \| broken setup | `<short observed failure or setup error>` |

*(If all suites passed cleanly, write `None — clean baseline passed with zero failures.`)*
```

---

## 3. `debt-collector-report.md`

### Run Frame

Open `debt-collector-report.md` with the run frame before listing opportunities:

```markdown
# Test Debt Report — TDEBT-YYYYMMDD-HHMM-<repo-slug>

[Open the complete offline report](test-map.html)

## Run Frame

- **Scope:** <whole test suite | specific test layers, packages, or directories>
- **Assumptions:** <acceptable CI runtime budget, local loop expectations, risk tolerance>
- **Protected Constraints:** <protected items from orientation.md, acceptance criteria, coverage floors, active worktrees to avoid>
- **Evidence Sources:** <orientation.md, baseline.md, reporter JSON/JUnit, coverage report, PRDs/specs, scouts run>
- **What This Run Will Not Do:** <no test or production-code edits during Discover, no automatic PROJ creation, no production-code refactors (noted in Code-Debt Hand-Off only)>
```

### Prioritization Rubric

Score each candidate opportunity from **1 to 5** across all seven dimensions (higher is always better):

| Dimension | 1 (Weakest) | 3 (Moderate) | 5 (Strongest) |
| --- | --- | --- | --- |
| **Wall-clock impact** | Negligible runtime change | Noticeably speeds up one test suite | Cuts major wall-clock time across the everyday dev or CI loop |
| **Protection impact** | No gain, or carries risk requiring extra verification | Maintains protection cleanly or fills a moderate gap | Closes a critical business-rule, permission, calculation, or AC gap |
| **Flake/risk reduction** | Mostly cosmetic | Reduces localized brittleness or repeated setup | Eliminates recurring flakes, hidden retries, or shared-state contention |
| **Evidence strength** | Sparse or inferred from one file | Supported by multiple files or timings | Backed by baseline timings, coverage diff, AC mapping, and verified code paths |
| **Verifiability** | Hard to prove preservation or stability | Verifiable via suite rerun and coverage check | Straightforward before/after timing, coverage guard, and 3–5× stress run |
| **Effort** *(lower is better)* | Large multi-suite or framework overhaul | Medium bounded harness or suite refactor | Small, tightly scoped test-only change |
| **Reversibility** *(easier is better)* | Hard or costly to roll back | Reversible with a coordinated revert | Trivial single-commit revert |

Include a summary scoring table at the top of the report. Mark an opportunity `recommended` only when backed by concrete evidence (file, line, timing, coverage, or AC link). Any unverified claim stays out of opportunities and work packages (note it as unverified in `evidence-index.md`).

### Opportunity Template (PRD-Ready)

Every opportunity must carry enough evidence and testable criteria to execute directly via **Execute** (for bounded test-only improvements), enter `beerfac_tech-concept` via **Promote** (for large or architectural test-infrastructure initiatives), or seed `beerfac_concept` (when product behavior or AC ambiguity requires product approval):

```markdown
## Opportunity <N>: <Name>

**Status:** candidate | recommended | postpone
**Lever:** structure | remove | merge | refactor | add | test-architecture
**Product behavior change:** none (test-only) | none (test-architecture) | yes (product/AC change)
**Scope:** <suites/directories/files>
**Expected time saved:** <~X s per run (from baseline.md) | none (protection gain)>
**Protection effect:** none | risk (<what could be lost>) | gain (<behaviour or AC protected>)
**Protected items touched:** none | <list>
**Effort:** small | medium | large
**Risk:** low | medium | high
**Reversibility:** easy | moderate | hard
**Recommended pipeline entry:** `direct execute (via Execute)` | `beerfac_tech-concept (via Promote)` | `beerfac_architecture (existing PROJ)` | `beerfac_4-dev` | `beerfac_bugfixing` | `beerfac_debt-collector_code` | `beerfac_concept` | `documentation owner` | `none`

### Problem
<What slows down the suite, adds noise/flakes, wastes maintenance, or leaves real product behaviour unprotected.>

### Evidence
- `<path>:<line>` — <baseline timing, coverage line/branch gap, AC mapping, or specific redundancy/flake proof>
- `<path>:<line>` — <supporting evidence and what else protects the same behaviour>

### Target Shape
<The simplest test structure, harness configuration, or coverage layout that achieves faster feedback without losing real protection.>

### Execution or Migration Strategy
1. <Safe incremental step — e.g., verify baseline or isolate config/fixture change>
2. <Apply bounded test-only or test-infrastructure change>
3. <Verify suite pass, coverage preservation, and 3–5× flake stress runs>

### PRD-Ready Story & AC Draft

#### US-1: <Test improvement or test-architecture story title>
**Given** <current suite baseline, test harness state, or unprotected behaviour>
**When** <the structural change, consolidation, gap coverage, or harness migration is applied>
**Then** <the suite achieves the target speed, stability, or protection without altering product behaviour>
**And** <automated verification and coverage/fitness guards confirm no regression or new flakes>

**Acceptance Criteria:**
- [ ] AC-1: Positive — <Measurable speed, stability, cleanup, or coverage/AC protection outcome>
- [ ] AC-2: Negative — <Preservation guarantee — existing distinct test cases, AC proofs, and critical-module coverage remain intact>
- [ ] AC-3: Positive — <Stability check — changed or newly parallelised suites pass 3–5 consecutive stress runs with zero intermittent failures>

*(Add `US-2`, `US-3`, … when an architectural initiative separates safety baseline, harness/runner migration, suite cutover, and fitness checks.)*

- **Edge Cases:** <shared-state leakage under parallelism, port/DB contention, CI shard skew, pre-existing flakes, rollback path>
- **Dependencies:** <test runners, DB templates, CI workflows, sibling PROJs, or `None.`>
- **Technical Requirements:** <protected constraints, runtime budgets, isolation guarantees, coverage floors — WHAT/WHY only, no implementation code>

### Safety Net
- **Coverage guard:** <uniquely covered modules/lines that must not drop>
- **Case-count / AC preservation:** <exact case count or AC links that must stay covered>
- **Flake stress runs:** <suites and exact commands to run 3–5× consecutively>
- **Rollback:** <how to revert cleanly if timing regresses or flakes appear>

### Success Criteria
- <Measurable wall-clock, flake-rate, coverage, or AC-traceability outcome>
```

### Protected Items Summary

After listing opportunities, add a consolidated section for every protected item touched or flagged during analysis:

```markdown
## Protected Items Summary

| Item | Why Protected | Related Opportunity | Question For User |
| --- | --- | --- | --- |
| `<path>:<test>` | <decision record / regression guard / sole AC proof / reasoned skip/fixme / judgment claim> | Opportunity <N> | <specific decision needed from the user> |
```

If no protected items were touched or flagged, write `None flagged.` under `## Protected Items Summary`.

### Code-Debt Hand-Off

End `debt-collector-report.md` with a short hand-off section for `beerfac_debt-collector_code`. Never turn production-code refactors into test-debt opportunities in this report:

```markdown
## Code-Debt Hand-Off

- `<path or module>`: <one-line production-code testability or architecture observation — tight coupling, hidden globals, missing seams — for `beerfac_debt-collector_code`>
```

If scouts noticed no production-code issues, write the single line `None observed.` under `## Code-Debt Hand-Off`.

---

## 4. `pipeline-input.md`

`pipeline-input.md` is the concise, actionable handoff summary for the next step. Keep it short enough to read in one glance or paste directly into the next skill.

### Recommended Next Action Rules

| Condition | Recommended Pipeline Entry | Action |
| --- | --- | --- |
| Bounded test-only improvement passing all 5 Execute eligibility criteria (zero production-code edits, single repo disjoint from active worktrees, no runner/framework replacement or new containerized service or baseline override, protected items flagged, test & coverage commands available) | `direct execute (via Execute)` | Say `Execute Opportunity <N>` to run approved, model-tiered test work packages on an isolated git worktree branch without PROJ overhead. |
| Large or architectural test-infrastructure initiative (`Product behavior change: none (test-architecture)` or `none (test-only)` — e.g., test-runner/framework replacement, new external/containerized test service, cross-suite DB/harness redesign, or `docs/ARCHITECTURE.md` baseline override) | `beerfac_tech-concept (via Promote)` | Confirm eligibility and hand off the selected evidence for joint concept and PRD review. |
| Existing PROJ already has approved PRDs and the finding changes cross-cutting test-infrastructure or verification decisions for that PROJ | `beerfac_architecture (existing PROJ)` | Feed the finding into `beerfac_architecture` for that PROJ. |
| Existing PROJ already has approved PRDs and approved architecture, and the test work fits directly into wave planning | `beerfac_4-dev` | Feed into wave planning for that PROJ. |
| Baseline or analysis exposed a real production bug (pre-existing failure or test failing due to wrong product behavior) | `beerfac_bugfixing` | Route the reproduced product defect to `beerfac_bugfixing` (record the observed failure without editing tests during discovery). |
| Root cause of slow, brittle, or untestable tests is production-code coupling or missing seams rather than test structure | `beerfac_debt-collector_code` | Hand off to `beerfac_debt-collector_code` using the Code-Debt Hand-Off notes. |
| Opportunity alters observable product behavior, UI, or contracts, or depends on ambiguous/conflicting acceptance criteria requiring product approval | `beerfac_concept` | Start `beerfac_concept` with the Concept Seed below. |
| Main gap is missing or outdated test strategy, local test setup, or decision documentation | `documentation owner` | Ask the documentation owner to bring docs in sync. |
| Evidence does not justify the effort or risk | `none` | Do not pursue; record why in the report. |

With no supported opportunity, record the evidence gaps and `none` without an action prompt. Otherwise use **Template A** or **Template B** matching the top recommended opportunity (if a run recommends multiple entries, use the template for the primary recommendation and note secondary entries briefly).

### Template A — Test-Debt Action Seed (for Execute or Promote -> `beerfac_tech-concept`)

```markdown
# Pipeline Input — TDEBT-YYYYMMDD-HHMM-<repo-slug>

## Recommended Next Action

<Execute Opportunity <N> directly on an isolated branch (passes all Execute eligibility gates) | Promote Opportunity <N> into `beerfac_tech-concept` because this is a test-architecture initiative requiring cross-suite design and no product-behavior changes.>
Say `Promote Opportunity <N>` to verify eligibility and prepare the handoff to `beerfac_tech-concept`.

## Test-Debt Action Seed

- **Opportunity ID & Proposed Slug:** Opportunity <N> — `<short-kebab-theme>`
- **Desired Outcome:** <target wall-clock reduction, flake elimination, coverage/AC protection gain, or test-harness architecture>
- **Baseline Snapshot:** <key wall-clock durations, test counts, coverage summary from `baseline.md`>
- **Protected Invariants & Protected Items:**
  - <critical modules, AC proofs, coverage floors, and any flagged protected items requiring user confirmation>
- **Candidate Scope:**
  - **Include:** <suites, test configs, fixtures, helpers>
  - **Exclude:** <production code, untouched suites, active worktrees>
- **Story & AC Summary:**
  - `US-1`: <short summary + key speed/protection/stability ACs>
  - `US-2`: <short summary if applicable>
- **Key Edge Cases & Dependencies:**
  - <parallelism/DB/port contention, CI sharding, rollback constraint>
  - <runner, container, CI workflow, or sibling PROJ dependency, or `None.`>
- **Technical Constraints & Fitness Functions:**
  - <runtime budget, coverage ratchet, flake stress-run target, or lint rule>
- **Open Questions:**
  - <protected-item or test-architecture question to settle, or `None.`>
- **Risks To Carry Forward:**
  - <flake risk, coverage-drop risk, or harness migration risk>
- **Source Artifacts:**
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/orientation.md`
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/baseline.md`
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/debt-collector-report.md`
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/adr-candidates.md`
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/fitness-functions.md`
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/evidence-index.md`
```

### Template B — Concept Seed (for `beerfac_concept`, only when product behavior or AC ambiguity requires product approval)

```markdown
# Pipeline Input — TDEBT-YYYYMMDD-HHMM-<repo-slug>

## Recommended Next Action

Use `beerfac_concept` next because Opportunity <N> requires a product-behavior decision or resolves ambiguous/conflicting acceptance criteria before tests can lock the intended behaviour.

## Concept Seed

- **Desired Outcome:** <what product behaviour or acceptance criteria must be clarified and verified>
- **Problem:** <test gap, conflicting assertions, or ambiguous behaviour discovered during test-debt analysis>
- **Current Evidence:**
  - `<path>`: <short evidence from baseline, tests, or PRDs>
  - `<path>`: <short evidence>
- **Target State:** <plain-language description of the clarified product behaviour and verification boundary>
- **Non-Goals:**
  - <what the pipeline must not expand into>
- **Protected Constraints:**
  - <existing contracts, backward compatibility, or protected test guards>
- **Success Metrics:**
  - <clear AC coverage, zero ambiguous specs, measurable suite outcome>
- **Candidate Scope:**
  - **Include:** <areas in scope>
  - **Exclude:** <areas out of scope>
- **Suggested PRD Themes:**
  - <theme 1>
  - <theme 2>
- **Open Product & Architecture Questions:**
  - <decision the pipeline must settle>
- **Risks To Carry Forward:**
  - <user-impact, contract, or verification risk>
- **Source Artifacts:**
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/orientation.md`
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/baseline.md`
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/debt-collector-report.md`
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/adr-candidates.md`
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/fitness-functions.md`
  - `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/evidence-index.md`
```

---

## 5. `adr-candidates.md`

Record each durable test-architecture decision uncovered by the run (for example, test-runner choice, DB isolation/template strategy, E2E layering boundary, or rarer release-gate placement for load/scale suites). If no durable decision is needed, write `No ADR candidates identified in this run.`

```markdown
# ADR Candidates — TDEBT-YYYYMMDD-HHMM-<repo-slug>

## ADR Candidate: <Title>

**Status:** proposed
**Context:** <why this test-architecture decision exists now and what baseline metrics/forces triggered it>
**Decision:** <recommended test-architecture direction>
**Alternatives Considered:**
- <alternative 1 and its trade-off>
- <alternative 2 and its trade-off>
**Consequences:**
- Positive: <expected wall-clock, stability, or protection benefit>
- Negative: <maintenance cost, setup complexity, or constraint>
**Supersedes:** <existing decision, CI config convention, or `None`>
**Landing:** accepted candidates become D-<X>-<NN> entries via the checkpoint decision log, then docs/DECISIONS.md at P7 — no separate ADR files
**Related Opportunity:** Opportunity <N>
```

---

## 6. `fitness-functions.md`

Propose concrete, repeatable suite-health guards that prevent test debt, runtime bloat, coverage erosion, or flakiness from returning.

**Tooling rule:** Do not invent heavy tooling unless justified. Prefer the repository's existing test runner, coverage reporter, linter, CI workflow, or a small dependency-free script; propose a dedicated new tool only when the repo already has a place for it or the prevented risk clearly outweighs the maintenance cost.

Draw from these categories as applicable:

- **Per-suite runtime budgets** — fail or warn when a unit/integration/E2E suite exceeds its target wall-clock ceiling or a single test file dominates shard runtime.
- **Coverage / ratchet guards** — enforce coverage floors or no-regression ratchets on critical business-rule, permission, calculation, and mutation modules (not vanity repo-wide percentages).
- **AC-to-test traceability checks** — verify every active PRD acceptance criterion maps to at least one real test case.
- **Flake / retry limits** — cap runner retries, fail on silent retry masking, or schedule periodic repeat-run checks on parallel suites.
- **Shard-balance checks** — flag CI shards drifting out of balance using reporter duration JSON/JUnit.
- **Test-hygiene lint rules** — forbid fixed sleeps (`setTimeout` / `sleep` waits), committed `.only`, or `.skip`/`fixme` without a written reason or ticket.

Use this entry structure:

```markdown
# Fitness Functions — TDEBT-YYYYMMDD-HHMM-<repo-slug>

## FF-<N>: <Check Name>

- **Category:** runtime-budget | coverage-ratchet | ac-traceability | flake-retry-limit | shard-balance | test-hygiene-lint
- **Related Opportunity:** Opportunity <N>
- **Drift Prevented:** <exact test-debt regression — runtime creep, coverage drop, fixed sleeps, or flake masking — this check catches>
- **Target Files / Scope:** `<paths, suites, or globs>`
- **Command / Enforcement:** `<concrete command, runner config, or CI/lint hook>`
- **Tooling Fit:** <reuses existing runner/linter/CI, or explicit justification if new tooling is proposed>
```

---

## 7. `evidence-index.md`

Provide a compact, traceable index of everything supporting the report. Do not dump raw transcripts or full command logs.

```markdown
# Evidence Index — TDEBT-YYYYMMDD-HHMM-<repo-slug>

## Files & Configs Inspected
- `<path>` — <why it mattered>

## Commands Run
- `<exact read-only / measurement command>` — <short takeaway, duration, or count>

## Raw Reporter & Coverage Artifacts
- `<path>` — <reporter JSON/JUnit, coverage summary, or lcov output>

## Key Baseline Metrics
- <wall-clock duration per suite, top bottlenecks, pass/fail/skip totals, critical-module coverage, pre-existing failures>

## Test Map Evidence
- <scope, behavior-to-assertion checks, dependency evidence and measurement gaps>
- <design token sources or fallback reason>
- <review disagreements, corrections and remaining limitations>

## Scout Summaries
- **Structure & Time Scout:** <concise bottlenecks, config/isolation findings, and estimated time savings>
- **Worthless Tests Scout:** <concise verified removal candidates, coverage-loss checks, and protected items flagged>
- **Merge & Refactor Scout:** <concise table-driven consolidation, fixture/helper, and file-split findings>
- **Coverage & AC Gaps Scout:** <concise high-risk uncovered modules, AC-to-test gaps, and recent escapes>
- **Protection & Regression Reviewer:** <concise protection-loss audit, flake risks, stress commands, fitness candidates, and code-debt hand-off notes>
- **Suite Impact Strategist:** <concise ranking rationale, classification checks, recommended entries, and sequencing>
- **Unverified claims excluded:** <any scout claim dropped for lacking file/line/timing evidence, or `None.`>
- **Execution note:** <parallel subagents used | ran locally because subagents were unavailable>
```
