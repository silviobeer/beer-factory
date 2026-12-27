# Debt Collector: Code — Execute Mode

Execute runs a user-selected, **small, safe, behavior-preserving** production-code refactor opportunity directly from `<projects>/_debt-collector-code/CDEBT-.../` on an isolated git worktree branch — **without creating a PROJ**.

Trigger Execute **only** when the user explicitly asks to execute an opportunity from an existing run folder (for example, `"execute Opportunity 3"`). Never use Execute to bypass the pipeline for medium, large, architectural, or behavior-changing work.

**Hard rules in Execute Mode:**
- Create **no PROJ** and never touch `state.json`.
- Enforce the hard eligibility gate in Step 1 strictly; if **any** criterion fails, stop and route to **Promote → `beerfac_tech-concept`** or **`beerfac_concept`**.
- Never edit the main checkout or another active worktree. All code edits happen on a newly created isolated git worktree branch.
- Write all execution notes and reports (`packages.md`, `execution-report.md`) inside `<projects>/_debt-collector-code/CDEBT-.../`, **never** inside the code worktree.
- Never spawn an editing worker before the user explicitly approves the work-package plan.
- Never weaken, skip, or delete existing tests or assertions to make verification pass.
- Never merge automatically; open a PR/MR **only** if the user explicitly asked for one.
- Write `packages.md` and `execution-report.md` in English.

---

## Step 1 — Hard Eligibility Gate & Active-Worktree Check

1. Locate the target run folder under `<projects>/_debt-collector-code/CDEBT-.../`. If multiple runs exist and the user did not name one, list them and ask which run to execute from.
2. Read the run folder's source artifacts:
   - `debt-collector-report.md`
   - `fitness-functions.md`
   - `evidence-index.md`
3. Verify that **every** hard eligibility criterion passes for the selected opportunity:
   - `Behavior change: none (pure refactor)`
   - `Effort: small`, `Risk: low`, and `Reversibility: easy`
   - Single repository with a bounded, disjoint file set
   - No database or schema migration
   - No changes to stored or serialized formats, including files, local state, caches, snapshots and queued payloads. Verify compatibility with existing readers and records. If uncertain, stop direct execution.
   - No public API or wire-contract change
   - No auth, tenancy, security, or billing boundary change
   - No `docs/ARCHITECTURE.md` baseline override
   - No new runtime dependencies
   - Existing automated verification commands (tests, typecheck, lint, build) are available in the repo (verified green in Step 2 inside the clean worktree before any package is drafted)
4. **Hard stop on any failure:** If **any** criterion fails, stop immediately before creating a worktree or drafting packages. State which criterion failed and route the opportunity to:
   - **`beerfac_debt-collector_security`** when the work is primarily security hardening or touches auth/tenancy/security controls,
   - **Promote → `beerfac_tech-concept`** when it is still a behavior-preserving production-code refactor (e.g., medium/large effort, moderate/high risk, cross-boundary impact, or a `docs/ARCHITECTURE.md` change), or
   - **`beerfac_concept`** when it changes observable product behavior, UI, or public contracts.
5. Check active branches and worktrees (`git worktree list`) so this execution stays completely out of the way of any in-flight PROJ or parallel work. If target files overlap with an active worktree or in-flight branch, warn the user and stop rather than colliding with ongoing work.

---

## Step 2 — Worktree Isolation & Clean Baseline

1. Create an isolated git worktree on a new branch cut from the default branch (for example, `chore/code-debt-<YYYYMMDD>-<slug>`). Never edit the main checkout or another active worktree:

```bash
git worktree add -b chore/code-debt-<YYYYMMDD>-<slug> <worktree-path> <default-branch>
```

2. Keep all execution working notes and reports (`packages.md`, `execution-report.md`) inside the existing run folder `<projects>/_debt-collector-code/CDEBT-.../`, **never** inside `<worktree-path>`.
3. Run the repository's verification commands (build, typecheck, lint, and relevant test suites) once inside the clean worktree and record the exact commands and baseline pass/fail counts.
4. **Green-baseline gate:** If the clean baseline is already red on touched areas (or on repo-wide build, typecheck, or lint), stop immediately, remove the unused worktree and branch (`git worktree remove <worktree-path>` and `git branch -D chore/code-debt-<YYYYMMDD>-<slug>`), and report the pre-existing failure instead of refactoring on a broken baseline.

---

## Step 3 — Work Packages, Model Tiers & Explicit Approval

### 3a. Package Format (`<run-folder>/packages.md`)

