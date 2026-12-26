# Vision and seed templates

## Product baseline

**`docs/PRODUCT.md`** — the curated baseline slot. Injected into every
context bundle, therefore **capped at 30 non-blank lines**
(`factory check caps`). It answers what/who/not, nothing else:

```markdown
# <Product>

<One sentence: what this is.>

## Users
- <role> — <what they come here to do>
- <role> — <…>

## Problem
<How it is solved today, and why that is not good enough.>

## Non-Goals
- <what this product deliberately does not do>
- <…>

## Success
<The observable outcome that means this worked.>

## Constraints
- <hard constraint, or "none">
```

## Project seed

Write `<projects>/PROJ-<X>-<theme>/0_context/seed.md`. Replace the boundary example with the actual division of ownership. On revision, preserve the original opening date and any later status.

```markdown
# PROJ-<X> Seed — <theme>

Status: seed only (no concept yet). Opened YYYY-MM-DD by product vision. Next step: `beerfac_concept`.

## User Outcome
<One sentence: when this PROJ is done.>

## Boundaries
Only the edges where scope would otherwise bleed between siblings.
- Owns sessions and password reset. Roles/permissions are PROJ-4.

## Open Questions
None.
```

When questions remain, replace `None.` with one line per question, for example `- [ ] Q-3-01 · ask: product-owner · Should external partners be excluded?`. Use the actual PROJ number and next unused two-digit or longer sequence. Keep existing IDs. Choose the owner from `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security` or `ops`.

## Project state

Write `state.json` only through `factory state`. Initialize each new folder before writing its seed. Once all numbers exist, substitute the actual prerequisites for the example array. Use `'[]'` to clear an existing dependency list after approval.

```bash
mkdir "<projects>/PROJ-<X>-<theme>" &&
  bash @SKILLS_HOME@/beerfac_factory/scripts/factory state init <X> <theme> planned
bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .depends_on '["PROJ-1"]'   # only when it waits for another PROJ
```
