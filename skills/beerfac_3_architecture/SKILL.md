---
name: beerfac_architecture
description: "Check approved PRDs against the current system, resolve prerequisites and write a reviewed architecture before development."
---

# Architecture

Produce one `3-4_plan/PROJ-<X>-architecture.md` for the full pipeline. Discovery-only work ends with requirements or an external handoff.

**Projects folder.** `<projects>` is the path `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in this repo only when unconfigured). Artifacts live in `<projects>/PROJ-<X>-<theme>/`. Ask which PROJ to use (existing or new) if unspecified; never guess. Commit artifacts via `git -C <projects> …`, separate from code.

## Rules

- **No code:** State WHAT and WHY, never HOW—no SQL, TypeScript, or API snippets. Only `PROJ-<X>-migration-design.md` may contain DDL.
- **Architecturally significant only:** Record a decision only if it spans multiple PRDs/waves or is load-bearing alone (irreversible live-data migration, security/trust boundary, external integration ownership). Leave component trees, routes, field lists, validation shapes, and folder/test layout to wave plans and implementers. When in doubt, omit it.
- **Fit first:** Assess compatibility with the current architecture before designing (Workflow § 2). Reuse or extend what fits; decouple rather than bend existing code. Name what exists by repository and path; a fresh design for something the system already has is a defect.
- **Stack is inherited:** Each touched repo's `docs/ARCHITECTURE.md` § Stack is authoritative—never restate or reopen it. Cross-repo rules live in system docs. Never edit `docs/` or system docs here; the documentation phase of `beerfac_4-dev` promotes built changes.
- **Explicit baseline overrides:** Any decision changing system docs or a repo's `docs/ARCHITECTURE.md` (new stack layer, closed `open` Stack row, moved boundary, new data ownership, changed invariant, or new service) must carry `**Changes baseline:** docs/ARCHITECTURE.md § <section>` and state in `**Summary:**` what it supersedes.
- **Immutable requirements:** Never edit PRDs or silently narrow ACs. Route product questions and conflicts to the user.
- **Decomposed PROJs:** Treat sibling PROJs as external dependencies/consumers; document only the contract (ownership, dependency direction, shared entities, rollout assumptions), never internals.
- **Reconcile, don't narrate:** Rewrite changed decisions cleanly—no "Correction (post-review)" or "an earlier draft said" notes.
- Delegate read-only investigations with a precise question and evidence format. Verify findings yourself and own every decision and edit. An independent reviewer must check the result.

## Artifact Language

Write every newly authored artifact from Step 2 onward in English; converse in the user's language. Preserve identifiers, paths, verbatim source evidence, and required UI/localization language; concepts and discovery inputs may use another language. Before CP1 approval, return non-English canonical PRD ACs to `beerfac_write-prd` for an approved English revision before downstream verbatim copying. On resume after CP1 is sealed, preserve approved PRD/plan ACs verbatim; a newer language policy alone must not reopen approval—change them only via explicit user-authorized revision and the owning review, never by silent translation.

## Workflow

### 0. User Level

Before loading inputs, ask the user's technical level in one question (skip it when the start prompt already states it) with the options `1 non-technical`, `2 technical`, `3 expert`. The level changes only how you talk to the user (questions, reports, handoff summary), never the architecture document, its sections, or its rigor.

| Level | Talk to the user |
|---|---|
| 1 non-technical | Product terms, no jargon. Settle technical choices the code and docs answer yourself and only report them. Ask only what needs a product decision, as consequences with options and your recommendation ("If the import fails halfway, users re-upload the file. Acceptable?"). The handoff summary says what changes for users, the risks, and what you need from them. |
| 2 technical | Technical terms are fine; explain non-obvious concepts in one clause. Questions name the options with their trade-offs and your recommendation. |
| 3 expert | Terse: decision IDs, paths, alternatives considered. Questions state the options and your pick in one or two lines. No explanations of standard concepts. |

### 1. Load Inputs and Validate PRDs

Read inputs in order so every requirement is evaluated against the current system:

1. **System docs:** Read `bash @SKILLS_HOME@/beerfac_factory/scripts/factory config FACTORY_DOCS_DIR`: `AGENTS.md` and referenced pages, `ARCHITECTURE.md` (repo map, cross-repo contracts, system invariants such as tenancy or sync where applicable), `GUIDELINES.md`, `GLOSSARY.md`, and relevant ADRs/detail pages. If unconfigured, fall back to this repo's `docs/` and note fit is limited to this repo.
2. **Prior-step specs:** List `<projects>/PROJ-<X>-<theme>/` and read Steps 0–2 outputs:
   - `0_context/`: seed and supplied briefs
   - `<projects>/_clarification/`: stakeholder brief named as the concept's source
   - `1_concept/PROJ-<X>-concept.md` (including its Concept Sync Log). For technical work, verify protected behavior, dependencies and joint approval. If a promoted project lacks a concept, stop and hand off its existing ID and evidence to `beerfac_tech-concept`.
   - `1b_visual-companion/`: `layout-decision.md` and chosen layout
   - `1c_design/design-language.md` (or another PROJ's canonical shared design language)
   - `1d_prototypes/`: `implementation-handoff.md`, `iteration-log.md`, sitemap; delegate them to one subagent that resolves screens via handoff source/preview references (HTML fallback; component imports show UI reuse, not business logic) and returns per screen: the PRD stories it serves, reused components, new component candidates, and the data it shows or changes
   - `2_PRDs/`: **all** PRDs, `*-review-decisions.md`, and `review-changelog.md`
3. **Touched repo baselines & blocking siblings:** Each touched repo's `docs/ARCHITECTURE.md` (§ Stack, load-bearing architecture) and `docs/GUIDELINES.md`, plus approved concept/PRD/architecture of blocking sibling PROJs as dependency context only.

PRDs are authoritative (shared entities, auth, data flows, backend needs); earlier specs supply intent, boundaries, and assumed UI. On conflict, PRDs win and the contradiction becomes an open user question. Before System Fit, report in one line which prior steps had specs and which had none.

**Never read:** Skip `PROJ-<X>-direction-log.md`, `2b_handoff/` (generated copy), `1d_prototypes/_dropped/`, and all Step 4–8 artifacts (wave plans, `wave-gate-config.json`, `5_progress/`, `6_qa/`, `7_documentation/`, `8_delivery/`, `context/`, `decisions.md`, `ground-file.md`)—drop them if loaded. Step 3's prior outputs (`PROJ-<X>-architecture.md`, `PROJ-<X>-migration-design.md`, review findings) are under revision, not context. Note stale downstream artifacts in the handoff.

Validate the PRD inputs before processing:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check prds <projects>/PROJ-<X>-<theme>/2_PRDs
```