Split the approved opportunity into **1–4 surgical, independently revertable work packages** and write them to `<run-folder>/packages.md` in execution order (`CP-01`, `CP-02`, …). Each package covers one area and one refactor action, with exclusive file ownership, explicit verification commands, and an assigned model tier. Keep each package small enough to review in a few minutes and revert cleanly without losing sibling packages.

```markdown
## CP-01: <Short imperative package title>
- **Action:** remove-dead-code | inline-wrapper | consolidate-helper | flatten-layer | extract-seam | reshape-data | simplify-interface | characterization-test | fitness-check
- **Area:** <module or subsystem>
- **Opportunity:** Opportunity <N>
- **Files owned:** `<path-1>`, `<path-2>` *(exclusive write scope)*
- **Change:** <concrete behavior-preserving edit description>
- **Risk:** low (<what could regress and why it stays bounded>)
- **Verification:** `<exact build/typecheck/lint/test command(s)>`
- **Model tier:** light | standard | strong — <one-line rationale>
- **Second-opinion review:** required | not required *(required for `standard`, `strong`, or any package deleting/merging production code paths)*
- **Reviewer model:** `<different model / opposite provider>` | n/a
- **Depends on:** none | CP-01
```

### 3b. Model Tier Rules

Assign the lowest tier that can complete the package reliably: a wrong cheap choice costs a redo and a wrong expensive choice wastes tokens, so lean up only when the package needs judgment.

Data representation or interface changes require at least `standard` and an independent second opinion, even for a small diff. Use `strong` for shared domain types or stateful changes.

| Tier | Typical packages |
| --- | --- |
| `light` | Mechanical, low-judgment edits with immediate compile/test proof: deleting proven dead scaffolding, removing unused exports or re-exports, simple single-caller wrapper inlining, mechanical renames |
| `standard` | Localized structural refactors with moderate logic: merging duplicated helpers, flattening redundant mapping layers, extracting a cohesive module seam, adding characterization tests or a lint/import fitness check |
| `strong` | Subtle behavior-preserving refactors touching stateful flows, error handling, edge-case control flow, or shared domain types where subtle behavioral regressions could hide |

<!-- only:claude -->
Pass the tier as the subagent's `model`: `light` `haiku`, `standard` `sonnet`, `strong` `opus` (or the strongest model the session offers).
<!-- /only -->
<!-- only:codex -->
Spawn the worker on the matching model the session offers: `light` the smallest/fastest model, `standard` the default model, `strong` the strongest model with high reasoning effort.
<!-- /only -->
<!-- only:antigravity -->
Start the worker subagent on the matching model: `light` `flash`, `standard` `inherit`, `strong` `pro` (or the strongest model the session offers).
<!-- /only -->

### 3c. Explicit User Approval Gate

Present a short package table in chat, linking the refreshed HTML (or `packages.md` for Markdown-only runs):

```markdown
| id | action | files | risk | model tier | verification |
| --- | --- | --- | --- | --- | --- |
| CP-01 | <action> | `<paths>` | low | light | `<cmd>` |
```

**Wait for explicit user approval** (all packages, a chosen subset, or requested adjustments) before spawning any editing worker. Never run silent or unattended production-code edits.

---

## Step 4 — Subagent Execution, Lead Verification & Second-Opinion Review

### 4a. Dispatch Approved Packages

Run approved packages sequentially by default, or in parallel **only** when their `Files owned` lists are strictly disjoint and no package depends on another. Dispatch each worker on the model tier assigned in Step 3 using the brief below.

### 4b. Worker Brief Template

```text
You are executing one small, behavior-preserving production-code refactor package in worktree <worktree-path> on branch <branch>.

Package:
<full CP-xx package block from packages.md>

Exact file ownership (edit ONLY these files):
- <path-1>
- <path-2>

Verification commands:
- <exact command(s)>

Hard rules:
- Behavior-preserving only: observable behavior, public contracts, schemas, and error semantics must remain unchanged.
- Never weaken, skip, or delete existing tests or assertions to make verification pass.
- Make no out-of-scope edits and leave no untracked notes or temporary files in the worktree.
- Run every verification command before finishing; a red result means fix within scope or revert all changes — never commit a red package.
- Create one git commit for this package whose message describes what changed and why, so it can be reverted independently.

Return:
- Commit SHA (or "reverted" with reason)
- Files changed and `git diff --stat`
- Verification output (tail)
- Anything uncertain, dynamic callers checked, or follow-up risks noticed
```

