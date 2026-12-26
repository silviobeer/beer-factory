# Debt Collector: Tests — Execute Mode

Execute runs user-selected, **bounded test-only** debt opportunities directly from `<projects>/_debt-collector-tests/TDEBT-.../` on an isolated git worktree branch — **without creating a PROJ**.

Trigger Execute when the user explicitly asks to execute one or more opportunities from an existing Discover run (for example, `"execute Opportunity 1"`), or when the user asks to analyze and execute in one pass (with approval after Step 3 by default, or in **pre-approved mode** only when explicitly authorized from the start). Never use Execute to bypass the pipeline for test-runner/framework replacements, new containerized test services, production-code edits, or behavior-changing work.

**Hard rules in Execute Mode:**
- Create **no PROJ** and never touch `state.json`.
- Enforce the hard eligibility gate in Step 1 strictly; if **any** criterion fails, stop before creating a worktree and route to **Promote → `beerfac_tech-concept`**, **`beerfac_bugfixing`**, **`beerfac_debt-collector_code`**, or **`beerfac_concept`**.
- **Zero production-code edits.** Edit tests, test configs, fixtures, and test helpers only. If a test fails because the product is wrong, record the reason and observed failure and use `fixme`/`skip` only with explicit approval, report it, and leave production code untouched.
- Never edit the main checkout or another active worktree. All edits happen on a newly created isolated git worktree branch.
- Write `packages.md` and `execution-report.md` inside `<projects>/_debt-collector-tests/TDEBT-.../`, **never** inside the code worktree.
- **Protected items always wait for explicit user confirmation**, even in pre-approved mode.
- Never delete or weaken an assertion to get green; coverage must not drop for code a removed test uniquely covered unless explicitly accepted by the package.
- Never merge automatically; open a PR/MR **only** if explicitly allowed by the user.
- Write `packages.md` and `execution-report.md` in English.

---

## Step 1 — Hard Eligibility Gate & Active-Worktree Check

1. Locate the target run folder under `<projects>/_debt-collector-tests/TDEBT-.../`. If multiple runs exist and the user did not name one, list them and ask which run to execute from.
2. Read the run folder's source artifacts:
   - `orientation.md`
   - `baseline.md`
   - `debt-collector-report.md`
   - `fitness-functions.md`
   - `evidence-index.md`
3. Verify that **every** hard eligibility criterion passes for each selected opportunity:
   1. `Product behavior change: none (test-only)` — edits tests, test config, fixtures, or test helpers only (zero production-code edits)
   2. Bounded to a single repository and disjoint from active worktrees/branches
   3. No test-runner/framework replacement, no new external/containerized test service, and no `docs/ARCHITECTURE.md` baseline override
   4. Protected items are explicitly flagged (and ALWAYS wait for user confirmation, even in pre-approved mode)
   5. Test and coverage commands are available in the repo (verified in Step 2 inside the isolated worktree before editing)
4. **Hard stop on any failure:** If **any** criterion fails, stop immediately before creating a worktree or drafting packages. State which criterion failed and route the opportunity to:
   - **Promote → `beerfac_tech-concept`** when it requires replacing a test runner/framework, adding a new external/containerized test service, redesigning cross-suite test infrastructure, or overriding `docs/ARCHITECTURE.md`,
   - **`beerfac_bugfixing`** when a failing test is caused by a production bug,
   - **`beerfac_debt-collector_code`** when production-code refactoring is needed to make the code testable, or
   - **`beerfac_concept`** when product behavior, UI, or ambiguous acceptance criteria need product approval.
5. Check active branches and worktrees (`git worktree list`) so execution stays completely out of the way of any in-flight PROJ or parallel work. If target files overlap with an active worktree or in-flight branch, warn the user and stop rather than colliding with ongoing work.

---

## Step 2 — Worktree Isolation & Clean Baseline

1. Create an isolated git worktree on a new branch cut from the default branch (for example, `chore/test-debt-<YYYYMMDD>-<slug>`). Never edit the main checkout or another active worktree:

```bash
git worktree add -b chore/test-debt-<YYYYMMDD>-<slug> <worktree-path> <default-branch>
```

