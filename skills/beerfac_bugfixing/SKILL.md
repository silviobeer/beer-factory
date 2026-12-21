---
name: beerfac_bugfixing
description: "Reproduce one reported defect, explain why tests missed it, prove a regression test fails and verify the repair on the original user path."
---

# Fix one reported defect

Use this for an observed regression or broken behavior. Record evidence in the active project or a standalone bugfix report. Route new behavior to `beerfac_concept`. Keep ordinary repairs outside feature planning. Never create a PROJ, PRD, architecture or wave for a bug.

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Resolve `<projects>` with `factory projects` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repository). Write new reports, findings, test names and commit messages in English. Preserve identifiers, verbatim evidence and product localization.

## 1. Choose the evidence location

Read `AGENTS.md`, the report, relevant docs and repository status. Record the starting commit and preserve unrelated changes. Check `factory projects list` for a matching active project. Clarify ambiguous ownership before writing.

| Ownership | Evidence and scope |
|---|---|
| Standalone | Copy the [report template](references/bugfix-report.md.tmpl) to `<projects>/_bugfixing/BUGFIX-YYYYMMDD-HHMM-<slug>/bugfix-report.md`. Link screenshots, traces and short logs under `evidence/`. Resume the same run after interruption. Keep the development supervisor out of this path. |
| Existing project | Confirm the exact project and check `factory dev status PROJ-<X>-<theme>`. Reuse its repository progress file under `5_progress/`. Use `factory state` for state inspection and `factory findings` for ledger operations. Never transition phases, edit machine records by hand or create a second queue. |

**Roles.** The lead coordinates, integrates, independently verifies and maintains operational records. When delegation is available and permitted, workers own test, product and human documentation edits, including corrections. Parallelize only independent changes with disjoint ownership. Otherwise report the constraint and perform the same scoped work locally.

## 2. Reproduce and explain the failure

Extract the user impact, expected and actual behavior, exact steps, first occurrence, version, role, flags, locale, data and relevant client details. Ask only for missing information that blocks safe reproduction. Prefer local or authorized staging data. Redact secrets. A repair request gives no authority to deploy, roll back, alter production data or make unsafe external requests.

Follow [reproduction and diagnosis](references/diagnosis.md) before proposing changes. For UI failures use the real browser journey and record the route, viewport and state. For other defects use the narrowest deterministic command or request.

- **Matched failure.** Record the trigger, code cause, confidence and primary reason tests missed it. Run nearby tests unchanged and inspect their assertions, fixtures and actual CI selection.
- **Different failure, no reproduction or blocked.** Stop without production edits. Report the observed outcome, attempts, missing evidence and smallest safe next check. Keep hypotheses separate from facts.

For a confirmed project defect, check `factory findings list <X> <theme>`. Reuse the matching finding. For a reproduced regression previously marked fixed, reopen it with `factory findings set-status <X> <theme> <id> open`. Preserve deliberate deferrals and false-positive decisions pending retriage. For a new one, feed one JSON line to `factory findings add <X> <theme> --stage qa` on stdin with `source: "qa"`, severity, summary and a stable file and symbol anchor when known. Read back the ID, status and `fix_attempts`.

**Stop after evidence and intake** if a supervisor owns the repair, ownership is unclear or the request was diagnosis only. Give the owner the evidence path and finding ID where applicable. Continue an interactive project fix only when requested and no supervisor owns it.

## 3. Plan and prove the regression

Record the smallest repair, allowed files, non-goals, compatibility risks, test layer and exact acceptance commands. A requested narrow fix can proceed after reproduction. Pause for broader scope, migration, public contract choices or risky external action.

1. Add or repair the smallest test at the lowest reliable layer. Retain browser coverage for an assembled UI failure.
2. **Before production edits**, run the test. Record the exact command, selected count, non-zero exit and verbatim failure matching the symptom. Setup failures, unrelated assertions and empty selections do not count.
3. Add a positive control when a no-op, denied request, polling matcher or missing fixture could hide failure. If an emergency repair came first, prove failure in a disposable worktree at the recorded pre-fix revision. Never undo user work for evidence.

## 4. Repair and verify within three attempts

Count the first implementation as attempt one. Include corrections from quality reviews and previous attempts on resume. Check the count first. Stop at three. Before each dispatch or local repair, record the attempt in the report or run `factory findings record-attempt <X> <theme> <id>` for a project. Stop if recording fails.

Dispatch one `micro-fixer` using `@SKILLS_HOME@/beerfac_4-dev/manifests/roles/micro-fixer.md`. Supply the finding and impact, trigger, suspected cause, red command and failure, allowed boundaries and acceptance checks. Trace the flow end to end and check all callers. Fix the common cause with the smallest change. Avoid unrelated refactors and new dependencies. Return changed paths and targeted test output.

After **each** attempt independently run all checks, including those previously green.

- Confirm the regression test selects at least one test and passes. Run nearby existing tests.
- Repeat the original steps under the same conditions. Capture the browser result for UI defects and verify any positive controls.
- Run every planned acceptance command. Preserve exact failures. Code inspection alone cannot establish a pass.

On failure, dispatch one bounded correction if attempts remain. After three attempts stop with the remaining failures and history, even if a different check now fails.

## 5. Check quality and close

Run relevant suites, the full suite when practical and affected lint, type and build checks. For an existing unsealed wave use its configured gate for build, smoke and CodeRabbit checks without duplicating them.

- With CodeRabbit and `.coderabbit.yaml` or `.coderabbit.yml`, review against the starting commit. For blocking findings return to step 4, rerun checks and review only the correction diff.
- Use `beerfac_sonar-cli` only with existing project configuration and both `sonar` and `sonar-scanner`. Record unavailable tools and skipped checks with reasons. An optional Sonar skip is non-blocking.

Report **fixed** only with the confirmed cause, failing then passing regression, verified original path, green required checks within budget and a documented guard or mitigation for the test gap. Include attempts, changed files, evidence paths, review outcomes and remaining risks. Suggest an `AGENTS.md` rule only for a repeatable project-wide lesson. Leave it for human review.

Otherwise report **partially verified**, **not reproduced** or **blocked** with the next action and owner. Missing real-browser evidence for a UI bug leaves verification incomplete.

For an interactive project repair, mark the finding fixed only after fresh verification using `factory findings set-status <X> <theme> <id> fixed [fix-commit]`. Affected gate and review evidence needs fresh checks. Give the resume prompt `beerfac_4-dev PROJ-<X>-<theme>` with the workspace and evidence paths. Commit only the run's artifacts in their own repository (`git -C <projects> …`), separately from code.
