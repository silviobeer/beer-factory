---
name: beerfac_architecture
description: "Plan how a PROJ is implemented on the current system, written for software developers (covers all its PRDs): load the system docs, check the PRDs and all earlier specs against the code, judge whether the current architecture fits and plan a decoupled module or service where it does not, name the repositories to touch, run the quality lenses (security, scalability, performance, reliability, observability, operational excellence, data migration, cost) and record the technical design. No code, only high-level design decisions. Use when: (1) all PRDs for a PROJ exist and need a unified tech design, (2) cross-cutting tech decisions need a recorded rationale, (3) before creating implementation plans. Not for: writing code, per-PRD micro-decisions, or requirements gathering."
---

# Solution Architect

**Projects folder.** `<projects>` is the folder that
`bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints: the developer's
`FACTORY_PROJECTS_DIR`, in whatever repo or folder the skill runs (`specs/` in the current repo only when no folder is configured). Every artifact path
below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ. When the PROJ is
not given, ask the user which PROJ folder to use (an existing one or a new one)
instead of guessing. Commit artifacts in that folder's own repository
(`git -C <projects> …`), apart from the code.

## External handoff inputs (conditional)

In external mode, replace local PRD globs in cross-review command examples with the manifest and all referenced scoped baseline/response/engineering inputs; follow `beerfac_cross-review`'s external-ground-truth rules. Do not execute an absent `2_PRDs/` glob as if it covered the external baseline.

When the PROJ contains `external-handoff.json`, read [the receiving input contract](../beerfac_2e_handoff-refinement/references/input-contract.md). Its resolved product baseline, explicit approved responses and separate engineering requirements replace the local `2_PRDs/` input below; retain the existing structure gates. A malformed marker blocks instead of falling back to local PRDs. Keep received files and source AC text unchanged, including verbatim source language; return product changes to `beerfac_handoff-refinement` for product-owned reconciliation. Cover optional standalone engineering stories in `Engineering Stories Covered`, and target their architecture decisions with `Affects: ENG-US-<N>` where appropriate. They are technical scope with their own authority, not additional product PRDs.

Check the accepted baseline for each implementation repo before designing its scope. In shared architecture, name repository owners, versioned interfaces, cross-repo dependencies, compatible revisions and required integration evidence. Keep repository architecture derived from that shared revision; one repo's readiness does not clear another's blockers. A coordination-only repository needs no application intake. Hand off only applicable unblocked scope in a new user-started session.

## Artifact Language

From Requirements Engineer (Step 2) onward, write all newly authored artifacts
in English: PRDs, plans, decision records, handoff packages/prompts, findings,
worker reports, QA evidence summaries, documentation and PR descriptions.
Converse with the user in their language. Preserve identifiers, file paths,
verbatim source evidence and the product's required UI/localization language.
Concepts and discovery inputs may use another language; derive English artifacts
from them. Before CP1 approval, return non-English canonical PRD ACs to
Requirements Engineer for an approved English revision before downstream
verbatim copying. On resume after CP1 is sealed, preserve approved PRD/plan ACs
verbatim; a newer language policy alone must not reopen approval. New records
remain English. Change sealed canonical ACs only through an explicit user-
authorized revision and the owning review; never silently translate them.
External received ACs are quoted evidence: preserve their source language even
before CP1; the local-authoring language revision rule above does not authorize
translation or rewriting of an immutable package.


## Session Boundary

Through Step 4, each producing skill runs in its own user-started session.
Complete this skill's checks, automatic cross-review, reconciliation and required
user review here, then stop at the handoff. Do not invoke the next producing
skill, including a prerequisite or another PROJ, in this session. Internal
helpers and cross-review remain in this session. `/compact` is not a new session.
End with a copyable start prompt naming the next skill, workspace, PROJ (if any),
actual input artifact paths and any blockers. The next session reads those
artifacts rather than relying on chat history. Do not create a separate session-context file.
If blocked, name the owning skill and issue in the prompt; do not claim readiness.
If the track is complete, report completion without inventing a next step.

Turn all PRDs of one PROJ into one concise architecture document. First judge
whether the current architecture is compatible with the feature or improvement.
Where it is, the document says how the PROJ is built on the system as it is
today. Where it is not, or where building in place would add much complexity to
the architecture, the document plans a decoupled implementation: a new module or
service beside the current code. Either way it names the repositories touched.
Readers are software developers: the engineer who approves it at Checkpoint 1
and the agents that plan and implement from it (beerfac_plan-implementation,
implementers).

## Rules

- **English artifacts** regardless of the conversation language; see Artifact Language.
- **No code** in the architecture: no SQL, no TypeScript, no API
  snippets. WHAT and WHY, not HOW. Only `migration-design.md` may carry DDL.
- **Scope = architecturally significant only.** A decision belongs here when it
  affects multiple PRDs or waves, or is significant on its own: irreversible (a
  live-data migration), a security/trust boundary, or ownership of an external
  integration. Everything else — component trees, route names, field lists,
  validation shapes, folder and test layout — is left to the wave plan and the
  implementer. When in doubt, leave it out.
- **Fit first.** Before any design decision, judge whether the current
  architecture is compatible with the PROJ (see System Fit). The verdict decides
  the approach:
  - **It fits:** build in place. What exists is named by repository and path
    and reused or extended. A fresh design for something the system already has
    is a defect.
  - **It does not fit, or building in place would add much complexity to the
    architecture:** prefer a decoupled implementation, a new module or service
    that the current code reaches through one narrow contract, over bending the
    existing code.
- **Stack is inherited.** A touched repository's `docs/ARCHITECTURE.md` § Stack
  (recorded by `beerfac_bootstrap` 0c or `beerfac_intake` 0b) is the single source of truth: build on it, don't
  restate or re-open it. What spans repositories comes from the system docs.
  Never edit `docs/` or the system docs here — P7 (`beerfac_documentation`) promotes
  built changes.
- **Baseline changes are explicit.** A decision that changes anything the system
  docs or a repository's `docs/ARCHITECTURE.md` state — a new stack layer, closing an `open` Stack row,
  a moved boundary, new data ownership, a relaxed or new invariant — carries
  `**Changes baseline:** docs/ARCHITECTURE.md § <section>` and its Summary says
  what it supersedes. A contradiction without that line is a defect. The line
  tells implementers which injected baseline rule this PROJ overrides and is
  P7's to-do list for the curation.
- **Decomposed PROJs:** sibling PROJs are external dependencies or consumers.
  Document only the contract (ownership, dependency direction, shared entities,
  rollout assumptions), never their internals.
- **Don't touch PRDs.** Tech design lives in its own file.
- **Reconcile, don't narrate.** When review or the user changes a decision, rewrite
  the section as if it were right the first time — no "Correction (post-review)"
  or "an earlier draft said".

## Inputs

Read in this order. The system docs come first: everything after them is
judged against the current system.

1. **The system docs**, the folder that
   `bash @SKILLS_HOME@/beerfac_factory/scripts/factory config FACTORY_DOCS_DIR` prints. Read
   its `AGENTS.md` and the pages that file names for orientation; in
   `ARCHITECTURE.md` the repository map, the contracts between repositories and
   the tenancy and sync rules; `GUIDELINES.md` and `GLOSSARY.md`; and the ADRs and
   detail pages on the parts this PROJ touches. They are the current state of
   the system. Without a configured folder, use this repo's `docs/` and tell the
   user that the fit is limited to this repo.
2. **The specs of every previous step of this PROJ**, as context. List
   `<projects>/PROJ-<X>-<theme>/` and read what each step before this one left
   there; a folder under its legacy name counts (see the last line of this
   skill):

   | Step | Read |
   |---|---|
   | 0 | `0_context/`: the seed and any supplied brief |
   | 1a | the stakeholder brief the concept names as its source (`<projects>/_clarification/`) |
   | 1, 1e | `1_concept/PROJ-<X>-concept.md` with its Concept Sync Log, and `PROJ-<X>-direction-log.md` |
   | 1b | `1b_visual-companion/`: `layout-decision.md` and the chosen layout |
   | 1c | `1c_design/design-language.md`, or the canonical shared design language of another PROJ if this one consumes it |
   | 1d | `1d_prototypes/`: `implementation-handoff.md`, `iteration-log.md` and the sitemap; resolve screens via the handoff's source/preview references, HTML files as fallback (component imports show UI reuse, not approved business logic) |
   | 2, 2c | **all** PRDs in `2_PRDs/`, with their `*-review-decisions.md` and `review-changelog.md` |

   Skip `2b_handoff/`: it is a generated copy. The PRDs are the requirement:
   find in them the shared entities, auth, data flows, and which PRDs need a
   backend. The earlier specs explain the intent, the scope boundaries and the
   UI the PRDs assume. Where one of them contradicts a PRD, the PRD wins and the
   contradiction goes to the user as an open question. Before System Fit, tell
   the user in one line which steps had specs and which had none.

   **Nothing from a later step.** Do not read what Steps 4 to 8 left in the
   PROJ folder, and drop it from context if it was already loaded: the wave
   plans and `wave-gate-config.json` in `3-4_plan/`, `5_progress/`, `6_qa/`,
   `7_documentation/`, `8_delivery/`, `context/`, `decisions.md`,
   `ground-file.md`, and their legacy names. They were derived from an earlier
   architecture, so the plan must not follow them. This step's own earlier
   output (`PROJ-<X>-architecture.md`, `PROJ-<X>-migration-design.md` and their
   review findings) is the document under revision, not context. When
   later-step artifacts exist, say in the handoff that they predate this
   architecture.
3. `<projects>/INDEX.md` if present.
4. Each touched repository's own `docs/ARCHITECTURE.md` (Stack + load-bearing
   architecture) and `docs/GUIDELINES.md` if present.
5. Approved concept/PRD/architecture of blocking sibling PROJs, as dependency
   context only.

Before processing the PRD inputs, run:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check prds <projects>/PROJ-<X>-<theme>/2_PRDs
```

