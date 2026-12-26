---
name: beerfac_architecture
description: "Check approved PRDs against the current system, resolve prerequisites and write a reviewed architecture before development."
---

# Architecture

Run `beerfac_architecture PROJ-<X>-<theme>` after requirements validation. Deliver one independently reviewed `3-4_plan/PROJ-<X>-architecture.md` for Step 4. Discovery ends at requirements or external handoff. Compact projects already include architecture and go directly from joint approval to Step 4.

**Projects folder.** `<projects>` is the path `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in this repo only when unconfigured). Artifacts live in `<projects>/PROJ-<X>-<theme>/`. Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Resolve an existing project with `factory projects list --check`. Ask if ambiguous. Commit artifacts via `git -C <projects> …`, separate from code.

## Rules

- **No code:** State WHAT and WHY, never HOW—no SQL, TypeScript, or API snippets. Only `PROJ-<X>-migration-design.md` may contain DDL.
- **Architecturally significant only:** Record a decision only if it spans multiple PRDs/waves or is load-bearing alone (irreversible live-data migration, security/trust boundary, external integration ownership). Leave component trees, routes, field lists, validation shapes, and folder/test layout to wave plans and implementers. When in doubt, omit it.
- **Fit first:** Assess compatibility with the current architecture before designing (Workflow § 2). Reuse or extend what fits; decouple rather than bend existing code. Name what exists by repository and path; a fresh design for something the system already has is a defect.
- **Stack is inherited:** Each touched repo's `docs/ARCHITECTURE.md` § Stack is authoritative—never restate or reopen it. Cross-repo rules live in system docs. Never edit `docs/` or system docs here; the documentation phase of `beerfac_4-dev` promotes built changes.
- **Explicit baseline overrides:** Any decision changing system docs or a repo's `docs/ARCHITECTURE.md` (new stack layer, closed `open` Stack row, moved boundary, new data ownership, changed invariant, or new service) must carry `**Changes baseline:** docs/ARCHITECTURE.md § <section>` and state in `**Summary:**` what it supersedes.
- **Immutable requirements:** Never edit PRDs or silently narrow ACs. Route product questions and conflicts to the user.
- **Decomposed PROJs:** Treat sibling PROJs as external dependencies/consumers; document only the contract (ownership, dependency direction, shared entities, rollout assumptions), never internals.
- **Reconcile, don't narrate:** Rewrite changed decisions cleanly—no "Correction (post-review)" or "an earlier draft said" notes.
- Delegate read-only searches and lenses in parallel as slots permit. Supply a question, allowed paths and required evidence. Verify decisive findings and complete missing searches locally. Keep decisions and edits in the main session. Independent architecture review remains mandatory.

## Artifact Language

Write every newly authored artifact from Step 2 onward in English; converse in the user's language. Preserve identifiers, paths, verbatim source evidence, and required UI/localization language; concepts and discovery inputs may use another language. Before CP1 approval, return non-English canonical PRD ACs to `beerfac_write-prd` (technical projects to `beerfac_tech-concept`) for an approved English revision before downstream verbatim copying. On resume after CP1 is sealed, preserve approved PRD/plan ACs verbatim; a newer language policy alone must not reopen approval—change them only via explicit user-authorized revision and the owning review, never by silent translation.

## Workflow

### 0. User Level

Before loading inputs, ask the user's technical level in one question (skip it when the start prompt already states it) with the options `1 non-technical`, `2 technical`, `3 expert`. The level changes only how you talk to the user (questions, reports, handoff summary), never the architecture document, its sections, or its rigor.

| Level | Talk to the user |
|---|---|
| 1 non-technical | Product terms, no jargon. Settle technical choices the code and docs answer yourself and only report them. Ask only what needs a product decision, as consequences with options and your recommendation ("If the import fails halfway, users re-upload the file. Acceptable?"). The handoff summary says what changes for users, the risks, and what you need from them. |
| 2 technical | Technical terms are fine; explain non-obvious concepts in one clause. Questions name the options with their trade-offs and your recommendation. |
| 3 expert | Terse: decision IDs, paths, alternatives considered. Questions state the options and your pick in one or two lines. No explanations of standard concepts. |

### 1. Load Inputs and Validate PRDs

Check `factory state get <X> <theme> '{phase,status,depends_on}'`. On resume, identify the last blocker and verify its resolution. Treat existing architecture and migration files as drafts under revision. Require explicit authorization to revise sealed inputs. Never reset approval or overwrite downstream work.

For technical work, require joint concept and PRD approval. Return missing concepts, incomplete approvals or requirements corrections to `beerfac_tech-concept` with the existing ID and evidence.

1. Read the [input checklist](references/inputs.md) for system docs, prior artifacts, UI evidence and repository baselines. Exclude generated packages, dropped options and development outputs.
2. Run `factory check concept <concept-file> --profile proj --json`. Require `meta.status` to be `approved` and confirm the delivery track. Route missing or incomplete product concepts to `beerfac_concept`.
3. Run `factory check prds <projects>/PROJ-<X>-<theme>/2_PRDs`. Require complete PRDs within approved scope. Accept a deferred combined review for settled in-repo work. Return malformed or out-of-scope product requirements to `beerfac_write-prd`.

Stop on failed checks or missing approval. State the blocker, evidence and owner. A passing format check alone cannot establish approval.

### 2. Assess system fit and project prerequisites

Read [system fit](references/system-fit.md) to classify each requirement and fix the repository set. Stop for missing baselines or conflicts. Return changes to product behavior, including changes hidden in technical work, to `beerfac_concept`.

Identify enabling debt by story, code evidence, affected contract and verification method. Include narrowly necessary, behavior-preserving fixes in scope only with explicit approval. Separate unrelated improvements. For work that must ship first, confirm the split and reuse a matching prerequisite. For a new one take the number from `factory projects next`, create the empty `<projects>/PROJ-<N>-<slug>/` and immediately run `factory state init <N> <slug> planned`. Stop on collision or failure. Write the required contract, evidence, parent ID and acceptance test in its `0_context/seed.md`. Use `factory state set <X> <theme> .depends_on '<JSON array of PROJ-N IDs>'`, preserving existing dependencies and rejecting cycles.

Stop on any unresolved prerequisite. Give a new-session prompt for `beerfac_tech-concept` with the exact prerequisite ID and seed, or `beerfac_concept` for product decisions. Resume only after checking shipped status and the actual contract in code.

### 3. Check library choices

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

Commit only the reviewed architecture, applicable migration design and review records in the projects checkout. Summarize approach, risks and review results at the user's level. Approval of reviewed inputs comes before planning. The resulting plan needs its own validation and independent review.

Stop here. Substitute the exact project identifier and paths in this copyable prompt for a new user-started session. Never auto-start development or use `/compact` for the handoff.

> Use beerfac_4-dev PROJ-<X>-<theme> in <workspace>. Read <architecture path> and <PRD directory>. Touched repositories are <list>. The approach is <approach>. Check <stale artifacts or none> and confirm reviewed inputs before planning.