2. Keep all execution working notes and reports (`packages.md`, `execution-report.md`) inside the existing run folder `<projects>/_debt-collector-tests/TDEBT-.../`, **never** inside `<worktree-path>`.
3. Verify inside `<worktree-path>` that the repo's test and coverage commands work and match `baseline.md` (same pass/fail/skip counts and only the pre-existing failures already classified in `baseline.md`).
4. **Clean-baseline gate:** If test setup is broken or unrecorded failures block safe execution, stop immediately, remove the unused worktree and branch (`git worktree remove <worktree-path>` and `git branch -D chore/test-debt-<YYYYMMDD>-<slug>`), and report the failure instead of editing on an unstable baseline.

---

## Step 3 — Work Packages, Model Tiers & Approval

### 3a. Package Format (`<run-folder>/packages.md`)

Split the selected opportunity (or opportunities) into surgical, independently revertable work packages (`TP-01`, `TP-02`, …) and write them to `<run-folder>/packages.md` in execution order.

- **Ordering:** Put cheap, safe, high-saving packages (`structure`, verified `remove`, `merge`, `refactor`) first and gap-filling (`add`) packages last — make the suite leaner and faster before adding to it.
- **Keep packages small and single-lever:** Each package covers one area and one lever, small enough to review in a few minutes. Split any package that mixes levers (for example, deleting tests and changing parallelism) so a revert stays surgical.

```markdown
## TP-01: <Short imperative package title>
- **Lever:** structure | remove | merge | refactor | add
- **Area:** <suite or folder>
- **Opportunity:** Opportunity <N>
- **Findings:** <finding IDs from Discover>
- **Files owned:** `<path-1>`, `<path-2>` *(exclusive write scope)*
- **Change:** <concrete test-only edit description, specific enough to review>
- **Expected time saved:** <~X s per run (baseline file durations in baseline.md) | none (protection gain)>
- **Protection effect:** none | risk (<what could be lost>) | gain (<behaviour or AC protected>)
- **Protected items touched:** none | <list> *(always waits for user confirmation)*
- **Verification:** `<exact command(s) the worker runs>`, plus the 3–5× stress runs in Step 5
- **Model tier:** light | standard | strong — <one-line rationale>
- **Second-opinion review:** required | not required *(required for every package that deletes or merges tests, and for `standard`/`strong` test-infrastructure changes)*
- **Reviewer model:** `<different model / opposite provider>` | n/a
- **Depends on:** none | TP-01
```

### 3b. Model Tier Rules

Assign the lowest tier that can complete the package reliably: a wrong cheap choice costs a redo and a wrong expensive choice wastes tokens, so lean up only when the package needs judgment.

| Tier | Typical packages |
| --- | --- |
| `light` | Mechanical edits with a clear verification: delete named files already proven dead, rename, move, config value changes with a before/after measurement |
| `standard` | Merge near-duplicate tests into table-driven ones, extract helpers, split big files, restructure setup, write tests for simple pure logic |
| `strong` | Diagnose and fix flakes, change shared fixtures or DB/test infrastructure, write tests for subtle business rules, permission or calculation logic, anything where "does this still protect the same thing" needs judgment |

<!-- only:claude -->
Pass the tier as the subagent's `model`: `light` `haiku`, `standard` `sonnet`, `strong` `opus` (or the strongest model the session offers).
<!-- /only -->
<!-- only:codex -->
Spawn the worker on the matching model the session offers: `light` the smallest/fastest model, `standard` the default model, `strong` the strongest model with high reasoning effort.
<!-- /only -->
<!-- only:antigravity -->
Start the worker subagent on the matching model: `light` `flash`, `standard` `inherit`, `strong` `pro` (or the strongest model the session offers).
<!-- /only -->

### 3c. Approval Gate & Pre-Approved Mode

Present a short package table in chat, linking the refreshed HTML (or `packages.md` for Markdown-only runs):

```markdown
| id | lever | area | time saved | protection | model | reviewer |
| --- | --- | --- | --- | --- | --- | --- |
| TP-01 | structure | `<area>` | ~45 s | none | light | n/a |
```

