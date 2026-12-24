---
name: beerfac_cross-review
description: "Independently review a concept, PRDs, architecture, wave plan, QA evidence or documentation and record actionable findings."
---

# Cross-review

Give the producing skill an independent, read-only assessment. Identify the author and mode, review the current revision against source evidence, and return findings to the owner. Never count self-review as independent. If a required independent reviewer or mandatory provider is unavailable, stop.

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Resolve `<projects>` with `factory projects` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo). Confirm the existing `PROJ-<X>-<theme>/` if ambiguous. Never allocate a project for review.

## 1. Choose the primary mode

| Mode | Artifact | Review focus |
|---|---|---|
| `concept` | `1_concept/PROJ-<X>-concept.md` | product coherence, buildability, boundaries, grounding |
| `requirements` | the complete `2_PRDs/PROJ-<X>-PRD-*.md` set excluding `*-review-decisions.md` | concept and UI traceability, positive and negative ACs for each story, edge behavior, cross-PRD consistency, architecture leakage |
| `architecture` | `3-4_plan/PROJ-<X>-architecture.md` | decisions, feasibility, traceability, risk, baseline changes, module design, quality-lens triage and answers, Release Plan completeness, Summary fidelity |
| `plan` | dev.json, wave plans and gate config | executability, coverage, sequencing, scope |
| `qa` | QA summary/evidence plus implementation diff | evidence integrity, adversarial coverage, finding quality, release decision; `--personas` runs seven isolated discipline reviewers (or the subset named by `--personas <list>`) |
| `docs` | curated documentation | factual truth, staleness, cap-gaming, durable-rule quality, whether each new Trap prevents a likely, costly or hard-to-detect mistake and gives the safer alternative |

For **technical work**, review the standard concept and all PRDs together in `requirements` with `--also-focus concept`. For **compact or settled in-repo work**, include the architecture too and use `architecture` with `--also-focus concept,requirements`. The primary mode owns the findings and review record.

In concept mode use the concept's language. Otherwise write findings and records in English. Flag new non-English prose from Step 2 onward. Preserve identifiers, paths, quoted evidence and intended localization. Keep CP1-sealed acceptance criteria verbatim. A language policy change alone cannot reopen approval. Require explicit authorization and the owning review for changes to sealed criteria.

## 2. Prepare evidence and run one review

Run from the project root using the [commands, provider routing and failure recovery](references/review-commands.md). The reviewer reads the embedded evidence without running commands. Only the dispatcher writes findings and review records. Keep independent review separate from structural checks, runtime verification and user approval.

1. Supply the complete current revision under `--artifacts`, its sources under `--ground-truth` and implementation changes via `--diff-base` when applicable. Stop for missing required evidence. Disclose any paths omitted by `--diff-paths`.
2. Pass the actual `--author-provider` and `--author-model`. Add `--persist` when the gate requires a round in existing project state. If state already records the author, use `--author-key` instead of explicit authorship.
3. Use `--require-provider` when a particular reviewer is mandatory. Start at `--round 1` or resume after the last completed round. Verify the actual reviewer and disclose any degraded fallback. A fallback cannot satisfy a mandatory provider requirement.

## 3. Interpret the result

| Exit | Action |
|---|---|
| `0` | Inspect emitted findings or the persisted round's `findings_added`. Medium and Low findings still require reconciliation. |
| `3` | Block handoff. Check all open Critical and High cross-review findings across the project, including earlier rounds and other stages. |
| `1` or `64` | Stop for infrastructure failure or invalid arguments respectively. Retain the failure evidence and retry the same round after correction. |

In an existing project the dispatcher writes stage findings even without `state.json`. A clean result creates no findings file. Use `factory findings list <X> <theme>` for the aggregate and add `--stage <mode>` for one stage. See the [ledger locations](references/review-commands.md#finding-locations) when tracing a record. For a free-standing review outside a project, report findings only. Never create a folder, ledger or state.

## 4. Reconcile in the producing session

- Return findings to the owner. QA repairs go to the supervisor. Correct the affected sections directly and leave the review history in the ledger. Ask only for unresolved product decisions or required authority.
- Revalidate changes and update finding statuses through `factory findings`. Preserve fixed and deferred records. Recheck the aggregate for blockers even after a clean round.
- Re-review automatically with `--round 2`, then `--round 3` after blocking repairs or material changes. Fix local, low-risk Medium issues in scope where possible. Record other advice without another round. Failed attempts never count as completed rounds.
- After round 3, escalate remaining Critical or High findings and keep handoff blocked. Report or defer remaining Medium and Low findings. Run additional rounds only as requested, continuing the numbering and gates.
- Give the producer the reviewed revision, evidence paths, mode, round, reviewer, scope limitations, outstanding findings and handoff decision. Explain the result in the user's language.
