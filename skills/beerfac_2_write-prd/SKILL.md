---
name: beerfac_write-prd
description: "Turn an approved concept and applicable UI contracts into reviewed PRDs with testable stories for architecture or external handoff."
---

# Write requirements

Turn one approved product concept into English PRDs under `<projects>/PROJ-<X>-<theme>/2_PRDs/`. Validate the set and route review according to step 4. Discuss decisions in the user's language. Preserve identifiers, paths, verbatim evidence and intended product localization.

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Resolve `<projects>` with `factory projects` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo). Confirm the existing project with `factory projects list`. Ask if ambiguous. Paths below are relative to its folder unless stated otherwise.

## 1. Check ownership and approval

Read `1_concept/PROJ-<X>-concept.md`. A seed, prototype or conversation alone cannot authorize a PRD. Run `factory check concept <concept-file> --profile proj --json`. Stop on errors and report the missing evidence and owner.

| Evidence | Action |
|---|---|
| `Technical work: yes` in Scope | Send creation and revisions to `beerfac_tech-concept` for joint review. |
| `meta.compactTrack` is true | Skip Step 2. Return revisions to `beerfac_concept`, which owns the combined artifacts. |
| Missing concept, `meta.status` other than `approved` or missing `meta.deliveryTrack` | Return to `beerfac_concept` for an approved direction and delivery track. |
| Returned external review feedback | Use `beerfac_review-reconcile` to resolve it before revising the set. |

Inspect existing PRDs and run `factory state get <X> <theme> '{phase,status,depends_on}'`. Confirm whether to resume a draft, revise existing requirements or add the next PRD. Preserve stable IDs. At `CP1:approved` or later, require explicit revision authorization before editing and renewed review and approval afterward.

Before CP1 approval, return non-English canonical acceptance criteria to the PRD owner for English revision. Preserve sealed criteria verbatim; a newer language policy alone must not reopen approval.

## 2. Verify the inputs

Read the approved concept and the product baseline (`docs/PRODUCT.md` in the code repository or the configured system docs). For discovery without a baseline, confirm purpose and audience from the concept. Exclude the direction log and `_dropped/` from requirements.

For UI work, check the following before writing. Backend/API-only work skips the UI checks.

1. Require `1d_prototypes/implementation-handoff.md` and the mockups it names. If missing, return to `beerfac_wireframing` for missing layout decisions or `beerfac_prototyping` to finish the screens and select one direction.
2. Inspect `1d_prototypes/iteration-log.md`. If missing, compare the screens and handoff directly to the concept. Route unresolved divergence, remaining concept candidates after selection or any `Affects concept: yes` entry absent from the concept's `Concept Sync Log` to `beerfac_concept-sync`.
3. Read any `1b_visual-companion/layout-decision.md` and local or shared `1c_design/design-language.md`. Trace screens, flows, states, reuse, component candidates, tokens and tolerances. Separate required interactions from demo-only behavior.

## 3. Set scope and write stories

Check overlap with existing PRDs. Record sibling contracts and preconditions without absorbing sibling scope. List enabling work with affected stories, evidence and owner. Ask one focused question at a time about unresolved rules. Return changes in product direction to `beerfac_concept`.

Follow the [PRD template](references/prd-template.md) for splitting, numbering, questions and exact syntax. Give **each** story Positive and Negative ACs. Specify who can act on which data, observable failures and what must remain private or unchanged. Cover empty data, quotas, retries, security and performance where relevant. Leave technical design to architecture.

Use `meta.deliveryTrack` to select the UI notes and destination.

| Track | UI Implementation Notes | Next step |
|---|---|---|
| Full pipeline (in-repo build) | Screen references and a pointer to the handoff | Architecture |
| Discovery (Linear handoff) | Mockup references only. Never invent repository paths or component locations. | Deliver approved files for Linear and stop. Skip architecture. |

## 4. Validate and route review

Run `factory check prds <projects>/PROJ-<X>-<theme>/2_PRDs --strict` on the final set and after corrections. Resolve failed checks, open decisions and Critical/High findings before handoff.

- For settled in-repo work within the approved concept, commit the validated set and identify it as awaiting combined review at architecture. No additional PRD approval is needed.
- For discovery, external packages, changed scope, trust boundaries, migration or unresolved contract risk, follow the [requirements review](references/requirements-review.md) immediately. Require product approval for changes in behavior or scope and for external handoff. Never infer approval for changed sealed inputs.

## 5. Hand off

Commit only validated project artifacts covered by the applicable approvals with `git -C <projects>` where Git is available. Report paths, review evidence and dependencies. Give the applicable prompt with real values for a **new user-started session**. Never start another producing skill or use `/compact` for handoff.

**Full pipeline**

> Use beerfac_architecture for PROJ-<X>-<theme> in <workspace>. Read <concept path>, <PRD directory> and <applicable UI contracts>. Verify <dependency evidence>. Blockers are <list or none>.

**External package requested on either track** — keep the delivery track unchanged. A package does not replace architecture for in-repo work.

> Use beerfac_handoff-package for PROJ-<X>-<theme> in <workspace>. Package <approved artifact paths> for <audience> on <delivery track>. Include <applicable UI contracts>. Blockers are <list or none>.