- **Approval-gated (default):** Wait for explicit user approval (all packages, a chosen subset, or requested adjustments) before spawning any editing worker.
- **Pre-approved mode:** Use **only** when the user explicitly authorized unattended test-only changes from the start (for example, `"arbeite selbständig"` or `"du darfst alles testbezogene ändern"`). Proceed on non-protected packages without stopping, make small scoped decisions yourself, and record every self-made decision in `execution-report.md`.
- **Protected items always wait for the user (both modes):** Never execute a package that touches a protected item (tied to a written decision record, named regression guard, sole proof of an acceptance criterion, reasoned `skip`/`fixme`, or any removal claim resting on judgment rather than hard evidence) without explicit user confirmation. In pre-approved mode, skip those packages, run the non-protected ones, and list every open protected item with the exact question to answer in `execution-report.md`.

---

## Step 4 — Subagent Execution, Lead Verification & Second-Opinion Review

### 4a. Dispatch Approved Packages

Run approved packages sequentially by default, or in parallel **only** when their `Files owned` lists are strictly disjoint and no package depends on another. Dispatch each worker on the model tier assigned in Step 3 using the brief below.

### 4b. Worker Brief Template

```text
You are changing tests and test infrastructure only, in worktree <worktree-path> on branch <branch>.

Package:
<full TP-xx package block from packages.md>

Exact file ownership (edit ONLY these files):
- <path-1>
- <path-2>

Verification commands:
- <exact command(s)>

Hard rules:
- Zero production-code edits: edit tests, test config, fixtures, and test helpers only.
- If a test fails because the product is wrong, record the reason and observed failure and use fixme/skip only with explicit approval, report it, and leave production code untouched.
- Never delete or weaken an assertion to get green.
- A merge must preserve every distinct test case (verify case counts before and after).
- Coverage must not drop for code a removed test uniquely covered, unless the package explicitly accepted that loss.
- Make no out-of-scope edits and leave no untracked notes or temporary files in the worktree.
- Run the verification command and the affected suite before finishing; a red result means fix within scope or revert all changes — never commit a red package.
- Create one git commit for this package whose message says what changed or was removed and why, so it can be reverted independently.

Return:
- Commit SHA (or "reverted" with reason)
- Files changed and `git diff --stat`
- Verification output (tail)
- Time before/after if the package is about speed
- Case count before/after (for merges) and coverage check notes (for removals)
- Any product bugs found and any approved fixme/skip markers
- Anything you were unsure about
```

### 4c. Lead Verification After Every Worker

Workers describe what they meant to do, and you need what actually happened. After every worker finishes:

1. Inspect `git diff --stat` and read the actual diff hunks of the package commit.
2. Confirm strict file ownership, zero production-code edits, and no untracked artifacts left inside `<worktree-path>`.
3. Re-run the package's verification command (and affected suite) yourself inside `<worktree-path>` and confirm the saved time, case-count preservation, and coverage guard.
4. Red or an unintended coverage drop means fix cleanly or revert the package commit immediately — never keep a broken package or carry failures into the next package.

### 4d. Second-Opinion Review

Every package that **deletes or merges tests** — plus every `standard` or `strong` test-infrastructure change — must receive a **second-opinion review** before proceeding:

- Launch a **read-only reviewer subagent** on a **different model** from the worker (at least `standard`; `strong` when deleted/merged tests touched business rules or shared test infrastructure). Prefer the opposite provider
<!-- only:claude,codex -->
(Claude ↔ Codex) for diversity of judgment, and record the reviewer model in `packages.md` and `execution-report.md`.
<!-- /only -->
<!-- only:antigravity -->
(a Claude ↔ a Gemini model, where the session offers both) for diversity of judgment, and record the reviewer model in `packages.md` and `execution-report.md`.
<!-- /only -->
- Provide the reviewer with the `TP-xx` package block, relevant protected constraints / AC mappings, and the exact commit diff (`git show <sha>`).
- For **delete/merge packages**, explicitly instruct the reviewer to **find one thing the removed or merged tests protected that nothing else does** (a missing edge case, weakened assertion, lost AC proof, or uniquely covered branch). **If the reviewer finds one, restore the test** (or amend and re-verify) before continuing.
- For **test-infrastructure changes**, instruct the reviewer to check for shared-state leaks, hidden retries or inflated timeouts masking real failures, or weakened isolation. If a real issue is found, fix and re-verify or revert the package before continuing.

