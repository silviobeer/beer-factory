---
name: beerfac_guide
description: "Choose the next skill from the task, saved artifacts and project dependencies. Explain blockers and give a new-session prompt."
---

# Choose the next step

Use `beerfac_status` for a read-only progress report. Use this guide to recommend a route. Never start the recommended skill here.

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Every artifact path below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ; when the PROJ is not given, ask which one to use (existing or new) instead of guessing. Commit artifacts there (`git -C <projects> …`), apart from the code. The factory runs **single repo** (`<projects>` is `specs/` in the code repo) or **multi-repo** (`<projects>` is the `factory-projects` checkout, system docs in a separate `docs` repo); `bash @SKILLS_HOME@/beerfac_factory/scripts/factory mode` prints which applies and why. Tell the user when it is not what they expect.

## Session Boundary

Recommend the next skill from the saved artifacts, then stop: do not start it in this session (`/compact` is not a new session). End with a copyable start prompt naming the next skill, the PROJ, its input artifact paths and any blockers; when blocked, name the owning skill and issue instead of claiming readiness. When the track is complete, say so instead of inventing a next step.

## Choose the track

Detect which delivery track applies before recommending a next step.

- **Full pipeline (in-repo build):** (new product: product-vision → bootstrap; existing codebase: intake, once) → (clarification) → concept → (UI prep 1b–1e) → requirements → architecture → `beerfac_4-dev`. This repo holds the implementation.
- **Product discovery (Linear handoff):** (beerfac_clarification) → beerfac_concept → beerfac_wireframing → beerfac_prototyping (iterate) → beerfac_concept-sync → beerfac_write-prd → optional beerfac_handoff-package, then stop. The user only does product management and hands a PRD to a developer via Linear and/or an external UI/UX expert. **No code is written here and there is no codebase.** Do not recommend Steps 3 and 4. When a reviewer returns PRD gaps, recommend `beerfac_review-reconcile` (2c).

A requested external `beerfac_handoff-package` is also available in the full pipeline; it does not switch tracks.

Discovery track when any holds: the concept's `Handoff Readiness` sets `Delivery track: discovery (Linear handoff)` (written by `beerfac_concept` at approval); a `1d_prototypes/iteration-log.md` exists with stakeholder iterations but the repo has no application code; the user says they do discovery/PM only.

Notes: the folder structure is identical to the full pipeline (`beerfac_concept` creates it); git is optional (skip commit recommendations without a repo); brownfield discovery captures the existing product into `0_context/existing-state.md` during concept; `2b_handoff/` runs are immutable generated snapshots — after source artifacts change, recommend a new `beerfac_handoff-package` run, never edit a prior one.

## Check prerequisites

**Rule 0 (baseline):** the curated baseline comes before any other pipeline step (framework runs need it for the P0 context bundles). `docs/PRODUCT.md` missing and code exists → **beerfac_intake** (0b). `docs/PRODUCT.md` missing and no code → **beerfac_product-vision** (0a). `docs/PRODUCT.md` present, but no application code and no `docs/ARCHITECTURE.md` § Stack → **beerfac_bootstrap** (0c), which scaffolds the repo and seeds the rest of the baseline; never intake on an empty repo. The discovery track skips bootstrap and intake (no codebase). Discovery for a single feature in an existing product → **beerfac_concept**, which captures the existing state into `0_context/`.