A non-zero exit blocks architecture work; return malformed PRDs to
`beerfac_requirements-engineer` for correction.

<!-- only:claude -->
Ask the user (`AskUserQuestion`) only about open cross-cutting questions, e.g.
<!-- /only -->
<!-- only:codex -->
Ask the user directly only about open cross-cutting questions, e.g.
<!-- /only -->
accounts and roles, cross-device sync, third-party integrations, migration
rollback policy, or a UI handoff that conflicts with § Stack.

## System Fit (before any decision)

Answer two questions in this order: is the current architecture compatible with
this feature or improvement, and how is it then built. The docs say where to
look; the code is the evidence.

1. **Locate.** For each PRD (per story where they differ), find what it lands
   on: the repositories, and in them the existing modules, endpoints, entities,
   screens and components, jobs and messages. The repository map in the system
   `ARCHITECTURE.md` names the repositories; they are checked out side by side
   with the docs folder. Read the code read-only and keep file references. With
   several repositories, give each to one read-only subagent with the PRD
   questions and keep only its findings.
2. **Classify** each requirement: `reuse` (exists, used as is), `extend` (exists
   and changes), `new` (does not exist; name the repository and layer that gets
   it) or `conflict` (cannot be built without breaking an invariant or a
   contract the system docs state: tenancy, a published API, a sync endpoint, a
   contract between repositories).