---

## Step 5 — Full Verification, Flake Stress Runs, Report & Branch Handoff

1. **Full suites & coverage rerun:** Inside `<worktree-path>`, rerun the full suites and coverage using the exact commands from `baseline.md`. Compare wall-clock duration per suite, test counts, coverage, and flake counts against `baseline.md`. All numbers in the report must come from runs you executed yourself, never from workers' claims.
2. **Flake stress runs (mandatory):** Run every changed or newly parallelised suite **3 to 5 times consecutively**. Speed-ups that raise parallelism or relax isolation are where new flakes appear; speed that adds flakiness is not speed. Fix or revert any intermittent failure before finishing.
3. **Write `<run-folder>/execution-report.md`:**

```markdown
# Test Debt Execution Report — <run-id>

- **Opportunity Executed:** Opportunity <N> — <Name>
- **Date:** <YYYY-MM-DD>
- **Approval Mode:** Approval-gated | Pre-approved
- **Branch:** `<branch>`
- **Worktree:** `<worktree-path>`
- **Base Commit:** `<base-sha>`

## Result (Baseline vs. After)

| Suite | Time before | Time after | Tests before | Tests after | Coverage before | Coverage after | Flakes before | Flakes after |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Unit | `<Xs>` | `<Xs>` | `<N>` | `<N>` | `<%>` | `<%>` | `<N>` | `0` (3–5×) |
| Integration | `<Xs>` | `<Xs>` | `<N>` | `<N>` | `<%>` | `<%>` | `<N>` | `0` (3–5×) |
| E2E | `<Xs>` | `<Xs>` | `<N>` | `<N>` | `<%>` | `<%>` | `<N>` | `0` (3–5×) |
| **Total** | `<Xs>` | `<Xs>` | `<N>` | `<N>` | `<%>` | `<%>` | `<N>` | `0` |

## Packages

| Package | Title | Status | Commit | Effect | Model Tier | Reviewer Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| TP-01 | <title> | done \| reverted \| skipped | `<sha>` | <time saved / protection effect> | light \| standard \| strong | n/a \| pass \| fixed-after-review \| restored-after-review \| reverted (<reviewer model>) |

## Protected Items Waiting For User
- `<item>` — <why it is protected> — **Question:** <decision needed from the user> *(or `None.`)*

## Product Bugs Found and Approved Skips
- `<test path>` — <observed product failure; route to `beerfac_bugfixing`> *(or `None.`)*

## Decisions Made Without Asking
- <scoped judgment call made during execution, especially in pre-approved mode, or `None.`>

## Not Done And Why
- <skipped, reverted, or deferred packages and the reason, or `None.`>
```

4. **Commit the updated run records in `<projects>`:**

```bash
run="_debt-collector-tests/<run-id>"
files=("$run/packages.md" "$run/execution-report.md")
if [ -f "<projects>/$run/test-map.json" ]; then
  files+=("$run/test-map.html")
fi
git -C "<projects>" add -- "${files[@]}" &&
  git -C "<projects>" commit -m "docs(debt-collector-tests): record execution report for <run-id>" -- "${files[@]}"
```

5. **Cleanup & Branch Handoff:**
   - Stop and clean up any temporary databases, ports, or background processes started during verification.
   - Open a PR/MR **only** if explicitly allowed by the user; otherwise leave the branch ready and say so. **Never** merge automatically.
   - Tell the user the headline in chat:
     - Time before and after per suite (and total)
     - Tests removed, merged, and added
     - Coverage change and 3–5× flake stress-run result
     - Second-opinion reviewer verdict(s)
     - Branch name, worktree path, and commits created
     - Path to the updated `test-map.html` (or `execution-report.md` for Markdown-only runs)
     - Any protected items or product bugs waiting for their decision
