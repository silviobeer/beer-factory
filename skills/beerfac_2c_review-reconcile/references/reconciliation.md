# Decision mapping and changelog

## Map each decision

For every decided item, identify which layers must change, and note it in the record as a small table:

| Layer | Change |
|---|---|
| PRD | exact user story / line and the new wording |
| Concept | scope/behavior update, or "n/a" |
| Mockup | the screen + wording/mechanism, or "n/a" / "already correct" |

When an approved decision changes a shared rule, check every affected PRD, including unchanged files, for assumptions based on the old rule. Check shared states, roles and terms plus preconditions and outcomes at cross-PRD transitions. Record affected requirement IDs and required edits in this decision record; one shared issue keeps one identity with multiple references. Record a short reason for material suspected impacts that do not apply. Route sibling-PROJ impacts to their owners as dependencies rather than editing their scope. If this exposes a new product choice, return it to the decision step before editing.

## Apply agreed changes

Apply only **decided** items (deferred ones change nothing yet, apart from their `Open Questions` item below):

- **PRDs are binding** — make the agreed edits precisely; align any contradicting lines (rules, open-decisions registers) in the same pass.
- **Concept** — if one exists, reconcile scope/behavior changes (do not invent a concept if none exists; note that the future concept should carry the decision).
- **Mockups are wireframe / workflow references, not the binding design.** Change a mockup only where it now *contradicts* the decided PRD. Do not invent screens or fake elements to "demonstrate" a rule; prefer encoding the mechanism plus a documented note. Log every mockup change in `1d_prototypes/iteration-log.md` (one entry per review round), classified scope / behavior / presentation-only. Keep screen references and flow descriptions current; refresh affected source screenshots when an external component handoff is maintained. Use the runtime and isolation rules from `beerfac_prototyping` when reviewing changed component screens.

For each `Affects concept: yes` iteration, record the corresponding iteration number and agreed outcome in the concept’s `## Concept Sync Log` so later checks can trace the change.

## Track open questions

In the affected PRD’s `## Open Questions`, add a question for each deferred gap. Reuse an existing question when possible. Close answered items in the source that holds them, including the concept, layout decision or implementation handoff.

```markdown
- [ ] Q-<X>-<nn> · ask: developer · <question>
- [x] Q-<X>-<nn> · ask: developer · <question> · answered: YYYY-MM-DD · ref: <decision-path#anchor>
```

- Number from `01` using at least two digits. Continue after the highest number across the entire project. Never delete or reassign IDs.
- Use a middle dot (U+00B7) with one space on each side. Choose `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security` or `ops`. Optionally insert `via: research`, `via: prototype`, `via: grill` or `via: task` between role and question.
- Preserve the original text on closure. Reference a path with anchor, question ID, HTTPS URL or `withdrawn`. Use `None.` only for an empty block.

## Update the reviewer changelog

So external teams (UI/UX expert, developers) can trace what changed since the version they reviewed, maintain a running, audience-facing changelog:

`<projects>/PROJ-<X>-<theme>/2_PRDs/review-changelog.md`

Append one section per review. On resume update the existing section for that round.

```markdown
## Review round <NN> — <date> (<short label>)
Source: <who reviewed / review title>
- <PRD/area>: <what changed> — <one-line why> (decision <Qn>)
- <mockup/screen>: <what changed> (presentation-only | behavior)
Deferred to developer meeting: <Qn list, or none>
```

This is distinct from the internal decision record: the changelog is the short, reader-facing "what changed and why" that flows into the handoff. `beerfac_handoff-package` (2b) folds it into the standalone deliverable as the primary review-delta artifact. The per-round `*-review-decisions.md` files may also be copied into the handoff as an audit appendix, but readers should not need them to understand current scope, decisions, or blockers.

Do not write this changelog into `2b_handoff/`, and do not patch any existing packaged `07-review-changelog.md`. Maintain only `2_PRDs/review-changelog.md`; `beerfac_handoff-package` copies it into the next generated package run.
