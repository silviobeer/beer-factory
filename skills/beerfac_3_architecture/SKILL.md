---
name: beerfac_architecture
description: "Plan how a PROJ is implemented on the current system across all its PRDs: verify system fit, choose in-place vs. decoupled boundaries, run quality lenses, and record high-level technical decisions without code. Use when: (1) all PRDs exist and need a unified tech design, (2) before wave planning. Not for: writing code, per-PRD details, or requirements gathering."
---

# Architecture (Step 3)

Turn all PRDs of a PROJ into one architecture document covering system fit (in-place vs. decoupled), touched repositories, quality attributes, and cross-cutting decisions. Written for the Checkpoint 1 approver, `beerfac_plan-implementation`, and implementers.

**Projects folder.** `<projects>` is the path `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in this repo only when unconfigured). Artifacts live in `<projects>/PROJ-<X>-<theme>/` (legacy layouts: `beerfac_0_guide/references/legacy-layout.md`). Ask which PROJ to use (existing or new) if unspecified; never guess. Commit artifacts via `git -C <projects> …`, separate from code.

## Rules

- **No code:** State WHAT and WHY, never HOW—no SQL, TypeScript, or API snippets. Only `PROJ-<X>-migration-design.md` may contain DDL.
- **Architecturally significant only:** Record a decision only if it spans multiple PRDs/waves or is load-bearing alone (irreversible live-data migration, security/trust boundary, external integration ownership). Leave component trees, routes, field lists, validation shapes, and folder/test layout to wave plans and implementers. When in doubt, omit it.
- **Fit first:** Assess compatibility with the current architecture before designing (Workflow § 2). Reuse or extend what fits; decouple rather than bend existing code. Name what exists by repository and path; a fresh design for something the system already has is a defect.
- **Stack is inherited:** Each touched repo's `docs/ARCHITECTURE.md` § Stack (`beerfac_bootstrap` 0c / `beerfac_intake` 0b) is authoritative—never restate or reopen it. Cross-repo rules live in system docs. Never edit `docs/` or system docs here; `beerfac_documentation` (Step 7) promotes built changes.
- **Explicit baseline overrides:** Any decision changing system docs or a repo's `docs/ARCHITECTURE.md` (new stack layer, closed `open` Stack row, moved boundary, new data ownership, changed invariant, or new service) must carry `**Changes baseline:** docs/ARCHITECTURE.md § <section>` and state in `**Summary:**` what it supersedes.
- **Immutable requirements:** Never edit PRDs or silently narrow ACs. Route product questions and conflicts to the user, or to `beerfac_handoff-refinement` in external mode.
- **Decomposed PROJs:** Treat sibling PROJs as external dependencies/consumers; document only the contract (ownership, dependency direction, shared entities, rollout assumptions), never internals.
- **Reconcile, don't narrate:** Rewrite changed decisions cleanly—no "Correction (post-review)" or "an earlier draft said" notes.
- **Subagents read, the lead decides:** Subagents only read and report; every verdict, decision, and document edit stays with you. Brief each one with its inputs, its question, and the exact return format, and keep only what it returns. Code reading, prototype digests, library scans, and lens runs use the standard tier; the Design-it-twice drafts (§ 4) use the strongest model.
<!-- only:claude -->
  Pass the tier as the subagent's `model`: standard `sonnet`, strongest `opus` (or the strongest model the session offers).
<!-- /only -->
<!-- only:codex -->
  Spawn standard-tier subagents on the session's default model and the Design-it-twice drafts on the strongest model with high reasoning effort.
<!-- /only -->
<!-- only:antigravity -->
  Start standard-tier subagents on `inherit` and the Design-it-twice drafts on `pro` (or the strongest model the session offers).
<!-- /only -->
- **User questions:**
<!-- only:claude -->
  Use `AskUserQuestion`
<!-- /only -->
<!-- only:codex -->
  Ask the user directly
<!-- /only -->
<!-- only:antigravity -->
  Use `ask_question` (multiple-choice) or ask in chat
<!-- /only -->
  worded for the user's level (Workflow § 0), only for open cross-cutting questions (accounts/roles, cross-device sync, third-party integrations, migration rollback policy, or UI handoffs conflicting with § Stack).

## Workflow

### 0. User Level

Before loading inputs, ask the user's technical level in one question (skip it when the start prompt already states it):
<!-- only:claude -->
use `AskUserQuestion`
<!-- /only -->
<!-- only:codex -->
ask the user directly
<!-- /only -->
<!-- only:antigravity -->
use `ask_question`
<!-- /only -->
with the options `1 non-technical`, `2 technical`, `3 expert`. The level changes only how you talk to the user (questions, reports, handoff summary), never the architecture document, its sections, or its rigor.

| Level | Talk to the user |
|---|---|
| 1 non-technical | Product terms, no jargon. Settle technical choices the code and docs answer yourself and only report them. Ask only what needs a product decision, as consequences with options and your recommendation ("If the import fails halfway, users re-upload the file. Acceptable?"). The handoff summary says what changes for users, the risks, and what you need from them. |
| 2 technical | Technical terms are fine; explain non-obvious concepts in one clause. Questions name the options with their trade-offs and your recommendation. |
| 3 expert | Terse: decision IDs, paths, alternatives considered. Questions state the options and your pick in one or two lines. No explanations of standard concepts. |

### 1. Load Inputs and Validate PRDs

**External mode:** if the PROJ contains `external-handoff.json`, apply [Policies § External Handoff Inputs](#external-handoff-inputs-conditional) first; its inputs replace `2_PRDs/` throughout this workflow.

Read inputs in order so every requirement is evaluated against the current system:

1. **System docs:** Read `bash @SKILLS_HOME@/beerfac_factory/scripts/factory config FACTORY_DOCS_DIR`: `AGENTS.md` and referenced pages, `ARCHITECTURE.md` (repo map, cross-repo contracts, system invariants such as tenancy or sync where applicable), `GUIDELINES.md`, `GLOSSARY.md`, and relevant ADRs/detail pages. If unconfigured, fall back to this repo's `docs/` and note fit is limited to this repo.
2. **Prior-step specs:** List `<projects>/PROJ-<X>-<theme>/` and read Steps 0–2 outputs (legacy names count):
   - `0_context/`: seed and supplied briefs
   - `<projects>/_clarification/`: stakeholder brief named as the concept's source
   - `1_concept/PROJ-<X>-concept.md` (including its Concept Sync Log)
   - `1b_visual-companion/`: `layout-decision.md` and chosen layout
   - `1c_design/design-language.md` (or another PROJ's canonical shared design language)
   - `1d_prototypes/`: `implementation-handoff.md`, `iteration-log.md`, sitemap; delegate them to one subagent that resolves screens via handoff source/preview references (HTML fallback; component imports show UI reuse, not business logic) and returns per screen: the PRD stories it serves, reused components, new component candidates, and the data it shows or changes
   - `2_PRDs/`: **all** PRDs, `*-review-decisions.md`, and `review-changelog.md`
3. **Touched repo baselines & blocking siblings:** Each touched repo's `docs/ARCHITECTURE.md` (§ Stack, load-bearing architecture) and `docs/GUIDELINES.md`, plus approved concept/PRD/architecture of blocking sibling PROJs as dependency context only.

PRDs are authoritative (shared entities, auth, data flows, backend needs); earlier specs supply intent, boundaries, and assumed UI. On conflict, PRDs win and the contradiction becomes an open user question. Before System Fit, report in one line which prior steps had specs and which had none.

**Never read:** Skip `PROJ-<X>-direction-log.md`, `2b_handoff/` (generated copy), `1d_prototypes/_dropped/`, and all Step 4–8 artifacts (wave plans, `wave-gate-config.json`, `5_progress/`, `6_qa/`, `7_documentation/`, `8_delivery/`, `context/`, `decisions.md`, `ground-file.md`, and legacy equivalents)—drop them if loaded. Step 3's prior outputs (`PROJ-<X>-architecture.md`, `PROJ-<X>-migration-design.md`, review findings) are under revision, not context. Note stale downstream artifacts in the handoff.

Validate the PRD inputs (local or external) before processing:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check prds <projects>/PROJ-<X>-<theme>/2_PRDs
```

