# How the Factory Works

Start here if you have not used the factory before. This page explains the part that is easy to miss from the skill list: **which steps are scripts that refuse to continue, and which are an agent's judgment**, and how a PROJ moves from the approved plan (P0) to the merge request (P8). The step-by-step skill roles are in [skill-pipeline.md](skill-pipeline.md); installation is in [installation.md](installation.md).

## Two layers

- **Skills** are written procedures an agent follows (concept, requirements, architecture, plans, implementing, QA, docs, delivery). They decide things.
- **Scripts** are small deterministic programs the skills call. They record state, check gates, render documents and manage the worktree. They apply fixed rules and either succeed or refuse; choosing scope, assessing findings and approving work stays with agents or humans.

Every script is reached through one entry point, **`factory <verb> [<sub>] [args…]`**. A synchronized repo has it at `scripts/factory` (`bash scripts/factory state get …`); before the first sync, call the installed copy `~/.claude/skills/beerfac_factory/scripts/factory` (Codex: `~/.agents/skills/…`, Antigravity: `~/.gemini/config/skills/…`), which finds all helpers in the installed skills. `factory` only looks up the script and runs it unchanged: same arguments, same exit code, same output. `factory --list` prints the table below, `factory --where <verb> [<sub>]` prints the script it would run.

## The five script kinds

Every dispatcher action belongs to exactly one kind. A script can implement actions of different kinds: `factory quality` records evidence while `factory quality seal` checks it. Only Record actions directly write `state.json`, `findings.json` and `quality-*.json`; other helpers delegate changes to those writers. Other outputs, such as `ralph-wave-N.json`, belong to the gate producing them; Renderers write only their output documents (`factory render context` also refreshes the `factory-*` agent files); Gates answer with an exit code and a report.

