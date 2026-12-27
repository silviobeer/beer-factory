# Agentic Development Skill Factory

Skills for agentic software development, written once in `skills/` and rendered
for Claude, Codex and (optionally) Antigravity at install time. They take a rough idea to a reviewed pull
request: concept, requirements, architecture, plans, wave-by-wave
implementation, QA, docs and delivery.

Use [five gates](docs/how-it-works.md#five-decisions) from product direction to delivery. Combine concept, requirements and architecture review for ordinary in-repo changes. Approve reviewed inputs before planning. A single development session coordinates independent plan review, isolated work, tests, QA and documentation. People decide whether to publish and merge.

New here, or not a developer? Start with [docs/WHY.md](docs/WHY.md).

## Install

```bash
./install.sh            # checks prerequisites, installs the skill sets, creates .env
./scripts/check-setup.sh  # after pulling updates
./uninstall.sh          # remove again
```

The combined installer checks Claude Code, Codex, bash >= 4.4, git, `gh` (or `glab`), jq >= 1.7 and
Node.js >= 22; Antigravity is optional (its skills install when `agy` or
`~/.gemini/config` is present). For one provider use its individual installer. Details, settings, macOS and WSL2: [docs/installation.md](docs/installation.md).

## The pipeline

```mermaid
flowchart LR
  classDef human fill:#fde68a,stroke:#b45309,color:#000
  O["0 · vision / intake /<br/>bootstrap (once)"] --> C["1 · concept"]
  C -->|UI| UI["1b–1e · wireframe,<br/>design, prototype"] --> R
  C --> R["2 · PRDs"] --> A["3 · architecture"] --> W["4 · beerfac_4-dev"]
  T["Technical concept + PRDs"] --> A
  C -->|compact| W
  W --> CP1{{"Approve inputs"}}:::human --> D["Plan through delivery"] --> M{{"Human merge"}}:::human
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
| 4 | `beerfac_4-dev` | Start or resume planning through delivery |
| Optional | `beerfac_stakeholder-questions` | Gather and reconcile asynchronous answers |
| Optional | `beerfac_tech-concept` | Challenge technical proposals or promoted debt and jointly review the concept and PRDs for architecture |
| Optional | `beerfac_status` | Inspect history and blockers without changing state |

Letters are variants at the same stage. Steps 1–4 each run in their own
session and hand off with a copyable prompt. A small change can take the
**compact track** (concept also writes PRD and architecture). The **product
discovery** track stops at Step 2 and hands the PRD over:
[docs/pm-track.md](docs/pm-track.md).

**Optional skills** outside the main flow: `beerfac_bugfixing`,
`beerfac_4-dev-one_shot` (local implementation and mandatory independent validation),
`beerfac_vibecoder`, `beerfac_debt-collector_code`, `beerfac_debt-collector_design`,
`beerfac_debt-collector_tests`, `beerfac_debt-collector_security`,
`beerfac_setup`, `beerfac_update`, `beerfac_factory`, `beerfac_sonar-cli`,
`beerfac_supabase-local-dev`. `beerfac_cross-review` is called automatically
by the producing skills, never directly.

Each debt collector delivers one searchable offline HTML report with priorities, recommendations, implementation steps, verification and evidence. Markdown and JSON remain the working files. Keep reports local, especially redacted security handoffs.

`beerfac_debt-collector_code` includes an interactive [architecture map](skills/beerfac_debt-collector_code/references/architecture.md). Filter verified refactoring flags and follow each ID to its register entry, including small fixes outside the five prioritized proposals. Switch views to compare the selected module or dependency. Compare current and proposed dependencies and data structures. Inspect function inputs, returns and side effects. Discovery checks existing Sonar results first and uses local evidence for gaps. No scan or Sonar installation is required. The [test map](skills/beerfac_debt-collector_tests/references/map.md) connects behaviors to their tests. The [security map](skills/beerfac_debt-collector_security/references/map.md) compares documented controls with planned improvements. The [component map](skills/beerfac_debt-collector_design/references/map.md) traces UI consumers to components, primitives and design tokens. It shows where a proposed component could replace repeated UI across screens.

Full flow, session boundaries and optional skills:
[docs/skill-pipeline.md](docs/skill-pipeline.md).

## Single repo or multi-repo

Your `.env` decides. **Single repo** (default) keeps artifacts in `specs/` and
docs in `docs/` of the code repo. **Multi-repo** keeps them in separate
`factory-projects` and `docs` repos. `/beerfac_setup` sets up either; `factory
mode` shows which applies. See [docs/modes.md](docs/modes.md).

## Start or resume development

After architecture, open a new session with `beerfac_4-dev PROJ-<X>-<theme>`. Use the same prompt after interruption. See the [development guide](docs/implementing-skill.md) for worker selection, approval, local reports and hosted delivery. Telemetry in `logs/events.jsonl` is separate from gate evidence.

- Overview of scripts, phases and gates: [docs/how-it-works.md](docs/how-it-works.md)
- Runner invariants and stop policy: [runner/README.md](runner/README.md)
- Full model and rationale: [CONCEPT.md](CONCEPT.md)

## Repository layout

```text
skills/     The skills, one source for three providers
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
