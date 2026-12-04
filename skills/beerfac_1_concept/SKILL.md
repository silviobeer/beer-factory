---
name: beerfac_concept
description: "Turn a feature idea, problem or supplied brief into one approved solution-design document: find the root cause through an interview, open the solution space before converging, grill the picked direction, describe the solution and what it changes for the user on every UI it touches, with rough sketches. Hand off to beerfac_wireframing or beerfac_requirements-engineer, or, for a small bounded change on the compact track, also write the PRD and architecture and hand off to beerfac_plan-implementation."
---

# Concept: From Idea To Feature Concept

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
artifacts rather than relying on chat history. Do not create a separate session-context file:
the [draft concept](#draft-concept) is the session's memory.
A concept may take more than one session (see the [discovery-size check](#project-decomposition-gate)).
When the PROJ's concept already exists with Status `Draft`, resume it instead of starting over: read the
draft and its direction log, recompute the design-tree frontier from `Not Yet Specified`, the open
`## Open Questions` items and the unfilled sections, and continue at the first unfinished checklist item.
If blocked, name the owning skill and issue in the prompt; do not claim readiness.
If the track is complete, report completion without inventing a next step.


## Purpose

Turn a feature idea, problem or stakeholder brief into one or more approved, buildable feature concepts at `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md` (the beerfac_guide Step 1 output). Each concept is the one document stakeholders review: a Shape Up style pitch with the problem and its root cause, the solution and what it changes for the user on every UI it touches (with rough sketches), rabbit holes and no-gos. This starts the PROJ pipeline: it fixes the PROJ number, theme slug, folder, scope boundary, assumptions, and first handoff. `beerfac_wireframing`, `beerfac_frontend-design`, `beerfac_prototyping`, `beerfac_requirements-engineer`, `beerfac_architecture`, `beerfac_plan-implementation`, `beerfac_implementing`, `beerfac_qa`, and `beerfac_documentation` all build on it, so each concept must be stable enough that nobody re-litigates the basic feature intent. Do not leave ambiguity unresolved because a later step exists.

Not free-form ideation and not wave planning. Work in three passes: **Clarification** finds the original problem behind the seed and establishes the users, success factors, non-goals, and constraints without choosing a solution; **Opening** widens the space of fundamentally different ways to solve that problem before anything narrows it; **Concept** decides the project boundary, converges on a direction, and fixes scope. A seed too broad for one PROJ is cut into separate PROJs with explicit dependencies first.

<HARD-GATE>
Do NOT invoke any implementation skill, write code, scaffold a project, edit production files, or create a wave plan until you have presented a feature concept and the user has approved it.
</HARD-GATE>

<HARD-GATE>
Do NOT fill gaps with assumptions. If you catch yourself thinking "I assume the user means X", ask the user instead. Probable is not certain.
</HARD-GATE>

<HARD-GATE>
A vague "yes" is not clarification. An answer only counts when it points at one concrete decision. "Yes" (or "yes to Q1-Q3") to a numbered question whose recommended answer you stated is concrete: it accepts that recommendation. "Yes", "looks fine", "should work", "probably", "I think so", or "mostly" given to a whole section, a summary, or a question without a stated recommendation are non-answers. Re-ask with specific alternatives.
</HARD-GATE>

Ask in numbered rounds as in [Clarifying Questions](#clarifying-questions), each question with your recommended answer; the [root-cause interview](references/root-cause-interview.md) does the same, starting from a chain you drafted yourself. Inspect the project instead of asking when it can answer. Prefer multiple-choice questions when helpful; ask open-ended when options would bias useful context.

## Boundary

Concept owns: feature intent, problem framing and root cause; primary users and real scenarios; current workflow or pain; business/product success criteria; scope (in, out, later); product-level constraints, dependencies, risks, and trade-offs; the solution's experience per UI: what each persona sees and does on every UI it touches, with rough [sketches](references/sketches.md); and the track: full pipeline (UI → `beerfac_wireframing`, pure backend/API → `beerfac_requirements-engineer`) or [compact](references/compact-track.md) (beerfac_concept also writes the PRD and architecture → `beerfac_plan-implementation`).

Concept does **not** own the following. When a question drifts there, record it as a downstream input, handoff note, or open decision instead of resolving it:

- UI container choice and interactive layout variants (sidepanel, modal, drawer, split view, wizard, dedicated page) → `beerfac_wireframing`; beerfac_concept's sketches stay rough.
- Visual design language, colors, typography, spacing, style → `beerfac_frontend-design`.
- Sitemap, detailed UI states, UI implementation handoff → `beerfac_prototyping`.
- User stories, acceptance criteria, detailed edge-case matrices → `beerfac_requirements-engineer` (on the compact track beerfac_concept writes the one PRD itself).
- Architecture, data model, API design, package choices, implementation strategy → `beerfac_architecture` (likewise on the compact track).
- Wave plans, tasks, tests, file ownership, production code → `beerfac_plan-implementation`, `beerfac_implementing`.

For UI features, beerfac_concept also records product vocabulary, required high-level states, content examples, and existing behavior to preserve.

## Checklist

Before the first item, without asking, run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects pull`: it fast-forwards the repository that holds the projects folder, so that the PROJs others opened are there before anything is read or numbered. Exit 1 means the pull failed (offline, diverged branch): show its message and let the user decide whether to continue on the local state; allocate no new PROJ number until that is settled.

Create a task for each item and complete them in order:

1. **Explore project context** - spawn one Explore agent (read-only) with the question list below and keep only its ≤300-token answer in this context: which personas and roles (`docs/PRODUCT.md`, `docs/GLOSSARY.md` if present) the seed concerns; existing behavior that already covers part of the need, with file references; the project's fronts and contract, tenancy and security rules (`docs/ARCHITECTURE.md`, `docs/GUIDELINES.md`, the security guidelines); the current state of the systems the seed touches from the system docs, when `bash @SKILLS_HOME@/beerfac_factory/scripts/factory config FACTORY_DOCS_DIR` prints a folder; current routes/screens, components and registry (`docs/components.md`), API/schema entry points, deployment constraints (runtime, storage, env vars, cron, serverless limits), PROJs that touch the same area (`<projects>/PROJ-*/1_concept/*-concept.md` titles + Scope sections only), recent commits touching the area. The concept session itself reads only `docs/PRODUCT.md`, the seed of a `planned` PROJ (`0_context/seed.md`), and the stakeholder brief if one exists. Never read `docs/TECHNICAL.md`, `docs/PROJECT.md` or `docs/architecture/*` whole. On the discovery track, write the answer to `0_context/existing-state.md` for later skills; for an existing product without a local codebase, run [Brownfield Context Intake](#brownfield-context-intake-discovery-track) instead or in addition.
2. **Clarify the problem** - see [Clarification](#clarification): the root-cause interview, then the problem statement the user confirms.
3. **Open the solution space** - see [Opening](#opening). First iteration only; nothing below may narrow the space before this step.
4. **Run the decomposition gate** - see [Project Decomposition Gate](#project-decomposition-gate), including the discovery-size check. If the seed is a PROJ that already exists as `planned` (`bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects list`; `beerfac_product-vision` or a hand-written `0_context/seed.md` opened it), the cut and the PROJ number are already decided there: take its seed's user outcome and boundaries and its `Depends on` as given. Only decompose further if this single PROJ turns out to be more than one — then open each further one as its own `planned` PROJ folder (steps 7 and 8).
5. **Approve project boundary** - explicit user approval for one PROJ or the multi-PROJ map before feature intake.
6. **Choose processing order** - for a multi-PROJ map, confirm whether to write only the first concept or all concepts in dependency order.
7. **Allocate PROJ-X and theme slug** - a `planned` PROJ keeps its number and folder; otherwise `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects next` prints the next free number, read from the PROJ folders (pulled before the first item). Agree on a kebab-case theme. Only after the boundary is approved.
8. **Create PROJ folder, state and draft concept** - create `<projects>/PROJ-<X>-<theme>/1_concept/`, then run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state init <X> <theme>`: every PROJ folder carries a `state.json`, and a new one starts with the project status `concept`. A PROJ that was `planned` has its file already: set `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .lifecycle concept`. Record the PROJs this one waits for, if any: `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .depends_on '["PROJ-<N>"]'`. A PROJ of an approved split that is not written now gets its folder too, with `0_context/seed.md` (user outcome, boundaries) and `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state init <N> <theme> planned`. Write captured brownfield context to `0_context/` now. Then write the [draft concept](#draft-concept) and the [direction log](#direction-log) with what is settled so far (the dropped Opening options go to the log), and commit. The run stays `CP1:pending`; only the Step 5 checkpoint subskill may approve it.
9. **Collect feature-concept intake** - see [Intake](#intake).
10. **Research if needed** - hand facts that decisions wait on to research subagents, see [Research](#research).
11. **Clarifying questions** - in rounds until the design tree in [Clarifying Questions](#clarifying-questions) is empty; write each settled decision into the draft when it is settled.
12. **Converge on approaches** - see [Exploration](#exploration), starting from the options kept alive in Opening.
13. **Closing round** - one last round of the design tree: the unconfirmed assumptions and the devil's-advocate weaknesses, then the clarity question; see [Closing Round](#closing-round).
14. **Present the feature concept** - in [template](#template) order, scaled to complexity, from the draft; ask for approval after each section when the concept is large or nuanced. Describe the experience on every UI the solution touches, with [sketches](references/sketches.md) for screens it adds or changes; name the existing screens they build on (look them up in the code). Do not over-specify implementation.
15. **Choose the track** - run the [compact track](references/compact-track.md) fit gate and get the user's confirmation; any failed criterion keeps the full track.
16. **Finish the concept doc, direction log, and self-review** - see [Concept Document](#concept-document), [Direction Log](#direction-log), and [Self-Review](#self-review); on the compact track also the PRD and architecture ([compact track](references/compact-track.md)); commit.
17. **Automatic cross-review** - see [Cross-Review](#automatic-cross-review); the compact track runs its own combined review instead.
18. **User reviews the written concept** - see [User Review And Transition](#user-review-and-transition); Status becomes `Approved concept` only on the user's approval.
19. **Repeat or transition** - next approved PROJ of the map, or hand off.

## Brownfield Context Intake (Discovery Track)

The discovery track usually has no codebase to scan. When the work extends something that already exists — a live product, design system, brand, domain vocabulary — capture it so it is not lost. Skip this for greenfield discovery and for the full in-repo pipeline (the repo scan covers it). Gather the references during context discovery, before the decomposition gate; write the files once the PROJ number and theme are approved (checklist step 7).

Ask what exists and gather: **existing surfaces** (live URLs or screenshots), **design system/brand** (Figma/Storybook/styleguide links, colors, fonts, component library, UI screenshot), **vocabulary** (domain terms that must not be renamed, with spelling), and **constraints and invariants** (rules, integrations, behaviors to preserve). You may fetch a provided URL and read provided screenshots; record only what the user confirms or a reference clearly shows.

Write to `<projects>/PROJ-<X>-<theme>/0_context/existing-state.md` (references in `0_context/references/`):

```markdown
# Existing State — PROJ-<X> <theme>

## Existing Product / Surfaces
- <URL or screenshot ref> — what it is, what it covers

## Design System / Brand
- Source: <Figma/Storybook/styleguide link or screenshot>
- Colors / fonts / spacing / radius conventions:
- Component library / patterns to reuse:

## Domain Vocabulary
| Term | Meaning | Notes (spelling, do-not-rename) |
|------|---------|---------------------------------|

## Existing Constraints And Invariants
- <rule / integration / behavior that must be preserved>

## Open Questions About The Existing State
- <anything unconfirmed>
```

`beerfac_wireframing` grounds layout exploration in it, `beerfac_prototyping` uses it in design-system mode (no `tailwind.config` on this track), and `beerfac_handoff-package` folds it into the package. Record in the concept's `Project Context` that it is the source of as-is truth.

## Clarification

Treat the seed as a symptom: its idea is one candidate answer to a problem nobody has written down yet. The first result of the whole skill is the **job and the problem**, carved out so sharply that everything after it can be checked against them:

- **Job to be done:** `When <situation>, <who> wants <goal>, so that <benefit>.` One job per PROJ, in the user's terms, with no product, screen or feature in it. Two jobs that do not share a situation and a benefit are a [decomposition](#project-decomposition-gate) signal; a stakeholder brief's job is taken over in its wording.
- **Problem:** what stops them from getting the job done today, in one or two sentences, with no solution in it ("there is no X" is a missing solution, not a problem; say what goes wrong without X).
- **Goal:** what is true when the job gets done well, in the job's terms (the measurable signals go to `Success Criteria`).

Find them with the [root-cause interview](references/root-cause-interview.md), which also writes the root cause. Before exploring solutions, also establish the problem owner (and deputy if relevant), current pain, outcome/adoption/guardrail success factors with known baselines and targets, non-goals, and constraints. Keep success factors in business terms; measurement implementation belongs later. Do not choose scope, solution direction, UI, or technology in this pass.

Use a stakeholder brief from `beerfac_clarification` (1a, `<projects>/_clarification/<slug>-stakeholder_brief.md`) or another user-provided clarification artifact as the source when it covers these points. Record its path or link in the concept and skip questions it answers. If no artifact exists, propose the missing points yourself in the same rounds (a baseline or target nobody knows is left out or recorded as an assumption, not asked for again) and preserve them in `Problem And Goal`, `Success Criteria`, `Out Of Scope` and `Data, Permissions, And Constraints`. Do not require a separate brief file or gate record.

A stakeholder brief from `beerfac_clarification` was confirmed by the stakeholder, usually without the PM who now runs concept being able to re-ask them:

- Take confirmed facts as given; do not ask the PM to re-confirm them.
- Reuse confirmed use cases and their concrete examples as the scenario source for intake. They describe the current workflow and desired business result; they do not select a future solution. If an older brief has none, ask only for the missing scenario context.
- For each open question, first ask whether it has been answered since. A still-open question marked `Blocks concept? yes` is a stakeholder follow-up: report it with its owner and do not select a direction until it is resolved. Non-blocking ones carry into `Risks And Trade-Offs`.
- If the PM's direction would contradict the stakeholder brief (for example, widen a non-goal), flag it as needing the problem owner instead of overriding it silently.
- Never edit the stakeholder brief. If it no longer holds, ask for a new revision via `beerfac_clarification`.
- When one stakeholder brief is decomposed into several PROJs, every sibling concept cites the same stakeholder brief.

## Opening

The first iteration of a concept opens possibilities before it closes them. The seed usually arrives with a solution already implied; treat that solution as one option, not the default.

Right after clarification, before scope, intake, appetite, or any recommendation, present 3-6 ways to get the confirmed job done that differ in kind, not variants of one idea; a deliberate combination of two counts as its own option. Draw from the classes that apply: change the existing product or workflow instead of adding to it; a process, policy, or content change with no software; buy, integrate, or reuse an existing tool; a manual or concierge version; a full product feature; automation; doing nothing (and what that costs). Include at least one option that breaks a stated constraint, to expose which constraints are real.

Span the whole range, from options attached to the current product state (an existing screen, module, setting or workflow, extended or reconfigured) to options that bring something new to the system: a new module, a new screen, or a new way to interact with it (a new channel, notification, device, integration or automation). Do not drop an option only because it does not fit today's structure, and take a new-module or new-screen idea the user proposes as seriously as an extension; name for each what it would add to the product, so Exploration can weigh it. For each: the idea in one line, what it bets on, and what choosing it would teach us. Do not rank, recommend, or prune for feasibility yet.

Example, seed "make onboarding more self-service": A) a guided wizard, B) an AI chat assistant, C) both — the wizard with the chat as help along the way; and, from other classes, D) remove onboarding steps through smart defaults and data import, E) keep human onboarding but let users book and prepare it themselves. An interaction approach like wizard versus chat is a product-level option here; which container hosts it (page, modal, sidepanel) stays with `beerfac_wireframing`.

Then ask the user which options to keep alive, merge, or add. The survivors carry into intake and the convergence in [Exploration](#exploration); every dropped option goes to the [direction log](#direction-log) with the reason. Skip opening only when the user explicitly states the solution is fixed; record that and why in the direction log.

Later iterations (changes after user review, beerfac_concept-sync, revising an approved concept) do not reopen the space unless the problem framing changed or the user asks.

## Project Decomposition Gate

Run after clarification and before detailed intake. Concept owns product boundaries; PRDs split behavior inside a PROJ and waves split implementation order, so neither can fix a wrong project cut. Split by distinct user outcomes, not by a proposed solution's parts.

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

If the seed is too broad, stop detailed questioning and propose a map, using temporary labels until approval:

```markdown
This seed looks larger than one PROJ. I recommend splitting it into:

1. PROJ-A candidate: <theme>
   - User value:
   - Scope:
   - Explicitly not included:
   - Depends on:
   - Suggested downstream path: beerfac_wireframing | beerfac_requirements-engineer

2. PROJ-B candidate: <theme>
   - User value:
   - Scope:
   - Explicitly not included:
   - Depends on:
   - Suggested downstream path: beerfac_wireframing | beerfac_requirements-engineer

Recommended first PROJ: <theme>, because <reason>.
```

Ask: "Does this project split match your intent, or should any of these be merged, removed, renamed, or reordered?" A vague yes is not enough while boundaries are unresolved; re-ask with concrete merge/remove/reorder options.

**Discovery-size check.** A second, separate question: can this one PROJ's concept be decided in one session? Splitting by user outcome does not help when one coherent outcome is still unclear: the root cause holds, but several decisions hang on facts nobody has yet (a stakeholder, a vendor answer, a measurement), or the design tree is too wide to settle in one sitting. Then plan the concept over several sessions instead of forcing it: name the destination (the confirmed problem statement and the boundary), write the [draft concept](#draft-concept) early with the sharp open decisions as `## Open Questions` items and the rest under `Not Yet Specified`, and end each session at a clean point with a resume prompt for `beerfac_concept` on the same PROJ (see [Session Boundary](#session-boundary)). Settle one cluster of decisions per session; do not push the user to decide questions whose answers they do not have yet. When the way is already clear, skip this.

After approval: allocate real PROJ numbers only now; one folder and concept per PROJ; process concepts one at a time in dependency order if the user wants all of them now; each concept fills `Decomposition Context` (original seed, approved map, this PROJ's role, siblings and boundaries, dependencies and order, scope assigned elsewhere); a PROJ blocked by another gets the next step "wait for PROJ-<X>". If the user rejects decomposition, record why the broader scope is acceptable as one PROJ under `Risks And Trade-Offs`.

## Intake

Collect before converging, not all up front: inspect the project first, take problem facts from the clarification source, then ask only for missing or ambiguous inputs.

**Required:** feature seed; primary users and concrete scenarios; current workflow or pain; success criteria as observable or measurable signals; scope (in, out, later); project boundary; constraints (technical, data, auth, privacy, compliance, mobile/desktop, timeline, operational, deployment).

**Conditional, only when relevant:** data ownership (created, read, updated, deleted, imported, exported, retained); permissions by role; failure handling for external services, database, uploads, model calls, background tasks; migration or compatibility for existing users, data, APIs, URLs, settings, integrations; auditability (logs, history, approvals, rollback); shareability and deep links; volume and performance (counts, sizes, traffic, latency, concurrency); internationalization and time zones.

**Implementation success, product level only:** what makes the delivered feature feel successful to users and stakeholders; what must stay true about the existing product; which constraints would make an otherwise correct implementation unacceptable; which operational failures must be avoided or handled gracefully; which downstream artifact needs special attention. Record answers as success conditions, constraints, risks, or handoff notes — never as a technical design.

**Shaping, to choose a direction rather than inflate scope (YAGNI):** concept emphasis (MVP slice, UX, feasibility, decomposition, risk reduction), implementation appetite (tactical change, solid MVP, extensible foundation, high polish), risk tolerance (conservative, balanced, experimental), decision priority (speed, correctness, UX, maintainability, cost, compliance, extensibility).

## Research

Research is for facts from outside the working directory that a decision waits on: current, niche, regulated or unfamiliar technical or domain context, a third-party API, a vendor's terms. Phrase each as one precise question and give it to its own subagent with a fresh context (several run in parallel), and keep asking the rest of the frontier meanwhile; only the questions downstream of it wait. The subagent returns the answer with its sources; record the fact where the decision that needed it lands, citing the source. A research question still unanswered at the end of the session becomes an `## Open Questions` item with `via: research`.

## Clarifying Questions

Grill the surviving directions until you and the user share one understanding. Map the open decisions as a **design tree**: every decision branches into the ones that hang off it. Work in **rounds**: the frontier is every open decision whose prerequisites are settled; ask the whole frontier in one message, numbered, each with your recommended answer, then wait. A question that depends on another still open in this round waits for a later one. Word each question so that "yes" accepts your recommendation (see the HARD-GATE above). In the text the user reads, call a question by its title, not only by its number or `Q-<X>-<nn>` ID.

```
❓ **Q1** - **<title>**: <question, with choices when they help>

➡️ <your recommended answer and why>
```

Facts are yours, decisions are the user's: look up anything the docs or code can answer (or send an Explore or [research](#research) agent) instead of asking; only questions downstream of that lookup wait. Never answer the user's side of a decision yourself. If an answer shows the direction no longer solves the confirmed problem, go back to [Exploration](#exploration).

After every round, write what it settled into the draft concept (the section it belongs to, or `Assumptions Confirmed`), turn an area in `Not Yet Specified` that became sharp into a question, and move what turned out to lie past the boundary to `Out Of Scope`. A question the user cannot answer now, because it needs someone else, a prototype or a task first, becomes an `## Open Questions` item with its `via:` instead of blocking the round.

Cover only gaps the clarification source and intake left open:

- **Success criteria:** make unclear outcomes, adoption, guardrails, baselines, or targets concrete.
- **Scope:** define in, out, and later without silently changing clarified non-goals.
- **Users and scenarios:** fill missing usage contexts for the chosen direction.
- **Edge cases:** consequential failures or exceptions that could change direction or scope.
- **Product terms**, sharpened as ambiguities surface, not as a separate round: propose one canonical term for a fuzzy or overloaded one ("the Customer or the User?"); call out conflicts with `docs/PRODUCT.md`, `0_context/existing-state.md` (Domain Vocabulary), or earlier answers immediately; invent borderline scenarios ("does X count as Y?") and make the user decide; in a brownfield repo, check stated behavior against the code and surface mismatches. Write each settled term or scenario into `Key Terms And Disputed Scenarios` right away, free of implementation detail — no `GLOSSARY.md`, no technical ADRs.

## Exploration

Converge from the options kept alive in [Opening](#opening) so the first plausible idea does not win by inertia. Deepen or combine survivors as intake and clarifying questions sharpen the picture; do not quietly fall back to the seed's implied solution. When stuck, pivot internally through 3-5 lenses (UX, feasibility, existing-system fit, data ownership, security/privacy, operations, edge cases, cost/latency/runtime, extensibility, what is not being built) — not as a questionnaire. For UI features, identify UI tensions for `beerfac_wireframing`; never choose the container.

Then propose 2-3 approaches, each with what it is, best fit, trade-offs, scope impact, and main risks, compared in one table on: gets the job done and solves the root cause (fully / partly), personas served, fronts touched, compatibility risk for existing contracts, security and tenancy, offline behavior where clients work offline, effort, and reversibility (rules from `docs/ARCHITECTURE.md`, `docs/GUIDELINES.md` and the security guidelines). Always keep the smallest possible change (configuration, process, documentation or an existing feature) in the comparison, and when a survivor introduces a new module, screen or way to interact, compare what it adds to the product (new surface to learn, maintain and support) against what it solves, not only its effort. Lead with your recommendation and why, accounting for project context, goals, success criteria, constraints, and out-of-scope boundaries.

**Decide by prototype:** for a UI feature, the user may keep two or more approaches open instead of choosing one here (each one costs a prototype, so rarely more than three), so that the choice is made on wireframes and prototypes. The set narrows stage by stage: the user may cut it again inside concept (for example after discussing it with the stakeholder), `beerfac_wireframing` may carry several forward, and `beerfac_prototyping` ends with one. Record them under `Candidate Directions` in place of `Selected Direction`, each with what it is, what it bets on, scope impact, and main risks; everything else in the concept (problem, users, success criteria, scope boundary, constraints) must hold for every candidate, with per-candidate differences noted inline. A pure backend/API feature has no prototype step and must select one direction here.

While beerfac_concept runs, the concept holds only the live set: whenever the user drops a candidate, rewrite `Candidate Directions` to the survivors and append the dropped one to the direction log in the same edit; do not leave it in the concept as a rejected option. From `beerfac_wireframing` on, `layout-decision.md` defines the live set; the concept's `Candidate Directions` stays as beerfac_concept left it until `beerfac_concept-sync` collapses it to the selected direction, and no later stage treats it as the live set.

## Closing Round

The design tree is empty when every branch was visited and nothing is silently assumed. The closing round checks the second half in one last round, in the same ❓/➡️ format:

- **Assumptions:** every assumption you made that the user has not confirmed yet, one question each, with your reading as the recommendation ("I read X as Y; yes?"). Confirmed inputs (stated by the user or found in the project) are not asked again.
- **Devil's advocate:** 3-5 weaknesses or tensions of the chosen direction, for example an undefined threshold behind "fast", a support recovery path excluded by out-of-scope, concurrent edits without conflict behavior, or durable background work on a serverless target. Each question offers: resolve it (how), or accept it as a conscious risk (it goes to `Risks And Trade-Offs`).

A correction or a resolution that opens new decisions sends you back to [Clarifying Questions](#clarifying-questions), not into silent re-derivation. When the round is settled and written into the draft, ask exactly: "From your perspective, is everything now clear, or are there still unclear or open points?" Only an unambiguous answer ("everything is clear", "nothing is unclear anymore") lets you proceed; anything vague or partial sends you back to clarification.

## Concept Document

The template is the output contract: downstream skills must be able to proceed from it without repeating discovery. It starts as the draft (checklist step 8) and becomes the approved concept at step 18.

### Draft Concept

Write the draft as soon as the PROJ folder exists, so that no decision lives only in the chat (a `/compact`, a crash or the next session would lose it). Status `Draft`. Fill what is settled (feature seed, decomposition context, problem and goal, root cause) and grow it after every round; a section with nothing settled yet stays empty. Put each decision in exactly one place: its section in the concept, or the direction log once it is dropped or superseded. Commit the draft when it is created and before the session ends (`docs(PROJ-<X>): draft concept for <theme>`). If the user abandons the PROJ, set `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .lifecycle dropped` and log why in the direction log.

While the draft is open it carries one extra section, `## Not Yet Specified`, right before `## Open Questions`: in-scope areas you can see coming but cannot yet phrase as a precise question, written as loosely as you can see them. Fog or question? The test is whether you can state the question precisely now, not whether you can answer it now: a sharp question, even a blocked one, is an `## Open Questions` item; an area you cannot phrase yet stays in `Not Yet Specified`. Do not cut it into question-sized pieces early: one area may become several questions, or none. It only holds work inside the boundary; what lies beyond it is `Out Of Scope`. The approved concept has no `Not Yet Specified` section: by then every area has become a question, a decision, or `Later` / `Out Of Scope`.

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
- Backend/API feature: beerfac_requirements-engineer
- Compact track: beerfac_plan-implementation
```

**Open Questions.** Write every unresolved product decision as one item of the `## Open Questions` block, so that nobody has to guess what is still open. Item format: `- [ ] Q-<X>-<nn> · ask: <role> · <question>`; the separator is the middle dot U+00B7 with one space on each side, `<nn>` has at least two digits starting at `01`, and `<role>` is exactly one of `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security`, `ops`. Add the optional field `· via: <how> ·` after the role to say how the question gets resolved, one of `research` (a fact a subagent can look up outside the repo), `prototype` (a reaction to a rough artifact; on the full track `beerfac_wireframing` or `beerfac_prototyping` takes it), `grill` (a conversation with the role that decides) or `task` (work that must happen first, such as access or a data export, before anyone can decide). IDs are unique within the PROJ, never reused and never deleted; an answered question becomes `- [x] <same line> · answered: YYYY-MM-DD · ref: <path#anchor | Q-<X>-<nn> | https URL | withdrawn>`. Use the single line `None.` for an empty block. The lines count toward the cap below.

Keep it product-level and decision-rich, written from the user's side; no PRDs, architecture, or implementation plan. At approval set `Delivery track` to `full pipeline (in-repo build)` by default, or `discovery (Linear handoff)` when the user says the PRD goes to an external developer. Cap: 150 lines, not counting fenced blocks (sketches and diagrams). Commit with `feat(PROJ-<X>): add concept for <theme>`. Git is optional on the discovery track: without a repository, skip the commit (or suggest an optional `git init` for a history of concept and mockup iterations); the file itself is the durable artifact.

## Direction Log

Every option that leaves the funnel lands in `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-direction-log.md`, never in the working artifacts. It is append-only and written by beerfac_concept, `beerfac_wireframing`, `beerfac_prototyping`, and `beerfac_concept-sync`, which also read it so a dropped option is not proposed again without new information. Requirements, beerfac_review-reconcile, architecture, planning, execution, and `beerfac_handoff-package` never read it. A dropped candidate's prototype folder moves to `1d_prototypes/_dropped/`, which the same later stages ignore; the wireframe comparison in `layout-exploration.html` stays as the record and only `beerfac_prototyping` reads it.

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

## Self-Review

Before the user reviews it, check the written concept and fix issues inline; ask the user when a fix needs unconfirmed information:

1. **Placeholders:** no `TBD`, `TODO`, empty sections, or vague words standing in for decisions, and no `Not Yet Specified` section left: each area in it became a question, a decision, or `Later` / `Out Of Scope`. `Candidate Directions` is the one allowed open decision, and only for a UI feature.
2. **Consistency:** direction, scope, users, success criteria, and risks do not contradict each other, and each traces back to the job: the direction gets it done, every in-scope item serves it, every success criterion measures it.
2b. **Job and problem:** `Problem And Goal` opens with exactly one `Job to be done` in the `When …, … wants …, so that ….` form and one `Problem`, neither naming a product, screen or feature; a reader who sees only these two lines knows what the PROJ is for.
3. **Scope:** focused enough for one PROJ, or decomposed with map, siblings, dependencies, and excluded sibling scope documented; `Later` holds nothing this PROJ still needs to reach its success criteria.
4. **Ambiguity:** requirements cannot be read in materially different ways; key terms are defined and disputed scenarios settled.
5. **Coverage:** success criteria, out of scope, and users/scenarios are explicit; every dropped option is in the direction log and none lingers in the concept; confirmed assumptions are recorded; unresolved assumptions are not hidden.
6. **Contract:** every template section, including `Handoff Readiness`, `Root Cause` and `Experience Per UI`, is filled, and the file is within the 150-line cap (fenced blocks not counted).
7. **Boundary:** nothing from the [Boundary](#boundary) "does not own" list leaked in; implementation success reads as product constraints or risks, not technical design, and sketches stay rough.
8. **Experience:** every UI the solution touches is covered from the user's side, each added or changed screen has a breadboard and a fat-marker sketch, and the overview in `Selected Direction` comes before any persona detail.
9. **Gate:** run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory check concept <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md` with `--profile proj` (the template headings, plus a valid `## Open Questions` block and question IDs unique across the PROJ's documents; `--profile default` checks the headings only, for a concept outside a PROJ folder) and fix every error.

## Automatic Cross-Review
In a PROJ, save review findings to `1_concept/findings.json` through
`factory findings`; status updates stay in that file. For a free-standing review
outside a PROJ structure, report findings without saving a file.

Immediately after saving the concept, check the cap and invoke `beerfac_cross-review` in the same turn,
before user review or transition. Do not end the turn after saving with an offer
to run the review later:

```bash
[ "$(awk '/^```/ { f = !f; next } !f' <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md | wc -l)" -le 150 ] || echo "concept over 150 lines (fenced blocks not counted) — cut before cross-review"
```

While over the cap, cut (never by removing scope, success criteria or constraints) and do not proceed to cross-review. Do not ask whether to run it or wait for
approval. Supply everything that establishes as-is truth for the concept:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review concept <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md \
    <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-direction-log.md \
  --ground-truth <projects>/PROJ-<X>-<theme>/0_context/existing-state.md \
    docs/PRODUCT.md \
  --author-provider <current-writer> --round 1
```

Drop any path that does not exist — the script fails on a missing file, and on
the discovery track most of these may be absent. The grounding check ("claims
about the existing product agree with the supplied context") is only as good as
what you supply: with no ground truth at all, say so to the user rather than
presenting the result as a grounded review.
Follow `beerfac_cross-review`'s automatic reconcile/re-review loop through round 3
while findings of any severity remain; stop early when clean. Escalate remaining
Critical/High findings before transition. Ask only for unresolved product
decisions. Additional manually requested rounds have no limit.

## User Review And Transition

Ask:

> "Concept written and committed to `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md`. Automatic cross-review is complete. Please review the concept before we continue. Let me know if you want to make any changes."

Apply requested changes, self-review and check the cap again, then automatically
run cross-review on the revised concept in the same turn before presenting it
again. Proceed only after user approval: change Status from `Draft` to
`Approved concept` and commit. Then:

- Compact track → hand off to `beerfac_plan-implementation` in a new session ([compact track](references/compact-track.md#handoff)).
- UI feature → hand off to `beerfac_wireframing` in a new session; with `Candidate Directions`, include the instruction to prototype each candidate. Pure backend/API → hand off to `beerfac_requirements-engineer` in a new session.
- If the PROJ depends on an uncreated or unapproved sibling, create or approve that prerequisite first.
- For a multi-PROJ map, give the next approved PROJ its own concept session; later skills also run per PROJ.
- Never invoke beerfac_plan-implementation, beerfac_architecture, beerfac_implementing, QA, documentation, or implementation directly from concept.
