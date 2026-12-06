---
name: beerfac_concept
description: "Turn a feature idea, problem or supplied brief into one approved solution-design document: find the root cause through an interview, open the solution space before converging, grill the picked direction, describe the solution and what it changes for the user on every UI it touches, with rough sketches. Hand off to beerfac_wireframing or beerfac_write-prd, or, for a small bounded change on the compact track, also write the PRD and architecture and hand off to beerfac_plan-implementation."
---

# Concept: From Idea To Feature Concept

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Every artifact path below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ. Commit artifacts there (`git -C <projects> …`), apart from the code.

## Session Boundary

Finish this skill's checks, cross-review and user review in this session, then stop: do not start another producing skill (`/compact` is not a new session). End with a copyable start prompt naming the next skill, the PROJ, its input artifact paths and any blockers; when blocked, name the owning skill and issue instead of claiming readiness. The [draft concept](#draft-concept) is the session's memory; write no separate context file.

**Resume.** A concept with Status `Draft` is resumed, not restarted: read it and its direction log, take `Not Yet Specified` and the open `## Open Questions` as the remaining design tree, and continue at the first unfinished checklist item.

## Purpose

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
- Wave plans, tasks, tests, file ownership, production code → `beerfac_plan-implementation`, `beerfac_implementing`.

## Interview Rules

<HARD-GATE>
Do NOT write code, scaffold a project, edit production files, or create a wave plan until you have presented a feature concept and the user has approved it. Never invoke beerfac_plan-implementation, beerfac_architecture, beerfac_implementing, QA, documentation or any other implementation skill from concept, not even after approval: the concept ends at the handoff.
</HARD-GATE>

<HARD-GATE>
Do NOT fill gaps with assumptions. If you catch yourself thinking "I assume the user means X", ask the user instead. Probable is not certain.
</HARD-GATE>

<HARD-GATE>
A vague "yes" is not clarification. An answer only counts when it points at one concrete decision. "Yes" (or "yes to Q1-Q3") to a numbered question whose recommended answer you stated is concrete: it accepts that recommendation. "Yes", "looks fine", "should work", "probably", "I think so", or "mostly" given to a whole section, a summary, or a question without a stated recommendation are non-answers. Re-ask with specific alternatives.
</HARD-GATE>

