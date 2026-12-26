# Independent verification

Use this procedure for the integrated review and again after repairs.

## Finder

Use a new read-only session, separate from implementation and repair. Trace each story's positive and negative outcomes from the approved PRD through production code and the selected tests. Check that assertions would catch the regression. Inspect authorization and tenant isolation, unsafe input and output, secrets, failed transactions, retries, migration and rollback, accessibility, UI fidelity and compatibility where relevant. Verify cross-repository contracts at both ends. Explain exclusions.

Report concrete findings with repository, head, path and line, affected AC, trigger, expected and actual outcomes, impact, severity and repeatable evidence. Never write code, change approvals, edit the ledger, or start a supervisor. Missing access or missing proof is a blocker.

## Supervisor

Reproduce claims in the managed checkout or verify them against cited evidence. Record confirmed and disputed findings with the reason through `factory findings`. Preserve evidence before repair. Reject unsupported dismissal, self-review, changed worktrees and an empty review lacking an account of checks performed.

For each repository compare the reviewed base, current head, worktree, required environment, gate configuration, exact command, working directory, timeout and selected tests. Keep credentials out of reports. Every receipt must match one planned criterion and identify passing tests. A skipped test, smoke-only journey or mock claiming real authorization or persistence blocks the claim.

After an edit, repeat the affected checks and cumulative gates. Give a fresh independent reviewer the original finding, regression test and repair diff. Require verification of the fix and review of side effects before closing a finding. Keep an unavailable mandatory review blocked and name the evidence needed to resume.