A non-zero exit blocks architecture work; return malformed PRDs to `beerfac_write-prd`.

### 2. Resolve dependencies

Read [system fit](references/system-fit.md) to classify each requirement and fix the repository set. Stop for missing baselines or conflicts. Return changes to product behavior, including changes hidden in technical work, to `beerfac_concept`.

Identify enabling debt by story, code evidence, affected contract and verification method. Include narrowly necessary, behavior-preserving fixes in scope only with explicit approval. Separate unrelated improvements. For work that must ship first, confirm the split and reuse or allocate a prerequisite via `factory projects next` and `factory state init <N> <slug> planned`. Write the required contract, evidence, parent ID and acceptance test in its `0_context/seed.md`. Use `factory state set <X> <theme> .depends_on '<JSON array of PROJ-N IDs>'`, preserving existing dependencies and rejecting cycles.

Stop on any unresolved prerequisite. Give a new-session prompt for `beerfac_tech-concept` with the exact prerequisite ID and seed, or `beerfac_concept` for product decisions. Resume only after checking shipped status and the actual contract in code.

### 3. Choose dependencies

Use the library scan in [system fit](references/system-fit.md) before introducing a dependency. Confirm new deployables with the user.

### 4. Draft decisions

Use the [output template](references/output-template.md) and the module-design checks in [system fit](references/system-fit.md). Apply [design guidelines](references/design-guidelines.md) to new boundaries. Include prerequisites and their proof, or `None.`. Record later blockers as `- Blocking: <owner and decision>` and halt. Put worker obligations in decision or flow summaries.

### 5. Quality Lenses

Review the draft through all eight lenses before the structure gate—findings may add or revise decisions.

| Lens (questions) | Applies when the PROJ… |
|---|---|
| [Security](references/lens-security.md) | adds/changes entry point, role/permission, personal/tenant data, upload, secret, or external integration |
| [Scalability](references/lens-scalability.md) | handles data/traffic growing with tenants/users/time, bulk work, fan-out, jobs, or queues |
| [Performance](references/lens-performance.md) | adds/changes a user-waiting path: list, search, report, sync, app start, heavy query, or payload |
| [Reliability](references/lens-reliability.md) | calls an external system, writes to multiple systems, consumes messages, retries, or syncs |
| [Observability](references/lens-observability.md) | adds a flow, job, consumer, integration, service, or a failure no user would report |
| [Operational Excellence](references/lens-operational-excellence.md) | ships multiple repos, or adds a deployable, config, feature flag, or manual step |
| [Data Migration](references/lens-data-migration.md) | changes existing data: live schema, backfill, moved, or reformatted data |
| [Cost](references/lens-cost.md) | adds a resource, usage-priced call (third party, messaging, model API), or growing storage |

1. **Triage:** Mark each lens `yes`/`no` (one-line reason for `no`) and report triage in one line.
2. **Run `yes` lenses in parallel:** Launch one read-only subagent per `yes` lens with its lens file, PRDs, System Fit findings/paths, draft decisions/flows, and named system docs. Each returns per risk: one-sentence risk, evidence (doc/path), severity (`High`/`Medium`/`Low`), and proposed resolution (existing mechanism by path, new/revised decision, or product question); Operational Excellence and Data Migration also propose Release Plan rows. Keep only the returned lists.
3. **Decide and record:** You own every answer. Resolve each `High`/`Medium` risk via an existing mechanism by path, a new/updated decision (constraints in `**Summary:**`), or a product question (latency target, volume, limit, cost ceiling)—never narrow an AC. Leave `Low` risks changing no decision to implementers/QA. Record all eight lenses in `## Quality Attributes` and, when Operational Excellence or Data Migration is `yes`, add `## Release Plan` per [output-template.md](references/output-template.md).

Done when every lens has its row, every `High`/`Medium` risk of a `yes` lens has its answer, and every release step those answers imply is a Release Plan row.

### 6. Validate and review

Follow [architecture review](references/architecture-review.md) after writing and every revision. Require a passing structural check and persisted independent review. Stop on a failed review, open product decision or remaining Critical/High finding after reconciliation. Report the owner and required correction.

### 7. Hand off

Commit the reviewed architecture separately in the projects folder. Summarize approach, risks and review results at the user's level. Approval of reviewed inputs comes before planning. The resulting plan needs its own validation and independent review.

Stop here. Substitute the exact project identifier and paths in this copyable prompt for a new user-started session. Never auto-start development or use `/compact` for the handoff.

> Use beerfac_4-dev PROJ-<X>-<theme> in <workspace>. Read <architecture path> and <PRD directory>. Touched repositories are <list>. The approach is <approach>. Check <stale artifacts or none> and confirm reviewed inputs before planning.
