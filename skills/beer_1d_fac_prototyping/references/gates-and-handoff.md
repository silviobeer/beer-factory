# Gates, self-check and handoff

## Contents

1. The two gates
2. Finding codes and the fix
3. Self-check before the handoff
4. Concept sync and the follow-up skills
5. The handoff prompt

## 1. The two gates

Both gates are `chain` verbs; run them yourself, read the output and fix before asking for approval. They print
`<file>:<line>: <severity> <CODE>: <message>` and exit 1 on an error (`--json` prints `ok`, `errors`, `warnings`,
`notes`, `meta`).

```bash
CHAIN=@SKILLS_HOME@/beer_chain/scripts/chain
# the upstream checkouts for the drift report: see host-and-layout.md, section 3
bash $CHAIN check concept <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md --profile hub
bash $CHAIN check proto <projects>/PROJ-<X>-<theme>
```

- `check concept --profile hub` is the concept's gate plus the Open Questions block (required in the hub). Run it
  at the start: a concept without the block, or one that fails the template, is a blocker for the PROJ and gets
  reported to the user, not edited by this skill (the concept belongs to `beer_concept` and `beer_concept-sync`).
- `check proto` checks the PROJ folder: layout and stage, every Open Questions block, `sitemap.json` against its
  schema and the cross-references, `sitemap.html` freshness, the handoff headings and rows, the iteration log
  the source references of the kit components, the screen headers (`ANCHOR-*`) and the drift of every cited template. Warnings (`DRIFT-KIT-COMPONENT`, `HANDOFF-FLOW-NOT-DESCRIBED`,
  `LAYOUT-STAGE-GAP`) do not fail the gate but are reported to the user with a decision: fix, or accept with a
  reason in the iteration log.
- Run `check proto` after every round, not only at the end: it is cheap and it keeps the three files and the
  sitemap in step.

## 2. Finding codes and the fix

| Code | Usual cause | Fix |
|---|---|---|
| `SITEMAP-SCHEMA`, `SITEMAP-INVALID-PLATFORM` | extra property, missing `roles` or `states`, platform not `web`, `mobile`, `legacy` | correct `sitemap.json`, then `chain proto sitemap` |
| `SITEMAP-SOURCE-MISSING`, `LAYOUT-MISSING-DIR` | source file or platform folder missing; no `shared/` with two platforms | create the file or folder; the path is relative to `1d_prototypes/` |
| `SITEMAP-HTML-STALE`, `SITEMAP-HTML-MISSING` | JSON changed after the last generation | `bash $CHAIN proto sitemap <proj dir>` |
| `SITEMAP-CONCEPTREF-UNRESOLVED` | `conceptRef` is not a heading slug of the concept | use the slug of an existing heading, or drop `conceptRef` |
| `HANDOFF-ROW-NO-NODE-ID`, `HANDOFF-SCREEN-NOT-IN-SITEMAP`, `HANDOFF-SOURCE-MISMATCH`, `SITEMAP-NODE-NOT-IN-HANDOFF` | `Screen References` and `sitemap.json` disagree | first cell starts with the node id in backticks; same `source`; one row per screen node |
| `HANDOFF-MISSING-HEADING`, `-HEADING-ORDER`, `-EMPTY-SECTION`, `-H1` | template changed | restore the 13 headings in order, each with content |
| `ANCHOR-HEADER-MISSING` | a screen (web, mobile or legacy) whose header comment lacks `source:`, `covers:` or `deviation:` | research the real page, write the header (`platforms.md` section 2) |
| `ANCHOR-SOURCE-FORMAT`, `ANCHOR-SOURCE-NONE` | a `source:` line is neither `<repo>/<path>@<sha>` nor `none (New candidate: <reason>)` | fix the line; repo is `web-app`, `app-worker`, `server-app` or `web-app-library` |
| `ANCHOR-REFERENCES-MISSING`, `ANCHOR-REFERENCE-FILE-MISSING` | no image of the existing state in `0_context/references/` (only all-`New candidate` PROJs may go without), or a `reference:` line names a missing file | ask the user for screenshots; do not build without them |
| `ANCHOR-UPSTREAM-UNPINNED`, `ANCHOR-UPSTREAM-MISSING` | no `upstream.lock` pin, or no checkout, for a cited repo | fix the lock (`sha`, `path`) or the `FACTORY_*_DIR` setting; the check must compare, never skip |
| `ANCHOR-PIN-UNKNOWN`, `ANCHOR-SHA-UNKNOWN`, `ANCHOR-SOURCE-PATH-MISSING` | the lock pin or the `source:` sha is no commit of the checkout, or the path does not exist at that sha | fix the sha or path |
| `KIT-SOURCE-FORMAT` | `Reuse:` or `Kit:` bullet without `source: <repo>/<path>@<sha>`, or `Kit:` citing `web-app` | add the reference; `Kit:` cites `app-worker` or `server-app` |
| `ITERATION-LOG-*` | wrong heading, numbering, missing or empty field, bad `Driver` or `Affects concept` value | follow the format in `artifact-formats.md` section 3; append, never rewrite |
| `OQ-*` | malformed item, wrong PROJ number, unknown role, duplicate ID, unresolved `ref` | see `artifact-formats.md` section 4 |
| `DRIFT-KIT-COMPONENT` (warning) | the template changed upstream after the sha of the component | read the template again, adjust the component, raise its sha |

