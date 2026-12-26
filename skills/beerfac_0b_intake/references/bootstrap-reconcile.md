# Intake reconciliation

Use this loop in step 3 for both initial intake and drift audits.

1. **Present the evidence.** Walk the numbered queue once by topic. Include every gap, assumption, inconsistency and any extracted claim the developer challenges. Show enough evidence to decide each point.
2. **Record the ruling.** Append to `<intake>/decisions.md` using the entry fields from `@SKILLS_HOME@/beerfac_4-dev/templates/decisions.md.tmpl`. Use checkpoint `Bootstrap` and unique IDs `D-BOOTSTRAP-<NN>`. Keep previous rounds intact. Record the point, one outcome (`adopt`, `change`, `reject` or `defer`), detail, rationale and pending cascade. For a deferral name the owner and follow-up. If the queue is empty, ask the developer to review the proposed baseline and record the actual response.
3. **Apply the decision.** The apply role updates only affected drafts. Remove confirmed assumptions, rewrite corrected claims and omit rejected additions. Leave deferred proposals out of the sealed rules. Capture accepted intent in the relevant product, architecture or guidelines draft.
4. **Track conflicting conventions.** Record the developer's preferred rule and document remaining exceptions under `## Known Debt` in the review checklist. Leave application behavior unchanged.
5. **Complete the log.** Replace the pending cascade with the affected draft paths or `none`. Resolve any unanswered questions before sealing. Intake has no project state transition or plan validation.
