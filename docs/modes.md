# Two modes: multi-repo or single repo

The chain keeps its artifacts (concepts, PRDs, plans, `state.json`, findings) in **one place per repo**.
Where that place is decides the mode. You never pick the mode in a skill; it follows from the repo you
work in and your factory `.env`.

| | **Single repo** | **Multi-repo** |
|---|---|---|
| Artifacts (`<projects>`) | `specs/` inside the code repo | the `factory-projects` repo, one `PROJ-<X>-<theme>/` folder per PROJ |
| System docs (current state of the product) | `docs/` inside the code repo | the separate `docs` repo (`FACTORY_DOCS_DIR`) |
| Commits | artifacts and code share one repo and one history | artifacts commit in `factory-projects` (`git -C <projects> …`), code in the code repo |
| One PROJ touches | one repo | several repos at once: one PROJ folder, the code branches live in each repo |
| Setup | nothing: the default | `.env` with `FACTORY_PROJECTS_DIR`, `FACTORY_DOCS_DIR`, `FACTORY_PROJECTS_REPOS` |
| Pick it when | one product repo, one team | a product split across repos, or the specs must live apart from the code |

## How the chain decides

`<projects>` resolves like this, in order (this is what `chain projects` prints):

1. `FACTORY_PROJECTS_DIR` set in your shell: used in every repo.
2. You are inside the `FACTORY_PROJECTS_DIR` checkout itself: multi-repo.
3. The repo's `origin` name (last path segment, without `.git`, any host, case-insensitive) is in
   `FACTORY_PROJECTS_REPOS`: multi-repo.
4. Anything else, including a repo without `origin` and a machine without a factory `.env`: single repo, `specs/`.

So the mode is **per repo, not per machine**. The same `.env` can serve repos that run multi-repo next to repos
that keep their own `specs/`. A new repo joins multi-repo by adding its name to `FACTORY_PROJECTS_REPOS`.

## Which mode am I in?

```bash
bash ~/.claude/skills/beer_chain/scripts/chain mode
```

prints the mode for the repo you are standing in, where its artifacts and system docs are, and why:

```
mode: multi-repo
projects: /work/factory-projects   (the factory-projects checkout; one PROJ-<X>-<theme>/ folder per PROJ)
system docs: /work/docs   (read by intake, concept and architecture)
why: web-app is the factory-projects checkout or is listed in FACTORY_PROJECTS_REPOS
```

`chain config` shows the raw settings behind it. Every skill that writes an artifact says `<projects>/…` and
resolves it the same way, so the skills themselves behave identically in both modes.

## Marking the top folder

In multi-repo the code repos, `factory-projects`, `docs` and the factory checkout sit side by side in one folder.
Make that folder recognisable, for people and for an agent started in it:

```bash
bash ~/.claude/skills/beer_chain/scripts/chain workspace init
```

writes `WORKSPACE.md` into the folder above your factory checkout: it says "multi-repo workspace", lists every
folder with its role (projects, docs, factory, the code repos from `FACTORY_PROJECTS_REPOS`) and the working rules.
Where missing it also writes `AGENTS.md` and `CLAUDE.md` there, one line each, pointing at `WORKSPACE.md`. An
existing `AGENTS.md` or `CLAUDE.md` is kept; a `WORKSPACE.md` this command did not write is only replaced with
`--force`. Run it again after you change `FACTORY_PROJECTS_REPOS`. `chain mode` reports whether the file exists.
It refuses in single-repo mode, where there is no workspace to mark.

## Setting up a mode

**Single repo** — do nothing. Install the skills (`./scripts/install.sh`), run `beer_intake` in the repo (`beer_bootstrap`
for a new repo without code), and the first PROJ creates `specs/PROJ-<X>-<theme>/`. Commit `specs/` with the code.

**Multi-repo**

1. Check out `factory-projects` and `docs` next to your code repos (the `.env.example` values assume siblings).
2. In your factory `.env` set `FACTORY_PROJECTS_DIR`, `FACTORY_DOCS_DIR` and list every code repo in
   `FACTORY_PROJECTS_REPOS`.
3. Run `chain mode` in each code repo and in `factory-projects` to confirm `multi-repo`.
4. Run `chain workspace init` once to mark the top folder.

Switching a repo later: add it to or remove it from `FACTORY_PROJECTS_REPOS`. Existing PROJ folders are not moved;
move them (and their git history) yourself before you switch.

See [installation.md § Settings](installation.md#settings-env) for every key.
