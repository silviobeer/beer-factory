---
name: beerfac_debt-collector_code
description: "Find architecture drift and prioritize behavior-preserving refactors. Execute approved small changes or promote larger work."
---

# Assess production code debt

Find structural problems that slow delivery and rank up to five evidence-backed refactors. Work outside the feature pipeline. **No mode creates a PROJ or edits project state.**

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Run `factory projects` to resolve `<projects>` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repository). Keep reports under `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/`. Commit only the run files via `git -C <projects>` separately from code. Write artifacts in English.

## Choose one mode

| Request | Action |
|---|---|
| Survey architecture drift, complex flows or duplicated abstractions | **Discover** by default. Read the repository and write a new report. |
| `Execute Opportunity <N> from <run-folder>` | **Execute** only a small, reversible, low-risk pure refactor after explicit package approval. |
| `Promote Opportunity <N> from <run-folder>` | **Promote** larger behavior-preserving work with a read-only handoff to `beerfac_tech-concept`. |

For Execute or Promote, resolve the exact run and selected IDs first. Ask if ambiguous. Compare the cited evidence with current code. Stop if it no longer supports the classification. Never assume the top seed matches the user's selection.

- Route a specific defect to `beerfac_bugfixing`. Send changes to UX, product behavior or public contracts to `beerfac_concept` unless the user isolates a behavior-preserving slice.
- Record incidental test or security issues only in their report hand-off sections for `beerfac_debt-collector_tests` or `beerfac_debt-collector_security`.
- Keep curated docs, deployment settings and existing checkouts unchanged. Record ADRs only as proposals. Cite paths and line numbers, redact secrets and apply these rules to every scout.

## Discover

1. **Frame the scan.** Default to a deep whole-repository scan, moderate risk appetite and medium to large opportunities. Ask only about constraints that would materially change the ranking. Read `AGENTS.md`, `README.md`, available product, architecture, decision, review and guideline docs, and system docs from `factory config FACTORY_DOCS_DIR` when configured. Inspect manifests, schemas, routes and existing projects. Exclude work already covered by active projects or known debt unless new evidence changes its priority.
2. **Start a fresh run.** Avoid overwriting prior evidence. Open `debt-collector-report.md` with a Run Frame covering scope, assumptions, evidence sources, protected behavior and exclusions. Require migration and rollback plans for proposals affecting data, APIs, authentication, billing or deployment.
3. **Gather and challenge evidence.** Follow [discovery phases 2–4](references/discovery.md) and the [scout briefs and model tiers](references/scouts.md). Run four read-only discovery roles, verify claims locally and consolidate overlaps. Give surviving candidates to two independent evaluation roles to challenge impact, safety and reversibility. Record dissent and missing coverage. If delegation is unavailable, perform the passes locally and disclose the limitation.
4. **Rank and verify.** Apply the [scoring rubric and five templates](references/artifacts.md). Check that the report, `pipeline-input.md`, `adr-candidates.md`, `fitness-functions.md` and `evidence-index.md` agree on IDs, evidence and next actions. With no supported opportunity, record why and recommend no action. Never invent candidates to meet a quota.
5. **Commit and report.** Commit the run folder. Give its path, up to three recommendations with routes, limitations and relevant sibling handoffs. Include an exact Execute or Promote request where eligible. Stop for the user's choice.

## Execute

Follow the [eligibility, worker and review protocol](references/execute.md) in order.

1. Verify a bounded disjoint file set in one repository with automated checks. Exclude changes to databases, public APIs, auth, tenancy, security, billing, architecture baselines or runtime dependencies. Stop on active worktree overlap or failed eligibility.
2. Create a new branch in an isolated worktree. Require a green baseline. Record file ownership, worker tiers, reviewer and verification commands in the original run's `packages.md`. **Wait for explicit approval before edits.**
3. Run one commit per package. Independently inspect the diff and rerun checks. Require a different-model read-only reviewer for standard or strong packages and any deletion or merger of production paths. Stop if required review is unavailable. Repair and reverify or revert the package on failure.
4. Repeat the full suite against baseline. Commit `packages.md` and `execution-report.md` in the run folder. Report the branch, evidence and remaining issues. Only open a PR or MR on explicit request. Never merge.

## Promote

Apply the [selection and behavior gates](references/promote.md). Confirm scope, protected items and exclusions. Stop for unresolved product decisions. Give the filled-in `beerfac_tech-concept` prompt for a new user-started session. Leave allocation and joint concept and PRD review to that skill. Never write artifacts, auto-start another skill or substitute `/compact`.
