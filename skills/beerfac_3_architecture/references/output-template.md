# Architecture Output Template & Compiler Contract

Single source of truth for `<projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md` (and optional `PROJ-<X>-migration-design.md`). This single file serves Checkpoint 1, implementer context bundles, QA, and P7 — never write a separate delta or summary file.

The filename (`PROJ-<X>-architecture.md`) and the document's single H1 heading (`# PROJ-<X> Architecture — <theme>`) must agree on `<X>`.

## Template

````markdown
# PROJ-<X> Architecture — <theme>

## Overview
<2–3 sentences: what this PROJ builds and how it fits the existing system>

## PRDs Covered
- PROJ-<X>-PRD-1: <short description>

## Engineering Stories Covered
<!-- External mode only, when standalone engineering stories exist for this repo -->
- PROJ-<X>-ENG-US-1: <short description>

## Repositories Touched
| Repository | Change | PRDs | Baseline | Depends on |
|---|---|---|---|---|
| <repo> | <one-line summary of changes> | PRD-1, PRD-2 | own / system docs only / new | <upstream repo or -> |

- **Contract change (<producer> → <consumer>):** <what changes and how the contract-change rule is met>

## Implementation on the Current System
**Architecture fit:** <fits | strains | does not fit>: <one sentence with evidence>
**Approach:** <in place | decoupled as a new module in <repo> | decoupled as the new service <name>>: <contract point if decoupled>

### PRD-1: <title>
- **Builds on:** <repo>/<path> — <existing part used as-is>
- **Extends:** <repo>/<path> — <one-line change>
- **New:** <repo>, <layer> — <responsibility and what it hides>

## System Boundaries
<!-- Optional: only if boundaries are added or changed -->
```mermaid
flowchart LR
  ...
```
<One-sentence caption.>

## Data Model
<!-- Optional -->
- **<Entity>:** owned by PRD-1; <relationships to other entities>

## Key Flows
<!-- Optional: omit if none -->
### Flow 1: <title>
**Affects:** PRD-1, PRD-3 | ENG-US-1 | all
**Summary:** <one sentence: ordering or guarantee implementers must keep>

```mermaid
sequenceDiagram
  ...
```
<One-sentence caption.>

## Cross-Cutting Tech Decisions
### Decision 1: <title>
**Affects:** PRD-1, PRD-3 | ENG-US-1 | all
<!-- Only when this decision changes the baseline; omit the line otherwise -->
**Changes baseline:** docs/ARCHITECTURE.md § <section>
**Summary:** <one sentence: WHAT + short WHY>

<3–6 sentences: the decision, its core rationale, and requirement IDs such as "per PRD-2 US-2 AC-9".>

## Quality Attributes
| Lens | Applies | Risks | Answer |
|---|---|---|---|
| Security | yes | <High/Medium risks, `;`-separated> | Decision 1; existing: <repo>/<path> |
| Scalability | no | - | n/a: <one-line reason> |

## Release Plan
<!-- Required when Operational Excellence or Data Migration is `yes`; omit otherwise -->
| Step | Phase | Where | Action | Owner | Verify | Rollback |
|---|---|---|---|---|---|---|
| R1 | code | <repo> | <what ships in commits> | agent | <test or check> | <how to undo> |
| R2 | pre-deploy | <repo, env, or system> | <action before deploy> | <role> | <read-back check> | <how to undo, or `irreversible: <reason>`> |

## UI Implementation Constraints
<!-- Optional: only with a UI handoff -->
- **Mode:** <greenfield | brownfield | hybrid>
- **Preserve:** <existing component families and interaction containers>
- **Shared candidates:** <new reusable component candidates>
- **Tokens:** <design-token constraints>

## Cross-PROJ Dependencies
<!-- Optional: only when decomposed across PROJs -->
- **PROJ-<Y>:** <consumed/blocking, shared contract, out-of-scope boundary>

## Dependencies
<!-- Optional: from Library Scan -->
- **<Capability>:** <package@range (license) | existing dependency/code/platform> — <PRDs>; <one-line reason>
````

---

## Section-by-Section Rules

Every section appears at most once. **Required** sections must exist and be non-empty to pass `factory check architecture`. **Always write** sections are optional to the structure gate but required by cross-review in standard architecture docs. **Conditional** and **optional** sections are omitted when they do not apply. Delete the template's HTML comments when writing: sections included verbatim reach every worker file.

