---
name: beerfac_clarification
description: "Run a live stakeholder interview and capture a confirmed problem brief before concept work."
---

# Clarify a stakeholder’s problem

Use this optional live interview when the product manager needs a standalone account of the problem for later concept work. Save the stakeholder brief under `<projects>/_clarification/`. One brief can inform several projects.

**Projects folder.** Run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` to resolve `<projects>` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo). Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`.

**Boundary.** Leave project allocation, splitting, scope, solutions, UI and technology to `beerfac_concept`. Keep success measures in business terms. If someone suggests a solution, ask what need it serves and record the idea as a suggestion under Open Questions.

## 1. Prepare

Check `docs/PRODUCT.md` if present, run `factory projects list` and read any prior brief and reconciled interview answers. Surface contradictions during the interview. If the stakeholder is unavailable or replies still need reconciliation, use the asynchronous handoff below.

## 2. Interview one question at a time

Speak the stakeholder’s language and avoid internal process terms. Reuse settled answers. For a vague decision the owner can make now, offer concrete alternatives. For missing information, record an open question and continue.

1. **Seed and ownership.** What prompted the request? Identify the problem owner, who decides trade-offs and who can stand in.
2. **Concrete example.** Ask “What happened the last time?” Follow the trigger, people involved, steps, handoffs, difficulty and actual outcome.
3. **Job to be done.** Capture each recurring goal in the stakeholder’s words. Use “When <situation>, <who> wants <goal>, so that <benefit>.”
4. **Current pain.** Preserve the stakeholder’s wording. Confirm frequency, cost and impact with the owner. Record any preference for immediate relief or a thorough solution.
5. **Success factors.** Ask what result should change (outcome), who must use it, how much and by when (adoption), and what must stay intact (guardrail). Collect a baseline and target for each or mark unknowns.
6. **Non-goals and constraints.** Identify excluded outcomes, deadlines, budgets, regulations, policies and dependencies on other teams or systems.
7. **Open questions.** Agree on an owner, due date and whether each unresolved point blocks concept work.

## 3. Confirm the account

Use the [stakeholder brief template](references/stakeholder-brief.md) to organize the answers. Propose at least one business use case grounded in an actual example. Describe today’s workflow and the desired result. Combine examples only for the same workflow. Ask about missing steps or record them as open questions.

Ask “Does this describe your use case correctly?” Incorporate corrections, then read back each section for confirmation, including any later changes. Even reconciled replies require this review. Keep the status `draft` until the stakeholder explicitly confirms every section. Then record `confirmed with <owner>, <YYYY-MM-DD>`. Confirmation alone does not resolve blockers.

## 4. Save the revision

Agree on a kebab-case slug with the product manager. Write `<projects>/_clarification/<slug>-stakeholder_brief.md`. If it exists, preserve all prior versions and use the next unused revision suffix (`-r2.md`, `-r3.md`, …). In a Git checkout, commit only that file from `<projects>` with `docs(clarification): add <slug> stakeholder brief`. Otherwise report its saved path.

## 5. Hand off and stop

Give one copyable prompt for a new user-started session. Substitute the actual workspace, latest revision path, available evidence and outstanding questions. Never start the next skill here.

- **Stakeholder unavailable or replies pending reconciliation.** Include any existing brief and interview paths. If there is no brief yet, supply the request instead. `Run beerfac_stakeholder-questions in <workspace> with <request or brief> and <available replies> for <open decisions>. Return the reconciled evidence to beerfac_clarification for read-back.`
- **Draft or unresolved blocker.** List missing confirmations and every blocking question with its owner and due date. `Run beerfac_clarification in <workspace> using <brief path> and <evidence> to resolve <blockers> and confirm the revised brief.`
- **Confirmed and no blocking questions.** `Run beerfac_concept in <workspace> using <brief path>. Reuse confirmed facts and examples, carry forward <non-blocking questions> and leave the brief unchanged.`