## 3. Self-check before the handoff

Check each item and fix inline; ask the user only where a fix needs a decision.

1. **Gates:** `chain check concept --profile hub` and `chain check proto` pass; the warnings are decided.
2. **Browser:** every screen opens at its preview address, each declared state is reachable, every edge of
   `sitemap.json` can be followed (including cross-platform edges in "Both"), a reload on a deep link works, the
   console is clean, and the host build (`chain proto build`) passes.
3. **Anchors:** `0_context/references/` holds the images of the existing state, every screen has its header
   (`source:` with sha, `covers:`, `deviation:`, `reference:`) or `New candidate:`, and the lines match what the
   code and image showed.
4. **Labels:** important elements carry `Reuse:`, `Kit:` or `New candidate:` in the review area, not in product
   copy; nothing in the screens is an unmarked invention.
5. **Sources:** every `source:` reference names a commit of the upstream checkout you really read, and the
   drift check compared all of them (`compared N of N`); skipped is an error.
6. **Concept fit:** every screen realises something in `Experience Per UI` or `Key Behaviors And Flows`;
   nothing from sibling PROJs; no acceptance criteria anywhere (requirements come later).
7. **Data:** `shared/` is the only data source for both platforms; no real names, customer data or secrets.
8. **Log:** the iteration log has an entry for every round; each concept-affecting change is classified
   honestly; resolved questions are closed with a `ref`.
9. **Handoff:** the three Open Questions sources agree (no question open in the handoff that the log resolved).
10. **Untouched:** upstream checkouts, `upstream.lock` and the concept are unchanged by this session (check
    `git -C <checkout> status --short` for the upstream repos).

## 4. Concept sync and the follow-up skills

The files above are what the next skills consume:

| Reader | What it reads |
|---|---|
| `beer_concept-sync` | `iteration-log.md` (the six fields), `implementation-handoff.md` (`Screen References`, `Source References`), the concept, `layout-decision.md`, the direction log |
| `beer_requirements-engineer` | the handoff (`Screen References`, `Reuse`, `New Component Candidates`, `Design Tokens And Styling`, `Interaction Contract`, `Flow Descriptions`) and the screen sources |
| `beer_handoff-package` | handoff, `sitemap.html`, `screenshots/`, iteration log |
| `beer_0_chain-guide` | `sitemap.html` and `implementation-handoff.md` as the signal that step 1d is done; in the hub also `sitemap.json` |

That is why nothing is renamed and why `sitemap.html` is always regenerated, never missing. For an external
component handoff, capture the approved screens and states under `1d_prototypes/screenshots/` as
`<node-id>--<state>.png` and refresh them after iterations; if capture is unavailable, record the missing
evidence in the handoff and do not call the package ready. Only `beer_handoff-package` writes `2b_handoff/`.

## 5. The handoff prompt

After the user approves the screens, the handoff and the gates pass:

- Any iteration-log entry with `Affects concept: yes`, or the concept still lists `Candidate Directions`:
  recommend `beer_concept-sync` next. Do not hand off while `layout-decision.md` lists `Carried Forward`.
- Otherwise recommend `beer_requirements-engineer`.
- The skill itself stops; the next producing skill starts in a new session. End with a copyable start prompt:

```text
Start <beer_concept-sync | beer_requirements-engineer> in a new session.
Workspace: <projects>/PROJ-<X>-<theme>
Inputs: 1_concept/PROJ-<X>-concept.md, 1d_prototypes/implementation-handoff.md,
  1d_prototypes/iteration-log.md, 1d_prototypes/sitemap.json
Preview: bash <chain> proto dev, then /PROJ-<X>-<theme>/proto/both
Open questions: <N> open (list the IDs and roles), blockers: <none | what and which skill owns it>
Sources: <per screen: source file@sha, or New candidate>; drift check: compared <N> of <N>, skipped <0>
Note: commit and push the PROJ folder to publish the prototype in the hub.
```
