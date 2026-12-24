# Documentation reference

Use the applicable checks under the supervisor. Only the supervisor advances phases.

## Documentation Standard

Write for a human maintainer or product owner who did not implement the feature.

- **Curated, not exhaustive:** explain the current truth of the app; link to PRDs for detailed acceptance criteria.
- **Feature-first:** `PROJECT.md` should answer "what can users do now?" before it talks about implementation.
- **Technical clarity:** `TECHNICAL.md` should explain architecture, technology choices, data model, data flows, deployment, and operational gotchas.
- **Diagrams when useful:** use Mermaid diagrams for system context, data model, state transitions, and critical data flows when the source material supports them.
- **Source-backed:** never invent entities, tables, services, queues, permissions, or flows. If a fact is inferred from code, say so briefly.
- **Incremental curation:** update stale sections, remove contradicted statements, and keep sibling PROJs intact.

## Context Economy

Documentation arrives late in the pipeline. Keep the main context focused on `progress.md`, the current doc diff, and any user approvals.

- Read `progress.md` first to decide which outputs are triggered.
- Load concept, PRDs, architecture, wave plans, and source files only for the triggered output that needs them.
- If delegation is allowed, assign independent harvest tasks to subagents; otherwise do focused local reads.
- Keep long PRDs, architecture files, screenshots, and raw logs out of the final answer.

## Workflow

### 1. Collect documentation inputs

Start with `5_progress/PROJ-<X>-progress.md`. Then collect only the extra inputs needed for triggered outputs:

1. **Feature purpose and boundaries:** read the concept file if `PROJECT.md` or `README.md` needs human-facing purpose/scope text.
2. **Shipped stories:** the `Stories:` line of each `### Wave N Gate — PASSED` block. Fall back to wave-plan headings matching `## PROJ-<X>-PRD-<Y>-US-<Z>:` only for PROJs gated before this line existed.
3. **Feature behavior:** read each PRD's title, purpose paragraph and the `## User Story` heading lines only (`grep -n '^## \|^# ' <prd>`, then targeted `sed -n` ranges). Open a full story only when PROJECT.md needs a workflow it cannot state from the heading. Do not paste acceptance criteria.
4. **Technical structure:** read architecture and relevant `agent.md` files when `TECHNICAL.md` triggers.
5. **Dependency delta:** compare `package.json` at `BASE_SHA` to `HEAD` using structured JSON over `dependencies` and `devDependencies`.
6. **Runtime/deployment facts:** inspect package scripts, config files, env examples, and deployment notes only when README or TECHNICAL needs them.

**Trigger evaluation:**

- `PROJECT.md`: always true after QA passes
- `README.md`: first PROJ, dependency/setup/deployment delta, missing README, or explicit request
- `TECHNICAL.md`: architecture/data-flow/data-model/integration/dependency/agent-note change, missing technical doc, or explicit request
- `AGENTS.md`: `## AGENTS.md Candidates` has at least one `[PROPOSED]` entry
<!-- only:claude -->
- `CLAUDE.md`: missing, or contains durable rules instead of only a pointer to `AGENTS.md`
<!-- /only -->
<!-- only:codex,antigravity -->
- `CLAUDE.md`: missing when Claude compatibility is expected, or contains durable rules instead of only a pointer to `AGENTS.md`
<!-- /only -->

**Missing-sections fallback:** if `## PROJ Retrospective` or `## AGENTS.md Candidates` is absent, proceed anyway and note the degraded input path in the final summary.

Only proceed to sections whose trigger fires.

### 2. Update `docs/PROJECT.md`

Always runs. This is the human feature guide, not a terse release log.

**Required structure:**

````markdown
# Project - Features

**Last updated:** YYYY-MM-DD
**Features implemented:** <count>

---

## PROJ-<X>: <theme>

**Status:** <development | QA-passed | production>
**Purpose:** <one-sentence user/business goal from concept>
**Scope:** <what is included and intentionally excluded>

### Capabilities

- <user-facing thing the app can now do>
- <another capability>

### Primary Workflow

1. <human workflow step>
2. <human workflow step>
3. <outcome>

```mermaid
flowchart LR
  A[Start] --> B[Key user action]
  B --> C[System response]
  C --> D[Result]
```

### User Stories Implemented

- PROJ-<X>-PRD-1-US-1: <title>
- PROJ-<X>-PRD-1-US-2: <title>

### Notes

- **PRDs:** [PRD-1](../<projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-1-<desc>.md)
- **QA:** <pass/bugs/residual-risk summary from QA Results>
- **Known limits:** <only if source-backed>
````

Guidelines:

- New PROJs append. Existing PROJs get only their own section refreshed.
- Include a Mermaid workflow only for meaningful multi-step behavior; skip it for trivial backend or setup-only changes.
- Keep feature text understandable to non-engineers.
- Do not duplicate detailed acceptance criteria, edge-case lists, or implementation plans.

### 3. Update `README.md`

