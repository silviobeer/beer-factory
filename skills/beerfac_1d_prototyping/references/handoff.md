# Implementation handoff template

```markdown
# PROJ-<X> UI Implementation Handoff — <theme>

## Project Mode
greenfield | brownfield | hybrid

## Mockup Runtime
- Execution mode: components | standalone-html
- Start command and working directory: <existing project command, or not required for standalone HTML>
- Local preview URL: <verified URL, or not applicable>
- Development entrypoints/configuration outside the PROJ folder: <paths and purpose, or none>
- Development-only verification: <check and result, or not applicable>
- Runtime blockers / fallback reason: <details, or none>

## Screen References
| Screen / state | Source file | Preview URL or HTML file | Screenshot (external component handoff) |
|----------------|-------------|--------------------------|----------------------------------------|
| <name> | <path> | <location> | <path, or not required> |

## Source References
- Concept:
- Wireframing decision:
- Mockups:
- Design language:

## Selected UI Direction
[One paragraph describing the selected container/model.]

## Reuse
- Component: `path/to/component.tsx` — intended use

## New Component Candidates
- ComponentName — why no existing component fits

## Design Tokens And Styling
- Use:
- Avoid:
- Existing app components and design tokens take precedence over standalone mockup approximations: yes

## Flow Descriptions
For each reviewed flow, describe the starting screen/state, user action, resulting screen/state, and simulated outcome. Link the corresponding Screen References entries and, for external component handoff, screenshots so readers can follow the flow offline.

## Interaction Contract
- Interaction:
- Required states:
- Responsive/mobile behavior:

## Implementation Tolerance
- Mockups define the approved interface structure and interactions; importing real components does not make simulated business behavior production-ready.
- Existing app components and design tokens take precedence over standalone mockup approximations.
- Preserve the selected layout direction and interaction contract unless the user approves a change.

## Demo-Only In Mockup
- [Things shown only to explain the flow and not required for implementation.]

## Open UI Risks
- [Ambiguities or component gaps Architecture/Writing Plans should account for.]
```
