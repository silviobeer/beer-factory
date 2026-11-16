#!/usr/bin/env bash
# factory-env.sh — the developer's factory settings: the projects and docs folders and the upstream checkouts.
#
# Sourced by the helpers that need them (`load_factory_env`, `factory_projects_root`), or
# run as `chain config [KEY]` to print the resolved settings (KEY: only that value) and as
# `chain projects` to print the projects folder and `chain mode` to print which of the two modes applies here.
#
# The projects folder holds one folder per PROJ (`PROJ-<X>-<theme>/`) plus the shared
# `product-roadmap.md`, `_clarification/`, `intake/<repo>/`, … — every artifact the
# skills write. It is FACTORY_PROJECTS_DIR, or `specs` in the current repo when unset.
#
# The settings live in the gitignored `.env` of the developer's factory checkout
# (template: `.env.example`). A global install links it as
# ${CLAUDE_HOME:-~/.claude}/factory.env and ${AGENTS_HOME:-~/.agents}/factory.env,
# so the installed skills and synced project copies find it on any machine;
# FACTORY_ENV=<file> uses that file only (/dev/null: no settings, as the tests do). Only the keys below are read, and a
# variable already set in the environment wins over the file. A leading ~/ is
# expanded; a relative *_DIR is resolved against the folder holding the checkout
# (the parent of the .env's real folder), where your repos are siblings.
#
# The prototype hub reads four upstream checkouts (read only): FACTORY_WEB_APP_DIR, FACTORY_APP_WORKER_DIR,
# FACTORY_SERVER_APP_DIR and FACTORY_WEB_APP_LIBRARY_DIR. Loading them also exports the names the hub's host app reads
# (WEB_APP_DIR, APP_WORKER_DIR, SERVER_APP_DIR, WEB_APP_LIBRARY_DIR), unless those are already set.
#
# Which repos use FACTORY_PROJECTS_DIR: FACTORY_PROJECTS_REPOS lists them by name (the repo name of the
# `origin`: last path segment, without `.git`, any host, case-insensitive; space or comma separated).
# A helper run in a listed repo, or inside the FACTORY_PROJECTS_DIR checkout itself, writes its artifacts
# there; any other repo keeps the classic `specs/` in itself. Unset or empty: none.
# A FACTORY_PROJECTS_DIR set in the shell is used as is, in every repo.
# FACTORY_FORGE (github | gitlab): the host the delivery talks to (gh or glab); unset: taken from the host of `origin`.
FACTORY_SETTINGS="FACTORY_FORGE FACTORY_PROJECTS_DIR FACTORY_DOCS_DIR FACTORY_PROJECTS_REPOS FACTORY_WEB_APP_DIR FACTORY_APP_WORKER_DIR FACTORY_SERVER_APP_DIR FACTORY_WEB_APP_LIBRARY_DIR"

factory_env_file() {
  local file
  if [ -n "${FACTORY_ENV+set}" ]; then # set: only that file; not a file (e.g. /dev/null) means no settings
    if [ -f "$FACTORY_ENV" ]; then echo "$FACTORY_ENV"; return 0; fi
    return 1
  fi
  for file in "${CLAUDE_HOME:-$HOME/.claude}/factory.env" "${AGENTS_HOME:-$HOME/.agents}/factory.env"; do
    if [ -f "$file" ]; then echo "$file"; return 0; fi
  done
  return 1
}

# FACTORY_<X>_DIR for the four upstream checkouts becomes <X>_DIR, the name the hub's host app reads.
export_upstream_dirs() {
  if [ -z "${WEB_APP_DIR:-}" ] && [ -n "${FACTORY_WEB_APP_DIR:-}" ]; then export WEB_APP_DIR="$FACTORY_WEB_APP_DIR"; fi
  if [ -z "${APP_WORKER_DIR:-}" ] && [ -n "${FACTORY_APP_WORKER_DIR:-}" ]; then export APP_WORKER_DIR="$FACTORY_APP_WORKER_DIR"; fi
  if [ -z "${SERVER_APP_DIR:-}" ] && [ -n "${FACTORY_SERVER_APP_DIR:-}" ]; then export SERVER_APP_DIR="$FACTORY_SERVER_APP_DIR"; fi
  if [ -z "${WEB_APP_LIBRARY_DIR:-}" ] && [ -n "${FACTORY_WEB_APP_LIBRARY_DIR:-}" ]; then export WEB_APP_LIBRARY_DIR="$FACTORY_WEB_APP_LIBRARY_DIR"; fi
}

