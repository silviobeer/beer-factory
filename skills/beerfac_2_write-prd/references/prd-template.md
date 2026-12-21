# PRD authoring contract

## PROJ vs. PRD

- **PROJ-X** is the initiative or feature theme, for example `PROJ-1-auth`. Concept assigns it and creates the folder.
- **PRD-Y** is one testable, deployable feature inside the PROJ. Number PRDs from 1 within each PROJ.

## Feature Granularity

Each PRD should describe one testable, deployable unit.

Split into a separate PRD when:

1. It can be tested independently.
2. It can be deployed independently.
3. It serves a different user role.
4. It is a separate UI component, screen, API capability, or workflow.

Prefer several focused files inside the same PROJ over one large PRD:

```text
<projects>/PROJ-1-auth/2_PRDs/
  PROJ-1-PRD-1-user-signup.md
  PROJ-1-PRD-2-login.md
  PROJ-1-PRD-3-password-reset.md
```

Document dependencies between PRDs, including cross-PROJ dependencies, inside each PRD.

## Story contract

For each story give a successful outcome and at least one concrete negative scenario. Identify the trigger, observable failure or refusal, and what must stay unchanged. Include permission, retry, invalid input or boundary conditions where relevant. Assign each AC a unique sequential number within the PRD. Keep edge-case summaries linked to the story and AC that prove them.

Save PRDs under:

```text
<projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-<Y>-<short-description>.md
```

Use kebab-case for `<short-description>`.

Template:

```markdown
# PROJ-<X>-PRD-<Y>: Feature Name

## Status: Planned

## User Stories

### US-1: As a [user type], I want [action] so that [goal]
**Given** [starting condition]
**When** [action]
**Then** [expected result]
**And** [additional expected result, if needed]

**Acceptance Criteria:**
- [ ] AC-1: Positive — [observable result]
- [ ] AC-2: Negative — [trigger, refusal and protected state]

### US-2: As a [user type], I want ...
**Given** ...
**When** ...
**Then** ...

**Acceptance Criteria:**
- [ ] AC-3: Positive — ...
- [ ] AC-4: Negative — ...

## Edge Cases
- US-1 / AC-2 — [boundary or failure, expected outcome and protected state]

## Dependencies
- Enabling work: <evidence, blocked story, required outcome and owner, or None.>
- Requires: PROJ-<X>-PRD-<Y>
- Cross-PROJ dependency: PROJ-<A>-PRD-<B>

## Technical Requirements
- Performance, security, compatibility, or operational constraints.

## UI Implementation Notes
- Screen reference(s): <screen/source from `implementation-handoff.md`>
- Reuse, candidates and tokens: `1d_prototypes/implementation-handoff.md` § Reuse, New Component Candidates, Design Tokens And Styling, Interaction Contract

## Open Questions
<`- [ ] Q-<X>-<nn> · ask: <role> · <question>` items, or the line `None.`>
```

**Open Questions.** Write every product decision this PRD still depends on, and that someone other than the PRD author must answer, as one item of the `## Open Questions` block at the end of the PRD. Item format: `- [ ] Q-<X>-<nn> · ask: <role> · <question>`; the separator is the middle dot U+00B7 with one space on each side, `<nn>` has at least two digits from `01`, `<role>` is exactly one of `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security`, `ops`. An optional `· via: <research | prototype | grill | task> ·` field after the role says how the question gets resolved. IDs are unique within the whole PROJ (concept, layout decision, handoff and other PRDs carry questions too: continue after the highest number there), never reused, never deleted; an answered question becomes `- [x] <same line> · answered: YYYY-MM-DD · ref: <path#anchor | Q-<X>-<nn> | https URL | withdrawn>`. Use the single line `None.` for an empty block.

Each user story owns its own acceptance criteria. Do not create one global acceptance-criteria section. Derive ACs directly from the story's Given/When/Then/And clauses and make them testable.
