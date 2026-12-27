# Installation

## Both providers (recommended)

From the repository root:

```bash
./install.sh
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
`FACTORY_FORGE` (`github` or `gitlab`), else the host of `origin`. Sign in once with `gh auth login` or
`glab auth login` for preflight checks. Step 4 produces local delivery reports by default.
[Hosted delivery](implementing-skill.md) requires explicit authorization to publish and check CI.

An old bash, or tools without a supported package manager, stay manual. Any
answer but `y` (or a non-interactive stdin) declines; then, or when an install
command fails, nothing is copied. Start newly installed `claude` and `codex`
once to sign in.

With everything present it runs both installers below, and the
[Antigravity](#antigravity-optional) installer too when Antigravity is on the machine (`agy` on
`PATH`, a `~/.gemini/config` / `ANTIGRAVITY_HOME` folder or `~/.gemini/antigravity-cli`; `install.sh` never installs Antigravity itself, it prints a hint
otherwise). Then, if `sonar` or
`sonar-scanner` is missing, it offers the
optional [Sonar CLIs](#sonar-clis-optional-per-project) the same way. The
per-provider installers stay
available for single-provider machines and for `beerfac_update`.

## Settings (`.env`)

The settings below only matter for **multi-repo** mode; without them every repo runs in single-repo mode
(artifacts in `specs/`). See [modes.md](modes.md); `factory mode` shows which mode a repo is in.

Each developer keeps their own settings in a `.env` in their factory checkout.
The repository ships only the template, `.env.example`; a global
`./install.sh` copies it to `.env` when the checkout has none and never
overwrites an existing `.env`. The per-provider installers do not create it.

| Setting | Default |
|---|---|
| `FACTORY_PROJECTS_DIR`: the `factory-projects` checkout; every skill writes its artifacts there, one `PROJ-<X>-<theme>/` folder per PROJ. Set: multi-repo mode, the folder is used in every repo and folder the skills and scripts run in. Unset: single-repo mode, `specs/` in the current repo. A repo that still keeps PROJs in its own `specs/` runs with `FACTORY_PROJECTS_DIR=specs` in the shell for that session (see [modes.md](modes.md)) | `factory-projects` in `.env.example` |
| `FACTORY_WORKSPACE_DIR`: the top folder of a multi-repo workspace, where the code repos, `factory-projects` and `docs` sit side by side and `factory workspace init` writes `WORKSPACE.md`. The other relative folders resolve against it, so the factory checkout can live anywhere. A relative value resolves against the folder that holds the factory checkout | unset in `.env.example`: the folder that holds the factory checkout |
| `FACTORY_FORGE`: the repository host delivery and the preflight talk to, `github` (`gh`) or `gitlab` (`glab`). Unset: taken from the host of `origin` (`github` in the installer and the setup check) | unset in `.env.example` |
| `FACTORY_DOCS_DIR`: the `docs` checkout (current state of the product); `beerfac_intake`, `beerfac_concept` and `beerfac_architecture` read it; `beerfac_intake` also writes each code repo's entry in its repository map | `docs` in `.env.example` |

A global install links the checkout's `.env` as `~/.claude/beerfac.env`,
`~/.agents/beerfac.env` and, with Antigravity, `~/.gemini/config/beerfac.env` (or under
`CLAUDE_HOME`/`AGENTS_HOME`/`ANTIGRAVITY_HOME`), so edits apply
without a reinstall and the scripts find it from any project. The `beerfac` name keeps it apart
from the `factory.env` link another skill factory may place there; a reinstall drops the
`factory.env` link of older installs where it points at this checkout's `.env`. Only these keys
are read, a variable already set in your shell wins, and `~/` is expanded. A
relative folder is resolved against the workspace folder (`FACTORY_WORKSPACE_DIR`,
else the folder that holds the factory checkout), so the `.env.example` values
point at the `factory-projects` and `docs` checkouts next to the code repos.
`factory projects` prints the projects folder in effect. `factory config set <KEY> <value>` writes one setting into the
`.env` behind the link and `factory config unset <KEY>` comments it out; the `beerfac_setup` skill uses them to set up a
repo or multi-repo folder. `factory config` prints what is in effect (`factory config FACTORY_DOCS_DIR` one value);
`FACTORY_ENV=<file>` uses another file, and `FACTORY_ENV=/dev/null` none (the
tests do). `uninstall.sh` removes the links; the `.env` stays.

## Global or one project

The skills go either to your user folders (**global**, the default) or into a single project:

| | Claude | Codex | Antigravity (optional) |
|---|---|---|---|
| `--global` (default) | `~/.claude/skills/` (or `CLAUDE_HOME`) | `~/.agents/skills/` (or `AGENTS_HOME`) | `~/.gemini/config/skills/` (or `ANTIGRAVITY_HOME`) |
| `--project <dir>` | `<dir>/.claude/skills/` | `<dir>/.agents/skills/` | `<dir>/.agents/skills/` (shared with Codex) |

```bash
./install.sh --global             # Claude and Codex (Antigravity when present), your user folders
./install.sh --project ~/work/app # Claude and Codex, only that project
./scripts/install-claude.sh --project .   # one provider alone, same flags
```

Run in a terminal without a flag, `install.sh` asks which of the two you want (after the
prerequisite check); piped or non-interactive runs install globally. The per-provider
installers never ask, because `beerfac_update` runs them unattended.

The skills' own commands are written with the folder they were installed into: a project
install runs the project's copy, and a custom `CLAUDE_HOME`/`AGENTS_HOME`/`ANTIGRAVITY_HOME` is named in the
text instead of `~/.claude`/`~/.agents`/`~/.gemini/config`. A project install never writes into your home
folder. The folder must already exist; commit or git-ignore the `.claude/skills` and
`.agents/skills` folders as you prefer. `.agents/skills` is the repository folder the
Codex documentation lists, and Antigravity reads the same folder as its workspace skills.
A project install writes a `.factory-provider` file into the skills folder naming the provider,
so a project's `.agents/skills` holds the Codex or the Antigravity copy, never both: the
installer refuses the other one (a `beerfac_*` copy without the file counts as Codex) until
`./uninstall.sh --project <dir>` has removed it. `install.sh --project` installs Claude and
Codex; Antigravity keeps using its global install there.

### Codex: `~/.agents/skills`, not `~/.codex/skills`

The Codex documentation lists `~/.agents/skills` as the user-level skills folder, and the Codex
installer writes there. Earlier versions of this installer used `~/.codex/skills`; Codex
(checked with 0.167.0) still reads that folder too, so a machine with both would list every skill
twice. After the first install into the new folder, `install.sh` and `check-setup.sh` point out
leftovers in `~/.codex/skills`, and `./uninstall.sh` removes them. `CODEX_HOME` still
moves Codex's own configuration (`config.toml`, sessions), but no longer where the skills go;
use `AGENTS_HOME` for that. If `~/.agents/skills` is a symlink to `~/.codex/skills`, both names
reach one directory and nothing is duplicated.

## Codex

From the repository root:

```bash
./scripts/install-codex.sh
```

This copies the bundled skills into:

```text
~/.agents/skills/
```

## Antigravity (optional)

From the repository root:

```bash
./scripts/install-antigravity.sh
```

This copies the bundled skills into the global folder the Antigravity documentation lists
(App, CLI and IDE):

```text
~/.gemini/config/skills/
```

`ANTIGRAVITY_HOME` moves it to `$ANTIGRAVITY_HOME/skills`; it is this installer's own
override, not an Antigravity setting. `--project <dir>` installs into `<dir>/.agents/skills`,
only in a project without the Codex copy (see above). Antigravity reads at most 800 lines or
46,080 bytes of a file in one view and cuts a preloaded `SKILL.md` body at 24,000 bytes;
`validate.sh` fails on the first and warns on the second.

## Claude

From the repository root:

```bash
./scripts/install-claude.sh
```

This copies the bundled skills into:

```text
~/.claude/skills/
```

For a disposable installation check, use temporary destinations:

```bash
test_install_root="$(mktemp -d)"
env AGENTS_HOME="$test_install_root/codex" ./scripts/install-codex.sh
env CLAUDE_HOME="$test_install_root/claude" ./scripts/install-claude.sh
env ANTIGRAVITY_HOME="$test_install_root/antigravity" ./scripts/install-antigravity.sh
```

The same works with `--project <dir>` on a scratch folder. These commands do not change the live installed skills. A normal installation
still uses the explicit commands above and replaces matching installed folders.

## Platforms

The framework helpers run on Linux and macOS. They need bash >= 4.4, `git`, `gh` >= 2.40 or `glab` >= 1.53, `jq` >= 1.7 and Node.js >= 22 (an LTS line); where `timeout` is absent (stock macOS) also `perl`, which ships with macOS.

- **macOS**: `/bin/bash` is 3.2, which is too old. Install a current bash and put it before `/bin` on `PATH`
  (`factory` and the gates stop with this hint otherwise):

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

`./install.sh` offers both when missing, per user and without `sudo`:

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
`.env.local`, which `factory worktree` symlinks into every worktree.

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
- **Installed skills**, per provider (Antigravity only when the factory is installed there), compared with a fresh install of this
  checkout: skills changed or added since the last install, retired folders
  still installed, or no install at all. Other skills in those directories are
  ignored. Retired folders include the names from before every skill got the
  `beerfac_` prefix (`1_concept`, `chain`, ...) and the old `beer_` names: the next install removes them, so
  no skill is listed twice.

It exits 1 when anything needs fixing; `./install.sh`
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
./uninstall.sh
```

