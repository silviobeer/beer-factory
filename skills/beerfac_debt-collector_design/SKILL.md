---
name: beerfac_debt-collector_design
description: "Audit existing UI components and design systems for design debt. Find duplicated UI patterns and propose missing reusable components. Check composition, reuse, variant APIs, tokens, typography, contrast, readability, responsive behavior and accessibility across real screens. Produce an offline component map and ranked refactors. Execute approved small changes or promote larger work."
---

# Review UI component design

Use this outside the feature pipeline to answer how well existing components are built and where a change would be fragile. Deliver a local offline `component-map.html` comparing current and proposed structures. Never create a PROJ or edit project state. Write reports in English. Redact all inputs before saving or embedding them. Keep reports local unless sharing is authorized.

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Resolve `<projects>` with `factory projects` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repository). Use a fresh `<projects>/_debt-collector-design/DDEBT-YYYYMMDD-HHMM-<scope-slug>/` per discovery. Commit only the run files via `git -C <projects>`, separately from code.

## Choose a mode

| Request | Outcome |
|---|---|
| Discover (default) | Read-only UI audit and a new local report |
| Execute Opportunity <N> from <run-folder> | Approved small refactor in an isolated worktree |
| Promote Opportunity <N> from <run-folder> | Read-only handoff for larger structural work |

## Discover

1. **Set scope.** Leave the target repository unchanged. Honor requested bounds or inventory all UI packages and applications. Record revision, sampling, coverage and exclusions. Without UI code, explain the gap and deliver an empty map.
2. **Identify conventions.** Read repository instructions, current product docs and configured system docs (`factory config FACTORY_DOCS_DIR`). Check the registry, design guidelines, stories, tests and active projects for supported platforms, themes and intentional exceptions.
3. **Inspect components.** Follow the [component review](references/review.md). Look for repeated UI fragments even when they have no component name. Propose a new component when sharing a stable responsibility would reduce maintenance and existing components do not cover it. Handle narrow checks locally. For independent questions, launch read-only subagents in parallel using the [role and evidence guide](references/subagents.md). Split composition, styling, readability and interaction only where each adds coverage.
4. **Verify findings.** Wait for scouts, verify evidence yourself and reconcile duplicate or conflicting findings. Route unrelated work using the table below. Preserve healthy examples and intentional variation. Avoid duplicating active work.
5. **Rank improvements.** Select up to five supported structural changes using the [report and map contract](references/map.md). Recommend no change when evidence is weak.
6. **Check the report.** Run `factory render debt-design <run-folder>`. Have a fresh read-only subagent independent of the scouts challenge proposed boundaries against real callers and compare the HTML with the sources. If delegation is unavailable during Discover, perform separate local passes and disclose this.
7. **Deliver results.** Correct sources, rerender and verify before committing. Stop on incomplete or unsafe output. Link the HTML and give up to three recommendations with evidence, limitations and exact eligible requests. Wait for selection.

| Finding | Handoff |
|---|---|
| Confirmed defect, including unreadable text | `beerfac_bugfixing` |
| New design or UX decision | `beerfac_concept` |
| General architecture | `beerfac_debt-collector_code` |
| Missing test coverage | `beerfac_debt-collector_tests` |
| Security concern | `beerfac_debt-collector_security` |

## Execute

Resolve the exact run and ID. Ask if ambiguous. Recheck evidence against the [selection gates](references/promote.md).

- **Require** small effort, low risk, easy rollback, bounded files in one repository and automated coverage.
- **Exclude** shared contract changes, global theme changes, new dependencies and changes to data, security or billing.
- **Stop** on active worktree or project overlap, unavailable review or unverifiable parity.

1. **Capture baseline.** Create a branch in an isolated worktree. Require green repository checks and reproducible visual and interaction checks for affected consumers.
2. **Request approval.** Write `packages.md` with file and worker ownership using the report template. Rerender and verify after each report update. **Wait for explicit package approval before code edits.**
3. **Implement approved changes.** Keep a small single package local. Assign independent packages to subagents under the [worker rules](references/subagents.md). Inspect each diff yourself.
4. **Check parity.** Use identical fixtures, states, viewports, themes and fonts. Repeat the readability checks, including measured contrast, text enlargement and reflow. Compare focus, keyboard behavior, accessible names and events.
5. **Review changes.** Require a fresh independent read-only reviewer subagent for every package and rerun the full baseline. Never relax assertions or accept changed snapshots to pass. Repair and reverify or revert your package if parity fails. Keep one commit per approved package.
6. **Record results.** Complete `execution-report.md`, regenerate the HTML and commit the verified run records. Return the branch and evidence. Open a PR or MR only on explicit request. Never merge.

## Promote

Keep selection and handoff with the lead. For cross-package uncertainty, use a read-only scout to verify affected callers before proceeding. For larger structural work apply the [selection and handoff protocol](references/promote.md). Return a filled prompt for a new user-started session. Leave the run unchanged.
