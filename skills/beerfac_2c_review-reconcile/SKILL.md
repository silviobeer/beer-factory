---
name: beerfac_review-reconcile
description: "Reconcile PRD review feedback with the product owner, update affected discovery artifacts and record unresolved decisions."
---

# Review Reconcile — Resolve PRD Review Feedback Into The Artifacts

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Every artifact path below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ; when the PROJ is not given, ask which one to use (existing or new) instead of guessing. Commit artifacts there (`git -C <projects> …`), apart from the code.

## Artifact Language

From `beerfac_write-prd` (Step 2) onward, write all newly authored artifacts
in English: PRDs, plans, decision records, handoff packages/prompts, findings,
worker reports, QA evidence summaries, documentation and PR descriptions.
Converse with the user in their language. Preserve identifiers, file paths,
verbatim source evidence and the product's required UI/localization language.
Concepts and discovery inputs may use another language; derive English artifacts
from them. Before CP1 approval, return non-English canonical PRD ACs to
`beerfac_write-prd` for an approved English revision before downstream
verbatim copying. On resume after CP1 is sealed, preserve approved PRD/plan ACs
verbatim; a newer language policy alone must not reopen approval. New records
remain English. Change sealed canonical ACs only through an explicit user-
authorized revision and the owning review; never silently translate them.

## Boundary and handoff

Finish checks, required cross-review and user review here. If blocked, name the issue and owner. Otherwise give a copyable prompt for a new user-started session with the next skill, exact PROJ identifier when applicable, workspace and input paths. Stop there. Never auto-start another producing skill, use `/compact` for handoff or create a session-context file. When the track is complete, say so instead of inventing a next step.

After PRDs are written (and often after they were handed to a developer), a review comes back: a list of gaps, contradictions, ambiguities, and questions on the PRDs. This skill works through that review **point by point**, decides each item with the product owner or defers it to a developer meeting, and reconciles the agreed outcomes back into the PRDs, the concept, and the mockups — so the artifacts again match what was actually decided.

It is the post-requirements counterpart of `beerfac_concept-sync`:

- `beerfac_concept-sync` (1e): mockup iterations → concept, **before** requirements.
- `beerfac_review-reconcile` (2c): review feedback → PRDs/concept/mockups, **after** requirements.

It produces a durable decision record, an explicit agenda of items that still need a developer meeting, and a handoff-facing changelog so downstream UI/UX experts and developers can trace what changed since the version they reviewed. It does **not** edit existing `2b_handoff/` package runs.

## When To Use

- PRDs exist (`beerfac_write-prd` is done) and a review of them came back.
- The review raises gaps, contradictions, open questions, or "decisions to resolve".
- The product owner needs to decide each point and have the PRDs updated to match.
- External teams (UI/UX, developers) will later need to see what changed and why.

## When To Skip

- No PRDs exist yet — write them first with `beerfac_write-prd` (2).
- The feedback is pure copyediting with no scope/behavior decisions (just edit the PRD directly).
- The change is a fresh mockup iteration, not a PRD review — use `beerfac_prototyping` (1d) + `beerfac_concept-sync` (1e).

## Core Principle

Decide before you edit. Capture every decision in a record **before** touching the binding PRDs, so the trail from "review gap" to "artifact change" is always reconstructable. Never silently resolve a gap by editing a PRD with no recorded rationale.

Not every gap is the product owner's to decide. Some require engineering input (architecture, feasibility, effort, security). Those are **deferred to a developer meeting**, not force-decided — they stay open with a clear status and land on an agenda.

`<projects>/PROJ-<X>-<theme>/2b_handoff/` contains generated, dated package runs. Treat every existing run folder and file there as immutable. This skill updates source artifacts only (`1_concept/`, `2_PRDs/`, `1d_prototypes/`). If the external handoff must reflect reconciled changes, run `beerfac_handoff-package` (2b) afterward so it creates a new dated run from the updated sources.

## Decomposed PROJ Handling

Work one PROJ at a time. A review usually targets one PROJ's PRDs. If the review touches a sibling PROJ's scope, do not pull that scope in here — record it as a cross-PROJ dependency or `Future Scope` note and keep this PROJ's decisions local.

## Input

Read these inputs:

1. The review itself — pasted text or a file the user provides (gaps, questions, suggested updates).
2. Target PRDs: `<projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-*.md`.
3. The canonical scope/decisions source if one exists (e.g. an explicitly supplied source document) — **read it first** so no decision contradicts a canonical rule.
4. Concept: `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md` (if it exists), `Scope` and `Key Behaviors And Flows` sections.
5. Mockups: screen/source references in `1d_prototypes/implementation-handoff.md` + `iteration-log.md`.

If the review references decision IDs, rules, or sections, resolve them in the source documents before interpreting the gap — an answer that violates a canonical rule is wrong even if it closes the gap.

## Workflow

### 1. Create The Decision Record First

Before editing any binding artifact, create a decision record for this review round:

`<projects>/PROJ-<X>-<theme>/2_PRDs/<prd-stem>-review-decisions.md`
(or `PROJ-<X>-round-<NN>-review-decisions.md` when the review spans several PRDs).
Keep the `-review-decisions.md` ending: the PRD gates and `beerfac_handoff-package` tell records from PRDs by it.

Seed it with one entry per raised gap, each marked `Open`, plus a `Decision Summary` table and a `Developer Meeting Agenda` section (initially empty). Per entry, reserve fields: **Gap**, **Decision**, **Artifact follow-up** (per layer).

### 2. Go Through The Gaps Point By Point — Explain And Decide In One Loop

For each gap, in one pass:

1. **Explain it plainly** — what the review is flagging and *why it is a problem* (e.g. the same thing is specified two contradictory ways; an undefined state the system must handle). Translate jargon; if the user works in another language, explain in theirs while keeping the record in English.
2. **Frame the choices** — present the realistic options with a clear recommendation and the trade-offs visible. If the review suggests a "best practice", treat it as one option to confirm or override, not a default.
3. **Decide or defer, now:**
   - **Decide** — the product owner picks. Record the decision.
   - **Defer → developer meeting** — the item needs engineering input (feasibility, architecture, effort, security, provider constraints). Mark it `Open — needs developer meeting`, capture the specific question for engineering, and add it to the `Developer Meeting Agenda`. Do **not** force a product decision.
4. **Record immediately** in the decision record before moving on.

Ask one point at a time. Do not batch all gaps into a single prompt — the value is the focused decision per point.

### 3–5. Apply agreed changes

Use [Decision mapping and changelog](references/reconciliation.md) for each approved decision. Map affected layers before editing, reconcile PRDs, concept and mockups, then update the handoff-facing changelog. Keep deferred items open. Never edit a generated package.

### 6. Review With The User

Show a concise summary:

- Which gaps were decided and how.
- Which were deferred to the developer meeting (and the agenda that resulted).
- Which artifact layers changed; which mockups were already correct or intentionally left to the binding design step.
- Anything still ambiguous.

Confirm before finalizing. Update each decided entry's status to `Decided and applied`; keep deferred entries `Open` so the next round can close them.

### 7. Handoff

- If items were deferred: the `Developer Meeting Agenda` in the decision record is the ready-to-use agenda. After the meeting, re-run this skill for the remaining items.
- If a standalone deliverable is needed: recommend `beerfac_handoff-package` (2b); it creates a new dated run, picks up `review-changelog.md`, and includes any `*-review-decisions.md` files as an audit appendix. Do not update prior handoff runs in place.
- Otherwise the updated PRDs are ready to go back into the review cycle / Linear.

## Completion Checklist

- [ ] Canonical scope/decisions source read before interpreting gaps
- [ ] Decision record created before any binding edit
- [ ] Every gap walked point by point: explained, framed, and decided or deferred
- [ ] Deferred items captured on the `Developer Meeting Agenda`, not force-decided
- [ ] Each decided item mapped across PRD / concept / mockup layers, including unchanged PRDs affected by shared-rule changes
- [ ] PRD edits applied; contradicting canonical lines aligned in the same pass
- [ ] Mockup changes limited to real contradictions; logged in `iteration-log.md`
- [ ] Deferred gaps written as `## Open Questions` items in the affected PRD; answered ones closed with a `ref`
- [ ] `review-changelog.md` updated for this round (handoff-facing)
- [ ] No existing `2b_handoff/` package run edited
- [ ] User reviewed the summary and approved
- [ ] Decided items marked applied; deferred items left open for the next round

## Git Commit Format

```text
docs(PROJ-<X>): Reconcile <review> feedback into PRDs and mockups for <theme>
```

Git is optional on the discovery track. If the workspace is not a git repository, skip the commit; the decision record, updated PRDs, and changelog are the durable artifacts.
