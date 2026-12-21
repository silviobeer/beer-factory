---
name: beerfac_tech-concept
description: "Explore technical problems or challenge proposals for refactoring, migration, performance, infrastructure, hardening or tests. Turn settled behavior and promoted debt into a reviewed concept and PRDs for architecture."
---

# Technical concept

Use this skill for a technical change with settled product behavior. Produce the standard concept in `1_concept/` and complete requirements in `2_PRDs/` together. End with one approval and a handoff to `beerfac_architecture`.

**Projects folder.** Set `F=@SKILLS_HOME@/beerfac_factory/scripts/factory`. Use `bash "$F" projects` for `<projects>` (configured `FACTORY_PROJECTS_DIR`, otherwise local `specs/`). Below, `factory` means `bash "$F"`. Write only in the selected `<projects>/PROJ-<X>-<theme>/`. Keep all other repositories and collector runs read-only.

## Boundaries

- Route a reproducible defect to `beerfac_bugfixing`. At any stage, pause if the work changes a calculation, workflow, entitlement, UX, data meaning or external contract. Agree a narrower slice or stop with this filled-in prompt for a new session.
  > Use beerfac_concept in <workspace> for <existing PROJ or new request>. Resolve <product decision>. Preserve <evidence and constraints>.
- Never run a spike, change code, prototype or edit system docs here. Leave design details and implementation mechanics to architecture.
- Write artifacts and commits in English. Preserve localization, identifiers and verbatim evidence. Before CP1 approval resolve non-English canonical ACs through approved revision. Keep sealed criteria verbatim; a newer language policy alone must not reopen approval.

## 1. Identify the work

Run `factory projects pull` and `factory projects list --check`. Report a failed pull and obtain permission before relying on local state. Resolve duplicate numbers, missing state or ambiguous IDs before allocation. Read the brief, prerequisite seed or [collector inputs](references/collector-inputs.md) for a promoted opportunity. Check behavior boundaries before creating anything.

For an existing project run `factory state show <X> <theme>`. Verify the exact ID, lifecycle, dependencies and drafts before proceeding.

| Starting point | Decision |
|---|---|
| Planned prerequisite | Treat the parent’s required contract and acceptance test in `0_context/seed.md` as binding. Surface any conflict to the parent owner. |
| Technical draft or legacy promotion with PRDs only | Reuse the ID. Preserve the seed and reconcile existing requirements with the concept before joint review. |
| Approved artifacts | Obtain explicit revision authority first. Stop at a sealed checkpoint and identify approvals and downstream evidence that require revalidation. |
| Unrelated work, product concept, dropped or shipped project | Leave it intact. Resolve ownership or agree on a separate project. |

## 2. Investigate and challenge

Ask one question at a time about material gaps in impact, urgency or desired outcome. Verify facts in the affected repositories and system docs from `factory config FACTORY_DOCS_DIR` when configured.

Use separate read-only investigators for independent questions where available. Give each the allowed repositories and require concise evidence with paths, lines and uncertainties. The lead checks decisive claims and owns all writes.

1. Trace the current code path, ownership, existing solutions and likely cause.
2. Follow upstream and downstream dependencies across data, callers, deployments and overlapping projects.
3. Map each protected behavior to a baseline and verification method. Identify missing characterization tests and require proof on both sides of changed interfaces.
4. Check history for disputed intent and authoritative compatibility information for unfamiliar technology. Separate observations from hypotheses. Block on missing essential evidence.

Compare risk, effort, operating cost and reversibility against the same outcome.

- **Open problem** — compare credible strategies, including keeping the current system when viable.
- **Preferred direction** — test key assumptions against plausible alternatives.
- **Concrete proposal** — check feasibility, reuse and side effects directly. Reopen alternatives only for material objections.

Give a fresh read-only challenger the proposed direction, constraints and evidence without the author’s advocacy. Ask for counterexamples, simpler options, hidden costs and evidence that would overturn the choice. Verify objections and agree the strategy with the user. Disclose unavailable investigations and cover gaps locally without claiming independent review. If uncertainty remains consequential, propose a separate experiment with a pass condition and record whether the user accepts the risk, changes direction or pauses.

## 3. Draft and verify

Agree on scope, exclusions, dependencies, success measures, rollout and rollback constraints. Resolve blockers before allocation.

1. **New project.** Confirm an English kebab-case theme. Repeat the pull and inventory check, then take the number from `factory projects next`. Create an empty `<projects>/PROJ-<X>-<theme>/` and immediately run `factory state init <X> <theme> concept`. Stop on collision or initialization failure.
2. **Existing project.** For an agreed planned seed run `factory state set <X> <theme> .lifecycle concept`. Never reset state on resume.
3. **Either path.** Record confirmed dependency changes with `factory state set <X> <theme> .depends_on '["PROJ-<N>"]'`. Substitute the full array, retaining existing prerequisites. Create `1_concept/` and `2_PRDs/` as needed.

Follow [technical artifact guidance](references/artifacts.md) to adapt the [concept template](../beerfac_1_concept/references/concept-template.md) and [PRD template](../beerfac_2_write-prd/references/prd-template.md). Run the [combined review](references/review.md) immediately. Resolve findings through [cross-review](../beerfac_cross-review/SKILL.md) in this session.

## 4. Approve and hand off

Present the chosen strategy, challenge, invariants, risks, all stories and ACs, paths and review outcome together. Obtain explicit joint approval. After requested changes update both outputs as needed, repeat the gates and review, and obtain approval again. Missing independent evidence, scope drift, unresolved decisions or blocking findings stop handoff. Preserve drafts and report the owner and next decision.

On approval set the concept to `Approved concept` and all PRDs to `## Status: Approved`. Repeat both structural checks. After both checks pass, commit only approved artifacts and associated records via `git -C <projects>` where Git is available. End with this filled-in prompt for a new user-started session. Never auto-start architecture or use `/compact` as the boundary.

> Use beerfac_architecture for PROJ-<X>-<theme> in <workspace>. Read <concept path>, <all PRD paths> and <baseline evidence>. Preserve <invariants> and verify <prerequisites>. Open design questions are <list or none>. Blockers are none.
