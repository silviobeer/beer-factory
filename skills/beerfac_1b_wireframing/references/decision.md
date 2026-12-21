# Layout decision template

```markdown
# PROJ-<X> Wireframing — <theme>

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

## Decision Question
- <the question(s) this exploration answers>

## Layout Decision To Make
- ...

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

## Finding
<filled after the user chooses: the answer to the Decision Question, the deciding reason, and the variants rejected and why>

## Open Decisions For User
- ...

## Open Questions
<`- [ ] Q-<X>-<nn> · ask: <role> · <question>` items, or the line `None.`>
```