It lists the skill folders it found and asks before removing them: every
skill this repository ships (plus the retired ones, `RETIRED_SKILLS` in `scripts/requirements.sh`, which include the names from before the `beerfac_` prefix, unprefixed or with `beer_`) in
`~/.claude/skills/`, `~/.agents/skills/` and `~/.gemini/config/skills/` (or
`CLAUDE_HOME`/`AGENTS_HOME`/`ANTIGRAVITY_HOME`), and
the old `~/.codex/skills/` when it holds copies from an earlier installer. It
matches by name, so your other skills and the directories themselves stay.
`./uninstall.sh --project <dir>` does the same for `<dir>/.claude/skills`
and `<dir>/.agents/skills`, with their `.factory-provider` files.

Any answer but `y` (or a non-interactive stdin) keeps them. Claude Code,
Codex, the toolchain, the Sonar CLIs, and helper copies already synced into projects
(`factory sync`) are not touched.

## Notes

The core pipeline (steps 0 to 8) is one installation unit. Both installers copy every
skill folder and the runner; there is no per-skill selection and no dependency
resolution. Every skill calls the `factory` command in `beerfac_factory`, and the
early skills lean on the shared helpers in `beerfac_4-dev`. Copying single folders by hand is unsupported unless
you also copy the folders they document as dependencies.

