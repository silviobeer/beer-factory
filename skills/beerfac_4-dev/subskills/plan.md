# Plan the approved scope

Read the current PRDs, architecture decisions, migration design and UI handoff where present. Trace calls, tests and ownership in each repository. Never invent missing product decisions. Return an invalid requirement to its owner for review.

1. Extract each story and all positive and negative acceptance criteria verbatim. Keep canonical identifiers such as `PROJ-902-PRD-1-US-1-AC-1`. Resolve prerequisites before dependents and order shared resources explicitly.
2. Write `3-4_plan/dev.json` with `repos` (unique id, absolute checkout path, base and exact credential-free origin URL for hosted delivery), `waves` and the agreed delivery mode (`local` by default, `github` or `gitlab` when authorized). Each wave has an id, earlier wave IDs in `dependsOn`, resource `locks` and `stories`. Each story has an id, repo id, owned relative files and criteria. Each criterion specifies id, verification type, command, relative cwd, required environment names, selected tests and timeout in seconds. Never persist secret values.
3. Choose unit, integration, native, browser-mocked or browser-live evidence appropriate to each claim. Real persistence and authorization need real services. Include repository-required commands. For the existing context compiler or configured wave gate, also produce the corresponding wave Markdown and configuration following [wave planning details](../references/planning.md).
4. Validate coverage, dependencies, file ownership, environmental prerequisites, side effects and selected tests. Have a separate reviewer compare the entire plan to the approved inputs. Resolve objections and repeat validation and review after changes. Missing evidence, invalid plans or unresolved blockers stop execution.

For configured Markdown waves, check the installed roles before setup.

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory render context check <X> <theme> --roles-dir @SKILLS_HOME@/beerfac_4-dev/manifests/roles
```
