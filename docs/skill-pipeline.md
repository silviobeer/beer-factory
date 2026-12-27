# Skill Pipeline

## Artifact language

From `beerfac_write-prd` (Step 2) onward, all newly authored artifacts are
English, including PRDs, review findings, plans, handoffs, worker/QA reports,
documentation and PR descriptions. Conversation may use the user's language.
Identifiers, verbatim source evidence and required product localization are
preserved. Non-English canonical ACs are revised and approved in their owning
PRD before downstream verbatim copying; a planner does not translate them.

## Flow

```mermaid
flowchart LR
  S0[0 beerfac_guide · routes any PROJ state] --> S0A[0a beerfac_product-vision · new product]
  S0 --> S0B[0b beerfac_intake · existing codebase]
  S0A -->|full pipeline, new repo| S0C[0c beerfac_bootstrap · new repo: stack, scaffold, baseline]
  S0A -.discovery track.-> S1
  S0B --> S1[1 beerfac_concept]
  S0C --> S1
  S0 --> S1
  S0 -.optional.-> S1A[1a beerfac_clarification · with stakeholder]
  S1A --> S1
  S1 -->|UI feature| S1B[1b beerfac_wireframing]
  S1 -->|backend / API only| S2[2 beerfac_write-prd]
  S1B -->|design system needed| S1C[1c beerfac_frontend-design]
  S1C --> S1D[1d beerfac_prototyping]
  S1B -->|brownfield| S1D
  S1D -->|concept affected or candidates open| S1E[1e beerfac_concept-sync]
  S1D --> S2
  S1 -.compact track: small bounded change.-> S4
  S1E --> S2
  S2 -.on request, either track.-> S2B[2b beerfac_handoff-package]
  S2 -.discovery: Linear handoff.-> DEV([developer / external experts])
  S2B -.-> DEV
  DEV -.review returns gaps.-> S2C[2c beerfac_review-reconcile]
  S2C -.reconciled PRDs.-> S2
  S2C -.new dated run.-> S2B
  S2 -->|full pipeline| S3[3 beerfac_architecture]
  S3 --> S4[4 beerfac_4-dev]
  S4 --> M([Human merge])
  S0 -.technical change.-> T[beerfac_tech-concept] --> S3
  S1 -.asynchronous clarification.-> Q[beerfac_stakeholder-questions] --> S1
```

**Before the first PROJ, once.** A new product runs
[`beerfac_product-vision` (0a)](../skills/beerfac_0a_product-vision/SKILL.md). Every repo
needs its curated baseline: a new repo runs
[`beerfac_bootstrap` (0c)](../skills/beerfac_0c_bootstrap/SKILL.md), which decides the stack
into `docs/ARCHITECTURE.md` § Stack, runs the approved scaffold until build and
tests are green and seeds the baseline; an existing codebase runs
[`beerfac_intake` (0b)](../skills/beerfac_0b_intake/SKILL.md), which extracts it. The
discovery track skips both because there is no codebase.

The discovery track ends with reviewed PRDs and optional external handoff. Full development begins after reviewed architecture. Each producing skill through the start of Step 4 uses a new user-started session. Finish checks and reviews before giving the next prompt with the exact project ID, workspace, artifact paths and blockers. Automatic checks and internal phases stay in the current session.

For compact work require one PRD, one to three stories in existing modules, settled product behavior and no new screen, layout, baseline change, live migration, integration or trust boundary. Escalate scope growth to the full track. Technical work preserves agreed behavior. Return product changes to discovery.

## Technical work

Start [beerfac_tech-concept](../skills/beerfac_1_tech-concept/SKILL.md) with a problem, proposal, prerequisite seed or selected debt opportunity. Trace the current system, challenge the strategy and define tests for protected behavior. Product decisions go to `beerfac_concept` and defects to `beerfac_bugfixing`.

The technical skill owns allocation and writes the standard concept and PRDs in one session. One independent requirements review also covers the concept. After explicit joint approval, start architecture in a new session. Existing promoted projects with only a seed and PRDs can resume here using their original ID. Preserve any approved requirements until revision is authorized.

## Decomposed Ideas

