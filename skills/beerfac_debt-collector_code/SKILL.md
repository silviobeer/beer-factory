---
name: beerfac_debt-collector_code
description: "Find unnecessary complexity in data structures, module boundaries and function contracts. Compare current and proposed architecture in an offline HTML report. Rank refactors, execute approved small changes or promote larger work."
---

# Assess production code debt

Explain which data structures, interfaces, ownership boundaries and duplicated business rules force coordinated edits. Flag every verified refactoring need in the reviewed scope, including small local fixes. Develop up to five prioritized proposals. Work outside the feature pipeline. **No mode creates a PROJ or edits project state.**

**Primary report.** Open `architecture.html` for the complete offline review. Retain Markdown and JSON as sources for follow-up work. Redact every source before rendering. Keep the report local unless the user authorizes sharing.

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Run `factory projects` to resolve `<projects>` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repository). Keep reports under `<projects>/_debt-collector-code/CDEBT-YYYYMMDD-HHMM-<scope-slug>/`. Commit only the run files via `git -C <projects>` separately from code. Write artifacts in English.

## Choose one mode

| Request | Action |
|---|---|
| Map architecture, inspect data structures, function contracts and module interfaces, survey drift, trace complex flows or find duplicated abstractions | **Discover** by default. Read the repository and write a new report. |
| `Execute Opportunity <N> from <run-folder>` | **Execute** only a small, reversible, low-risk pure refactor after explicit package approval. |
| `Promote Opportunity <N> from <run-folder>` | **Promote** larger behavior-preserving work with a read-only handoff to `beerfac_tech-concept`. |

For a request naming only a flag (`R<n>`), resolve its linked opportunity. If unranked, assess it in a focused Discover run first. Stop for selection before execution or promotion.

For Execute or Promote, resolve the exact run and selected IDs first. Ask if ambiguous. Compare the cited evidence with current code. Stop if it no longer supports the classification. Never assume the top seed matches the user's selection.

- Route a specific defect to `beerfac_bugfixing`. Send changes to UX, product behavior or public contracts to `beerfac_concept` unless the user isolates a behavior-preserving slice.
- Record incidental test or security issues only in their report hand-off sections for `beerfac_debt-collector_tests` or `beerfac_debt-collector_security`.
- Keep curated docs, deployment settings and existing checkouts unchanged. Record ADRs only as proposals. Cite paths and line numbers, redact secrets and apply these rules to every scout.

## Discover

1. **Frame the scan.** Default to a deep whole-repository scan, all refactoring sizes and moderate risk appetite. Ask only about constraints that would materially change the ranking. Read `AGENTS.md`, `README.md`, available product, architecture, decision, review and guideline docs, and system docs from `factory config FACTORY_DOCS_DIR` when configured. Inspect manifests, schemas, routes and existing projects. Link confirmed findings to existing work. Avoid duplicate proposals unless new evidence changes priority.
2. **Start a fresh run.** Avoid overwriting prior evidence. Open `debt-collector-report.md` with a Run Frame covering scope, assumptions, evidence sources, protected behavior and exclusions. Require migration and rollback plans for proposals affecting data, APIs, authentication, billing or deployment.
3. **Map and challenge the design.** Follow the [discovery sequence](references/discovery.md). Check for matching Sonar evidence first. Continue locally wherever it is unavailable. Never trigger a scan during discovery.
   - Give four read-only scouts their [role briefs and model tiers](references/scouts.md). Trace module dependencies, function contracts and how data is represented, transformed and stored.
   - Verify evidence locally and draft both maps using the [architecture guide](references/architecture.md). Have two independent reviewers challenge coupling, impact and behavior preservation.
   - Batch within concurrency limits. If delegation is unavailable, perform the passes locally and disclose the limitation.
4. **Rank and reconcile.** Apply the [scoring rubric and Markdown templates](references/artifacts.md). Reconcile all refactoring flags before selecting proposals. Record dissent and missing coverage. Finalize `architecture.json` against the report, pipeline input, ADR candidates, fitness functions and evidence index. Keep IDs, evidence and next actions consistent. With no supported opportunity, retain verified flags and show the observed graph in both views. Explain why neither execution nor promotion is recommended.
5. **Render and verify.** Run `factory render debt-code <run-folder>` and have a read-only subagent check `architecture.html` against both maps and every Markdown source. Correct the source and rerender on error. Stop before committing an incomplete run.
6. **Commit and report.** Commit the run folder. Link directly to the HTML, give the total verified flag count and summarize up to three recommendations with routes, limitations and relevant sibling handoffs. Include an exact Execute or Promote request where eligible. Stop for the user's choice.

## Execute

When `architecture.json` exists, rerender and verify `architecture.html` after each package or execution report update, including before approval. Commit the refreshed HTML with the execution records. Keep older Markdown-only runs usable.

Follow the [eligibility, worker and review protocol](references/execute.md) in order.

1. Verify a bounded disjoint file set in one repository with automated checks. Exclude changes to databases, stored or serialized formats, public APIs, auth, tenancy, security, billing, architecture baselines or runtime dependencies. Stop on active worktree overlap or failed eligibility.
2. Create a new branch in an isolated worktree. Require a green baseline. Record file ownership, worker tiers, reviewer and verification commands in the original run's `packages.md`. **Wait for explicit approval before edits.**
3. Run one commit per package. Independently inspect the diff and rerun checks. Require a different-model read-only reviewer for standard or strong packages and any deletion or merger of production paths. Stop if required review is unavailable. Repair and reverify or revert the package on failure.
4. Repeat the full suite against baseline. Commit `packages.md` and `execution-report.md` in the run folder. Report the branch, evidence and remaining issues. Only open a PR or MR on explicit request. Never merge.

## Promote

Apply the [selection and behavior gates](references/promote.md). Confirm scope, protected items and exclusions. Stop for unresolved product decisions. Give the filled-in `beerfac_tech-concept` prompt for a new user-started session. Leave allocation and joint concept and PRD review to that skill. Never write artifacts, auto-start another skill or substitute `/compact`.