Framework helpers in a project are versioned snapshots of the installed skills.
P0 and every implementation start/resume run the installed synchronizer before
workers start:

```bash
bash ~/.agents/skills/beerfac_factory/scripts/factory sync
# Claude: bash ~/.claude/skills/beerfac_factory/scripts/factory sync
# Antigravity: bash ~/.gemini/config/skills/beerfac_factory/scripts/factory sync
```

Run from the PROJ worktree root, or pass `--target /path/to/worktree`.
`--check` reports freshness without changing project files. The generated
`.factory-helpers.json` records installed-source and project-file hashes;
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
- The `beerfac_update` skill does this from inside a session: it checks out `main` (or a given branch or tag) in your factory checkout, pulls it, shows which installed skills change, and runs that checkout's installer for the current provider. It finds the checkout through the `beerfac.env` link and stops when the checkout has uncommitted changes.
- The installed folders are copies, not Git repositories. To update another
  machine, pull this factory repository there and run the installers
  again; do not try to push from `~/.claude/skills/`, `~/.agents/skills/` or `~/.gemini/config/skills/`.
- Re-running the installers also refreshes the shared P0/P8 worktree helper,
  the plan-consistency validator, and the provider-specific Wave Gate.
- The 0-to-8 core pipeline and its `beerfac_cross-review` mechanism are installed, along with the documented optional skills: `beerfac_factory` (the helper entry point every skill calls), `beerfac_bugfixing`, `beerfac_debt-collector_code`, `beerfac_debt-collector_design`, `beerfac_debt-collector_tests`, `beerfac_debt-collector_security`, `beerfac_setup`, `beerfac_sonar-cli`, `beerfac_supabase-local-dev`, `beerfac_update`, and `beerfac_4-dev-one_shot`, `beerfac_vibecoder`.
- `CLAUDE.md` is not installed as a skill. It is a repo-level pointer file only.

