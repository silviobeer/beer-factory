---
name: beerfac_product-vision
description: "Establish what a product IS before any feature is designed: interview the product owner into docs/PRODUCT.md (purpose, audience, non-goals, success) and cut the product into numbered PROJs, each opened as a planned PROJ folder (seed and state.json) in the projects folder. Use when: (1) a new product/project starts and no docs/PRODUCT.md exists, (2) the product direction changed and the cut into PROJs needs a revision round. Not for: a single feature in an existing product (use beerfac_concept), extracting the baseline from an existing codebase (use beerfac_intake), stack or scaffold decisions, feature detail."
---

# Product Vision — What Are We Building, And In What Order

**Projects folder.** `<projects>` is the folder that
`bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints: the developer's
`FACTORY_PROJECTS_DIR`, in whatever repo or folder the skill runs (`specs/` in the current repo only when no folder is configured). Every artifact path
below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ. When the PROJ is
not given, ask the user which PROJ folder to use (an existing one or a new one)
instead of guessing. Commit artifacts in that folder's own repository
(`git -C <projects> …`), apart from the code.

## Session Boundary

Through Step 4, each producing skill runs in its own user-started session.
Complete this skill's checks, automatic cross-review, reconciliation and required
user review here, then stop at the handoff. Do not invoke the next producing
skill, including a prerequisite or another PROJ, in this session. Internal
helpers and cross-review remain in this session. `/compact` is not a new session.
End with a copyable start prompt naming the next skill, workspace, PROJ (if any),
actual input artifact paths and any blockers. The next session reads those
artifacts rather than relying on chat history. Do not create a separate session-context file.
If blocked, name the owning skill and issue in the prompt; do not claim readiness.
If the track is complete, report completion without inventing a next step.


the pipeline's highest zoom level. `beerfac_concept` (1) turns ONE idea into ONE
buildable PROJ concept; it has no artifact above the PROJ. So on a new
product the question "what is this thing, and what is it deliberately not"
gets discussed once, decomposed into PROJs, and then evaporates — and every
agent downstream works without product context.

This skill fills that slot. It is the greenfield counterpart of `beerfac_intake`
(0b): same curated baseline, reached by decision instead of by extraction.

| Path | Skill | Method |
|---|---|---|
| New product, no code | **this skill** | interview → decide |
| Existing codebase | `beerfac_0b_intake` | scan → provenance-marked drafts → interview |
<!-- only:codex -->

## Codex Adaptation

This skill is aligned with the Claude variant. In Codex:

- No AskUserQuestion tool: ask the six interview topics as single questions
  in the conversation and wait for each answer before the next one.
- Reusable skill assets live under `~/.agents/skills/...` instead of
  `~/.claude/skills/...`.
- Everything else — the artifacts, the cap, the rules for the cut, the
  revision round — is identical.
<!-- /only -->

Both fill `docs/PRODUCT.md`. Neither overwrites the other: if the file
exists, this is a **revision round** — every existing statement stays unless
this session explicitly retires it, and the commit message names the
retirement.

<HARD-GATE>
No technology here. Not the framework, not the database, not the hosting.
The stack is decided when the project is set up; deciding it during a
product interview means deciding it without the architecture.
</HARD-GATE>

<HARD-GATE>
No feature detail. One sentence of user outcome per PROJ, no user stories,
no screens, no acceptance criteria. Those belong to `beerfac_concept` (1) and
`beerfac_requirements-engineer` (2), and a second list of them here would be a
second source of truth that is wrong within a month.
</HARD-GATE>

<HARD-GATE>
Do not fill gaps with assumptions, and do not accept "yes"/"sounds
right"/"probably" as an answer to a concrete question. Re-ask with
alternatives.
</HARD-GATE>

## Input

- The user's product idea, in whatever shape it arrives.
- Anything already written: a pitch, notes, a competitor list, a spreadsheet.
  Read it before asking — never ask what a provided document already says.

No repo is required. This skill runs before the project exists.

## Workflow

### 1. Interview — ask one question at a time

Six topics, in this order. Each answer is one or two sentences, not a
document. Stop as soon as a topic is genuinely settled; do not perform
thoroughness.

1. **What is it?** One sentence a stranger understands. Not the feature
   list — the thing.
2. **Who uses it, concretely?** Roles, not demographics. If there are two
   very different users, name both — that difference usually shows up again
   as a PROJ boundary.
3. **What problem, and how is it solved today?** The status quo is the real
   competitor. "In a spreadsheet" is a valid and very informative answer.
4. **What is it deliberately NOT?** The hardest and most valuable question.
   Push for at least two concrete non-goals. Vague scope at this level
   becomes an unbounded backlog three skills later.
5. **When is it a success?** An observable outcome, not a metric dashboard.
6. **What is fixed?** Hard constraints only — a deadline, a regulatory
   requirement, a platform that must be supported, a customer already
   promised something. Preferences are not constraints.

Where the answer is genuinely open, offer two or three concrete
alternatives with a recommendation. Never leave the topic on "we'll see".

### 2. Cut the product into PROJs

Propose the map, do not impose it. A PROJ is a slice that delivers one user
outcome and can be shipped and validated on its own.

Cut when two or more hold: different user outcome · different audience ·
independent risk · independently shippable · different downstream path
(UI-heavy vs. backend-only). Do **not** cut merely because something is
large — pieces that only create value together stay one PROJ.

Present the map with dependencies and a recommended first PROJ, with the
reason. Use temporary labels (`PROJ-A candidate`) until the user approves
the cut. **Real numbers are allocated only after approval**, from
`bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects next` (the next free number, read from the PROJ folders; one
call per PROJ, after the previous folder exists). Run
`bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects pull` once before the first call, so that the PROJs others
opened are counted; if it fails, show its message and let the user decide. The PROJ folders are the
record of that approval, which is why the numbers are handed out here and
not in `beerfac_concept`.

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

Rules for the cut:

- **One sentence of user outcome, no feature list.** The sentence says when
  the PROJ is done, not what is inside it. What is inside is
  `1_concept/PROJ-<X>-concept.md`, and one list is enough.
- **`Depends on` is the only mechanic.** It is what lets `beerfac_guide` (0)
  say "PROJ-3 waits for PROJ-2" instead of that ordering living scattered
  across concept documents.
- **No estimates, no dates.** No skill reads them and they are wrong by the
  time anyone does.
- **Project status** (`.lifecycle`): `planned | concept | building | shipped | dropped`.
  Set to `concept` by `beerfac_concept` when it opens the PROJ, to `building` by
  the Checkpoint 1 seal (`beerfac_implementing`, 5), to `shipped` by `beerfac_delivery` (8)
  on merge. `dropped` is a manual product decision:
  `factory state set <X> <theme> .lifecycle dropped`, with the reason in the seed.
- **Deferred scope** ("not now") is a non-goal: one line under `## Non-Goals`
  in `docs/PRODUCT.md`. An open product decision goes into the seed it
  concerns, as an item of `## Open Questions` (format in `beerfac_concept`).

