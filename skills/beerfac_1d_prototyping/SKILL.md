---
name: beerfac_prototyping
description: "Turn approved wireframes into interactive mockups, a sitemap and a UI handoff. Iterate with stakeholders before requirements."
---

# Prototype the approved UI

Run `beerfac_prototyping PROJ-<X>-<theme>` after wireframing and any required design work. Produce clickable screens, an iteration log, a visual sitemap and an approved implementation handoff in `1d_prototypes/`. UI features need these before requirements. Skip this step for backend-only work.

**Projects folder.** Use `bash @SKILLS_HOME@/beerfac_factory/scripts/factory` for `factory` below. `factory projects` prints `<projects>` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo). Project artifacts below are relative to `<projects>/PROJ-<X>-<theme>/`. Confirm the existing project if ambiguous.

Keep screens disposable. Use local fictional data and browser verification. No real authentication, backend calls, persistence, new dependencies, automated mockup tests or production reuse of mockup code. Leave architecture and acceptance criteria to later steps.

## 1. Check inputs and resume

1. Run `factory check concept <concept-file> --json` on `1_concept/PROJ-<X>-concept.md`. If missing, invalid or `meta.status` differs from `approved`, stop and route to `beerfac_concept`. Read the problem, scenarios, scope, directions, flows, permissions and constraints. Keep siblings contextual unless the user requests a combined review.
2. Read `1b_visual-companion/layout-exploration.html` and `1b_visual-companion/layout-decision.md`. Check project mode, existing UI, design system decision, gaps and shape brief. Require exactly one approved section below. Return missing or ambiguous inputs to `beerfac_wireframing`. Preserve the chosen interaction containers unless the user reopens that decision.
3. Resume existing screen sources, logs and decisions in place. Ignore `_dropped/`. Work under `1d_prototypes/` according to the layout decision.

| Layout decision | Working files |
|---|---|
| `Selected Direction` | Use the root iteration log and sitemap. Preserve existing winner subfolders. |
| `Carried Forward` | Give each live candidate its own `<candidate-slug>/` with screens and `iteration-log.md`. Defer the shared sitemap and handoff until one remains. |

## 2. Choose the preview and map the flow

Name this round’s question. Choose one primary journey, the riskiest decision or recovery and the most constrained layout. Plan the shortest complete flow, including roles, navigation, states and recovery. A dialog that advances the flow is its own screen. An overlay that reveals detail is a state. Resolve gaps in the plan with the user.

Use [preview setup and component matching](references/preview.md) to inspect the runtime, shell, component registry, design language and discovery evidence. Honor a shared sibling design language only when its `Applies To` covers this PROJ. Record agreed local differences in `1c_design/design-delta.md` and the handoff.

Announce both choices before building.

- **Execution.** Prefer isolated components in the existing runtime. Keep sources and fixtures in the PROJ. Only minimal development entrypoints and configuration may live outside it. Verify production cannot access the preview. Without a usable runtime use standalone HTML and record any failed attempt and approximations.
- **Fidelity.** Reuse established styling, use greyscale for a knowingly skipped or absent visual identity, or combine them for documented gaps. If the layout decision requires a missing design language, return to `beerfac_frontend-design`.

**Component gaps.** Label reuse and sources separately from product copy. For each `New candidate:` explain why a `Reuse:` component or variant cannot cover it. In design-system mode, confirm variant versus new component with the user. Hand off to `beerfac_frontend-design` for that single extension and resume here after registration and showcase verification. Never patch a missing component with one-off styling. With no catalog, retain the candidate for later design or development.

## 3. Build and inspect each direction

