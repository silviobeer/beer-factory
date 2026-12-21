---
name: beerfac_concept
description: "Discover the problem, agree a direction and write a reviewed concept. Include PRD and architecture for eligible compact changes."
---

# Concept: From Idea To Feature Concept

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Every artifact path below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ. Commit artifacts there (`git -C <projects> …`), apart from the code.

## Session Boundary

Finish this skill's checks, cross-review and user review in this session, then stop: do not start another producing skill (`/compact` is not a new session). End with a copyable start prompt naming the next skill, the PROJ, its input artifact paths and any blockers; when blocked, name the owning skill and issue instead of claiming readiness. The [draft concept](references/scope.md#draft-concept) is the session's memory; write no separate context file.

**Resume.** A concept with Status `Draft` is resumed, not restarted: read it and its direction log, take `Not Yet Specified` and the open `## Open Questions` as the remaining design tree, and continue at the first unfinished checklist item.

Turn a feature idea, problem or stakeholder brief into one approved concept per PROJ at `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md`: a Shape Up style pitch with the problem and its root cause, the solution and what it changes for the user on every UI it touches (with rough sketches), rabbit holes and no-gos. It fixes the PROJ number, theme and scope boundary, and every later step builds on it: resolve ambiguity here, not downstream.

Three passes: [Clarification](#clarification) finds the root cause without choosing a solution, [Opening](#opening) widens the solution space, then the concept converges on a direction and fixes scope.

## Boundary

Concept owns: feature intent, problem framing and root cause; primary users and real scenarios; current workflow or pain; business/product success criteria; scope (in, out, later); product-level constraints, dependencies, risks, and trade-offs; the solution's experience per UI, with rough sketches; for UI features also product vocabulary, required high-level states, content examples, and existing behavior to preserve; and the track: full pipeline or [compact](references/compact-track.md) (beerfac_concept also writes the PRD and architecture).

Concept does **not** own the following. When a question drifts there, record it as a downstream input, handoff note, or open decision instead of resolving it:

- UI container choice and interactive layout variants (sidepanel, modal, drawer, split view, wizard, dedicated page) → `beerfac_wireframing`; beerfac_concept's sketches stay rough.
- Visual design language, colors, typography, spacing, style → `beerfac_frontend-design`.
- Sitemap, detailed UI states, UI implementation handoff → `beerfac_prototyping`.
- User stories, acceptance criteria, detailed edge-case matrices → `beerfac_write-prd` (on the compact track beerfac_concept writes the one PRD itself).
- Architecture, data model, API design, package choices, implementation strategy → `beerfac_architecture` (likewise on the compact track).
- Wave plans, tasks, tests, file ownership, production code → `beerfac_4-dev`.

## Workflow

Use the [interview rules](references/interview.md) for every round. When the decision maker is away, use `beerfac_stakeholder-questions` for a written follow-up. Resume with reconciled evidence and leave disputed items open.

Before the first item, without asking, run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects pull`: it fast-forwards the repository that holds the projects folder, so that the PROJs others opened are there before anything is read or numbered. Exit 1 means the pull failed (offline, diverged branch): show its message and let the user decide whether to continue on the local state; allocate no new PROJ number until that is settled.

Create a task for each item and complete them in order:

1. **Explore project context** - [Project Context](references/context.md#project-context).
2. **Clarify the problem** - [Clarification](#clarification): the root-cause interview, then the problem statement the user confirms.
3. **Open the solution space** - [Opening](#opening).
4. **Cut the PROJ** - [Project Decomposition Gate](references/scope.md#project-decomposition-gate): the split, the discovery-size check, the user's approval, then the PROJ number, folder and state.
5. **Write the draft** - [Draft Concept](references/scope.md#draft-concept) and [Direction Log](references/scope.md#direction-log); commit.
6. **Question rounds on problem and scope** - [Clarifying Questions](references/scope.md#clarifying-questions), until the design tree's frontier is empty.
7. **Converge on a direction** - [Exploration](references/scope.md#exploration).
8. **Grill the chosen direction** - [Closing Round](references/scope.md#closing-round), ending with the clarity question.
9. **Present, choose the track, write and self-review** - [Concept Document](#concept-document); commit.
10. **Automatic cross-review** - [Automatic Cross-Review](#automatic-cross-review).
11. **User review and handoff** - [User Review And Transition](#user-review-and-transition).

## Clarification

Confirm a recent example, who experiences the pain, how often it happens and the impact per occurrence. Record source and uncertainty in Current Workflow Or Pain. Ask the owner to confirm missing facts before choosing a direction.

Treat the seed as a symptom: its idea is one candidate answer to a problem nobody has written down yet. The first result of the whole skill is the **job and the problem**, carved out so sharply that everything after it can be checked against them:

- **Job to be done:** `When <situation>, <who> wants <goal>, so that <benefit>.` One job per PROJ, in the user's terms, with no product, screen or feature in it. Two jobs that do not share a situation and a benefit are a [decomposition](references/scope.md#project-decomposition-gate) signal; a stakeholder brief's job is taken over in its wording.
- **Problem:** what stops them from getting the job done today, in one or two sentences, with no solution in it ("there is no X" is a missing solution, not a problem; say what goes wrong without X).
- **Goal:** what is true when the job gets done well, in the job's terms (the measurable signals go to `Success Criteria`).

Find them with the [root-cause interview](references/root-cause-interview.md), which also writes the root cause. Also establish the problem owner (and deputy if relevant), current pain, outcome/adoption/guardrail success factors with known baselines and targets, non-goals, and constraints; what no source covers you propose yourself in the same rounds (a baseline or target nobody knows is left out or recorded as an assumption, not asked for again). They land in `Problem And Goal`, `Success Criteria`, `Out Of Scope` and `Data, Permissions, And Constraints`. Keep success factors in business terms; measurement implementation belongs later. Do not choose scope, solution direction, UI, or technology in this pass.

**Stakeholder brief.** A brief from `beerfac_clarification` (1a, `<projects>/_clarification/<slug>-stakeholder_brief.md`) or another user-provided clarification artifact is the source for whatever it covers; no separate brief file or gate record is required. Record its path or link in the concept (when one brief is decomposed into several PROJs, every sibling concept cites it) and never edit it; if it no longer holds, ask for a new revision via `beerfac_clarification`. The stakeholder confirmed it, usually without the PM who now runs concept being able to re-ask them: take its confirmed facts as given and skip the questions it answers. Its confirmed use cases and their concrete examples are the scenario source; they describe the current workflow and desired business result, not a future solution (if an older brief has none, ask only for the missing scenario context). For each of its open questions, first ask whether it has been answered since: a still-open one marked `Blocks concept? yes` is a stakeholder follow-up to report with its owner, and no direction is selected until it is resolved; non-blocking ones carry into `Risks And Trade-Offs`. If the PM's direction would contradict the brief (for example, widen a non-goal), flag it as needing the problem owner instead of overriding it silently.

## Opening

The first iteration of a concept opens possibilities before it closes them: run it right after clarification, before scope, appetite, or any recommendation; nothing may narrow the space before it. The seed usually arrives with a solution already implied; treat that solution as one option, not the default.

Present 3-6 ways to get the confirmed job done that differ in kind, not variants of one idea; a deliberate combination of two counts as its own option. Draw from the classes that apply: change the existing product or workflow instead of adding to it; a process, policy, or content change with no software; buy, integrate, or reuse an existing tool; a manual or concierge version; a full product feature; automation; doing nothing (and what that costs). Include at least one option that breaks a stated constraint, to expose which constraints are real.

Span the whole range, from options attached to the current product state (an existing screen, module, setting or workflow, extended or reconfigured) to options that bring something new to the system: a new module, a new screen, or a new way to interact with it (a new channel, notification, device, integration or automation). Do not drop an option only because it does not fit today's structure, and take a new-module or new-screen idea the user proposes as seriously as an extension; name for each what it would add to the product, so Exploration can weigh it. For each: the idea in one line, what it bets on, and what choosing it would teach us. Do not rank, recommend, or prune for feasibility yet.

Example, seed "make onboarding more self-service": A) a guided wizard, B) an AI chat assistant, C) both — the wizard with the chat as help along the way; and, from other classes, D) remove onboarding steps through smart defaults and data import, E) keep human onboarding but let users book and prepare it themselves. An interaction approach like wizard versus chat is a product-level option here; which container hosts it (page, modal, sidepanel) stays with `beerfac_wireframing`.

Then ask the user which options to keep alive, merge, or add. The survivors carry into [Exploration](references/scope.md#exploration); the dropped ones go to the [direction log](references/scope.md#direction-log). Skip opening only when the user explicitly states the solution is fixed; record that and why in the direction log.

Later iterations (changes after user review, beerfac_concept-sync, revising an approved concept) do not reopen the space unless the problem framing changed or the user asks.

After comparing alternatives, ask whether the owner wants a quick win or a thorough solution. Explain what each fixes, what remains and the likely costs. Record the decision in Selected Direction. A quick win still needs every compact eligibility check.

## Concept Document

Use the [template and question format](references/concept-template.md) for both draft and final concept.

The template is the output contract: downstream skills must be able to proceed from it without repeating discovery. Keep it product-level and decision-rich, written from the user's side; no PRDs, architecture, or implementation plan. Cap: 150 lines, not counting fenced blocks (sketches and diagrams); cut while over it, never by removing scope, success criteria or constraints.

1. **Present** the feature concept from the draft in template order, scaled to complexity; ask for approval after each section when the concept is large or nuanced. Describe the experience on every UI the solution touches, with [sketches](references/sketches.md) for the screens it adds or changes. Do not over-specify implementation.
2. **Choose the track.** For in-repo builds only, run the [compact track](references/compact-track.md) fit gate and get the user's confirmation; any failed criterion keeps the full track. On the compact track also write the PRD and architecture as that file says.
3. **Finish** the concept and the direction log: set `Delivery track` to `full pipeline (in-repo build)` by default, or `discovery (Linear handoff)` when the user says the PRD goes to an external developer; run the [Self-Review](references/concept-template.md#self-review); commit with `feat(PROJ-<X>): add concept for <theme>`. Status stays `Draft` until the [user review](#user-review-and-transition). Git is optional on the discovery track: without a repository, skip the commits (or suggest an optional `git init` for a history of concept and mockup iterations); the file itself is the durable artifact.

## Automatic Cross-Review

In a PROJ, save review findings to `1_concept/findings.json` through `factory findings`; status updates stay in that file. For a free-standing review outside a PROJ structure, report findings without saving a file. The compact track runs its own combined review instead ([compact track](references/compact-track.md)).

Immediately after saving the concept, check the cap and invoke `beerfac_cross-review` in the same turn, before user review or transition: never end the turn with an offer to run it later, ask whether to run it, or wait for approval.

```bash
[ "$(awk '/^```/ { f = !f; next } !f' <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md | wc -l)" -le 150 ] || echo "concept over 150 lines (fenced blocks not counted) — cut before cross-review"
```

While over the cap, cut ([Concept Document](#concept-document)) and do not proceed to cross-review. Supply everything that establishes as-is truth for the concept:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review concept <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md \
    <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-direction-log.md \
  --ground-truth <projects>/PROJ-<X>-<theme>/0_context/existing-state.md \
    docs/PRODUCT.md \
<!-- only:claude,codex -->
  --author-provider <current-writer> --round 1
<!-- /only -->
<!-- only:antigravity -->
  --author-provider antigravity --author-model "<session-model>" --round 1
<!-- /only -->
```

Drop any path that does not exist — the script fails on a missing file, and on the discovery track most of these may be absent. The grounding check ("claims about the existing product agree with the supplied context") is only as good as what you supply: with no ground truth at all, say so to the user rather than presenting the result as a grounded review. Follow `beerfac_cross-review`'s automatic reconcile/re-review loop through round 3 while findings of any severity remain; stop early when clean. Escalate remaining Critical/High findings before transition. Ask only for unresolved product decisions. Additional manually requested rounds have no limit.

## User Review And Transition

Ask:

> "Concept written and committed to `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md`. Automatic cross-review is complete. Please review the concept before we continue. Let me know if you want to make any changes."

Apply requested changes, run the Self-Review again, then automatically run cross-review on the revised concept in the same turn before presenting it again. Proceed only after user approval: change Status from `Draft` to `Approved concept` and commit. Then hand off in a new session ([Session Boundary](#session-boundary)):

- Compact track → `beerfac_4-dev` ([compact track](references/compact-track.md#handoff)).
- UI feature → `beerfac_wireframing`; with `Candidate Directions`, include the instruction to prototype each candidate.
- Pure backend/API → `beerfac_write-prd`.
- A PROJ that depends on an uncreated or unapproved sibling gets the next step "wait for PROJ-<N>": create or approve that prerequisite first.
- For a multi-PROJ map, the next approved PROJ gets its own concept session, in dependency order; later skills also run per PROJ.
