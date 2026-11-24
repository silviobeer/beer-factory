# Installation

## Both providers (recommended)

From the repository root:

```bash
./scripts/install.sh
```

It verifies `claude`, `codex`, bash >= 4.4, `git`, `gh` >= 2.40 (GitHub, the default) or `glab` >= 1.53 (GitLab), `jq` >= 1.7 and Node.js >= 22 (the
oldest maintained LTS; the version CI runs) first, plus
`perl` where `timeout` is absent (stock macOS; perl ships with it). If any are missing it lists all of them, prints the commands that would
install them and asks before running anything:

- `git`, `jq`, `perl` (and `curl` if needed) through `brew`, `apt-get` or
  `dnf` (with `sudo` when not root). Debian 12 and Ubuntu 22.04 package jq 1.6, which is too old: take a
  [release binary](https://github.com/jqlang/jq/releases) there;
- the CLI of your repository host through the same package manager, as the last step: [`gh`](https://cli.github.com)
  for GitHub (the default) or [`glab`](https://gitlab.com/gitlab-org/cli#installation) for GitLab (run the install
  with `FACTORY_FORGE=gitlab`); a distribution that does not package it, or packages one below 2.40 (`gh`) or
  1.53 (`glab`), needs a manual install;
- Node.js, missing or older than 22, as the current LTS through
  [nvm](https://github.com/nvm-sh/nvm) (`nvm install --lts`, set as nvm's
  default; nvm itself is installed first if absent and adds its loader to your
  shell profile). Distro `nodejs` packages are not used: they often ship an
  end-of-life Node;
- [Claude Code](https://code.claude.com/docs/en/setup) via
  `curl -fsSL https://claude.ai/install.sh | bash`;
- [Codex](https://github.com/openai/codex) without npm: `brew install --cask codex` on macOS with
  Homebrew, elsewhere OpenAI's standalone installer
  (`curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh`), which puts `codex` in `~/.local/bin`.

The CLI of your repository host (`gh` or `glab`) is a prerequisite whichever skills you run. The host is
`FACTORY_FORGE` (`github` or `gitlab`), else the host of `origin`. Sign in once with `gh auth login` (or
`glab auth login`): P0 preflight stops without an authenticated CLI, delivery (Step 8) opens a GitHub pull request or
GitLab merge request and polls its CI, and `beer_handoff-refinement` (2e) uses it to check and create the
coordination repository.

An old bash, or tools without a supported package manager, stay manual. Any
answer but `y` (or a non-interactive stdin) declines; then, or when an install
command fails, nothing is copied. Start newly installed `claude` and `codex`
once to sign in.

With everything present it runs both installers below. Then, if `sonar` or
`sonar-scanner` is missing, it offers the
optional [Sonar CLIs](#sonar-clis-optional-per-project) the same way. The
per-provider installers stay
available for single-provider machines and for `beer_update-chain`.

## Settings (`.env`)

The settings below only matter for **multi-repo** mode; without them every repo runs in single-repo mode
(artifacts in `specs/`). See [modes.md](modes.md); `chain mode` shows which mode a repo is in.

Each developer keeps their own settings in a `.env` in their factory checkout.
The repository ships only the template, `.env.example`; a global
`./scripts/install.sh` copies it to `.env` when the checkout has none and never
overwrites an existing `.env`. The per-provider installers do not create it.

| Setting | Default |
|---|---|
| `FACTORY_PROJECTS_DIR`: the `factory-projects` checkout; every skill writes its artifacts there, one `PROJ-<X>-<theme>/` folder per PROJ (unset: `specs/` in the current repo; applied in the listed repos and inside the checkout itself) | `factory-projects` in `.env.example` |
| `FACTORY_FORGE`: the repository host delivery and the preflight talk to, `github` (`gh`) or `gitlab` (`glab`). Unset: taken from the host of `origin` (`github` in the installer and the setup check) | unset in `.env.example` |
| `FACTORY_PROJECTS_REPOS`: the repos that write to `FACTORY_PROJECTS_DIR`, by repo name (the name of the `origin`: last path segment, without `.git`, any host, case-insensitive; space or comma separated; empty means none). Any other repo keeps `specs/` in itself; a new repo is added here | `web-app server-app` in `.env.example`; empty when the key is missing |
| `FACTORY_DOCS_DIR`: the `docs` checkout (current state of the product); `beer_intake`, `beer_concept` and `beer_architecture` read it | `docs` in `.env.example` |
| `FACTORY_WEB_APP_DIR`, `FACTORY_APP_WORKER_DIR`, `FACTORY_SERVER_APP_DIR`, `FACTORY_WEB_APP_LIBRARY_DIR`: the `web-app`, `app-worker`, `server-app` and `web-app-library` checkouts, read only; `beer_fac-prototyping` takes real components (web, also from `web-app-library`), templates and tokens (mobile) and legacy templates from them. The scripts that load the settings (`chain proto dev` and `chain proto build`) also export them as `WEB_APP_DIR`, `APP_WORKER_DIR`, `SERVER_APP_DIR` and `WEB_APP_LIBRARY_DIR` (unless already set), the names the prototype hub's host app reads; `chain check proto` reads the same names for its drift report and does not load the settings, so the skill exports them from `chain config` first | `web-app`, `app-worker`, `server-app`, `web-app-library` in `.env.example` |

A global install links the checkout's `.env` as `~/.claude/factory.env` and
`~/.agents/factory.env` (or under `CLAUDE_HOME`/`AGENTS_HOME`), so edits apply
without a reinstall and the scripts find it from any project. Only these keys
are read, a variable already set in your shell wins, and `~/` is expanded. A
relative folder is resolved against the folder that holds the factory checkout,
so the `.env.example` values point at the sibling `factory-projects`, `docs`,
`web-app`, `app-worker` and `server-app` checkouts.
`chain projects` prints the projects folder in effect. `chain config` prints what is in effect (`chain config FACTORY_DOCS_DIR` one value);
`FACTORY_ENV=<file>` uses another file, and `FACTORY_ENV=/dev/null` none (the
tests do). `uninstall.sh` removes the links; the `.env` stays.

## Global or one project

The skills go either to your user folders (**global**, the default) or into a single project:

| | Claude | Codex |
|---|---|---|
| `--global` (default) | `~/.claude/skills/` (or `CLAUDE_HOME`) | `~/.agents/skills/` (or `AGENTS_HOME`) |
| `--project <dir>` | `<dir>/.claude/skills/` | `<dir>/.agents/skills/` |

```bash
./scripts/install.sh --global             # both providers, your user folders
./scripts/install.sh --project ~/work/app # both providers, only that project
./scripts/install-claude.sh --project .   # one provider alone, same flags
```

Run in a terminal without a flag, `install.sh` asks which of the two you want (after the
prerequisite check); piped or non-interactive runs install globally. The per-provider
installers never ask, because `beer_update-chain` runs them unattended.

The skills' own commands are written with the folder they were installed into: a project
install runs the project's copy, and a custom `CLAUDE_HOME`/`AGENTS_HOME` is named in the
text instead of `~/.claude`/`~/.agents`. A project install never writes into your home
folder. The folder must already exist; commit or git-ignore the `.claude/skills` and
`.agents/skills` folders as you prefer. `.agents/skills` is the repository folder the
Codex documentation lists.

### Codex: `~/.agents/skills`, not `~/.codex/skills`

The Codex documentation lists `~/.agents/skills` as the user-level skills folder, and the Codex
installer writes there. Earlier versions of this installer used `~/.codex/skills`; Codex
(checked with 0.167.0) still reads that folder too, so a machine with both would list every skill
twice. After the first install into the new folder, `install.sh` and `check-setup.sh` point out
leftovers in `~/.codex/skills`, and `./scripts/uninstall.sh` removes them. `CODEX_HOME` still
moves Codex's own configuration (`config.toml`, sessions), but no longer where the skills go;
use `AGENTS_HOME` for that. If `~/.agents/skills` is a symlink to `~/.codex/skills`, both names
reach one directory and nothing is duplicated.

## Codex

From the repository root:

```bash
./scripts/install-codex.sh
```

This copies the bundled chain into:

```text
~/.agents/skills/
```

## Claude

From the repository root:

```bash
./scripts/install-claude.sh
```

This copies the bundled chain into:

```text
~/.claude/skills/
```

The optional receiving skills and their references/helpers are included by both
installers. Their presence does not activate external mode in existing projects.
For a disposable installation check, use temporary destinations:

```bash
test_install_root="$(mktemp -d)"
env AGENTS_HOME="$test_install_root/codex" ./scripts/install-codex.sh
env CLAUDE_HOME="$test_install_root/claude" ./scripts/install-claude.sh
```

The same works with `--project <dir>` on a scratch folder. These commands do not change the live installed skills. A normal installation
still uses the explicit commands above and replaces matching installed folders.

## Platforms

The framework helpers run on Linux and macOS. They need bash >= 4.4, `git`, `gh` >= 2.40 or `glab` >= 1.53, `jq` >= 1.7 and Node.js >= 22 (an LTS line); where `timeout` is absent (stock macOS) also `perl`, which ships with macOS.

- **macOS**: `/bin/bash` is 3.2, which is too old. Install a current bash and put it before `/bin` on `PATH`
  (`chain` and the gates stop with this hint otherwise):

  ```bash
  brew install bash jq gh
  ```

  `coreutils` (`timeout`) and `flock` are optional (`brew install coreutils flock`): without them the helpers use a built-in perl `timeout` and an
  exclusive `mkdir` lock (a `--shared` request degrades to exclusive: safe, slower). The wave gate's `resources`
  budget reads `vm_stat` on macOS; there is no memory-pressure (PSI) check there.
- **Windows**: use WSL2 (it is Linux). Native Windows shells are not supported.
- Case-insensitive filesystems (the macOS default) are not hardened: do not name two PROJ worktrees or `app_root`
  paths that differ only by case.
- All GNU-only calls live in `compat.sh`; `scripts/check-portability.sh` (part of `validate.sh`) enforces it and
  `scripts/test-portability.sh` runs the fast suites on a Linux box with macOS-like tool shims.
- `./scripts/validate.sh` itself runs on both with the same prerequisites and no GNU tools added: the test
  scripts take in-place `sed`, checksums, mtime and a PATH without host tools from `scripts/lib-portable.sh`, and
  `check-portability.sh` rejects the GNU-only forms those helpers replace. The pipeline runs it on Linux only, so
  run it on a Mac before publishing a change to the tests or helpers.

## Sonar CLIs (optional, per project)

Only projects with a `sonar-project.properties` (or `sonar_required: true` in
the wave-gate config) need them; P0 preflight checks that per project. The
PROJ-end Quality Gate uses two separate tools with separate logins:

| CLI | Binary | Used for |
|---|---|---|
| SonarQube CLI | `sonar` | Login, issues, API, quality-gate and measure data |
| SonarScanner CLI | `sonar-scanner` | The analysis itself (uploads a report) |

`./scripts/install.sh` offers both when missing, per user and without `sudo`:

- `sonar`: SonarSource's install script
  (`curl -o- https://raw.githubusercontent.com/SonarSource/sonarqube-cli/refs/heads/master/user-scripts/install.sh | bash`),
  into `~/.local/share/sonarqube-cli/bin` (it adds that to your shell profile).
  There is no Homebrew formula for it.
- `sonar-scanner`: `brew install sonar-scanner` where Homebrew exists; otherwise
  the official SonarScanner zip for your OS (it bundles Java; version pinned as
  `SONAR_SCANNER_VERSION` in `scripts/requirements.sh`),
  unpacked into `~/.local/share` and linked as `~/.local/bin/sonar-scanner`
  (`unzip` is installed first if missing). Do not use `npm i -g sonar-scanner`:
  that is an old unofficial wrapper.

Both folders count as installed even before a new terminal has them on `PATH`,
so a re-run does not offer the CLIs again; while they are not on your `PATH`,
the installer names the folders to add to your shell profile.

Login and the token stay manual:

```bash
sonar auth login     # browser; SonarQube Cloud US: --server https://sonarqube.us, self-hosted: --server https://<host>
sonar auth status
```

The scanner needs `SONAR_TOKEN` (Sonar: My Account → Security; never commit it):
exported in your environment, or as `SONAR_TOKEN=...` in the control checkout's
`.env.local`, which `chain worktree` symlinks into every worktree.

## After pulling updates

The installed skills are copies, so a pull does not reach them, and a pull may
raise a tool's required version. From the repository root:

```bash
./scripts/check-setup.sh
```

It changes nothing and reports:

- **Tools**: each prerequisite with its version, against the minimums in
  [`scripts/requirements.sh`](../scripts/requirements.sh) (`REQ_NODE`,
  `REQ_BASH`, ...; empty means any version).
- **Installed skills**, per provider, compared with a fresh install of this
  checkout: skills changed or added since the last install, retired folders
  still installed, or no install at all. Other skills in those directories are
  ignored. Retired folders include the names from before every skill got the
  `beer_` prefix (`1_concept`, `chain`, ...): the next install removes them, so
  no skill is listed twice.

It exits 1 when anything needs fixing; `./scripts/install.sh`
fixes all of it (it treats a tool below its minimum like a missing one and
offers the upgrade and reinstalls the skills).

### Optional: run it after every pull

Nothing runs the check for you. If you want it after each pull, add local git
hooks in your own clone (hooks are not versioned, so this affects only you).
They only report, and never block or undo the pull:

```bash
hooks="$(git rev-parse --git-path hooks)"
cat >"$hooks/post-merge" <<'EOF'
#!/bin/sh
# Local, optional: check the setup after each pull. Never blocks the pull.
./scripts/check-setup.sh || true
EOF
cat >"$hooks/post-rewrite" <<'EOF'
#!/bin/sh
# Same for `git pull --rebase` (post-rewrite also runs on commit --amend: skip that).
[ "$1" = rebase ] && ./scripts/check-setup.sh
exit 0
EOF
chmod +x "$hooks/post-merge" "$hooks/post-rewrite"
```

`post-merge` covers `git pull` (merge or fast-forward), `post-rewrite` covers
`git pull --rebase`. This overwrites existing hooks of the same name, so check
`ls "$hooks"` first and merge by hand if you already have them. To stop, delete
the two files.

**Maintainers**: when a change needs a newer tool, raise its `REQ_*` minimum in
`scripts/requirements.sh`. `install.sh` and `check-setup.sh` both read it. The
versions `install.sh` downloads (`NVM_VERSION`, `SONAR_SCANNER_VERSION`) are
pinned in the same file, under their own heading.

## Uninstall

From the repository root:

```bash
./scripts/uninstall.sh
```

It lists the skill folders it found and asks before removing them: every
skill this repository ships (plus the retired ones, `RETIRED_SKILLS` in `scripts/requirements.sh`, which include the names from before the `beer_` prefix) in
`~/.claude/skills/` and `~/.agents/skills/` (or `CLAUDE_HOME`/`AGENTS_HOME`), and
the old `~/.codex/skills/` when it holds copies from an earlier installer. It
matches by name, so your other skills and the directories themselves stay.
`./scripts/uninstall.sh --project <dir>` does the same for `<dir>/.claude/skills`
and `<dir>/.agents/skills`.

Any answer but `y` (or a non-interactive stdin) keeps them. Claude Code,
Codex, the toolchain, the Sonar CLIs, and helper copies already synced into projects
(`chain sync`) are not touched.

## Notes

The core chain (steps 0 to 8) is one installation unit. Both installers copy every
skill folder and the runner; there is no per-skill selection and no dependency
resolution. The early skills lean on the shared helpers in `beer_5_executing`
(`scripts/chain` and friends), and `beer_5b_executing-large-model` requires
`beer_5_executing` alongside it. Copying single folders by hand is unsupported unless
you also copy the folders they document as dependencies.

Framework helpers in a project are versioned snapshots of the installed skills.
P0 and every implementation start/resume run the installed synchronizer before
workers start:

```bash
bash ~/.agents/skills/beer_chain/scripts/chain sync
# Claude: bash ~/.claude/skills/beer_chain/scripts/chain sync
```

Run from the PROJ worktree root, or pass `--target /path/to/worktree`.
`--check` reports freshness without changing project files. The generated
`.skillchain-helpers.json` records installed-source and project-file hashes;
commit it with the helpers. Untouched copies update automatically. Existing
different files without a baseline, local edits, or upstream changes to reviewed
adaptations require reconciliation. After merging and testing each such file,
use `--adopt scripts/<file>` to record its reviewed contents. Repeat the option
for multiple files. Adoption is an explicit review acknowledgment, not a merge.
Conflicts prevent the entire refresh from writing project files.

Always invoke the installed synchronizer; a project copy requires an explicit
`--skills-root /path/to/installed/skills`. Refresh only before implementation,
never during a gate. Installation remains explicit: pull this framework and run
the installers to obtain new releases. Sync compares with those installed files,
not a remote branch, and never silently discards project-specific adaptations.

- Existing skill folders with the same names are overwritten.
- The `beer_update-chain` skill does this from inside a session: it checks out `main` (or a given branch or tag) in your factory checkout, pulls it, shows which installed skills change, and runs that checkout's installer for the current provider. It finds the checkout through the `factory.env` link and stops when the checkout has uncommitted changes.
- The installed folders are copies, not Git repositories. To update another
  machine, pull this skill-chain repository there and run both installers
  again; do not try to push from `~/.claude/skills/` or `~/.agents/skills/`.
- Re-running the installers also refreshes the shared P0/P8 worktree helper,
  the plan-consistency validator, and the provider-specific Wave Gate.
- The 0-to-8 core chain and its `beer_cross-review` mechanism are installed, along with the optional receiving step `beer_2e_handoff-refinement`, and the documented optional skills: `beer_chain` (the helper entry point every skill calls), `beer_bugfixing`, `beer_debt-collector_code`, `beer_debt-collector_tests`, `beer_sonar-cli`, `beer_supabase-local-dev`, `beer_update-chain`, and `beer_vibecoder`.
- `CLAUDE.md` is not installed as a skill. It is a repo-level pointer file only.

## Updating an existing PROJ for the optimized gates

Refresh before starting/resuming implementation, with workers and gates stopped.
The helper inventory includes the `chain` dispatcher and the helpers behind
`chain quality`, `chain gate wave` and `chain quality seal`. Commit the synchronized helper set and manifest
together. If repository-wide lint includes generated framework scripts, extend
its existing exclusions for newly introduced helpers using the P0 preflight
inventory; syncing files alone does not change lint configuration.

Build/coverage reuse is opt-in. Declare real output paths in `build_artifacts`
and, for separate coverage, `coverage_cmd` plus `coverage_artifacts`. The
configured `sonar_cmd` must then scan without running coverage again. Do not
also declare the same coverage command as a quality-phase test. Projects without
these options continue running their existing commands without artifact reuse.

Old markdown-only PROJ gate statuses cannot satisfy the new proof checker.
Generate current evidence through `chain quality`; do not fabricate or
copy success records from an earlier run. The [execution guide](executing-skill.md#proj-quality-gate)
describes the commands and invalidation rules. An already-running agent is not
updated mid-gate; resume with the refreshed skill instructions and helper set.

### External prerequisites, browser selection and lock modes

Install the updated skills first, then refresh and commit the project helpers
as described above before introducing new config fields. Older gates may ignore
unknown fields. Installing skills does not rewrite a running project's config,
test harness or copied helpers.

- Keep each AC's original test, command and plan mapping when adding
  `external_dependency`. Its `reason`, `decided_by`, `decided_at` and
  `check_command` describe a real authorized decision and readiness check.
  An absent prerequisite produces `blocked_external` / exit 76 without
  certifying the wave. Refresh the plan validator and PR renderer too; update
  the framework checkout used to run `chain render report` for matching
  stop/morning reports.
- Browser regressions with filtered selection can add `selection_check_cmd`:
  a read-only discovery command using the real selector and printing a positive
  supported test count. It runs before AC verification. Existing suites need
  no automatic file split; files above 800 lines receive an advisory warning.
- `chain worktree with-shared-lock` remains exclusive. Opt into `--shared` only
  after proving fixture/actor isolation, using the same lock path in all
  worktrees. Migrations, resets and global changes remain exclusive.
  Auth-consuming gate commands still hold an exclusive outer lock over the
  command; switching an inner helper to shared mode does not shorten that hold.
- Give lock acquisition an explicit `--timeout` that fits inside the enclosing
  process timeout together with the command's execution budget. Preserve exit
  73 and stderr through project wrappers. The gate also recognizes the helper's
  `SKILLCHAIN_LOCK_TIMEOUT` marker when a wrapper changes the failure exit code.

Any helper/config/test commit changes HEAD and invalidates AC cache reuse;
config changes also change the complete gate-config fingerprint. Preserve
historical certificates as historical evidence. A deliberate test split updates
plan, command and route mappings together and requires fresh affected checks.
For fixture isolation, browser lifecycle and incremental parallelism, follow the
[execution reference](../skills/beer_5_executing/references/worker-lifecycle.md#reduce-verification-cost-before-increasing-concurrency).
