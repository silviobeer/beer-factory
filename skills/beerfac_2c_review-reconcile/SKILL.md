---
name: beerfac_review-reconcile
description: "Reconcile PRD review feedback with the product owner, update affected discovery artifacts and record unresolved decisions."
---

# Reconcile a PRD review

Use `beerfac_review-reconcile PROJ-<X>-<theme>` when a reviewer raises gaps or conflicting requirements in existing product PRDs. Resolve each point with the product owner. Keep the decision record, developer agenda and reviewer changelog in `2_PRDs/`. Edit source artifacts only. Only `beerfac_handoff-package` may create a fresh run under `2b_handoff/`.

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Resolve `<projects>` with `factory projects` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo). Paths below are relative to `<projects>/PROJ-<X>-<theme>/`.

## 1. Confirm the project and review scope

Ask for the exact existing project and review text or file if missing. Check `factory projects list` and work on one project. Read the canonical decisions first, then `1_concept/PROJ-<X>-concept.md`, the review and all `2_PRDs/PROJ-<X>-PRD-*.md` except `*-review-decisions.md`. Resolve cited IDs, rules and sections against the current sources. For UI work inspect `1d_prototypes/implementation-handoff.md`, the screens it names and `iteration-log.md`.

| If the review concerns | Return to |
|---|---|
| `Technical work: yes` in Scope | `beerfac_tech-concept` for joint concept and PRD review |
| `- Authored via: concept compact track` | `beerfac_concept` for joint revision of all compact artifacts |
| Missing product PRDs or copyedits alone | `beerfac_write-prd` |
| Fresh mockup iterations before requirements | `beerfac_prototyping`, then `beerfac_concept-sync` if needed |

Write new records in English. Converse in the user’s language. Preserve identifiers, verbatim evidence and intended localization. Before CP1 approval, return non-English canonical acceptance criteria to the owning skill for an approved English revision. Preserve sealed criteria verbatim; a newer language policy alone must not reopen approval. If changes affect sealed inputs, stop for explicit revision authority and the owning review. Never carry prior approval over changed inputs.

## 2. Record each decision before editing

Resume the matching review record at the first unresolved point. For a new round create `2_PRDs/<prd-stem>-review-decisions.md`. If that name is taken or several PRDs are involved, use `2_PRDs/PROJ-<X>-round-<NN>-review-decisions.md` with the next free number. Preserve previous rounds.

Start with the review source, a `Decision Summary` table and a `Developer Meeting Agenda`. Give each gap a stable ID, status `Open` and fields **Gap**, **Decision** and **Artifact follow-up**. Work through one gap at a time.

1. Explain the conflict and its consequences. Compare realistic options and recommend one with reasons. Confirm suggestions with the owner.
2. Record the owner's choice and rationale immediately. If engineering input is needed, mark it `Open — needs developer meeting` and add the precise question and owner to the agenda.
3. Map each decision to affected stories, concept sections and screens using [decision mapping and changelog](references/reconciliation.md). Check shared rules across all PRDs. Record sibling impacts as dependencies or future scope. Resolve newly exposed choices before editing.

## 3. Apply decisions and verify the full set

Apply only agreed changes. Track deferred questions in the affected PRDs and close answered questions in place. Update the concept and contradictory screens together, log mockup changes and maintain `2_PRDs/review-changelog.md`. Never patch a packaged copy.

- For changed concepts run `factory check concept <concept-file> --profile proj`. If the concept is missing, record the gap and return to `beerfac_concept` before requirements review.
- After each PRD revision run `factory check prds <projects>/PROJ-<X>-<theme>/2_PRDs --strict`. Immediately follow the [complete requirements review](../beerfac_2_write-prd/references/requirements-review.md) in this session. Repeat validation and review after further edits.
- Stop on failed checks, unavailable review or remaining Critical/High findings. State the issue, evidence and owner. Never claim readiness with unresolved product decisions.

## 4. Confirm the outcome and hand off

Show the decision summary, changed and unchanged layers, review results, remaining ambiguities and agenda. Request explicit confirmation. Mark confirmed changes `Decided and applied`. Leave deferred items open. Where Git is available, commit only this project's approved changes with `git -C <projects>` and message `docs(PROJ-<X>): Reconcile <review> feedback into PRDs and mockups for <theme>`.

Give one copyable prompt for a new user-started session. Substitute actual paths, IDs and blockers. Never invoke the next producing skill, use `/compact` for handoff or create a session-context file.

- **Deferred decisions** — `Resume beerfac_review-reconcile PROJ-<X>-<theme> in <workspace> with <decision record>, <meeting answers> and <open IDs and owners>.`
- **New package requested on either track** — `Use beerfac_handoff-package PROJ-<X>-<theme> in <workspace> with <approved source paths> and <review-changelog path> for <audience and track>.`
- **In-repo build** — `Use beerfac_architecture PROJ-<X>-<theme> in <workspace> to check <approved PRDs and concept> against <decision record and dependencies>.`
- **Discovery complete** — provide the approved PRDs and changelog for Linear and stop.
