# Discovery & Evaluation Scouts

Read the section assigned to your scout role before exploring the repository.

## Delegation Contract

Every scout obeys these rules:

- **Read-only:** never edit, create, or delete files in the code repo or `<projects>`.
- **Not alone:** other scouts and the lead agent are inspecting the codebase concurrently. Stay within your assigned lens or evaluation role and do not duplicate another scout's deliverable.
- **Evidence-first & protected-item check:** every finding must cite measured baseline numbers or concrete file paths, line numbers, or test names. A finding without evidence goes to the report as `unverified` and never enters a work package. Always check protected status: if a test is tied to a written decision record, is a regression guard for a bug, is the sole test mapped to an acceptance criterion, or rests on subjective judgment rather than evidence, flag `protected: true` instead of recommending removal.
- **Structured findings (Wave 1):** return findings as a concise list of objects with these 11 fields (plus any role-specific fields below) — not prose or raw command logs:
  `id`, `lens`, `area`, `files`, `claim`, `evidence`, `action`, `est_time_saved_s`, `protection_effect` (`none | risk | gain`), `protected` (`bool`), `confidence` (`high | medium | low`).
- **Scope boundary:** tests, test configuration, fixtures, test helpers, and CI test execution only. Never propose production-code edits as a test opportunity; if production-code structure blocks testability, capture it in one line for the `beerfac_debt-collector_code` hand-off.

### Scout Model Tiers

Route scouts by wave so broad read-only suite inspection stays fast while protection auditing and prioritization receive the strongest reasoning:

| Wave | Scouts | Model Tier | Rationale |
| --- | --- | --- | --- |
| Wave 1 (Discovery) | Structure & Time Scout, Worthless Tests Scout, Merge & Refactor Scout, Coverage & AC Gaps Scout | **standard** | Broad read-only timing, config, test-file, coverage, and AC exploration |
| Wave 2 (Evaluation) | Protection & Regression Reviewer, Suite Impact Strategist | **strong** | Protection-loss auditing, flake-risk judgment, classification challenge, and impact sequencing |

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

## Research Baseline & Judgement Calls

All scouts and the lead judge proposals against the same test-suite principles:

- **Three levers move together:** less wall-clock time, fewer tests that protect nothing, and stronger protection where the app is exposed. A faster suite that lost real protection is a loss, and so is a bigger suite nobody can afford to run.
- **Baseline-first measurement:** anchor every speed or coverage claim to the Phase 1 baseline; guessing where wall-clock time goes is usually wrong.
- **Deleting is a claim that something is useless:** the cost of a wrong delete is invisible until a bug ships, so require concrete evidence (and coverage diff where feasible). When unsure, keep the test and find the saving somewhere structural — time is usually won in setup, isolation, and parallelism long before it is won by deleting tests.
- **Speed that adds flakiness is not speed:** a suite people rerun until green has no signal. Prefer fewer, stable tests over a faster, noisy suite.
- **New tests are cheap to write and expensive to keep:** add one only where a real behaviour is unprotected, keep it fast and deterministic, and prefer extending a table-driven test over creating a new file.
- **Rarer gates are a legitimate tool:** slow volume or load tests that prove a bound a single change seldom moves can move to a once-per-release command, as long as they still run somewhere and the owner of that decision agrees.
- **Scope and routing boundaries:**
  - **`test-only bounded`** — edits tests, test config, fixtures, or helpers only, stays inside one repository disjoint from active worktrees/branches, needs no runner/framework replacement, no new external/containerized test service, and no architecture-baseline override → eligible for **Execute**.
  - **`architectural test initiative`** — test-runner/framework replacement, new containerized DB/contract harness, multi-repo test architecture, or architecture-baseline change → eligible for **Promote** straight into `beerfac_tech-concept`.
  - **`product bug / code debt / behavior change`** — failing tests caused by a product bug route to `beerfac_bugfixing`; production-code testability refactors go to **Code-debt hand-off** (`beerfac_debt-collector_code`); product-behavior or acceptance-criteria changes route to `beerfac_concept`.

