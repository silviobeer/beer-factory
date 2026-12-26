# First build with a fresh-context subagent

## Contents

1. When it runs
2. Starting the builder
3. The builder brief
4. Handling the result

## 1. When it runs

Building the first prototype reads design references, scans components, writes sitemap and screen code, and checks the primary
journey. Doing that inline fills the main session's context window before stakeholder iteration even begins.

- **First build:** delegate the initial build of each prototype or live candidate (`Carried Forward`) to a fresh-context
  builder subagent in step 3, after completing steps 1 and 2 in the main session (inputs verified, round-1 question and
  flow mapped, execution and fidelity modes announced, upfront gaps resolved with the user).
- **Resume and iteration:** when resuming an existing build or applying stakeholder changes in step 4, edit in the main
  session. Optionally delegate again only for a large greenfield screen addition or full candidate rebuild.
- **Separate from UX review:** the builder never runs the UX review. For new or complex journeys start a separate
  read-only reviewer via `references/ux-review.md`.

## 2. Starting the builder

Start one write-enabled builder subagent per live direction or candidate with a fresh context (not a fork of this
session) and hand over the filled brief from section 3.

<!-- only:claude -->
Start it with the `Agent` tool (`general-purpose`, fresh context) and wait for its result
(`run_in_background: false`).
<!-- /only -->
<!-- only:codex -->
Start it with `spawn_agent` (default role) without the parent conversation, then wait for its result.
<!-- /only -->
<!-- only:antigravity -->
Start it with `invoke_subagent` (`TypeName: "self"`, fresh context, without the parent conversation — not `research`,
which is read-only and lacks browser access), then wait for its result.
<!-- /only -->

- **Multiple candidates:** in standalone HTML mode, each candidate writes to its own `1d_prototypes/<candidate-slug>/`
  folder, so builders may run in parallel. In component mode, if candidates share a development entrypoint or preview
  configuration outside the PROJ folder, wire the shared configuration in the main session first or run builders
  sequentially so they do not overwrite each other.
- **Fallback:** if no subagent can be started, build inline in the main session following the same rules and tell the
  user that the first build ran inline.

## 3. The builder brief

Pass concrete file paths and settled decisions from steps 1 and 2 — never paste large design files or raw templates into
the main session just to forward them.

```text
Build the first clickable UI prototype for PROJ-<X>-<theme> (direction: <Selected Direction | candidate-slug>).
Work directly in the target folder and return only a compact build summary.

Use the settled decisions below. Read only relevant sections and matched component examples. Do not repeat discovery.
Inputs to consult:
- Concept: <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md
- Layout decision: <projects>/PROJ-<X>-<theme>/1b_visual-companion/layout-decision.md
- Layout exploration: <projects>/PROJ-<X>-<theme>/1b_visual-companion/layout-exploration.html
- Preview & reuse rules: @SKILLS_HOME@/beerfac_1d_prototyping/references/preview.md
- Design references (those that exist): <docs/DESIGN-SYSTEM.md, docs/components.md, showcase URL/file, 1c_design/design-language.md, 1c_design/design-delta.md, 0_context/existing-state.md>

Settled choices for round 1:
- Target folder: <projects>/PROJ-<X>-<theme>/1d_prototypes/ (or <candidate-slug>/)
- Execution mode: <components | standalone-html>
- Fidelity mode: <design-system | wireframe | hybrid>
- Round-1 question: <what this build must answer>
- Planned flow, screens, roles, states and recovery: <concise flow plan from step 2>
- Agreed component reuse / known candidates: <short map with source paths>
- Preview server / URL (if already running): <URL or "start per preview.md if needed; never stop someone else's server">

Build requirements:
1. Single direction only: create `sitemap.html` (HTML/CSS boxes, hierarchy, flow groups, arrows, roles, links to HTML
   screens or verified preview URLs, source file names, start instructions, offline-readable). Skip shared sitemap when
   building one of several `Carried Forward` candidates.
2. Build the screens in the chosen mode. Keep all screen sources and local fixtures in the target folder; only minimal
   development-only entrypoints/config may live outside it, and verify production cannot access them. Reuse the shell
   and matching templates. Put page name, project, `Reuse:` / `New candidate:` annotations and sitemap backlink in a
   separate review area.
3. Start with one primary action per step. Remove optional clutter. Keep necessary labels, keyboard access, error
   recovery and responsive layouts. Simulate navigation, forms, overlays, actions and normal/empty/loading/error/success
   states with local fictional data.
4. Build the primary path first. Use shared fixtures and controls for required variants. Avoid separate pages or
   query parameters for every data combination. Keep all agreed interactions and recovery states reachable.
5. Browser scope: <primary journey, intended width, risky branch, constrained layout and extra critical checks>.
   <Copy the Browser budget from SKILL.md section 3 verbatim. Do not add exhaustive checks.>

Hard boundaries:
- Keep screens disposable: no real authentication, backend calls, persistence, new dependencies, automated mockup tests
  or production reuse of mockup code.
- Never edit `1_concept/`, `1b_visual-companion/`, existing templates or unrelated production files.
- Never invent one-off styling for a missing component in design-system mode; flag it as `New candidate:` in the return
  summary so the main session can ask the user.
- Do not write `implementation-handoff.md`, do not commit, and do not run the UX review.

Return ONLY this compact summary:
- Execution & fidelity used (plus any fallback reason and approximations)
- Preview URL, start command / dev server status, and any dev entrypoints outside the PROJ folder
- Created/modified files
- Screens (one line per screen, ready for the UX reviewer: `<name> — <purpose> — <preview URL or HTML file> — states: <list> — links: <list>`)
- Component map (`Reuse:` entries and any `New candidate:` gaps with why no existing component fits)
- Browser pass result (path, branch, widths, console, remaining gaps, blockers and owner, production isolation evidence if applicable)
```

## 4. Handling the result

- Keep the builder's compact summary in the main session; do not read back all generated HTML/TSX/CSS unless needed for
  a targeted fix.
- If the builder reports a `New candidate:` gap in design-system mode that needs user confirmation (variant vs. new
  component -> `beerfac_frontend-design`), resolve it with the user per `SKILL.md` step 2 before approving.
- Share the draft immediately. For new or complex journeys pass the returned screen list and preview URLs/HTML paths directly into the separate [fresh-context UX review](ux-review.md)
  without repeating the builder’s checks.
- Apply accepted UX-review findings directly (or delegate a large rework) and recheck the changed screens in a browser.
