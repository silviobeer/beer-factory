---
name: beerfac_chain-guide
description: "Context-aware guide through the 0-to-8 skill chain. Use when: (1) the user asks where they are or what to do next, (2) the user is unsure which skill to use, (3) starting a new feature, task or project, (4) the user says /beerfac_chain-guide or /help. Detects current progress by checking existing files and recommends the next step."
---

# 0-to-8 Chain Guide

**Projects folder.** `<projects>` is the folder that
`bash @SKILLS_HOME@/beerfac_chain/scripts/chain projects` prints: the developer's
`FACTORY_PROJECTS_DIR`, in whatever repo or folder the skill runs (`specs/` in the current repo only when no folder is configured). Every artifact path
below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ. When the PROJ is
not given, ask the user which PROJ folder to use (an existing one or a new one)
instead of guessing. Commit artifacts in that folder's own repository
(`git -C <projects> …`), apart from the code. The chain runs in one of two modes: **single repo** (`<projects>` is
`specs/` in the code repo) or **multi-repo** (`<projects>` is the `factory-projects` checkout, system docs in a
separate `docs` repo). `bash @SKILLS_HOME@/beerfac_chain/scripts/chain mode` prints which one applies here and why; tell
the user when it is not what they expect (docs/modes.md).

## Session Boundary

Through Step 4, each producing skill runs in its own user-started session.
Recommend the next skill from the saved artifacts, then stop at the handoff. Do not invoke the next producing
skill, including a prerequisite or another PROJ, in this session. Internal
helpers and cross-review remain in this session. `/compact` is not a new session.
End with a copyable start prompt naming the next skill, workspace, PROJ (if any),
actual input artifact paths and any blockers. The next session reads those
artifacts rather than relying on chat history. Do not create a separate session-context file.
If blocked, name the owning skill and issue in the prompt; do not claim readiness.
If the track is complete, report completion without inventing a next step.


Detect where the user is in the 0-to-8 skill chain and tell them what to do next.

## The Chain

