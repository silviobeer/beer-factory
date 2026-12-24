# Plan the approved scope

Read the current PRDs, architecture decisions, migration design and UI handoff where present. Trace calls, tests and ownership in each repository. Never invent missing product decisions. Return an invalid requirement to its owner for review.

1. Extract each story and all positive and negative acceptance criteria verbatim. Keep canonical identifiers such as `PROJ-902-PRD-1-US-1-AC-1`. Resolve prerequisites before dependents and order shared resources explicitly.
2. Write `3-4_plan/dev.json` using the fields below. Keep delivery local unless the user authorized a specific host. Never persist secret values.
3. Select evidence appropriate to each claim. Include repository-required commands. Use dev.json as the only authored plan. For configured gates, number waves from 1 by array position. Set each AC task to the story ID, match the command and list owned test files. Cite architecture code release rows in the owning story as `releaseSteps: ["R1"]`. No Markdown wave file is required. Only the legacy context compiler needs a Markdown projection. See [wave planning details](../references/planning.md).
4. Run `factory dev check <path-to-dev.json>` to validate structure. Separately check each reviewed criterion occurs exactly once. Review prerequisites, side effects, file ownership and test selection. The supervisor requires independent plan review against the approved inputs before setup. Repeat validation and review after changes.

## Risk and final checks

Set `risk` to `small` for up to three local, settled stories in one repository, `critical` for migration, authorization, irreversible operations or new trust boundaries, otherwise `standard`. A clean diff can only retain a small classification. Use `docsRisk: "routine"` only for cosmetic README edits without contract or operational impact. The independent plan reviewer must reject understated risk or missing checks.

Every repo needs `checks` with build, typecheck, lint and regression. Each entry has a repository-root Bash `command`. Use a concrete `reason` instead only for inapplicable build, typecheck or lint. Always run a relevant regression suite. Inspect tooling, CI and mandatory project commands. Reject placeholders, no-op tests and unjustified exclusions. Share identical commands where applicable. Use focused wave tests, with the full required suite at completion. For critical risks require live boundary evidence and specialist review of the relevant failure modes.

## Required plan fields

| Object | Fields and constraints |
|---|---|
| Plan | Nonempty `repos` and `waves` arrays. `delivery` defaults to `local`. Hosted plans specify `github` or `gitlab`. |
| Repository | Unique `id`, absolute checkout `path`, `base` ref and, for hosted delivery, exact credential-free `origin` URL. Assign at least one story to each repository. |
| Wave | Unique `id`, `dependsOn` array of earlier wave IDs, `locks` array of resource names and nonempty `stories`. Use empty arrays for no dependencies or locks. |
| Story | Full `id`, `repo` ID, nonempty `files` array of owned relative paths and nonempty `criteria`. Reuse a file only in a wave depending on the previous owner. |
| Criterion | Full `id`, `type`, `command`, relative `cwd` (or `.`), `env` array of variable names (possibly empty), nonempty `tests` array and positive integer `timeout` in seconds. |

Use `unit`, `integration`, `native`, `browser-mocked` or `browser-live` for `type`. Optional browser `proof` accepts `journey` in either browser mode. For `persistence` or `authorization`, require `browser-live` and real services.

## Markdown waves

For configured Markdown waves, check the installed roles before setup.

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory render context check <X> <theme> --roles-dir @SKILLS_HOME@/beerfac_4-dev/manifests/roles
```
