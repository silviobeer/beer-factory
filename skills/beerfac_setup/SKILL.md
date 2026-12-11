---
name: beerfac_setup
description: "Set up a folder for the factory: detect what exists, pick single-repo (artifacts in the code repo's own specs/) or multi-repo (factory-projects and docs checkouts next to the code repos), clone or create the missing repositories, write the factory .env settings, mark the workspace top folder, verify with factory mode, and hand each code repo off to beerfac_intake, beerfac_bootstrap or beerfac_product-vision. Use when: (1) a developer starts using the factory on a repo or on a product split across repos, (2) factory mode shows the wrong mode or a missing folder, (3) a code repo joins an existing workspace. Re-runnable: it only adds what is missing. Not for: installing or updating the skills (./install.sh, beerfac_update), the curated docs baseline of a repo (beerfac_intake, beerfac_bootstrap), product scope (beerfac_product-vision)."
---

# Setup — Prepare a Repo or Multi-repo Folder for the Factory

Gets a folder to the point where the first factory skill can run: the mode is
chosen, every repository the mode needs is checked out, the factory `.env`
points at them, and `factory mode` confirms it from every repo. The two modes are
described in the factory checkout's `docs/modes.md`; read it when the developer
is unsure which one fits.

```bash
FACTORY=@SKILLS_HOME@/beerfac_factory/scripts/factory
```

**What this skill writes:** the developer's factory `.env`, only through
`factory config set|unset`; clones; new local repositories with a short seed (see
Step 3b); `WORKSPACE.md` and its pointers, only through `factory workspace init`; a new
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
skill. End with one copyable start prompt per next session (Step 5): each code
repo starts its own `beerfac_intake` or `beerfac_bootstrap` session inside that repo.
Do not start them here.

## Step 1 — Detect (read-only)

Find the factory checkout through the link a global install puts next to the
skills folder, as `beerfac_update` does:

```bash
PROVIDER=@PROVIDER@
<!-- only:claude,codex -->
DEST="${CLAUDE_HOME:-$HOME/.claude}/skills"; [ "$PROVIDER" = codex ] && DEST="${AGENTS_HOME:-$HOME/.agents}/skills"
<!-- /only -->
<!-- only:antigravity -->
DEST="${ANTIGRAVITY_HOME:-$HOME/.gemini/config}/skills"
<!-- /only -->
TARGET="$(readlink "$(dirname "$DEST")/beerfac.env" || true)"
FACTORY="$(dirname "${TARGET:-/nonexistent/.env}")"
BASE="$(bash "$FACTORY" config FACTORY_WORKSPACE_DIR)"; BASE="${BASE:-$(dirname "$FACTORY")}"   # the workspace
[ -d "$FACTORY/.git" ] && bash "$FACTORY/scripts/check-setup.sh"
bash "$FACTORY" config
bash "$FACTORY" mode
```

- **No factory checkout linked** (the skills came from a project install or a
  copy): stop. The developer clones the factory repository where the workspace
  will live (in multi-repo, its parent folder becomes the workspace) and runs
  `./install.sh` there once; it creates the `.env` and the link. Then
  run this skill again.
<!-- only:antigravity -->
  `./install.sh` adds the Antigravity skills (global
  `~/.gemini/config/skills`) when Antigravity is on the machine;
  `./scripts/install-antigravity.sh` installs them alone.
<!-- /only -->
- **`check-setup.sh` reports a problem** (a tool below its minimum, installed
  skills that differ from the checkout): report it with the command it names
  (`./install.sh`). Settings work without it, so continue unless a
  required tool is missing outright.
- **A setting comes from the shell** (`factory mode` says "set in the shell", or
  `factory config` differs from the `.env`): the shell wins over the file. Say
  where it is likely exported (shell profile, direnv) before changing the file.

Then survey the folder the session started in (`$PWD`) and, when it differs,
the **base** (`$BASE`): the workspace folder `FACTORY_WORKSPACE_DIR`, else
the folder holding the factory checkout:

```bash
git -C "$PWD" rev-parse --show-toplevel 2>/dev/null   # inside one repo?
for d in "$PWD"/*/ "$BASE"/*/; do [ -e "$d.git" ] && echo "$d"; done | sort -u
```

Classify every repository found, and show the result as a table before asking
anything:

| Role | How it is recognised |
|---|---|
| factory | `$FACTORY` |
| projects | the folder `factory projects` prints, when it exists; or a repo holding `PROJ-<X>-<theme>/` folders |
| system docs | the folder `factory config FACTORY_DOCS_DIR` prints; or a repo with `ARCHITECTURE.md` and no application code |
| code, baselined | has application code and `docs/PRODUCT.md` |
| code, no baseline | has application code, no `docs/PRODUCT.md` |
| new code repo | a repository without application code |

Also note `WORKSPACE.md` in the base (a marked workspace) and the `origin` of
each repo (`git -C <repo> remote get-url origin`).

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

## Step 3a — Single repo

1. **The repo.** The git top level of `$PWD`. Stop when it is the factory
   checkout or a projects or docs checkout, and ask which code repo is meant.
   A folder that is no repository yet gets `git init` after a yes (that is a
   new code repo for `beerfac_bootstrap`).
