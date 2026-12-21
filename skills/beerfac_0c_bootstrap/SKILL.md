---
name: beerfac_bootstrap
description: "Scaffold a new repository from approved product vision. Verify build and tests and commit the stack and baseline."
---

# Bootstrap a new repository

Run once after `beerfac_product-vision` (0a) for a new code repository. Leave a working, tested scaffold, a curated baseline in `docs/` and root agent instructions. Record stack choices only in `docs/ARCHITECTURE.md` under `## Stack`. Leave product scope to vision and feature work to later steps.

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`, with `specs/` in the current repo only when none is configured). Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Read planned projects without modifying or committing anything in their folders.

## 1. Verify the target and inputs

1. Run `factory mode` and confirm the working directory is the intended code repository. Never initialize a workspace root with `WORKSPACE.md`, the projects checkout, system docs checkout or factory itself.
2. Inspect existing files, including hidden files. Preserve documentation, configuration and user changes. Stop if scaffolding would overwrite them. A manifest such as `package.json`, `pyproject.toml`, `go.mod` or `Cargo.toml`, or an application source directory, rules out a fresh scaffold. Route existing code to `beerfac_intake` (0b). Skip a completed baseline unless a drift audit was requested.
3. Read the approved `docs/PRODUCT.md` and run `factory projects list --check`. Resolve any inventory errors first. If vision or planned projects are missing, ask for the product in one sentence and hand off to `beerfac_product-vision` before choosing a stack.
4. Collect constraints on languages, platforms, hosting and existing services. In a multi-repo workspace, read the system docs from `factory config FACTORY_DOCS_DIR` for this repository's role and sibling stacks.

## 2. Agree on the stack

Propose a familiar default for each applicable layer with one sentence tying it to the product. Ask only about unresolved choices. Explain any divergence from a sibling repository.

| Layer | Decision |
|---|---|
| Foundation | Language, runtime, one package manager and a framework appropriate to the application |
| UI | Styling and component library when needed. `beerfac_frontend-design` themes the library later. |
| Data and identity | Storage and authentication only where required |
| Verification | Unit runner, UI end-to-end runner when applicable, lint and formatting |
| Hosting | Deployment target and provider |

Mark unused layers explicitly. Defer optional decisions as `open — decide before PROJ-<N>`. Stop if a missing decision prevents a reproducible scaffold. Agree on major versions now and verify resolved versions after installation.

## 3. Scaffold and verify

- Show the exact scaffold and install commands and their working directory. Wait for explicit approval before running them. Obtain approval again for changed commands or additional installs.
- If generation fails, show the error and partial output. Stop before retrying or overwriting files. Never hand-assemble a replacement scaffold.
- Add missing test and lint configuration and at least one runnable smoke test with a real assertion. Add no features, screens or routes beyond the generated scaffold.
- Run the stack's actual build and test commands (for example, `<pm> run build` and `<pm> test`). Show the output and confirm the smoke test ran. Fix toolchain failures and rerun both checks until both exit 0. For UI projects, also start the dev server and verify the default page renders.

## 4. Seed and seal the baseline

1. Use the [stack and baseline templates](references/scaffold.md) for the stack table, curated files, root instructions and multi-repo map. Verify versions against the manifest and lockfile. Record only current facts in English. Keep durable instructions in `AGENTS.md` and `CLAUDE.md` pointer-only.
2. Verify the documented commands and each applicable file. Run `factory check caps --require-baseline`. Fix any breach and repeat. The cap check alone does not verify every file in the template.
3. Review the result with the user. Initialize Git in the target only if needed. Commit only the bootstrap changes together as `chore: project bootstrap — <framework> + <database or "no backend">`. Commit a multi-repo map change separately in the system docs checkout.

## 5. Hand off

Report verification results, baseline paths and commit IDs. If any check is blocked, name the issue and owner and stop. Select the first `planned` project without unmet dependencies from `factory projects list`. If none qualifies, explain the blockers instead of guessing.

Give a copyable prompt with real values for a new user-started session. Stop without launching another skill, using `/compact` or creating a session-context file.

```text
beerfac_concept PROJ-<X>-<theme>
Work in <code checkout>. Read <product path>, <architecture path> and <planned seed path>.
```
