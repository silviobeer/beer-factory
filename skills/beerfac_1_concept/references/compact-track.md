# Compact Track

For a small, well-bounded, non-bug change, beerfac_concept also writes the PRD and the architecture in the same session, so `beerfac_4-dev` starts next and `beerfac_write-prd` and `beerfac_architecture` are skipped. The files are the **standard** ones, thin but valid: the validators and the worker-context compiler read them, so never invent a combined format.

Follow the owners for the parts below; this file adds only what differs.

| Owner | Follow |
|---|---|
| [beerfac_write-prd](../../beerfac_2_write-prd/SKILL.md) | Feature Granularity, PRD template and edge cases in its linked PRD template |
| [architecture](../../beerfac_3_architecture/SKILL.md) | Inputs, system fit, library scan, module design and the linked architecture output template |
| [cross-review](../../beerfac_cross-review/SKILL.md) | the reconcile / re-review loop through round 3 |

## Playback draft

Once the direction is selected, draft the stories (Given/When/Then), their ACs, edge cases and the architecture decisions with the Library Scan result in one message; the user corrects the draft instead of answering open questions. Ask architecture questions only where the draft cannot settle them (roles, integrations, rollback).

## Fit gate

Decide after the closing round's clarity question and before the concept is finished; present the verdict and get explicit confirmation. The compact track holds only if **all** are true:

- One PRD: the Feature Granularity split test yields one unit.
- One to three stories, all extending existing modules. Identify each module and its extension point.
- In-repo delivery with an agreed direction.
- No UI exploration: no new screen or layout decision; the sketches reuse existing screens and components.
- No open product decision: nothing deferred, no blocking stakeholder question, no vague answer left.
- No `Changes baseline` decision, live-data migration, new external integration or trust boundary.

If any criterion fails, stay on the full track and say which one. If it fails after the files exist (cross-review or user review surfaces a second PRD or an open product decision), keep the PRD and architecture as drafts, remove the compact scope declaration and the `Authored via` bullet from `Handoff Readiness` (the QA risk check then reads `full`), set `Next Step` to the full-track skill and say why.

## Write the three artifacts

In English, concept → PRD → architecture:

- **Concept:** in Scope add a standalone line `Compact scope: N stories, 1 PRD, existing modules, exclusions checked` with N replaced by the actual count. `Decomposition Context`: single PROJ. `Handoff Readiness`: exactly two bullets, each on its own line with no trailing text: `- Delivery track: full pipeline (in-repo build)` and `- Authored via: concept compact track` (the marker `factory check risk` reads; any other shape reads as a full-pipeline PROJ). `Next Step`: `beerfac_4-dev`.
- **PRD:** one file `2_PRDs/PROJ-<X>-PRD-1-<desc>.md`, one to three stories each with its own `- [ ] AC-1: Positive — ...` and `- [ ] AC-2: Negative — ...`, from the playback draft. `UI Implementation Notes` only when stories touch existing UI, naming the components to reuse.
- **Architecture:** `3-4_plan/PROJ-<X>-architecture.md` with `## Prerequisites` containing `None.` (unresolved dependencies require full scope review), `Overview` (2 sentences), `PRDs Covered`, and at least one `### Decision N` with `**Affects:**` and `**Summary:**` (the validator rejects an empty or prose-only section), from the playback draft. Its Summary is the only line workers see, so a task with nothing significant records the real placement ("Extend <module/pattern>; no new boundary, dependency or data"), never a ritual "none". Derive it from the playback draft; stack is inherited; never edit `docs/`.

## Gates and one cross-review

```bash
FACTORY=@SKILLS_HOME@/beerfac_factory/scripts/factory
bash $FACTORY check prds <projects>/PROJ-<X>-<theme>/2_PRDs --strict
bash $FACTORY check architecture <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md <projects>/PROJ-<X>-<theme>/2_PRDs
```

Plus the concept cap from [Automatic Cross-Review](../SKILL.md#automatic-cross-review). Re-run after every change; a failure blocks review and handoff. This **replaces** beerfac_concept's own cross-review: in the same turn and without asking, run one review of the whole set with the installed `factory` (a project-local `scripts/factory` may predate `--also-focus`):

```bash
bash $FACTORY review architecture <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md \
    <projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-*.md \
    <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md \
  --ground-truth docs/PRODUCT.md docs/ARCHITECTURE.md docs/GUIDELINES.md \
  --also-focus concept,requirements \
<!-- only:claude,codex -->
  --author-provider <current-writer> --persist --round 1
<!-- /only -->
<!-- only:antigravity -->
  --author-provider antigravity --author-model "<session-model>" --persist --round 1
<!-- /only -->
```

Drop ground-truth paths that do not exist; add any stakeholder brief and the existing source files that support the architecture decisions (named extension points, reused components). Keep the mode `architecture` and `--persist`: the checkpoint needs the independent review evidence. Reconcile findings of any severity and re-review with `--round 2`, then `--round 3`, while findings remain. Remaining Critical/High findings after round 3, or exit `1`, block the handoff.

## Handoff

After user approval commit once: `docs(PROJ-<X>): add concept, PRD and architecture for <theme>`. Give a copyable prompt with actual values for the next user-started session.

> Run `beerfac_4-dev PROJ-<X>-<theme>` in <workspace>. Read <architecture path> and <PRD directory>. Confirm approval of reviewed inputs before planning. Blockers: <none or list>.

The resulting plan still requires validation and independent review.