A non-zero exit blocks architecture work; return malformed PRDs to `beerfac_write-prd`.

### 2. System Fit

Answer in order: does the current architecture fit this PROJ, and how should it be built? Docs show where to look; code is the evidence. Read [design-guidelines.md](references/design-guidelines.md) (deep-module principles for services, modules, and interfaces; classes/functions stay with implementers) before judging fit.

1. **Locate:** For each PRD (per story if they diverge), inspect code read-only to locate touched repos, modules, endpoints, entities, screens, components, jobs, and messages (repos from `ARCHITECTURE.md` sit beside the docs folder). Keep file paths. Delegate the code reading: one subagent per repo, and within a repo one per PRD (or per story group) once the PROJ has 3 or more PRDs. Each returns, per requirement, the code paths found and its proposed classification (step 2) with evidence; you check and own the classification.
2. **Classify:** Tag each requirement `reuse` (as-is), `extend` (changes existing code), `new` (missing; name repo and layer), or `conflict` (breaks a documented invariant or cross-repo contract like tenancy, published API, or sync).
3. **Judge fit:** Give one verdict per PRD (or one for the PROJ if all agree) with code paths:
   - `fits`: built from `reuse`/`extend`/`new` following existing structure (fit, not work volume).
   - `strains`: in-place adds high complexity per [design-guidelines.md](references/design-guidelines.md) (second responsibility or PROJ-only branches, scattered edits across unrelated modules/repos, unsupported stack/runtime/store, shared entity or published/frozen contract changed for PROJ-only needs, or release-coupling independent repos).
   - `does not fit`: no home in current structure, or a load-bearing choice works against it (including a `conflict` avoided cleanly via decoupling).
