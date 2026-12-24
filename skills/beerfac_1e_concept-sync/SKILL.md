---
name: beerfac_concept-sync
description: "Reconcile agreed prototype changes and a chosen UI direction with the approved concept before writing requirements."
---

# Reconcile the concept with approved mockups

Run `beerfac_concept-sync PROJ-<X>-<theme>` when mockup review changed behavior or scope, or settled a choice between candidates. Update the concept and direction log for that project, resolve any conflicts and hand off to `beerfac_write-prd` on either delivery track.

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Resolve `<projects>` with `factory projects` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repository). All paths below are relative to `<projects>/PROJ-<X>-<theme>/`. Ask for the exact existing project if unclear. Never allocate a project here.

## 1. Check readiness before editing

1. Run `factory check concept <concept-file> --json` on `1_concept/PROJ-<X>-concept.md`. Require a successful check and `meta.status` of `approved`. Route a missing, invalid or unapproved concept to `beerfac_concept`. Compact work skips UI exploration. If `meta.compactTrack` is true, return the changed scope to `beerfac_concept` and keep downstream work in draft.
2. Read `1d_prototypes/implementation-handoff.md` and inspect the active screens or component sources it names. Ignore `_dropped/`. Read `1b_visual-companion/layout-decision.md` when present. If the handoff or screens are missing, review is ongoing or `Carried Forward` remains, stop for `beerfac_prototyping`. For `Candidate Directions`, require a single `Selected Direction` and deciding `Finding` in the layout decision.
3. Compare `1d_prototypes/iteration-log.md`, the current mockups and any returned stakeholder answers with the concept and its `Concept Sync Log`. If the iteration log is missing, reconstruct any changes from the handoff and screens and confirm them with the user before saving. Resolve conflicting evidence with the decision owner.
4. Skip to the requirements prompt only if no sync is unfinished, no candidates remain and every concept-affecting change is already reconciled and approved. A log entry alone does not prove approval. On resume, inspect pending edits and repeat review without duplicating entries.
5. Before making changes, check for existing PRDs or an approved checkpoint in `state.json`. Explain which approvals and downstream work would be affected. Route PRD feedback to `beerfac_review-reconcile`. Require explicit authorization to revise existing inputs and leave checkpoint records untouched.

## 2. Reconcile the agreed changes

Save any confirmed missing iteration log in `1d_prototypes/iteration-log.md` using the `beerfac_prototyping` format. Otherwise leave the prototype folder untouched. Classify each unsynced iteration, checking its `Affects concept` flag against the evidence.

| Change | Action |
|---|---|
| Scope | Add or revise the affected goal, flow, capability or screen. Move dropped scope to `Out Of Scope` or `Later`. Keep sibling work in `Decomposition Context` or record the dependency. |
| Behavior | Update the observable rule, state, outcome, constraint or edge case. Reflect changed flows in `Experience Per UI` and the sketches. |
| Presentation only | Leave visual polish in the mockups and handoff. Explain the exclusion at review. |

Keep acceptance criteria, API or schema design and component paths out of the concept. Preserve existing question IDs, evidence and unaffected headings.

- Replace `## Candidate Directions` with `## Selected Direction` using the winning option and finding. If a later iteration superseded a previously selected layout, update `Selected Direction` and `Finding` in the layout decision too.
- Read the append-only `1_concept/PROJ-<X>-direction-log.md`. Record each previously unlogged rejected option with `Dropped` and `Reason`, and each superseded decision with `Was`, `Now` and `Reason`. Use a dated `beerfac_concept-sync` entry per the [direction log format](../beerfac_1_concept/references/scope.md#direction-log). Ensure the concept's `Direction Log` names the file. Keep discarded options out of the working concept.

## 3. Validate and obtain approval

Run `factory check concept <concept-file>`. Fix structural errors and missing direction-log references. Verify the selected layout, handoff and concept agree. Complete any required cross-review here.

Show a short summary of the changes and reasons, presentation-only exclusions, superseded decisions and open questions. Ask one unresolved question at a time. Repeat checks after revisions. Reuse explicit prototype decisions when the sync faithfully records them. Obtain confirmation for new scope, changed behavior without approval or contradictory evidence before recording readiness.

## 4. Record the result and hand off

After approval, append one entry per newly synced iteration under `## Concept Sync Log` at the end of the concept. For a choice without an iteration, name the candidate slug instead. Update the existing `## Handoff Readiness` in place. Keep the current track unless the user changes it. Ask if unset.

```markdown
## Handoff Readiness
- Concept reconciled with mockups: yes
- Open questions for requirements: <none or question IDs and owners>
- Delivery track: <discovery (Linear handoff) or full pipeline (in-repo build)>

## Concept Sync Log
- <YYYY-MM-DD>: Synced from mockup iteration <N>. <summary>
```

Rerun the concept check and verify coverage of every `Affects concept: yes` entry. Where Git is available, commit only the reconciled project files in the projects checkout with `docs(PROJ-<X>): Sync concept with mockup iterations for <theme>`. Discovery without Git ends with the saved files.

If blocked, report the issue and owner and give a restart prompt with the project, workspace and evidence paths. Never claim readiness. Otherwise give the following prompt with actual paths and one track. Discovery uses Linear handoff mode without in-repo implementation notes and ends at Step 2. Full pipeline continues to architecture after requirements.

```text
Run beerfac_write-prd PROJ-<X>-<theme> in <workspace>.
Inputs: <concept path>, <active mockup paths>, <implementation handoff path>.
Delivery track: <track and mode>. Open questions: <none or IDs and owners>.
```

Stop for a new user-started session. Never invoke the next producing skill, use `/compact` as a handoff or write a session-context file.
