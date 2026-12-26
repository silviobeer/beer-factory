---
name: beerfac_intake
description: "Create or resume an existing repository’s curated documentation baseline, or audit drift on request. Reconcile code evidence with the developer before sealing."
---

# Intake — establish the baseline for one code repository

Use intake before the first PROJ to establish `docs/` and root `AGENTS.md`.
Code establishes current behavior. Ask the developer about intent, non-goals,
security requirements and conflicting conventions. P7 curation maintains the
sealed baseline. Reopen it here only for an explicit drift audit.

## 1. Choose the repository and resume work

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`, falling back to `specs/` in the current repo). Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Intake creates no PROJ folder or `state.json`.

Run `factory mode` and `git rev-parse --show-toplevel`. Work from the code
repository root. Use its directory name for `<repo>`. If there is no Git root
or this is the workspace root, projects, system docs or factory checkout,
stop and ask which code repository to use.

| Mode | Working folder `<intake>` for drafts and decisions |
|---|---|
| Single repo | `<projects>/intake/` |
| Multi-repo | `<projects>/intake/<repo>/` |

Read the [baseline checklist](references/baseline.md) and inspect the working folder.

- Resume an unfinished interview or incomplete baseline even if `docs/PRODUCT.md` exists. Keep recorded decisions and continue at the first unresolved item.
- For a complete baseline, stop unless asked for an audit. Draft only the changes for an audit.
- With no application code, stop and give a new-session prompt for `beerfac_bootstrap` (0c).
- Otherwise start a new baseline. Preserve existing rules unless the developer explicitly retires them in a recorded decision.

## 2. Prepare the drafts and interview queue

<!-- only:claude -->
Use a foreground `Agent` for prepare and another for apply. Use read-only `Explore` agents for scans where useful. Interview with `AskUserQuestion` for choices and numbered questions for open answers.
<!-- /only -->
<!-- only:codex -->
Perform prepare and apply inline. Interview with numbered questions in the conversation.
<!-- /only -->
<!-- only:antigravity -->
Use `invoke_subagent` with `TypeName: "self"` and fresh context for prepare and apply. Wait for each result. Use `research` for read-only scans where useful. Interview with `ask_question` for choices and numbered questions for open answers.
<!-- /only -->

If delegation is unavailable, perform the same roles inline. Prepare owns the
drafts. Return only artifact paths and the numbered interview queue (≤300 tokens
per batch). Keep full scan notes out of the interview.

Run three passes and draft the seven core files and applicable UI files in `<intake>/`.

1. **Architecture.** Trace entry points, module boundaries, data flow, persistence and integrations. Put detail beyond the architecture summary in draft `architecture/` pages.
2. **Quality and security.** Inspect tests, error handling, validation and authentication. Identify project-specific checks and conflicting conventions.
3. **Components and design.** For UI code, run `factory render registry --check`. For a nested app use `factory render registry <app> --out docs/components.md --check`. The renderer scans outermost `components/` directories under `src/`. Record stale or missing output for regeneration at seal. Queue missing purpose and usage limits for interview. Extract tokens from CSS or framework configuration. If absent, point to `beerfac_frontend-design` (1c).

Mark each new draft statement with `[extracted: <file:line evidence>]`,
`[assumed]` or `[gap: <question>]`. Keep evidence for generated rows in
scan notes so the registry stays reproducible. Queue every assumption, gap
and inconsistency for the developer.

### System docs entry

When `factory config FACTORY_DOCS_DIR` returns a folder (`<docs>`), read the
system docs and draft `<intake>/system-docs-entry.md` with the same markers.
Cite relevant pages without duplicating them in the code repository.

Include this repository's role, owned data and services, neighbours with
contract and direction, and links to the repo and its `docs/ARCHITECTURE.md`.
Queue contradictions with code. Record issues outside this entry in
`decisions.md` for the system docs owner. If `<docs>/ARCHITECTURE.md` lacks
a repository map, ask where to place the entry. Preserve every other entry and page.

## 3. Interview and reconcile

Read the [reconciliation procedure](references/bootstrap-reconcile.md).
The main agent owns the interview and decision log. Ask one topic at a time,
wait for answers and record each decision before the next item. Apply each
decision to all affected drafts. Review the reconciled changes with the developer.

If the developer is unavailable, leave marked drafts in place. Note the open
queue in `<intake>/README.md`. Give a copyable `beerfac_intake` resume prompt
with the workspace, paths, blocker and owner. Leave final docs untouched.

## 4. Verify and seal

1. Recheck the baseline checklist. Apply approved component documentation blocks and regenerate the registry with the same command without `--check`, using `--out <intake>/components.md`. Preserve any hand-written inventory until its contents are reconciled. Check any generated showcase changes. Merge approved drafts into `docs/` and root `AGENTS.md`, removing all provenance markers. Update only the agreed repository map entry and check it separately for markers.
2. Run `factory check intake` from the code repository. It checks required files, caps, markers and `D-BOOTSTRAP` decisions. On failure, leave changes uncommitted, fix and rerun. If blocked, give the resume prompt.
3. Commit only the reviewed changes. Use `docs: intake baseline — initial curated docs` for the first baseline and describe the delta for an audit.
   - In single-repo mode include `<intake>/` alongside baseline and component documentation changes.
   - In multi-repo mode commit the code repository changes separately. Use `git -C <projects> …` for the intake folder and `git -C <docs> …` for a changed repository map (`docs: <repo> repository map entry`).

Report the check result and every commit. For an audit, summarize the outcome
and stop. For the first PROJ, fill in the actual paths and give this prompt
for a new user-started session. Never invoke the next skill or use `/compact`
for handoff.

```text
beerfac_guide — Route the first PROJ in <workspace>. Use <repo-root>/AGENTS.md and <repo-root>/docs/ as the sealed baseline. Intake decisions are in <intake>/decisions.md.
```
