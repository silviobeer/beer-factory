# How the Factory Works

Start here if you have not used the factory before. This page explains the part that is easy to miss from the skill list: **which steps are scripts that refuse to continue, and which are an agent's judgment**, and how a PROJ moves from the approved plan (P0) to the merge request (P8). The step-by-step skill roles are in [skill-pipeline.md](skill-pipeline.md); installation is in [installation.md](installation.md).

## Two layers

- **Skills** are written procedures an agent follows (concept, requirements, architecture, plans, implementing, QA, docs, delivery). They decide things.
- **Scripts** are small deterministic programs the skills call. They record state, check gates, render documents and manage the worktree. They apply fixed rules and either succeed or refuse; choosing scope, assessing findings and approving work stays with agents or humans.

Every script is reached through one entry point, **`factory <verb> [<sub>] [args…]`**. A synchronized repo has it at `scripts/factory` (`bash scripts/factory state get …`); before the first sync, call the installed copy `~/.claude/skills/beerfac_factory/scripts/factory` (Codex: `~/.agents/skills/…`, Antigravity: `~/.gemini/config/skills/…`), which finds all helpers in the installed skills. `factory` only looks up the script and runs it unchanged: same arguments, same exit code, same output. `factory --list` prints the table below, `factory --where <verb> [<sub>]` prints the script it would run.

## The five script kinds

Every dispatcher action belongs to exactly one kind. A script can implement actions of different kinds: `factory quality` records evidence while `factory quality seal` checks it. Only Record actions directly write `state.json`, `findings.json`, `quality-*.json` and the event log `logs/events.jsonl`; other helpers delegate changes to those writers. Other outputs, such as `ralph-wave-N.json`, belong to the gate producing them; Renderers write only their output documents (`factory render context` also refreshes the `factory-*` agent files); Gates answer with an exit code and a report.

