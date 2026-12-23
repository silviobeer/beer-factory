# Technical artifacts

Use the standard Beer Factory filenames and headings so architecture and development read the same approved inputs. Start both outputs as drafts.

## Concept

Write `1_concept/PROJ-<X>-concept.md` using the [concept template](../../beerfac_1_concept/references/concept-template.md). Keep its heading order and 150-line budget. Use these sections to make the technical decision inspectable.

- **Problem And Goal / Root Cause** — observed symptom, frequency, cost, trigger and evidence. Separate hypothesis from fact.
- **Project Context** — repositories, revisions, callers, storage, prior attempts, seed and collector provenance. Cite code or tests by location.
- **Scope** — list affected modules and exclusions. Include these exact standalone lines only after checking the invariants.

```text
Technical work: yes
Behavior preserved: yes
```

- **Key Behaviors And Flows / Data, Permissions, And Constraints** — for each invariant record baseline, evidence or gap, verification method and corresponding story AC. Preserve errors, access boundaries, data semantics and operational guarantees.
- **Selected Direction / Direction Log** — strategy, credible alternatives, strongest objection, response and remaining design choices.
- **Success Criteria / Risks And Trade-Offs** — measurable outcome, proof, rollout, mixed versions, rollback, residual uncertainty and any spike decision. Never invent measurements.
- **Experience Per UI** — name existing screens and interactions to preserve or explain why there is no UI impact.
- **Handoff Readiness** — use `- Delivery track: full pipeline (in-repo build)`. Name `beerfac_architecture` in Next Step. Resolve all scope or acceptance questions.

## Requirements

Write `2_PRDs/PROJ-<X>-PRD-<Y>-<slug>.md` with the [PRD template](../../beerfac_2_write-prd/references/prd-template.md). Start with one PRD. Agree splits at independently verifiable and deployable boundaries. Use real actors or systems, unique IDs and story-owned positive and negative criteria. Cover each invariant and success measure. Include characterization checks before risky changes, interruption, rollback and removal of superseded paths where applicable. Leave mechanisms open.

```markdown
### US-1: Preserve queued exports during rollout
**Given** a pending export from the current release
**When** a worker handles the job during rollout
**Then** the export preserves tenant ownership and row order

**Acceptance Criteria:**
- [ ] AC-1: Positive — Both versions produce the same rows in the same order before and after rollback.
- [ ] AC-2: Negative — A mismatched tenant receives no rows and no export is created.
```
