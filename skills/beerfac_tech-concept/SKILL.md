---
name: beerfac_tech-concept
description: "Explore technical problems or challenge proposals for refactoring, migration, performance, infrastructure, hardening or tests. Turn settled behavior and promoted debt into a reviewed concept and PRDs for architecture."
---

# Technical concept

Use this skill for a technical change with settled product behavior. Produce the standard concept in `1_concept/` and complete requirements in `2_PRDs/` together. End with one approval and a handoff to `beerfac_architecture`.

**Projects folder.** Set `F=@SKILLS_HOME@/beerfac_factory/scripts/factory`. Use `bash "$F" projects` for `<projects>` (configured `FACTORY_PROJECTS_DIR`, otherwise local `specs/`). Work only in the selected `<projects>/PROJ-<X>-<theme>/`. Keep all other repositories and collector runs read-only.

## Boundaries

- Route a reproducible defect to `beerfac_bugfixing`. At any stage, pause if the work changes a calculation, workflow, entitlement, UX, data meaning or external contract. Agree a narrower slice or stop with this filled-in prompt for a new session.
  > Use beerfac_concept in <workspace> for <existing PROJ or new request>. Resolve <product decision>. Preserve <evidence and constraints>.
- Never run a spike, change code, prototype or edit system docs here. Leave design details and implementation mechanics to architecture.
- Write artifacts and commits in English. Preserve localization, identifiers and verbatim evidence. Before CP1 approval resolve non-English canonical ACs through approved revision. Keep sealed criteria verbatim; a newer language policy alone must not reopen approval.

## 1. Identify the work

Run `bash "$F" projects pull` and `bash "$F" projects list`. Resolve synchronization failures or ambiguous IDs before allocation. Read the brief, prerequisite seed or [collector inputs](references/collector-inputs.md) for a promoted opportunity. Check behavior boundaries before creating anything.

For existing work verify the exact project, state, dependencies and drafts. Resume only matching technical work. Preserve the parent's contract and acceptance test in a prerequisite seed. Never overwrite product concepts or unrelated PRDs. Require explicit authorization to revise approved work. Stop on a sealed checkpoint and identify affected approvals and downstream evidence.

## 2. Investigate and challenge

Distinguish an open problem, a preferred direction and a concrete proposal. Ask only about material gaps in impact, urgency or desired outcome. Verify facts in the affected repositories and system docs.

Use separate read-only investigators for independent questions where available. Give each the allowed repositories and require concise evidence with paths, lines and uncertainties. The lead checks decisive claims and owns all writes.

1. Trace the current code path, ownership, existing solutions and likely cause.
2. Follow upstream and downstream dependencies across data, callers, deployments and overlapping projects.
3. Map each protected behavior to a baseline and verification method. Identify missing characterization tests and require proof on both sides of changed interfaces.
4. Check history for disputed intent and authoritative compatibility information for unfamiliar technology. Separate observations from hypotheses. Block on missing essential evidence.

For an open problem compare credible options including keeping the current system. For a preferred direction test assumptions against alternatives. For a concrete proposal check feasibility, reuse and side effects directly. Compare risk, effort, operating cost and reversibility consistently.

Give a fresh read-only challenger the proposed direction and evidence. Ask for counterexamples, simpler options, hidden costs and evidence that would overturn the choice. Verify objections and agree the strategy with the user. Disclose unavailable investigations and cover gaps locally without claiming independent review. If uncertainty remains consequential, propose a separate experiment with a pass condition and record whether the user accepts the risk, changes direction or pauses.

## 3. Draft and verify

Agree scope, exclusions, dependencies, success measures and rollout constraints. For new work confirm an English kebab-case theme, refresh the project list and take the number from `bash "$F" projects next`. Create the project folder without overwriting an existing one and immediately run `bash "$F" state init <X> <theme> concept`. Preserve existing dependencies when recording confirmed additions through `factory state set`.

Follow [technical artifact guidance](references/artifacts.md) to adapt the [concept template](../beerfac_1_concept/references/concept-template.md) and [PRD template](../beerfac_2_write-prd/references/prd-template.md). Run the [combined review](references/review.md) immediately. Resolve findings through [cross-review](../beerfac_cross-review/SKILL.md) in this session.

## 4. Approve and hand off

Present the chosen strategy, challenge, invariants, risks, all stories and ACs, paths and review outcome together. Obtain explicit joint approval. Repeat the gates and review after substantive changes. Missing independent evidence, scope drift, unresolved decisions or blocking findings stop handoff. Preserve drafts and report the owner and next decision.

On approval set the concept to `Approved concept` and all PRDs to `## Status: Approved`. Repeat both structural checks. Commit only the approved project artifacts and associated records in the projects folder. End with this filled-in prompt for a new user-started session. Never auto-start architecture or use `/compact` as the boundary.

> Use beerfac_architecture for PROJ-<X>-<theme> in <workspace>. Read <concept path>, <all PRD paths> and <baseline evidence>. Preserve <invariants> and verify <prerequisites>. Open design questions are <list or none>. Blockers are none.
