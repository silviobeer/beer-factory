---
name: beerfac_guide
description: "Choose the next skill from the task, saved artifacts and project dependencies. Explain blockers and give a new-session prompt."
---

# Choose the next step

When the user asks what to do next, recommend one skill from the task and saved evidence. For progress alone use `beerfac_status`. This guide is read-only. Never start the recommended skill here.

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Resolve `<projects>` with `factory projects` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the code repo). Project paths below are relative to `<projects>/PROJ-<X>-<theme>/`. Check `factory mode` for single or multi-repo settings and flag unexpected paths.

## Check the workspace

1. Run `factory projects list` before recommending work. If `factory config` reports `# file: none`, configured folders are missing or a multi-repo workspace lacks `WORKSPACE.md`, recommend `beerfac_setup` first.
2. Identify the delivery track. Prefer the concept's `Handoff Readiness`. For a legacy concept, ask if the destination is unclear. Stakeholder iterations without application code suggest discovery.
3. **Discovery (Linear handoff)** applies when the user does product management only or the concept says `Delivery track: discovery (Linear handoff)`. Skip the build baseline. For an existing product, `beerfac_concept` captures `0_context/existing-state.md`. Stop at approved PRDs. Never recommend architecture or development.
4. **Full pipeline (in-repo build)** requires a baseline. For existing code with an incomplete baseline, recommend `beerfac_intake` even if `docs/PRODUCT.md` exists. For an empty repo without a vision, start with `beerfac_product-vision`. With product vision, no application code and no stack decision in `docs/ARCHITECTURE.md`, recommend `beerfac_bootstrap`.

## Select work

- For a new task use [New-Task Triage](#new-task-triage). With no task and no projects, ask once what the user wants to do.
- List each project's lifecycle, recorded phase and unmet dependencies. Recommend the most advanced unblocked active project. Confirm the user's selection before inspecting a specific project if several match.
- A project with `Waits for` entries waits for those prerequisites. Follow the dependency first. A dropped dependency needs a decision to replace or remove it. Never recommend starting dropped or shipped projects.
- Flag missing `state.json` and name the repair (`factory state init <X> <theme> planned|concept`). Leave allocation to the producing skill using `factory projects next`.

## New-Task Triage

Give a one-line reason and let the user choose. Ask only what remains unclear. Reuse a matching planned project where applicable.

| The task is | Recommend |
|---|---|
| A reported defect, regression, wrong behavior, or "why did the tests miss this" | **beerfac_bugfixing** (`/beerfac_bugfixing`): outside the pipeline, creates no PROJ |
| Explicit one-shot request for a small reviewed PROJ in one repo | **beerfac_4-dev-one_shot** in a fresh session after architecture. Requires independent validation of the local diff. |
| Exploratory coding before concept approval | **beerfac_vibecoder** for a disposable experiment |
| Questions a stakeholder will answer later | **beerfac_stakeholder-questions** for asynchronous collection and reconciliation |
| A technical problem, proposed solution or promoted debt with settled product behavior | **beerfac_tech-concept** for scope, prerequisites and reviewed artifacts. Return any new product decision to **beerfac_concept**. |
| A code architecture map, code, UI component design, test or security debt survey | **beerfac_debt-collector_code**, **beerfac_debt-collector_design**, **beerfac_debt-collector_tests** or **beerfac_debt-collector_security**. Discovery leaves application code untouched. Require approval for execution or promotion. Hand promoted opportunities to `beerfac_tech-concept` before project allocation. |
| A stakeholder still needs to explain the problem | **beerfac_clarification**. For a confirmed `<projects>/_clarification/*-stakeholder_brief.md`, pass its path to **beerfac_concept**. Surface blocking questions for an unconfirmed brief. |
| A new feature or product change | **beerfac_concept**. It checks compact eligibility after choosing a direction. Compact requires an in-repo build, existing modules, one PRD, at most three stories and all exclusions checked. |

## Resume a selected project

Read `factory dev status PROJ-<X>-<theme>` for development already underway. Report the recorded action and blockers. Resume through `beerfac_4-dev PROJ-<X>-<theme>` once unblocked. An incompatible active legacy run must finish on its original version. Keep its records intact.

Otherwise inspect `1_concept/PROJ-<X>-concept.md` and the seed in `0_context/seed.md` if present. Follow the first matching route. File counts alone never prove approval.

| Route | Owner and exit condition |
|---|---|
| Technical seed or `Technical work: yes` in Scope | Resume **beerfac_tech-concept** until the concept and all PRDs pass joint review and approval. Skip UI preparation and proceed to architecture. |
| `- Authored via: concept compact track` | Resume **beerfac_concept** until concept, PRD and architecture are reviewed and approved together. Go directly to **beerfac_4-dev**. |
| Product concept missing or Status `Draft` | Start or resume **beerfac_concept** until Status is `Approved concept`. |
| Approved product concept | Check UI preparation for UI changes only. Backend/API work proceeds to requirements. |

### UI preparation

1. **beerfac_wireframing** needs to produce both `1b_visual-companion/layout-decision.md` and `layout-exploration.html`.
2. Read `Project Mode` and `Design System State` in the layout decision. If mode is missing, check existing screens, shell, components and tokens. Use **beerfac_frontend-design** for an agreed new system or gaps in a hybrid product. Check the local `1c_design/design-language.md` or the shared design listing this project under `Applies To`, plus any local delta. Reuse an accepted system or library. Honor “skip knowingly” with greyscale prototypes.
3. Resume **beerfac_prototyping** while multiple directions remain under `Carried Forward` or required outputs are missing or unapproved. Check `1d_prototypes/sitemap.html`, `implementation-handoff.md` and the screen sources it names. Component mode requires neither HTML screens nor a running server.
4. Recommend **beerfac_concept-sync** if the concept still lists candidates after a direction was selected or any `Affects concept: yes` entry in `1d_prototypes/iteration-log.md` lacks a corresponding `Concept Sync Log` entry. `Handoff Readiness` alone proves no sync.

### Requirements and delivery

- **beerfac_write-prd** owns ordinary product requirements until all expected `2_PRDs/PROJ-<X>-PRD-*.md` files are validated. Settled in-repo requirements within approved scope use combined review at architecture. Require separate review and approval for discovery and external delivery. Exclude `*-review-decisions.md`. Route returned PRD review gaps to **beerfac_review-reconcile**.
- Either track may request **beerfac_handoff-package** for external recipients. This does not switch tracks. Point to the latest approved dated run under `2b_handoff/` and its ZIP if created. After source changes recommend a fresh run. Never edit a snapshot.
- For in-repo builds, use **beerfac_architecture** until `3-4_plan/PROJ-<X>-architecture.md` is reviewed and ready for checkpoint. Then **beerfac_4-dev** owns checkpoint approval before planning, independent plan review before execution, integration, independent QA, documentation and delivery. Merge stays human.

## Session Boundary

State the evidence path, blocker if any and next action in one or two sentences. If complete, say so and stop. Otherwise end with a copyable prompt for a new user-started session naming the owning skill, workspace, project if any, actual input paths and unresolved decisions. Never claim readiness while blocked. `/compact` is not a new session.

Example prompt for a new session (replace every placeholder):

> Run beerfac_4-dev PROJ-<X>-<theme> in <workspace>. Read <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md and its reviewed PRDs. Check prerequisites and approval before planning.
