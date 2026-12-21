# Development and recovery

In the control checkout start a new session with `beerfac_4-dev PROJ-<X>-<theme>` after architecture. Use the same prompt to resume. The exact identifier prevents accidental selection. Use `beerfac_status` for read-only inspection. The default projects folder is local `specs/`. A configured projects folder remains authoritative across all worktrees.

## Before launch

Select `FACTORY_DEV_WRITER` and `FACTORY_DEV_REVIEWER` in the launch environment. Each accepts `codex`, `claude` or an absolute executable. Every task starts a fresh process with a unique session. Reviewers must be independent and read-only. Custom adapters receive one JSON request on stdin with action, session, review flag, project, input locations and guidance. Return a single JSON object echoing the session with boolean ok, a specific summary and an array of findings. A missing or failed adapter blocks progress. Supply access to the approved artifact and worktree paths only.

1. Inspect `factory dev next PROJ-X-theme` for the action, directory and input digest. Review dependencies, scope, risks, repository targets and constraints. Get explicit approval of those inputs.
2. Run `factory dev run PROJ-X-theme --approve DIGEST`. The supervisor checks standard artifacts and requests independent input review before sealing CP1. Use the same command without approval on resume. Exit 0 means the reported stop or action succeeded, 1 indicates a blocker and 64 indicates usage.
3. Planning writes `3-4_plan/dev.json`. Validate with `factory dev check <file>` and inspect a slice by adding its canonical story ID. See the [wave contract](../skills/beerfac_4-dev/references/wave-contract.md). The supervisor checks exact PRD coverage and requires independent review before any worktree setup. A configured Markdown wave gate additionally requires the existing wave validator and commands.
4. P0 records each base commit and owned sibling worktree. P5 executes ordered stories, then runs cumulative criteria per repository. Require actual test identities and results as specified in the [reporter contract](../skills/beerfac_4-dev/references/gate.md). No container service is assumed. Failures stop the run. Resume to repair the wave, with three persisted attempts.
5. Independent integration and QA review use current revision evidence. P7 updates documentation, checks caps and repeats verification and review. P8 checks the receipts again before delivery.

## Delivery

Local delivery produces a generated report per repository under `5_progress/` and records remote CI as unrun. For authorized hosted delivery choose github or gitlab in the plan and explicitly set `FACTORY_DEV_PUBLISH` to that destination. Check each origin first. The adapter reuses drafts and verifies target, head, report and CI before readiness. A human handles review and merge. After merge update the base refs and resume for guarded cleanup. Squash merges or unabsorbed telemetry retain the worktree for inspection.

## Recovery and migration

The state writer records a versioned development cursor and phase history together. Preserve the project and worktrees after a stop. Resume only after restoring required checks or resolving the reported issue. Changed inputs or plan invalidate approval or review. Restore the approved revision or return to the owning skill for a newly reviewed project. A dead local supervisor lease can be reclaimed when its worker group has exited. Investigate foreign hosts or unregistered worktrees before intervention.

Historical completed projects remain readable. Clean pre-planning projects may start once their artifacts pass current authoring checks. Finish active legacy runs using the original installation and checkout. Never delete evidence or fabricate phase transitions to migrate.