3. **Judge the fit.** Give one verdict per PRD, or one for the PROJ when the
   PRDs agree, and name its evidence by path:
   - `fits`: it is built from `reuse`, `extend` and `new` parts that follow the
     structure the repositories already have.
   - `strains`: it can be built in place, but only by adding much complexity to
     the architecture (complexity as
     [the design guidelines](references/design-guidelines.md) define it). Signs:
     - a module gets a second responsibility, or branches that exist only for
       this PROJ;
     - the change spreads over modules or repositories that have no other
       reason to change together;
     - an existing service needs a stack layer, runtime or data store it does
       not have;
     - a shared entity, a published contract or a frozen part has to change for
       something only this PROJ uses;
     - repositories that ship on their own would have to ship together.
   - `does not fit`: the current structure has no place for it, or a
     load-bearing design choice of the system works against it. A `conflict`
     that a decoupled implementation avoids, without touching the invariant or
     contract, belongs here.

   The verdict is about the architecture, not the amount of work: a large change
   that follows the existing structure `fits`.
4. **Choose the approach.** `fits` is built in place. For `strains` and
   `does not fit` the default is a decoupled implementation: the new capability
   lives in a module or service of its own, and the current code changes only
   at one narrow contract (an API, a message, or an extension point, existing or
   new).
   - Take the smaller form that works. A new module inside an existing
     repository, when that repository's stack and deployment suit it. A new
     service, with its own repository and deployable, only when it needs its own
     runtime, scaling, release cycle or data store.
   - A decoupled part obeys every invariant of the system docs, tenancy first,
     and uses existing capabilities through their contracts instead of
     rebuilding them.
   - Building a `strains` PRD in place anyway needs a stated reason, e.g. one
     transaction that must stay atomic, or data ownership that would be split.
   - Record a decoupled approach as a decision: the boundary of the new module
     or service, its contract to the current code, and why building in place was
     rejected. Its Summary says where the new code lives and the only point
     where existing code may change. A new service also carries
     `Changes baseline` for the repository map.

   Tell the user the verdict and the approach in two lines before designing.
   A new service adds a deployable to run: ask the user to confirm it first.