## Updating an existing PROJ for the optimized gates

Refresh before starting/resuming implementation, with workers and gates stopped.
The helper inventory includes the `factory` dispatcher and the helpers behind
`factory quality`, `factory gate wave` and `factory quality seal`. Commit the synchronized helper set and manifest
together. If repository-wide lint includes generated framework scripts, extend
its existing exclusions for newly introduced helpers using the P0 preflight
inventory; syncing files alone does not change lint configuration.

Build/coverage reuse is opt-in. Declare real output paths in `build_artifacts`
and, for separate coverage, `coverage_cmd` plus `coverage_artifacts`. The
configured `sonar_cmd` must then scan without running coverage again. Do not
also declare the same coverage command as a quality-phase test. Projects without
these options continue running their existing commands without artifact reuse.

Old markdown-only PROJ gate statuses cannot satisfy the new proof checker.
Generate current evidence through `factory quality`; do not fabricate or
copy success records from an earlier run. The [execution guide](implementing-skill.md#proj-quality-gate)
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
  the framework checkout used to run `factory render report` for matching
  stop/morning reports.
- Browser regressions with filtered selection can add `selection_check_cmd`:
  a read-only discovery command using the real selector and printing a positive
  supported test count. It runs before AC verification. Existing suites need
  no automatic file split; files above 800 lines receive an advisory warning.
- `factory worktree with-shared-lock` remains exclusive. Opt into `--shared` only
  after proving fixture/actor isolation, using the same lock path in all
  worktrees. Migrations, resets and global changes remain exclusive.
  Auth-consuming gate commands still hold an exclusive outer lock over the
  command; switching an inner helper to shared mode does not shorten that hold.
- Give lock acquisition an explicit `--timeout` that fits inside the enclosing
  process timeout together with the command's execution budget. Preserve exit
  73 and stderr through project wrappers. The gate also recognizes the helper's
  `FACTORY_LOCK_TIMEOUT` marker when a wrapper changes the failure exit code.

Any helper/config/test commit changes HEAD and invalidates AC cache reuse;
config changes also change the complete gate-config fingerprint. Preserve
historical certificates as historical evidence. A deliberate test split updates
plan, command and route mappings together and requires fresh affected checks.
For fixture isolation, browser lifecycle and incremental parallelism, follow the
[execution reference](../skills/beerfac_4-dev/references/worker-lifecycle.md#reduce-verification-cost-before-increasing-concurrency).

### Development workers

For a development session export `FACTORY_DEV_WRITER` and `FACTORY_DEV_REVIEWER` in the launching shell. Select independent sessions using installed CLIs or executable adapters as described in [development](implementing-skill.md). These are process options. Hosted delivery also requires explicit `FACTORY_DEV_PUBLISH` for that launch. Leave it unset for local work. Upgrade removes the five retired Beer Factory development folders. Keep the original version available until active legacy projects finish.
