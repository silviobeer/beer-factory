## Project Context

Spawn one read-only search subagent with this question list and keep only its ≤300-token answer in this context:

- which personas and roles (`docs/PRODUCT.md`, `docs/GLOSSARY.md` if present) the seed concerns;
- existing behavior that already covers part of the need, with file references;
- the project's fronts and contract, tenancy and security rules (`docs/ARCHITECTURE.md`, `docs/GUIDELINES.md`, the security guidelines);
- the current state of the systems the seed touches from the system docs, when `bash @SKILLS_HOME@/beerfac_factory/scripts/factory config FACTORY_DOCS_DIR` prints a folder;
- current routes/screens, components and registry (`docs/components.md`), API/schema entry points, deployment constraints (runtime, storage, env vars, cron, serverless limits);
- PROJs that touch the same area (`<projects>/PROJ-*/1_concept/*-concept.md` titles + Scope sections only) and recent commits touching the area.

<!-- only:claude -->
Use the `Explore` agent type.
<!-- /only -->
<!-- only:codex -->
Use `spawn_agent` with `agent_type: "explorer"`.
<!-- /only -->
<!-- only:antigravity -->
Use the built-in `research` subagent via `invoke_subagent`.
<!-- /only -->

The concept session itself reads only `docs/PRODUCT.md`, the seed of a `planned` PROJ (`0_context/seed.md`), and the stakeholder brief if one exists. Never read `docs/TECHNICAL.md`, `docs/PROJECT.md` or `docs/architecture/*` whole.

**Discovery track.** Write the project-context answer to `0_context/existing-state.md` for later skills once the PROJ folder exists (step 4). When the work extends an existing product and no codebase is there to scan, capture its as-is state instead or in addition (greenfield skips this): ask what exists and record only what the user confirms or a reference clearly shows (you may fetch provided URLs and read screenshots). Write it to `<projects>/PROJ-<X>-<theme>/0_context/existing-state.md`, with references in `0_context/references/`, in these sections: `## Existing Product / Surfaces` (URLs, screenshots), `## Design System / Brand` (Figma/Storybook/styleguide, colors, fonts, components to reuse), `## Domain Vocabulary` (term, meaning, do-not-rename spelling), `## Existing Constraints And Invariants`, `## Open Questions About The Existing State`. Name it in the concept's `Project Context` as the as-is source; wireframing, prototyping and the handoff package read it.
