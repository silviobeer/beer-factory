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

**Discovery-size check.** A second, separate question: can this one PROJ's concept be decided in one session? Splitting by user outcome does not help when one coherent outcome is still unclear: the root cause holds, but several decisions hang on facts nobody has yet (a stakeholder, a vendor answer, a measurement), or the design tree is too wide to settle in one sitting. Then plan the concept over several sessions instead of forcing it: name the destination (the confirmed problem statement and the boundary), keep the open decisions in the [draft](#draft-concept), and end each session at a clean point with a resume prompt for `beerfac_concept` on the same PROJ (see [Session Boundary](../SKILL.md#session-boundary)). Settle one cluster of decisions per session. When the way is already clear, skip this.

**After approval.** Get the user's explicit approval for one PROJ or the multi-PROJ map before the question rounds. Only then:

1. **Choose the active project.** Ask whether to write only the first concept or all approved siblings in dependency order. Reuse each existing project's number, folder and dependencies. For each new project agree on a kebab-case theme and run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects next` immediately before initialization. Stop on failure or a number of 900 or higher.
2. **Initialize before writing.** For a new project, create the empty folder with `mkdir "<projects>/PROJ-<X>-<theme>"`. Stop on a collision or any error. Immediately run the applicable command below and verify success. Never initialize an existing PROJ again.

   | Project | Command |
   |---|---|
   | New, starting discovery now | `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state init <X> <theme> concept` |
   | New, deferred sibling | `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state init <X> <theme> planned` |
   | Existing planned project starting discovery | `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .lifecycle concept` |

3. **Record dependencies.** Once all numbers exist, set the complete approved prerequisite list where needed with `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .depends_on '["PROJ-<N>"]'`. Only the `beerfac_4-dev` checkpoint may approve CP1.
4. **Write project files.** Create `1_concept/` inside the active project. For each newly deferred sibling write its user outcome and boundaries in `0_context/seed.md`. Keep each sibling's [handoff](../SKILL.md#user-review-and-transition) separate.
5. **Decomposition Context.** Each concept fills it: original seed, approved map, this PROJ's role, siblings and boundaries, dependencies and order, scope assigned elsewhere. If the user rejects decomposition, record why the broader scope is acceptable as one PROJ under `Risks And Trade-Offs`.

## Draft Concept

Write the draft as soon as the PROJ folder exists, so that no decision lives only in the chat (a `/compact`, a crash or the next session would lose it): the [template](concept-template.md#template) with Status `Draft`, filled with what is settled (feature seed, decomposition context, problem and goal, root cause), and the [direction log](#direction-log) with the dropped Opening options. Grow both after every round; a section with nothing settled yet stays empty. Put each decision in exactly one place: its section in the concept, or the direction log once it is dropped or superseded. Commit the draft when it is created and before the session ends (`docs(PROJ-<X>): draft concept for <theme>`). If the user abandons the PROJ, set `bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .lifecycle dropped` and log why in the direction log.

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

Grill the problem and the scope until you and the user share one understanding. Map the open decisions as a **design tree**: every decision branches into the ones that hang off it. The frontier is every open decision whose prerequisites are settled; ask the whole frontier as one [round](interview.md#interview-rules). A question that depends on another still open in this round waits for a later one.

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

Converge from the options kept alive in [Opening](../SKILL.md#opening), with what the rounds settled, so the first plausible idea does not win by inertia; do not quietly fall back to the seed's implied solution. When stuck, pivot internally through 3-5 lenses (UX, feasibility, existing-system fit, data ownership, security/privacy, operations, edge cases, cost/latency/runtime, extensibility, what is not being built) — not as a questionnaire. For UI features, identify UI tensions for `beerfac_wireframing`; never choose the container.

Then propose 2-3 approaches, each with what it is, best fit, trade-offs, scope impact, and main risks, compared in one table on: gets the job done and solves the root cause (fully / partly), personas served, fronts touched, compatibility risk for existing contracts, security and tenancy, offline behavior where clients work offline, effort, and reversibility (rules from `docs/ARCHITECTURE.md`, `docs/GUIDELINES.md` and the security guidelines). Always keep the smallest possible change (configuration, process, documentation or an existing feature) in the comparison, and when a survivor introduces a new module, screen or way to interact, compare what it adds to the product (new surface to learn, maintain and support) against what it solves, not only its effort. Lead with your recommendation and why, accounting for project context, goals, success criteria, constraints, and out-of-scope boundaries.

**Decide by prototype.** For a UI feature, the user may keep two or more approaches open instead of choosing one here (each one costs a prototype, so rarely more than three), so that the choice is made on wireframes and prototypes. Record them under `Candidate Directions` in place of `Selected Direction`, each with what it is, what it bets on, scope impact, and main risks; everything else in the concept (problem, users, success criteria, scope boundary, constraints) must hold for every candidate, with per-candidate differences noted inline. A pure backend/API feature has no prototype step and must select one direction here. The set narrows stage by stage: the user may cut it again inside concept (for example after discussing it with the stakeholder), `beerfac_wireframing` may carry several forward, and `beerfac_prototyping` ends with one. While beerfac_concept runs, `Candidate Directions` holds only the live set. From `beerfac_wireframing` on, `layout-decision.md` defines the live set; the concept's `Candidate Directions` stays as beerfac_concept left it until `beerfac_concept-sync` collapses it to the selected direction, and no later stage treats it as the live set.

## Closing Round

The design tree is empty when every branch was visited and nothing is silently assumed. The closing round grills the chosen direction (or the candidates) and checks the second half in one last [round](interview.md#interview-rules):

- **Assumptions:** every assumption you made that the user has not confirmed yet, one question each, with your reading as the recommendation ("I read X as Y; yes?"). Confirmed inputs (stated by the user or found in the project) are not asked again.
- **Devil's advocate:** 3-5 weaknesses or tensions of the chosen direction, for example an undefined threshold behind "fast", a support recovery path excluded by out-of-scope, concurrent edits without conflict behavior, or durable background work on a serverless target. Each question offers: resolve it (how), or accept it as a conscious risk (it goes to `Risks And Trade-Offs`).

An answer that shows the direction no longer solves the confirmed problem sends you back to [Exploration](#exploration); a correction or a resolution that opens new decisions sends you back to [Clarifying Questions](#clarifying-questions), not into silent re-derivation. When the round is settled and written into the draft, ask exactly: "From your perspective, is everything now clear, or are there still unclear or open points?" Only an unambiguous answer ("everything is clear", "nothing is unclear anymore") lets you proceed; anything vague or partial sends you back to clarification.
