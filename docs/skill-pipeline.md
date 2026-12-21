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

## Decomposed Ideas

Step 1 clarifies the problem before comparing solution directions. Optionally, the PM first runs `beerfac_clarification` (1a) live with the stakeholder; it writes a standalone `<projects>/_clarification/<slug>-stakeholder_brief.md` that the PM later hands to `beerfac_concept`. If a brief or other usable clarification artifact is supplied, `beerfac_concept` reads it and skips the questions it answers. The concept records its source and carries the problem, success factors, non-goals, and constraints forward. A brief file is optional; no gate record is required. After clarification, Step 1 can split a broad seed into several PROJs before detailed concept intake. This is for product boundaries, not task management: PRDs split behavior inside one PROJ, and waves split implementation order.

After decomposition:

- Each PROJ gets its own concept, PRDs, architecture, plans, execution, QA, and docs.
- Downstream skills work one PROJ at a time and treat sibling PROJs as dependencies, context, or future scope.
- `beerfac_frontend-design` may be shared across tightly linked UI PROJs through one canonical `1c_design/design-language.md` with an `Applies To` section.
- `beerfac_wireframing` and `beerfac_prototyping` stay scoped to the current PROJ unless the user explicitly requests a combined UI review.

## Step Roles

| Step | Skill | Purpose |
|---|---|---|
| 0 | beerfac_guide | Detect current PROJ state and recommend the next step; advise which flow fits a new task |
| 0a | beerfac_product-vision | New product: `docs/PRODUCT.md` (what/who/non-goals) + one `planned` PROJ folder per PROJ of the cut (seed, `state.json` with project status and dependencies) |
| 0b | beerfac_intake | Existing codebase (brownfield): extract the curated `docs/` baseline by scan + interview, sealed via the checkpoint bootstrap variant |
| 0c | beerfac_bootstrap | New repo without code: decide the stack into `docs/ARCHITECTURE.md` § Stack, run the approved scaffold, verify build and tests green, seed the curated baseline, one bootstrap commit |
| 1a | beerfac_clarification (optional) | PM and stakeholder clarify the problem live into a standalone stakeholder brief: job to be done, owner, success factors with baselines and targets, non-goals, constraints, open questions |
| 1 | beerfac_concept | Find the root cause through an interview (or use a supplied brief), open the solution space, grill the picked direction, and write one solution-design document: the solution and what it changes for the user on every UI, with rough sketches. Its compact track also writes the PRD and architecture for a small bounded change and hands off to beerfac_4-dev |
| 1b | beerfac_wireframing | Explore UI structure before requirements; with open candidate directions, build one approach per candidate and narrow the set |
| 1c | beerfac_frontend-design | Define the design system for greenfield or hybrid UI work: tokens, component catalog, and the `/dev/components` showcase |
| 1d | beerfac_prototyping | Create component mockups in the PROJ folder using the existing app runtime, or standalone HTML without one; track iterations and runtime details in the handoff; with several carried-forward candidates, prototype each until one remains |
| 1e | beerfac_concept-sync | Reconcile iterated mockup changes and the chosen candidate direction back into the concept; set delivery track |
| 2 | beerfac_write-prd | Write PRDs, user stories, acceptance criteria, and edge cases; pass the required opposite-provider review before full-pipeline or Linear handoff |
| 2b | beerfac_handoff-package | Assemble a standalone, zippable handoff package for external UI/UX experts and developers (discovery endpoint or requested full-pipeline export) |
| 2c | beerfac_review-reconcile | Resolve PRD review gaps point by point; defer engineering items to a developer meeting (discovery endpoint or requested full-pipeline export) |
| 3 | beerfac_architecture | Produce the PROJ technical architecture for developers: load the system docs (`FACTORY_DOCS_DIR`) first, read the specs of every previous step of the PROJ as context and nothing from later steps, check the PRDs against the code, judge whether the current architecture fits (where it does not, or only with much added complexity, plan a decoupled new module or service), design the modules deep (design guidelines after Ousterhout's *A Philosophy of Software Design*), run the eight quality lenses (security, scalability, performance, reliability, observability, operational excellence, data migration, cost; one read-only subagent per lens that applies, answers recorded in `## Quality Attributes`; a `## Release Plan` from merge to production when operational excellence or data migration applies, whose `code` steps become wave tasks and whose other steps the PR body lists as a checklist), name the repositories touched and how each PRD is built on the current system |
| 4 | beerfac_4-dev | Approve inputs, plan, independently review, set up worktrees, execute and verify waves, integrate, run independent QA, document and deliver |

See [development](implementing-skill.md) for the resume contract and [the command map](how-it-works.md) for script ownership. Use `beerfac_status` for read-only inspection.

## Optional Skills

| Skill | Purpose |
|---|---|
| beerfac_factory | The `factory` command every skill calls (one entry point for the helper scripts) and the developer settings loader `factory-env.sh` (`factory config`, `factory projects`) |
| beerfac_bugfixing | Reproduce and diagnose one reported defect, prove a regression test red before the fix, dispatch a narrow repair, run at most three Ralph repair attempts, and explain why prior tests missed it; standalone evidence lives in `<projects>/_bugfixing/BUGFIX-YYYYMMDD-HHMM-<slug>/bugfix-report.md` |
| beerfac_debt-collector_code | Three-mode code-debt workflow over production code (test-suite debt excluded): **Discover** (default, read-only) runs a 2-wave parallel scan (standard-tier discovery + strong-tier evaluation scouts) producing PRD-ready opportunities, ADR candidates, fitness functions, and `pipeline-input.md` (no PROJ); **Execute** (opt-in, approval-gated) runs small, low-risk, easily reversible pure refactors via model-tiered subagents on an isolated git worktree branch with second-opinion review (no PROJ); **Promote** (opt-in, approval-gated) scaffolds a PROJ (`0_context/seed.md` + validated, cross-reviewed refactor PRD) so medium/large or architectural pure refactors enter `beerfac_architecture` directly, skipping `beerfac_concept` (behavior-changing opportunities still route to `beerfac_concept`) |
| beerfac_debt-collector_tests | Three-mode test-debt workflow over the test suite: **Discover** (default, read-only) runs baseline measurement + a 2-wave parallel scan (standard-tier lens scouts + strong-tier evaluation scouts) producing PRD-ready test-debt opportunities, ADR candidates, fitness functions, and `pipeline-input.md` (no PROJ); **Execute** (approval-gated, or pre-approved for non-protected items) executes bounded test-only work packages via model-tiered subagents on an isolated git worktree branch with second-opinion review on deletes/merges and `standard`/`strong` test-infrastructure changes and 3–5x flake stress runs (no PROJ); **Promote** (approval-gated) scaffolds a PROJ (`0_context/seed.md` + validated, cross-reviewed refactor PRD) so large or architectural test-infrastructure initiatives enter `beerfac_architecture` directly, skipping `beerfac_concept` (product bugs route to `beerfac_bugfixing`, production-code testability debt hands off to `beerfac_debt-collector_code`, and product-behavior/AC changes route to `beerfac_concept`) |
| beerfac_debt-collector_security | Three-mode security-debt and hardening workflow: **Discover** (default, read-only) runs threat-surface mapping + a 2-wave parallel deep security scan (5 standard-tier security scouts + 2 strong-tier evaluation scouts) producing urgent active findings, PRD-ready hardening opportunities, ADR candidates, fitness functions, and `pipeline-input.md` (no PROJ); **Execute** (opt-in, strictly approval-gated) runs small, low-risk, reversible behavior-preserving hardening packages via model-tiered subagents on an isolated git worktree branch with positive/negative control tests and mandatory second-opinion security review on every package (no PROJ); **Promote** (opt-in, approval-gated) scaffolds a PROJ (`0_context/seed.md` + validated, cross-reviewed hardening PRD) so medium/large or cross-cutting behavior-preserving security initiatives enter `beerfac_architecture` directly, skipping `beerfac_concept` (urgent active Critical/High flaws route to `beerfac_bugfixing`, and behavior/UX/RBAC/breaking-API changes route to `beerfac_concept`) |
| beerfac_vibecoder | Freeform exploratory coding on a scratch branch with a live-appended journal, distilled at wrap-up into a `pipeline-input.md` feature seed for `beerfac_1_concept` |
| beerfac_setup | Prepare a folder for the factory before the first skill runs: detect the repositories, pick single-repo or multi-repo, clone or create the `factory-projects` and `docs` checkouts, write the `.env` through `factory config set` and `factory config unset`, mark the workspace (`factory workspace init`), verify with `factory mode`, and hand each code repo to `beerfac_intake`, `beerfac_bootstrap` or `beerfac_product-vision` |
| beerfac_update | Update the local factory checkout to `main` (or a given ref), show which installed skills change, and run its installer for the current provider; project helper copies are left to Step 5's `factory sync` |
| sonar-cli | Set up and operate SonarScanner CLI and SonarQube CLI for project analysis, quality gates, and issue triage |
| beerfac_supabase-local-dev | Diagnose shared-local-Supabase-DB problems outside the pipeline's own P0/wave-gate flow: migration drift between git worktrees sharing one Postgres instance (keyed by `config.toml`'s committed `project_id`), RLS/grant surprises from testing as the `postgres` superuser, and `config.toml` vs. deployed truth; same `factory check migrations` check |

Claude-specific experimental or personal skills are intentionally excluded.