---

## Wave 1: Discovery Scouts (run in parallel, standard tier)

Launch all four scouts together in Phase 2 (or split by large suite area when a suite is huge). Every Wave 1 scout receives the Run Frame, the Phase 1 orientation notes, the Phase 1 baseline timings/coverage, and the initial protected-item list.

Alongside findings, return concise map evidence even for areas without problems. Structure & Time supplies measured suite costs and local theme token sources. Worthless Tests identifies weak assertions and protected proofs. Merge & Refactor traces fixture dependencies. Coverage & AC Gaps cites behaviors, named assertions and gaps with paths and lines.

### 1. Structure & Time Scout

**Mission:**
Find where wall-clock time goes and identify the cheapest structural fix that preserves every assertion. Look for:

- Worker count and parallelism well below the machine's cores; per-file isolation turned on where tests do not need it (isolation re-imports modules per file and can dominate runtime in large suites); E2E running serially or with one worker when specs are independent.
- Heavy setup repeated per test or per file: building a database per file instead of cloning one template, booting a server per spec, re-seeding data that is read-only.
- Tests that wait with fixed sleeps instead of conditions; very long timeouts masking slow code; retries hiding flakiness.
- Everything running in every loop: slow volume/load tests, full-browser coverage of cases a unit test covers, suites that only need to run before release (rarer gates).
- Duplicate layers: the same behaviour asserted in unit, integration, and E2E — keep it at the cheapest layer that can fail for the right reason, and keep one thin E2E path.
- Test commands that run suites sequentially when they could run side by side; unbalanced CI sharding (use per-file durations from the baseline to rebalance).
- Typecheck or lint running inside test commands when CI already runs them.

Always state what each structural change **risks** (new shared-state flakes, port clashes, DB contention) and **how it will be verified**.

**Required Return Format:**
- **Wall-clock bottleneck summary:** top measured time sinks citing exact baseline durations and files.
- **Structured findings (11-field objects):** include `risks` (shared state, ports, DB contention) and `verification_plan` on every item.

### 2. Worthless Tests Scout

**Mission:**
Identify removal candidates only when one of these seven criteria holds and you can prove it:

- **Tautology or no assertion:** asserts a constant, a mock's own return value, that a function was called when the call is the implementation, or never asserts at all.
- **Mock-only:** everything real is mocked away, so only the mock is tested.
- **Duplicate:** another test makes the same assertion on the same behaviour — name that other test explicitly.
- **Dead target:** tests code, a route, a component, or a flag that no longer exists.
- **Frozen history replay:** replays an already-applied migration or one-time data change against an old state, when every environment is past it and a fresh-path test of the resulting state remains.
- **Implementation-coupled snapshot:** large snapshots nobody reads that break on every harmless change and are always updated blindly.
- **Permanently skipped:** skipped with no reason and no ticket.

**Explicit non-reasons to remove:**
- `"it is slow"` — fix or move it structurally instead.
- `"it is flaky"` — diagnose it; a flaky test of real behaviour is a bug in the test.
- `"I do not understand it"` — never recommend deletion without proof.

For every candidate, state what uniquely covered lines or behaviours would be lost (coverage diff by running the suite without it when feasible) and what else covers the same behaviour. Flag `protected: true` whenever the test is tied to a decision record, is a regression guard, is the sole proof of an AC, or depends on a judgment call.

**Required Return Format:**
- **Structured findings (11-field objects):** include `criterion` (one of the 7 above), `unique_coverage_loss` (coverage diff or confirmed `none`), and `covered_elsewhere_by` (exact file/test name) on every item.
- **Inspected and kept:** brief note of suspicious tests verified to protect real behaviour (and why they stay).

### 3. Merge & Refactor Scout

**Mission:**
Find structural cleanups inside test code that shrink maintenance cost and speed up parallel scheduling without losing any tested case:

- Near-identical tests differing only in input: fold into a table-driven / parameterised test.
- Several files that each build the same fixture: extract one shared helper or fixture.
- One enormous file that serialises a parallel run: split along its natural seams.
- Test helpers duplicated across areas: consolidate into one shared helper.
- Naming and structure: tests whose names do not say what behaviour they protect.
- Brittle selectors/locators and test-id usage in E2E that causes churn.

A merge **must** keep every distinct case — count the cases before and after.

**Required Return Format:**
- **Structured findings (11-field objects):** include `refactor_kind` (`table-fold | shared-fixture | split-file | shared-helper | naming | brittle-selector`) and, for every merge, exact `cases_before` and `cases_after` counts.

### 4. Coverage & AC Gaps Scout

**Mission:**
Find real unprotected behaviour — never chase a coverage percentage:

- **Coverage:** from the baseline coverage report, take uncovered files and branches and rank by risk: business rules, calculations, permission checks, data mutations, parsing/formatting, and error paths first; generated code, type definitions, trivial getters, and pure wiring last. Explicitly state which uncovered lines matter and which do not so nobody writes tests to chase a percentage.
- **Acceptance criteria:** where the repo has requirements (PRDs in `<projects>/PROJ-*/2_PRDs/`, specs, issue AC lists, feature files), build an `AC -> tests that prove it` table. An AC with no test, or whose only test would pass if the feature were broken, is a gap. If the repo has no requirements, state that explicitly and skip the AC table, relying on coverage and risk alone.
- **Escapes:** `fixme`/`skip` tests with a reason, recent bug-fix commits without a regression test, and known flakes are inputs for repair or new tests.

For every gap, specify the **behaviour** to protect, the **cheapest layer** to test it at, the **target file** to put the test in (prefer extending a table-driven test over adding a new file), and the **model tier** (`light | standard | strong`) needed to write it.

**Required Return Format:**
- **Structured findings (11-field objects):** include `behaviour`, `cheapest_layer`, `target_file`, and `model_tier` (`light | standard | strong`) on every gap.
- **AC coverage table:** `AC -> tests that prove it` (or an explicit statement that the repo has no written requirements).
- **Low-value uncovered code:** uncovered files/lines deliberately skipped (generated code, types, trivial getters, pure wiring).

---

## Wave 2: Evaluation Scouts (run in parallel after Phase 3 synthesis, strong tier)

Do **not** launch Wave 2 until Phase 3 has synthesized the candidate list and consolidated the protected-item list. Review both maps even with zero candidates. Pass both Wave 2 scouts the draft maps, the full **Phase 3 Candidate List**, the Phase 1 baseline, the consolidated protected-item list, and the Run Frame.

### 5. Protection & Regression Reviewer

**Mission:**
- Audit every candidate delete, merge, isolation/parallelism change, or rarer-gate move for lost unique coverage, silent assertion weakening, or `protected: true` violations (decision-backed tests, regression guards, sole AC proofs, judgment-based removals).
- Identify flake hazards introduced by speed-ups (shared mutable state, port clashes, DB contention, race conditions, hidden ordering dependencies) and prescribe exact **3–5x consecutive stress-run verification commands** for changed or newly parallelised suites.
- Propose concrete **test-suite fitness functions** (suite wall-clock budgets, CI shard-balance checks, lint rules banning fixed sleeps or unreasoned skips, coverage guards on critical modules) that stop test debt from returning, fitting existing tooling wherever possible.
- Do **not** propose production-code refactors as test opportunities. If a testability or flakiness root cause lives in production code, capture it in one line per item for the **`beerfac_debt-collector_code` hand-off**.

