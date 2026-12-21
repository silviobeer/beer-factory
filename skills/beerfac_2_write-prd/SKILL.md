---
name: beerfac_write-prd
description: "Turn an approved concept and applicable UI contracts into reviewed PRDs with testable stories for architecture or external handoff."
---

# Write requirements

Write the English requirements in `2_PRDs/`. Leave design and implementation to later sessions.

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Every artifact path below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ; when the PROJ is not given, ask which one to use (existing or new) instead of guessing. Commit artifacts there (`git -C <projects> …`), apart from the code.

## Boundaries

Keep scope within this PROJ. Preserve identifiers, paths, quotations and product localization. Discuss in the user's language. Revise English ACs only with approval and repeat review. Never silently translate a sealed AC.

Finish validation, independent review and user approval here. Stop on a missing prerequisite, unresolved decision or unavailable review. Give the owner and the missing evidence. Never start the next producing skill or use `/compact` to hand off.

## Delivery Track

Detect how this PROJ will be delivered before writing PRDs. The concept's `Handoff Readiness` section (written by `beerfac_concept`, confirmed by `beerfac_concept-sync`) sets `Delivery track`. A concept without it is not approved: return to `beerfac_concept`.

- **Full pipeline (in-repo build):** Architecture and development follow. Write PRDs normally, including the short `UI Implementation Notes` section (screen references and a pointer to the handoff).
- **Discovery / Linear handoff:** There is no codebase here. You are producing a developer handoff that goes to Linear (https://linear.app). The developer who picks it up owns architecture and implementation. In this mode:
  - Write the same PRDs (user stories, acceptance criteria, edge cases) — these are the contract.
  - Do **not** invent in-repo file paths or component locations. `UI Implementation Notes` carries mockup references only.
  - Do **not** recommend `beerfac_architecture` (3); the pipeline stops at Step 2 for this PROJ.

## Workflow

### 1. Confirm inputs

Read these inputs:

1. `docs/PRODUCT.md` (30 lines) — purpose and audience
2. Concept: `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md` — all sections except `Direction Log`, `Assumptions Confirmed`, `Risks And Trade-Offs`, `Testing Focus`
3. UI mockups: follow the screen/source references in `1d_prototypes/implementation-handoff.md`.
4. UI implementation handoff: `<projects>/PROJ-<X>-<theme>/1d_prototypes/implementation-handoff.md`
5. Optional Wireframing decision: `<projects>/PROJ-<X>-<theme>/1b_visual-companion/layout-decision.md`
6. Optional design language: `<projects>/PROJ-<X>-<theme>/1c_design/design-language.md`
7. Optional shared sibling design language referenced by the concept, layout decision, or mockup handoff

Do not read `1_concept/PROJ-<X>-direction-log.md` or anything under `_dropped/`: they hold discarded directions, not requirements input.

For UI features, mockups and `implementation-handoff.md` are required inputs. They define screens, flows, states, component reuse, new component candidates, design tokens, the interaction contract, and implementation tolerance.

If a UI feature has no mockups, stop and hand off to `beerfac_wireframing` -> optional `beerfac_frontend-design` -> `beerfac_prototyping` first. Pure backend/API features may proceed directly from the concept. If the concept still lists `Candidate Directions`, or `1d_prototypes/iteration-log.md` has an `Affects concept: yes` entry the concept's `Concept Sync Log` does not cover, stop and hand off to `beerfac_concept-sync` first.

### 2. Establish scope and dependencies

Check existing PRDs for overlap. Resolve the source and expected behavior of each UI state, including which interactions are demo-only. For a decomposed project, record sibling contracts and preconditions without absorbing their scope. List enabling work under dependencies with affected stories, evidence and owner. Leave technical choices to architecture. Return new product decisions to `beerfac_concept`.

### 3. Write stories

Follow the [PRD template](references/prd-template.md) for splitting, numbering, questions and exact syntax. Give **each** story both Positive and Negative ACs. Include the protected state when access fails or input is invalid. Cover empty data, quotas, retry, security and performance wherever applicable.

### 4. Check and approve

Run `factory check prds <projects>/PROJ-<X>-<theme>/2_PRDs --strict` after every edit. Follow the [requirements review](references/requirements-review.md) immediately to review the whole set, reconcile and secure user approval. Stop on a failed check, unresolved Critical/High finding, pending product question or missing approval. A self-check cannot replace independent review.

### 5. Handoff

- **Full pipeline:** recommend `beerfac_architecture` (3) for PROJ-level technical design. For UI features, the mockups and implementation handoff remain visual references for architecture. If an external review package is requested, `beerfac_handoff-package` (2b) can export the approved artifacts without changing the delivery track or replacing architecture.
- **Discovery / Linear handoff:** do not recommend `beerfac_architecture`. If the work goes to people outside this repo (an external UI/UX expert, an external dev team) and a single standalone deliverable is wanted, recommend `beerfac_handoff-package` (2b) to assemble a self-contained, zippable package. The pipeline ends here for this PROJ.

Commit the approved files separately when using Git. Substitute actual paths and the full project identifier in the new-session prompt.

> Use beerfac_architecture for PROJ-<X>-<theme> in <workspace>. Read <concept path>, <PRD directory> and <applicable UI contracts>. Verify <dependency evidence>. Blockers are <list or none>.

For a requested external package use the same prompt with `beerfac_handoff-package` and name the audience and delivery track. Otherwise close discovery with the approved files.

Before CP1 approval, return non-English canonical acceptance criteria to the PRD owner for English revision. Preserve sealed criteria verbatim; a newer language policy alone must not reopen approval.