5. **Stop on a conflict or a gap.** Two findings stop this skill until the PRD
   is changed: a `conflict` that no approach avoids, and a gap, a requirement
   the PRD leaves too open, or states inconsistently, to place in the system.
   Finish steps 1 to 4 for every PRD first, so that all findings come out in
   one pass. Then write no architecture document and no decision, not even for
   the PRDs a finding does not touch; an existing architecture document stays
   as it is.

   End the session with a stop report the user can pass to the Product
   Manager, in the conversation language and in product terms. For each
   finding: the requirement by ID (PRD, story, AC); what is inconsistent or
   missing; why it cannot be built on the system as it is, with the rule or
   contract in plain words; and the decision the PRD needs. Below each, one
   line of evidence for developers: the system docs page and the code path.
   The report is the whole handoff: give no start prompt and name no earlier
   skill, because changing the PRD is the Product Manager's decision. This
   skill runs again on the changed PRD. Never narrow an AC silently and never
   plan around an invariant. In external mode the received baseline is
   immutable: the report names `beerfac_handoff-refinement` as the place where the
   product owner reconciles it.
6. **Fix the repository set.** A repository with an `extend` or a `new` is
   touched; one that is only read from is not. A new service is a repository
   of its own, listed as `new`. A repository that is not checked out is listed
   as `not verified`, with what could not be checked. A change to a contract
   between repositories names both sides.

## Library Scan (build vs. buy)

Before deciding, list every generic capability the PRDs require — file
export/import (Excel, CSV, PDF), date/time zones, uploads, charts, rich text,
i18n, validation, auth, payments, search and the like — and settle how each is
covered, in this order: existing project code, an already installed dependency,
the platform/framework, a new library. Hand-building a generic capability needs
a stated reason (no fit, license, size, security). Delegate the scan to one
subagent when it covers several capabilities.