4. **Choose approach:** Build `fits` in place. Default `strains`/`does not fit` to a decoupled module or service behind one narrow contract (API, message, or extension point):
   - Choose the smallest boundary: a module in an existing repo when stack/deployment suit it; a new service (own repo and deployable) only for separate runtime, scaling, release cycle, or data store.
   - Decoupled parts obey all system invariants (such as tenancy, where applicable) and reuse existing capabilities via contracts.
   - Building `strains` in place needs explicit justification (e.g., atomic transaction or indivisible ownership).
   - Record decoupling as a decision stating boundary, sole contract, and why in-place was rejected (`**Summary:**` names where new code lives and the sole change point in existing code; new services add `**Changes baseline:**` for the repo map).
   - Report verdict and approach in two lines before designing; ask the user to confirm before adding a new deployable.
5. **Stop on blocking conflicts or gaps:** An unavoidable `conflict` or requirement gap (too open/inconsistent to place) stops this skill until the PRD changes. Finish steps 1–4 across **all** PRDs first so every blocker surfaces in one pass; write no architecture or decision (leave existing files untouched). End with a stop report in the conversation language, worded for the user's level (§ 0; product terms at level 1): per finding, list IDs (PRD, story, AC), what is missing/inconsistent, why the system blocks it in plain words, the product decision needed, and one developer evidence line (doc page + code path). Give no start prompt and name no earlier skill; this skill reruns on the updated PRD. In external mode, point to `beerfac_handoff-refinement`. Never plan around an invariant.
6. **Fix repository set:** Repos with `extend`/`new` are touched (read-only repos are not); new services are `new`; unchecked-out repos are `not verified` (noting what went unchecked); changed cross-repo contracts name both sides.

### 3. Library Scan (Build vs. Buy)

List generic PRD capabilities (Excel/CSV/PDF, dates/time zones, uploads, charts, rich text, i18n, validation, auth, payments, search, etc.) and settle coverage in order: (1) existing code, (2) installed dependency, (3) platform/framework, (4) new library. Hand-building needs a stated reason (`no fit`, `license`, `size`, `security`). Delegate multi-capability scans to one subagent. Verify candidates live against their registry (`npm view <pkg>`, PyPI, crates.io)—never from memory—checking exact name/source, license, last release, maintenance, advisories, server/client and bundle fit with § Stack, and AC coverage. Prefer the smallest fit; compare 2–3 options only when non-obvious. Raise a product question (adapt the AC or accept the heavier option) for the user, or `beerfac_handoff-refinement` in external mode, only when no acceptable option meets an AC unchanged.

### 4. Draft Architecture and Deep Module Design

Re-apply [design-guidelines.md](references/design-guidelines.md) (read in § 2) and read [output-template.md](references/output-template.md), then write `<projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md`.