Runs conditionally. README is the front door, not the technical deep dive.

**Required structure:**

````markdown
# <Project Name>

> <one-sentence app purpose>

## What It Does

- <top-level capability>
- <top-level capability>
- <top-level capability>

## Quick Start

```bash
<install command>
<dev command>
```

## Tech Stack

- <framework> - <one-line purpose>
- <database/auth/styling/deployment> - <one-line purpose>

## Documentation

- [Features](docs/PROJECT.md) - human feature guide and workflows
- [Technical](docs/TECHNICAL.md) - architecture, data model, data flows, deployment, gotchas
- [AGENTS.md](./AGENTS.md) - durable conventions for AI-pair coding
````

Guidelines:

- Keep it short enough to scan.
- Mention setup requirements, env files, and scripts only at the level needed to run the app locally.
- Avoid duplicating `TECHNICAL.md`; link to it for architecture/data details.

### 4. Update `docs/TECHNICAL.md`

Runs conditionally. This is the maintainers' technical map of the app.

**Required structure:**

````markdown
# Technical Reference

**Last updated:** YYYY-MM-DD

## System Overview

<short explanation of runtime shape and major modules>

```mermaid
flowchart LR
  User[User] --> App[App/UI]
  App --> API[API or server actions]
  API --> DB[(Database)]
```

## Architecture

<high-level architecture from PROJ architecture files>

## Technology Choices

| Area | Choice | Why it matters |
|---|---|---|
| Frontend | <tool> | <reason> |
| Data | <tool> | <reason> |

## Data Model

<entities, relationships, ownership, important constraints>

```mermaid
erDiagram
  USER ||--o{ ITEM : owns
```

## Data Flows

### <Flow Name>

<when this flow happens and why>

```mermaid
sequenceDiagram
  actor User
  participant App
  participant API
  participant DB
  User->>App: Action
  App->>API: Request
  API->>DB: Read/write
  API-->>App: Response
```

## Integrations and External Services

<APIs, auth providers, storage, payment, queues, model providers, email, analytics>

## Directory Structure

```text
src/
  app/       - <what lives here>
  features/  - <what lives here>
  lib/       - <what lives here>
```

## Dependencies

<runtime and dev dependencies with purpose, especially newly introduced ones>

## Deployment and Runtime

<provider, build command, env-var overview, persistence/runtime constraints>

## Operational Notes and Gotchas

<source-backed notes from agent.md, QA, post-wave notes, and retrospective>
````

Guidelines:

- Prefer Mermaid diagrams over prose when they reduce ambiguity.
- Include at least one diagram when `TECHNICAL.md` is created from scratch and architecture/data-flow information exists.
- Use `flowchart`, `sequenceDiagram`, `erDiagram`, or `stateDiagram-v2` according to the source material.
- Do not create fake diagrams from guesses. If the data model is absent, write "No persistent data model documented yet" rather than inventing one.
- Update stale diagrams when the underlying architecture changes.
- Keep technology explanations practical: what it is used for, why it matters, and where to find it in the repo.

### 5. AGENTS.md merge

Runs only if `## AGENTS.md Candidates` (in progress.md, or the QA finder report in framework runs) has `[PROPOSED]` entries.

**Algorithm:**

1. Parse every `[PROPOSED]` line from progress.md's candidates section. Each line has a stable ID, such as `AGENTS-PROJ1-QA-003`.
2. For each candidate, ask the user directly:
   - Approve
   - Reject
   - Approve with edit
   - Skip
3. For each approved or edited candidate:
   - Append it to project-root `AGENTS.md` under an appropriate short heading.
   - Prefix the line with its ID as a comment anchor: `<!-- AGENTS-PROJ1-QA-003 -->`.
   - In progress.md, flip `[PROPOSED]` to `[MERGED]` by ID. Never delete the candidate line.
4. Aim for 40 non-blank lines on `AGENTS.md`.
   - Count non-blank lines, including headings.
   - If over 40, ask the user which old entries to remove. Do not delete automatically.
5. Rejected candidates are marked `[REJECTED]` in progress.md to prevent re-proposal.

Never edit `AGENTS.md` without explicit approval per entry. The user owns this file; Skill 7 only facilitates.

### 6. CLAUDE.md pointer

<!-- only:claude -->
Runs if `CLAUDE.md` is missing or contains durable rules.
<!-- /only -->
<!-- only:codex,antigravity -->
Runs if `CLAUDE.md` is missing while Claude compatibility is expected, or if it contains durable rules.
<!-- /only -->

`CLAUDE.md` must stay a tiny pointer file. It should not be curated, should not receive QA candidates, and should not duplicate `AGENTS.md`.

Allowed content:

```markdown
# Claude Instructions

Must read and follow [AGENTS.md](./AGENTS.md) before making changes. All durable agent instructions are curated in AGENTS.md only.
```