Verify every candidate against its registry (e.g. `npm view <pkg>`, PyPI,
crates.io), never from memory: exact package name and source, license, last
release, maintenance, known advisories, server/client and bundle fit with
§ Stack, and whether it covers the ACs. Prefer the smallest fit; compare 2–3
candidates only when the choice is not obvious. Only when no acceptable
coverage option from this order (or a justified hand-built one) meets an AC
unchanged is it a product
question (adapt the AC or accept the heavier option) for the user or, in
external mode, `beerfac_handoff-refinement` — never silently narrow the AC.

## Module Design (deep modules)

Design every module this PROJ adds or reshapes to be **deep**: much behaviour
behind a small interface. A module is anything with an interface and an
implementation: a service, a package, a class. Read
[the design guidelines](references/design-guidelines.md) before the first
decision: they hold the principles of John Ousterhout's *A Philosophy of
Software Design* and the red-flag check. The plan applies them to services,
modules and interfaces; classes and functions stay with the implementer.

1. **Name what each module hides.** For every module in a `New` or `Extends`
   bullet, state the design decision it keeps to itself, so that decision can
   change without its callers changing. A module that hides nothing is shallow:
   merge it into its caller or its callee.
2. **Describe the interface first.** State in one or two sentences what a
   caller must know: the operations, and the invariants, ordering and error
   modes that come with them. Keep the common case the simplest one, and let
   the module decide what it can, instead of handing its callers a flag, a
   configuration parameter or an error.
3. **Design it twice.** For each decision that places a module or sets an
   interface, sketch two designs that differ in kind, compare them on depth,
   information hidden and existing code changed, and choose. The decision body
   names the rejected design in one clause.
4. **Carry it to the implementer.** The Summary of a decision that creates or
   reshapes a module says what the module hides and what its callers use,
   because the Summary is the only line a worker sees.
5. **Run the red-flag check** of the guidelines on the draft before the
   structure gate. Done when every hit is fixed or the decision says why it
   stays.

## Quality Lenses

Look at the draft design through eight lenses before the structure gate. A lens
is a fixed set of questions about one quality attribute; its file holds them.
Lenses can add or change decisions, so run them before you call the design done.

| Lens | Applies when the PROJ… | Questions |
|---|---|---|
| Security | adds or changes an entry point, a role or permission, personal or tenant data, an upload, a secret or an external integration | [lens-security.md](references/lens-security.md) |
| Scalability | handles data or traffic that grows with tenants, users or time; bulk work, fan-out, jobs or queues | [lens-scalability.md](references/lens-scalability.md) |
| Performance | adds or changes a path users wait on: list, search, report, sync, app start, heavy query or payload | [lens-performance.md](references/lens-performance.md) |
| Reliability | calls an external system, writes to more than one system, consumes messages, retries or syncs | [lens-reliability.md](references/lens-reliability.md) |
| Observability | adds a flow, job, consumer, integration or service, or a failure no user would report | [lens-observability.md](references/lens-observability.md) |
| Operational Excellence | ships more than one repository, adds a deployable, config, flag or manual step | [lens-operational-excellence.md](references/lens-operational-excellence.md) |
| Data Migration | changes data that already exists: live schema, backfill, moved or reformatted data | [lens-data-migration.md](references/lens-data-migration.md) |
| Cost | adds a resource, a usage-priced call (third party, messaging, model API) or growing storage | [lens-cost.md](references/lens-cost.md) |

1. **Triage.** Mark each lens `yes` or `no` from its trigger; a `no` gets a
   one-line reason. Tell the user the triage in one line.
2. **Run every `yes` lens** in its own read-only subagent, all in parallel. Give
   each its lens file, the PRDs, the System Fit findings with their paths, the
   draft decisions and flows, and the system docs pages the lens names. Each
   returns, per risk: the risk in one sentence, its evidence (doc page or code
   path), its severity (High, Medium, Low), and either an existing mechanism
   that covers it (by path), a proposed decision, or a product question.
   Operational Excellence and Data Migration also return proposed Release Plan
   rows. Keep only the returned lists.