**Project list rule:** run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects list`
before recommending anything. It prints every PROJ folder with its project
status (`planned | concept | building | shipped | dropped`, from its
`state.json`), its run, `Depends on` and `Waits for`. A PROJ with an entry
under `Waits for` waits — recommend that dependency instead; one marked
`(dropped)` will never ship, so name it as a product decision (remove or
replace the dependency). `planned` PROJs
are the natural candidates for **beerfac_concept** (1); a `dropped` one is never
recommended. Every PROJ folder carries a `state.json`: for one the list reports
without it, name the fix (`factory state init <X> <theme> planned|concept`). The
number of a new PROJ is what `factory projects next` prints.

**New tasks:** when the user names a task, apply [New-Task Triage](#new-task-triage) first; otherwise continue with the scan below.

Scan only the selected project. Stop if its identity is ambiguous.
1. `1_concept/PROJ-<X>-concept.md` — concept written with Status `Approved concept`? → step 1 done. Status `Draft` → step 1 in progress: recommend resuming `beerfac_concept` on this PROJ (it continues from the draft).
2. `1b_visual-companion/layout-decision.md` + `layout-exploration.html` — wireframing present? → step 1b done
   - `layout-decision.md` lists `Carried Forward` → several candidates are still live; step 1d is not done whatever exists in `1d_prototypes/`; recommend `beerfac_prototyping` (1d) until one remains.
3. Project-mode detection: prefer `1b_visual-companion/layout-decision.md` → `Project Mode`. Fallback: scan for existing app shell/components/tokens. If no reusable app shell, component set, design tokens, or real screens exist → greenfield. If existing screens/components/tokens/navigation meaningfully constrain the feature → brownfield. If some structure exists but important design/component gaps remain → hybrid.
4. `1c_design/design-language.md` exists → step 1c done
5. `1d_prototypes/sitemap.html` + `1d_prototypes/implementation-handoff.md` + the screen sources referenced by the handoff — mockups and UI handoff present? → step 1d done. Do not require HTML screens for component mode or a currently running server to recognize completed artifacts.
   - `1d_prototypes/iteration-log.md` with any entry marked `Affects concept: yes` **and** the concept has no `Concept Sync Log` entry covering that iteration → concept drifted, recommend `beerfac_concept-sync` (1e) before requirements.
   - The concept still lists `Candidate Directions` and `layout-decision.md` has a `Selected Direction` → recommend `beerfac_concept-sync` (1e) before requirements.
   - Concept contains a `Concept Sync Log` → step 1e done (`Handoff Readiness` alone does not count: `beerfac_concept` writes it at approval).
6. `2_PRDs/PROJ-<X>-PRD-*.md` — all expected PRDs validated and reviewed? → step 2 done. If `Handoff Readiness` is `discovery (Linear handoff)`, this PROJ is on the discovery track and is **complete at step 2** — do not recommend architecture. Optionally suggest `beerfac_handoff-package` (2b) for an external standalone deliverable.
   - `2b_handoff/*/README.md` exists → step 2b done; the latest dated handoff package is assembled.
7. Reviewed architecture and approved inputs ready for checkpoint → recommend `beerfac_4-dev PROJ-<X>-<theme>`. Checkpoint approval precedes planning. Independent plan review precedes execution.
8. For development in progress, consult `beerfac_status` and report the recorded action and blockers. Resume through the same Step 4 command. Never infer success from file counts. An incompatible active legacy run must finish with its original version. Keep its records intact.

## New-Task Triage

When the user names a new task (as the skill argument, or in answer to "What do you want to do?"), advise which flow fits before routing by state. It applies after Rule 0: a missing baseline comes first. A bare call in a repo with no PROJ asks that question once; a bare call where PROJs exist reports state as usual and does not ask. "Where am I?" is not a new task.

Advisory only: name the recommendation with a one-line reason (and the runner-up when it is close), and let the user overrule it. Infer from the description; ask only what it leaves open, one question at a time. End with the copyable start prompt above. If PROJs are in progress, list them after the recommendation; the user chooses.

| The task is | Recommend |
|---|---|
| A reported defect, regression, wrong behavior, or "why did the tests miss this" | **beerfac_bugfixing** (`/beerfac_bugfixing`): outside the pipeline, creates no PROJ |
| Exploratory coding before concept approval | **beerfac_vibecoder** for a disposable experiment |
| Questions a stakeholder will answer later | **beerfac_stakeholder-questions** for asynchronous collection and reconciliation |
| An agreed technical change that preserves behavior | **beerfac_tech-concept** for scope, prerequisites and reviewed artifacts. Return any new product decision to **beerfac_concept**. |
| A code, test or security debt survey | **beerfac_debt-collector_code**, **beerfac_debt-collector_tests** or **beerfac_debt-collector_security**. Discovery is read-only. Require approval for execution or promotion. Hand promoted opportunities to `beerfac_tech-concept` before project allocation. |
| Small non-bug change in existing modules | **beerfac_concept** compact only for a full build, one PRD and at most three stories. Apply every fit exclusion and switch to full discovery if scope grows. |
| A new feature or product change (anything else) | The pipeline: **beerfac_concept** (`/beerfac_concept`). A `planned` PROJ that matches becomes that PROJ |

## Respond to the User

Tell the user the detected state (artifact path) and the next step, in one or two sentences:

| Detected state | Next step |
|---|---|
| The folder is not set up: no factory `.env` (`factory config` prints `# file: none`), or `factory mode` names a projects or docs folder that does not exist, or the top folder of several repos has no `WORKSPACE.md` | **beerfac_setup** (`/beerfac_setup`): mode, checkouts, settings; it hands each code repo to its entry skill |
| `docs/PRODUCT.md` + planned PROJs, repo still without code | **beerfac_bootstrap** (`/beerfac_bootstrap`) — stack, scaffold, baseline; then **beerfac_concept** on the first planned PROJ |
| No PROJ folder | A task was named: [New-Task Triage](#new-task-triage). Otherwise **beerfac_concept** (`/beerfac_concept`) — it allocates PROJ-X and the folder. If a stakeholder must still explain the problem, **beerfac_clarification** (`/beerfac_clarification`) first; a `<projects>/_clarification/*-stakeholder_brief.md` no concept cites → `/beerfac_concept <brief path>` when confirmed, else list its blocking open questions |
| Concept, UI feature, nothing further | **beerfac_wireframing** (1b) before design, mockups and PRDs |
| Concept, backend/API feature | **beerfac_write-prd** (2) |
| Wireframing exists, no design language/mockups/PRDs | Follow a `## Design System State` decision in `layout-decision.md` ("skip knowingly" → **beerfac_prototyping** with greyscale wireframes). Else greenfield: **beerfac_frontend-design** (1c) → **beerfac_prototyping** (1d) → **beerfac_write-prd** (2); hybrid with gaps: 1c lightly, then 1d, 2; brownfield: 1d, then 2 |
| Design language exists, no mockups | **beerfac_prototyping** (1d) — consumes the Wireframing decision and design language |
| Mockups iterated, concept not synced | **beerfac_concept-sync** (1e) before requirements |
| Mockups, concept in sync (or no concept-affecting iterations), no PRDs | **beerfac_write-prd** (2); mockups and handoff are required input. Discovery track: Linear handoff mode, the pipeline ends there |
| Discovery track, PRDs exist | The PRDs go to a developer in Linear; optionally **beerfac_handoff-package** (2b) for external UI/UX or devs. Steps 3 and 4 do not apply |
| Discovery track, package assembled | Point to the approved ZIP in the latest dated run under `2b_handoff/`. Pipeline complete |
| PRDs, no architecture | **beerfac_architecture** (3) |
| Reviewed architecture or interrupted development | **beerfac_4-dev** (4) covers checkpoint, planning, setup, implementation, integration, independent QA, documentation and delivery. Merge stays human. |

For multiple projects, list each identifier, recorded phase and unmet dependencies. Recommend the most advanced unblocked project and let the user select it.

Example prompt for a new session (replace every placeholder):

> Run beerfac_4-dev PROJ-<X>-<theme> in <workspace>. Read <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md and its reviewed PRDs. Check prerequisites and approval before planning.
