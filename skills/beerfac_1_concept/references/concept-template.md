### Template

Keep Status at `Draft` through automatic review. Set it to `Approved concept` only on explicit approval.

```markdown
# PROJ-<X> Concept - <theme>

## Status
Draft

## Feature Seed

## Decomposition Context
- Original broader seed:
- Approved project map:
- This PROJ's role:
- Sibling PROJs:
- Depends on:
- Blocks:
- Scope intentionally assigned to another PROJ:

## Project Context
- Existing system:
- As-is reference (discovery track): `0_context/existing-state.md` if captured
- Relevant constraints:
- Prior related specs:
- Clarification brief: <path | captured in this concept>; problem owner / deputy: <if known>

## Problem And Goal
- **Job to be done:** When <situation>, <who> wants <goal>, so that <benefit>.
- **Problem:** <what stops them today; no solution in it>
- **Goal:** <what is true when the job gets done well>

## Root Cause
<the "why" chain from symptom to cause, each step with its source (seed, brief, what the user said, code path, doc) or visibly marked as a guess>

## Primary Users And Scenarios

## Current Workflow Or Pain

## Success Criteria

## Scope
### In Scope
### Out Of Scope
<the no-gos: what is deliberately left out>
### Later
<good ideas past this PROJ's boundary: they come back only as a new PROJ (or a new concept iteration), never as unfinished work of this one>

## Selected Direction
<open with an overview of the solution as a whole: what it is, its parts and how they fit, in plain words, before any persona>
<or `## Candidate Directions` with the live approaches when a UI feature decides by prototype; see [Exploration](scope.md#exploration)>

## Experience Per UI
<for each UI the solution touches (for example web, desktop, mobile, emails and notifications): who uses it, what changes for them, and what they see and do, step by step; a breadboard and a fat-marker sketch per added or changed screen (references/sketches.md). "None" only for a change no user sees>

## Key Behaviors And Flows

## Data, Permissions, And Constraints

## Key Terms And Disputed Scenarios
- <term>: <definition in one sentence; what counts, what does not>
- <borderline scenario> → <agreed outcome and why>

## Error Handling And Edge Cases

## High-Level Implementation Success
- User/stakeholder success:
- Product constraints:
- Operational constraints:
- Existing behavior to preserve:
- Downstream attention needed:

## Handoff Readiness
- Delivery track: full pipeline (in-repo build) | discovery (Linear handoff)

## Direction Log
Dropped options and superseded decisions: `PROJ-<X>-direction-log.md`. Not input for later stages.

## Assumptions Confirmed

## Open Questions
<unresolved product decisions as `- [ ] Q-<X>-<nn> · ask: <role> · via: <how> · <question>` items (`via:` optional); the line `None.` when there are none>

## Risks And Trade-Offs

## Rabbit Holes
| Detail that could blow up the effort | How the design avoids it |
|---|---|

## Testing Focus

## Next Step
- UI feature: beerfac_wireframing
- Backend/API feature: beerfac_write-prd
- Compact track: beerfac_4-dev
- Technical concept with jointly approved PRDs: beerfac_architecture
```

### Open Questions

Write every unresolved product decision as one item of the `## Open Questions` block, so that nobody has to guess what is still open. Item format: `- [ ] Q-<X>-<nn> · ask: <role> · <question>`; the separator is the middle dot U+00B7 with one space on each side, `<nn>` has at least two digits starting at `01`, and `<role>` is exactly one of `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security`, `ops`. Add the optional field `· via: <how> ·` after the role to say how the question gets resolved, one of `research` (a fact a subagent can look up outside the repo), `prototype` (a reaction to a rough artifact; on the full track `beerfac_wireframing` or `beerfac_prototyping` takes it), `grill` (a conversation with the role that decides) or `task` (work that must happen first, such as access or a data export, before anyone can decide). IDs are unique within the PROJ, never reused and never deleted; an answered question becomes `- [x] <same line> · answered: YYYY-MM-DD · ref: <path#anchor | Q-<X>-<nn> | https URL | withdrawn>`. Use the single line `None.` for an empty block. The lines count toward the cap.

### Self-Review

Before the user reviews it, check the written concept and fix issues inline; ask the user when a fix needs unconfirmed information:

1. **Placeholders:** no `TBD`, `TODO`, empty sections, or vague words standing in for decisions, and no [`Not Yet Specified`](scope.md#draft-concept) section left. `Candidate Directions` is the one allowed open decision ([Exploration](scope.md#exploration)).
2. **Consistency:** direction, scope, users, success criteria, and risks do not contradict each other, and each traces back to the job: the direction gets it done, every in-scope item serves it, every success criterion measures it.
3. **Job and problem:** `Problem And Goal` opens with exactly one `Job to be done` in the `When …, … wants …, so that ….` form and one `Problem`, neither naming a product, screen or feature; a reader who sees only these two lines knows what the PROJ is for.
4. **Scope:** focused enough for one PROJ, or decomposed with map, siblings, dependencies, and excluded sibling scope documented; `Later` holds nothing this PROJ still needs to reach its success criteria.
5. **Ambiguity:** requirements cannot be read in materially different ways; key terms are defined and disputed scenarios settled.
6. **Coverage:** success criteria, out of scope, and users/scenarios are explicit; the [direction log](scope.md#direction-log) holds every dropped option; confirmed assumptions are recorded, unresolved ones not hidden.
7. **Contract:** every template section, including `Handoff Readiness`, `Root Cause` and `Experience Per UI`, is filled, within the cap.
8. **Boundary:** respect the [ownership boundary](../SKILL.md#boundary); implementation success reads as product constraints or risks, not technical design, and sketches stay rough.
9. **Experience:** every UI the solution touches is covered from the user's side, with the [sketches](sketches.md) for each added or changed screen, and the overview in `Selected Direction` comes before any persona detail.
10. **Gate:** run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory check concept <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md` with `--profile proj --strict-template` (the template headings, plus a valid `## Open Questions` block and question IDs unique across the PROJ's documents; `--profile default` checks the headings only, for a concept outside a PROJ folder) and fix every error.
