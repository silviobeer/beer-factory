# Configure the chosen layout

## Step 3a — Single repo

1. **The repo.** The git top level of `$PWD`. Stop when it is the factory
   checkout or a projects or docs checkout, and ask which code repo is meant.
   A folder that is no repository yet gets `git init` after a yes (that is a
   new code repo for `beerfac_bootstrap`).
2. **Settings.** Check both folder settings independently. If the developer confirms they are unused, show the proposed changes and run only the applicable commands after approval. Skip this step for a session override.

   ```bash
   bash "$FACTORY" config unset FACTORY_PROJECTS_DIR
   bash "$FACTORY" config unset FACTORY_DOCS_DIR
   ```

3. **Forge.** Only when `origin` is missing or its URL contains neither
   `github` nor `gitlab` (a self-hosted host with another name): ask which one
   it is and set the confirmed value with `bash "$FACTORY" config set FACTORY_FORGE "$forge"`, where `forge` is `github` or `gitlab`. Preserve a matching existing setting.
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
