---
name: beerfac_tech-concept
description: "Scope behavior-preserving refactors, migrations, optimization or enabling debt. Produce a reviewed standard concept and PRDs for architecture."
---

# Technical concept

Use this path when product behavior is settled. Own the problem, protected outcomes and evidence. Leave implementation choices to architecture and concrete defect repair to `beerfac_bugfixing`.

**Projects folder.** Set `F=@SKILLS_HOME@/beerfac_factory/scripts/factory`. Use the folder printed by `bash "$F" projects` as `<projects>` (configured `FACTORY_PROJECTS_DIR`, otherwise local `specs/`). Work only inside the chosen `<projects>/PROJ-<X>-<theme>/` and inspect code read-only. Write English artifacts and retain identifiers, quotations and product localization.

## 1. Establish scope

Read the request, promoted debt finding or `0_context/seed.md`. Verify the problem in code, quantify frequency and cost where possible, and compare a minimal fix with a broader remedy. Confirm direction and what must remain unchanged. For a prerequisite, retain the parent's required contract and acceptance evidence.

Stop whenever a change would alter a calculation, workflow, entitlement, UX, data meaning or external contract. Narrow the scope explicitly or give a new-session prompt for `beerfac_concept` with the evidence and exact open decision. Never label unresolved policy as preserved.

## 2. Verify the baseline

Trace producers, consumers, storage, failure paths and affected tests. For every invariant record its source, present behavior and before/after check. Specify missing characterization tests and verify both sides of changed internal interfaces. Block if critical evidence is inaccessible.

Use `bash "$F" projects list` to identify existing work. Confirm the full ID. Preserve existing artifacts, check dependencies and refuse to overwrite approved work without explicit revision and fresh review. For new work use the number from `bash "$F" projects next` and create the record with `bash "$F" state init <X> <theme> concept`.

## 3. Draft both artifacts

Use `@SKILLS_HOME@/beerfac_1_concept/references/concept-template.md` for `1_concept/PROJ-<X>-concept.md`. Mark the status Draft until approval. Select the full pipeline, name architecture as the next step, and include these exact scope lines only after verifying the invariants.

```text
Technical work: yes
Behavior preserved: yes
```

Use `@SKILLS_HOME@/beerfac_2_write-prd/references/prd-template.md` for `2_PRDs/PROJ-<X>-PRD-<Y>-<slug>.md`. Each story owns Positive and Negative ACs proving the technical outcome and preserved behavior. Specify failure conditions, unchanged state and relevant thresholds. Name prerequisites, evidence and owners. Return new product decisions to discovery.

## 4. Validate and approve

Substitute the actual ID, paths and writer. Run both checks and independent reviews in this session. Supply existing baseline evidence files.

```bash
P="<projects>/PROJ-<X>-<theme>"
C="$P/1_concept/PROJ-<X>-concept.md"
bash "$F" check concept "$C" --profile proj --strict-template
bash "$F" check prds "$P/2_PRDs" --strict
bash "$F" review concept <X> <theme> --artifacts "$C" --ground-truth <baseline files> \
<!-- only:claude,codex -->
  --author-provider <current-writer> --round 1
<!-- /only -->
<!-- only:antigravity -->
  --author-provider antigravity --author-model "<session-model>" --round 1
<!-- /only -->
```

Apply `beerfac_cross-review` to reconcile and repeat while findings remain through round 3. Use `factory findings` for findings. Follow `@SKILLS_HOME@/beerfac_2_write-prd/references/requirements-review.md` for requirements review against the concept. Repeat affected checks and reviews after edits. Missing independent evidence, unresolved Critical/High findings, blocking decisions or drift stop handoff. Obtain joint user approval, mark the concept `Approved concept`, rerun checks and commit only the project artifacts in the projects folder.

## 5. Hand off

Stop after giving the filled-in prompt for a new user-started session.

> Use beerfac_architecture for PROJ-<X>-<theme> in <workspace>. Read <concept path>, <PRD directory> and <baseline evidence>. Preserve <invariants> and verify <prerequisites>. Blockers are <list or none>.