If an existing `CLAUDE.md` contains additional durable rules, move proposed durable rules through the normal `AGENTS.md` candidate flow instead of preserving them in `CLAUDE.md`.

### 7. Curated-context curation + P7 gates (framework runs)

The supervisor supplies the workspace and base commit. Return the committed documentation changes for independent review. Never change phase state. Curate the following files under
`docs/` (PRODUCT, ARCHITECTURE, GUIDELINES, DESIGN-SYSTEM, components,
review-checklist, security-baseline, test-conventions —
created by the intake baseline) are supplied according to role to future
implementers and reviewers. They are updated HERE, gated on form and truth, and nowhere
else. If no intake baseline exists yet, curate only the files that do
exist — `factory check caps` warns on missing baseline files instead of
failing.

**7a. Curate the long-lived docs** (judgment first, gates after):

1. Merge surviving decisions from `<projects>/.../3-4_plan/PROJ-<X>-architecture.md` and
   `decisions.md` entries with lasting value into `docs/ARCHITECTURE.md`.
   Start from every `**Changes baseline:**` line of the PROJ architecture:
   each names a section to rewrite. `docs/ARCHITECTURE.md` describes the
   system as it is NOW in its sections (Stack · System shape · Data
   ownership · Invariants) — edit the affected section in place, never
   append a per-PROJ or "built in PROJ-n" section; that history is what
   `docs/DECISIONS.md` and git are for. Where the build deviated from the
   plan, the section states what was built and the DECISIONS.md entry says
   "planned X, built Y, because ..." — never silently overwrite the baseline.
   A baseline from before these four sections (an older intake) keeps its
   headings: rewrite the section that holds the affected statement; when
   none fits, add the missing one of the four sections — never a per-PROJ one.
   Entries with lasting WHY (rejected alternatives, constraints, trade-offs)
   are appended to `docs/DECISIONS.md` — append-only, one `D-<X>-<NN>`
   entry each (Decision, Context, Alternatives, Status), `ARCHITECTURE.md`
   links by ID instead of restating the WHY. When a decision replaces an
   earlier one, set the old entry's Status to `superseded by D-…`; never
   delete or rewrite it. Create the file on first use.
2. Migrate ground-file assumptions this PROJ validated into
   `docs/ARCHITECTURE.md`/`docs/GUIDELINES.md` and DELETE them from
   `ground-file.md` — the ground file holds ONLY what docs/ does not
   (redundancy rule §5).
3. Update `docs/PRODUCT.md` for new user-facing scope or terms.
4. Route QA proposals using the trap test (would a competent newcomer make this mistake because of a surprising property of this project?):
   target-state rules go in `docs/GUIDELINES.md` by topic; project-specific traps
   or hard limits go in its `## Traps` (≤10 top-level list entries, each
   `Don’t X → instead Y — why it happens here`). Project-specific quality checks
   go in `docs/review-checklist.md` § Antipatterns with detection signal and severity;
   existing losing patterns go in § Known Debt (do not re-flag, do not spread).
   Generic quality findings use the existing QA catalog, not a copied project catalog.
   Factory-owned generic Don’ts stay only in role manifests; never duplicate them in Traps.
   At either cap, curate rather than append. Durable project-wide rules still go
   through the AGENTS.md candidate pipeline (section 5), never directly.
5. Register new components in `docs/components.md`.
6. Curate `src/**/agent.md`: keep what this PROJ confirmed, delete what
   it outdated, promote project-wide entries to AGENTS.md candidates.

**7b. Check and commit.** Run the caps check through the supplied dispatcher. Commit only approved documentation changes. Return the revision and paths. The supervisor records authorship and rechecks changed evidence and requests independent review for substantive documentation. Line counts are warnings.

## Content Ownership

| Info | Lives in |
|---|---|
| "What does this app do?" | `README.md` summary + `docs/PROJECT.md` feature guide |
| "How do I run it?" | `README.md` |
| "Which features exist and how do users use them?" | `docs/PROJECT.md` |
| "What are the detailed ACs of feature X?" | Linked PRD |
| "Why did we choose this architecture or dependency?" | `docs/TECHNICAL.md` |
| "What is the data model?" | `docs/TECHNICAL.md` |
| "How does data move through the system?" | `docs/TECHNICAL.md` with Mermaid flow/sequence diagrams |
| "What should future agents always remember?" | `AGENTS.md`, after user approval |
| "Where should Claude look for durable rules?" | `CLAUDE.md` pointer to `AGENTS.md` |
| "What bugs remain?" | `docs/PROJECT.md` QA note if source-backed |

## Rules

- English for all generated docs, even if the conversation is German.
- Human-readable first; implementation details only where they explain behavior or maintenance.
- Do not duplicate PRDs, architecture plans, or QA logs; summarize and link.
- Prefer source-backed statements over confident reconstruction.
- Keep diagrams valid Mermaid and small enough to read.
- No emojis unless the user explicitly asks.
- Do not fabricate setup commands, environment variables, tables, queues, services, or integrations.