| Kind | Contract | `factory` verbs → script |
|---|---|---|
| **Record** | The only way to write one file. Validates every write. | `factory state` → state.sh · `factory findings` (with `factory findings harvest`) → findings.mjs · `factory quality` → quality.mjs |
| **Gate** | Refuses to continue: exit 0 or non-zero, report on stdout. | `factory gate wave` → wave-gate.sh · `factory check risk` → risk-check.sh (always exit 0, the `fast`/`full` verdict is line 1) · `factory quality seal` → quality.mjs · `factory check inputs` → resolve-inputs.mjs · `factory check prds` → validate-prds.mjs · `factory check architecture` → validate-architecture.mjs · `factory check plan` → validate-wave-plan.mjs · `factory check concept` → validate-concept.mjs (template headings of the concept; `--profile proj` adds the Open Questions block across the PROJ's documents) · `factory check preflight` → preflight.sh · `factory check migrations` → migration-drift-check.sh · `factory check caps` and `factory check intake` → curation.sh · `factory check conflicts` and `factory check ci` → delivery.sh |
| **Renderer** | Turns data into a document. Never writes `state.json`, `findings.json` or `quality-*.json`. | `factory render context` → compile-context.mjs · `factory render slice` → story-slice.mjs · `factory render registry` → gen-component-registry.mjs · `factory render pr` and `factory render report` → render.mjs · `factory timeline <X> <theme>` and `factory timeline --all` → timeline.mjs (read-only efficiency report) · `factory projects list` → projects.sh (every PROJ folder with its project status, run and open dependencies) |
| **Environment** | Changes the repo or the machine: worktree lifecycle, helper sync; reads the developer's settings. | `factory pr create`, `factory pr view` and `factory pr comments` → delivery.sh (GitHub pull request or GitLab merge request) · `factory worktree` → worktree.sh · `factory sync` → sync-framework.mjs · `factory config [KEY]` → factory-env.sh (prints the factory `.env` settings in effect) · `factory config set` and `factory config unset` → factory-env.sh (edit one setting in the `.env` behind the link) · `factory projects` → factory-env.sh (prints the projects folder every artifact goes to) · `factory mode` → factory-env.sh (prints whether the repo runs single-repo or multi-repo, and why) · `factory workspace init` → factory-env.sh (writes `WORKSPACE.md` into the top folder of a multi-repo workspace) · `factory projects pull` → projects.sh (fast-forwards the repository that holds the projects folder; `beerfac_concept` runs it first) · `factory projects next` → projects.sh (the next free PROJ number, read from the PROJ folders) |
| **Review** | Starts a reviewer from the opposite provider and normalizes what it returns. | `factory review` → cross-review.sh · `factory review claude` → review-with-claude.sh · `factory review codex` → review-with-codex.sh |

Stack-specific add-ons are separate scripts on purpose, so projects without that stack are unaffected: `factory check migrations` (Supabase projects) and `factory render registry` (projects with a component library). `factory check preflight` and `factory gate wave` call them when they apply.

Not behind `factory`: `env-local.sh` and `compat.sh` (libraries the gates `source`), `merge-project-settings.sh` (Claude only, run once per project by hand), and the phase runner `runner/run-phase.sh`, which drives unattended runs.

Document structure is checked where it is produced: Step 2 runs `factory check prds <prd-directory>` before user/provider review and after edits. Step 3 validates its PRD inputs, then runs `factory check architecture <architecture-file> <prd-directory>` before architecture review. Step 4 checks both inputs before planning and checks its plan/config output. CP1 repeats all three gates before approval. These gates do not judge completeness or technical sense. New validators exit 0 for valid structure, 1 for invalid documents, 2 for unreadable input and 64 for wrong invocation; they write nothing.

The shared document and architecture readers do no I/O or process control. Their adjacent copies are byte-checked, and sync installs one copy of each into the project's flat scripts directory. Context compilation and story slicing use the same readers while keeping historical exit codes and legacy architecture fallbacks. Older artifacts passed back into Steps 3, 4 or CP1 must be corrected by the owning skill; already approved P5 runs gain no retrospective document gate.

## External product inputs

An explicit `external-handoff.json` in the PROJ directory selects the optional
[receiving contract](../skills/beerfac_2e_handoff-refinement/references/input-contract.md).
The resolver and findings helpers refuse a marker beside `2b_handoff/`: refinement
never shares the source product project.
`factory check inputs <project-directory>` checks hashes, source identities, scope,
response provenance and readiness. `--allow-blocked` bypasses readiness blockers
only for read-only refinement of structurally valid inventories. A requirement
with `repositories: []` is an explicit `ownership unresolved` blocker rather than
a forced mapping. Missing mappings for owned requirements, invalid structure and
integrity failures still fail; the flag never authorizes implementation. Existing linear PRD checks remain
unchanged when no marker exists.

PRD/architecture/plan gates, context compilation and story slicing use the same
input resolver. Worker and reviewer contexts receive approved responses and
separate engineering criteria with source provenance, plus relevant unresolved
questions and unapproved answers clearly marked as non-authoritative. Complex
source criteria can use the lossless `external-ac` literal described in the
[receiving contract](../skills/beerfac_2e_handoff-refinement/references/input-contract.md#consumers-and-checks):
Markdown boundaries, CRLF and significant whitespace remain intact, and exact
source comparison still applies. Received product files are never normalized to
fit the plan parser.

After changing external inputs or product answers, rerun
`factory render context compile <X> <theme>` before spawning workers. The companion
`factory render context check <X> <theme>` validates freshly rendered content in
memory; it does not compare existing worker files with that content or certify
their freshness. Framework sync installs the shared reader with its consumers.
QA evidence stays outside immutable source files. `factory render pr`
includes repo scope, dependencies and shared integration evidence; an absent or
stale shared report remains pending even if the current repo's tests pass.

Optional `engineeringStories` declarations give standalone technical work IDs
such as `PROJ-7-ENG-US-1`, with rationale, engineering authority and testable
`ENG-AC-*` criteria. The same gates reject undeclared stories and missing criteria;
architecture records their coverage, and worker contexts carry their technical
constraints and applicable approved product answers. A repository can own only
technical stories without synthetic product PRDs. Dependencies use the existing
wave order and pinned repository prerequisites. Ordinary implementation details
remain tasks within their product story.

## The phases at a glance

The state machine in `state.json` has the phases `CP1 → P0 → P5 → P6 → P7 → P8 → done`. Every PROJ folder carries a `state.json`: `beerfac_product-vision` creates it for a `planned` PROJ, step 1 (concept) with the PROJ folder otherwise; `beerfac_handoff-refinement` initializes each implementation repo's local state on the external route. Next to the run it holds the project status (`lifecycle`: `planned | concept | building | shipped | dropped`) and `depends_on`; `factory projects list` prints both for every PROJ, and `factory projects next` the next free PROJ number. There is no roadmap file. New state stays `CP1:pending` until Checkpoint 1 approves architecture and plans. The phase numbers P5–P8 follow the step numbers 5–8, and P0 is the setup that precedes step 5's implementation work.

| Phase | Call | Reads | Writes |
|---|---|---|---|
| **CP1** — approve the plan | `factory check prds`, `factory check architecture`, `factory check plan`, `factory render context check`, then `factory state transition … CP1 approved` | wave plans, `wave-gate-config.json`, PRDs | `state.json` via `factory state` (phase, and the path of the decision log); the log itself, `decisions.md`, is written by the checkpoint subskill |
| **P0** — setup | see the P0 diagram below | the approved plans, `docs/` | worktree, `state.json`, `scripts/`, worker files |
| **P5** wave start | git tag `wave-N-start-PROJ-X`, `factory render context compile <X> <theme> --wave N` | the wave plan, `progress.md` | `context/workers/wave-N/*.md` |
| **P5** worker | reads its one file; `factory worktree with-shared-lock -- <cmd>` for migrations and auth commands | its worker file | code and tests |
| **P5** wave gate | `factory gate wave --ac-only N`, then `factory gate wave N`, then `factory state set … .waves` | code, `wave-gate-config.json` | `ralph-wave-N.json`, the `### Wave N Gate — PASSED` block in `progress.md` |
| **P5** quality gate | `factory quality <X> <theme> run build\|coverage\|sonar\|lint`, `factory quality <X> <theme> review <report>`, `factory quality seal` | build, tests, Sonar, the integration review | `5_progress/quality-*.json`, the rendered `### Gate Status` block of the `## Quality Gate` section in `progress.md`, then `factory state transition … P5 done` |
| **P6** — QA | `factory review qa`, `factory findings add`, `factory findings stats` | the diff `BASE_SHA..HEAD`, PRDs, architecture | `findings.json`; the runner stores the finder's text report |
| **P7** — documentation | `factory check caps`, `factory review docs`, `factory state set … .authorship` | `docs/*`, `AGENTS.md`, the QA report | `docs/*` |
| **P8** — delivery | `factory check conflicts`, `factory findings harvest`, `factory findings auto-defer`, `factory findings stats`, `factory render pr`, `factory check ci`, `factory worktree cleanup` | `state.json`, `findings.json` | the PR body (rendered), `.pr` in `state.json`, the removed worktree |

The lead orchestrates these calls, creates the wave-start tags and maintains the narrative in `progress.md`; gate scripts append their own result blocks. Record commands are the only writers of the three JSON records listed below, regardless of who invokes them. P8 creates the PR and checks its final head; CP2 lets the human review and merge; it is a human handoff, not another machine phase. P8 can finish its autonomous checks while the PR is open. Worktree cleanup follows the merge and repeated safety checks, as specified in [delivery](../skills/beerfac_8_delivery/SKILL.md).

## P0: one setup run

P0 runs once per PROJ, right after CP1. Scripts check fixed rules; the setup agent validates the ground-file assumptions and chooses a safe fallback negative control when needed. There are no questions to the user.

```mermaid
flowchart TD
  CP1["CP1:approved"] --> A["1 · factory check plan<br/>plan consistency · exit 0/1"]
  A --> B["2 · factory worktree prepare<br/>worktree, branch proj/PROJ-X, tag proj-PROJ-X-base<br/>state: .worktree .base_sha .branch"]
  B --> C["3 · factory sync<br/>scripts/*, templates/*, .factory-helpers.json"]
  C --> D["4 · factory check preflight<br/>tools, auth, migrations<br/>state: .preflight .degraded"]
  D --> E["5 · checkpoint commit, then verify the verifier<br/>factory gate wave --auth-budget-negative-control,<br/>or one safe controlled failure"]
  E --> F["6 · ground-file.md<br/>assumptions checked against the code"]
  F --> G["7 · factory render context compile<br/>worker files for every wave, once"]
  G --> H["8 · factory state transition … P0 done<br/>seal commit"]
```

The checkpoint commit in step 5 is an ordinary Git commit that gives the verifier a clean working tree; it is separate from the human approvals CP1 and CP2. “Verify the verifier” means exercising a safe, expected failure through the real gate: the auth-budget negative control where configured, otherwise a temporarily broken assertion, policy or build followed by restoration and a green rerun. The setup agent records commands and outcomes in `progress.md`; an unexplained failure does not count. It also writes the ground file after checking its assumptions against the code. See the [setup procedure](../skills/beerfac_5_implementing/subskills/setup.md) for the exact commands.

P0 compiles all worker files once after the ground file exists. At each P5 wave start, the lead refreshes that wave's files from the current sources before dispatching workers. This refresh is separate from the single P0 compile.

The permission setup (`merge-project-settings.sh`, Claude only) is a separate manual one-time step. It installs an allowlist with `defaultMode: acceptEdits`; full bypass (`--dangerously-skip-permissions`, or `FACTORY_SKIP_PERMISSIONS=1` for the runner) is an explicit opt-in, never the default.

## What a worker file contains

A worker reads exactly one compiled file, named by path in its spawn prompt. Nothing is pasted into prompts. `factory render context` writes one file per story, `context/workers/wave-N/<US-ID>.md` (`<US-ID>.backend.md` and `.frontend.md` for a contract split), and one per role without a story, `context/roles/wave-N/<role>.md` (reviewers and fix workers). Sections appear in this order:

| Section | Source |
|---|---|
| Header line: plan path, plan hash, role, wave | the wave plan `3-4_plan/PROJ-X-wave-N-plan.md` |
| Role rules | the role manifest `templates/roles/<role>.md` (preamble) |
| Project context for the role (its `inject` list) | `docs/PRODUCT.md`, `ARCHITECTURE.md`, `GUIDELINES.md`, `DESIGN-SYSTEM.md` or the security baseline, `ground-file.md` |
| PROJ architecture, filtered to the PRDs of the wave (with the repositories touched, without the per-PRD system fit) | the PROJ architecture document |
| API contracts of the wave | architecture and plan |
| `## Your Story` (story files only: story, ACs, gate commands) | the wave plan, cut out verbatim by `factory render slice` |

The role comes from the `Agent Type` column of the wave plan. Micro-fixer and explore spawns get no file. Whole PRDs, other stories' plans, `progress.md` and `agent.md` files are never injected. A role over its token budget makes `compile` fail before anything is written.

The nine baseline files are root `AGENTS.md`, plus `docs/PRODUCT.md`,
`ARCHITECTURE.md`, `GUIDELINES.md`, `DESIGN-SYSTEM.md`, `components.md`,
`security-baseline.md`, `test-conventions.md` and `review-checklist.md`.
DESIGN-SYSTEM and components are required only when component directories exist.
GUIDELINES contains target-state rules plus ≤10 top-level `## Traps` entries within
120 lines. The required review-checklist is capped at 80 lines, with project-specific
Antipatterns (detection signal + severity) and Known Debt (do not re-flag, do not spread).
Generic Don’ts stay in factory role manifests, without duplicates in project Traps.
Reviewers receive a checklist path reference; QA reads it with its generic Simplicity
catalog. Every implementer bundle excludes it; Inner Ralph reads it by path only
after writing. See the [trap test](../CONCEPT.md#trap-test-and-rule-placement).

## Three files, three writers

| File | Only writer | Never |
|---|---|---|
| `<projects>/PROJ-X-theme/state.json` — project status (`lifecycle`), dependencies, phase, status, worktree, preflight, cross-review rounds, PR | `factory state` (schema-checked, illegal phase transitions refused) | hand edits, raw `jq` writes |
| `<projects>/PROJ-X-theme/findings.json` — the findings ledger | `factory findings` (deduplicates, normalizes severity) | hand edits, raw `jq` writes |
| `<projects>/PROJ-X-theme/5_progress/quality-*.json` — command evidence of the quality gate | `factory quality` (records command, commit, input fingerprint, exit result, log hash; renders the status block that `factory quality seal` compares with the records) | fabricated evidence |

Reports and the PR body are rendered from these files by `factory render report` and `factory render pr`, never written or edited by hand. The PR body opens with the three things a reviewer needs to judge the merge: the summary (`.summary`, optional `.summary_visual`, and the tree of changed files computed from `base_sha`), the before/after test evidence (`.evidence`) and the merge danger (`.merge_danger`: one-way or two-way door, blast radius, plus signals the renderer finds in the diff, such as migrations). Free text enters the body only through those `state.json` fields. The reading side is free: any skill may read the three files.

## Which gate is a script, which a review

A gate is either a **script** (deterministic, same answer every time), an **LLM review** (a reviewer from the opposite provider, whose findings go into the ledger), or a **human** approval. The unattended runner re-checks the script gates itself. In an interactive run, the lead follows the same gate order. First the AC-only pass checks the wave's acceptance criteria; only a green result permits the full wave gate, and only that gate passing permits the next wave.

| Gate | Kind | Call |
|---|---|---|
| Plan consistency (CP1, P0) | Script | `factory check plan` |
| Plan, concept, requirements, architecture review | LLM review | `factory review plan` (and the other modes) |
| Checkpoint 1 approval | Human | the checkpoint subskill; nothing is approved on the user's behalf |
| Tool and auth preflight, migration drift | Script | `factory check preflight` |
| Acceptance-criteria checks inside Outer Ralph | Script | `factory gate wave --ac-only N` |
| Wave gate: ACs, regressions, build, browser smoke | Script (CodeRabbit runs inside it as an optional input, off by default) | `factory gate wave N` |
| Integration review at the end of P5 | LLM review | a reviewer worker; its report is bound with `factory quality … review` |
| Quality gate evidence | Script | `factory quality seal` |
| QA: acceptance, security, seven-persona panel (incl. standards vs GUIDELINES.md/AGENTS.md) | LLM review | `factory review qa` |
| No open Critical or High finding (P6, P8) | Script | `factory findings stats` |
| Documentation form (line caps) | Script | `factory check caps` |
| Documentation truth | LLM review | `factory review docs` |
| Intake baseline seal | Script | `factory check intake` |
| Merge conflicts against main | Script | `factory check conflicts` |
| CI on the final head | Script | `factory check ci` |
| Checkpoint 2 (PR review comments) | Human | the checkpoint subskill via delivery |

## Glossary

- **PROJ** — one numbered unit of work with its own concept, PRDs, architecture, plans, execution, QA and docs, under `<projects>/PROJ-<X>-<theme>/`.
- **CP1 / CP2** — Checkpoint 1 is the single human approval of the planning package before any code; Checkpoint 2 reconciles the review comments on the PR.
- **PR** — the GitHub pull request or GitLab merge request that delivers a PROJ. The factory keeps the name PR for it in `state.json` (`.pr`), in `factory render pr` and in the skills; `gh` or `glab` (by `FACTORY_FORGE` or the host of `origin`) creates and reads it, through `factory pr view`, `factory pr create` and `factory pr comments`.
- **P0 … P8** — the framework phases. P0 setup, P5 implementation, P6 QA, P7 documentation, P8 delivery. Each ends with a script-verified seal in `state.json` (`P5:done`).
- **Wave** — a dependency-ordered group of stories that can be built together. Wave N+1 starts only after wave N's gate passed.
- **Worker file** — the one compiled context file a worker reads (see above).
- **Ground file** — assumptions the plans rely on, each validated against the codebase, limited to what `docs/` does not already say.
- **Ralph** — the bounded verification loop. *Inner Ralph* is one self-review by each worker; *Outer Ralph* is the lead's wave-scoped pass over the acceptance criteria with four fixed recovery stages.
- **Quality Gate** — the PROJ-level gate after the last wave: declared quality commands, build, coverage, lint, Sonar and an integration review of `BASE_SHA..HEAD`, sealed by `factory quality seal`.
- **Ledger** — the stage-local `findings.json` files, read together as one PROJ fix queue.
- **Cross-review** — a review by an opposite-vendor provider (Claude ↔ Codex; an Antigravity author routes by `--author-model` to Claude or Codex), started with `factory review`.
- **degraded** — set in `state.json` when Codex is missing or unauthenticated: the run continues single-provider with a model-opposite review, flagged in the morning report and the PR body, never silent.
- **BASE_SHA** — the commit the PROJ branch started from; QA and docs review the diff `BASE_SHA..HEAD`.

## Stage-local review findings

Reviews inside a PROJ retain findings beside their phase artifacts: concept in
`1_concept/`, requirements in `2_PRDs/`, architecture and plans in `3-4_plan/`,
implementation in `5_progress/`, QA in `6_qa/`, documentation in
`7_documentation/`, delivery in `8_delivery/`; each file is named `findings.json`.
`factory findings list <X> <theme>` aggregates all stage ledgers plus an existing
legacy root ledger. There is no generated central copy. IDs are unique per
PROJ, status updates preserve the owning file, and gates/reports read the
aggregate. `factory findings add <X> <theme> --stage <mode>` selects a phase; the
default is implementation. Concept and requirements persist without runtime
state; `--persist` additionally records a review round in existing state.json.
Outside a PROJ directory, cross-review prints findings without saving files or
creating a project. Clean reviews do not create an empty findings file.