3. **Decide.** You own every answer; subagents only propose. Each High and
   Medium risk ends in one of three answers: an existing mechanism named by
   path; a new or changed decision whose Summary carries what an implementer
   must obey; or a product question for the user (a missing latency target, a
   volume, a limit, a cost ceiling). A Low risk that changes no decision is left
   to the implementer and QA. Scope stays architecturally significant (see
   Rules), and an AC is never narrowed to make a risk go away.
4. **Record** the result in `## Quality Attributes`: all eight lenses, `yes` or
   `no`, with the answers by ID.
5. **Write the Release Plan** when Operational Excellence or Data Migration is
   `yes`: every step that takes the PROJ from merged code to working in
   production, in order. `code` steps ship in the PROJ's own commits (a
   migration, a flag defaulting off, a config key in the example env) and
   become wave plan tasks; `pre-deploy`, `deploy` and `post-deploy` steps are
   done by a named owner around the deploy (create a secret, ship a repository
   first, turn the flag on per tenant, run and verify a backfill) and reach the
   PR body as a checklist. Each step names how it is verified and how it is
   rolled back, or why it cannot be.

Done when every lens has its row, every High and Medium risk of a `yes` lens
has its answer, and every release step the answers imply is a row of the
Release Plan.

## Output: `<projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md`

One file. It is the single architecture source for CP1, the implementer
bundles, QA and P7 — there is no separate delta or summary file.