- Delegate the initial build of each prototype or live candidate to a [fresh-context builder subagent](references/first-build.md) so the main session stays lean for UX review and stakeholder iteration. Pass the browser budget below unchanged. The builder follows these rules, runs the first browser pass and returns a compact summary (files, preview URLs, screen list, component map, browser check). If no subagent can be started, build inline and disclose it.
- For a single direction, create `sitemap.html` using HTML/CSS boxes, hierarchy, flow groups, arrows and roles. Link each box to its HTML screen or verified preview URL and name its source file. Include start instructions. Keep the map readable offline.
- Build the screens in the chosen mode. Reuse the shell and matching templates. Include the page name, project, source annotations and a sitemap backlink when available in a separate review area. Link connected screens and simulate navigation, forms, overlays and actions with visible results.
- Start with one primary action per step. Remove optional clutter, including hidden details. Keep necessary labels, keyboard access, error recovery and responsive layouts. Show normal, empty, loading, error and success states where applicable.
- Accept the builder’s browser evidence. Share the working preview immediately as a draft with the checked path and any gaps. Continue without waiting for feedback.
- For new or complex journeys run the [fresh-context UX review](references/ux-review.md) once per prototype or candidate in a separate read-only subagent (never the builder's session). Apply each finding or explain its rejection. Recheck changes and report the outcome. If no reviewer can run, disclose the missing review and stop before approval. Repeat independent review during iteration only on request.

### Browser budget

- Walk the primary journey once at the intended width from entry to visible success. Inspect each distinct screen along the way and open remaining top-level screens once. Check hierarchy, navigation, console errors and one representative deep link with refresh.
- Exercise one high-risk branch (prefer error and recovery) and keyboard focus through the key interaction. Inspect the most constrained layout at a second relevant width for clipping and reachable actions. Include any additional critical permission boundary, irreversible action or explicit user requirement.
- Reuse the running preview and browser. Wait for visible content inside the actual screen or frame. Avoid fixed sleeps, screenshot grids, custom test harnesses and cross-products of states and widths. Capture only evidence needed for a specific issue or requested deliverable.
- Expand only for a concrete risk or failure. After a fix recheck the affected path and any shared behaviour it changes. If a check still cannot run after one targeted remedy, report the blocker and owner. Distinguish sampled coverage from untested variants. Resolve broken primary paths or unverified production isolation before approval.

## 4. Iterate and settle the direction

Show the screens and ask what is missing or incorrect in the flow, states or structure. Log the first build and every subsequent round. Append to the applicable `iteration-log.md` without overwriting history.

```markdown
# Mockup Iteration Log — PROJ-<X> <theme>

## Iteration <N> — <date>
- Question: <what this round had to answer>
- Finding: <the answer and deciding reason>
- Change: <what changed in the mockup>
- Driver: <stakeholder feedback | own decision | open question resolved>
- Affects concept: yes (scope) | yes (behavior) | no (presentation-only)
- Screen(s): <which mockup files>
```

For each revision, name the next question, update the affected screens and sitemap, check only the affected paths under the browser budget and repeat until the user agrees. Record scope and behavior changes for concept sync. Never edit the concept itself.

**Multiple candidates.** Ask which to keep each round. Only on the owner's decision, remove a dropped candidate from `Carried Forward`, move its folder to `_dropped/<candidate-slug>/` and append the reason to `1_concept/PROJ-<X>-direction-log.md` using the Direction Log format in `@SKILLS_HOME@/beerfac_1_concept/references/scope.md`.

- While undecided, save the current work and stop with a resume prompt naming the candidates and decision owner. No requirements handoff.
- With one winner, replace `Carried Forward` with `Selected Direction` and update `Finding` in the layout decision. Move the winner's log to the prototype root. Keep its sources in its own folder. Build the root sitemap, add backlinks and verify the winner's paths.

## 5. Approve and hand off

Complete `1d_prototypes/implementation-handoff.md` using the [handoff template](references/handoff.md). Link actual screens and states, preview instructions, binding tokens, component decisions, flows, demo-only behavior and unresolved risks.

For external component handoff, map approved states to current captures in `1d_prototypes/screenshots/` and describe the flows offline. If capture fails, report missing evidence and withhold external readiness. Never build duplicate HTML for export. Only `beerfac_handoff-package` creates dated packages.

Present the sitemap, screens and handoff together. Confirm reuse, new candidates and demo-only behavior. After changes update the log, links, handoff and affected captures, recheck and obtain approval again.

Commit only the approved artifacts in their owning checkout with `docs(PROJ-<X>): Add UI mockups and sitemap for <theme>`. Report any separate development entrypoint changes. In a non-Git discovery workspace report the saved paths instead.

Give one copyable prompt for a **new user-started session**. Replace placeholders with the actual workspace, project, input paths and outstanding questions. Never auto-start a producing skill, substitute `/compact` or write a session-context file.

- **Blocked or undecided.** `Resume beerfac_prototyping PROJ-<X>-<theme> in <workspace> using <layout decision and logs> once <owner> resolves <blocker>.` For an upstream issue, name the owning skill and its required correction first.
- **Concept still lists Candidate Directions or an Affects concept: yes entry lacks a Concept Sync Log record.** `Run beerfac_concept-sync PROJ-<X>-<theme> in <workspace> using <concept, layout decision, iteration log and handoff>. Resolve <questions>.`
- **Otherwise.** `Run beerfac_write-prd PROJ-<X>-<theme> in <workspace> using <concept, sitemap and implementation handoff>. Follow the linked screens and states. Open questions: <list or none>.`
