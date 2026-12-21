# Decision mapping and changelog

### 3. Map Each Decision Across The Artifact Layers

For every decided item, identify which layers must change, and note it in the record as a small table:

| Layer | Change |
|---|---|
| PRD | exact user story / line and the new wording |
| Concept | scope/behavior update, or "n/a" |
| Mockup | the screen + wording/mechanism, or "n/a" / "already correct" |

This makes the blast radius explicit before editing and often reveals that a mockup is already correct or that no concept exists yet.

When an approved decision changes a shared rule, check every affected PRD, including unchanged files, for assumptions based on the old rule. Check shared states, roles and terms plus preconditions and outcomes at cross-PRD transitions. Record affected requirement IDs and required edits in this decision record; one shared issue keeps one identity with multiple references. Record a short reason for material suspected impacts that do not apply. Route sibling-PROJ impacts to their owners as dependencies rather than editing their scope. If this exposes a new product choice, return it to the decision step before editing.

### 4. Apply The Edits, Layer By Layer

Apply only **decided** items (deferred ones change nothing yet, apart from their `Open Questions` item below):

- **PRDs are binding** — make the agreed edits precisely; align any contradicting lines (rules, open-decisions registers) in the same pass.
- **Open Questions** — each gap deferred to the developer meeting gets an item in the `## Open Questions` block of the PRD it concerns (`ask: developer` unless another role must answer). Each decided gap whose question the PRD, concept or handoff already carries is closed in place (`[x]`, `answered:`, `ref:` pointing to the decision record entry or the changed PRD section); a new open question from this round is added as a new item. Item format: `- [ ] Q-<X>-<nn> · ask: <role> · <question>`; the separator is the middle dot U+00B7 with one space on each side, `<nn>` has at least two digits from `01`, `<role>` is exactly one of `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security`, `ops`. An optional `· via: <research | prototype | grill | task> ·` field after the role says how the question gets resolved. IDs are unique within the whole PROJ (concept, layout decision, handoff and other PRDs carry questions too: continue after the highest number there), never reused, never deleted; an answered question becomes `- [x] <same line> · answered: YYYY-MM-DD · ref: <path#anchor | Q-<X>-<nn> | https URL | withdrawn>`. Use the single line `None.` for an empty block.
- **Concept** — if one exists, reconcile scope/behavior changes (do not invent a concept if none exists; note that the future concept should carry the decision).
- **Mockups are wireframe / workflow references, not the binding design.** Change a mockup only where it now *contradicts* the decided PRD. Do not invent screens or fake elements to "demonstrate" a rule; prefer encoding the mechanism plus a documented note. Log every mockup change in `1d_prototypes/iteration-log.md` (one entry per review round), classified scope / behavior / presentation-only. Keep screen references and flow descriptions current; refresh affected source screenshots when an external component handoff is maintained. Use the runtime and isolation rules from `beerfac_prototyping` when reviewing changed component screens.

### 5. Maintain The Handoff-Facing Changelog

So external teams (UI/UX expert, developers) can trace what changed since the version they reviewed, maintain a running, audience-facing changelog:

`<projects>/PROJ-<X>-<theme>/2_PRDs/review-changelog.md`

Append one round section per review:

```markdown
## Review round <NN> — <date> (<short label>)
Source: <who reviewed / review title>
- <PRD/area>: <what changed> — <one-line why> (decision <Qn>)
- <mockup/screen>: <what changed> (presentation-only | behavior)
Deferred to developer meeting: <Qn list, or none>
```

This is distinct from the internal decision record: the changelog is the short, reader-facing "what changed and why" that flows into the handoff. `beerfac_handoff-package` (2b) folds it into the standalone deliverable as the primary review-delta artifact. The per-round `*-review-decisions.md` files may also be copied into the handoff as an audit appendix, but readers should not need them to understand current scope, decisions, or blockers.

Do not write this changelog into `2b_handoff/`, and do not patch any existing packaged `07-review-changelog.md`. Maintain only `2_PRDs/review-changelog.md`; `beerfac_handoff-package` copies it into the next generated package run.