# bash 3.2 (stock macOS) safe: no ${var,,}; lower-casing goes through tr.
factory_lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# A setting's value with its built-in default (a key set empty in the .env stays empty).
factory_effective() {
  case "$1" in
    FACTORY_PROJECTS_REPOS) printf '%s\n' "${FACTORY_PROJECTS_REPOS-}" ;;
    *) printf '%s\n' "${!1:-}" ;;
  esac
}

# True when the current repo (or folder) writes its artifacts to FACTORY_PROJECTS_DIR.
factory_uses_projects_dir() {
  local url name entry root
  local -a entries
  root="$(cd "${FACTORY_PROJECTS_DIR:-/nonexistent}" 2>/dev/null && pwd -P)" || root=""
  case "$(pwd -P)/" in "$root"/*) [ -n "$root" ] && return 0 ;; esac
  url="$(git remote get-url origin 2>/dev/null)" || return 1
  url="${url%/}"; name="$(factory_lower "${url%.git}")"; name="${name##*[/:]}"
  [ -n "$name" ] || return 1
  IFS=' ' read -r -a entries <<<"$(factory_effective FACTORY_PROJECTS_REPOS | tr ',' ' ')" # words, never globs
  for entry in ${entries[@]+"${entries[@]}"}; do
    [ "$name" = "$(factory_lower "$entry")" ] && return 0
  done
  return 1
}

# load_factory_env [--raw]: export the settings; --raw keeps FACTORY_PROJECTS_DIR as configured
# (`chain config`), otherwise it is dropped where the current repo does not use it.
load_factory_env() {
  local raw="${1:-}" file real base line key value shell_projects="${FACTORY_PROJECTS_DIR:-}"
  file="$(factory_env_file)" || { export_upstream_dirs; return 0; }
  real="$file"
  if [ -L "$real" ]; then
    real="$(readlink "$file")"
    case "$real" in /*) ;; *) real="$(dirname "$file")/$real" ;; esac
  fi
  base="$(cd "$(dirname "$real")/.." 2>/dev/null && pwd)" || base=""
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    key="${line%%=*}"; value="${line#*=}"
    case " $FACTORY_SETTINGS " in *" $key "*) ;; *) continue ;; esac
    value="${value%\"}"; value="${value#\"}"; value="${value%\'}"; value="${value#\'}"
    case "$value" in "~/"*) value="$HOME/${value#\~/}" ;; esac
    case "$key:$value" in *_DIR:|*_DIR:/*) ;; *_DIR:*) [ -n "$base" ] && { value="$base/${value#./}"; value="${value%/.}"; } ;; esac
    [ -n "${!key:-}" ] && continue
    [ -n "$value" ] && export "$key=$value"
    # the repo list decides about FACTORY_PROJECTS_DIR below, whatever order the file has
    [ "$key" = FACTORY_PROJECTS_REPOS ] && printf -v "$key" '%s' "$value"
  done <"$file"
  export_upstream_dirs
  # Only the listed repos write to the projects folder; any other keeps its own specs/.
  if [ "$raw" != --raw ] && [ -z "$shell_projects" ] && [ -n "${FACTORY_PROJECTS_DIR:-}" ] && ! factory_uses_projects_dir; then
    unset FACTORY_PROJECTS_DIR
  fi
}

# The projects folder for the scripts: FACTORY_PROJECTS_DIR (absolute once loaded), else
# `specs`, relative to the repo root the scripts run in. Call load_factory_env first.
factory_projects_root() {
  printf '%s\n' "${FACTORY_PROJECTS_DIR:-specs}"
}

# The folder that holds the factory checkout and the repos it works with side by side (the parent of the
# .env's real folder): where a multi-repo workspace keeps its WORKSPACE.md. Empty when there is no .env.
factory_base_dir() {
  local file real
  file="$(factory_env_file)" || return 0
  real="$file"
  if [ -L "$real" ]; then
    real="$(readlink "$file")"
    case "$real" in /*) ;; *) real="$(dirname "$file")/$real" ;; esac
  fi
  (cd "$(dirname "$real")/.." 2>/dev/null && pwd) || true
}

# chain workspace init [--force]: write WORKSPACE.md (and, where missing, AGENTS.md and CLAUDE.md pointers)
# into the base folder, so the multi-repo workspace is recognisable from its top folder.
factory_workspace_init() {
  local force="${1:-}" base marker='<!-- beer-factory:workspace -->' file name entry
  [ -n "${FACTORY_PROJECTS_DIR:-}" ] || { echo "chain workspace: FACTORY_PROJECTS_DIR is not set; this is single-repo mode, there is no workspace to mark (docs/modes.md)" >&2; return 1; }
  base="$(factory_base_dir)"
  [ -n "$base" ] || { echo "chain workspace: no factory .env found; run ./scripts/install.sh in your factory checkout first" >&2; return 1; }
  file="$base/WORKSPACE.md"
  if [ -e "$file" ] && ! grep -qF "$marker" "$file" && [ "$force" != --force ]; then
    echo "chain workspace: $file exists and was not written by this command; pass --force to replace it" >&2; return 1
  fi
  {
    echo "$marker"
    echo "# Multi-repo workspace"
    echo
    echo "This folder is a **multi-repo** workspace of the beer factory skill chain: the artifacts of every PROJ"
    echo "(concepts, PRDs, plans, \`state.json\`, findings) live in \`factory-projects\`, never inside a code repo,"
    echo "and the current state of the product lives in the \`docs\` repo. Each folder below is its own git repository."
    echo
    echo "| Folder | Role |"
    echo "|---|---|"
    printf '| `%s` | %s |\n' "$(basename "$FACTORY_PROJECTS_DIR")" "projects: one \`PROJ-<X>-<theme>/\` folder per PROJ, with its specs and prototypes (\`FACTORY_PROJECTS_DIR\`)"
    [ -z "${FACTORY_DOCS_DIR:-}" ] || printf '| `%s` | %s |\n' "$(basename "$FACTORY_DOCS_DIR")" "system docs: source of truth for the current state of the product (\`FACTORY_DOCS_DIR\`)"
    printf '| `%s` | %s |\n' "$(basename "$(cd "$(dirname "$(factory_env_file)")" && pwd -P)" 2>/dev/null || echo factory)" "the skills and their scripts"
    for entry in $(printf '%s' "${FACTORY_PROJECTS_REPOS:-}" | tr ',' ' '); do
      printf '| `%s` | %s |\n' "$entry" "code repo: its PROJ artifacts go to \`factory-projects\`"
    done
    echo
    echo "Working here:"
    echo
    echo "- Run \`bash ~/.claude/skills/beer_chain/scripts/chain mode\` in any repo to see whether it runs multi-repo"
    echo "  (artifacts in \`factory-projects\`) or single-repo (artifacts in its own \`specs/\`), and why."
    echo "- Commit PROJ artifacts in \`factory-projects\` (\`git -C <projects> …\`), code in the code repo."
    echo "- A repo is part of this workspace when its name is in \`FACTORY_PROJECTS_REPOS\` of the factory \`.env\`."
    echo "- Settings: \`.env\` in the factory checkout; see its \`docs/modes.md\` and \`docs/installation.md\`."
  } >"$file"
  echo "wrote $file"
  for name in AGENTS.md CLAUDE.md; do
    if [ -e "$base/$name" ]; then echo "kept $base/$name (exists)"; continue; fi
    printf '# %s\n\nThis folder is a multi-repo workspace. Read [WORKSPACE.md](./WORKSPACE.md) before making changes.\n' "$([ "$name" = AGENTS.md ] && echo 'Agent instructions' || echo 'Claude Instructions')" >"$base/$name"
    echo "wrote $base/$name"
  done
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  set -euo pipefail
  shell_projects_set="${FACTORY_PROJECTS_DIR:-}"
  if [ "${1:-}" = projects ] || [ "${1:-}" = mode ]; then load_factory_env; else load_factory_env --raw; fi
  if [ "${1:-}" = projects ]; then # absolute, for the skills' text and the developer
    root="$(factory_projects_root)"
    case "$root" in /*) ;; *) root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)/$root" ;; esac
    printf '%s\n' "$root"
    exit 0
  fi
  if [ "${1:-}" = workspace ]; then
    case "${2:-}" in ""|--force) factory_workspace_init "${2:-}"; exit $? ;; *) echo "Usage: chain workspace init [--force]" >&2; exit 64 ;; esac # the dispatcher consumed "init"
  fi
  if [ "${1:-}" = mode ]; then # which of the two modes the current repo runs in, and why
    repo_name="$(git remote get-url origin 2>/dev/null | sed -e 's|/*$||' -e 's|\.git$||' -e 's|.*[/:]||' || true)"
    if [ -n "${FACTORY_PROJECTS_DIR:-}" ]; then
      echo "mode: multi-repo"
      echo "projects: $(factory_projects_root)   (the factory-projects checkout; one PROJ-<X>-<theme>/ folder per PROJ)"
      echo "system docs: ${FACTORY_DOCS_DIR:-not set (FACTORY_DOCS_DIR)}   (read by intake, concept and architecture)"
      base="$(factory_base_dir)"
      if [ -n "$base" ] && [ -f "$base/WORKSPACE.md" ]; then echo "workspace: $base/WORKSPACE.md"
      else echo "workspace: not marked yet; run: chain workspace init   (writes WORKSPACE.md into ${base:-the folder above your factory checkout})"; fi
      if [ -n "$shell_projects_set" ]; then echo "why: FACTORY_PROJECTS_DIR is set in the shell, so it applies in every repo"
      else echo "why: ${repo_name:-this folder} is the factory-projects checkout or is listed in FACTORY_PROJECTS_REPOS"; fi
    else
      echo "mode: single-repo"
      echo "projects: $(git rev-parse --show-toplevel 2>/dev/null || pwd)/specs   (specs/ in this repo; one PROJ-<X>-<theme>/ folder per PROJ)"
      echo "system docs: docs/ in this repo"
      if [ -z "$(factory_env_file 2>/dev/null || true)" ]; then echo "why: no factory .env, so nothing points at a factory-projects checkout"
      elif [ -z "$(FACTORY_PROJECTS_DIR= bash -c 'source "$1"; load_factory_env --raw; printf %s "${FACTORY_PROJECTS_DIR:-}"' _ "${BASH_SOURCE[0]}")" ]; then echo "why: FACTORY_PROJECTS_DIR is not set"
      else echo "why: ${repo_name:-this folder} is not listed in FACTORY_PROJECTS_REPOS"; fi
    fi
    exit 0
  fi
  [ "${1:-}" = print ] && shift
  if [ $# -gt 0 ]; then
    case " $FACTORY_SETTINGS " in *" $1 "*) ;; *) echo "chain config: unknown setting '$1' (known: $FACTORY_SETTINGS)" >&2; exit 64 ;; esac
    factory_effective "$1"
    exit 0
  fi
  echo "# file: $(factory_env_file || echo 'none (run ./scripts/install.sh in your factory checkout to create its .env)')"
  for key in $FACTORY_SETTINGS; do printf '%s=%s\n' "$key" "$(factory_effective "$key")"; done
fi