### 4c. Lead Verification After Every Worker

Never trust a worker's summary alone. After every worker finishes:

1. Inspect `git diff --stat` and read the actual diff hunks of the package commit.
2. Confirm strict file ownership (no out-of-scope files modified and no temporary artifacts left in `<worktree-path>`).
3. Re-run the package's verification commands yourself inside `<worktree-path>`.
4. Red means fix cleanly or revert the package commit immediately — never keep a broken package or carry failures into the next package.

### 4d. Second-Opinion Review

Every non-trivial package — any `standard` or `strong` package, and any package deleting or merging production code paths — must receive a **second-opinion review** before proceeding:

- Launch a **read-only reviewer subagent** on a **different model** from the worker (at least `standard`; `strong` for `strong` packages or deleted/merged stateful logic). Prefer the opposite provider
<!-- only:claude,codex -->
(Claude ↔ Codex) for diversity of judgment, and record the reviewer model in `packages.md` and `execution-report.md`.
<!-- /only -->
<!-- only:antigravity -->
(a Claude ↔ a Gemini model, where the session offers both) for diversity of judgment, and record the reviewer model in `packages.md` and `execution-report.md`.
<!-- /only -->
- Provide the reviewer with the `CP-xx` package block, protected invariants from `debt-collector-report.md`, and the exact commit diff (`git show <sha>`).
- Instruct the reviewer specifically to look for:
  1. Any subtle behavior change (return values, error types/messages, ordering, side effects, edge-case control flow)
  2. Any missed dynamic, reflection, config, or re-export caller
  3. Any unintended public or cross-module contract break
  4. Changes to identity, ordering, missing versus null, serialization or the ability to read existing data. Require targeted checks for applicable invariants.
- If the reviewer identifies a real issue, fix and re-verify (with a quick follow-up check) or revert the package before continuing.

---

## Step 5 — Final Verification, Report & Branch Handoff

1. **Final verification:** Re-run the full verification suite inside `<worktree-path>` (typecheck, lint, tests, build, plus any new fitness function added by the packages) and compare every result against the Step 2 baseline. All numbers in the report must come from runs you executed yourself.
2. **Write `<run-folder>/execution-report.md`:**

```markdown
# Code Debt Execution Report — <run-id>

- **Opportunity Executed:** Opportunity <N> — <Name>
- **Date:** <YYYY-MM-DD>
- **Branch:** `<branch>`
- **Worktree:** `<worktree-path>`
- **Base Commit:** `<base-sha>`

## Baseline vs. After Checks

| Check | Command | Baseline | After | Status |
| --- | --- | --- | --- | --- |
| Build | `<cmd>` | <pass/count> | <pass/count> | pass |
| Typecheck | `<cmd>` | <pass/count> | <pass/count> | pass |
| Lint | `<cmd>` | <pass/count> | <pass/count> | pass |
| Tests | `<cmd>` | <pass/fail/skip> | <pass/fail/skip> | pass |
| Fitness check *(if added)* | `<cmd>` | n/a | <pass> | pass |

## Package Outcomes

| Package | Title | Status | Commit | Model Tier | Reviewer Verdict |
| --- | --- | --- | --- | --- | --- |
| CP-01 | <title> | done \| reverted \| skipped | `<sha>` | light \| standard \| strong | n/a \| pass \| fixed-after-review \| reverted (<reviewer model>) |

## Decisions Made
- <scoped judgment call made during execution or review reconciliation, or `None.`>

## Follow-Ups / Deferred Items
- <out-of-scope observations, deferred packages, or follow-ups for Discover/Promote, or `None.`>
```

3. **Commit the updated run folder in `<projects>`:**

```bash
run="_debt-collector-code/<run-id>"
files=("$run/packages.md" "$run/execution-report.md")
if [ -f "<projects>/$run/architecture.json" ]; then
  files+=("$run/architecture.html")
fi
git -C "<projects>" add -- "${files[@]}" &&
  git -C "<projects>" commit -m "docs(debt-collector-code): record execution report for <run-id>" -- "${files[@]}"
```

4. **Branch handoff:**
   - Leave the isolated branch ready for review (or open a PR/MR **only** if the user explicitly asked for one; **never** merge automatically).
   - Print a concise chat summary with:
     - Branch name and worktree path
     - Commits created (one per package)
     - Baseline vs. after verification status
     - Second-opinion reviewer verdict(s)
     - Path to the updated `architecture.html` (or `execution-report.md` for Markdown-only runs)
