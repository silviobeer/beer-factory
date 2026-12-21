#!/usr/bin/env bash
# factory-env.sh — the developer's factory settings: the projects and docs folders and the repository host.
#
# Sourced by the helpers that need them (`load_factory_env`, `factory_projects_root`), or
# run as `factory config [KEY]` to print the resolved settings (KEY: only that value), `factory config set KEY VALUE`
# and `factory config unset KEY` to edit one in the .env, and as
# `factory projects` to print the projects folder and `factory mode` to print which of the two modes applies here.
#
# The projects folder holds one folder per PROJ (`PROJ-<X>-<theme>/`) plus the shared
# `_clarification/`, `intake/<repo>/`, … — every artifact the skills write. It is FACTORY_PROJECTS_DIR in
# every repo and folder a helper runs in; only when no folder is configured at all it is `specs` in the current repo.
#
# The settings live in the gitignored `.env` of the developer's factory checkout
# (template: `.env.example`). A global install links it as
# ${CLAUDE_HOME:-~/.claude}/factory.env, ${AGENTS_HOME:-~/.agents}/factory.env and
# ${ANTIGRAVITY_HOME:-~/.gemini/config}/factory.env (next to Antigravity's skills/),
# so the installed skills and synced project copies find it on any machine;
# FACTORY_ENV=<file> uses that file only (/dev/null: no settings, as the tests do). Only the keys below are read, and a
# variable already set in the environment wins over the file. A leading ~/ is
# expanded. FACTORY_WORKSPACE_DIR is the top folder of a multi-repo workspace (where WORKSPACE.md goes); unset,
# it is the folder holding the checkout (the parent of the .env's real folder). Every other relative *_DIR is
# resolved against the workspace, a relative FACTORY_WORKSPACE_DIR against the folder holding the checkout.
#
# FACTORY_FORGE (github | gitlab): the host the delivery talks to (gh or glab); unset: taken from the host of `origin`.
FACTORY_SETTINGS="FACTORY_FORGE FACTORY_WORKSPACE_DIR FACTORY_PROJECTS_DIR FACTORY_DOCS_DIR"

_factory_is_setting() {
  local s
  for s in $FACTORY_SETTINGS; do [ "$s" = "$1" ] && return 0; done
  return 1
}

factory_env_file() {
  local file
  if [ -n "${FACTORY_ENV+set}" ]; then # set: only that file; not a file (e.g. /dev/null) means no settings
    if [ -f "$FACTORY_ENV" ]; then echo "$FACTORY_ENV"; return 0; fi
    return 1
  fi
  for file in "${CLAUDE_HOME:-$HOME/.claude}/factory.env" "${AGENTS_HOME:-$HOME/.agents}/factory.env" "${ANTIGRAVITY_HOME:-$HOME/.gemini/config}/factory.env"; do
    if [ -f "$file" ]; then echo "$file"; return 0; fi
  done
  return 1
}

