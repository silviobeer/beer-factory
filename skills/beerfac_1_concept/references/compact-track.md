# Compact Track

For a small, well-bounded, non-bug change, beerfac_concept also writes the PRD and the architecture in the same session, so `beerfac_plan-implementation` starts next and `beerfac_write-prd` and `beerfac_architecture` are skipped. The files are the **standard** ones, thin but valid: the validators and the worker-context compiler read them, so never invent a combined format.

Follow the owners for the parts below; this file adds only what differs.

| Owner | Follow |
|---|---|
| [beerfac_write-prd](../../beerfac_2_write-prd/SKILL.md) | [Feature Granularity](../../beerfac_2_write-prd/SKILL.md#feature-granularity), the PRD template (§ 4), the edge-case list (§ 3) |
| [architecture](../../beerfac_3_architecture/SKILL.md) | Rules, Workflow (§ 1–4: Inputs, System Fit, Library Scan, Deep Module Design; except § 4's always-write list), and the output template + Summary rules (`references/output-template.md`) |
| [cross-review](../../beerfac_cross-review/SKILL.md) | the reconcile / re-review loop through round 3 |

## Playback draft

Once the direction is selected, draft the stories (Given/When/Then), their ACs, edge cases and the architecture decisions with the Library Scan result in one message; the user corrects the draft instead of answering open questions. Ask architecture questions only where the draft cannot settle them (roles, integrations, rollback).

## Fit gate

Decide after the closing round's clarity question and before the concept is finished; present the verdict and get explicit confirmation. The compact track holds only if **all** are true:

- One PRD: the Feature Granularity split test yields one unit.
- At most 5 stories.
- No UI exploration: no new screen or layout decision; the sketches reuse existing screens and components.
- No open product decision: nothing deferred, no blocking stakeholder question, no vague answer left.
- No `Changes baseline` decision, live-data migration, new external integration or trust boundary.

If any criterion fails, stay on the full track and say which one. If it fails after the files exist (cross-review or user review surfaces a second PRD or an open product decision), keep the PRD and architecture as drafts, delete the `Authored via` bullet from `Handoff Readiness` (the QA risk check then reads `full`), set `Next Step` to the full-track skill and say why.

## Write the three artifacts

In English, concept → PRD → architecture:

- **Concept:** as usual. `Decomposition Context`: single PROJ. `Handoff Readiness`: exactly two bullets, each on its own line with no trailing text: `- Delivery track: full pipeline (in-repo build)` and `- Authored via: concept compact track` (the marker `factory check risk` reads; any other shape reads as a full-pipeline PROJ). `Next Step`: `beerfac_plan-implementation`.
- **PRD:** one file `2_PRDs/PROJ-<X>-PRD-1-<desc>.md`, at most 5 stories with their own ACs, from the playback draft. `UI Implementation Notes` only when stories touch existing UI, naming the components to reuse.
- **Architecture:** `3-4_plan/PROJ-<X>-architecture.md` with `Overview` (2 sentences), `PRDs Covered`, and at least one `### Decision N` with `**Affects:**` and `**Summary:**` (the validator rejects an empty or prose-only section), from the playback draft. Its Summary is the only line workers see, so a task with nothing significant records the real placement ("Extend <module/pattern>; no new boundary, dependency or data"), never a ritual "none". Derive it from the playback draft; stack is inherited; never edit `docs/`.

## Gates and one cross-review

```bash
FACTORY=@SKILLS_HOME@/beerfac_factory/scripts/factory
bash $FACTORY check prds <projects>/PROJ-<X>-<theme>/2_PRDs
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

Drop ground-truth paths that do not exist; add any stakeholder brief and the existing source files that support the architecture decisions (named extension points, reused components). Keep the mode `architecture` and `--persist`: CP1's fast path reads that record. Reconcile findings of any severity and re-review with `--round 2`, then `--round 3`, while findings remain. Remaining Critical/High findings after round 3, or exit `1`, block the handoff.

## Handoff

After user approval commit once: `docs(PROJ-<X>): add concept, PRD and architecture for <theme>`. Then give the copyable start prompt for **beerfac_plan-implementation** (4) with the workspace, PROJ, the architecture path and the PRD directory; the user approves architecture and plans together at Checkpoint 1.
