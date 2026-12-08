# Agentic Development Skill Factory

Skills for agentic software development, written once in `skills/` and rendered
for Claude, Codex and (optionally) Antigravity at install time. They take a rough idea to a reviewed pull
request: concept, requirements, architecture, plans, wave-by-wave
implementation, QA, docs and delivery.

Two human checkpoints frame an autonomous middle: **CP1** approves the plan,
**CP2** reviews the PR. In between, the runner works unattended with
script-verified gates, a findings ledger and opposite-provider cross-review.

New here, or not a developer? Start with [docs/WHY.md](docs/WHY.md).

## Install

```bash
./install.sh            # checks prerequisites, installs the skill sets, creates .env
./scripts/check-setup.sh  # after pulling updates
./uninstall.sh          # remove again
```

Needs Claude Code, Codex, bash >= 4.4, git, `gh` (or `glab`), jq >= 1.7 and
Node.js >= 22; Antigravity is optional (its skills install when `agy` or
`~/.gemini/config` is present). Details, settings, macOS and WSL2: [docs/installation.md](docs/installation.md).

## The pipeline

```mermaid
flowchart LR
  classDef human fill:#fde68a,stroke:#b45309,color:#000
  O["0 · vision / intake /<br/>bootstrap (once)"] --> C["1 · concept"]
  C -->|UI| UI["1b–1e · wireframe,<br/>design, prototype"] --> R
  C --> R["2 · PRDs"] --> A["3 · architecture"] --> W["4 · wave plans"]
  W --> CP1{{"CP1"}}:::human --> I["5 · implement"] --> Q["6 · QA"] --> D["7 · docs"] --> P["8 · PR"] --> CP2{{"CP2"}}:::human
```

| Step | Skill | Does |
|------|-------|------|
| 0 | `beerfac_guide` | Reads project state, recommends the next step |
| 0a | `beerfac_product-vision` | New product: `docs/PRODUCT.md` + numbered PROJ map |
| 0b | `beerfac_intake` | Existing code: builds the curated docs baseline |
| 0c | `beerfac_bootstrap` | New repo: stack, scaffold, baseline |
| 1a | `beerfac_clarification` (opt) | Live problem clarification with a stakeholder |
| 1 | `beerfac_concept` | Root cause, solution design, sketches; allocates PROJ-X |
| 1b | `beerfac_wireframing` (UI) | Low-fi layout approaches |
| 1c | `beerfac_frontend-design` (opt) | Design system |
| 1d | `beerfac_prototyping` (UI) | Clickable mockups + implementation handoff |
| 1e | `beerfac_concept-sync` (opt) | Feeds mockup iterations back into the concept |
| 2 | `beerfac_write-prd` | PRDs: stories, acceptance criteria, edge cases |
| 2b | `beerfac_handoff-package` (opt) | Package for external experts |
| 2c | `beerfac_review-reconcile` (opt) | Resolves PRD review gaps |
| 3 | `beerfac_architecture` | PROJ-level technical design |
| 4 | `beerfac_plan-implementation` | Dependency-ordered waves |
| 5 | `beerfac_implementing` | CP1, setup, waves under gates |
| 6 | `beerfac_qa` | E2E, security, seven-persona review |
| 7 | `beerfac_documentation` | Human docs + curated `docs/` baseline |
| 8 | `beerfac_delivery` | PR, CI fix loop, CP2 comment reconcile |

Letters are variants at the same stage. Steps 1–4 each run in their own
session and hand off with a copyable prompt. A small change can take the
**compact track** (concept also writes PRD and architecture). The **product
discovery** track stops at Step 2 and hands the PRD over:
[docs/pm-track.md](docs/pm-track.md).

**Optional skills** outside the main flow: `beerfac_bugfixing`,
`beerfac_vibecoder`, `beerfac_debt-collector_code`,
`beerfac_debt-collector_tests`, `beerfac_debt-collector_security`,
`beerfac_setup`, `beerfac_update`, `beerfac_factory`, `beerfac_sonar-cli`,
`beerfac_supabase-local-dev`. `beerfac_cross-review` is called automatically
by the producing skills, never directly.

Full flow, session boundaries and optional skills:
[docs/skill-pipeline.md](docs/skill-pipeline.md).

## Single repo or multi-repo

Your `.env` decides. **Single repo** (default) keeps artifacts in `specs/` and
docs in `docs/` of the code repo. **Multi-repo** keeps them in separate
`factory-projects` and `docs` repos. `/beerfac_setup` sets up either; `factory
mode` shows which applies. See [docs/modes.md](docs/modes.md).

## Unattended runs

After CP1 and setup, Step 5 asks whether to run to a PR unattended
(`runner/run-phase.sh auto`), drive it under `/goal`, or go interactively. A
run hands off only through `state.json` and `findings.json`, has one writer per
phase, and parks itself instead of continuing degraded. Every phase also
appends telemetry (gate rounds, loops, worker usage) to the PROJ's
`logs/events.jsonl` through `factory log`; it is never gate evidence.

- Overview of scripts, phases and gates: [docs/how-it-works.md](docs/how-it-works.md)
- Runner invariants and stop policy: [runner/README.md](runner/README.md)
- Full model and rationale: [CONCEPT.md](CONCEPT.md)

## Repository layout

```text
skills/     The skills, one source for both providers
runner/     Dual-lane phase runner, schemas, report templates
docs/       Human documentation
scripts/    Install, render and validation helpers
CONCEPT.md  Framework specification
```

`AGENTS.md` is the only curated agent-context file; `CLAUDE.md` just points to it.

## Validate

```bash
./scripts/validate.sh      # structure, frontmatter, helper copies, schemas, harnesses
runner/spike-dual-lane.sh  # Stage 1 release gate (live)
runner/spike-stage2.sh     # Stage 2 release gate (live CLI calls)
```

## Inspirations

[Get Shit Done](https://github.com/majiayu000/claude-skill-registry/tree/main/skills/data/get-shit-done),
[Superpowers](https://github.com/obra/superpowers),
[Alex Sprogis](https://www.alexsprogis.de/),
[Matt Pocock](https://github.com/mattpocock).

## License

MIT, copyright Silvio; see [LICENSE](LICENSE).
