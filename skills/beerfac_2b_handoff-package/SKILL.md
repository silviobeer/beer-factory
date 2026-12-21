---
name: beerfac_handoff-package
description: "Package reviewed discovery artifacts for external readers in a self-contained dated folder and ZIP, including changes since the prior handoff."
---

# Handoff Package — Standalone External Deliverable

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

Assemble everything decided during discovery — concept, mockups, iterations, PRDs — into one **standalone, self-contained package** that external readers can consume without access to the rest of the repository. The package serves two downstream audiences: an external **UI/UX expert** (e.g. a Figma design assignment) and **developers** (e.g. work imported into Linear).

This is the terminal step of the product discovery track. It can also produce a requested external review package during the full pipeline without changing that delivery track or skipping subsequent steps. It does not invent product decisions; it curates, deduplicates, and reframes existing artifacts so an outside reader can act on them.

## When To Use

- Approved PRDs exist (`beerfac_write-prd` is done), on either delivery track.
- The work will be handed to people outside this repo: a UI/UX designer, an external dev team, or a Linear board.
- A single distributable folder/ZIP is needed, not scattered `<projects>/` files.

## When To Skip

- The team continues into the full in-repo build (Steps 3 and 4) and needs no external package — the in-repo artifacts already suffice.

## Design Principles

- **Standalone:** every link inside the package is relative and resolves within the package. No reader needs the surrounding repo. The package must survive being zipped and emailed.
- **Single source of truth:** cross-cutting facts (vocabulary, invariant rules, scope matrix, decisions) live in exactly one file. Every other file references that file instead of restating it. Duplication is the enemy — it drifts.
- **Delta first, full state second:** repeat recipients need to know what changed since the last handoff before they read the full package. Put the curated delta first, then include the complete current source of truth and audit trail behind it.
- **Explicit conflict order:** state which artifact wins when two disagree. Binding behavior lives in the PRDs; mockups are reference only.
- **Open questions stay actionable:** unresolved product questions are not buried in prose. They live in the decisions register with an owner, impact, and next decision point so downstream teams know what is blocked, what can proceed, and who decides.
- **Role-split:** the UI/UX expert and the developer read different files. Don't force one audience through the other's detail.
- **Red lines vs. latitude:** be explicit about what an external expert may change and what must not drift.
- **Curate, don't restate the whole history:** an outside reader needs enough to act, not the full internal trail.

## Input

Read these inputs (the same PROJ locations on both delivery tracks):

1. Reconciled concept: `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md` — sections `Problem And Goal`, `Primary Users And Scenarios`, `Scope`, `Key Behaviors And Flows`, `Data, Permissions, And Constraints`, `Decomposition Context`, `Concept Sync Log`, `Handoff Readiness`
2. PRDs: `<projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-*.md`
3. Review changelog (if present): `<projects>/PROJ-<X>-<theme>/2_PRDs/review-changelog.md`
4. Review decision records (if present): `<projects>/PROJ-<X>-<theme>/2_PRDs/*-review-decisions.md`
5. Mockups + sitemap + UI handoff: read `<projects>/PROJ-<X>-<theme>/1d_prototypes/implementation-handoff.md` for execution mode and screen/source references, plus `sitemap.html`. For component mode, also read the mapped screenshots and flow descriptions.
6. Iteration log: `<projects>/PROJ-<X>-<theme>/1d_prototypes/iteration-log.md`
7. Optional design language: `<projects>/PROJ-<X>-<theme>/1c_design/design-language.md`
8. Optional Wireframing decision: `<projects>/PROJ-<X>-<theme>/1b_visual-companion/layout-decision.md`
9. Optional brownfield as-is reference: `<projects>/PROJ-<X>-<theme>/0_context/existing-state.md` and `0_context/references/`
10. Previous handoff run, if any: only its `handoff-manifest.md` (for the delta), not the run folder: `<projects>/PROJ-<X>-<theme>/2b_handoff/YYYY-MM-DD-handoff*/handoff-manifest.md`

Do not read or package `1_concept/PROJ-<X>-direction-log.md` or anything under `_dropped/`; the package carries only the selected direction.