```markdown
# PROJ-<X> Architecture — <theme>

## Overview
[2-3 sentences: what this PROJ builds and how it fits the existing system]

## PRDs Covered
- PROJ-<X>-PRD-1: <desc>

## Repositories Touched
| Repository | Change | PRDs | Baseline | Depends on |
|---|---|---|---|---|
| <repo> | <one line: what changes here> | PRD-1, PRD-2 | own / system docs only / new | <repo that must ship first, or -> |
[Every repository that changes, in the order they must ship. Baseline `own`: the
repository has its `docs/ARCHITECTURE.md`; `system docs only`: it has none yet;
`new`: this PROJ creates the repository for a new service. Mark a repository
that is not checked out `not verified`. Below the table, one line per contract that changes
between repositories: both sides, what changes, and how the system docs' rule
for contract changes is met.]

## Implementation on the Current System
**Architecture fit:** <fits | strains | does not fit>: <one sentence with the evidence>
**Approach:** <in place | decoupled as a new module in <repo> | decoupled as the new service <name>>: <for decoupled, the one contract to the current code>
### PRD-1: <title>
- **Builds on:** <existing parts used as they are, each with repository and path>
- **Extends:** <existing parts that change, each with repository and path, and how in one line>
- **New:** <what does not exist yet: repository, layer, responsibility, what it hides>
[The two lead lines give the verdict and approach of System Fit for the PROJ; a
PRD that differs repeats them as `Fit` and `Approach` bullets in its block. One
block per PRD, 3-6 lines; omit an empty bullet. Existing parts are named by
path. New parts get repository, layer, responsibility and what they hide (see
Module Design): their internals are left to the wave plan. For a decoupled PRD, `Extends` holds only the
contract point in the current code.]

## System Boundaries
[Only if new/changed. Mermaid flowchart; mark new parts with `classDef new` + `:::new`.]

## Data Model
[One line per entity: owning PRDs, relationships. No fields, types, constraints,
indexes. Add an erDiagram (names + cardinality only) at 3+ related entities.]

## Key Flows
### Flow N: <title>
**Affects:** PRD-2 | all
**Summary:** <one sentence: the ordering or guarantee implementers must keep — the only line they see>
[sequenceDiagram. 0-3 flows that cross system boundaries or are significant per
Rules — auth, real-time, async work, external integrations, multi-system writes.
Omit the section if none.]

## Cross-Cutting Tech Decisions
### Decision N: <title>
**Affects:** PRD-1, PRD-3 | all
**Changes baseline:** docs/ARCHITECTURE.md § <section>   ← only when it changes the baseline
**Summary:** <one sentence: WHAT + short WHY — the only line implementers see>
[3-6 sentences: the decision and its one real reason. Cite requirements by ID
("per PRD-2 US-2 AC-9"), don't quote them. Numbers stay stable through
reconciliation — wave plans cite them.]

## Quality Attributes
| Lens | Applies | Risks | Answer |
|---|---|---|---|
| Security | yes | <one line per High/Medium risk, `;`-separated> | Decision 3; existing: <repo>/<path> |
| Scalability | no | - | n/a: <one-line reason> |
[All eight lenses of Quality Lenses, in that order, each exactly once. `Applies`
is `yes` or `no`. A `yes` row answers each risk with a `Decision N`, a `Flow N`
or `existing: <path>`, or names an open product question as `question: <text>`;
a `no` row's Answer is `n/a: <reason>`. Implementers never see this table: what
they must obey is in the Summary of the decision it points to.]

## Release Plan
| Step | Phase | Where | Action | Owner | Verify | Rollback |
|---|---|---|---|---|---|---|
| R1 | code | <repo> | <what ships in the PROJ's commits> | agent | <test or check> | <how it is undone> |
| R2 | pre-deploy | <repo, environment or system> | <what is done before the deploy> | <role> | <read-back that proves it> | <how, or `irreversible: <reason>`> |
[Required when Operational Excellence or Data Migration applies; otherwise
omit it. Steps `R1`…`Rn` in execution order; Phase is `code`, `pre-deploy`,
`deploy` or `post-deploy`. A `code` step is cited as `Release Plan R<n>` by the
wave plan task that ships it; the other steps are rendered into the PR body as
a checklist for whoever merges and deploys. Verify is a read-back, never the
mutating command itself. Quality Attributes answers may cite steps by ID.]

## UI Implementation Constraints
[Only with a UI handoff: project mode (greenfield/brownfield/hybrid), component
families to preserve, shared new-component candidates, interaction containers
that must stay consistent, design-token constraints. No component tree. Framework,
styling, component library come from § Stack; design system from beerfac_frontend-design.
If the handoff conflicts with § Stack, § Stack wins — raise it as an open question.]

## Cross-PROJ Dependencies
[Only if decomposed: siblings consumed/blocking, contract, out of scope]

## Dependencies
[One line per generic capability from the Library Scan: capability → package
with version range and license, or the existing dependency, code or
platform/framework feature that covers it; affected PRDs,
one-line reason. Hand-built capabilities state their reason (no fit, license,
size, security).]
```

Example decision:

```markdown
### Decision 2: Live status via subscriptions
**Affects:** PRD-2, PRD-3
**Summary:** Status updates arrive through Supabase subscriptions, not polling (users need instant feedback).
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

**Diagrams:** valid Mermaid, ~12 nodes max, one-sentence caption each, derived from
the inputs — never invented. Participants are systems or major components;
messages are intents, not routes, SQL, or method names; `alt`/`opt` only where
observable behavior differs. Diagrams illustrate decisions, they don't replace the WHY.

**Migration escape valve:** if a live-data migration decision can only be verified
with DDL-level detail (uniqueness scope, triggers, validation queries, rollback),
put that detail in `3-4_plan/PROJ-<X>-migration-design.md`, organized by decision.
The architecture names the decision and WHY in plain language and points there
("detailed in `PROJ-<X>-migration-design.md` § Decision 3").

## Implementer view (generated — never hand-written)

`factory render context` builds what workers see from this file: Overview,
Repositories Touched, Data Model, Cross-PROJ Dependencies, Dependencies and
(frontend roles only) UI Implementation Constraints verbatim; PRDs Covered,
Implementation on the Current System, System Boundaries, Quality Attributes
and every diagram dropped; each decision and key flow reduced to
`Decision N: <title> (Affects) — Summary` (`Flow N: …` alike) plus an override
note when it `Changes baseline`, filtered to the PRDs of the running wave. So:

- Every decision and flow is a `### Decision N: <title>` / `### Flow N: <title>`
  heading with both `**Affects:**` (at least one `PRD-n`, or `all`) and
  `**Summary:**`. The compiler fails on a malformed heading, a missing or doubled
  field, and (`check`) an item whose PRDs are in no wave — never drops it silently.