# factory_env_target: the real .env behind the link a global install made (the file itself when it is no link).
factory_env_target() {
  local file real
  file="$(factory_env_file)" || return 1
  real="$file"
  if [ -L "$real" ]; then
    real="$(readlink "$file")"
    case "$real" in /*) ;; *) real="$(dirname "$file")/$real" ;; esac
  fi
  printf '%s\n' "$real"
}

# _factory_env_read FILE: print `KEY=value` for each setting in FILE (quotes stripped, ~/ expanded, last one wins).
_factory_env_read() {
  local line key value
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in ''|'#'*) continue ;; *=*) ;; *) continue ;; esac
    key="${line%%=*}"; value="${line#*=}"
    _factory_is_setting "$key" || continue
    value="${value%\"}"; value="${value#\"}"; value="${value%\'}"; value="${value#\'}"
    case "$value" in "~/"*) value="$HOME/${value#\~/}" ;; esac
    printf '%s=%s\n' "$key" "$value"
  done <"$1"
}

# _factory_abs BASE DIR: DIR made absolute against BASE (unchanged when absolute, empty or BASE is empty).
_factory_abs() {
  case "$2" in ""|/*) printf '%s\n' "$2" ;; *) if [ -n "$1" ]; then local v="$1/${2#./}"; printf '%s\n' "${v%/.}"; else printf '%s\n' "$2"; fi ;; esac
}

# load_factory_env: export the settings (a variable already set in the environment wins).
load_factory_env() {
  local file real checkout_parent ws entry key value env_locked=" "
  file="$(factory_env_file)" || return 0
  real="$(factory_env_target)"
  checkout_parent="$(cd "$(dirname "$real")/.." 2>/dev/null && pwd)" || checkout_parent=""
  for key in $FACTORY_SETTINGS; do
    [ -z "${!key:-}" ] || env_locked+="$key "
  done
  # the workspace first: every other relative folder resolves against it
  ws="${FACTORY_WORKSPACE_DIR:-}"
  if [ -z "$ws" ]; then
    ws="$(_factory_env_read "$file" | awk '/^FACTORY_WORKSPACE_DIR=./ { v=substr($0, 23) } END { print v }')"
    ws="$(_factory_abs "$checkout_parent" "$ws")"
    [ ! -d "$ws" ] || ws="$(cd "$ws" && pwd)" # ../ collapsed, for the paths printed and WORKSPACE.md
    [ -z "$ws" ] || export FACTORY_WORKSPACE_DIR="$ws"
  fi
  [ -n "$ws" ] || ws="$checkout_parent"
  while IFS= read -r entry; do
    key="${entry%%=*}"; value="${entry#*=}"
    [ "$key" = FACTORY_WORKSPACE_DIR ] && continue
    case "$env_locked" in *" $key "*) continue ;; esac
    case "$key" in *_DIR) value="$(_factory_abs "$ws" "$value")" ;; esac
    [ -n "$value" ] && export "$key=$value"
  done < <(_factory_env_read "$file")
}

# The projects folder for the scripts: FACTORY_PROJECTS_DIR (absolute once loaded), else
# `specs`, relative to the repo root the scripts run in. Call load_factory_env first.
factory_projects_root() {
  printf '%s\n' "${FACTORY_PROJECTS_DIR:-specs}"
}

# The top folder of a multi-repo workspace, where it keeps its WORKSPACE.md: FACTORY_WORKSPACE_DIR, else the
# folder holding the factory checkout (the parent of the .env's real folder). Empty when there is neither.
# Call load_factory_env first.
factory_base_dir() {
  local real
  if [ -n "${FACTORY_WORKSPACE_DIR:-}" ]; then printf '%s\n' "${FACTORY_WORKSPACE_DIR%/}"; return 0; fi
  real="$(factory_env_target)" || return 0
  (cd "$(dirname "$real")/.." 2>/dev/null && pwd) || true
}

# _factory_ws_name BASE DIR: how WORKSPACE.md names a folder: its name inside the workspace, else its full path.
_factory_ws_name() {
  case "${2%/}" in "${1%/}"/*) printf '%s\n' "${2#"${1%/}"/}" ;; *) printf '%s\n' "$2" ;; esac
}

# factory config set KEY VALUE | factory config unset KEY: edit one setting in the developer's .env, in place (the
# checkout's file behind the link, never the link). set replaces the active line, else fills a commented-out
# `# KEY=` line, else appends; unset comments every active line out. Other lines and comments stay as they are.
factory_config_write() {
  local action="$1" key="${2:-}" value="${3:-}" real
  if [ "$action" = set ]; then [ $# -eq 3 ] && [ -n "$value" ] || { echo "Usage: factory config set KEY VALUE" >&2; return 64; }
  else [ $# -eq 2 ] || { echo "Usage: factory config unset KEY" >&2; return 64; }; fi
  _factory_is_setting "$key" || { echo "factory config $action: unknown setting '$key' (known: $FACTORY_SETTINGS)" >&2; return 64; }
  case "$value" in *$'\n'*|*$'\r'*) echo "factory config set: the value must be one line" >&2; return 64 ;; esac
  real="$(factory_env_target)" && [ -f "$real" ] \
    || { echo "factory config $action: no factory .env found; run ./install.sh in your factory checkout first" >&2; return 1; }
  (
    local tmp line done=0
    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT
    while IFS= read -r line || [ -n "$line" ]; do
      case "$line" in
        "$key="*)
          if [ "$action" = unset ]; then printf '# %s\n' "$line"
          elif [ "$done" = 0 ]; then printf '%s=%s\n' "$key" "$value"; done=1
          fi ;; # a second active line of the key is dropped: one value per key
        "# $key="*|"#$key="*)
          if [ "$action" = set ] && [ "$done" = 0 ] && ! grep -q "^$key=" "$real"; then printf '%s=%s\n' "$key" "$value"; done=1
          else printf '%s\n' "$line"; fi ;;
        *) printf '%s\n' "$line" ;;
      esac
    done <"$real" >"$tmp"
    [ "$action" = unset ] || [ "$done" = 1 ] || printf '%s=%s\n' "$key" "$value" >>"$tmp"
    cat "$tmp" >"$real" # write through: keeps the file, its mode and every link to it
  ) || return $?
  if [ "$action" = set ]; then echo "set $key=$value in $real"; else echo "unset $key in $real"; fi
  [ -z "${!key:-}" ] || echo "note: $key is also set in your shell (${!key}); the shell wins until you unset it there" >&2
}

# factory workspace init [--force]: write WORKSPACE.md (and, where missing, AGENTS.md and CLAUDE.md pointers)
# into the base folder, so the multi-repo workspace is recognisable from its top folder.
factory_workspace_init() {
  local force="${1:-}" base marker='<!-- beer-factory:workspace -->' file name env_target factory_dir="factory"
  [ -n "${FACTORY_PROJECTS_DIR:-}" ] || { echo "factory workspace: FACTORY_PROJECTS_DIR is not set; this is single-repo mode, there is no workspace to mark (docs/modes.md)" >&2; return 1; }
  base="$(factory_base_dir)"
  [ -n "$base" ] || { echo "factory workspace: no factory .env found; run ./install.sh in your factory checkout first" >&2; return 1; }
  [ -d "$base" ] || { echo "factory workspace: the workspace folder $base does not exist (FACTORY_WORKSPACE_DIR); create it first" >&2; return 1; }
  file="$base/WORKSPACE.md"
  if [ -e "$file" ] && ! grep -qF "$marker" "$file" && [ "$force" != --force ]; then
    echo "factory workspace: $file exists and was not written by this command; pass --force to replace it" >&2; return 1
  fi
  if env_target="$(factory_env_target 2>/dev/null)" && [ -n "$env_target" ]; then
    factory_dir="$(cd "$(dirname "$env_target")" 2>/dev/null && pwd || echo factory)"
  fi
  {
    echo "$marker"
    echo "# Multi-repo workspace"
    echo
    echo "This folder is a **multi-repo** workspace of the beer factory: the artifacts of every PROJ"
    echo "(concepts, PRDs, plans, \`state.json\`, findings) live in \`factory-projects\`, never inside a code repo,"
    echo "and the current state of the product lives in the \`docs\` repo. Each folder below is its own git repository."
    echo
    echo "| Folder | Role |"
    echo "|---|---|"
    printf '| `%s` | %s |\n' "$(_factory_ws_name "$base" "$FACTORY_PROJECTS_DIR")" "projects: one \`PROJ-<X>-<theme>/\` folder per PROJ, with its specs and prototypes (\`FACTORY_PROJECTS_DIR\`)"
    [ -z "${FACTORY_DOCS_DIR:-}" ] || printf '| `%s` | %s |\n' "$(_factory_ws_name "$base" "$FACTORY_DOCS_DIR")" "system docs: source of truth for the current state of the product (\`FACTORY_DOCS_DIR\`)"
    printf '| `%s` | %s |\n' "$(_factory_ws_name "$base" "$factory_dir")" "the skills and their scripts"
    echo
    echo "Working here:"
    echo
    echo "- Run \`factory mode\` (\`bash scripts/factory mode\` in a synced repo, or \`bash <skills-home>/beerfac_factory/scripts/factory mode\`) in any repo to see whether it runs multi-repo"
    echo "  (artifacts in \`factory-projects\`) or single-repo (artifacts in its own \`specs/\`), and why."
    echo "- Commit PROJ artifacts in \`factory-projects\` (\`git -C <projects> …\`), code in the code repo."
    echo "- \`FACTORY_PROJECTS_DIR\` applies in every repo you run the factory in; the code repos sit next to these folders."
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
  case "${1:-}" in set|unset) factory_config_write "$@"; exit $? ;; esac # before loading: the shell's own value, if any
  shell_projects_set="${FACTORY_PROJECTS_DIR:-}"
  load_factory_env
  if [ "${1:-}" = projects ]; then # absolute, for the skills' text and the developer
    [ $# -eq 1 ] || { echo "factory projects: unknown action '$2' (pull, next, list; without one: print the projects folder)" >&2; exit 64; }
    root="$(factory_projects_root)"
    case "$root" in /*) ;; *) root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)/$root" ;; esac
    printf '%s\n' "$root"
    exit 0
  fi
  if [ "${1:-}" = workspace ]; then
    [ $# -le 2 ] || { echo "Usage: factory workspace init [--force]" >&2; exit 64; }
    case "${2:-}" in ""|--force) factory_workspace_init "${2:-}"; exit $? ;; *) echo "Usage: factory workspace init [--force]" >&2; exit 64 ;; esac # the dispatcher consumed "init"
  fi
  if [ "${1:-}" = mode ]; then # which of the two modes the current repo runs in, and why
    [ $# -eq 1 ] || { echo "Usage: factory mode" >&2; exit 64; }
    if [ -n "${FACTORY_PROJECTS_DIR:-}" ]; then
      echo "mode: multi-repo"
      echo "projects: $(factory_projects_root)   (the factory-projects checkout; one PROJ-<X>-<theme>/ folder per PROJ)"
      echo "system docs: ${FACTORY_DOCS_DIR:-not set (FACTORY_DOCS_DIR)}   (read by intake, concept and architecture; intake writes each repo's map entry)"
      base="$(factory_base_dir)"
      if [ -n "$base" ] && [ -f "$base/WORKSPACE.md" ]; then echo "workspace: $base/WORKSPACE.md"
      else echo "workspace: not marked yet; run: factory workspace init   (writes WORKSPACE.md into ${base:-the folder above your factory checkout})"; fi
      if [ -n "$shell_projects_set" ]; then echo "why: FACTORY_PROJECTS_DIR is set in the shell, so it applies in every repo"
      else echo "why: FACTORY_PROJECTS_DIR is set in the factory .env, so it applies in every repo"; fi
    else
      echo "mode: single-repo"
      echo "projects: $(git rev-parse --show-toplevel 2>/dev/null || pwd)/specs   (specs/ in this repo; one PROJ-<X>-<theme>/ folder per PROJ)"
      echo "system docs: docs/ in this repo"
      if [ -z "$(factory_env_file 2>/dev/null || true)" ]; then echo "why: no factory .env, so nothing points at a factory-projects checkout"
      else echo "why: FACTORY_PROJECTS_DIR is not set; set it to the factory-projects checkout for multi-repo mode"; fi
    fi
    exit 0
  fi
  [ "${1:-}" = print ] && shift
  [ $# -le 1 ] || { echo "Usage: factory config [KEY]" >&2; exit 64; }
  if [ $# -gt 0 ]; then
    _factory_is_setting "$1" || { echo "factory config: unknown setting '$1' (known: $FACTORY_SETTINGS)" >&2; exit 64; }
    printf '%s\n' "${!1:-}"
    exit 0
  fi
  echo "# file: $(factory_env_file || echo 'none (run ./install.sh in your factory checkout to create its .env)')"
  for key in $FACTORY_SETTINGS; do printf '%s=%s\n' "$key" "${!key:-}"; done
fi