Check the iteration log against the concept before packaging. If scope/behavior iterations remain unreconciled, run `beerfac_concept-sync` (1e) first. If there were no concept-affecting iterations, an approved concept and approved PRDs suffice; a missing `Handoff Readiness` section alone does not require beerfac_concept-sync or block packaging. Record the basis for readiness in the package manifest without changing the delivery track.

## Workflow

### 1. Confirm Audiences And Scope

Ask the user which audiences the package targets:

- **UI/UX expert** (e.g. Figma assignment) — include the UI handoff and the assignment brief.
- **Developers** — include the developer handoff.
- **Both** (default for greenfield discovery where a designer refines visuals and developers build).

Confirm the delivery phasing if the concept defines phases, and whether the design assignment is the full target product or only the first phase.

Ask explicitly: **"Should the interactive prototype also be included in the handoff?"** Reuse an explicit answer already given for this run; otherwise wait for the answer before finalizing the package. Explain the available format: standalone HTML or, for component prototypes, an existing runnable bundle with start instructions. Screenshots and flow descriptions are static references, not an included interactive prototype. If the user wants a component prototype included but no runnable bundle is available, ask for its location or agree on preparing it separately; do not silently substitute static references. Record the inclusion decision and actual format in the manifest and README.

### 2. Detect Previous Handoff And Create The Run Folder

Create a new standalone package run under `2b_handoff/` for every invocation. Do not overwrite, patch, or reuse a previous handoff run. Name the run folder with the local date. Before writing it, look for the latest existing run folder matching `YYYY-MM-DD-handoff*`; that is the baseline for the delta section. If no previous run exists, mark this as the first handoff. `beerfac_handoff-package` is the only skill that may create or update files under `2b_handoff/`; all other skills must update source artifacts and then trigger a new package run when needed.

```text
<projects>/PROJ-<X>-<theme>/2b_handoff/
  YYYY-MM-DD-handoff/           # one package run; if it already exists, append -02, -03, etc.
    00-what-changed-since-last-handoff.md
    README.md                   # index, reading order, source-of-truth + conflict rules, deliverables
    handoff-manifest.md         # run metadata, previous-run pointer, included artifacts, known open items
    01-product-brief.md         # product framing: summary, promise, scope boundaries, user groups
    02-scope-and-decisions.md   # SINGLE SOURCE OF TRUTH: vocabulary, invariant rules, scope matrix, decisions register, phases
    03-requirements/            # the PRDs, copied in, one file per PRD
    04-ui-handoff.md            # UI/UX expert: personas, screen families, workflow contracts, red lines vs latitude, mockup caveats
    05-developer-handoff.md     # developers: functional domain rules, server-enforced invariants, explicit out-of-scope
    06-mockups/                 # offline mockup references, design-language, sitemap, implementation-handoff, iteration-log
    07-review-changelog.md      # what changed across review rounds (only when beerfac_review-reconcile has run)
    08-review-decisions/        # internal/audit appendix: copied *-review-decisions.md files, if present
```

Use the local current date for `YYYY-MM-DD`. If `YYYY-MM-DD-handoff/` already exists, create the next unused suffix (`YYYY-MM-DD-handoff-02/`, then `-03/`, etc.) so each handoff run remains independently reviewable and shareable.

Copy the mode-appropriate visual references described below, design language, sitemap, implementation handoff, and iteration log into the run folder's `06-mockups/` so the package is self-contained. Rewrite any links to use package-relative paths within that run folder. If `2_PRDs/review-changelog.md` exists (a `beerfac_review-reconcile` round ran), copy it in as `07-review-changelog.md` so downstream readers see what changed since the version they reviewed. If any `2_PRDs/*-review-decisions.md` files exist, copy them into `08-review-decisions/` as an audit appendix; do not put them in the primary reading path. Omit `04-ui-handoff.md` if UI experts are not an audience; omit `05-developer-handoff.md` if developers are not.

**Component mockups:** The original interactive preview requires the project runtime; include a supplied runnable bundle only when requested in Step 1. Always package the current approved screen/state screenshots and the implementation handoff’s `Flow Descriptions` as offline references. Apart from a supplied runnable bundle, do not copy component source files, fixtures, or the application into the package, install dependencies, or rebuild the UI as HTML. If captures or flow coverage are missing/stale, have `beerfac_prototyping` refresh those source artifacts before completing the package. Only this skill writes the dated package run.

