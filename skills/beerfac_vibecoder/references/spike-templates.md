# Spike record templates

## journal.md Shape

```markdown
# Spike Journal — VIBE-YYYYMMDD-HHMM-<slug>

**Question:** <what we're exploring>
**Repository:** <checkout path>
**Base branch:** <branch>
**Scratch branch:** <branch>
**Start commit:** <sha>
**Started:** <timestamp>

## Entries

### <timestamp> — <short label>
- Evidence: <HEAD SHA, relevant paths and uncommitted changes>
- Tried: <what>
- Outcome: <worked | didn't | partial>
- Kept/discarded because: <why>
- Follow-up question: <if any>
```

## pipeline-input.md Template

Keep this short enough to paste directly into beerfac_concept's feature-seed
intake.

```markdown
# Pipeline Input — VIBE-YYYYMMDD-HHMM-<slug>

## Recommended Next Action
Feed this into `beerfac_concept` as the feature seed. Concept owns scope, alternatives and validation of assumptions.

## What Was Explored
<the original question or hypothesis>

## Essence
<2-5 sentences: what actually matters, distilled from the back-and-forth>

## What Worked
- <finding, with a journal entry or file pointer as evidence>

## What Didn't (and why it's worth knowing)
- <dead end, with the reason it was dropped — often as valuable as a hit>

## Open Questions For Concept
- <question the spike raised but did not answer>

## Rough Story Seeds (tentative, unvalidated)
- <possible user-story direction, explicitly flagged as not yet validated>

## Evidence
- `journal.md`
- <start SHA> to <final SHA>, with relevant paths and observed changes
- <uncommitted work, missing evidence or reconstructed entries>

## Branch Disposition
<kept as reference at <branch> | deleted | pending concept outcome>
```
