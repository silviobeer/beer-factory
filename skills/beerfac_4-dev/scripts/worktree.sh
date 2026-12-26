#!/usr/bin/env bash
# worktree.sh — persistent PROJ worktree lifecycle + shared-resource lock.
#
# Usage:
#   worktree.sh prepare <proj-x> <theme>
#   worktree.sh locate <proj-x>
#   worktree.sh retain <proj-x> <theme> <reason>
#   worktree.sh cleanup <proj-x> <theme> --ci-verified-head <sha>
#   worktree.sh with-shared-lock [--shared] [--timeout <seconds>] -- <command...>
#
# `prepare` must run from the clean control checkout at the committed CP1
# HEAD. It creates or resumes the persistent sibling worktree, links only an
# ignored .env.local, installs dependencies from a lockfile, and records the
# topology through state.sh. `cleanup` is deliberately conservative: the
# final CI head, upstream head, branch, registration, and clean tree must all
# agree before the exact registered worktree is removed, and a worktree-local
# PROJ event log is first absorbed into the PROJ's log (factory log absorb).
# The PROJ branch is never deleted.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Usage:
  worktree.sh prepare <proj-x> <theme>
  worktree.sh locate <proj-x>
  worktree.sh retain <proj-x> <theme> <reason>
  worktree.sh cleanup <proj-x> <theme> --ci-verified-head <sha>
  worktree.sh with-shared-lock [--shared] [--timeout <seconds>] -- <command...>
  Default: exclusive. --shared: only for proven independent test data/readers.
Environment:
  FACTORY_WORKTREE_ROOT          parent directory for persistent worktrees
  FACTORY_SHARED_RESOURCE_LOCK  shared database/auth lock file override
  FACTORY_DEV_PORT              explicit recorded dev port override
  FACTORY_PROJ, FACTORY_THEME   with-shared-lock: report lock waits to that PROJ's event log
  FACTORY_LOG_LOCK_WAIT_MS      lock wait (ms) above which it is reported (default 1000; timeouts always)
Exit: 0 ok · 1 safety/precondition failure · 73 lock timeout · 64 usage
EOF
  exit 64
}

die() { echo "worktree.sh: $*" >&2; exit 1; }

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SELF_DIR/compat.sh"

resolve_script() { # <filename> <fallback-skill>
  local candidate
  for candidate in "$SELF_DIR/$1" "$SELF_DIR/../../$2/scripts/$1"; do
    if [ -f "$candidate" ]; then
      echo "$candidate"
      return 0
    fi
  done
  return 1
}

# The projects folder (factory-env.sh): FACTORY_PROJECTS_DIR from the factory .env, else specs/ in this repo.
if _factory_env="$(resolve_script factory-env.sh beerfac_factory)"; then
  source "$_factory_env"
  load_factory_env
fi
PROJECTS_ROOT="${FACTORY_PROJECTS_DIR:-specs}"
while [ "$PROJECTS_ROOT" != / ] && [ "${PROJECTS_ROOT%/}" != "$PROJECTS_ROOT" ]; do
  PROJECTS_ROOT="${PROJECTS_ROOT%/}"
done
case "$PROJECTS_ROOT" in
  /*) : ;;
  *)
    while [ "${PROJECTS_ROOT#./}" != "$PROJECTS_ROOT" ]; do
      PROJECTS_ROOT="${PROJECTS_ROOT#./}"
    done
    [ -n "$PROJECTS_ROOT" ] || PROJECTS_ROOT=.
    ;;
esac
proj_base() { # <checkout> <proj> <theme> — the PROJ folder as seen from that checkout
  case "$PROJECTS_ROOT" in
    /*) echo "$PROJECTS_ROOT/PROJ-$2-$3" ;;
    .) echo "$1/PROJ-$2-$3" ;;
    *) echo "$1/$PROJECTS_ROOT/PROJ-$2-$3" ;;
  esac
}

for required_command in git jq node awk sed unlink; do
  command -v "$required_command" >/dev/null 2>&1 \
    || die "required command '$required_command' is missing"
done

canonical_path() {
  abspath "$1"
}

# Uncommitted changes of a checkout, without the PROJ event logs (<projects>/PROJ-<X>-<theme>/logs/): telemetry that
# log.mjs appends at any time is never a code change (AGENTS.md: every clean-worktree check excludes logs/).
# <only-proj> (PROJ-<X>-<theme>, cleanup): exclude only that PROJ's log, which cleanup absorbs; any other PROJ's log in
# the worktree is a change that keeps the worktree, so no event is ever removed with it.
uncommitted_changes() {
  local status_out line path only="${2:-}" proj_prefix
  status_out="$(git -C "$1" status --porcelain=v1 --untracked-files=all)" || return 1
  case "$PROJECTS_ROOT" in
    /*|.) proj_prefix="" ;;
    *) proj_prefix="${PROJECTS_ROOT}/" ;;
  esac
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    path="${line:3}"
    # A rename or copy (old -> new) is never telemetry, even into logs/: its source is a code change.
    case "$path" in *" -> "*) printf '%s\n' "$line"; continue ;; esac
    path="${path#\"}"
    path="${path%\"}"
    if [ -n "$only" ]; then
      case "$PROJECTS_ROOT" in
        /*) : ;;
        *)
          case "$path" in "${proj_prefix}${only}/logs/events.jsonl") continue ;; esac
          ;;
      esac
    else
      case "$path" in
        PROJ-*/logs/events.jsonl|*/PROJ-*/logs/events.jsonl|PROJ-*/logs/.events.lock|PROJ-*/logs/.events.lock/*|*/PROJ-*/logs/.events.lock|*/PROJ-*/logs/.events.lock/*|PROJ-*/logs/.events.lock.stale-*|*/PROJ-*/logs/.events.lock.stale-*) continue ;;
      esac
    fi
    printf '%s\n' "$line"
  done <<<"$status_out"
}