**Rounds.** Ask in numbered rounds: every question you can ask now in one message, each with your recommended answer, then wait. Word each question so that "yes" accepts your recommendation; prefer multiple-choice when helpful, open-ended when options would bias useful context. In the text the user reads, call a question by its title, not only by its number or `Q-<X>-<nn>` ID. The [root-cause interview](references/root-cause-interview.md), the [Clarifying Questions](#clarifying-questions) and the [Closing Round](#closing-round) all use this format:

```
❓ **Q1** - **<title>**: <question, with choices when they help>

➡️ <your recommended answer and why>
```

**Facts are yours, decisions are the user's.** Look up anything the docs or code can answer (or send a read-only search or [research](#research) subagent) instead of asking; only questions downstream of that lookup wait. Never answer the user's side of a decision yourself.

**Open Questions instead of blocking.** A question the user cannot answer now, because it needs someone else, a prototype or a task first, becomes an `## Open Questions` item with its `via:` ([format](#open-questions)) instead of blocking the round. Do not push the user to decide questions whose answers they do not have yet.

## Checklist

Before the first item, without asking, run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects pull`: it fast-forwards the repository that holds the projects folder, so that the PROJs others opened are there before anything is read or numbered. Exit 1 means the pull failed (offline, diverged branch): show its message and let the user decide whether to continue on the local state; allocate no new PROJ number until that is settled.

Create a task for each item and complete them in order:

1. **Explore project context** - [Project Context](#project-context).
2. **Clarify the problem** - [Clarification](#clarification): the root-cause interview, then the problem statement the user confirms.
3. **Open the solution space** - [Opening](#opening).
4. **Cut the PROJ** - [Project Decomposition Gate](#project-decomposition-gate): the split, the discovery-size check, the user's approval, then the PROJ number, folder and state.
5. **Write the draft** - [Draft Concept](#draft-concept) and [Direction Log](#direction-log); commit.
6. **Question rounds on problem and scope** - [Clarifying Questions](#clarifying-questions), until the design tree's frontier is empty.
7. **Converge on a direction** - [Exploration](#exploration).
8. **Grill the chosen direction** - [Closing Round](#closing-round), ending with the clarity question.
9. **Present, choose the track, write and self-review** - [Concept Document](#concept-document); commit.
10. **Automatic cross-review** - [Automatic Cross-Review](#automatic-cross-review).
11. **User review and handoff** - [User Review And Transition](#user-review-and-transition).

## Project Context

Spawn one read-only search subagent with this question list and keep only its ≤300-token answer in this context:

- which personas and roles (`docs/PRODUCT.md`, `docs/GLOSSARY.md` if present) the seed concerns;
- existing behavior that already covers part of the need, with file references;
- the project's fronts and contract, tenancy and security rules (`docs/ARCHITECTURE.md`, `docs/GUIDELINES.md`, the security guidelines);
- the current state of the systems the seed touches from the system docs, when `bash @SKILLS_HOME@/beerfac_factory/scripts/factory config FACTORY_DOCS_DIR` prints a folder;
- current routes/screens, components and registry (`docs/components.md`), API/schema entry points, deployment constraints (runtime, storage, env vars, cron, serverless limits);
- PROJs that touch the same area (`<projects>/PROJ-*/1_concept/*-concept.md` titles + Scope sections only) and recent commits touching the area.

<!-- only:claude -->
Use the `Explore` agent type.
<!-- /only -->
<!-- only:codex -->
Use `spawn_agent` with `agent_type: "explorer"`.
<!-- /only -->
<!-- only:antigravity -->
Use the built-in `research` subagent via `invoke_subagent`.
<!-- /only -->

The concept session itself reads only `docs/PRODUCT.md`, the seed of a `planned` PROJ (`0_context/seed.md`), and the stakeholder brief if one exists. Never read `docs/TECHNICAL.md`, `docs/PROJECT.md` or `docs/architecture/*` whole.

**Discovery track.** Write the project-context answer to `0_context/existing-state.md` for later skills once the PROJ folder exists (step 4). When the work extends an existing product and no codebase is there to scan, capture its as-is state instead or in addition (greenfield skips this): ask what exists and record only what the user confirms or a reference clearly shows (you may fetch provided URLs and read screenshots). Write it to `<projects>/PROJ-<X>-<theme>/0_context/existing-state.md`, with references in `0_context/references/`, in these sections: `## Existing Product / Surfaces` (URLs, screenshots), `## Design System / Brand` (Figma/Storybook/styleguide, colors, fonts, components to reuse), `## Domain Vocabulary` (term, meaning, do-not-rename spelling), `## Existing Constraints And Invariants`, `## Open Questions About The Existing State`. Name it in the concept's `Project Context` as the as-is source; wireframing, prototyping and the handoff package read it.

## Clarification

Treat the seed as a symptom: its idea is one candidate answer to a problem nobody has written down yet. The first result of the whole skill is the **job and the problem**, carved out so sharply that everything after it can be checked against them:

- **Job to be done:** `When <situation>, <who> wants <goal>, so that <benefit>.` One job per PROJ, in the user's terms, with no product, screen or feature in it. Two jobs that do not share a situation and a benefit are a [decomposition](#project-decomposition-gate) signal; a stakeholder brief's job is taken over in its wording.
- **Problem:** what stops them from getting the job done today, in one or two sentences, with no solution in it ("there is no X" is a missing solution, not a problem; say what goes wrong without X).
- **Goal:** what is true when the job gets done well, in the job's terms (the measurable signals go to `Success Criteria`).

Find them with the [root-cause interview](references/root-cause-interview.md), which also writes the root cause. Also establish the problem owner (and deputy if relevant), current pain, outcome/adoption/guardrail success factors with known baselines and targets, non-goals, and constraints; what no source covers you propose yourself in the same rounds (a baseline or target nobody knows is left out or recorded as an assumption, not asked for again). They land in `Problem And Goal`, `Success Criteria`, `Out Of Scope` and `Data, Permissions, And Constraints`. Keep success factors in business terms; measurement implementation belongs later. Do not choose scope, solution direction, UI, or technology in this pass.

**Stakeholder brief.** A brief from `beerfac_clarification` (1a, `<projects>/_clarification/<slug>-stakeholder_brief.md`) or another user-provided clarification artifact is the source for whatever it covers; no separate brief file or gate record is required. Record its path or link in the concept (when one brief is decomposed into several PROJs, every sibling concept cites it) and never edit it; if it no longer holds, ask for a new revision via `beerfac_clarification`. The stakeholder confirmed it, usually without the PM who now runs concept being able to re-ask them: take its confirmed facts as given and skip the questions it answers. Its confirmed use cases and their concrete examples are the scenario source; they describe the current workflow and desired business result, not a future solution (if an older brief has none, ask only for the missing scenario context). For each of its open questions, first ask whether it has been answered since: a still-open one marked `Blocks concept? yes` is a stakeholder follow-up to report with its owner, and no direction is selected until it is resolved; non-blocking ones carry into `Risks And Trade-Offs`. If the PM's direction would contradict the brief (for example, widen a non-goal), flag it as needing the problem owner instead of overriding it silently.

## Opening

The first iteration of a concept opens possibilities before it closes them: run it right after clarification, before scope, appetite, or any recommendation; nothing may narrow the space before it. The seed usually arrives with a solution already implied; treat that solution as one option, not the default.

Present 3-6 ways to get the confirmed job done that differ in kind, not variants of one idea; a deliberate combination of two counts as its own option. Draw from the classes that apply: change the existing product or workflow instead of adding to it; a process, policy, or content change with no software; buy, integrate, or reuse an existing tool; a manual or concierge version; a full product feature; automation; doing nothing (and what that costs). Include at least one option that breaks a stated constraint, to expose which constraints are real.

Span the whole range, from options attached to the current product state (an existing screen, module, setting or workflow, extended or reconfigured) to options that bring something new to the system: a new module, a new screen, or a new way to interact with it (a new channel, notification, device, integration or automation). Do not drop an option only because it does not fit today's structure, and take a new-module or new-screen idea the user proposes as seriously as an extension; name for each what it would add to the product, so Exploration can weigh it. For each: the idea in one line, what it bets on, and what choosing it would teach us. Do not rank, recommend, or prune for feasibility yet.

Example, seed "make onboarding more self-service": A) a guided wizard, B) an AI chat assistant, C) both — the wizard with the chat as help along the way; and, from other classes, D) remove onboarding steps through smart defaults and data import, E) keep human onboarding but let users book and prepare it themselves. An interaction approach like wizard versus chat is a product-level option here; which container hosts it (page, modal, sidepanel) stays with `beerfac_wireframing`.

Then ask the user which options to keep alive, merge, or add. The survivors carry into [Exploration](#exploration); the dropped ones go to the [direction log](#direction-log). Skip opening only when the user explicitly states the solution is fixed; record that and why in the direction log.

Later iterations (changes after user review, beerfac_concept-sync, revising an approved concept) do not reopen the space unless the problem framing changed or the user asks.

## Project Decomposition Gate

Concept owns product boundaries; PRDs split behavior inside a PROJ and waves split implementation order, so neither can fix a wrong project cut. Split by distinct user outcomes, not by a proposed solution's parts.

Split into multiple PROJs when two or more hold:

- Independent user goals that can ship, test, or be adopted separately.
- Different subsystems with different owners, risk profiles, data models, or rollout paths.
- Foundation/enabling work mixed with user-facing workflows.
- Multiple audiences whose success criteria differ materially.
- Several PRDs with weak dependencies between them.
- Separate UI exploration paths, such as admin tooling plus end-user workflow.
- A risky or unknown piece that should be isolated first.
- MVP-critical work mixed with expansion, automation, analytics, migration, support tooling, or polish.

Skip the split only for one coherent user outcome, one main audience, and one downstream path. Do not decompose only because a feature is complex; keep one PROJ when the pieces must be designed, shipped, and validated together to create user value.

**A `planned` PROJ.** If the seed is a PROJ that already exists as `planned` (`bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects list`; `beerfac_product-vision` or a hand-written `0_context/seed.md` opened it), the cut and the PROJ number are already decided there: take its seed's user outcome and boundaries and its `Depends on` as given. Only decompose further if this single PROJ turns out to be more than one; each further one becomes its own `planned` PROJ (**After approval** below).

If the seed is too broad, stop detailed questioning and propose a map, using temporary labels until approval:

```markdown
This seed looks larger than one PROJ. I recommend splitting it into:

1. PROJ-A candidate: <theme>
   - User value:
   - Scope:
   - Explicitly not included:
   - Depends on:
   - Suggested downstream path: beerfac_wireframing | beerfac_write-prd

2. PROJ-B candidate: <theme>
   - (same fields)

Recommended first PROJ: <theme>, because <reason>.
```

Ask: "Does this project split match your intent, or should any of these be merged, removed, renamed, or reordered?"

**Discovery-size check.** A second, separate question: can this one PROJ's concept be decided in one session? Splitting by user outcome does not help when one coherent outcome is still unclear: the root cause holds, but several decisions hang on facts nobody has yet (a stakeholder, a vendor answer, a measurement), or the design tree is too wide to settle in one sitting. Then plan the concept over several sessions instead of forcing it: name the destination (the confirmed problem statement and the boundary), keep the open decisions in the [draft](#draft-concept), and end each session at a clean point with a resume prompt for `beerfac_concept` on the same PROJ (see [Session Boundary](#session-boundary)). Settle one cluster of decisions per session. When the way is already clear, skip this.

**After approval.** Get the user's explicit approval for one PROJ or the multi-PROJ map before the question rounds. Only then:

- **Number and theme.** A `planned` PROJ keeps its number and folder; otherwise `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects next` prints the next free number, read from the PROJ folders (pulled before the first item). Agree on a kebab-case theme.
- **Folder and state.** Create `<projects>/PROJ-<X>-<theme>/1_concept/`, then run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state init <X> <theme>`: every PROJ folder carries a `state.json`, and a new one starts with the project status `concept`. A PROJ that was `planned` has its file already: set `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .lifecycle concept`. Record the PROJs this one waits for, if any: `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .depends_on '["PROJ-<N>"]'`. The run stays `CP1:pending`; only the Step 5 checkpoint subskill may approve it.
- **The rest of a split.** Each PROJ of the approved map that is not written now gets its folder too, with `0_context/seed.md` (user outcome, boundaries) and `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state init <N> <theme> planned`. Ask whether to write only the first concept or all of them; they are written one at a time in dependency order ([handoff](#user-review-and-transition)).
- **Decomposition Context.** Each concept fills it: original seed, approved map, this PROJ's role, siblings and boundaries, dependencies and order, scope assigned elsewhere. If the user rejects decomposition, record why the broader scope is acceptable as one PROJ under `Risks And Trade-Offs`.

## Draft Concept

Write the draft as soon as the PROJ folder exists, so that no decision lives only in the chat (a `/compact`, a crash or the next session would lose it): the [template](#template) with Status `Draft`, filled with what is settled (feature seed, decomposition context, problem and goal, root cause), and the [direction log](#direction-log) with the dropped Opening options. Grow both after every round; a section with nothing settled yet stays empty. Put each decision in exactly one place: its section in the concept, or the direction log once it is dropped or superseded. Commit the draft when it is created and before the session ends (`docs(PROJ-<X>): draft concept for <theme>`). If the user abandons the PROJ, set `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .lifecycle dropped` and log why in the direction log.

**Not Yet Specified.** While the draft is open it carries one extra section, `## Not Yet Specified`, right before `## Open Questions`: in-scope areas you can see coming but cannot yet phrase as a precise question, written as loosely as you can see them. Fog or question? The test is whether you can state the question precisely now, not whether you can answer it now: a sharp question, even a blocked one, is an `## Open Questions` item; an area you cannot phrase yet stays in `Not Yet Specified`. Do not cut it into question-sized pieces early: one area may become several questions, or none. It only holds work inside the boundary; what lies beyond it is `Out Of Scope`. The approved concept has no `Not Yet Specified` section: by then every area has become a question, a decision, or `Later` / `Out Of Scope`.

### Direction Log

Every option that leaves the funnel (a dropped Opening option, a dropped candidate, a superseded decision) lands in `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-direction-log.md` with its reason, in the same edit that removes it from the concept; it never lingers in the working artifacts. The log is append-only and written by beerfac_concept, `beerfac_wireframing`, `beerfac_prototyping`, and `beerfac_concept-sync`, which also read it so a dropped option is not proposed again without new information. Requirements, beerfac_review-reconcile, architecture, planning, execution, and `beerfac_handoff-package` never read it. A dropped candidate's prototype folder moves to `1d_prototypes/_dropped/`, which the same later stages ignore; the wireframe comparison in `layout-exploration.html` stays as the record and only `beerfac_prototyping` reads it.

```markdown
# PROJ-<X> Direction Log - <theme>

Dropped directions and superseded decisions. Not input for requirements, architecture, planning, or handoff.

## <date> - <beerfac_concept | stakeholder | beerfac_wireframing | beerfac_prototyping | beerfac_concept-sync>
- Dropped: <option> - <one-line summary>
- Reason: <why, in the user's or stakeholder's terms>
- Evidence: <path under `_dropped/`, or none>
- Still live: <remaining candidates, or the selected direction>
```

A decision later replaced during mockup iteration is logged the same way, with `Was`, `Now`, and `Reason` instead of `Dropped`.

## Clarifying Questions

Grill the problem and the scope until you and the user share one understanding. Map the open decisions as a **design tree**: every decision branches into the ones that hang off it. The frontier is every open decision whose prerequisites are settled; ask the whole frontier as one [round](#interview-rules). A question that depends on another still open in this round waits for a later one.

Seed the tree with what the project, the project-context answer and the clarification source leave open, not all up front:

- **Required:** feature seed; primary users and concrete scenarios; current workflow or pain; success criteria as observable or measurable signals (outcomes, adoption, guardrails, baselines, targets); scope (in, out, later), without silently changing clarified non-goals; project boundary; constraints (technical, data, auth, privacy, compliance, mobile/desktop, timeline, operational, deployment).
- **Conditional, only when relevant:** data ownership (created, read, updated, deleted, imported, exported, retained); permissions by role; failure handling for external services, database, uploads, model calls, background tasks; consequential edge cases or exceptions that could change direction or scope; migration or compatibility for existing users, data, APIs, URLs, settings, integrations; auditability (logs, history, approvals, rollback); shareability and deep links; volume and performance (counts, sizes, traffic, latency, concurrency); internationalization and time zones.
- **Implementation success, product level only:** what makes the delivered feature feel successful to users and stakeholders; what must stay true about the existing product; which constraints would make an otherwise correct implementation unacceptable; which operational failures must be avoided or handled gracefully; which downstream artifact needs special attention. Record answers as success conditions, constraints, risks, or handoff notes — never as a technical design.
- **Shaping, to choose a direction rather than inflate scope (YAGNI):** concept emphasis (MVP slice, UX, feasibility, decomposition, risk reduction), implementation appetite (tactical change, solid MVP, extensible foundation, high polish), risk tolerance (conservative, balanced, experimental), decision priority (speed, correctness, UX, maintainability, cost, compliance, extensibility).

After every round, write what it settled into the draft concept (the section it belongs to, or `Assumptions Confirmed`), turn an area in `Not Yet Specified` that became sharp into a question, and move what turned out to lie past the boundary to `Out Of Scope`.

**Product terms** are sharpened as ambiguities surface, not as a separate round: propose one canonical term for a fuzzy or overloaded one ("the Customer or the User?"); call out conflicts with `docs/PRODUCT.md`, `0_context/existing-state.md` (Domain Vocabulary), or earlier answers immediately; invent borderline scenarios ("does X count as Y?") and make the user decide; in a brownfield repo, check stated behavior against the code and surface mismatches. Write each settled term or scenario into `Key Terms And Disputed Scenarios` right away, free of implementation detail — no `GLOSSARY.md`, no technical ADRs.

### Research

Research is for facts from outside the working directory that a decision waits on: current, niche, regulated or unfamiliar technical or domain context, a third-party API, a vendor's terms. Phrase each as one precise question and give it to its own subagent with a fresh context (several run in parallel), and keep asking the rest of the frontier meanwhile; only the questions downstream of it wait. The subagent returns the answer with its sources; record the fact where the decision that needed it lands, citing the source. A research question still unanswered at the end of the session becomes an `## Open Questions` item with `via: research`.

## Exploration

Converge from the options kept alive in [Opening](#opening), with what the rounds settled, so the first plausible idea does not win by inertia; do not quietly fall back to the seed's implied solution. When stuck, pivot internally through 3-5 lenses (UX, feasibility, existing-system fit, data ownership, security/privacy, operations, edge cases, cost/latency/runtime, extensibility, what is not being built) — not as a questionnaire. For UI features, identify UI tensions for `beerfac_wireframing`; never choose the container.

Then propose 2-3 approaches, each with what it is, best fit, trade-offs, scope impact, and main risks, compared in one table on: gets the job done and solves the root cause (fully / partly), personas served, fronts touched, compatibility risk for existing contracts, security and tenancy, offline behavior where clients work offline, effort, and reversibility (rules from `docs/ARCHITECTURE.md`, `docs/GUIDELINES.md` and the security guidelines). Always keep the smallest possible change (configuration, process, documentation or an existing feature) in the comparison, and when a survivor introduces a new module, screen or way to interact, compare what it adds to the product (new surface to learn, maintain and support) against what it solves, not only its effort. Lead with your recommendation and why, accounting for project context, goals, success criteria, constraints, and out-of-scope boundaries.

**Decide by prototype.** For a UI feature, the user may keep two or more approaches open instead of choosing one here (each one costs a prototype, so rarely more than three), so that the choice is made on wireframes and prototypes. Record them under `Candidate Directions` in place of `Selected Direction`, each with what it is, what it bets on, scope impact, and main risks; everything else in the concept (problem, users, success criteria, scope boundary, constraints) must hold for every candidate, with per-candidate differences noted inline. A pure backend/API feature has no prototype step and must select one direction here. The set narrows stage by stage: the user may cut it again inside concept (for example after discussing it with the stakeholder), `beerfac_wireframing` may carry several forward, and `beerfac_prototyping` ends with one. While beerfac_concept runs, `Candidate Directions` holds only the live set. From `beerfac_wireframing` on, `layout-decision.md` defines the live set; the concept's `Candidate Directions` stays as beerfac_concept left it until `beerfac_concept-sync` collapses it to the selected direction, and no later stage treats it as the live set.

## Closing Round

The design tree is empty when every branch was visited and nothing is silently assumed. The closing round grills the chosen direction (or the candidates) and checks the second half in one last [round](#interview-rules):

- **Assumptions:** every assumption you made that the user has not confirmed yet, one question each, with your reading as the recommendation ("I read X as Y; yes?"). Confirmed inputs (stated by the user or found in the project) are not asked again.
- **Devil's advocate:** 3-5 weaknesses or tensions of the chosen direction, for example an undefined threshold behind "fast", a support recovery path excluded by out-of-scope, concurrent edits without conflict behavior, or durable background work on a serverless target. Each question offers: resolve it (how), or accept it as a conscious risk (it goes to `Risks And Trade-Offs`).

An answer that shows the direction no longer solves the confirmed problem sends you back to [Exploration](#exploration); a correction or a resolution that opens new decisions sends you back to [Clarifying Questions](#clarifying-questions), not into silent re-derivation. When the round is settled and written into the draft, ask exactly: "From your perspective, is everything now clear, or are there still unclear or open points?" Only an unambiguous answer ("everything is clear", "nothing is unclear anymore") lets you proceed; anything vague or partial sends you back to clarification.

## Concept Document

The template is the output contract: downstream skills must be able to proceed from it without repeating discovery. Keep it product-level and decision-rich, written from the user's side; no PRDs, architecture, or implementation plan. Cap: 150 lines, not counting fenced blocks (sketches and diagrams); cut while over it, never by removing scope, success criteria or constraints.

1. **Present** the feature concept from the draft in template order, scaled to complexity; ask for approval after each section when the concept is large or nuanced. Describe the experience on every UI the solution touches, with [sketches](references/sketches.md) for the screens it adds or changes. Do not over-specify implementation.
2. **Choose the track.** Run the [compact track](references/compact-track.md) fit gate and get the user's confirmation; any failed criterion keeps the full track. On the compact track also write the PRD and architecture as that file says.
3. **Finish** the concept and the direction log: set `Delivery track` to `full pipeline (in-repo build)` by default, or `discovery (Linear handoff)` when the user says the PRD goes to an external developer; run the [Self-Review](#self-review); commit with `feat(PROJ-<X>): add concept for <theme>`. Status stays `Draft` until the [user review](#user-review-and-transition). Git is optional on the discovery track: without a repository, skip the commits (or suggest an optional `git init` for a history of concept and mockup iterations); the file itself is the durable artifact.

### Template

```markdown
# PROJ-<X> Concept - <theme>

## Status
Approved concept

## Feature Seed

## Decomposition Context
- Original broader seed:
- Approved project map:
- This PROJ's role:
- Sibling PROJs:
- Depends on:
- Blocks:
- Scope intentionally assigned to another PROJ:

## Project Context
- Existing system:
- As-is reference (discovery track): `0_context/existing-state.md` if captured
- Relevant constraints:
- Prior related specs:
- Clarification brief: <path | captured in this concept>; problem owner / deputy: <if known>

## Problem And Goal
- **Job to be done:** When <situation>, <who> wants <goal>, so that <benefit>.
- **Problem:** <what stops them today; no solution in it>
- **Goal:** <what is true when the job gets done well>

## Root Cause
<the "why" chain from symptom to cause, each step with its source (seed, brief, what the user said, code path, doc) or visibly marked as a guess>

## Primary Users And Scenarios

## Current Workflow Or Pain

## Success Criteria

## Scope
### In Scope
### Out Of Scope
<the no-gos: what is deliberately left out>
### Later
<good ideas past this PROJ's boundary: they come back only as a new PROJ (or a new concept iteration), never as unfinished work of this one>

## Selected Direction
<open with an overview of the solution as a whole: what it is, its parts and how they fit, in plain words, before any persona>
<or `## Candidate Directions` with the live approaches when a UI feature decides by prototype; see [Exploration](#exploration)>

## Experience Per UI
<for each UI the solution touches (for example web, desktop, mobile, emails and notifications): who uses it, what changes for them, and what they see and do, step by step; a breadboard and a fat-marker sketch per added or changed screen (references/sketches.md). "None" only for a change no user sees>

## Key Behaviors And Flows

## Data, Permissions, And Constraints

## Key Terms And Disputed Scenarios
- <term>: <definition in one sentence; what counts, what does not>
- <borderline scenario> → <agreed outcome and why>

## Error Handling And Edge Cases

## High-Level Implementation Success
- User/stakeholder success:
- Product constraints:
- Operational constraints:
- Existing behavior to preserve:
- Downstream attention needed:

## Handoff Readiness
- Delivery track: full pipeline (in-repo build) | discovery (Linear handoff)

## Direction Log
Dropped options and superseded decisions: `PROJ-<X>-direction-log.md`. Not input for later stages.

## Assumptions Confirmed

## Open Questions
<unresolved product decisions as `- [ ] Q-<X>-<nn> · ask: <role> · via: <how> · <question>` items (`via:` optional); the line `None.` when there are none>

## Risks And Trade-Offs

## Rabbit Holes
| Detail that could blow up the effort | How the design avoids it |
|---|---|

## Testing Focus

## Next Step
- UI feature: beerfac_wireframing
- Backend/API feature: beerfac_write-prd
- Compact track: beerfac_plan-implementation
```

### Open Questions

Write every unresolved product decision as one item of the `## Open Questions` block, so that nobody has to guess what is still open. Item format: `- [ ] Q-<X>-<nn> · ask: <role> · <question>`; the separator is the middle dot U+00B7 with one space on each side, `<nn>` has at least two digits starting at `01`, and `<role>` is exactly one of `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security`, `ops`. Add the optional field `· via: <how> ·` after the role to say how the question gets resolved, one of `research` (a fact a subagent can look up outside the repo), `prototype` (a reaction to a rough artifact; on the full track `beerfac_wireframing` or `beerfac_prototyping` takes it), `grill` (a conversation with the role that decides) or `task` (work that must happen first, such as access or a data export, before anyone can decide). IDs are unique within the PROJ, never reused and never deleted; an answered question becomes `- [x] <same line> · answered: YYYY-MM-DD · ref: <path#anchor | Q-<X>-<nn> | https URL | withdrawn>`. Use the single line `None.` for an empty block. The lines count toward the cap.

### Self-Review

Before the user reviews it, check the written concept and fix issues inline; ask the user when a fix needs unconfirmed information:

1. **Placeholders:** no `TBD`, `TODO`, empty sections, or vague words standing in for decisions, and no [`Not Yet Specified`](#draft-concept) section left. `Candidate Directions` is the one allowed open decision ([Exploration](#exploration)).
2. **Consistency:** direction, scope, users, success criteria, and risks do not contradict each other, and each traces back to the job: the direction gets it done, every in-scope item serves it, every success criterion measures it.
3. **Job and problem:** `Problem And Goal` opens with exactly one `Job to be done` in the `When …, … wants …, so that ….` form and one `Problem`, neither naming a product, screen or feature; a reader who sees only these two lines knows what the PROJ is for.
4. **Scope:** focused enough for one PROJ, or decomposed with map, siblings, dependencies, and excluded sibling scope documented; `Later` holds nothing this PROJ still needs to reach its success criteria.
5. **Ambiguity:** requirements cannot be read in materially different ways; key terms are defined and disputed scenarios settled.
6. **Coverage:** success criteria, out of scope, and users/scenarios are explicit; the [direction log](#direction-log) holds every dropped option; confirmed assumptions are recorded, unresolved ones not hidden.
7. **Contract:** every template section, including `Handoff Readiness`, `Root Cause` and `Experience Per UI`, is filled, within the cap.
8. **Boundary:** nothing from the [Boundary](#boundary) "does not own" list leaked in; implementation success reads as product constraints or risks, not technical design, and sketches stay rough.
9. **Experience:** every UI the solution touches is covered from the user's side, with the [sketches](references/sketches.md) for each added or changed screen, and the overview in `Selected Direction` comes before any persona detail.
10. **Gate:** run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory check concept <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md` with `--profile proj` (the template headings, plus a valid `## Open Questions` block and question IDs unique across the PROJ's documents; `--profile default` checks the headings only, for a concept outside a PROJ folder) and fix every error.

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

- Compact track → `beerfac_plan-implementation` ([compact track](references/compact-track.md#handoff)).
- UI feature → `beerfac_wireframing`; with `Candidate Directions`, include the instruction to prototype each candidate.
- Pure backend/API → `beerfac_write-prd`.
- A PROJ that depends on an uncreated or unapproved sibling gets the next step "wait for PROJ-<N>": create or approve that prerequisite first.
- For a multi-PROJ map, the next approved PROJ gets its own concept session, in dependency order; later skills also run per PROJ.