2. **Settings.** When `FACTORY_PROJECTS_DIR` is set in the `.env` (as
   `.env.example` ships it) and no workspace uses it (no checkout at that
   path, or the developer confirms it is unused), show the two lines and, after
   a yes:

   ```bash
   bash "$FACTORY" config unset FACTORY_PROJECTS_DIR
   bash "$FACTORY" config unset FACTORY_DOCS_DIR
   ```

3. **Forge.** Only when `origin` is missing or its URL contains neither
   `github` nor `gitlab` (a self-hosted host with another name): ask which one
   it is and `bash "$FACTORY" config set FACTORY_FORGE github|gitlab`.
4. Create nothing else: the first PROJ creates `specs/PROJ-<X>-<theme>/`, and
   `beerfac_intake` or `beerfac_bootstrap` writes `docs/`.

## Step 3b — Multi-repo

1. **The workspace folder.** Ask where the product's repos sit side by side.
   Propose the folder the session started in when it holds them, else `$BASE`.
   Warn when the proposed folder also holds repositories that do not belong to
   the product (they would be listed in `WORKSPACE.md`); a subfolder per product
   avoids that. A new folder is created with `mkdir -p` after a yes. When the
   chosen folder is not the one holding the factory checkout, and
   `FACTORY_WORKSPACE_DIR` does not already name it:

   ```bash
   bash "$FACTORY" config set FACTORY_WORKSPACE_DIR <workspace folder>
   BASE=<workspace folder>
   ```

   The setting is machine-wide: one active workspace at a time. When the `.env`
   already serves another workspace, say so and get a yes before switching it.
2. **Projects repo** (default name `factory-projects`), unless Step 1 found it.
   Ask for one of:
   - a remote URL: `git clone <url> "$BASE/factory-projects"`;
   - a checkout that already exists elsewhere: use its path as is;
   - new: `git init "$BASE/factory-projects"`, write a `README.md` that says
     what the repo holds (one `PROJ-<X>-<theme>/` folder per PROJ, plus
     `_clarification/`, `intake/<repo>/` and `_bugfixing/`, all written by the
     factory skills; `state.json` and `findings.json` only through `factory`;
     numbers from 900 up reserved for demos and fixtures) and commit it as
     `chore: start the projects repository`.
3. **System docs repo** (default name `docs`), the same three ways. New: `git
   init`, a `README.md` (the current state of the product across repos; each
   code repo keeps its own `docs/` baseline) and an `ARCHITECTURE.md` with a
   `## Repository map` heading and one line saying each code repo's entry is
   added by `beerfac_intake` or `beerfac_bootstrap`; commit as
   `docs: start the system docs`. An existing docs repo stays untouched: when
   its `ARCHITECTURE.md` has no repository map, only report it; intake asks
   where the entries go.
4. **Code repos.** List the ones found. Ask whether more belong to the product:
   clone each given URL into the base; a planned repo without code gets
   `git init "$BASE/<name>"` after a yes (`beerfac_bootstrap` needs the checkout).
   Never clone or init a code repo inside the projects or docs checkout.
5. **Settings.** A folder inside the workspace is written relative (its name,
   resolved against the workspace), any other absolute. Show the values, then:

   ```bash
   bash "$FACTORY" config set FACTORY_PROJECTS_DIR <projects folder>
   bash "$FACTORY" config set FACTORY_DOCS_DIR <docs folder>
   ```

   Forge as in Step 3a.3, decided from the code repos' `origin`.
6. **Mark the workspace.** `bash "$FACTORY" workspace init`. When it refuses
   because a `WORKSPACE.md` it did not write exists, show that file and pass
   `--force` only after a yes. An existing `AGENTS.md` or `CLAUDE.md` in the
   base is kept by the command; mention it when it does not point at
   `WORKSPACE.md`.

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

## Step 5 — Report and hand off

Show one table: each repository, its role, its path, what this run did
(found, cloned, created, unchanged) and its next step. Then list every change
to the `.env` and every commit made. The next step per code repo:

| State | Next session |
|---|---|
| no product vision yet (no `docs/PRODUCT.md` in any repo, a new product) | `beerfac_product-vision` (`/beerfac_0a_product-vision`) first |
| new code repo, product vision exists | `beerfac_bootstrap` (`/beerfac_0c_bootstrap`), inside that repo |
| code, no baseline | `beerfac_intake` (`/beerfac_0b_intake`), inside that repo |
| code, baselined | nothing to set up; `beerfac_guide` (`/beerfac_0_guide`) or `beerfac_concept` (`/beerfac_1_concept`) for the first feature |

Give one copyable prompt per session, each naming the folder to start it in,
for example:

```text
cd <base>/<repo> && start a new session there, then: /beerfac_0b_intake
```

In multi-repo, intake and bootstrap run inside each code repo, never in the
workspace top folder. One repo per session.

## Stop and ask

- A clone or `git init` target exists and is not the expected repository.
- The `.env` setting to change is used by another workspace on this machine.
- A remote, a push or a repository on the host is wanted: confirm the exact
  command (`gh repo create` or `glab repo create`, visibility, owner) first.