- Whatever an implementer must obey goes into a Summary; the body and the
  diagram stay for the human and the reviewers. A migration decision's Summary
  keeps its `migration-design.md` pointer.
- The non-decision sections go verbatim into every worker file — keep them
  to the format above. `beerfac_plan-implementation` runs the budget check once waves exist.
- `Implementation on the Current System` is for the approver, the reviewers and
  `beerfac_plan-implementation`, which turns it into the tasks a worker gets. A part an
  implementer must build on or must not duplicate also goes into a decision's
  Summary.

## Cross-Review (automatic, same turn)

After writing and after every architecture change, run this structure gate
before provider review (failure blocks review and handoff):

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check architecture \
  <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md \
  <projects>/PROJ-<X>-<theme>/2_PRDs
```

It requires the complete local PRD set, Overview, PRDs Covered and Cross-Cutting
Tech Decisions, and checks IDs and fields. `PRDs Covered` uses full
`PROJ-X-PRD-Y` IDs; `Affects` uses comma-separated `PRD-Y` IDs or `all` alone.
Optional sections remain optional. The gate does not require `Repositories
Touched`, `Implementation on the Current System` or `Quality Attributes`: write
all three always, the review checks them. A `Quality Attributes` section that is
present must list the eight lenses once each, with `yes`/`no`, and every
`Decision N`, `Flow N` or `R<n>` it names must exist. Operational Excellence or
Data Migration at `yes` requires a `Release Plan`, whose rows need all seven
cells, unique `R<n>` steps and a known Phase. Technical sense and whether a baseline override is needed
remain review decisions.

Then, without asking:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review architecture <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md \
    <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-migration-design.md \
  --ground-truth <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md \
    <projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-*.md docs/ARCHITECTURE.md docs/GUIDELINES.md \
    <projects>/PROJ-<X>-<theme>/1d_prototypes/implementation-handoff.md \
    <design-language file read as input, local or shared> \
    <sibling PROJ files read as input> \
    <system docs pages read as input 1> \
  --author-provider <current-writer> --persist --round 1
```

- Drop paths that don't exist (the script fails on missing files); never drop a
  PRD. If the context cap rejects the call, tell the user which inputs you left out.
- `--persist` is mandatory: CP1's fast path reads the persisted round and ledger.
- Reconcile and re-review through round 3 while any findings remain; a changed
  decision gets a matching Summary. Further rounds only on user request.

## Handoff to beerfac_plan-implementation in a new session

Summarize decisions, cross-review result and open questions, then stop. Provide
a copyable start prompt for **beerfac_plan-implementation** (4) with this workspace, PROJ,
architecture path, PRD directory, the repositories touched and the approach (in
place or decoupled). The user opens a new session; approval of
architecture and plans still happens together at Checkpoint 1 (Step 5).
If Critical/High findings remain after round 3, review failed to run (exit `1`
is not a round), or a product decision is open, hand off the blocker to its
owning skill instead of claiming the architecture is ready for planning.

Update `<projects>/INDEX.md` status to "In Progress" if it exists. Say once:

> "Architecture is ready at `<projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md`. Cross-review: <clean | N findings reconciled>. Start **beerfac_plan-implementation** in a new session using the prompt below; you approve architecture and plans together at Checkpoint 1."

Commit: `docs(PROJ-<X>): Add architecture for <theme>`

Legacy PROJ folders: see `beerfac_0_guide/references/legacy-layout.md`.
