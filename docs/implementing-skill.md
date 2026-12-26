# Development and recovery

In the control checkout start a new session with `beerfac_4-dev PROJ-<X>-<theme>` after architecture. Use the same prompt to resume. The exact identifier prevents accidental selection. Use `beerfac_status` for read-only inspection. The default projects folder is local `specs/`. A configured projects folder remains authoritative across all worktrees.

## Before launch

Select `FACTORY_DEV_WRITER` and `FACTORY_DEV_REVIEWER` in the launch environment. Each accepts `codex`, `claude` or an absolute executable. Every task starts a fresh process with a unique session. Reviewers must be independent and read-only. Custom adapters receive one JSON request on stdin with action, session, review flag, project, input locations and guidance. Return a single JSON object echoing the session with boolean ok, a specific summary and an array of findings. A missing or failed adapter blocks progress. Supply access to the approved artifact and worktree paths only.

1. Inspect `factory dev next PROJ-X-theme` for the action, directory and input digest. Review dependencies, scope, risks, repository targets and constraints. Get explicit approval of those inputs.
2. Run `factory dev run PROJ-X-theme --approve DIGEST`. The supervisor checks standard artifacts, prerequisites and open findings deterministically before sealing CP1. Use the same command without approval on resume. Exit 0 means the reported stop or action succeeded, 1 indicates a blocker and 64 indicates usage.
3. Planning writes `3-4_plan/dev.json`. Validate with `factory dev check <file>` and inspect a slice by adding its canonical story ID. See the [wave contract](../skills/beerfac_4-dev/references/wave-contract.md). The supervisor checks exact PRD coverage and requires independent review before any worktree setup. The wave validator accepts dev.json directly with optional gate configuration. Map config waves by one-based position and use each story ID as task. Markdown wave plans remain supported for legacy readers.
4. P0 records each base commit and owned sibling worktree. P5 executes ordered stories, then runs cumulative criteria per repository (deduplicating criteria that share the same `cwd` and `command`, running independent `unit` command groups concurrently, reusing verified `dev-gate` AC receipts when `wave-gate-config.json` is configured, and forwarding `FACTORY_DEV_REPO` so `record-build` feeds the Quality Gate). Require actual test identities and results as specified in the [reporter contract](../skills/beerfac_4-dev/references/gate.md). No container service is assumed. Failures stop the run. Resume to repair the wave, with three persisted attempts.
5. Each new plan declares repository checks, including a mandatory regression command and a command or specific inapplicability reason for build, typecheck and lint. The supervisor runs applicable checks even without wave configuration. It reuses matching root acceptance commands and configured quality commands. Changed code invalidates the snapshot. Existing sealed plans remain readable.
6. Choose `small` for one repository with at most three settled stories and no risk signal, `critical` for sensitive boundaries, migrations or irreversible changes, otherwise `standard`. Only small plans with a clean risk scan get fast QA. Critical changes and multi-repository projects get an extra targeted review. A fresh QA session always checks acceptance evidence. Return `ok: true` for advice alone. Medium, Low and suggestions (stored as Low) enter the ledger. Critical/High findings, invalid reviews, `ok: false` and missing proof stop progress.
7. P7 verifies documentation. Line targets warn. A separate review is required for changed documentation except single-repository README edits preclassified as `docsRisk: "routine"` without critical signals. Documentation-only commits retain verified code evidence. P8 checks final snapshots before delivery.

### Measuring the gates

Summarize attempts, failures and total time for each check in a project.

```bash
factory log query "$X" "$theme" --type check.completed --json |
  jq 'group_by(.data.check) | map({check: .[0].data.check, attempts: length,
    failures: map(select(.data.exit_code > 0)) | length,
    measured_ms: map(.duration_ms // .data.duration_ms // empty) | add})'
```

Use `factory log query <X> <theme> --type check.completed --json` for durations and exit codes of acceptance, repository commands and reviews. Compare with stage findings, their dispositions, repair attempts and available worker usage. Count new confirmed defects separately from repeated or disputed findings. Track later escapes in follow-up reviews. Missing telemetry is unknown, never a pass.

## Delivery

Both development skills show implementation progress after every subagent, including blocked assignments. Count distinct PRD stories, never subtasks. Review, documentation and change mapping do not increase the count. One-shot waits for all parts of a story. The supervisor emits `[progress]` lines on stderr, reconstructing completed waves and finished stories on resume. A failed wave gate reopens that wave. QA and readiness remain separate.

Both development skills produce a standalone offline change map under `5_progress/`. A dedicated read-only subagent groups the final diff into before/after flows. For the standard `pr-map` action, the reviewer adapter receives `base`, `head` and `diff` and must also return `flows`. One-shot passes the same array on stdin to `factory render pr-map`. Use `[{"title":"change","before":"old flow","after":"new flow","files":["path"]}]`. Include each changed path exactly once, using rename destinations and original deletion paths. The renderer rejects missing, repeated and unknown paths. Expand folders to compare file paths and Git line counts. Binary files and untracked files have no line counts. The map contains no source text and provides no QA evidence. Standard delivery compares the recorded base with the verified head per repository and exposes the HTML path as `map` in `factory dev status`. One-shot compares the explicitly selected paths against HEAD, including untracked files, and writes `one-shot-<HEAD>.html`. Neither flow uploads the HTML.

Local delivery produces a generated report per repository under `5_progress/` and records remote CI as unrun. For authorized hosted delivery choose github or gitlab in the plan and explicitly set `FACTORY_DEV_PUBLISH` to that destination. Check each origin first. The adapter reuses drafts and verifies target, head, report and CI before readiness. A human handles review and merge. After merge update the base refs and resume for guarded cleanup. Squash merges or unabsorbed telemetry retain the worktree for inspection.

## Recovery and migration

The state writer records a versioned development cursor and phase history together. Preserve the project and worktrees after a stop. Resume only after restoring required checks or resolving the reported issue. Changed inputs or plan invalidate approval or review. Restore the approved revision or return to the owning skill for a newly reviewed project. A dead local supervisor lease can be reclaimed when its worker group has exited. Investigate foreign hosts or unregistered worktrees before intervention.

Historical completed projects remain readable. Clean pre-planning projects may start once their artifacts pass current authoring checks. Finish active legacy runs using the original installation and checkout. Never delete evidence or fabricate phase transitions to migrate.
