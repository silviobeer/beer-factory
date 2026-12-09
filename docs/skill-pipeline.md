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
  S3 --> S4[4 beerfac_plan-implementation]
  S4 --> S5[5 beerfac_implementing: CP1 + P0 subskills, then waves]
  S5 --> S6[6 beerfac_qa]
  S6 --> S7[7 beerfac_documentation]
  S7 --> S8[8 beerfac_delivery + CP2]
  S8 -.open blocking findings.-> S6
```

**Before the first PROJ, once.** A new product runs
[`beerfac_product-vision` (0a)](../skills/beerfac_0a_product-vision/SKILL.md). Every repo
needs its curated baseline: a new repo runs
[`beerfac_bootstrap` (0c)](../skills/beerfac_0c_bootstrap/SKILL.md), which decides the stack
into `docs/ARCHITECTURE.md` § Stack, runs the approved scaffold until build and
tests are green and seeds the baseline; an existing codebase runs
[`beerfac_intake` (0b)](../skills/beerfac_0b_intake/SKILL.md), which extracts it. The
discovery track skips both because there is no codebase.

The factory serves two delivery tracks: the full in-repo build (Steps 1–7) and a **product discovery** track that stops at Step 2 and hands a PRD to a developer via Linear. See [PM / Product Discovery Track](pm-track.md).

PRD structure is checked before Step 2 review; Step 3 checks PRD inputs and architecture output; Step 4 checks both inputs and its plan/config output. CP1 repeats all three checks before approval. Failures return to the owning skill; reviews still judge meaning and completeness.

Through Step 4, each producing skill has its own user-started session, including the optional discovery skills. Finish the current skill's checks, automatic cross-review, reconciliation and required user review before handing off. End with a copyable prompt containing the next skill, workspace, PROJ, actual artifact paths and blockers; the next session reloads these inputs. Internal helpers and cross-review stay in the current session. `/compact` does not satisfy this boundary. Architecture hands off to beerfac_plan-implementation in a new session, and beerfac_plan-implementation hands off to Step 5 in another new session. Checkpoint 1 remains the joint approval of architecture and plans; no additional approval gate is introduced. Blocked artifacts return to their owning skill through the same session boundary.

`beerfac_cross-review`, `beerfac_factory`, `beerfac_bugfixing`, `beerfac_debt-collector_code`, `beerfac_debt-collector_tests`, `beerfac_debt-collector_security`, `beerfac_setup`, `beerfac_sonar-cli`, `beerfac_update` and `beerfac_vibecoder` intentionally sit outside this flow. Step 5 is one skill, `beerfac_5_implementing`: its SKILL.md holds the invariants and lead-only decisions, its `references/` the procedure it points to, and `validate.sh` caps the SKILL.md at 350 lines. `beerfac_cross-review` is a mechanism, not a step — it is invoked by producing skills and never routed to directly, which is why it carries no step number. Concept, requirements, architecture, and plan reviews start automatically as soon as their outputs are saved and applicable structure/cap checks pass, before user approval or handoff. Concept and requirements repeat the review automatically after user-requested changes. P6 QA and P7 documentation also require it. Use `beerfac_bugfixing` for a reported defect that needs reproduction, a narrow repair, regression-test proof, and test-escape analysis without starting a feature PROJ. Use `beerfac_debt-collector_code` in three modes over production code: **Discover** (default, read-only) runs a 2-wave parallel scan producing PRD-ready opportunities, ADR candidates, fitness functions, and `pipeline-input.md` (no PROJ); **Execute** (opt-in, approval-gated) applies small, low-risk, reversible pure refactors on an isolated worktree branch with second-opinion review (no PROJ); **Promote** (opt-in, approval-gated) scaffolds a PROJ with a validated, cross-reviewed refactor PRD for `beerfac_architecture` (skipping `beerfac_concept`), while behavior-changing opportunities route to `beerfac_concept`. Use `beerfac_debt-collector_tests` in three modes over the test suite: **Discover** (default, read-only) runs baseline measurement and a 2-wave parallel scan producing PRD-ready test-debt opportunities, ADR candidates, fitness functions, and `pipeline-input.md` (no PROJ); **Execute** (approval-gated, or pre-approved for non-protected items) executes bounded test-only work packages via model-tiered subagents on an isolated worktree branch with second-opinion review on deletes/merges and `standard`/`strong` test-infrastructure changes and 3–5x flake stress runs (no PROJ); **Promote** (approval-gated) scaffolds a PROJ with `0_context/seed.md` and a validated, cross-reviewed refactor PRD for `beerfac_architecture` (skipping `beerfac_concept`), while product bugs route to `beerfac_bugfixing`, production-code testability debt hands off to `beerfac_debt-collector_code`, and product-behavior/AC changes route to `beerfac_concept`. Use `beerfac_debt-collector_security` in three modes for security posture and hardening: **Discover** (default, read-only) runs threat-surface mapping and a 2-wave parallel deep security scan (5 standard-tier security scouts + 2 strong-tier evaluation scouts) producing urgent active findings, PRD-ready hardening opportunities, ADR candidates, fitness functions, and `pipeline-input.md` (no PROJ); **Execute** (opt-in, strictly approval-gated) runs small, low-risk, reversible behavior-preserving hardening packages via model-tiered subagents on an isolated worktree branch with positive/negative control tests and mandatory second-opinion security review on every package (no PROJ); **Promote** (opt-in, approval-gated) scaffolds a PROJ (`0_context/seed.md` + validated, cross-reviewed hardening PRD) so medium/large or cross-cutting behavior-preserving security initiatives enter `beerfac_architecture` directly, skipping `beerfac_concept` (urgent active Critical/High flaws route to `beerfac_bugfixing`, and behavior/UX/RBAC/breaking-API changes route to `beerfac_concept`). Use `beerfac_setup` once per repo or multi-repo folder before the first factory skill, and again when a code repo joins a workspace: it picks the mode, checks out what the mode needs, writes the settings and hands each code repo to its entry skill. Use `beerfac_sonar-cli` separately for SonarScanner/SonarQube CLI setup, analysis runs, and issue triage. Use `beerfac_vibecoder` for a freeform exploratory coding session on a scratch branch: it keeps a live journal while you experiment, then distills it into a `pipeline-input.md` that feeds `beerfac_1_concept` as raw input.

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
| 1 | beerfac_concept | Find the root cause through an interview (or use a supplied brief), open the solution space, grill the picked direction, and write one solution-design document: the solution and what it changes for the user on every UI, with rough sketches. Its compact track also writes the PRD and architecture for a small bounded change and hands off to beerfac_plan-implementation |
| 1b | beerfac_wireframing | Explore UI structure before requirements; with open candidate directions, build one approach per candidate and narrow the set |
| 1c | beerfac_frontend-design | Define the design system for greenfield or hybrid UI work: tokens, component catalog, and the `/dev/components` showcase |
| 1d | beerfac_prototyping | Create component mockups in the PROJ folder using the existing app runtime, or standalone HTML without one; track iterations and runtime details in the handoff; with several carried-forward candidates, prototype each until one remains |
| 1e | beerfac_concept-sync | Reconcile iterated mockup changes and the chosen candidate direction back into the concept; set delivery track |
| 2 | beerfac_write-prd | Write PRDs, user stories, acceptance criteria, and edge cases; pass the required opposite-provider review before full-pipeline or Linear handoff |
| 2b | beerfac_handoff-package | Assemble a standalone, zippable handoff package for external UI/UX experts and developers (discovery endpoint or requested full-pipeline export) |
| 2c | beerfac_review-reconcile | Resolve PRD review gaps point by point; defer engineering items to a developer meeting (discovery endpoint or requested full-pipeline export) |
| 3 | beerfac_architecture | Produce the PROJ technical architecture for developers: load the system docs (`FACTORY_DOCS_DIR`) first, read the specs of every previous step of the PROJ as context and nothing from later steps, check the PRDs against the code, judge whether the current architecture fits (where it does not, or only with much added complexity, plan a decoupled new module or service), design the modules deep (design guidelines after Ousterhout's *A Philosophy of Software Design*), run the eight quality lenses (security, scalability, performance, reliability, observability, operational excellence, data migration, cost; one read-only subagent per lens that applies, answers recorded in `## Quality Attributes`; a `## Release Plan` from merge to production when operational excellence or data migration applies, whose `code` steps become wave tasks and whose other steps the PR body lists as a checklist), name the repositories touched and how each PRD is built on the current system |
| 4 | beerfac_plan-implementation | Split independently verifiable stories into dependency-ordered waves; use expand–contract for wide migrations |
| 5 | beerfac_implementing | Checkpoint 1 and P0 through its subskills, then the waves under the wave gate, the Quality Gate and the QA handoff, with procedure reduced to intent and invariants; hosts the framework scripts and the references ([SKILL.md](../skills/beerfac_5_implementing/SKILL.md)) |
| 6 | beerfac_qa | Run E2E QA, security, the required opposite-provider seven-persona review (the only persona panel; its standards persona checks the diff against the repo's `docs/GUIDELINES.md` and `AGENTS.md`), simplicity review (what the Step 5 static and mutation gates cannot decide), and mutation-survivor input; strictly read-only finder in framework runs. A compact-track PROJ gets a risk-scaled QA profile (reduced persona panel and probes, escalating to full on any risk signal or Critical/High finding); every other PROJ always gets full QA |
| 7 | beerfac_documentation | Curate feature and technical docs, then merge approved AGENTS.md candidates |
| 8 | beerfac_delivery | Conflict probe against main, PR body rendered from state.json + findings.json (reviewer-first: summary with changed-file tree, before/after test evidence, merge danger as door and blast radius) and declared external prerequisites in wave-gate-config.json, bounded CI fix loop, Checkpoint 2 comment reconcile |

## Framework Runs (Agent Workflow, Stage 1 + Stage 2)

The script map (`factory <verb>`), the P0–P8 phases and which gate is a script or a review are on one page: [how-it-works.md](how-it-works.md). This section keeps the runner mechanics and points to the one source of each contract.

**Unattended runs, stop policy, morning report.** Once Step 5 has sealed P0,
it asks once whether to run P5 to the PR unattended, drive it in the current
session, or continue interactively
([unattended-handoff.md](../skills/beerfac_5_implementing/references/unattended-handoff.md)).
The detached runner drives P5 → P6 → P7 → P8 with dual Claude + Codex lanes, one
writer-orchestrator per phase and `state.json`/`findings.json` as the only
handoff; a failed writer, timeout, unsealed phase or red gate parks the run with
a rescue branch and a rendered stop report instead of continuing degraded, and a
missing or unauthenticated `codex` degrades to a model-opposite review lane,
flagged, never silent. The invariants, the pinned models and the stop policy are
in [runner/README.md](../runner/README.md#invariants-the-runner-owns); the stop
report is rendered from
[stop-report.md.tmpl](../skills/beerfac_5_implementing/templates/stop-report.md.tmpl)
and the cross-PROJ morning report on demand with
`bash ~/.claude/skills/beerfac_factory/scripts/factory render report morning`.
`factory timeline <X> <theme>` (`--json` for machine output) reports where a run
spent its time: per phase running, blocked and idle time (closing terminal phases
for `done`, `P8:done`, and `lifecycle: shipped|dropped`), cross-review rounds
with `findings_added` per round, commits, lanes and tokens, plus the
counter-metrics that keep speed honest: QA findings, finding lifecycle (time to
fix, reopens), rework commits after CP1, first-pass yield per wave (exact from
`acs.passed` when present), CI cycles, human attention events and every stop
with its reason. When the PROJ has an event log, four more sections follow:
worker initial load and token usage (every token and cost total states how many
workers reported it, with per-provider `matched`/`partial`/`missing` coverage,
Codex cost shown as unavailable, duplicated Claude preamble tokens when present,
explicit story first-pass verdicts `yes`/`no`/`blocked`/`untested` from script
evidence, and separate-scope reconciliation between runner lanes and worker
transcripts without summing them), the `outer_ralph` and `wave_gate` loops
(outcomes `first_pass | resolved | blocked_external | escalated`, with
`end_reason`), the gate and Quality Gate breakdown (top-level sequential stage
timings separate from nested work — Dev server, Build, CodeRabbit — and
non-additive waits, plus reuse, quality streams, friction) and root cause and
attribution, listed finding by finding. Records read from evidence files
instead of events are labelled so. `factory timeline --all [projects-dir] [--last N] [--format md|json]`
gives one row per PROJ for comparing runs. Stop reasons come from
`factory state transition … blocked --reason`, CI cycles from `factory state append
… .pr.ci_rounds`; whatever a run never recorded reads "not recorded" or "n/a".
Lane tokens are what the provider reports, never an estimate: Claude lanes
(`--output-format json`) report input, output, cache, cost and `session_id`,
Codex lanes their `tokens used` total (and `session_id` when reported). Every
phase also appends telemetry to the PROJ's event log `logs/events.jsonl` through
`factory log` (never gate evidence). `factory log collect-usage` is a manual
diagnostic: run by hand, it records each worker's real token usage from the
Claude subagent transcripts and Codex rollouts, binding via `session_id` or
`attempt_id` (`Attempt: <id>`) first and falling back to verified brief-read /
`Brief: <ID>` heuristics (rejecting errored brief reads).

**Worktree and shared resources.** P0 creates or resumes a persistent sibling
worktree for `proj/PROJ-X` that the runner re-enters for every later phase;
source and dependencies are isolated, while `.env.local`, the development
database and the hosted-auth budget are explicitly shared. Migrations and
auth-consuming commands run under `factory worktree with-shared-lock`
(exclusive by default; proven independent fixture lifecycles may opt into
`--shared`), and `factory check preflight` plus every `factory gate wave` run
`factory check migrations` on Supabase projects. The worktree contract is in
[setup.md §1](../skills/beerfac_5_implementing/subskills/setup.md), lock diagnosis
and worker handover in
[worker-lifecycle.md](../skills/beerfac_5_implementing/references/worker-lifecycle.md),
and the guarded post-merge cleanup in
[beerfac_8_delivery/SKILL.md](../skills/beerfac_8_delivery/SKILL.md) (the worktree stays
while the PR is open and is removed only after an authoritative `MERGED` state
with green CI on that exact head). The PROJ event log is not in the worktree:
in a single-repo layout it is the control checkout's file (`factory log path`),
and cleanup absorbs any worktree-local copy into it before the removal.

**Wave gate.** Wave plans carry structured AC/test-file mappings, targeted
regressions, auth-budget metadata and deterministic route expectations, and
`factory gate wave` certifies the current wave's ACs plus declared regressions —
not every earlier AC — so structure and quality are judged by tools that fail
(optional `complexity_cmd`, `arch_rules_cmd`, `selection_check_cmd`) and fed
back through the existing recovery stages, not by a cleaner agent. An
authorized `external_dependency` keeps the AC and test and parks the wave as
`blocked_external` (exit 76) without a certificate. The gate contract is the
[wave gate reference](../skills/beerfac_5_implementing/references/wave-gate.md#wave-gate),
the config fields and judgment rules are in
[wave-gate-config.md](../skills/beerfac_4_plan-implementation/references/wave-gate-config.md),
and the recovery stages in
[Wave-Scoped Outer Ralph](implementing-skill.md#wave-scoped-outer-ralph).

Stage 2 adds the bootstrap and the full context system:

- **`beerfac_intake` (0b), once per existing codebase:** scan → provenance-marked drafts of the
  curated docs baseline → developer interview → checkpoint-subskill bootstrap
  reconcile → sealed baseline commit in the code repo, in multi-repo plus the
  intake decisions in `factory-projects` and the repo's map entry in the `docs`
  repo (`factory check intake`; no state.json —
  beerfac_concept (1) creates one per PROJ). See
  [beerfac_0b_intake/SKILL.md](../skills/beerfac_0b_intake/SKILL.md).
- **`beerfac_bootstrap` (0c), once per new repo:** stack decision into
  `docs/ARCHITECTURE.md` § Stack → approved scaffold → build and test green →
  seeded baseline → `factory check caps --require-baseline` → one bootstrap commit
  (no state.json). See [beerfac_0c_bootstrap/SKILL.md](../skills/beerfac_0c_bootstrap/SKILL.md).
- **Worker context files:** every story or role worker reads exactly one compiled file named
  by path in its spawn prompt (micro-fixer and explore spawns get none) — nothing is pasted, no hook, no lock — so a
  story's context is bounded by its role's token budget and the plan hash on
  the file's first line. The P0 sequence and the file layout are in
  [how-it-works.md](how-it-works.md#p0-one-setup-run) and
  [What a worker file contains](how-it-works.md#what-a-worker-file-contains);
  the compile step in
  [setup.md §6](../skills/beerfac_5_implementing/subskills/setup.md); what each
  role gets (`inject` lists and budgets) in the
  [role manifests](../skills/beerfac_5_implementing/manifests/roles/).
- **Minimal by default:** the minimalism rules are part of the implementer
  role manifests (and `micro-fixer`), so every tier-1 worker file carries
  them.
- **P7 curation + gates:** `beerfac_documentation` (7) curates `docs/` and
  `src/**/agent.md` in place, then must pass FORM (`factory check caps`; all
  caps are defined once in that script's header — `factory check caps --help`
  prints them) and
  TRUTH (a `beerfac_cross-review` of the docs delta against the PROJ diff; Critical/High
  block the phase). The runner re-verifies both gates after the seal.
- **`beerfac_cross-review`:** opposite-vendor review mechanism — a Claude
  author is reviewed by Codex and the reverse, and an Antigravity author routes
  by `--author-model` (Gemini models to the strongest Claude model, or to Codex
  when Claude is unavailable, neither degraded; Claude models like a Claude
  author). Without Codex for a Claude author, the strongest non-author Claude
  model takes over, flagged degraded (the seven-persona QA fallback runs on the
  strongest Claude model even when it is the author's). Active call sites: required
  PRD review in Step 2, automatic concept/architecture/plan reviews, the required
  P6 QA seven-persona review, and the P7 docs truth gate. Routing, rounds and
  size limits are in
  [beerfac_cross-review/SKILL.md](../skills/beerfac_cross-review/SKILL.md#routing-and-output-integrity);
  the pinned writer/review models in
  [runner/README.md](../runner/README.md#invariants-the-runner-owns).
- **Integration-focused PROJ gate:** once every wave passes, the PROJ quality
  gate reviews only the assembled cross-wave diff from `BASE_SHA` rather than
  replaying wave ACs, plus build, declared quality-phase tests, lint, optional
  mutation hardening and Sonar once at PROJ end; Sonar and mutation survivors
  that outlive their bounded fix rounds are carried forward to QA instead of
  blocking. The gate sequence, status lines and carry-forward rules are in
  [quality-gate.md](../skills/beerfac_5_implementing/references/quality-gate.md);
  the overview in [PROJ Quality Gate](implementing-skill.md#proj-quality-gate).
- **Hard gates:** P6 cannot seal with an open Critical/High finding. P7
  cannot seal unless the curated docs pass both FORM (`factory check caps`)
  and TRUTH (a `beerfac_cross-review` that actually ran this P7 with no blocking
  findings left). The runner independently re-verifies every gate after its
  seal.
- **Bounded evidence retention:** CodeRabbit's raw output is kept because
  the local gate parses it; CI and Sonar reports stay in their source
  systems, while the PROJ gate retains only command logs and task-receipt
  hashes. `beerfac_cross-review` persists validated normalized findings, not full
  model responses that may carry sensitive context.

For a detailed explanation of Step 5 loops, gates, proof files, and QA handoff, see [Implementing Skill](implementing-skill.md).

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
