---
name: beerfac_setup
description: "Prepare or repair single-repo and multi-repo workspaces, configure local settings and verify each checkout."
---

# Prepare a workspace

Choose where projects and documentation live, configure the factory and verify the results from each repository. Installing skills belongs to the installer. Use `beerfac_update` for an existing installation.

**Projects folder.** Use `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` to resolve `<projects>` from `FACTORY_PROJECTS_DIR`, falling back to `specs/` in the code repo. Below, `factory` means `bash "$FACTORY"` after this assignment in Bash.

```bash
FACTORY=@SKILLS_HOME@/beerfac_factory/scripts/factory
```

## 1. Inspect before writing

Follow [workspace detection](references/detect.md). Show the active settings file, workspace marker, repository roles, paths and remotes. Resolve conflicting identities or shell overrides before making changes. On reruns, verify completed steps and apply only missing changes.

- Announce every write. Show proposed overwrites and get confirmation first. Stop if a clone or initialization target is occupied by an unexpected repository or unrelated files.
- Change settings only via `factory config set` or `factory config unset`. Use `factory workspace init` for workspace markers and pointers.
- Limit other writes to approved folders, clones, local repositories and seed commits. Leave code baselines, project records and installed skills untouched.
- Never push, create a hosted repository or add a remote beyond a requested clone without explicit approval of the command, owner and visibility.

## 2. Confirm the layout

Recommend one layout with a reason. Ask for confirmation before configuring it.

| Situation | Layout | Artifacts and system docs |
|---|---|---|
| One code repository without external specs | Single repo | Local `specs/` and `docs/` |
| Several repositories, separate specs or an existing marked workspace | Multi-repo | Shared projects and system docs checkouts. Each code repo keeps its own baseline. |

The factory settings apply across repositories. If a single project needs local artifacts while another workspace uses shared settings, leave the shared file intact. From the code root, scope `FACTORY_PROJECTS_DIR=specs` and `FACTORY_DOCS_DIR="$PWD/docs"` to that session. This changes paths only. A nonempty projects override still reports multi-repo mode. If true single-repo mode is needed, use a separate settings file selected by `FACTORY_ENV` and verify it before any writes.

## 3. Configure the approved layout

Follow [configuration](references/configure.md) for single repo (3a) or multi-repo (3b). Reuse existing checkouts. Before switching workspaces, confirm the effect on other repositories. When adding one code repo, check settings, follow 3b.4 and refresh the workspace marker only if needed.

## 4. Verify from each checkout

Run the following in each code repository root and, for shared projects, in the projects checkout. Check each result before continuing.

```bash
bash "$FACTORY" config
bash "$FACTORY" mode
bash "$FACTORY" projects
bash "$FACTORY" projects list --check
```

Compare resolved paths and mode with the approved layout, including any session overrides. A shared workspace must show the expected `WORKSPACE.md`. Verify each checkout's identity. On failure, report the exact mismatch, affected path and remedy. Repeat after correction. Leave inconsistent project records for their owner.

## 5. Report and hand off

List each repository's role, path, action taken and next step. Include changed settings, session overrides, local commits and remaining blockers. If blocked, give a resume prompt. Otherwise provide one copyable prompt per **new user-started session**. Never invoke the next skill here.

| Situation | Next session |
|---|---|
| New product without an approved vision | Start `beerfac_product-vision` once before scaffolding. |
| New code repository with approved vision | Run `beerfac_bootstrap` with the vision path. |
| Existing code with missing or incomplete baseline | Run `beerfac_intake`, preserving any existing vision. |
| Established baseline | Use `beerfac_guide` for routing or `beerfac_concept` for a new feature. |

Start intake and bootstrap inside one code repository per session. Substitute the exact folder, inputs and any required session overrides.

```text
Use beerfac_intake in <code repository root>. Inspect the existing code and establish its documentation baseline. Preserve <existing vision path>.
```
