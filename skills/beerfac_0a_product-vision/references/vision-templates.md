# Vision and seed templates

### 3. Write the artifacts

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

**One `planned` PROJ folder per PROJ of the cut** — `<projects>/PROJ-<X>-<theme>/`
with a seed and a `state.json`. Not injected into context bundles, so it costs
no token budget. There is no map file: `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects list` prints the map
(number, theme, project status, `Depends on`, `Waits for`) from the folders.

`0_context/seed.md`:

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

`state.json`, written only through `factory state`:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory state init <X> <theme> planned
bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .depends_on '["PROJ-1"]'   # only when it waits for another PROJ
```
