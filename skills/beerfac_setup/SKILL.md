---
name: beerfac_setup
description: "Prepare or repair single-repo and multi-repo workspaces, configure local settings and verify each checkout."
---

# Prepare a workspace

Choose where projects and documentation live, configure the factory and verify the results from each repository. Installing skills belongs to the installer. Use `beerfac_update` for an existing installation.

```bash
FACTORY=@SKILLS_HOME@/beerfac_factory/scripts/factory
```

**What this skill writes:** the developer's factory `.env`, only through
`factory config set|unset`; clones; new local repositories with a short seed (see
the multi-repo procedure); `WORKSPACE.md` and its pointers, only through `factory workspace init`; a new
workspace folder.
**What it never writes:** a code repo's `docs/` or `AGENTS.md` (that is
`beerfac_intake` or `beerfac_bootstrap`), a PROJ folder or `state.json`, the
installed skills. It creates no repository on the host, pushes nothing and adds
no remote unless the developer asks for exactly that, and it runs no installer.
Every write is announced before it happens; anything it would overwrite is shown
first and needs a yes.

**Re-runnable.** Each step checks before it writes, so a second run on a
finished folder only verifies and reports. A code repo that joins a workspace
later is the same run: Steps 1, 3b.4 and 4 do the work, the rest is a check.

## Session Boundary

This skill prepares folders; it produces no factory artifact and invokes no pipeline
skill. End with one copyable start prompt per next session: each code
repo starts its own `beerfac_intake` or `beerfac_bootstrap` session inside that repo.
Do not start them here.

## Step 1 — Detect

Follow [workspace detection](references/detect.md) before writing. Identify the current checkout, workspace marker, existing projects and docs, configured folders and remotes. Stop on an unexpected repository or conflicting settings.

## Step 2 — Pick the mode

Recommend one, say why in one line, and ask the developer to confirm:

- **Single repo** — one code repo, one team: PROJ artifacts live in its
  `specs/`, the system docs in its `docs/`. Recommend it when the session
  started inside one code repo and nothing points at a product split across
  repos.
- **Multi-repo** — the product spans several repos, or the specs must live
  apart from the code: `factory-projects` and `docs` are their own checkouts
  next to the code repos. Recommend it when the session started in a folder
  holding several repos, a `WORKSPACE.md` exists, or the `.env` already points
  at existing projects and docs checkouts.

The mode comes from the `.env`, so it holds for **every** repo on this machine.
When the `.env` already serves a working multi-repo workspace and the developer
wants single-repo for one more repo, do not unset anything: that repo runs with
`FACTORY_PROJECTS_DIR=specs` in the shell for its sessions (`docs/modes.md`).
Say this before Step 3a would change a shared setting.

## Step 3 — Configure only the chosen mode

Read [configuration](references/configure.md) for the single-repo procedure (3a) or the shared workspace procedure (3b). Resolve conflicting paths before writing. Reuse existing checkouts and preserve unrelated settings. Confirm new clone or initialization targets and verify their identities.

## Step 4 — Verify

Run `factory mode` where the factory will run, not only where the session is:

```bash
bash "$FACTORY" config
for repo in <every code repo> <projects folder>; do (cd "$repo" && bash "$FACTORY" mode); done
bash "$FACTORY" projects list
```

Every code repo must report the chosen mode with the expected projects and
docs folders; in multi-repo, `factory mode` must also name the `WORKSPACE.md`.
A mismatch is a finding: fix the setting it points at and verify again. Do not
report success on a red check.

## Report and hand off

Show one table: each repository, its role, its path, what this run did
(found, cloned, created, unchanged) and its next step. Then list every change
to the `.env` and every commit made. The next step per code repo:

| State | Next session |
|---|---|
| no product vision yet (no `docs/PRODUCT.md` in any repo, a new product) | `beerfac_product-vision` first |
| new code repo, product vision exists | `beerfac_bootstrap`, inside that repo |
| code, no baseline | `beerfac_intake`, inside that repo |
| code, baselined | nothing to set up; `beerfac_guide` or `beerfac_concept` for the first feature |

Give one copyable prompt per session, each naming the folder to start it in,
for example:

```text
Use beerfac_intake in <base>/<repo>. Inspect the existing code and establish its documentation baseline.
```

In multi-repo, intake and bootstrap run inside each code repo, never in the
workspace top folder. One repo per session.

## Stop and ask

- A clone or `git init` target exists and is not the expected repository.
- The `.env` setting to change is used by another workspace on this machine.
- A remote, a push or a repository on the host is wanted: confirm the exact
  command (`gh repo create` or `glab repo create`, visibility, owner) first.