| Kind | Contract | `factory` verbs → script |
|---|---|---|
| **Record** | The only way to write one file. Validates every write. | `factory state` → state.sh · `factory findings` (with `factory findings harvest`) → findings.mjs · `factory quality` → quality.mjs · `factory log` → log.mjs (`emit`, `worker`, `recovery`, `loop`, `query`, `path` (the PROJ's log file), `absorb` (merges a second copy of the log, idempotent), and `collect-usage`, which records each worker's real token usage from the Claude subagent transcripts and Codex rollouts, binding via `session_id`/`attempt_id` first and falling back to verified brief-read heuristics: the PROJ's event log `logs/events.jsonl`, telemetry only, never gate evidence; a failed write warns and exits 0) |
| **Gate** | Refuses to continue: exit 0 or non-zero, report on stdout. | `factory gate wave` → wave-gate.sh · `factory check risk` → risk-check.sh (always exit 0, the `fast`/`full` verdict is line 1) · `factory quality seal` → quality.mjs · `factory check prds` → validate-prds.mjs · `factory check architecture` → validate-architecture.mjs · `factory check plan` → validate-wave-plan.mjs · `factory check concept` → validate-concept.mjs (template headings of the concept; `--profile proj` adds the Open Questions block across the PROJ's documents) · `factory check preflight` → preflight.sh · `factory check migrations` → migration-drift-check.sh (with `<X> <theme>` it also logs a `check.completed` event) · `factory check caps` and `factory check intake` → curation.sh · `factory check conflicts` and `factory check ci` → delivery.sh (`--proj <X> --theme <theme>` logs the CI rounds) |
| **Renderer** | Turns data into a document. Never writes `state.json`, `findings.json` or `quality-*.json`. | `factory render debt-code <run-folder>`, `factory render debt-design <run-folder>`, `factory render debt-tests <run-folder>` and `factory render debt-security <run-folder>` → render-debt-map.mjs · `factory render context` → compile-context.mjs · `factory render slice` → story-slice.mjs · `factory render registry` → gen-component-registry.mjs · `factory render pr-map PROJ-X-theme -- <changed paths...>` (subagent flow array on stdin) → render-pr-map.mjs · `factory render pr` and `factory render report` → render.mjs · `factory timeline <X> <theme>` and `factory timeline --all [--last N] [--format md|json]` → timeline.mjs (read-only efficiency report and PROJ overview, from `logs/events.jsonl` with a fallback to the evidence files) · `factory projects list` → projects.sh (every PROJ folder with its project status, run and open dependencies) |
| **Environment** | Changes the repo or the machine: worktree lifecycle, helper sync; reads the developer's settings. | `factory pr create`, `factory pr view` and `factory pr comments` → delivery.sh (GitHub pull request or GitLab merge request) · `factory worktree` → worktree.sh · `factory sync` → sync-framework.mjs · `factory config [KEY]` → factory-env.sh (prints the factory `.env` settings in effect) · `factory config set` and `factory config unset` → factory-env.sh (edit one setting in the `.env` behind the link) · `factory projects` → factory-env.sh (prints the projects folder every artifact goes to) · `factory mode` → factory-env.sh (prints whether the repo runs single-repo or multi-repo, and why) · `factory workspace init` → factory-env.sh (writes `WORKSPACE.md` into the top folder of a multi-repo workspace) · `factory projects pull` → projects.sh (fast-forwards the repository that holds the projects folder; `beerfac_concept` runs it first) · `factory projects next` → projects.sh (the next free PROJ number, read from the PROJ folders) |
| **Review** | Starts a reviewer from the opposite provider and normalizes what it returns. | `factory review` → cross-review.sh · `factory review claude` → review-with-claude.sh · `factory review codex` → review-with-codex.sh |

Stack-specific add-ons are separate scripts on purpose, so projects without that stack are unaffected: `factory check migrations` (Supabase projects) and `factory render registry` (projects with a component library). `factory check preflight` and `factory gate wave` call them when they apply.

Not behind `factory`: `env-local.sh` and `compat.sh` (libraries the gates `source`), `merge-project-settings.sh` (Claude only, run once per project by hand), and the phase runner `runner/run-phase.sh`, which drives unattended runs.

Document structure is checked where it is produced: Step 2 runs `factory check prds <prd-directory>` before user/provider review and after edits. Step 3 validates its PRD inputs, then runs `factory check architecture <architecture-file> <prd-directory>` before architecture review. At CP1 the supervisor revalidates concept, PRDs and architecture before sealing the approved inputs. It then validates the plan and any wave configuration before independent plan review. These gates do not judge completeness or technical sense. New validators exit 0 for valid structure, 1 for invalid documents, 2 for unreadable input and 64 for wrong invocation; they write nothing.

The shared document and architecture readers do no I/O or process control. Their adjacent copies are byte-checked, and sync installs one copy of each into the project's flat scripts directory. Context compilation and story slicing use the same readers. Malformed artifacts passed back into Steps 3, 4 or CP1 must be corrected by the owning skill.

## Internal phases

The [development supervisor](implementing-skill.md) owns CP1 (input approval and planning), P0 (setup), P5 (waves and integration), P6 (QA), P7 (documentation) and P8 (delivery and cleanup). The phase names preserve existing telemetry. The public entry is `beerfac_4-dev`. The following compiler details apply to repositories with configured Markdown wave plans.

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
a target of 120 lines. The required review-checklist targets 80 lines, with project-specific
Antipatterns (detection signal + severity) and Known Debt (do not re-flag, do not spread).
Generic Don’ts stay in factory role manifests, without duplicates in project Traps.
Reviewers receive a checklist path reference; QA reads it with its generic Simplicity
catalog. Every implementer bundle excludes it; the implementer reads it by path only
after writing. See the [trap test](../CONCEPT.md#trap-test-and-rule-placement).

## Three files, three writers

| File | Only writer | Never |
|---|---|---|
| `<projects>/PROJ-X-theme/state.json` — project status (`lifecycle`), dependencies, phase, status, worktree, preflight, cross-review rounds, PR | `factory state` (schema-checked, illegal phase transitions refused) | hand edits, raw `jq` writes |
| `<projects>/PROJ-X-theme/findings.json` — the findings ledger | `factory findings` (deduplicates, normalizes severity; owner-checked `.findings.lock`) | hand edits, raw `jq` writes |
| `<projects>/PROJ-X-theme/5_progress/quality-*.json` — command evidence of the quality gate | `factory quality` (records command, commit, input fingerprint, exit result, log hash; renders the status block that `factory quality seal` compares with the records) | fabricated evidence |

A fourth file is telemetry, not a record: `<projects>/PROJ-X-theme/logs/events.jsonl`, written only by `factory log` (owner-checked `.events.lock` — live writers are never evicted; atomic takeover only on a dead local PID or 2-minute orphan fallback — secrets and absolute paths scrubbed), contract [events.schema.json](../runner/schemas/events.schema.json). It is never gate evidence: code fingerprints and clean-worktree checks exclude `logs/`, and a failed write only warns (`FACTORY_LOG_STRICT=1` makes it fail, `FACTORY_LOG=off` turns it off). There is one log per PROJ: in a single-repo layout the PROJ worktree writes the control checkout's copy, which outlives the worktree and is committed on main, never on the PROJ branch; `factory log path` prints it, and `factory worktree cleanup` absorbs a worktree-local copy into it before the removal (or retains the worktree).

Reports and the PR body are rendered from these files by `factory render report` and `factory render pr`, never written or edited by hand. The PR body opens with the three things a reviewer needs to judge the merge: the summary (`.summary`, optional `.summary_visual`, and the tree of changed files computed from `base_sha`), the before/after test evidence (`.evidence`) and the merge danger (`.merge_danger`: one-way or two-way door, blast radius, plus signals the renderer finds in the diff, such as migrations). Free text enters the body only through those `state.json` fields. The reading side is free: any skill may read the three files.

## Five decisions

| Gate | Evidence and owner |
|---|---|
| G1 Product | The product owner chooses the direction. Ask for further decisions when scope or relevant UX choices change. |
| G2 Ready to build | For ordinary in-repo work one independent review compares concept, PRDs and architecture. CP1 approves the exact inputs before planning. Validate the plan and independently review coverage, risk and test assertions before setup. |
| G3 Working software | Isolated worktrees, ownership, cumulative acceptance receipts, repository checks and any configured wave or quality checks. |
| G4 Independent QA | One fresh reviewer tests the claims against evidence. Add targeted review for critical risks or multiple repositories. Verify documentation and review substantive changes independently. Critical/High findings and missing proof block. |
| G5 Delivery | Require current fingerprints, clean revisions and no blocking findings. Hosted delivery additionally requires authorization and CI on the final head. A human merges. |

See [development and recovery](implementing-skill.md) for commands, risk profiles and legacy compatibility. The optional phase runner keeps its own workflow checks.

## Glossary

- **PROJ** — one numbered unit of work with its own concept, PRDs, architecture, plans, execution, QA and docs, under `<projects>/PROJ-<X>-<theme>/`.
- **CP1 / CP2** — Checkpoint 1 is human approval of reviewed inputs before planning; Checkpoint 2 reconciles the review comments on the PR.
- **PR** — the GitHub pull request or GitLab merge request that delivers a PROJ. The factory keeps the name PR for it in `state.json` (`.pr`), in `factory render pr` and in the skills; `gh` or `glab` (by `FACTORY_FORGE` or the host of `origin`) creates and reads it, through `factory pr view`, `factory pr create` and `factory pr comments`.
- **P0 … P8** — the framework phases. P0 setup, P5 implementation, P6 QA, P7 documentation, P8 delivery. Each ends with a script-verified seal in `state.json` (`P5:done`).
- **Wave** — a dependency-ordered group of stories that can be built together. Wave N+1 starts only after wave N's gate passed.
- **Worker file** — the one compiled context file a worker reads (see above).
- **Ground file** — assumptions the plans rely on, each validated against the codebase, limited to what `docs/` does not already say.
- **Quality Gate** — final repository checks plus configured coverage, mutation, analysis or integration requirements.
- **Ledger** — the stage-local `findings.json` files, read together as one PROJ fix queue.
- **Cross-review** — a review by an opposite-vendor provider (Claude ↔ Codex; an Antigravity author routes by `--author-model` to Claude or Codex), started with `factory review`.
- **degraded** — set in `state.json` when Codex is missing or unauthenticated: the run continues single-provider with a model-opposite review, flagged in the morning report and the PR body, never silent.
- **BASE_SHA** — the commit the PROJ branch started from; QA and docs review the diff `BASE_SHA..HEAD`.

## Stage-local review findings

Reviews inside a PROJ retain findings beside their phase artifacts: concept in
`1_concept/`, requirements in `2_PRDs/`, architecture and plans in `3-4_plan/`,
implementation in `5_progress/`, QA in `6_qa/`, documentation in
`7_documentation/`, delivery in `8_delivery/`; each file is named `findings.json`.
`factory findings list <X> <theme>` aggregates all stage ledgers. There is no
generated central copy. IDs are unique per
PROJ, status updates preserve the owning file, and gates/reports read the
aggregate. `factory findings add <X> <theme> --stage <mode>` selects a phase; the
default is implementation. Concept and requirements persist without runtime
state; `--persist` additionally records a review round in existing state.json.
Outside a PROJ directory, cross-review prints findings without saving files or
creating a project. Clean reviews do not create an empty findings file.

## Development commands

Use `factory dev status PROJ-X-theme` for a project report and `factory dev next PROJ-X-theme` for a read-only decision. Validate a proposed plan with `factory dev check <file>`. The supervisor behind `factory dev run PROJ-X-theme` handles the complete run. See [development](implementing-skill.md).
