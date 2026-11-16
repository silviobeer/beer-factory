---
name: beer_fac-prototyping
description: "Build clickable UI prototypes of a PROJ inside the prototype hub: web screens from the real web-app components, mobile and legacy screens from the React kits, web and mobile together in one PROJ, with sitemap.json as the source of truth, an iteration log and an implementation handoff before requirements. Use after beer_visual-companion (and optional beer_frontend-design) when the projects folder holds the hub app, recognisable by app/package.json and docs/conventions/ next to the PROJ folders (the factory-projects repository). Default for new hub PROJs; keep prototyping for existing HTML prototypes without sitemap.json and for folders without the hub. Do not use both. Not for: requirements, technical architecture, production UI code, or publishing."
---

# FAC Prototyping: Hub Prototypes, Sitemap And Findings

**Projects folder.** `<projects>` is the folder that
`bash @SKILLS_HOME@/beer_chain/scripts/chain projects` prints: the developer's
`FACTORY_PROJECTS_DIR`, else `specs/` in the current repo. Every artifact path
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

Step 1d of the chain for the hub: it sits after `beer_visual-companion` (and optional `beer_frontend-design`) and
before `beer_concept-sync`, exactly where `beer_prototyping` sits, and serves the same purpose, for the structure of
the prototype hub: one host app, building kits for web and mobile, web and mobile screens in one PROJ.
This skill is visual and structural only: no technical architecture, no acceptance criteria. For a UI
feature it is required before `beer_requirements-engineer`; a pure backend feature skips it.

## Which skill

This is the default for new hub PROJs. Use this skill only when `<projects>/app/package.json` and `<projects>/docs/conventions/` both exist (the
`factory-projects` hub). In any other project folder, stop and recommend `beer_prototyping`: it is the original and
stays the skill for repos without the hub. When a PROJ already has a hand-written `1d_prototypes/sitemap.html` and no `sitemap.json`,
keep `beer_prototyping` unless the user explicitly requests migration to the hub layout.

## Decomposed PROJ Handling

Work one PROJ at a time. If the concept contains `Decomposition Context`, build screens and sitemap for the
current PROJ only; sibling PROJs are context, dependencies or future scope, not nodes. A shared design language
of the PROJ family is read from its canonical file, local variations from `1c_design/design-delta.md`.

## Principles

- **Real or anchored:** every screen is anchored to the real page in the target repo (`web-app`,
  `web-app-library`, `server-app`, `app-worker`), found before building, with file and commit in its header
  (`source:`, `covers:`, `deviation:`), and to a reference image of the existing state. Web uses the real
  components; mobile and legacy are rebuilds. A screen without a template in the repo is marked
  `source: none (New candidate: ...)` and built in the look of the real app, never as a free redesign.
- **Question-driven:** name the open question of each round before building and record the answer as a finding.
  Mockups are decision aids and the source of a decision; never port mockup code into production.
- **Show states:** normal, empty, loading, error, success where they exist; show the state after each action.
- **No real backend, no persistence,** also none through imported components; fictional data only, safe to
  publish.
- **No automated tests** for mockups; verify in the browser.
- **Review annotations** (`Reuse:`, `Kit:`, `New candidate:`) sit in a separate review area, not in product copy.
- **Lightweight:** no new dependency, no second app, no change in the product repositories, `upstream.lock` or
  the concept.

## Fidelity Modes

State the mode to the user before building. **Design-system** is the normal mode: both platforms have a real
design system (the MUI theme of `web-app`, the tokens of `app-worker`). **Hybrid** where documented gaps stay
greyscale. **Wireframe (greyscale)** only when the layout decision or the user asks for it (for example when a
UI/UX expert takes over the visual design later): small radii, no brand colors, structure over identity.
Details per platform: [references/platforms.md](references/platforms.md).

## Input

