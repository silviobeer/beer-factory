# Layout decision template

```markdown
# PROJ-<X> Wireframing — <theme>

## Decision Question
- <one question per line, ending in ?>

## Existing UI Patterns
- ...

## Project Mode
- Mode: greenfield | brownfield | hybrid
- Evidence:
- Design/component gaps:

## Design System State
- `docs/DESIGN-SYSTEM.md`: present | missing | over cap (<N>/80 lines)
- `docs/components.md`: generated | hand-written (migration pending) | absent
- Decision: build it in `beerfac_frontend-design` | skip knowingly (<one-line reason>) | already exists
- Decided with the user on: <date>

## Comparison Context
- Assumptions and constraints:
- Sibling dependencies and shared design references:

## Approaches
### A. <name>
- Flow:
- Pros:
- Cons:
- Existing-fit:
- Mobile:

### B. <name>
...

## Trade-off Matrix
| Approach | Speed | Clarity | Complexity | Mobile fit | Existing fit | Risk |
|---|---:|---:|---:|---:|---:|---|

## Recommendation
<one clear recommendation with rationale>

## Shape Brief
- Primary job:
- User context:
- Information shape:
- Interaction container:
- Existing components to preserve:
- New component candidates:
- Design constraints:
- Anti-goals:

## Open Decisions For User
- ...

## Open Questions
<`- [ ] Q-<X>-<nn> · ask: <role> · <question>` items, or the line `None.`>
```

## After approval

Insert exactly one of these sections before `## Open Decisions For User`. A draft must not signal selection.

- `## Selected Direction` — the approved approach, interaction container and any agreed changes.
- `## Carried Forward` — each remaining candidate with its original name, slug and container. Use only for multiple live concept candidates.

Follow it with `## Finding`. Answer each decision question and give the deciding reason. For layout variants, explain rejected alternatives. For dropped concept candidates, move their names and reasons to the direction log and retain only live candidates throughout the summary. If several remain, state what the prototype must resolve.

## Question format

**Open Questions.** Unresolved decisions that other people must answer (not the user's own choice in this session) are written into this block, also those from `Open Decisions For User` that stay open after the session. Item format: `- [ ] Q-<X>-<nn> · ask: <role> · <question>`, separator the middle dot U+00B7 with one space on each side, `<nn>` at least two digits from `01`, `<role>` exactly one of `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security`, `ops`. An optional `· via: <research | prototype | grill | task> ·` field after the role says how the question gets resolved. IDs are unique within the PROJ (the concept and other documents carry questions too: continue after the highest number there), never reused, never deleted; an answered question becomes `- [x] <same line> · answered: YYYY-MM-DD · ref: <path#anchor | Q-<X>-<nn> | https URL | withdrawn>`. Use the single line `None.` for an empty block.