| Step | Skill | Output / what it does |
|---|---|---|
| 0a | beerfac_product-vision (once per product) | New build: `docs/PRODUCT.md` + one `planned` PROJ folder per PROJ of the cut (`0_context/seed.md`, `state.json` with the project status and `Depends on`) |
| 0b | beerfac_intake (once per repo) | Existing codebase (brownfield): the curated `docs/` baseline, extracted from a code scan + developer interview, sealed as a baseline commit (no state.json) |
| 0c | beerfac_bootstrap (once per new repo) | New repo, no code: stack decided into `docs/ARCHITECTURE.md` § Stack, real scaffold with build + test green, baseline seeded (root `AGENTS.md`, `CLAUDE.md` pointer, GUIDELINES, review-checklist, test-conventions, security-baseline), one bootstrap commit |
| 1a | beerfac_clarification (opt) | PM and stakeholder clarify the problem live → `<projects>/_clarification/<slug>-stakeholder_brief.md` |
| 1 | beerfac_concept | Root-cause interview, open the solution space, grill the direction, allocate PROJ-X → `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md` (pitch, experience per UI with sketches) + `PROJ-<X>-direction-log.md`; compact track also writes `2_PRDs/` and `3-4_plan/PROJ-<X>-architecture.md` → 4 |
| 1b | beerfac_visual-companion (UI required) | Interactive layout exploration + project mode → `1b_visual-companion/layout-*.*` |
| 1c | beerfac_frontend-design (opt) | Visual design language, greenfield or hybrid gaps → `1c_design/design-language.md` |
| 1d | beerfac_prototyping (UI required) | Sitemap + mockups + `implementation-handoff.md` + `iteration-log.md` in `1d_prototypes/` |
| 1e | beerfac_concept-sync (opt) | Reconcile iterated mockups and the chosen candidate back into the concept (`Concept Sync Log`, `Handoff Readiness`) |
| 2 | beerfac_requirements-engineer | PRDs `2_PRDs/PROJ-<X>-PRD-<Y>-<desc>.md`: stories, ACs, edge cases; Linear handoff mode for the discovery track |
| 2b | beerfac_handoff-package (opt) | Standalone zippable package for external UI/UX experts and developers → `2b_handoff/YYYY-MM-DD-handoff*/` |
| 2c | beerfac_review-reconcile (opt) | Resolve PRD review gaps point by point → `2_PRDs/<prd>-review-decisions.md` + `review-changelog.md` |
| 2e | beerfac_handoff-refinement (opt, receiving side) | Locate or record the team coordination location (`delivery-workspace.json`), refine the received package against code; product questions back, pinned per-repo inputs for Step 3 → `<projects>/PROJ-<X>-<theme>/runs/<YYYY-MM-DD-NN>/` + `external-handoff.json` (in the handoff's source repo a `-refinement` sibling of the product project) |
| 3 | beerfac_architecture | How the PROJ is built on the current system (system docs, fit against the code, in place or as a decoupled module or service, repositories touched, quality lenses, tech decisions) → `3-4_plan/PROJ-<X>-architecture.md` |
| 4 | beerfac_writing-plans | Wave plans → `3-4_plan/PROJ-<X>-wave-<N>-plan.md`; propagates the UI handoff into frontend tasks |
| 5b | beerfac_executing-large-model | Default Step 5: CP1 + P0 subskills (`decisions.md`, `state.json` `CP1:approved` → `P0:done`, `proj/PROJ-<X>` worktree + `scripts/`), then waves → code, tests, `5_progress/PROJ-<X>-progress.md` |
| 5 | beerfac_executing | Same contracts, full step-by-step procedure, for weaker writer models; hosts the subskills and scripts |
| 6 | beerfac_qa | E2E, security, simplicity, opposite-provider persona review; QA Test Results per PRD (interactive) or `5_progress/qa-finder-<ts>.md` (framework run, read-only finder); ledger records in `findings.json` |
| 7 | beerfac_documentation | Conditionally `README.md`, `docs/PROJECT.md`, `docs/TECHNICAL.md`; merges approved `AGENTS.md` candidates |
| 8 | beerfac_delivery (P8) | Conflict probe, PR (a GitHub pull request or GitLab merge request, via `gh` or `glab`) with rendered body, CI fix loop (max 3), Checkpoint 2 comment reconcile |

**Reading the numbers.** A bare number is a main-line step; a letter suffix is a variant at the same stage. `0a`/`0b`/`0c` are entry paths (0a defines a new product; 0c stands up a new repo without code and seeds its baseline; 0b extracts the baseline from an existing codebase — a bootstrapped repo never needs it); `1b`–`1e` run in sequence in the UI branch; `2b`/`2c` are optional product-side forks after requirements (`2b` packages PRDs for external experts on either track; `2c` reconciles returned review gaps into PRDs, concept and mockups); beerfac_concept's compact track writes the artifacts of 1, 2 and 3 in one session and hands off to 4; `2e` is the engineering-side receiving step for an external handoff (it replaces the `beerfac_1_concept` entry and feed Step 3 in the production repo); `5b` is the default Step 5 and `5` its full-procedure fallback. Checkpoint 1 and P0 are subskills of Step 5, not steps. A skill without a number is not a step: `beerfac_cross-review` is a mechanism invoked by producing skills (after concept, requirements, architecture, plans, P6 QA, P7 docs) and never routed to directly; `beerfac_bugfixing` (reported defect, regression, "why did tests miss this"), `beerfac_debt-collector_code`, `beerfac_debt-collector_tests`, `beerfac_setup`, `beerfac_sonar-cli`, `beerfac_vibecoder`, `beerfac_supabase-local-dev`, `beerfac_update-chain` run outside the chain and create no PROJ.

Each PROJ has its folder `<projects>/PROJ-<X>-<theme>/`; each subfolder carries the number of the skill that writes it (architecture and plans share `3-4_plan/`). Progress is one file, `5_progress/PROJ-<X>-progress.md`. Framework runs add machine state `state.json` (only via `scripts/chain state`) and stage-local findings ledgers (`<stage>/findings.json`, aggregated by `scripts/chain findings list`) (only via `scripts/chain findings`).

**Unattended runs:** once Step 5 has sealed `P0:done`, it asks once (`beerfac_5_executing/references/unattended-handoff.md`): run P5 to a PR unattended (`runner/run-phase.sh auto <X> <theme>`, detached; morning report `bash @SKILLS_HOME@/beerfac_chain/scripts/chain render report morning`), drive it to the PR in this session under `/goal`, or continue interactively.

## Two Tracks

Detect which delivery track applies before recommending a next step.

- **Full chain (in-repo build):** (new product: product-vision → bootstrap; existing codebase: intake, once) → (clarification) → concept → (UI prep 1b–1e) → requirements → architecture → plans → executing → QA → docs → delivery. This repo holds the implementation.
- **Product discovery (Linear handoff):** (beerfac_clarification) → beerfac_concept → beerfac_visual-companion → beerfac_prototyping (iterate) → beerfac_concept-sync → beerfac_requirements-engineer → optional beerfac_handoff-package, then stop. The user only does product management and hands a PRD to a developer via Linear and/or an external UI/UX expert. **No code is written here and there is no codebase.** Do not recommend Steps 3–7. When a reviewer returns PRD gaps, recommend `beerfac_review-reconcile` (2c).

A requested external `beerfac_handoff-package` is also available in the full chain; it does not switch tracks.

Discovery track when any holds: the concept's `Handoff Readiness` sets `Delivery track: discovery (Linear handoff)` (written by `beerfac_concept` at approval; a legacy concept without it: ask once); a `1d_prototypes/iteration-log.md` exists with stakeholder iterations but the repo has no application code; the user says they do discovery/PM only.

Notes: the folder structure is identical to the full chain (`beerfac_concept` creates it); git is optional (skip commit recommendations without a repo); brownfield discovery captures the existing product into `0_context/existing-state.md` during concept; `2b_handoff/` runs are immutable generated snapshots — after source artifacts change, recommend a new `beerfac_handoff-package` run, never edit a prior one.

## Detect Current State

**External receiver routing (before Rule 0):** An incoming product handoff or a `delivery-workspace.json` marker takes the optional receiving path. Route to **beerfac_handoff-refinement** before generic missing-PRD detection; it also handles a missing or uncertain team workspace through its [workspace contract](../beerfac_2e_handoff-refinement/references/workspace-contract.md), including per-code-repo baseline evidence. A coordination-only repo never routes to beerfac_product-vision or application intake; read-only evidence/questions need not wait for all intake baselines. Malformed markers are errors, not linear fallback. Source discovery completion does not establish receiving implementation readiness. No marker and no external request preserves the ordinary routing below.


**Rule 0 (baseline):** the curated baseline comes before any other chain step (framework runs need it for the P0 context bundles). `docs/PRODUCT.md` missing and code exists → **beerfac_intake** (0b). `docs/PRODUCT.md` missing and no code → **beerfac_product-vision** (0a). `docs/PRODUCT.md` present, but no application code and no `docs/ARCHITECTURE.md` § Stack → **beerfac_bootstrap** (0c), which scaffolds the repo and seeds the rest of the baseline; never intake on an empty repo. The discovery track skips bootstrap and intake (no codebase). Discovery for a single feature in an existing product → **beerfac_concept**, which captures the existing state into `0_context/`.

**Legacy layout rule:** PROJ folders with pre-rename subfolder names are detected as their current equivalents and never reported as "step missing". Mention the old layout once and offer the rename as an option, never a precondition: `references/legacy-layout.md`.

**Project list rule:** run `bash @SKILLS_HOME@/beerfac_chain/scripts/chain projects list`
before recommending anything. It prints every PROJ folder with its project
status (`planned | concept | building | shipped | dropped`, from its
`state.json`), its run, `Depends on` and `Waits for`. A PROJ with an entry
under `Waits for` waits — recommend that dependency instead; one marked
`(dropped)` will never ship, so name it as a product decision (remove or
replace the dependency). `planned` PROJs
are the natural candidates for **beerfac_concept** (1); a `dropped` one is never
recommended. Every PROJ folder carries a `state.json`: for one the list reports
without it, name the fix (`chain state init <X> <theme> planned|concept`). The
number of a new PROJ is what `chain projects next` prints.

**New tasks:** when the user names a task, apply [New-Task Triage](#new-task-triage) first; otherwise continue with the scan below.

Scan `<projects>/PROJ-*/` folders to find the latest PROJ. For each PROJ, check:

1. `1_concept/PROJ-<X>-concept.md` — concept written with Status `Approved concept`? → step 1 done. Status `Draft` → step 1 in progress: recommend resuming `beerfac_concept` on this PROJ (it continues from the draft).
2. `1b_visual-companion/layout-decision.md` + `layout-exploration.html` — visual companion present? → step 1b done
   - `layout-decision.md` lists `Carried Forward` → several candidates are still live; step 1d is not done whatever exists in `1d_prototypes/`; recommend `beerfac_prototyping` (1d) until one remains.
3. Project-mode detection: prefer `1b_visual-companion/layout-decision.md` → `Project Mode`. Fallback: scan for existing app shell/components/tokens. If no reusable app shell, component set, design tokens, or real screens exist → greenfield. If existing screens/components/tokens/navigation meaningfully constrain the feature → brownfield. If some structure exists but important design/component gaps remain → hybrid.
4. `1c_design/design-language.md` exists → step 1c done
5. `1d_prototypes/sitemap.html` + `1d_prototypes/implementation-handoff.md` + the screen sources referenced by the handoff — mockups and UI handoff present? → step 1d done. For legacy handoffs without screen references, check the screen HTML files (the sitemap alone is not a screen). Do not require HTML screens for component mode or a currently running server to recognize completed artifacts.
   - `1d_prototypes/iteration-log.md` with any entry marked `Affects concept: yes` **and** the concept has no `Concept Sync Log` entry covering that iteration → concept drifted, recommend `beerfac_concept-sync` (1e) before requirements.
   - The concept still lists `Candidate Directions` and `layout-decision.md` has a `Selected Direction` → recommend `beerfac_concept-sync` (1e) before requirements.
   - Concept contains a `Concept Sync Log` → step 1e done (`Handoff Readiness` alone does not count: `beerfac_concept` writes it at approval).
6. `2_PRDs/PROJ-<X>-PRD-*.md` — at least one PRD? → step 2 done. If `Handoff Readiness` is `discovery (Linear handoff)`, this PROJ is on the discovery track and is **complete at step 2** — do not recommend architecture. Optionally suggest `beerfac_handoff-package` (2b) for an external standalone deliverable.
   - `2b_handoff/*/README.md` exists → step 2b done; the latest dated handoff package is assembled.
7. `3-4_plan/PROJ-<X>-architecture.md` exists → step 3 done
8. `3-4_plan/PROJ-<X>-wave-*-plan.md` files exist → step 4 done (count waves by file glob)
8b. `state.json` exists → framework run; read `.phase` + `.status` via `bash @SKILLS_HOME@/beerfac_chain/scripts/chain state get <X> <theme> '.phase + ":" + .status'`: `CP1:pending`/`CP1:running` → step 5 at Checkpoint 1 only once wave plans exist; otherwise recommend the next missing producing step from the artifact scan above (architecture present but no wave plans → `beerfac_writing-plans`); `CP1:approved`/`P0:running` → step 5 at P0 setup; `P0:done` → P0 complete; `P5:*`–`P8:*` → that phase is running/done; `*:blocked` → run parked, point to `5_progress/stop-report.md`
9. `5_progress/PROJ-<X>-progress.md` exists → step 5 running or done. Do not read the file: `grep -c "Gate — PASSED" <progress.md>` against the number of wave plans.
   - Count equals the number of wave plans? → step 5 done
   - Any `2_PRDs/PROJ-<X>-PRD-*.md` has a `## QA Test Results` section, or `state.json` is at `P6:done` or later? → step 6 done
10. Check `docs/PROJECT.md` for the current PROJ **and** that the latest `docs(PROJ-<X>): Update project documentation` commit is newer than the latest `feat(PROJ-<X>-PRD-<Y>)`/`test(PROJ-<X>)` commit → step 7 done. Skill 7 may additionally update `README.md`, `docs/TECHNICAL.md`, approved `AGENTS.md` entries, and pointer-only `CLAUDE.md`, but only `docs/PROJECT.md` is guaranteed to exist.
11. For back-compat, also check flat old-style paths (`<projects>/PROJ-*-spec.md`, `<projects>/PROJ-*-plan.md`, `<projects>/concepts/`) — treat as legacy, still recognise but recommend the new structure for new work.

## New-Task Triage

When the user names a new task (as the skill argument, or in answer to "What do you want to do?"), advise which flow fits before routing by state. It applies after external receiver routing and Rule 0: a missing baseline comes first. A bare call in a repo with no PROJ asks that question once; a bare call where PROJs exist reports state as usual and does not ask. "Where am I?" is not a new task.

Advisory only: name the recommendation with a one-line reason (and the runner-up when it is close), and let the user overrule it. Infer from the description; ask only what it leaves open, one question at a time. End with the copyable start prompt from Session Boundary. If PROJs are in progress, list them after the recommendation (see Multiple PROJs); the user chooses.

| The task is | Recommend |
|---|---|
| A reported defect, regression, wrong behavior, or "why did the tests miss this" | **beerfac_bugfixing** (`/beerfac_bugfixing`): outside the chain, creates no PROJ |
| Free-form exploration of an idea in code before committing to a concept | **beerfac_vibecoder** (`/beerfac_vibecoder`) |
| A survey of larger refactors or architecture drift, no code change requested | **beerfac_debt-collector_code** |
| A slow, redundant or poorly protecting test suite; test cleanup or test coverage gaps | **beerfac_debt-collector_tests** |
| A small, well-bounded, non-bug change: one PRD and a handful of stories, no new screen or layout, no open product decision, no stack or baseline change, and not a discovery-track task (the PRD goes to an external developer in Linear: use **beerfac_concept**, steps 3 to 7 do not apply) | **beerfac_concept** (`/beerfac_1_concept`) on its compact track: concept, PRD and architecture in one session, then beerfac_writing-plans. Concept's fit gate keeps the full track if the task proves bigger |
| A new feature or product change (anything else) | The chain: **beerfac_concept** (`/beerfac_1_concept`). A `planned` PROJ that matches becomes that PROJ |

## Respond to the User

Tell the user the detected state (artifact path) and the next step, in one or two sentences:

| Detected state | Next step |
|---|---|
| The folder is not set up: no factory `.env` (`chain config` prints `# file: none`), or `chain mode` names a projects or docs folder that does not exist, or the top folder of several repos has no `WORKSPACE.md` | **beerfac_setup** (`/beerfac_setup`): mode, checkouts, settings; it hands each code repo to its entry skill |
| `docs/PRODUCT.md` + planned PROJs, repo still without code | **beerfac_bootstrap** (`/beerfac_0c_bootstrap`) — stack, scaffold, baseline; then **beerfac_concept** on the first planned PROJ |
| No PROJ folder | A task was named: [New-Task Triage](#new-task-triage). Otherwise **beerfac_concept** (`/beerfac_1_concept`) — it allocates PROJ-X and the folder. If a stakeholder must still explain the problem, **beerfac_clarification** (`/beerfac_1a_clarification`) first; a `<projects>/_clarification/*-stakeholder_brief.md` no concept cites → `/beerfac_1_concept <brief path>` when confirmed, else list its blocking open questions |
| Concept, UI feature, nothing further | **beerfac_visual-companion** (1b) before design, mockups and PRDs |
| Concept, backend/API feature | **beerfac_requirements-engineer** (2) |
| Visual Companion exists, no design language/mockups/PRDs | Follow a `## Design System State` decision in `layout-decision.md` ("skip knowingly" → **beerfac_prototyping** with greyscale wireframes). Else greenfield: **beerfac_frontend-design** (1c) → **beerfac_prototyping** (1d) → **beerfac_requirements-engineer** (2); hybrid with gaps: 1c lightly, then 1d, 2; brownfield: 1d, then 2 |
| Design language exists, no mockups | **beerfac_prototyping** (1d) — consumes the Visual Companion decision and design language |
| Mockups iterated, concept not synced | **beerfac_concept-sync** (1e) before requirements |
| Mockups, concept in sync (or no concept-affecting iterations), no PRDs | **beerfac_requirements-engineer** (2); mockups and handoff are required input. Discovery track: Linear handoff mode, the chain ends there |
| Discovery track, PRDs exist | The PRDs go to a developer in Linear; optionally **beerfac_handoff-package** (2b) for external UI/UX or devs. Steps 3–7 do not apply |
| Discovery track, package assembled | Zip the latest dated run under `2b_handoff/` and share it. Chain complete |
| PRDs, no architecture | **beerfac_architecture** (3) |
| Architecture, no wave plans | **beerfac_writing-plans** (4) |
| Wave plans, no state.json | **beerfac_executing-large-model** (5b): Checkpoint 1 (subskill, decision log, `CP1:approved`), P0 setup, then the waves; standalone preflights without the framework. Weaker writer model: **beerfac_executing** (5) |
| `CP1:approved`, no P0 | **beerfac_executing-large-model** (5b) runs P0, then asks once: unattended (`runner/run-phase.sh auto <X> <theme>`) or interactive |
| `P0:done`, no implementation | **beerfac_executing-large-model** (5b): asks once, unattended (`runner/run-phase.sh auto <X> <theme>`, dual-lane, ends with an open PR) or interactive |
| `*:blocked` | Run parked: read `5_progress/stop-report.md` (what happened, rescue branch, cleanup list); after the fix `bash scripts/chain state transition <X> <theme> <phase> running`, re-run the phase |
| Some waves passed | Next wave `<N>` with the variant the run started in (5b or 5; progress.md records it) |
| All waves passed, no QA | **beerfac_qa** (6) |
| QA passed, no docs | **beerfac_documentation** (7) — conditional README/PROJECT/TECHNICAL, approval of `AGENTS.md` candidates, `CLAUDE.md` pointer-only |
| Docs committed, no PR (framework run) | **beerfac_delivery** (8): conflict probe, PR from state.json + findings.json, CI polling, Checkpoint 2 |
| `P8:done` | PR open, waiting on Checkpoint 2: review and merge; **beerfac_delivery** (8) reconciles review comments (fix now / debt / reject) |
| Docs complete (standalone run, no state.json) | Ready for release |
| QA found bugs | Fix Critical/High, then re-run **beerfac_qa** |

## Multiple PROJs

List each PROJ with its current step (`PROJ-1-auth: Step 5 (executing) — wave 2 of 3`) and recommend the most advanced one first (finish what's started).

## Reference Skills

Not process steps. Root-cause debugging and verify-before-claiming-done discipline are written into `beerfac_5_executing/SKILL.md` (`references/debugging.md`). Stack skills, recommended when the project uses them: `tailwind-css` (1d, 3, 5) for class patterns, dark mode and design tokens; `nextjs-app-router-patterns` (3, 4, 5) for Server vs. Client Components, routing, data fetching. Step 5 subagents receive them automatically when their story touches UI (Tailwind) or the Next.js App Router.