1. Concept: `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md`, especially `Problem And Goal`,
   `Primary Users And Scenarios`, `Scope`, `Selected Direction` or `Candidate Directions`, `Experience Per UI`,
   `Key Behaviors And Flows`, `Data, Permissions, And Constraints`, `Decomposition Context`, `Open Questions`.
2. Layout decision: `1b_visual-companion/layout-decision.md`; the selected direction is binding. Refine it into
   screens; do not invent another container unless the user asks. `Project Mode` and `Design System State`
   are read from it.
3. Optional: `1b_visual-companion/layout-exploration.html`, `1c_design/design-language.md` and
   `design-delta.md`, `0_context/existing-state.md` and `0_context/references/`.
4. Reference screenshots of the existing state in `0_context/references/` (or the equivalent the hub's
   conventions name). Required, see step 1.
5. The hub's conventions, as the formats of the files below: `<projects>/docs/conventions/` (`sitemap.md`,
   `prototype-files.md`, `open-questions.md`).

With several live candidates (`Carried Forward`), read
[references/host-and-layout.md](references/host-and-layout.md) section 7 first: the hub cannot preview
candidate folders yet.

## Workflow

### 1. Gate the inputs and prepare

Run `chain check concept` with `--profile hub` on the concept and report a failure to the user as a blocker for
the owning skill; do not edit the concept. Resolve the upstream checkouts and export the drift variables, start
the host app (`chain proto dev`), and learn the screen contract:
[references/host-and-layout.md](references/host-and-layout.md). Open questions that this PROJ already carries
(concept, layout decision) are inputs: a question a screen can answer is the question of a round.

**Reference gate.** Without images of the existing state in `0_context/references/` the build does not start:
ask the user for them, naming the screens you expect from the concept and the layout decision, and wait. Only a
PROJ whose screens are all `source: none (New candidate: ...)` (nothing exists yet) goes without; say so to the user.

### 2. Plan the screens

From the concept and the layout decision, list the screens, their platform, roles, states and the flows
between them (also across platforms). Write `1d_prototypes/sitemap.json` and generate `sitemap.html`
(`chain proto sitemap <projects>/PROJ-<X>-<theme>`). Show the user the sitemap, ask what is missing, and fix the
plan before building. Format: [references/artifact-formats.md](references/artifact-formats.md).

### 3. Research the real pages (before any build)

For every screen of the sitemap, find the real page in the target repo and record file and commit
(`git -C <checkout> rev-parse --short HEAD`) before building it:

- **Web:** the page and its components in `web-app` or `web-app-library` (`docs/components.md`,
  `src/components`, feature folders); choose what to reuse.
- **Mobile:** the screen in `app-worker`. **Legacy:** the template and controller in `server-app`.
- Compare with the reference image; check the kit register and tell the user which components would be new.
- No page in the repo: record `New candidate:` with the reason and ask the user to confirm it.
- Choose the fidelity mode and state it.

All of it, with the procedure to add a kit component: [references/platforms.md](references/platforms.md).

### 4. Build the screens

Create the screens in `1d_prototypes/web|mobile|legacy`, shared data in `shared/`, and the optional MSW
handlers. Every screen file starts with the header comment of its research (`source: <repo>/<path>@<sha>` or
`source: none (New candidate: <reason>)`, `covers:`, `deviation:`, `reference:` for the images), on web, legacy and
mobile alike; `chain check proto` rejects a screen on any platform without the first three. Use
real components on web and kit components on mobile; label important elements `Reuse:`, `Kit:` or
`New candidate:` in the review area; give screens and key elements their `data-proto-id`. Add kit components one
at a time with source reference and register entry. Write iteration 1 of `iteration-log.md`.

### 5. Review and iterate with stakeholders

Open the prototype in the browser (`/<PROJ>/proto/both`), verify screens, states and flows, and ask the user
to review: is the structure right, are screens or flows missing, do the states fit, does the cross-platform flow
read well? Stakeholders typically iterate by prompting changes directly into the screens; treat this as the
working loop. After each round:

