# Two modes: multi-repo or single repo

The factory keeps its artifacts (concepts, PRDs, plans, `state.json`, findings) in **one place per repo**.
Where that place is decides the mode. You never pick the mode in a skill; it follows from the repo you
work in and your factory `.env`.

| | **Single repo** | **Multi-repo** |
|---|---|---|
| Artifacts (`<projects>`) | `specs/` inside the code repo | the `factory-projects` repo, one `PROJ-<X>-<theme>/` folder per PROJ |
| Curated baseline of a repo (`beerfac_intake`, `beerfac_bootstrap` for a new repo) | `docs/` and `AGENTS.md` inside the code repo | the same: every code repo keeps its own `docs/` and `AGENTS.md` |
| System docs (current state of the product) | the repo's `docs/` | the separate `docs` repo (`FACTORY_DOCS_DIR`), across repos; `beerfac_intake` writes each repo's entry in its repository map |
| Commits | artifacts and code share one repo and one history | artifacts commit in `factory-projects` (`git -C <projects> …`), code in the code repo; the intake seal commits in each repo it touched |
| One PROJ touches | one repo | several repos at once: one PROJ folder, the code branches live in each repo |
| Setup | nothing: the default | `.env` with `FACTORY_PROJECTS_DIR` and `FACTORY_DOCS_DIR` |
| Pick it when | one product repo, one team | a product split across repos, or the specs must live apart from the code |

## How the factory decides

`<projects>` resolves like this (this is what `factory projects` prints):

1. `FACTORY_PROJECTS_DIR` is set (in your shell, or in the factory `.env`): multi-repo, in **every** repo and folder
   you run the factory in. The shell wins over the file.
2. It is not set: single repo, `specs/` in the current repo.

So the mode follows your **machine setup**, not the repo: with a factory `.env` that sets `FACTORY_PROJECTS_DIR`, every
repo runs multi-repo. A repo that still keeps its PROJs in its own `specs/` runs with `FACTORY_PROJECTS_DIR=specs` in
the shell for that session.

## Which mode am I in?

```bash
bash ~/.claude/skills/beerfac_factory/scripts/factory mode
```

prints the mode for the repo you are standing in, where its artifacts and system docs are, and why:

```
mode: multi-repo
projects: /work/factory-projects   (the factory-projects checkout; one PROJ-<X>-<theme>/ folder per PROJ)
system docs: /work/docs   (read by intake, concept and architecture; intake writes each repo's map entry)
why: FACTORY_PROJECTS_DIR is set in the factory .env, so it applies in every repo
```

`factory config` shows the raw settings behind it. Every skill that writes an artifact says `<projects>/…` and
resolves it the same way, so the skills themselves behave identically in both modes.

## Marking the top folder

In multi-repo the code repos, `factory-projects` and `docs` sit side by side in one folder, the workspace. It is the
folder that holds the factory checkout, or the folder `FACTORY_WORKSPACE_DIR` names, so the factory checkout can live
elsewhere; relative folders in the `.env` resolve against it.
Make that folder recognisable, for people and for an agent started in it:

```bash
bash ~/.claude/skills/beerfac_factory/scripts/factory workspace init
```

writes `WORKSPACE.md` into the workspace folder: it says "multi-repo workspace", lists every
folder with its role (projects, docs, factory) and the working rules.
Where missing it also writes `AGENTS.md` and `CLAUDE.md` there, one line each, pointing at `WORKSPACE.md`. An
existing `AGENTS.md` or `CLAUDE.md` is kept; a `WORKSPACE.md` this command did not write is only replaced with
`--force`. Run it again after you change the folders in the `.env`. `factory mode` reports whether the file exists.
It refuses in single-repo mode, where there is no workspace to mark.

## Setting up a mode

The `beerfac_setup` skill (`/beerfac_setup`) walks through either mode: it detects the repositories, recommends a mode,
clones or creates the `factory-projects` and `docs` checkouts, writes the `.env` with `factory config set` and
`factory config unset`, runs `factory workspace init`, verifies with `factory mode` in every repo and names the next
skill per code repo. The steps below are what it does, for doing it by hand.

**Single repo** — do nothing. Install the skills (`./install.sh`), run `beerfac_intake` in the repo (`beerfac_bootstrap`
for a new repo without code), and the first PROJ creates `specs/PROJ-<X>-<theme>/`. Commit `specs/` with the code.

**Multi-repo**

1. Check out `factory-projects` and `docs` next to your code repos (the `.env.example` values assume siblings). When
   that folder is not the one holding your factory checkout, set `FACTORY_WORKSPACE_DIR` to it.
2. In your factory `.env` set `FACTORY_PROJECTS_DIR` and `FACTORY_DOCS_DIR` (`factory config set <KEY> <folder>`).
3. Run `factory mode` in a code repo and in `factory-projects` to confirm `multi-repo`.
4. Run `factory workspace init` once to mark the top folder.
5. Run `beerfac_intake` inside each code repo, never in the top folder: it writes the repo's `docs/` baseline, its
   drafts and decisions to `factory-projects/intake/<repo>/`, and the repo's entry in the repository map of
   the `docs` repo's `ARCHITECTURE.md`. A new code repo without code runs `beerfac_bootstrap` instead: it scaffolds the
   repo, seeds the same baseline and adds the same repository map entry.

Switching later: set or unset `FACTORY_PROJECTS_DIR`. Existing PROJ folders are not moved; move them (and their git
history) yourself before you switch.

See [installation.md § Settings](installation.md#settings-env) for every key.