- **Overview** *(required)*: 2–3 sentences describing what this PROJ builds and how it fits the current system.
- **PRDs Covered** *(required)*: List every input PRD exactly once using its full `PROJ-<X>-PRD-<Y>` ID. Never include bare `PRD-<Y>` tokens in this section.
- **Engineering Stories Covered** *(conditional — external mode)*: Required when standalone engineering stories exist for this repository. List every declared story exactly once using its full `PROJ-<X>-ENG-US-<N>` ID (no bare `ENG-US-<N>` tokens). These are technical scope with their own authority, not product PRDs.
- **Repositories Touched** *(always write)*: List every repository that changes, ordered by required shipping sequence.
  - `Baseline` is `own` (repo has `docs/ARCHITECTURE.md`), `system docs only` (no repo baseline yet), or `new` (this PROJ creates a new service repository).
  - Mark any repository not checked out locally as `not verified` and note what could not be checked.
  - Below the table, add one line per cross-repository contract change naming both sides, what changes, and how the system docs' contract-change rule is met.
- **Implementation on the Current System** *(always write)*:
  - Start with the two PROJ-level lead lines (`Architecture fit` and `Approach`). If an individual PRD differs, override them with `Fit` and `Approach` bullets inside that PRD's block.
  - Add one `### PRD-<Y>: <title>` block (3–6 lines) per PRD and omit any empty bullet.
  - `Builds on` and `Extends` name existing parts by repo and path. `New` states repo, layer, responsibility, and what design decision the new module hides (internals belong in the wave plan).
  - For a decoupled PRD, `Extends` lists only the narrow contract point in existing code.
- **System Boundaries** *(optional — only if boundaries are added or changed)*: Mermaid `flowchart`; mark new parts with `classDef new` and `:::new`.
- **Data Model** *(optional)*: One line per entity naming owning PRDs and relationships — no fields, types, constraints, or indexes. Add a Mermaid `erDiagram` (entity names and cardinality only) when 3 or more related entities exist.
- **Key Flows** *(optional — omit if none)*: 0–3 flows that cross system boundaries or are architecturally significant (auth, real-time, async work, external integrations, multi-system writes). Each item follows the same `### Flow N: <title>`, `**Affects:**`, and `**Summary:**` contract as decisions, plus a Mermaid `sequenceDiagram`. A non-empty `## Key Flows` section must define at least one `### Flow N: <title>` item.
- **Cross-Cutting Tech Decisions** *(required)*:
  - Every item uses `### Decision N: <title>` with a unique ID, a non-empty title, and exactly one non-empty `**Affects:**` and `**Summary:**` line.
  - `**Affects:**` (for both decisions and flows) must be either `all` alone or a comma-separated list of known `PRD-<Y>` and/or declared `ENG-US-<N>` IDs.
  - Include `**Changes baseline:** <doc § section>` (non-empty) whenever a decision supersedes baseline docs — including a new service updating the repository map. Omit the line otherwise.
  - `**Summary:**` is one sentence giving WHAT and a short WHY — the only line implementers see.
  - Body is 3–6 sentences stating the decision and its core rationale. Cite requirements by ID (`per PRD-2 US-2 AC-9`) without quoting them. Keep `Decision N` numbers stable across reconciliation rounds because wave plans and quality rows cite them.
- **Quality Attributes** *(always write)*:
  - 4-column table (`Lens | Applies | Risks | Answer`) listing all 8 lenses exactly once in this exact order:
    `Security`, `Scalability`, `Performance`, `Reliability`, `Observability`, `Operational Excellence`, `Data Migration`, `Cost`.
  - `Applies` must be `yes` or `no`.
  - A `no` row sets `Risks` to `-` and starts `Answer` with `n/a: <reason>`.
  - A `yes` row lists High/Medium risks (`;`-separated) and answers with at least one valid reference: `Decision N`, `Flow N`, `R<n>` (a Release Plan step), `existing: <repo>/<path>`, or `question: <text>`. Every referenced `Decision N`, `Flow N`, or `R<n>` must be defined in this document.
- **Release Plan** *(conditional — required when `Operational Excellence` or `Data Migration` is `yes`; omit otherwise)*:
  - Covers every step that takes the PROJ from merged code to working in production. `code` examples: a migration, a flag defaulting off, a config key in the example env. Non-`code` steps have a named owner; examples: create a secret, ship another repository first, turn the flag on per tenant, run and verify a backfill.
  - 7-column table (`Step | Phase | Where | Action | Owner | Verify | Rollback`) with at least one row, in execution order.
  - `Step`: unique `R<n>` (`R1`, `R2`, …).
  - `Phase`: `code`, `pre-deploy`, `deploy`, or `post-deploy`.
  - `Where`, `Action`, `Owner`, `Verify`, and `Rollback` must all be non-empty and not `-`.
  - `code` steps ship in the PROJ's commits and are cited as `Release Plan R<n>` by the wave plan task that implements them. `pre-deploy`, `deploy`, and `post-deploy` steps render into the PR body as an operator checklist.
  - `Verify` must be a read-back check proving the outcome, never the mutating command itself.
  - `Rollback` must state how to undo the step, or `irreversible: <reason>` when it cannot be undone.