### 4. Confirm and commit

Play `docs/PRODUCT.md` and the list of PROJs back. Then commit if the workspace is a git repo (it may
not be yet — the files are the durable artifact either way):

`docs: product vision — PRODUCT.md + N planned PROJs` (the PROJ folders in
the projects folder's own repository, when that is a different one)

Run `bash scripts/factory check caps` if it is already in the repo; otherwise
count: `docs/PRODUCT.md` must fit 30 non-blank lines. Over the cap means the
vision is carrying feature detail — cut it, never raise the cap.

→ NEXT ACTION: `beerfac_bootstrap` (0c) in the new repo — it decides the stack
into `docs/ARCHITECTURE.md` § Stack, scaffolds, and seeds the rest of the
baseline — then `beerfac_concept` (1) on the recommended first PROJ. When the
product lands in an existing codebase instead, run `beerfac_intake` (0b) there.
On the discovery track (no code, Linear handoff) skip both and go straight to
`beerfac_concept`.

## Revision Round

When the product direction changes, re-run this skill instead of editing the
PROJ folders by hand:

- Only the changed part is re-interviewed; settled topics are not re-opened.
- Every change is one commit whose message names it — a PROJ split, a
  changed dependency, a dropped PROJ, a retired non-goal.
- A PROJ already `building` or `shipped` is never rewritten. If it turns out
  wrong, set it to `dropped` with the reason in its seed and open its
  successor as a new PROJ. Numbers are never reused: a dropped PROJ keeps its
  folder, which is what keeps its number taken.

## Output

- `docs/PRODUCT.md` — the curated product baseline (≤30 non-blank lines)
- `<projects>/PROJ-<X>-<theme>/` per PROJ of the cut — `0_context/seed.md` and
  `state.json` (project status `planned`, `depends_on`)

Consumed by: `beerfac_concept` (1) takes one planned PROJ as its scope boundary
and inherits its siblings and exclusions · `beerfac_guide` (0) routes by
`Depends on` and the project status (`factory projects list`) · every context bundle carries `docs/PRODUCT.md`,
so implementers know what the product is · `beerfac_bootstrap` (0c) builds the
new repo's baseline on it · `beerfac_intake` (0b) merges rather than overwrites
when it runs on an existing codebase.

## Failure Behavior

- Non-goals stay vague after two rounds of pushing → open the PROJs anyway,
  and record the vagueness explicitly as an open question with an owner in
  the seed it concerns. An unrecorded open scope is the expensive one.
- The user wants to start building immediately → open the PROJs from what is
  known, give each unsettled one a one-line open question in its seed, and
  hand off. This skill must never become the blocker; it
  must only make sure the question was asked once, in writing.

## Rules

- **Product level only** — technology, screens, and user stories belong to
  other skills, and every one of them here is a future contradiction.
- **Never overwrite** an existing `docs/PRODUCT.md` or PROJ seed —
  merge, and name retirements in the commit message.
- **Numbers are allocated once** and never reused.
- **English** — all documentation in English.