**Required Return Format:**
- **Map review:** independently trace critical behavior-to-assertion links and protected tests across both views. Cite corrections and unresolved gaps.
- **Per-candidate protection & flake review:** for each Opportunity `N`, provide:
  - `risk_level` (`low | medium | high`) and `reversibility` (`easy | moderate | hard`)
  - `protection_audit`: any unique coverage or assertion at risk of loss, and whether second-opinion diff review is required
  - `protected_items_touched`: protected tests affected (must remain held for user decision)
  - `flake_risks`: shared-state, port, DB, or timing hazards and mitigation
  - `verification_and_stress_commands`: baseline commands plus the exact 3–5x stress-run command
- **Fitness function candidates:** for each proposed guard, give `target_opportunity`, `debt_prevented`, `mechanism` (timing budget, lint rule, coverage guard, CI shard/flake check), and `tooling_fit` (uses existing stack vs. small addition).
- **Code-debt hand-off notes (optional):** one-line observations for `beerfac_debt-collector_code`, with file paths, strictly separated from test opportunities.

### 6. Suite Impact Strategist

**Mission:**
- Challenge every candidate on real measured wall-clock savings vs. protection gain vs. effort and reversibility; ruthlessly demote or reject percentage-chasing tests, risky deletes with minor speed payoff, or invasive rewrites with weak return.
- Order surviving opportunities so **cheap, safe, high-saving structural and cleanup work runs first** and **gap-filling runs last** (leaner, faster suite before adding new tests).
- Verify or challenge each candidate's classification (`test-only bounded` vs. `architectural test initiative` vs. `product bug / code debt / behavior change`) against all five Execute eligibility gates:
  1. `Product behavior change: none (test-only)` — edits tests, test config, fixtures, or test helpers only (zero production-code edits)
  2. Bounded to a single repository and disjoint from active worktrees/branches
  3. No test-runner/framework replacement, no new external/containerized test service, and no architecture-baseline override
  4. Protected items explicitly flagged (and always held for user confirmation, even in pre-approved mode)
  5. Test and coverage commands available in the repo
- Assign the exact pipeline entry point per candidate:
  - `direct execute (via Execute)` — bounded test-only opportunity passing all five Execute eligibility gates
  - `beerfac_tech-concept (via Promote)` — large or architectural test-infrastructure initiative (runner/framework replacement, containerized DB/contract harness, multi-repo test architecture, architecture-baseline change) with clear evidence and zero product-behavior change
  - `beerfac_architecture (existing PROJ)` — changes cross-cutting test architecture for an existing PROJ that already has approved PRDs
  - `beerfac_4-dev` — existing PROJ already has approved PRDs and approved architecture
  - `beerfac_bugfixing` — failing test exposes an actual product bug
  - `beerfac_debt-collector_code` — root cause is production-code coupling or testability debt requiring production refactors
  - `beerfac_concept` — requires changing product behavior or acceptance criteria
  - `documentation owner` — primary gap is missing or stale test/system documentation
  - `none` — low value, weak evidence, or premature right now

**Required Return Format:**
- **Map review:** verify fixture relationships and timing claims against the baseline. Flag unsupported projections and changes without opportunities.
- **Ranked recommendation table:** ordered list of opportunities with `opportunity_id`, `classification` (`test-only bounded | architectural test initiative | product bug / code debt / behavior change`), `recommended_entry` (`direct execute (via Execute) | beerfac_tech-concept (via Promote) | beerfac_architecture (existing PROJ) | beerfac_4-dev | beerfac_bugfixing | beerfac_debt-collector_code | beerfac_concept | documentation owner | none`), `est_time_saved`, `protection_effect` (`none | risk | gain`), `effort` (`small | medium | large`), and `rationale` (1–2 sentences).
- **Classification challenges:** any Phase 3 candidate whose `test-only bounded` status fails an Execute eligibility gate (hidden production-code edit, runner replacement, baseline override, or protected-item conflict) and whether a safe bounded slice can be split out.
- **Postpone or reject list:** candidates that should wait or be dropped, with clear reasons.
- **Sequencing note:** confirm cheap/safe/high-saving work first and gap-filling last, and highlight which 1–2 opportunities give the highest leverage or unlock the rest.