- append an iteration-log entry (format and honest `Affects concept` classification:
  [references/artifact-formats.md](references/artifact-formats.md) section 3);
- keep `sitemap.json` and its generated `sitemap.html` current (`chain proto sitemap`);
- close the open questions the round resolved, and write new ones in the `## Open Questions` block of
  `implementation-handoff.md` when a decision stays open (format: section 4 of the same reference);
- run `chain check proto` on the PROJ folder.

Do not edit the concept from this skill: capture the change in the log; `beer_concept-sync` reconciles it.

### 6. Write the implementation handoff

Write `1d_prototypes/implementation-handoff.md` with the 13 headings of the contract (template and rules in
[references/artifact-formats.md](references/artifact-formats.md) section 2): runtime (`chain proto dev`), one
`Screen References` row per screen with the node id first, `Reuse` and `New Component Candidates` with their
`source:` references, tokens per platform, one flow description per flow of the sitemap, interaction contract,
tolerance, demo-only parts and open UI risks. The handoff must make clear which components must be reused, which
may be built, which tokens are binding, which interactions must be implemented, where differences from the
mockup are allowed (mockup code never replaces production code and tests), and how to start and find every
screen.

### 7. Self-check, gates, final review

Run the self-check, both gates and the build, and fix what they report
([references/gates-and-handoff.md](references/gates-and-handoff.md)); a drift check that did not compare
(`ANCHOR-UPSTREAM-MISSING`, `ANCHOR-UPSTREAM-UNPINNED`) is an error, not a note. `--skip-drift` is a structure-only
mode for work in progress: it skips the comparison, prints a note and is never the final gate. Then present sitemap, screens and handoff
together and ask: is the reuse list correct, are the new component candidates accepted, are the demo-only parts
separated, which open questions remain and who answers them? When changes are requested, update screens,
sitemap, handoff and log together and repeat the gates.

### 8. Handoff

After approval, recommend `beer_concept-sync` when any iteration has `Affects concept: yes` or the concept still
lists `Candidate Directions`; otherwise `beer_requirements-engineer`. End with the copyable start prompt (template in
[references/gates-and-handoff.md](references/gates-and-handoff.md) section 5). Remind the user that publishing
is a push of the PROJ folder to the hub repository (static build from `main`); this skill does not publish.

## Completion Checklist

- [ ] Concept gate (`chain check concept --profile hub`) run; blockers reported
- [ ] Fidelity mode and platform per screen chosen and stated
- [ ] `sitemap.json` written; `sitemap.html` generated and current
- [ ] Screens built in `web`, `mobile` (and `legacy`) with `shared/` data, real components on web, kit on mobile
- [ ] Reference screenshots of the existing state in `0_context/references/` before the build (asked for if absent)
- [ ] Real page researched per screen; file and commit in its header (`source:`, `covers:`, `deviation:`) or `source: none (New candidate: ...)`
- [ ] Drift check compared every `source:` against `upstream.lock` (none skipped); handoff names source and SHA per screen
- [ ] Elements labelled `Reuse:` (path and sha), `Kit:` or `New candidate:`; new kit components added one by one
- [ ] All declared states reachable; browser verification and `chain proto build` pass
- [ ] `iteration-log.md` maintained, concept impact classified, resolved questions closed with a `ref`
- [ ] `implementation-handoff.md` complete with the 13 headings and screen references by node id
- [ ] `## Open Questions` blocks valid; `chain check proto` passes, warnings decided
- [ ] Upstream repos, `upstream.lock` and the concept untouched
- [ ] User reviewed and approved screens and handoff
- [ ] Next step recommended with a copyable start prompt

## Git Commit Format

```text
docs(PROJ-<X>): Add UI prototype and sitemap for <theme>
```

Git is optional on the discovery track; without a repository the files are the durable artifacts.
