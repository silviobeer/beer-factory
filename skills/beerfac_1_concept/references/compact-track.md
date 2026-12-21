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
F=@SKILLS_HOME@/beerfac_factory/scripts/factory
P="$(bash "$F" projects)/PROJ-<X>-<theme>"
C="$P/1_concept/PROJ-<X>-concept.md"
A="$P/3-4_plan/PROJ-<X>-architecture.md"
bash "$F" check concept "$C" --profile proj --strict-template
bash "$F" check prds "$P/2_PRDs" --strict
bash "$F" check architecture "$A" "$P/2_PRDs"
```

Repeat all checks after every change. Stop on failure or a concept line-cap warning. Confirm exactly one PRD and set `PRD` to its full path, excluding any review-decisions file. Run this combined review instead of a separate concept review, immediately and without asking.

```bash
truth=()
for file in docs/PRODUCT.md docs/ARCHITECTURE.md docs/GUIDELINES.md; do
  if [ -f "$file" ]; then truth+=("$file"); fi
done
args=()
if [ "${#truth[@]}" -gt 0 ]; then args=(--ground-truth "${truth[@]}"); fi
bash "$F" review architecture <X> <theme> \
  --artifacts "$C" "${PRD:?Set the reviewed PRD path}" "$A" "${args[@]}" \
  --also-focus concept,requirements \
  --author-provider @PROVIDER@ --author-model "<session-model>" --persist --round 1
```

Include available baseline docs from the configured checkout, any stakeholder brief and source files supporting extension points or component reuse in `truth`. Keep mode `architecture` and `--persist` for checkpoint evidence. Inspect architecture findings even on exit 0. Reconcile all severities and repeat through rounds 2 and 3 while findings remain. Failed reviews and unresolved Critical/High findings block handoff.

## Handoff

After user approval commit once: `docs(PROJ-<X>): add concept, PRD and architecture for <theme>`. Give a copyable prompt with actual values for the next user-started session.

> Run `beerfac_4-dev PROJ-<X>-<theme>` in <workspace>. Read <architecture path> and <PRD directory>. Confirm approval of reviewed inputs before planning. Blockers: <none or list>.

The resulting plan still requires validation and independent review.
