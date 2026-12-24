# UX review with a fresh context

## Contents

1. When it runs
2. Starting the reviewer
3. The reviewer brief
4. Applying the findings

## 1. When it runs

A builder misses the problems in screens it has just built: it reads its own intent into them and keeps the first
solution that works. A subagent with a fresh context sees the screens the way a stakeholder sees them the first time.

- **First build:** for new or complex journeys run automatically, once per PROJ (once per candidate folder), in step 3. It comes after the
  first build's browser pass. Share the draft while review is pending. Apply the findings right away (section 4). No second review run
  follows automatically.
- **Iteration:** runs only when the user asks for it (for example "UX review", "fresh eyes"), on the screens the user
  names, otherwise use the same focused scope. Apply the findings the same way, unless the user asked only for the list. The round
  gets an iteration-log entry like any other (`Driver: own decision`, with `UX review` in `Finding`).
- The findings come back into this session. They are not written to a file. The iteration log and the screens record
  what changed.

## 2. Starting the reviewer

Keep the preview running (component mode) and hand over the brief from section 3, filled in. The reviewer starts with a
fresh context (not a fork of this session and separate from the first-build subagent) and changes no file.

<!-- only:claude -->
Start it with the `Agent` tool (`general-purpose`, fresh context) and wait for its result
(`run_in_background: false`).
<!-- /only -->
<!-- only:codex -->
Start it with `spawn_agent` (default role) without the parent conversation, then wait for its result.
<!-- /only -->
<!-- only:antigravity -->
Start it with `invoke_subagent` (`TypeName: "self"`, fresh context, without the parent conversation — not `research`, which lacks browser/network access), then wait for its result.
<!-- /only -->

The reviewer needs a browser tool (Playwright or the agent browser) to click through the screens. If it has none,
use up to three representative screenshots (entry, decision, outcome) in a scratch folder outside the PROJ folder (not
`1d_prototypes/screenshots/`), pass their paths in the brief, and tell the user that motion could not be judged. If no
subagent can be started, tell the user that the UX review did not run. Do not do it yourself and present it as the
review.

## 3. The reviewer brief

The brief contains only the following: the preview URLs or HTML files, one line per sitemap screen, and the design
references. It does not contain the concept, `layout-decision.md`, the iteration log, the screen sources or this
conversation. The reviewer judges what it sees, not what was meant.

```text
You review clickable UI prototype screens as a senior product designer seeing them for the first time.
You change no file. Judge the rendered screens only; do not read their source files.

Screens (name, purpose, preview URL or HTML file, states, links to other screens):
<one line per sitemap screen>
<only without a browser: representative screenshots: <paths>>

Building blocks you may name in proposals (those that exist): docs/DESIGN-SYSTEM.md, docs/components.md,
the documented component showcase (for example /dev/components or 1c_design/component-showcase.html), 1c_design/design-language.md.

Follow the main task once as a first-time user. Inspect the hardest decision and its feedback. Open secondary
controls only to investigate a specific concern. With screenshots alone, judge only what is visible.
Skip technical verification, viewport sweeps and state inventories. Look for two things:

1. Overloaded: explanatory text, intro paragraphs, hints, instructions, helper text that repeats its label, too
   many elements visible at once, secondary content always visible, everything at the same visual weight with no
   clear primary action, wide tables, long labels. Content that appears when something is opened counts too.
2. Weak pattern: the obvious solution (a plain form, a plain list or table, text) where a smarter one would read
   faster or carry more meaning. Every such finding must name a concrete alternative, for example:
   - visual instead of text: status chip or badge, icon with tooltip in place of label text, progress ring or bar,
     sparkline or mini chart, avatar stack, timeline or calendar strip;
   - progressive disclosure: a compact row that expands in place, popover, drawer, tabs, secondary actions that
     appear on hover or focus;
   - motion where it shows a change of state or where content comes from: expand and collapse, feedback after an
     action, items entering or leaving (with what the project's UI library offers). Never decorative motion.

Rules for proposals: stay in the look of the real app (design tokens, existing components first). The container and
flow of each screen are fixed (page, modal, drawer, side panel as built, and the links between screens); propose
within them. A pattern that no building block has is allowed, marked `New candidate: <Name>`. Preserve keyboard access, accessible names, required instructions and error recovery. Remove optional detail before hiding it. Do not propose
acceptance criteria, backend behaviour or new screens. In greyscale wireframe mode, judge structure, not colour.

Answer in this format, at most 3 distinct findings across the journey, the most important first:

Reviewed: <path seen and any limits, or no findings on that path>
<screen>[ / <state>] · <overloaded | weak-pattern> · <high | medium | low>
  Sees: <what and where>
  Instead: <the concrete alternative and how it behaves when clicked>
  Builds with: <Reuse: <Component> | <primitive of the UI library> | New candidate: <Name>>

Report that you could not open something, never guess.
```

## 4. Applying the findings

- Decide every finding: apply it, or reject it with a one-line reason (it contradicts the concept or
  `layout-decision.md`, it needs scope, the data does not support it, it repeats a pattern rejected in the iteration
  log). The reviewer does not know these sources; you do.
- `New candidate:` proposals follow the component gap rules in `SKILL.md` (step 2) in design-system mode;
  otherwise mark them `New candidate:` in the review area. Collect such questions into one question to the user, then
  build.
- Recheck only changed interactions and affected shared patterns in the browser.
- When the review finishes, report the review in a few lines: findings applied, findings rejected with their reasons,
  new candidates.