Step 1 clarifies the problem before comparing solution directions. Optionally, the PM first runs `beerfac_clarification` (1a) live with the stakeholder; it writes a standalone `<projects>/_clarification/<slug>-stakeholder_brief.md` that the PM later hands to `beerfac_concept`. If a brief or other usable clarification artifact is supplied, `beerfac_concept` reads it and skips the questions it answers. The concept records its source and carries the problem, success factors, non-goals, and constraints forward. A brief file is optional; no gate record is required. After clarification, Step 1 can split a broad seed into several PROJs before detailed concept intake. This is for product boundaries, not task management: PRDs split behavior inside one PROJ, and waves split implementation order.

After decomposition:

- Each PROJ gets its own concept, PRDs, architecture, plans, execution, QA, and docs.
- Downstream skills work one PROJ at a time and treat sibling PROJs as dependencies, context, or future scope.
- `beerfac_frontend-design` may be shared across tightly linked UI PROJs through one canonical `1c_design/design-language.md` with an `Applies To` section.
- `beerfac_wireframing` and `beerfac_prototyping` stay scoped to the current PROJ unless the user explicitly requests a combined UI review.
- Step 1d shares a working draft after checking the primary journey, remaining top-level screens, risky interactions and a constrained layout. New or complex journeys receive an independent UX review before approval. Recheck affected paths after edits. External component handoffs still require captures of approved states.

## Step Roles

| Step | Skill | Purpose |
|---|---|---|
| 0 | [`beerfac_guide`](../skills/beerfac_0_guide/SKILL.md) | Choose the next step from the task, project evidence and dependencies. |
| 0a | [`beerfac_product-vision`](../skills/beerfac_0a_product-vision/SKILL.md) | Agree on the audience, goals and non-goals in `PRODUCT.md`. Create a planned project for each part of the product. |
| 0b | [`beerfac_intake`](../skills/beerfac_0b_intake/SKILL.md) | Inspect an existing codebase, resolve gaps with the developer and seal the documentation baseline. |
| 0c | [`beerfac_bootstrap`](../skills/beerfac_0c_bootstrap/SKILL.md) | Agree on the stack, scaffold a new repository, verify the build and tests and commit the baseline. |
| 1a | [`beerfac_clarification`](../skills/beerfac_1a_clarification/SKILL.md) | Interview a stakeholder live and capture a reusable problem brief. |
| 1 | [`beerfac_concept`](../skills/beerfac_1_concept/SKILL.md) | Compare solutions and document the agreed direction. For compact changes, include the PRD and architecture. |
| 1b | [`beerfac_wireframing`](../skills/beerfac_1b_wireframing/SKILL.md) | Compare UI layouts and record the selected direction or remaining candidates. |
| 1c | [`beerfac_frontend-design`](../skills/beerfac_1c_frontend-design/SKILL.md) | Define missing design tokens, components and the showcase. |
| 1d | [`beerfac_prototyping`](../skills/beerfac_1d_prototyping/SKILL.md) | Build interactive mockups, test the remaining candidates and record the UI handoff. |
| 1e | [`beerfac_concept-sync`](../skills/beerfac_1e_concept-sync/SKILL.md) | Resolve prototype changes and update the concept before requirements. |
| 2 | [`beerfac_write-prd`](../skills/beerfac_2_write-prd/SKILL.md) | Write stories, acceptance criteria and edge cases. Use combined review at architecture for settled in-repo work. Review discovery and high-risk requirements here. |
| 2b | [`beerfac_handoff-package`](../skills/beerfac_2b_handoff-package/SKILL.md) | Export a self-contained dated package and optional ZIP for external readers. |
| 2c | [`beerfac_review-reconcile`](../skills/beerfac_2c_review-reconcile/SKILL.md) | Resolve feedback with the product owner and record outstanding engineering decisions. |
| 3 | [`beerfac_architecture`](../skills/beerfac_3_architecture/SKILL.md) | Check PRDs against the system, resolve prerequisites, assess quality attributes and document the design and any release plan. |
| 4 | [`beerfac_4-dev`](../skills/beerfac_4-dev/SKILL.md) | Approve inputs, review the wave plan, execute in isolated worktrees and verify with independent QA before documentation and delivery with an offline change map per repository. |

See [development](implementing-skill.md) for the resume contract and [the command map](how-it-works.md) for script ownership.

## Review and alternate paths

