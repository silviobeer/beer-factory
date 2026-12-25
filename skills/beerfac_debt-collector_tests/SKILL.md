---
name: beerfac_debt-collector_tests
description: "Produce a complete offline HTML report with current and proposed test protection. Find slow, flaky or missing tests. Execute bounded test-only repairs or promote test infrastructure work."
---

# Find and reduce test debt

Use this skill to rank slow, flaky or redundant tests and gaps in protection in one repository. Measure the cost and the behavior protected before proposing changes. Work outside the feature pipeline. Never create a PROJ or modify project records.

**Primary report.** Open `test-map.html` for the complete offline review. Retain Markdown and JSON as sources for follow-up work. Redact every source before rendering. Keep the report local unless the user authorizes sharing.

**Projects folder.** Run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` to resolve `<projects>` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo). Keep reports under `<projects>/_debt-collector-tests/TDEBT-YYYYMMDD-HHMM-<repo-slug>/`. Commit only run artifacts with `git -C <projects>`, separately from branch changes.

## Choose a mode

| Request | Action | Writes |
|---|---|---|
| Map test protection, review or clean up tests, or unspecified | **Discover** by default | Nine files in a fresh run folder |
| `Execute Opportunity <N> from <run-folder>` | **Execute** after eligibility and approval | Tests and test infrastructure on an isolated branch, packages and report in the existing run |
| `Promote Opportunity <N> from <run-folder>` | **Promote** after scope confirmation | A copyable prompt only |

For Execute and Promote, confirm the repository, run and selected IDs. Ask if ambiguous. Check evidence against the current revision. Stop on missing or stale evidence that affects the decision and recommend a fresh scan.

**Pre-approved execution** applies only when the user explicitly authorizes unattended test-only edits up front. Finish Discover first, then execute eligible non-protected packages. Record every independent decision. A general cleanup request grants no edit permission.

## Protect existing behavior

- Never edit production code, curated documentation, active branches or other worktrees. Respect `AGENTS.md`, deployment constraints and existing decisions. Revisit known debt only when evidence changes its priority.
- Never weaken assertions or silently remove unique coverage. **Always wait for specific user approval** to touch a decision-backed test, named regression guard, sole proof of an acceptance criterion, reasoned skip or any removal based on judgment alone. Hold those packages even with pre-approval.
- Cite measurements or file and line evidence. Keep unverified claims out of packages. Write artifacts in English and redact secrets and personal data in all reports and scout inputs.

| Finding outside this skill | Route |
|---|---|
| Reproduced product defect | Record the failure for `beerfac_bugfixing`. Leave tests unchanged during Discover and Promote. |
| Production coupling blocks testing | Add a Code-Debt Hand-Off for `beerfac_debt-collector_code`. |
| Security weakness | Record a redacted observation for `beerfac_debt-collector_security`. Leave the audit to that skill. |
| Unsettled behavior or acceptance criteria | Ask the product owner to resolve it through `beerfac_concept`. |
| Existing project needs a verification decision | Use `beerfac_architecture` for a design change or `beerfac_4-dev` for work within approved architecture. |

## Discover

1. **Orient.** Default to all suites and test infrastructure. Ask about exclusions or priorities only when they affect the result. Create a fresh run folder without overwriting a prior run. Inspect manifests, runner configs, CI, repository instructions, `git worktree list` and applicable PRDs. Record the revision, commands, services, locks, worker settings, fixtures and protected items in `orientation.md`. Start the Run Frame in `debt-collector-report.md` with scope, assumptions, evidence, constraints and non-goals.
2. **Measure.** Run each suite once with normal workers and coverage once if configured. Wait for long runs. Capture wall time, pass/fail/skip counts, the 20 slowest files and coverage in `baseline.md`. Retain machine-readable evidence when available. Rerun each failure alone once. Distinguish setup problems, suspected flakes, product defects and unknown causes. Report unavailable measurements and limits.
3. **Investigate and challenge.** Follow [discovery phases 2–4](references/discovery.md), [scout assignments](references/scouts.md) and the [test map guide](references/map.md). Spawn four read-only discovery subagents. Verify evidence locally and draft current and proposed maps with repository design tokens where available. Spawn two independent review subagents to challenge both maps, protection and savings. Batch within concurrency limits. If delegation is unavailable, perform the passes locally and disclose the limitation.
4. **Rank and reconcile.** Use the [scoring rubric and Markdown templates](references/artifacts.md). Rank up to five verified opportunities. Complete the seven Markdown files and reconcile `test-map.json` with final IDs, evidence, measurements and protected decisions. Record disagreement and gaps. Without supported opportunities recommend no action and show the same map in both views.
5. **Render and verify.** Run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory render debt-tests <run-folder>` and have a read-only subagent check `test-map.html` against both maps and every Markdown source. Correct the source and rerender on error. Stop before committing an incomplete run.
6. **Commit and report.** Commit the run folder. Link directly to the HTML. Summarize the baseline, up to three actions with exact IDs and mode prompts, protected decisions, limitations and any code-debt handoff. Stop unless pre-approved execution applies.

## Execute

When `test-map.json` exists, rerender and verify `test-map.html` after each package or execution report update, including before approval. Commit the refreshed HTML with the execution records. Keep older Markdown-only runs usable.

Follow the [eligibility checks, package and report templates](references/execute.md) in order.

1. Require `Product behavior change: none (test-only)`, one repository, no overlap with active work, identified protected tests and working test and coverage commands. Route runner replacement, new external services, cross-repository harnesses and architectural changes to Promote.
2. Create an isolated worktree on a new branch. Reproduce the baseline before edits. Stop and clean up the unused branch and worktree if setup fails.
3. Write `packages.md` with scope, worker tier, reviewer and checks. Start with safe savings and finish with coverage gaps. Obtain package approval or apply the pre-approval rules above.
4. Use one commit per package. Independently inspect each diff and rerun checks. A different-model reviewer must check deletes, merges and standard or strong infrastructure packages. Restore lost protection and fix or revert failed changes.
5. Rerun all suites and coverage. Stress changed or parallelized suites **3–5 times consecutively**. Fix or revert intermittent failures. Commit `packages.md` and `execution-report.md` in the run folder. Report results, decisions, defects and held items. Release temporary resources and leave the branch ready for review. Open a PR or MR only with authorization. Never merge automatically.

## Promote

Follow the [selection and handoff rules](references/promote.md). Confirm protected items, scope, exclusions and theme. Give the completed `beerfac_tech-concept` prompt for a new user-started session. That skill owns allocation, concept and PRDs. Stop here. Never auto-start the next skill or use `/compact`.