In the packaged sitemap and handoff, replace required localhost/repository links with relative links to the captured screens and flow descriptions. Keep original source paths, start instructions, and preview URLs only as clearly labeled provenance text requiring the original project, not as package navigation. Preserve screen/state mapping and explicitly label the exported references as static. When prototype inclusion is requested, copy HTML-mode mockups as standalone interactive files. When declined, use static screen/state captures and flow descriptions instead; have `beerfac_prototyping` supply missing captures before completing the package. Verify each packaged screen reference is usable offline.

### 3–9. Assemble the deliverables

Follow [Package contents and templates](references/contents.md) in order. Compare the previous snapshot, capture prototype provenance and write the delta, manifest, index, brief and canonical scope. Build the UI and developer handoffs from those decisions. Keep every prior run immutable.

### 10. Self-Contained Check

Verify the package stands alone:

- No link points outside the dated run folder.
- `00-what-changed-since-last-handoff.md` exists and clearly states previous handoff baseline or first-handoff status.
- `handoff-manifest.md` exists and records run metadata, previous handoff, included artifacts, and open items.
- Every required visual reference resolves within `06-mockups/`: interactive HTML files when inclusion is requested in standalone mode, or current screenshots and flow descriptions otherwise; include the supplied component bundle when requested. No required navigation depends on localhost or the source repository.
- `07-review-changelog.md` is included when `2_PRDs/review-changelog.md` exists.
- `08-review-decisions/` is included when any `2_PRDs/*-review-decisions.md` files exist, and the `README.md` labels it as audit appendix.
- Cross-cutting facts appear once (in `02`) and are referenced elsewhere, not duplicated.
- Every open decision has an owner, impact, and next decision point.
- Conflict order and source of truth are stated in `README.md`.
- Audience-only files are present/omitted per the chosen audiences.

### 11. Review And Package

Present the package tree and the `README.md` to the user. On approval, offer to zip it:

```bash
cd <projects>/PROJ-<X>-<theme>/2b_handoff
RUN_FOLDER=YYYY-MM-DD-handoff
zip -r "$RUN_FOLDER.zip" "$RUN_FOLDER"
```

Ask the user to spot-check that an outside reader could act on it without further context.

## Completion Checklist

- [ ] Audiences confirmed (UI expert / developers / both)
- [ ] Prototype inclusion explicitly answered; decision and actual format recorded in manifest and README, with any requested runnable prototype included
- [ ] New dated run folder created under `2b_handoff/` without overwriting prior runs
- [ ] Previous handoff detected, or first-handoff status recorded
- [ ] `00-what-changed-since-last-handoff.md` written as curated delta
- [ ] `handoff-manifest.md` written for this run
- [ ] `README.md` states reading order, source of truth, and conflict rules
- [ ] `01-product-brief.md` frames the product without prototype bias
- [ ] `02-scope-and-decisions.md` holds vocabulary, invariants, scope matrix, and decisions register — referenced, not duplicated, elsewhere
- [ ] Every open question has owner, downstream impact, and next decision point
- [ ] PRDs copied into `03-requirements/`
- [ ] `04-ui-handoff.md` present when UI experts are an audience, with red lines vs. latitude
- [ ] `05-developer-handoff.md` present when developers are an audience, with explicit out-of-scope
- [ ] Mode-appropriate references copied into `06-mockups/`: standalone HTML screens when requested, or current screen/state screenshots and the handoff’s Flow Descriptions; include the supplied component bundle when requested; include design language, sitemap, implementation handoff, and iteration log
- [ ] Review changelog copied to `07-review-changelog.md` when present
- [ ] Review decision records copied to `08-review-decisions/` when present and summarized into `02`
- [ ] Self-contained check passed (no external links)
- [ ] User reviewed; ZIP offered

## Git Commit Format

```text
docs(PROJ-<X>): Assemble standalone handoff package for <theme>
```

Git is optional on the discovery track. If the workspace is not a git repository, skip the commit; the dated run folder under `2b_handoff/` (and its ZIP) is the durable, distributable artifact.