| Skill | Purpose |
|---|---|
| [`beerfac_status`](../skills/beerfac_status/SKILL.md) | Inspect progress, dependencies and blockers without changing state. |
| [`beerfac_stakeholder-questions`](../skills/beerfac_stakeholder-questions/SKILL.md) | Collect asynchronous answers and reconcile them with the original evidence. |
| [`beerfac_tech-concept`](../skills/beerfac_1_tech-concept/SKILL.md) | Challenge technical proposals or promoted debt and review the concept and PRDs together. |
| [`beerfac_cross-review`](../skills/beerfac_cross-review/SKILL.md) | Independently review artifacts and record actionable findings. |

## Optional Skills

| Skill | Purpose |
|---|---|
| [`beerfac_factory`](../skills/beerfac_factory/SKILL.md) | Find helper commands, inspect settings and locate project artifacts. |
| [`beerfac_setup`](../skills/beerfac_setup/SKILL.md) | Configure a single repository or a workspace and verify each checkout. |
| [`beerfac_update`](../skills/beerfac_update/SKILL.md) | Preview and reinstall skills from the linked factory checkout at a branch or tag. |
| [`beerfac_4-dev-one_shot`](../skills/beerfac_4-dev-one_shot/SKILL.md) | In a fresh session after architecture, run `beerfac_4-dev-one_shot PROJ-<X>-<theme>` for a small single-repo change. The coordinator groups work by behavior and parallelizes only independent tasks with separate files and agreed interfaces. An independent QA subagent must run repository validation and verify each acceptance criterion on the combined local diff. Link the offline HTML change map under `5_progress/`. Pipeline state stays unchanged. |
| [`beerfac_vibecoder`](../skills/beerfac_vibecoder/SKILL.md) | Explore on a scratch branch and turn the journal into a seed for `beerfac_concept`. |
| [`beerfac_bugfixing`](../skills/beerfac_bugfixing/SKILL.md) | Reproduce one defect, demonstrate a failing test and verify the narrow repair on the original path. |
| [`beerfac_sonar-cli`](../skills/beerfac_sonar-cli/SKILL.md) | Configure a scan, check coverage and quality gates and triage issues. |
| [`beerfac_supabase-local-dev`](../skills/beerfac_supabase-local-dev/SKILL.md) | Diagnose migration drift, grants and row-level security in a shared local database. |

All collectors default to **Discover**, a read-only scan of the target repository. **Execute** applies approved, bounded changes in an isolated worktree. **Promote** passes selected evidence to `beerfac_tech-concept`, which owns project allocation.

## Debt collectors

| Skill | Purpose |
|---|---|
| [`beerfac_debt-collector_code`](../skills/beerfac_debt-collector_code/SKILL.md) | Flag every verified refactoring need in scope and prioritize up to five proposals. Trace costly changes across data structures, interfaces, ownership boundaries and duplicated business rules. Discovery reuses matching Sonar evidence by default and continues locally without a scan when data is missing or stale. Four discovery scouts and two reviewers inform an offline `architecture.html` comparing current and proposed modules, dependencies, data structures, function contracts, verified flags and metrics. Rebuild from the Markdown records and `architecture.json` with `factory render debt-code <run-folder>`. |
| [`beerfac_debt-collector_design`](../skills/beerfac_debt-collector_design/SKILL.md) | Review UI composition, variant APIs, interaction states and token use. Identify duplicated UI and propose missing components with concrete callers and interfaces. Use parallel scouts for independent checks and a separate reviewer for the report and each approved change. Compare current and proposed structures in `component-map.html` with `factory render debt-design <run-folder>`. |
| [`beerfac_debt-collector_tests`](../skills/beerfac_debt-collector_tests/SKILL.md) | Compare current and proposed test protection in `test-map.html`, measure suite health, isolate flaky or slow tests and repair test coverage. |
| [`beerfac_debt-collector_security`](../skills/beerfac_debt-collector_security/SKILL.md) | Compare documented controls and planned verification in `control-map.html`. Route urgent findings and verify hardening with positive and negative controls and independent review. |

Each collector's HTML file is the primary offline report. Search the contents or follow a map finding to its numbered recommendation. The renderer includes the full Markdown report, next action, decision proposals, verification checks, evidence and any suite baseline, orientation or threat surface. Execute refreshes it with packages and results when available. Keep the source records for automation and review. Security reports include redacted urgent handoffs outside the graph and must stay local.
