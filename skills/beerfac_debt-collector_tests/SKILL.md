---
name: beerfac_debt-collector_tests
description: "Collect test debt: analyse a repository's tests and test environment in isolation, then make the suite faster, leaner and better at protecting the app. Orchestrates read-only analysis subagents, bundles the findings into work packages (structural speed-ups, removing worthless tests, merging and refactoring tests, writing missing tests for uncovered code or untested acceptance criteria), assigns a model tier to each package, asks for approval, and executes the approved packages with subagents on an isolated branch. Use whenever the user mentions test debt, a slow test suite, test cleanup or review, redundant or pointless tests, flaky test structure, test consolidation, coverage gaps, 'Tests optimieren', 'Testschulden', or wants all tests checked for whether they make sense, even without naming this skill. Not for fixing one reported bug (use beerfac_bugfixing), for QA of a feature against its acceptance criteria (use beerfac_qa), for code refactors (use beerfac_debt-collector_code), or for debt outside tests."
---

# Debt collector: tests

**Projects folder.** `<projects>` is the folder that
`bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints: the developer's
`FACTORY_PROJECTS_DIR`, in whatever repo or folder the skill runs (`specs/` in the
current repo only when no folder is configured). This skill creates no PROJ: its run
folder is `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/` (the
*run folder* below). Commit it in that folder's own repository
(`git -C <projects> …`), apart from the code.

Pay down the debt in a repo's tests and test environment. The goal is a suite that
runs fast and protects the app well, which means the three levers move together:
less wall-clock time, fewer tests that protect nothing, more protection where the
app is exposed. A faster suite that lost real protection is a loss, and so is a
bigger suite that nobody can afford to run.

You are the **orchestrator**. You measure, decide and verify. Subagents read, write
and edit in bounded packages. Keeping the work in packages is what lets you pick the
right model for each one and keeps your own context free for judgment.

This skill looks at tests in isolation: it does not change product code, it does not
touch other branches or worktrees that are in flight, and it does not depend on the
repo having any particular docs. It learns the stack from the repo itself.

## Modes

Decide the mode from the user's request before starting; if it is unclear, assume the
first.

- **Plan then approve** (default). Run phases 0 to 3, present the work packages, wait
  for approval (all, or a chosen subset), then run phases 4 and 5.
- **Pre-approved.** The user said to go ahead from the start ("arbeite selbständig",
  "du darfst alles testbezogene ändern"). Run all phases without stopping, except at
  the protected items described in phase 3, which always wait for the user because
  someone decided them on purpose. In this mode the user may be away, so decide small
  things yourself and list every decision in the final report.

## Phase 0: Orient

Learn what exists before judging it. Read `package.json` scripts, test configs (vitest,
jest, playwright, pytest, cargo, whatever applies), CI workflows, `AGENTS.md`/`README`
if present, and the test folder layout. Record in `orientation.md` in the run folder:

- the test commands per layer (unit, integration, e2e, scale/load), what each needs
  (database, built app, ports, shared locks), and how they run in CI
- worker and parallelism settings, file isolation, retries, timeouts, shared fixtures
  and setup files
- anything protective: tests tied to a written decision, skipped or `fixme` tests with
  a reason, tests named as regression guards for a bug. These are *protected items*.
- other branches and worktrees that are active (`git worktree list`), so you can stay
  out of their way

Work in your own git worktree on a new branch (e.g. `chore/test-debt-<date>`) cut from
the default branch. Never edit the main checkout or someone else's worktree: a PROJ in
progress may be renaming the same helpers, and isolation is what makes this safe to
run unattended. Working notes and reports (`orientation.md`, `baseline.md`,
`packages.md`, `report.md`, raw reporter output) go into the run folder, never into the
code worktree.

## Phase 1: Baseline

Measure before touching anything, because every later claim ("this saved 40 s") needs a
number, and because guessing where the time goes is usually wrong.

1. Run each suite once for timing, with the repo's normal worker settings. Capture total
   time, **per-file durations** (reporter JSON/JUnit if the runner has one), and pass /
   fail / skipped counts.
2. Run coverage once if the repo has a coverage command; keep the machine-readable report.
3. Note failures. A test that fails on a clean checkout is either a known flake, a
   product bug or broken setup. Rerun it alone once; classify it, do not fix it blindly.

If a command is slow enough to threaten your budget (tens of minutes), say so and run
it in the background and wait for it rather than skipping the baseline.

Write `baseline.md`: commands, timings, top 20 slowest files, coverage summary, failures.

## Phase 2: Analyse (read-only, parallel)

Spawn read-only subagents, one per lens and per large area of the suite, in a single
turn so they run together. Each gets the baseline, the protected-item list and the lens
description from `references/lenses.md`, and returns structured findings, not prose.
The four lenses:

1. **Structure and time**: where wall-clock goes and how to cut it without removing
   assertions (parallelism, isolation, setup cost, shared fixtures, DB/template reuse,
   test sharding, wasteful waits, suites that belong in a rarer gate).
2. **Worthless tests**: tests that protect nothing (tautologies, mock-only assertions,
   duplicates, tests of removed code, replays of frozen history).
3. **Merge and refactor**: near-duplicate tests that fold into a table-driven test,
   repeated setup that belongs in a helper, overly large files that should split.
4. **Gaps**: code with no real protection. Use the coverage report to find uncovered
   branches and files, and map acceptance criteria to tests where the repo has
   requirements (the PRDs in `<projects>/PROJ-*/2_PRDs/` for this repo, specs, issue AC
   lists). If no acceptance criteria exist, say so and rely on coverage and risk alone.

Subagents must give evidence for every finding (file, line, the specific reason, what
else protects the same behaviour). A finding without evidence goes into the report as
"unverified", never into a package.

## Phase 3: Work packages and approval

Merge the findings into work packages and write them to `packages.md` using the format
in `references/work-packages.md`. A package is one coherent change a single subagent
can finish and verify on its own: one area, one lever, one verification command.

For every package, estimate **time saved** and **protection effect** (none, risk, or
gain) and assign the **model tier** by the rules in `references/work-packages.md`. Say
why in one line. This is the part of the job that saves tokens and avoids mistakes:
mechanical deletes do not need the strongest model, and writing tests for subtle
business rules or diagnosing flakes does.

Order packages so cheap, safe, high-saving ones come first and gap-filling comes last
(you want a leaner, faster suite before adding to it).

**Protected items always wait for the user,** even in pre-approved mode: removing a
test that is tied to a recorded decision, a regression guard, a sole proof of an
acceptance criterion, or anything where "this test protects nothing" rests on a judgment
rather than on evidence. List them with the question to answer. In pre-approved mode
continue with everything else and report them as open.

Present the packages as a short table (id, lever, area, time saved, risk, model) with
the full detail in `packages.md`, then ask which to run.

## Phase 4: Execute with subagents

Run approved packages one at a time or in parallel when they touch disjoint files.
Each worker brief contains: the package text, the worktree path, the verification
command, the rules below, and what to return. Use the model tier assigned in phase 3
(the tier table in `references/work-packages.md` maps each tier to a model).

Rules for workers, because a worker that violates them silently costs the whole run:
- Change tests and test infrastructure only. If a test fails because the product is
  wrong, mark it `fixme`/`skip` with the reason and the observed failure, report it,
  and leave the product alone.
- Never delete or weaken an assertion to make something pass.
- After each package: run the package's verification command, then the affected suite.
  Red means fix or revert the package; never commit it red.
- One commit per package, message says what was removed or changed and why, so a
  reviewer can revert one package without losing the rest.
- Coverage must not drop for code a removed test uniquely covered, unless the package
  explicitly accepted that loss (a deleted dead-code test, say).

After a worker returns, check its claim yourself: look at the diff stat, rerun the
verification command, and confirm the saved time. Workers describe what they meant to
do, and you need what happened.

Packages that delete or merge tests get a **second opinion** from a reviewer subagent
on a different model than the worker (the opposite provider where it is available, as
in `beerfac_cross-review`), with the instruction to find one thing the removed
tests protected that nothing else does. If it finds one, restore the test.

## Phase 5: Verify and report

1. Rerun the full suites and coverage exactly as in phase 1.
2. Stress the result: run the changed or newly parallelised suites a few times in a row
   (3 to 5 runs), because speed-ups that raise parallelism are where new flakes appear.
   Any intermittent failure is reverted or fixed before you finish.
3. Compare to the baseline: time per suite, test count, coverage, flake count.
4. Write `report.md` (see `references/work-packages.md` for the template): before/after
   table, what each package did, the protected items still open, product bugs found
   (as `fixme`), and every decision you made yourself.
5. Open a PR (or merge request, per the repository host) if the user allowed it, otherwise leave the branch and say so. Do not merge
   unless asked. Remove temporary databases, ports or processes you started.

Tell the user the headline: time before and after, tests removed/merged/added, coverage
change, and what is waiting for their decision.

## Judgement calls

- **Deleting is a claim that something is useless.** The cost of a wrong delete is
  invisible until a bug ships, so require evidence, and when unsure keep the test and
  find the saving somewhere structural. Time is usually won in setup, isolation and
  parallelism long before it is won by deleting tests.
- **Speed that adds flakiness is not speed.** A suite people rerun until green has no
  signal. Prefer fewer, stable tests over a faster, noisy suite.
- **New tests are cheap to write and expensive to keep.** Add one only where a real
  behaviour is unprotected, keep it fast and deterministic, and prefer extending a
  table-driven test over a new file.
- **Rarer gates are a legitimate tool.** Slow volume or load tests that prove a bound a
  single change seldom moves can move to a once-per-release command, as long as they
  still run somewhere and the owner of that decision agrees.
