---
name: beerfac_status
description: "Report progress, dependencies and blockers across all projects or inspect one project’s recorded development and delivery results. Read only."
---

# Inspect project status

Report the local snapshot in the user's language. Keep identifiers and recorded reasons verbatim. Never pull, initialize, repair, start a supervisor, clear a lease, refresh CI or change a file. Use `beerfac_guide` for task selection.

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Run `factory projects` to locate `<projects>` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo).

## 1. Identify the projects

Run `factory projects list --json`. Preserve warnings from stderr. If the command fails, report the error and stop. An empty list means no projects were found at that path.

Combine `proj` and `theme` as `PROJ-<X>-<theme>`. Preserve leading zeros. Resolve a bare number only when exactly one folder has that numeric ID. If a requested project is missing or ambiguous, show the available matches or the overview and stop. Duplicate numbers make dependency resolution unreliable even when the theme is known.

## 2. Report the overview or selected row

Without a selection, summarize counts by lifecycle and show every project in list order. For a single selection, show only its row.

| Project | Lifecycle | Run | Depends on | Waits for |
|---|---|---|---|---|
| Full folder name | `lifecycle` | `phase:status` | `depends_on` | `waits_for` |

- Mark inferred lifecycles with `?` when `lifecycle_recorded` is false. For `state: false`, show “missing or invalid state.json” and leave unknown fields blank.
- Flag `dropped_dependencies` and prerequisites missing from the inventory. Distinguish unmet dependencies from a blocked run.
- For each unambiguous blocked run shown, use `factory state get <X> <theme> '.stops[-1] // .stop // empty'`. Give the recorded time and reason. Say when either is missing.

Stop here for an overview, missing state, duplicate number or dropped project.

## 3. Inspect one project

Run `factory dev status PROJ-<X>-<theme>` with the exact folder name. On error, keep the inventory facts, quote the error and stop. An incompatible active legacy run must finish on its original version in its original checkout.

1. Report the state file, pending action, wave as returned, repair count and last failure when present. A lease can be stale. Never infer activity, ownership or a passed check from a lease or telemetry.
2. For each delivery give the repository ID, mode, head, report path, offline change map, URL, recorded CI and readiness when available. Local delivery carries no hosted CI verdict.
3. At checkpoint, confirm the in-repo track and reviewed architecture before suggesting development. Refer discovery-only or earlier work to `beerfac_guide`. For interrupted development, name the blocker and give `beerfac_4-dev PROJ-<X>-<theme>` for a new user-started session once resolved. Cleanup waits for human merge. For completed work, report the result and stop.
