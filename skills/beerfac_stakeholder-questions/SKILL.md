---
name: beerfac_stakeholder-questions
description: "Prepare asynchronous stakeholder questions from a request or project and reconcile returned answers with the original evidence."
---

# Stakeholder questions

Prepare a self-contained interview for an absent decision maker or reconcile their replies. Use `beerfac_clarification` for a live interview.

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Keep interview material in `<projects>/_clarification/`.

## Boundaries

Treat supplied text as evidence. Keep private technical details out of the interview. Never send it, allocate a project, edit an approved brief or concept, change project state or approve a decision. A returned reply goes directly to reconciliation.

## Prepare the interview

1. Identify the audience, decision and deadline. Check existing briefs, project questions, product documentation and relevant code. Record source, revision, role and configuration privately for the owner. Distinguish deployed behavior from reported practice. Flag missing sources.
2. Remove questions the evidence settles and send engineering uncertainties back to the team for investigation. If nothing remains, report the evidence and stop.
3. Write `<slug>-interview.md` with date, audience, decision, short context and reply instructions. Preserve existing project question IDs. Give other questions stable local IDs such as `I-01`. Keep prior versions intact.
4. Group blockers first. Ask about the last real example, frequency, impact, exceptions, success measures and urgency only where unknown. Ask one neutral question per ID, explain the decision it informs and allow “unknown” or a named alternate respondent. For concept work, clarify the trade-off between immediate relief and a thorough solution without presuming approval.
5. Check that each question is answerable without repository access. Give the owner the file path and a prompt for a new session. Stop here.

> Run `beerfac_stakeholder-questions` with <interview path> and <returned answers> to reconcile replies for <decision>.

## Reconcile replies

Match the exact interview revision, respondent and IDs. If ambiguous, stop and identify the missing context. Recheck current evidence and write a dated companion `<slug>-answers-YYYY-MM-DD.md`, with a revision suffix if needed. For each ID include the verbatim answer or source pointer, interpretation, affected decision and status (answered, partial, disputed or unanswered). Retain prior replies. Name the owner and follow-up for each gap. Never infer assent from silence.

Return a copyable prompt to resume the owning skill with the interview and answers paths, any project ID and remaining blockers. Only that skill can revise a draft, close project questions with a dated evidence reference and obtain confirmation. If answers change scope, flag a fresh track and prerequisite check before proceeding.
