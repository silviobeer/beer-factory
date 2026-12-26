---
name: beerfac_handoff-package
description: "Export approved PRDs and discovery evidence for external readers in a dated folder with a change summary and optional ZIP."
---

# Package an external handoff

Use this after PRD approval when designers or developers need a complete package outside the repository. Deliver a new snapshot under `2b_handoff/`. This can finish discovery or support external review during an in-repo build. Preserve the delivery track. Skip packaging when the team needs only the in-repo artifacts.

**Projects folder.** Run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` to resolve `<projects>` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo). Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Confirm the existing project if ambiguous. Source paths are relative to `<projects>/PROJ-<X>-<theme>/`.

**Boundary.** Only this skill writes dated runs. Never modify previous runs, source artifacts or product decisions. Write new material in English. Preserve identifiers, paths, verbatim evidence and product localization. Before CP1 approval, return non-English canonical acceptance criteria to the owning skill for approved revision. Preserve sealed criteria verbatim; a newer language policy alone must not reopen approval. Any change requires explicit authorization and review by the owner.

## 1. Verify the source and agree on the export

1. Read `1_concept/PROJ-<X>-concept.md` for the approved direction, goals, users, scope, behaviors, constraints, dependencies and delivery track. Check the complete reviewed and approved `2_PRDs/PROJ-<X>-PRD-*.md` set. Exclude `*-review-decisions.md` from requirements. Run `factory check prds <project-folder>/2_PRDs` using the actual path. A passing check alone does not prove approval.
2. Read available review decisions, `2_PRDs/review-changelog.md`, `0_context/existing-state.md` and supporting `0_context/references/`. Do not read or export the direction log or `_dropped/`.
3. For UI work, inspect `1b_visual-companion/layout-decision.md` and the local or shared `1c_design/design-language.md` with any project-specific `design-delta.md`. Read `1d_prototypes/implementation-handoff.md`, `sitemap.html` and the selected screen sources. Compare `1d_prototypes/iteration-log.md` (for older projects, check the selected candidate folder if the root log is missing) with the concept's `Concept Sync Log`. A missing legacy `Handoff Readiness` section alone does not require sync.
4. Stop on missing approval, failed checks, competing directions, unreconciled scope changes or contradictions. Name the evidence and owner. Route missing UI evidence to `beerfac_prototyping`, pending concept updates to `beerfac_concept-sync`, incomplete requirements to `beerfac_write-prd` and conflicting review decisions to `beerfac_review-reconcile`. Use the new-session handoff below.
5. Confirm the audience (UI/UX expert, developers or both), phases and design assignment scope. For UI work ask **“Should the interactive prototype also be included in the handoff?”** Reuse an explicit answer for this run or wait for one. Explain the available formats and verify the requested material before creating a run.

| Prototype | Always include | If interactive export is requested |
|---|---|---|
| Standalone HTML | Sitemap, handoff, iteration log and any design language | Include offline interactive HTML and assets. If declined, supply static screen/state captures and flow descriptions instead. |
| Component | The same supporting documents plus approved screen/state captures and Flow Descriptions | Add a supplied runnable bundle with prerequisites, start instructions and simulated behavior. |

If the bundle is missing, request its location or agree on separate preparation and stop until resolved. Never substitute screenshots for requested interaction, install dependencies, copy the application or rebuild it as HTML. For non-UI projects omit visual materials and mark the prototype decision inapplicable.

## 2. Reserve a fresh run

Under `2b_handoff/`, identify the latest earlier run by date and numeric suffix. Read only its `handoff-manifest.md` for the comparison. If unavailable, record the limitation. Distinguish this from a first handoff.

Create `YYYY-MM-DD-handoff/` using the local date. On collision with a directory or ZIP use the next unused suffix (`-02`, `-03`, …). Keep the exact name for approval and archiving.

## 3. Assemble the snapshot

Use the [package contents and templates](references/contents.md) for the delta, evidence, reader index and audience briefs. Include the complete current baseline even for repeat recipients.

| Output in this run | What to include |
|---|---|
| `00-what-changed-since-last-handoff.md` | Material changes, affected requirements and decisions, or first-handoff status |
| `README.md`, `handoff-manifest.md` | Reading order, source precedence, scope of export, actual prototype format, source revisions, readiness evidence and open items |
| `01-product-brief.md`, `02-scope-and-decisions.md` | Product framing, then canonical vocabulary, invariants, scope matrix, phases and decisions |
| `03-requirements/` | One copy per approved PRD. PRDs govern behavior. Mockups are illustrative. |
| `04-ui-handoff.md`, `05-developer-handoff.md` | Only the selected audiences. Distinguish design latitude from binding constraints and state implementation exclusions. |
| `06-mockups/` | Applicable visual materials from step 1. Preserve mappings between screens, states and flows. |
| `07-review-changelog.md`, `08-review-decisions/` | Copy the changelog and decision files when present. Summarize decisions in `02` and label `08` as an audit appendix. |

Rewrite navigation and asset links in the copies to resolve within this run. Keep original paths and localhost URLs only as labeled provenance text. Point static sitemap entries to captures and flows. Remove references to omitted files from the index.

## 4. Verify and review

- Test links, assets and each required screen offline without access to the source checkout. Check the requested interaction format, audience files and completeness against the source set.
- Check shared rules against `02`. Each open decision needs an owner, downstream impact and next decision point. Report blockers before claiming readiness.
- After finalizing links, record and verify SHA-256 hashes of the payload files in the manifest. Exclude the manifest itself. Mark the run proposed until approved.
- Show the tree and README. Ask the user to spot-check the package from the recipient's perspective. Recheck any edits before approval. Record the approval evidence in the manifest.

## 5. Deliver and stop

Offer a ZIP after approval. If requested, from `2b_handoff/` set `RUN_FOLDER` to the actual run name including its suffix. Stop on an existing archive or failed check.

```bash
test -d "${RUN_FOLDER:?Set the approved run name}" &&
  test ! -e "$RUN_FOLDER.zip" &&
  zip -r "$RUN_FOLDER.zip" "$RUN_FOLDER" &&
  unzip -t "$RUN_FOLDER.zip"
```

Where Git is available, commit only the approved run in the projects checkout with `docs(PROJ-<X>): Assemble standalone handoff package for <theme>`. Report the exact folder, optional ZIP, checks and outstanding decisions. Leave distribution to the user.

Discovery ends here. For an in-repo build resume the agreed pipeline stage, normally `beerfac_architecture` after approved PRDs. For pending work give a copyable prompt for a **new user-started session** with actual values. Never invoke another producing skill or use `/compact` for handoff.

> Run <owning skill> for PROJ-<X>-<theme> in <workspace>. Read <source paths>. Resolve <blocker or next action>. Preserve <delivery track> and all prior handoff snapshots.