git_common_dir() {
  local raw
  git rev-parse --show-toplevel >/dev/null 2>&1 || die "not inside a Git worktree"
  if raw="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && [ -n "$raw" ]; then
    canonical_path "$raw"
  else
    raw="$(git rev-parse --git-common-dir)"
    case "$raw" in
      /*) canonical_path "$raw" ;;
      *) canonical_path "$PWD/$raw" ;;
    esac
  fi
}

registered_path_for_branch() {
  local branch="$1" wt_list
  wt_list="$(git worktree list --porcelain)" || return 1
  awk -v want="refs/heads/$branch" '
    $1 == "worktree" { path = substr($0, 10) }
    $1 == "branch" && $2 == want { print path; exit }
  ' <<<"$wt_list"
}

registered_branch_for_path() {
  local want wt_list line cur_path=""
  want="$(canonical_path "$1")"
  wt_list="$(git worktree list --porcelain)" || return 1
  while IFS= read -r line; do
    case "$line" in
      worktree\ *) cur_path="$(canonical_path "${line#worktree }")" ;;
      branch\ refs/heads/*)
        if [ "$cur_path" = "$want" ]; then
          echo "${line#branch refs/heads/}"
          return 0
        fi
        ;;
      "") cur_path="" ;;
    esac
  done <<<"$wt_list"
}

state_recorded_worktree() { # proj theme — unique registered path carrying its own matching state metadata
  local proj="$1" theme="$2" wt_list paths path state recorded candidates=()
  wt_list="$(git worktree list --porcelain)" || return 1
  paths="$(awk '$1 == "worktree" { print substr($0, 10) }' <<<"$wt_list")"
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    path="$(canonical_path "$path")"
    [ -d "$path" ] || continue
    state="$(proj_base "$path" "$proj" "$theme")/state.json"
    [ -f "$state" ] || continue
    [ "$(jq -r '.proj // empty' "$state")" = "PROJ-${proj}" ] || continue
    [ "$(jq -r '.theme // empty' "$state")" = "$theme" ] || continue
    recorded="$(jq -r '.worktree.path // empty' "$state")"
    [ -n "$recorded" ] && [ "$(canonical_path "$recorded")" = "$path" ] || continue
    candidates+=("$path")
  done <<<"$paths"
  [ "${#candidates[@]}" -eq 1 ] || return 1
  echo "${candidates[0]}"
}

state_helper_for() {
  local worktree="$1"
  if [ -x "$worktree/scripts/state.sh" ]; then
    canonical_path "$worktree/scripts/state.sh"
    return
  fi
  [ -x "$SELF_DIR/state.sh" ] || die "state.sh not found in the worktree or beside worktree.sh"
  echo "$SELF_DIR/state.sh"
}

set_worktree_state() {
  local worktree="$1" proj="$2" theme="$3" path_expr="$4" value="$5" state_sh
  [ -d "$worktree" ] || die "worktree directory is missing: $worktree"
  state_sh="$(state_helper_for "$worktree")"
  (cd "$worktree" && "$state_sh" set "$proj" "$theme" "$path_expr" "$value" >/dev/null)
}

validate_port() { # <port> -> 0 if decimal integer 1..65535 without leading zeros
  case "$1" in
    ''|0*|*[!0-9]*) return 1 ;;
  esac
  [ "${#1}" -le 5 ] && [ "$1" -ge 1 ] && [ "$1" -le 65535 ]
}

detect_dev_port() {
  local worktree="$1" proj="$2" theme="$3" config url port
  if [ -n "${FACTORY_DEV_PORT:-}" ]; then
    validate_port "$FACTORY_DEV_PORT" || die "FACTORY_DEV_PORT must be an integer between 1 and 65535 without leading zeros"
    echo "$FACTORY_DEV_PORT"
    return
  fi
  config="$(plan_config "$worktree" "$proj" "$theme")"
  [ -f "$config" ] || { echo null; return; }
  url="$(jq -r '.frontend.dev_url // empty' "$config" 2>/dev/null || true)"
  [ -n "$url" ] || { echo null; return; }
  port="$(sed -nE \
    -e 's#^[A-Za-z][A-Za-z0-9+.-]*://([^/@]+@)?\[[^]]+\]:([0-9]+)([/?#].*)?$#\2#p' \
    -e 's#^[A-Za-z][A-Za-z0-9+.-]*://([^/@]+@)?[^/:?#[]+:([0-9]+)([/?#].*)?$#\2#p' <<<"$url")"
  if [ -z "$port" ]; then
    case "$url" in https://*) port=443 ;; http://*) port=80 ;; *) echo null; return ;; esac
  fi
  if validate_port "$port"; then echo "$port"; else echo null; fi
}

# Optional wave-gate-config.json keys (validated here again: this runs before the plan gate can be trusted by a resume):
#   app_root       relative directory holding package.json + lockfile (default ".")
#   worktree_links [{path,target}] git-ignored symlinks created after the install (e.g. prototype node_modules -> app/node_modules)
plan_config() {
  local plan_dir
  plan_dir="$(proj_base "$1" "$2" "$3")/3-4_plan"
  echo "$plan_dir/wave-gate-config.json"
}

safe_relpath() { # <label> <value> — repo-relative, no absolute path, no .. segment, no trailing slash
  case "$2" in
    ''|.|./*|*/.|*/./*|/*|*/|..|../*|*/..|*/../*) die "$1 must be a relative path without '..' or trailing '/': '$2'" ;;
  esac
}

app_root_of() { # <checkout> proj theme -> relative app dir, "." by default
  local config rel
  config="$(plan_config "$1" "$2" "$3")"
  rel="$(jq -r '.app_root // "."' "$config" 2>/dev/null)" || die "cannot read app_root from $config"
  while [ "$rel" != / ] && [ "${rel%/}" != "$rel" ]; do rel="${rel%/}"; done
  [ "$rel" = . ] || { safe_relpath app_root "$rel"; [ -d "$1/$rel" ] || die "app_root '$rel' is not a directory in $1"; }
  echo "$rel"
}

link_worktree_assets() { # worktree proj theme
  local worktree="$1" config links="" path target link dest
  config="$(plan_config "$worktree" "$2" "$3")"
  if [ -f "$config" ]; then
    links="$(jq -r '(.worktree_links // [])[] | [.path, .target] | @tsv' "$config")" || die "cannot read worktree_links from $config"
  fi
  while IFS=$'\t' read -r path target; do
    [ -n "$path" ] || continue
    safe_relpath "worktree_links.path" "$path"; safe_relpath "worktree_links.target" "$target"
    git -C "$worktree" check-ignore -q -- "$path" || die "worktree_links path '$path' must be git-ignored"
    [ -e "$worktree/$target" ] || die "worktree_links target '$target' does not exist in the worktree (install first)"
    [ -d "$(dirname "$worktree/$path")" ] || die "worktree_links parent of '$path' is missing"
    link="$(relpath "$(dirname "$worktree/$path")" "$worktree/$target")"
    dest="$worktree/$path"
    if [ -L "$dest" ]; then
      [ "$(readlink "$dest")" = "$link" ] || die "$path is a symlink to something else"
    else
      [ ! -e "$dest" ] || die "$path exists and is not the declared symlink"
      ln -s "$link" "$dest"
    fi
  done <<<"$links"
}

dependency_kind() {
  local root="$1" found=()
  [ -f "$root/pnpm-lock.yaml" ] && found+=(pnpm)
  { [ -f "$root/package-lock.json" ] || [ -f "$root/npm-shrinkwrap.json" ]; } && found+=(npm)
  [ -f "$root/yarn.lock" ] && found+=(yarn)
  { [ -f "$root/bun.lock" ] || [ -f "$root/bun.lockb" ]; } && found+=(bun)
  [ "${#found[@]}" -le 1 ] || die "multiple JavaScript lockfiles found (${found[*]}); cannot choose a reproducible installer"
  if [ "${#found[@]}" -eq 0 ]; then
    [ ! -f "$root/package.json" ] || die "package.json exists without a supported lockfile; refusing a non-reproducible dependency install"
    echo none
  else
    echo "${found[0]}"
  fi
}

install_dependencies() {
  local worktree="$1/$3" kind="$2" config="$4"
  [ ! -L "$worktree/node_modules" ] || die "$worktree/node_modules is a symlink; dependencies must stay isolated"
  case "$kind" in
    none) echo not_applicable ;;
    npm) (cd "$worktree" && resource_run "$config" dependency-install npm ci >&2) || return $?; echo installed ;;
    pnpm) (cd "$worktree" && resource_run "$config" dependency-install corepack pnpm install --frozen-lockfile >&2) || return $?; echo installed ;;
    yarn) (cd "$worktree" && resource_run "$config" dependency-install corepack yarn install --immutable >&2) || return $?; echo installed ;;
    bun) (cd "$worktree" && resource_run "$config" dependency-install bun install --frozen-lockfile >&2) || return $?; echo installed ;;
    *) die "internal error: unsupported dependency kind '$kind'" ;;
  esac
}

validate_env_source() {
  local control="$1"
  if [ -e "$control/.env.local" ] || [ -L "$control/.env.local" ]; then
    git -C "$control" check-ignore -q -- .env.local \
      || die "$control/.env.local exists but is not ignored by Git"
    echo linked
  elif [ -e "$control/.env.local.example" ] || [ -L "$control/.env.local.example" ]; then
    die "$control/.env.local is missing while .env.local.example exists; create the ignored local file before P0"
  else
    echo not_present
  fi
}

validate_wave_plan() {
  local control="$1" proj="$2" theme="$3" plan_dir validator
  plan_dir="$(proj_base "$control" "$proj" "$theme")/3-4_plan"
  [ -d "$plan_dir" ] || die "wave plan directory is missing (expected 3-4_plan/)"
  validator="$(resolve_script validate-wave-plan.mjs beerfac_4-dev)" \
    || die "validate-wave-plan.mjs is missing beside the setup worktree helper"
  node "$validator" "$plan_dir" || die "wave plan consistency validation failed"
}

link_env() {
  local control="$1" worktree="$2" status="$3" source existing
  if [ "$status" = not_present ]; then
    [ ! -e "$worktree/.env.local" ] && [ ! -L "$worktree/.env.local" ] \
      || die "$worktree/.env.local exists but the control checkout has no .env.local; refusing stale or unmanaged env state"
    return 0
  fi
  source="$control/.env.local"
  if [ -L "$worktree/.env.local" ]; then
    existing="$(readlink "$worktree/.env.local")"
    [ "$existing" = "$source" ] || die "$worktree/.env.local points to '$existing', expected '$source'"
  elif [ -e "$worktree/.env.local" ]; then
    die "$worktree/.env.local exists and is not the managed symlink"
  else
    ln -s "$source" "$worktree/.env.local"
  fi
}

hide_env_during_install() {
  local control="$1" worktree="$2" status="$3" existing
  if [ -L "$worktree/.env.local" ]; then
    existing="$(readlink "$worktree/.env.local")"
    [ "$status" = linked ] && [ "$existing" = "$control/.env.local" ] \
      || die "$worktree/.env.local is stale or unmanaged; refusing to expose it to dependency lifecycle scripts"
    unlink "$worktree/.env.local"
    echo hidden
  elif [ -e "$worktree/.env.local" ]; then
    die "$worktree/.env.local exists and is not the managed symlink"
  else
    echo absent
  fi
}

prepare() {
  [ $# -eq 2 ] || usage
  local proj="$1" theme="$2" branch raw_control control control_parent repo_name root target
  local app_root registered target_branch env_status dep_kind dep_status dep_rc env_hidden base_sha tag tag_sha dev_port metadata state control_lifecycle target_lifecycle changes
  branch="proj/PROJ-${proj}"
  raw_control="$(git rev-parse --show-toplevel 2>/dev/null)" || die "not inside the control checkout"
  control="$(canonical_path "$raw_control")"
  [ "$(canonical_path "$PWD")" = "$control" ] || die "prepare must run from the control checkout root: $control"
  changes="$(uncommitted_changes "$control")" || die "failed to inspect control checkout status"
  [ -z "$changes" ] || die "control checkout has uncommitted changes; commit or remove them before P0"
  base_sha="$(git -C "$control" rev-parse HEAD)"
  registered="$(registered_path_for_branch "$branch")"
  state="$(proj_base "$control" "$proj" "$theme")/state.json"
  [ -f "$state" ] || die "$state is missing; P0 requires a committed CP1 approval"
  control_lifecycle="$(jq -r 'if (.phase | type) == "string" and (.status | type) == "string" then .phase + ":" + .status else empty end' "$state" 2>/dev/null || true)"
  if [ -n "$registered" ] && case "$PROJECTS_ROOT" in /*) true ;; *) false ;; esac; then
    case "$control_lifecycle" in
      CP1:approved|P0:running|P0:blocked|P0:done) : ;;
      *) die "registered worktree already advanced to ${control_lifecycle:-unknown}; P0 prepare may not reset its lifecycle or cleanup evidence" ;;
    esac
  else
    [ "$control_lifecycle" = CP1:approved ] \
      || die "state at committed control HEAD is not CP1:approved"
  fi
  validate_wave_plan "$control" "$proj" "$theme" >&2
  env_status="$(validate_env_source "$control")"
  app_root="$(app_root_of "$control" "$proj" "$theme")"
  dep_kind="$(dependency_kind "$control/$app_root")"

  control_parent="$(dirname "$control")"
  repo_name="$(basename "$control")"
  root="${FACTORY_WORKTREE_ROOT:-$control_parent}"
  root="$(canonical_path "$root")"
  mkdir -p "$root"
  target="$(canonical_path "$root/${repo_name}-proj${proj}")"
  [ "$target" != "$control" ] || die "resolved worktree path equals the control checkout"

  # Validate the immutable base tag before creating a branch/worktree so a
  # conflict cannot leave a half-created topology behind.
  tag="proj-PROJ-${proj}-base"
  if git -C "$control" show-ref --verify --quiet "refs/tags/$tag"; then
    tag_sha="$(git -C "$control" rev-list -n 1 "$tag")"
    [ "$tag_sha" = "$base_sha" ] || die "tag $tag already points to $tag_sha, expected $base_sha"
  fi

  if [ -n "$registered" ]; then
    registered="$(canonical_path "$registered")"
    [ "$registered" = "$target" ] || die "$branch is already registered at $registered (expected $target)"
    [ -d "$target" ] || die "$branch registration points to missing path $target; run git worktree repair explicitly"
    state="$(proj_base "$target" "$proj" "$theme")/state.json"
    [ -f "$state" ] || die "$state is missing"
    target_lifecycle="$(jq -r 'if (.phase | type) == "string" and (.status | type) == "string" then .phase + ":" + .status else empty end' "$state" 2>/dev/null || true)"
    case "$target_lifecycle" in
      CP1:approved|P0:running|P0:blocked|P0:done) : ;;
      *) die "registered worktree already advanced to ${target_lifecycle:-unknown}; P0 prepare may not reset its lifecycle or cleanup evidence" ;;
    esac
  else
    if [ -e "$target" ] || [ -L "$target" ]; then
      target_branch="$(registered_branch_for_path "$target")"
      [ -z "$target_branch" ] || die "$target is already registered to $target_branch"
      die "target path $target already exists but is not the registered $branch worktree"
    fi
    if git -C "$control" show-ref --verify --quiet "refs/heads/$branch"; then
      [ "$(git -C "$control" rev-parse "$branch")" = "$base_sha" ] \
        || die "existing $branch is not at the committed CP1 HEAD $base_sha"
      git -C "$control" worktree add "$target" "$branch" >&2
    else
      git -C "$control" worktree add -b "$branch" "$target" "$base_sha" >&2
    fi
  fi

  if ! git -C "$control" show-ref --verify --quiet "refs/tags/$tag"; then
    git -C "$control" tag "$tag" "$base_sha"
  fi

  env_hidden="$(hide_env_during_install "$control" "$target" "$env_status")"
  set +e
  dep_status="$(install_dependencies "$target" "$dep_kind" "$app_root" "$(plan_config "$target" "$proj" "$theme")")"
  dep_rc=$?
  set -e
  if [ "$dep_rc" -ne 0 ]; then
    if [ "$env_hidden" = hidden ]; then
      ln -s "$control/.env.local" "$target/.env.local" \
        || die "dependency install failed and the validated env symlink could not be restored"
    fi
    echo "worktree.sh: reproducible dependency install failed with exit $dep_rc; managed env state restored" >&2
    return "$dep_rc"
  fi
  link_worktree_assets "$target" "$proj" "$theme"
  # Install before linking secrets: lifecycle/postinstall output can never
  # observe or print .env.local during dependency setup.
  link_env "$control" "$target" "$env_status"
  dev_port="$(detect_dev_port "$target" "$proj" "$theme")"
  metadata="$(jq -cn \
    --arg control "$control" --arg path "$target" --arg branch "$branch" \
    --arg env "$env_status" --arg dep "$dep_status" --argjson port "$dev_port" \
    '{control_path:$control,path:$path,branch:$branch,env_link_status:$env,database_mode:"shared",dev_port:$port,dependency_install:$dep,cleanup_status:"pending",cleanup_reason:null}')"
  set_worktree_state "$target" "$proj" "$theme" .worktree "$metadata"
  set_worktree_state "$target" "$proj" "$theme" .base_sha "\"$base_sha\""
  set_worktree_state "$target" "$proj" "$theme" .branch "\"$branch\""
  echo "$target"
}

locate() {
  [ $# -eq 1 ] || usage
  local branch path
  branch="proj/PROJ-$1"
  path="$(registered_path_for_branch "$branch")"
  [ -n "$path" ] || die "$branch has no registered worktree"
  canonical_path "$path"
}

retain_at() {
  local worktree="$1" proj="$2" theme="$3" reason="$4" state_sh lifecycle
  [ -d "$worktree" ] || die "worktree directory is missing: $worktree"
  # Apply the two values separately through the sole state writer. A retained
  # worktree remains intentionally dirty until delivery is resumed and sealed.
  set_worktree_state "$worktree" "$proj" "$theme" .worktree.cleanup_status '"retained"'
  set_worktree_state "$worktree" "$proj" "$theme" .worktree.cleanup_reason "$(jq -cn --arg r "$reason" '$r')"
  state_sh="$(state_helper_for "$worktree")"
  lifecycle="$(cd "$worktree" && "$state_sh" get "$proj" "$theme" '.phase + ":" + .status')"
  if [ "$lifecycle" = P8:done ]; then
    (cd "$worktree" && "$state_sh" transition "$proj" "$theme" P8 blocked --reason "worktree retained: $reason" >/dev/null)
  fi
  echo "worktree retained: $reason" >&2
  printf 'safe next action: resume P8 delivery for PROJ-%s/%s, reseal, push, and re-poll CI for the exact new HEAD before guarded cleanup\n' \
    "$proj" "$theme" >&2
}

retain_p8_fallback() { # proj theme reason [extra_dir] — mark retained when cleanup fails after P8:done without a resolved worktree
  local proj="$1" theme="$2" reason="$3" dir state lc
  for dir in "$PWD" "${4:-}"; do
    [ -n "$dir" ] && [ -d "$dir" ] || continue
    state="$(proj_base "$dir" "$proj" "$theme")/state.json"
    [ -f "$state" ] || continue
    lc="$(jq -r 'if (.phase | type) == "string" and (.status | type) == "string" then .phase + ":" + .status else empty end' "$state" 2>/dev/null || true)"
    if [ "$lc" = P8:done ]; then
      retain_at "$dir" "$proj" "$theme" "$reason"
      return 0
    fi
  done
  return 1
}

retain() {
  [ $# -eq 3 ] || usage
  local proj="$1" theme="$2" reason="$3" worktree
  worktree="$(registered_path_for_branch "proj/PROJ-${proj}")"
  [ -n "$worktree" ] || worktree="$(state_recorded_worktree "$proj" "$theme" || true)"
  [ -n "$worktree" ] || die "cannot identify one safe registered worktree whose state can be marked retained"
  worktree="$(canonical_path "$worktree")"
  [ -d "$worktree" ] || die "registered worktree directory is missing: $worktree"
  retain_at "$worktree" "$proj" "$theme" "$reason"
}

# The PROJ event log outlives the worktree. In a single-repo layout log.mjs writes it to the control checkout's copy
# of the PROJ folder (factory log path); a worktree-local logs/events.jsonl (the base commit's copy, an old or early
# write) is absorbed into that log (factory log absorb: missing events appended, idempotent) before the worktree goes.
# Multi-repo: the worktree's PROJ folder is the shared one, nothing to do. Returns 1 when the events cannot be secured.
absorb_worktree_log() { # worktree proj theme
  local worktree="$1" proj="$2" theme="$3" file factory canonical
  file="$(proj_base "$worktree" "$proj" "$theme")/logs/events.jsonl"
  [ -e "$file" ] || [ -L "$file" ] || return 0
  factory="$(resolve_script factory beerfac_factory)" \
    || { echo "worktree.sh: factory dispatcher not found; cannot absorb $file" >&2; return 1; }
  canonical="$(cd "$worktree" && bash "$factory" log path "$proj" "$theme" </dev/null)" && [ -n "$canonical" ] || return 1
  [ "$(canonical_path "$canonical")" != "$(canonical_path "$file")" ] || {
    case "$PROJECTS_ROOT" in /*) return 0 ;; esac # the shared projects folder: the file is the log
    echo "worktree.sh: the PROJ event log resolves inside the worktree ($file)" >&2; return 1
  }
  case "$(canonical_path "$canonical")/" in "$worktree"/*)
    echo "worktree.sh: the PROJ event log resolves inside the worktree ($canonical)" >&2; return 1 ;;
  esac
  (cd "$worktree" && bash "$factory" log absorb "$proj" "$theme" --from "$file" </dev/null >/dev/null)
}

cleanup() {
  [ $# -eq 4 ] && [ "$3" = "--ci-verified-head" ] || usage
  local proj="$1" theme="$2" ci_head="$4" branch worktree state control recorded_path head cur_branch upstream upstream_ref remote merge_ref remote_branch pr_number pr_ref pr_state changes
  branch="proj/PROJ-${proj}"
  case "$ci_head" in
    ''|*[!0-9a-fA-F]*)
      worktree="$(registered_path_for_branch "$branch" || true)"
      [ -n "$worktree" ] || worktree="$(state_recorded_worktree "$proj" "$theme" || true)"
      retain_p8_fallback "$proj" "$theme" "--ci-verified-head must be a full commit SHA" "${worktree:-}" || true
      die "--ci-verified-head must be a full commit SHA"
      ;;
  esac
  if [ "${#ci_head}" -lt 40 ]; then
    worktree="$(registered_path_for_branch "$branch" || true)"
    [ -n "$worktree" ] || worktree="$(state_recorded_worktree "$proj" "$theme" || true)"
    retain_p8_fallback "$proj" "$theme" "--ci-verified-head must be a full commit SHA" "${worktree:-}" || true
    die "--ci-verified-head must be a full commit SHA"
  fi
  worktree="$(registered_path_for_branch "$branch")"
  if [ -z "$worktree" ]; then
    worktree="$(state_recorded_worktree "$proj" "$theme" || true)"
    if [ -n "$worktree" ]; then
      worktree="$(canonical_path "$worktree")"
      retain_at "$worktree" "$proj" "$theme" "proj branch is not registered to its recorded worktree (detached or conflicting registration)"
      return 1
    fi
    retain_p8_fallback "$proj" "$theme" "$branch has no registered worktree and no unique state-recorded worktree can be identified safely" || true
    die "$branch has no registered worktree and no unique state-recorded worktree can be identified safely"
  fi
  worktree="$(canonical_path "$worktree")"
  if [ ! -d "$worktree" ]; then
    retain_p8_fallback "$proj" "$theme" "$branch is registered at missing path $worktree" || true
    die "$branch is registered at missing path $worktree"
  fi
  state="$(proj_base "$worktree" "$proj" "$theme")/state.json"
  if [ ! -f "$state" ]; then
    retain_p8_fallback "$proj" "$theme" "$state missing" || true
    die "$state missing"
  fi
  control="$(jq -r '.worktree.control_path // empty' "$state")"
  [ -n "$control" ] && [ -d "$control" ] || { retain_at "$worktree" "$proj" "$theme" "control checkout recorded in state is missing"; return 1; }
  control="$(canonical_path "$control")"
  recorded_path="$(jq -r '.worktree.path // empty' "$state")"
  [ -n "$recorded_path" ] && [ "$(canonical_path "$recorded_path")" = "$worktree" ] \
    || { retain_at "$worktree" "$proj" "$theme" "registered path does not match state.worktree.path"; return 1; }
  [ "$(jq -r '.worktree.branch // empty' "$state")" = "$branch" ] \
    || { retain_at "$worktree" "$proj" "$theme" "registered branch does not match state.worktree.branch"; return 1; }
  cur_branch="$(git -C "$worktree" branch --show-current 2>/dev/null || true)"
  [ "$cur_branch" = "$branch" ] \
    || { retain_at "$worktree" "$proj" "$theme" "worktree is not on $branch"; return 1; }
  [ "$(jq -r '.phase + ":" + .status' "$state")" = "P8:done" ] \
    || { retain_at "$worktree" "$proj" "$theme" "state is not P8:done"; return 1; }
  [ "$(jq -r '.pr.ci // empty' "$state")" = green ] \
    || { retain_at "$worktree" "$proj" "$theme" "state does not record final CI as green"; return 1; }
  [ "$(jq -r '.worktree.cleanup_status // empty' "$state")" = removed ] \
    || { retain_at "$worktree" "$proj" "$theme" "cleanup was not sealed as removed in the final P8 commit"; return 1; }
  head="$(git -C "$worktree" rev-parse HEAD 2>/dev/null || true)"
  [ -n "$head" ] && [ "$head" = "$ci_head" ] \
    || { retain_at "$worktree" "$proj" "$theme" "final CI verified $ci_head but worktree HEAD is $head"; return 1; }
  upstream_ref="$(git -C "$worktree" rev-parse --symbolic-full-name '@{upstream}' 2>/dev/null || true)"
  remote="$(git -C "$worktree" config --get "branch.${branch}.remote" 2>/dev/null || true)"
  merge_ref="$(git -C "$worktree" config --get "branch.${branch}.merge" 2>/dev/null || true)"
  [ -n "$upstream_ref" ] && [ -n "$remote" ] && [ "$remote" != . ] \
    && [ -n "$merge_ref" ] && [[ "$upstream_ref" == refs/remotes/* ]] \
    || { retain_at "$worktree" "$proj" "$theme" "PROJ branch has no remote-tracking upstream"; return 1; }
  remote_branch="${merge_ref#refs/heads/}"
  [ "$remote_branch" != "$merge_ref" ] \
    || { retain_at "$worktree" "$proj" "$theme" "upstream merge ref is not a remote branch"; return 1; }
  if ! git -C "$worktree" fetch --quiet "$remote" "$merge_ref"; then
    retain_at "$worktree" "$proj" "$theme" "could not fetch authoritative upstream $remote/$remote_branch"
    return 1
  fi
  # An explicit-ref fetch updates FETCH_HEAD even when the local remote-
  # tracking ref is stale or the fetch refspec does not update it. Compare
  # the authoritative fetched commit, not @{upstream}'s cached local value.
  upstream="$(git -C "$worktree" rev-parse FETCH_HEAD 2>/dev/null || true)"
  [ -n "$upstream" ] \
    || { retain_at "$worktree" "$proj" "$theme" "PROJ branch has no upstream"; return 1; }
  [ "$upstream" = "$head" ] \
    || { retain_at "$worktree" "$proj" "$theme" "upstream $upstream does not match local HEAD $head"; return 1; }
  if ! changes="$(uncommitted_changes "$worktree" "PROJ-${proj}-${theme}")"; then
    retain_at "$worktree" "$proj" "$theme" "could not inspect worktree git status"
    return 1
  fi
  if [ -n "$changes" ]; then # the PROJ event log is absorbed below, never part of this check
    retain_at "$worktree" "$proj" "$theme" "worktree has tracked or untracked changes"
    return 1
  fi
  pr_number="$(jq -r '.pr.number // empty' "$state")"
  [ -n "$pr_number" ] \
    || { retain_at "$worktree" "$proj" "$theme" "state.pr.number is missing"; return 1; }
  # state.pr.number holds the PR number (GitHub pull request number, GitLab merge request iid); its
  # states are normalised to opened, merged, closed, locked (compat.sh, forge_pr_view).
  pr_ref="$(forge_pr_noun) $(forge_pr_ref "$pr_number")"
  if ! pr_state="$(forge_pr_view "$pr_number" 2>/dev/null | jq -r '.state // empty')" || [ -z "$pr_state" ]; then
    retain_at "$worktree" "$proj" "$theme" "could not read authoritative state for $pr_ref"
    return 1
  fi
  case "$pr_state" in
    merged) : ;;
    opened)
      echo "worktree retained: $pr_ref is open; cleanup waits for merge" >&2
      return 2
      ;;
    *)
      retain_at "$worktree" "$proj" "$theme" "$pr_ref state is ${pr_state}, not merged"
      return 1
      ;;
  esac

  local ignored entry declared_links proj_rel unexpected=()
  ignored="$(git -C "$worktree" ls-files --others --ignored --exclude-standard)"
  declared_links="$(jq -r '(.worktree_links // [])[].path' "$(plan_config "$worktree" "$proj" "$theme")" 2>/dev/null | sed 's:/*$::' || true)"
  case "$PROJECTS_ROOT" in
    /*) proj_rel="" ;;
    .) proj_rel="PROJ-${proj}-${theme}" ;;
    *) proj_rel="${PROJECTS_ROOT}/PROJ-${proj}-${theme}" ;;
  esac
  while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    if [ -n "$declared_links" ] && grep -qxF -- "${entry%/}" <<<"$declared_links" && [ -L "$worktree/${entry%/}" ]; then
      continue
    fi
    case "$entry" in
      node_modules/*|*/node_modules/*) : ;;
      .env.local)
        [ "$(jq -r '.worktree.env_link_status' "$state")" = linked ] \
          && [ -L "$worktree/.env.local" ] \
          && [ "$(readlink "$worktree/.env.local")" = "$control/.env.local" ] \
          || unexpected+=("$entry")
        ;;
      *)
        if [ -n "$proj_rel" ]; then
          case "$entry" in
            "$proj_rel/.state.lock"|"$proj_rel/.state.lock.d"|"$proj_rel/.state.lock.d/"*) continue ;;
            "$proj_rel/.findings.lock"|"$proj_rel/.findings.lock/"*|"$proj_rel/.findings.lock.stale-"*) continue ;;
          esac
        fi
        unexpected+=("$entry")
        ;;
    esac
  done <<<"$ignored"
  if [ "${#unexpected[@]}" -gt 0 ]; then
    retain_at "$worktree" "$proj" "$theme" "worktree contains unexpected ignored payloads: ${unexpected[*]}"
    return 1
  fi

  if ! absorb_worktree_log "$worktree" "$proj" "$theme"; then
    retain_at "$worktree" "$proj" "$theme" "the worktree's event log could not be absorbed into the PROJ event log; removing the worktree would lose it"
    return 1
  fi

  # --force is necessary for reproducible, ignored dependencies and the
  # managed ignored .env.local link. Every safety predicate above resolves an
  # exact registered path first; only that path is removed, never the branch.
  if ! git -C "$control" worktree remove --force "$worktree"; then
    if [ -d "$worktree" ]; then
      if [ -n "$(registered_path_for_branch "$branch")" ]; then
        retain_at "$worktree" "$proj" "$theme" "git refused to remove the verified worktree $worktree"
      else
        retain_at "$worktree" "$proj" "$theme" "removal failed after Git changed the registration; inspect 'git worktree list' before any manual cleanup"
      fi
    else
      retain_p8_fallback "$proj" "$theme" "removal failed after Git changed the registration; inspect 'git worktree list' before any manual cleanup" "$control" || true
      echo "worktree.sh: removal failed after Git changed the registration; inspect 'git worktree list' before any manual cleanup" >&2
    fi
    return 1
  fi
  echo "worktree removed: $worktree (ignored dependencies and managed env symlink were discarded; branch $branch remains)" >&2
}

lock_snapshot() {
  local lock="$1" holders pid mode age
  # Kernel snapshot only; no stale owner sidecar or command-line/secret output.
  if command -v lslocks >/dev/null 2>&1; then
    holders=$(lslocks --json --output PID,MODE,PATH 2>/dev/null \
      | jq -r --arg lock "$lock" '.locks[]? | select(.path==$lock and (.mode | endswith("*") | not)) | [.pid,.mode] | @tsv' 2>/dev/null) || holders=""
    while read -r pid mode; do
      [ -n "$pid" ] || continue
      age=$(proc_age_seconds "$pid" || true)
      echo "FACTORY_LOCK_HOLDER pid=$pid mode=$mode process_age_seconds=${age:-unknown} (process age is not lock age)" >&2
    done <<<"$holders"
  fi
  if [ -r "$lock.d/pid" ]; then # mkdir-lock fallback (no flock): the owner pid is recorded
    pid=$(cat "$lock.d/pid" 2>/dev/null || true)
    if [ -n "$pid" ]; then
      age=$(proc_age_seconds "$pid" || true)
      echo "FACTORY_LOCK_HOLDER pid=$pid mode=exclusive process_age_seconds=${age:-unknown} (process age is not lock age)" >&2
    fi
  fi
  echo "worktree.sh: inspect lslocks and fuser -v for $lock; absent holder data does not prove the lock is free" >&2
}

# Lock-wait friction for the PROJ event log (gate.friction, kind lock_wait) when the caller names the PROJ through
# FACTORY_PROJ / FACTORY_THEME (the wave gate does; WAVE adds the wave): a wait above FACTORY_LOG_LOCK_WAIT_MS (default
# 1000) and every timeout. Best-effort through `factory log`: it never changes the exit code or the command's output.
report_lock_wait() { # <lock> <mode> <timeout-seconds> <wait-ms> <timed-out true|false>
  local threshold="${FACTORY_LOG_LOCK_WAIT_MS:-1000}" factory wave=() status=degraded wait_ms="$4" round_args=()
  [ -n "${FACTORY_PROJ:-}" ] && [ -n "${FACTORY_THEME:-}" ] || return 0
  case "$threshold" in 0) : ;; ''|0*|*[!0-9]*) threshold=1000 ;; esac
  case "$wait_ms" in 0) : ;; ''|0*|*[!0-9]*) wait_ms=0 ;; esac # a clock step backwards is no wait
  [ "$5" = true ] || [ "$wait_ms" -gt "$threshold" ] || return 0
  factory="$(resolve_script factory beerfac_factory)" || return 0
  case "${WAVE:-}" in ''|0*|*[!0-9]*) : ;; *) wave=(--wave "$WAVE") ;; esac
  [ "$5" != true ] || status=failed
  if [ -n "${FACTORY_GATE_ROUND_ID:-}" ]; then
    round_args=(--parent "$FACTORY_GATE_ROUND_ID" --refs "$(jq -cn --arg r "$FACTORY_GATE_ROUND_ID" '{round_id:$r}')")
  fi
  bash "$factory" log emit "$FACTORY_PROJ" "$FACTORY_THEME" gate.friction ${wave[@]+"${wave[@]}"} --status "$status" \
    ${round_args[@]+"${round_args[@]}"} \
    --actor '{"kind":"script","provider":"local"}' \
    --data "$(jq -cn --arg lock "$1" --arg mode "$2" --argjson timeout "$3" --argjson wait "$wait_ms" --argjson timed_out "$5" --arg round_id "${FACTORY_GATE_ROUND_ID:-}" \
      '{kind:"lock_wait",wait_ms:$wait,lock:$lock,mode:$mode,timeout_s:$timeout,timed_out:$timed_out} + (if $round_id != "" then {round_id:$round_id} else {} end)')" >/dev/null </dev/null || true
}

with_shared_lock() {
  local timeout=600 lock common mode=exclusive started=$SECONDS wait_started
  while [ "${1:-}" != "--" ]; do
    case "${1:-}" in
      --shared) mode=shared; shift ;;
      --timeout) [ $# -ge 2 ] || usage; timeout="$2"; shift 2 ;;
      *) usage ;;
    esac
  done
  [ "${1:-}" = "--" ] || usage
  shift
  [ $# -gt 0 ] || usage
  case "$timeout" in
    0) : ;;
    ''|0*|*[!0-9]*) usage ;;
  esac
  if [ -n "${FACTORY_SHARED_RESOURCE_LOCK:-}" ]; then
    case "$FACTORY_SHARED_RESOURCE_LOCK" in
      /*) : ;;
      *) die "FACTORY_SHARED_RESOURCE_LOCK must be an absolute shared path" ;;
    esac
    lock="$(canonical_path "$FACTORY_SHARED_RESOURCE_LOCK")"
  else
    common="$(git_common_dir)"
    lock="$common/factory-shared-resources.lock"
  fi
  mkdir -p "$(dirname "$lock")"
  local rc=0
  wait_started=$(now_ms)
  lock_acquire 8 "$mode" 0 "$lock" || rc=$?
  [ "$rc" -ne 2 ] || die "cannot open shared-resource lock $lock"
  if [ "$rc" -ne 0 ]; then
    echo "FACTORY_LOCK_WAIT pid=$$ mode=$mode timeout_seconds=$timeout path=$lock" >&2
    lock_snapshot "$lock"
    if ! lock_acquire 8 "$mode" "$timeout" "$lock"; then
      echo "FACTORY_LOCK_TIMEOUT pid=$$ waited_seconds=$((SECONDS-started)) path=$lock" >&2
      report_lock_wait "$lock" "$mode" "$timeout" "$(( $(now_ms) - wait_started ))" true
      exit 73
    fi
    echo "FACTORY_LOCK_ACQUIRED pid=$$ waited_seconds=$((SECONDS-started)) path=$lock" >&2
    report_lock_wait "$lock" "$mode" "$timeout" "$(( $(now_ms) - wait_started ))" false
  fi
  "$@"
}

COMMAND="${1:-}"; [ -n "$COMMAND" ] || usage; shift
case "$COMMAND" in
  prepare) prepare "$@" ;;
  locate) locate "$@" ;;
  retain) retain "$@" ;;
  cleanup) cleanup "$@" ;;
  with-shared-lock) with_shared_lock "$@" ;;
  *) usage ;;
esac