- **UI Implementation Constraints** *(optional — only with a UI handoff)*: Project mode (`greenfield`/`brownfield`/`hybrid`), component families to preserve, shared new-component candidates, interaction containers that must stay consistent, and design-token constraints. No component tree. Framework, styling, and component library come from § Stack, and the design system comes from `beerfac_frontend-design`; if the handoff conflicts with § Stack, § Stack wins and the conflict is raised as an open question.
- **Cross-PROJ Dependencies** *(optional — only when decomposed)*: Sibling PROJs consumed or blocked, shared contract, and explicit out-of-scope boundary.
- **Dependencies** *(optional)*: One line per generic capability from the Library Scan: capability → package (version range and license) or the existing dependency, code, or platform/framework feature that covers it, plus affected PRDs and a one-line reason. Hand-built generic capabilities must state their reason (`no fit`, `license`, `size`, or `security`).

---

## Examples & Diagrams

Example decision:

```markdown
### Decision 2: Live status via subscriptions
**Affects:** PRD-2, PRD-3
**Summary:** Status updates arrive through Supabase subscriptions, not polling (users need instant feedback).

Delivery screens subscribe to status changes on the delivery channel instead of polling the API (per PRD-2 US-2 AC-4, PRD-3 US-1 AC-2). Polling at sub-second intervals would saturate API workers under peak load while still lagging behind state transitions.
```

Example flow:

```mermaid
sequenceDiagram
  actor User
  participant App
  participant DB as Supabase
  User->>App: Submit delivery
  App->>DB: Store delivery
  DB-->>App: Change event
  App-->>User: Live status update
```

**Diagrams:** Use valid Mermaid, keep each diagram to ~12 nodes max, add a one-sentence caption, and derive every element strictly from the inputs (never invent components). Participants are systems or major components; messages express intents — never routes, SQL, or method names. Use `alt`/`opt` only where observable behavior differs. Diagrams illustrate decisions; they never replace the WHY.

---

## Migration Escape Valve

When a live-data migration decision can only be verified with DDL-level detail (uniqueness scopes, triggers, validation queries, rollback SQL), put that detail in `3-4_plan/PROJ-<X>-migration-design.md`, organized by decision (`§ Decision N`). Keep `PROJ-<X>-architecture.md` in plain language (the decision, its WHY, and a pointer such as `detailed in PROJ-<X>-migration-design.md § Decision 3`), and include that pointer in the decision's `**Summary:**` so implementers receive it.

---

## Implementer View (`factory render context`)

Workers never read `PROJ-<X>-architecture.md` raw; `factory render context` compiles a bounded implementer view from it:

- **Included verbatim (fenced blocks stripped):** `Overview`, `Repositories Touched`, `Data Model`, `Release Plan`, `Cross-PROJ Dependencies`, `Dependencies`, and — for non-backend roles only — `UI Implementation Constraints`. Keep these sections tight because they consume every worker's token budget (checked by `beerfac_plan-implementation` once waves exist).
- **Dropped:** `PRDs Covered`, `Engineering Stories Covered`, `Implementation on the Current System`, `System Boundaries`, `Quality Attributes`, and every fenced code block / diagram. (`Implementation on the Current System` is consumed by approvers, reviewers, and `beerfac_plan-implementation`, which translates it into wave tasks.)
- **Collapsed & wave-filtered:** Each `### Decision N` and `### Flow N` becomes a single line — `- **Decision N: <title>** (Affects: <affects>) — <summary>` (and similarly for `Flow N`), plus an override note when `**Changes baseline:**` is set — filtered to items whose `Affects` matches a PRD or `ENG-US` of the running wave (or `all`).
- **Fail-closed parsing:** Compilation fails rather than silently dropping content on any malformed `### Decision N:` / `### Flow N:` heading, missing or duplicate `**Affects:**` / `**Summary:**` line, duplicate or empty `**Changes baseline:**` line, an `Affects` naming no `PRD-<n>`, `ENG-US-<n>`, or `all`, non-empty `Key Flows` or `Cross-Cutting Tech Decisions` section with no valid items, or (during `check`) an item whose `Affects` reaches no wave.
- **Authoring rule:** Put everything an implementer must obey — including existing parts they must build on or avoid duplicating, baseline overrides, and any `migration-design.md` pointer — inside a decision or flow `**Summary:**`.