Make every added or reshaped module **deep** (substantial behavior behind a small interface):
1. **Hide a design decision:** State what each `New`/`Extends` module encapsulates; merge shallow pass-throughs.
2. **Describe the interface first:** State operations, invariants, ordering, and error modes in 1–2 sentences; keep the common case simple and pull complexity downward instead of exposing flags, config knobs, or raw errors.
3. **Design it twice:** Compare two fundamentally different designs on depth, hidden information, and existing code changed; note the rejected option in one clause of the decision body. For a decoupled part (`strains`/`does not fit`), launch two independent subagents with the same PRDs, System Fit findings, and design-guidelines.md, each told to draft one design that differs fundamentally from the obvious one in its boundary or interface (they never see each other's draft). Each returns: boundary and repo, interface (operations, invariants, error modes), the decision it hides, existing code changed, and its main weakness. Choose or combine; for in-place parts, compare the two designs yourself.
4. **Run the red-flag check:** Audit against [design-guidelines.md](references/design-guidelines.md) before the structure gate; fix every hit or record why it stays.

**Output contract:** Follow [output-template.md](references/output-template.md) for template, section rules, Mermaid rules, `PROJ-<X>-migration-design.md` DDL escape valve, and `factory render context` rules. Always write `Repositories Touched`, `Implementation on the Current System`, and `Quality Attributes`, and place everything an implementer must obey (hidden decisions, caller contract, reused parts not to duplicate, baseline overrides, `migration-design.md` pointer) in a `Decision N` or `Flow N` `**Summary:**` (the only line workers see).

### 5. Quality Lenses

Review the draft through all eight lenses before the structure gate—findings may add or revise decisions.

| Lens | Applies when the PROJ… | Questions |
|---|---|---|
| Security | adds/changes entry point, role/permission, personal/tenant data, upload, secret, or external integration | [lens-security.md](references/lens-security.md) |
| Scalability | handles data/traffic growing with tenants/users/time, bulk work, fan-out, jobs, or queues | [lens-scalability.md](references/lens-scalability.md) |
| Performance | adds/changes a user-waiting path: list, search, report, sync, app start, heavy query, or payload | [lens-performance.md](references/lens-performance.md) |
| Reliability | calls an external system, writes to multiple systems, consumes messages, retries, or syncs | [lens-reliability.md](references/lens-reliability.md) |
| Observability | adds a flow, job, consumer, integration, service, or a failure no user would report | [lens-observability.md](references/lens-observability.md) |
| Operational Excellence | ships multiple repos, or adds a deployable, config, feature flag, or manual step | [lens-operational-excellence.md](references/lens-operational-excellence.md) |
| Data Migration | changes existing data: live schema, backfill, moved, or reformatted data | [lens-data-migration.md](references/lens-data-migration.md) |
| Cost | adds a resource, usage-priced call (third party, messaging, model API), or growing storage | [lens-cost.md](references/lens-cost.md) |

1. **Triage:** Mark each lens `yes`/`no` (one-line reason for `no`) and report triage in one line.
2. **Run `yes` lenses in parallel:** Launch one read-only subagent per `yes` lens with its lens file, PRDs, System Fit findings/paths, draft decisions/flows, and named system docs. Each returns per risk: one-sentence risk, evidence (doc/path), severity (`High`/`Medium`/`Low`), and proposed resolution (existing mechanism by path, new/revised decision, or product question); Operational Excellence and Data Migration also propose Release Plan rows. Keep only the returned lists.
3. **Decide and record:** You own every answer. Resolve each `High`/`Medium` risk via an existing mechanism by path, a new/updated decision (constraints in `**Summary:**`), or a product question (latency target, volume, limit, cost ceiling)—never narrow an AC. Leave `Low` risks changing no decision to implementers/QA. Record all eight lenses in `## Quality Attributes` and, when Operational Excellence or Data Migration is `yes`, add `## Release Plan` per [output-template.md](references/output-template.md).

Done when every lens has its row, every `High`/`Medium` risk of a `yes` lens has its answer, and every release step those answers imply is a Release Plan row.

### 6. Structure Gate and Cross-Review (automatic, same turn)

After writing and after every edit, run the structure gate (failure blocks review and handoff):

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check architecture \
  <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md \
  <projects>/PROJ-<X>-<theme>/2_PRDs
```

Technical soundness, baseline-override need, and the lens triage and answers (§ 5) remain review judgments: the lenses produce the content, cross-review checks it. Once it passes, run cross-review without asking:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review architecture <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md \
    <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-migration-design.md \
  --ground-truth <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md \
    <projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-*.md docs/ARCHITECTURE.md docs/GUIDELINES.md \
    <projects>/PROJ-<X>-<theme>/1d_prototypes/implementation-handoff.md \
    <design-language file read as input, local or shared> \
    <sibling PROJ files read as input> \
    <system docs pages read in Step 1> \
<!-- only:claude,codex -->
  --author-provider <current-writer> --persist --round 1
<!-- /only -->
<!-- only:antigravity -->
  --author-provider antigravity --author-model "<session-model>" --persist --round 1
<!-- /only -->
```

In external mode, replace the `2_PRDs/` glob as [Policies § External Handoff Inputs](#external-handoff-inputs-conditional) says.

- Drop nonexistent paths (missing files fail the call), never drop a PRD. If the context cap rejects the call, tell the user which non-PRD inputs you left out.
- `--persist` is mandatory (Checkpoint 1 reads the persisted round and ledger).
- Reconcile and re-review through round 3 while findings remain, keeping revised `**Summary:**` lines in sync and re-running the structure gate after edits. Further rounds only on user request.

### 7. Handoff

Summarize decisions, cross-review results, and open questions for the user's level (§ 0), then stop (Checkpoint 1 approves architecture and wave plans together).

- **When ready:**
  1. Commit in `<projects>`: `docs(PROJ-<X>): Add architecture for <theme>`
  2. Say once:
     > "Architecture is ready at `<projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md`. Cross-review: <clean | N findings reconciled>. Start **beerfac_plan-implementation** in a new session using the prompt below; you approve architecture and plans together at Checkpoint 1."
  3. Give a copyable start prompt for **`beerfac_plan-implementation`** (Step 4) in a new session naming workspace, PROJ, architecture path, PRD directory, touched repositories, and approach (in-place or decoupled)—plus a note if stale Step 4–8 artifacts exist.
- **When blocked:** On Critical/High findings after round 3, review failure (exit `1` is not a round), or an open product decision, hand off the blocker to its owning skill instead of claiming readiness.

## Policies

### External Handoff Inputs (conditional)

When the PROJ contains `external-handoff.json`, read [the receiving input contract](../beerfac_2e_handoff-refinement/references/input-contract.md). Its resolved product baseline, approved responses, and engineering requirements replace local `2_PRDs/` while retaining structure gates; a malformed marker blocks instead of falling back to local PRDs.

In external mode, replace local PRD globs in cross-review with the manifest and all referenced scoped baseline, response, and engineering inputs per `beerfac_cross-review`'s external-ground-truth rules—never run an absent `2_PRDs/` glob. Keep received files and source AC text unchanged (including verbatim source language), returning product changes to `beerfac_handoff-refinement`. Cover standalone engineering stories in `Engineering Stories Covered` and target their decisions/flows with `Affects: ENG-US-<N>` where appropriate (technical scope with its own authority, not product PRDs).

Check each implementation repo's accepted baseline before designing scope. In shared architecture, name repo owners, versioned interfaces, cross-repo dependencies, compatible revisions, and required integration evidence. Derive repo architecture from that shared revision; one repo's readiness does not clear another's blockers. A coordination-only repo needs no application intake. Hand off only applicable unblocked scope in a new user-started session.

### Artifact Language

From `beerfac_write-prd` (Step 2) onward, write all newly authored artifacts in English (PRDs, plans, decisions, handoffs, findings, worker reports, QA summaries, docs, PR descriptions). Converse in the user's language; preserve identifiers, paths, verbatim source evidence, and required UI/localization language. Concepts/discovery inputs may use another language; derive English artifacts from them. Before CP1 approval, return non-English canonical PRD ACs to `beerfac_write-prd` for an approved English revision before downstream verbatim copying. On resume after CP1 is sealed, preserve approved PRD/plan ACs verbatim; a newer language policy alone must not reopen approval. New records remain English; change sealed canonical ACs only via explicit user-authorized revision and owning review (never silently translate). External received ACs are quoted evidence: preserve their source language even before CP1; local-authoring rules do not authorize translating or rewriting an immutable package.

### Session Boundary

Finish checks, cross-review, and user review in this session, then stop—never start another producing skill here (`/compact` is not a new session). End with a copyable start prompt naming the next skill, PROJ, input paths, and blockers (or, when blocked, the owning skill and issue instead of claiming readiness). Exception: the System Fit stop report (Workflow § 2.5) ends with no start prompt. Write no separate session-context file.
