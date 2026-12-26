#!/usr/bin/env bash
# projects.sh — what is in the projects folder (<projects>: `factory projects`), read from its
# PROJ-<X>-<theme>/ folders and their state.json. Read-only, apart from `pull`.
#
#   factory projects pull              fast-forward the repository that holds the configured projects folder
#                                    (FACTORY_PROJECTS_DIR), so that the PROJs opened by others are there;
#                                    nothing to do (exit 0) without a configured folder, a repository, a
#                                    branch or an upstream that exists on the remote
#   factory projects next              the next free PROJ number: the highest one in use plus one
#   factory projects list [--json]     every PROJ: number, theme, project status, run, dependencies
#   factory projects list --check      the same, and exit 1 when a PROJ folder has no state.json or two
#                                    folders carry the same number
#
# The PROJ folders are the only record of the numbers. Numbers from 900 up are reserved for
# demos, examples and fixtures: they are listed, never counted for `next`.
#
# Project status is .lifecycle in state.json (planned | concept | building | shipped | dropped,
# written through `factory state`); a state.json from before that field shows the value its run
# implies, marked `?`. `Waits for` names the PROJs in .depends_on that are not shipped yet; one that
# was dropped is marked, because it will never ship: the dependency needs a product decision.
# Every PROJ folder carries a state.json: `factory state init <X> <theme> [planned|concept]` creates it.
#
# Exit: 0 ok · 1 the pull failed, --check found a problem, or no number is free · 64 usage
set -euo pipefail

RESERVED_FROM=900

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$here/factory-env.sh"
load_factory_env
root="$(factory_projects_root)"
case "$root" in /*) ;; *) root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)/$root" ;; esac

usage() { echo "Usage: factory projects pull | factory projects next | factory projects list [--json] [--check]" >&2; exit 64; }

folders() { # one line per PROJ folder, by number: <number> TAB <number as the folder spells it> TAB <theme> TAB <folder>
  local dir name
  [ -d "$root" ] || return 0
  for dir in "$root"/PROJ-*/; do
    [ -d "$dir" ] || continue
    name="$(basename "$dir")"
    [[ "$name" =~ ^PROJ-([0-9]+)-(.+)$ ]] || continue
    printf '%s\t%s\t%s\t%s\n' "$((10#${BASH_REMATCH[1]}))" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${dir%/}"
  done | sort -n -k1,1
}

records() { # the PROJs as one JSON array
  local n id theme dir state
  while IFS=$'\t' read -r n id theme dir; do
    state="$dir/state.json"
    if [ -f "$state" ] && jq -e 'type == "object"' "$state" >/dev/null 2>&1; then
      jq -c --argjson n "$n" --arg id "$id" --arg theme "$theme" '{
        number: $n, proj: ("PROJ-" + $id), theme: $theme, state: true,
        lifecycle: (.lifecycle // (if .phase == "done" then "shipped" elif .phase == "CP1" and .status != "approved" then "concept" else "building" end)),
        lifecycle_recorded: has("lifecycle"),
        phase: (.phase // null), status: (.status // null),
        depends_on: (.depends_on // [])
      }' "$state"
    else
      jq -nc --argjson n "$n" --arg id "$id" --arg theme "$theme" '{
        number: $n, proj: ("PROJ-" + $id), theme: $theme, state: false,
        lifecycle: null, lifecycle_recorded: false, phase: null, status: null, depends_on: []
      }'
    fi
  done < <(folders) | jq -sc '
    def num: ltrimstr("PROJ-") | (tonumber? // -1) | tostring;   # PROJ-7 and PROJ-007 are the same PROJ
    (map({key: (.number | tostring), value: .lifecycle}) | from_entries) as $life
    | map(. + {
        waits_for: [.depends_on[] | select($life[num] != "shipped")],
        dropped_dependencies: [.depends_on[] | select($life[num] == "dropped")]
      })'
}

cmd="${1:-}"; [ $# -gt 0 ] && shift
case "$cmd" in
  pull)
    [ $# -eq 0 ] || usage
    # Only a configured projects folder is shared work; `specs/` of the current repo is the developer's own branch.
    [ -n "${FACTORY_PROJECTS_DIR:-}" ] || { echo "factory projects: no projects folder is configured (FACTORY_PROJECTS_DIR), nothing to pull"; exit 0; }
    top=""; [ -d "$root" ] && top="$(git -C "$root" rev-parse --show-toplevel 2>/dev/null)" || true
    [ -n "$top" ] || { echo "factory projects: $root is not in a git repository, nothing to pull"; exit 0; }
    branch="$(git -C "$top" symbolic-ref -q --short HEAD)" || { echo "factory projects: $top is on no branch, nothing to pull"; exit 0; }
    remote="$(git -C "$top" config --get "branch.$branch.remote" || true)"
    merge="$(git -C "$top" config --get "branch.$branch.merge" || true)"; merge="${merge#refs/heads/}"
    if [ -z "$remote" ] || [ "$remote" = . ] || [ -z "$merge" ]; then echo "factory projects: branch $branch of $top has no upstream, nothing to pull"; exit 0; fi
    pull_failed() { # <git output>
      echo "factory projects: could not pull $top (branch $branch); its PROJ folders may be behind the remote:" >&2
      printf '%s\n' "$1" | sed 's/^/    /' >&2
      exit 1
    }
    out="$(git -C "$top" fetch --quiet "$remote" 2>&1)" || pull_failed "$out"
    git -C "$top" rev-parse -q --verify "refs/remotes/$remote/$merge" >/dev/null 2>&1 \
      || { echo "factory projects: branch $branch of $top is not on $remote yet, nothing to pull"; exit 0; }
    before="$(git -C "$top" rev-parse -q --verify HEAD 2>/dev/null || true)"
    # fast-forward only: local commits and uncommitted work are never rewritten
    out="$(git -C "$top" pull --ff-only "$remote" "$merge" 2>&1)" || pull_failed "$out"
    after="$(git -C "$top" rev-parse -q --verify HEAD 2>/dev/null || true)"
    if [ "$before" = "$after" ]; then echo "factory projects: $top is up to date (branch $branch)"
    else echo "factory projects: pulled $top (branch $branch): ${before:0:7}${before:+..}${after:0:7}"; fi
    ;;
  next)
    [ $# -eq 0 ] || usage
    max=0
    while IFS=$'\t' read -r n _ _ _; do
      if [ "$n" -lt "$RESERVED_FROM" ] && [ "$n" -gt "$max" ]; then max="$n"; fi
    done < <(folders)
    next=$((max + 1))
    [ "$next" -lt "$RESERVED_FROM" ] || { echo "factory projects: no free PROJ number below $RESERVED_FROM in $root" >&2; exit 1; }
    echo "$next"
    ;;
  list)
    json=0 check=0
    for arg in "$@"; do
      case "$arg" in --json) json=1 ;; --check) check=1 ;; *) usage ;; esac
    done
    all="$(records)"
    missing="$(jq -r '[.[] | select(.state | not) | .proj + "-" + .theme] | join(" ")' <<<"$all")"
    if [ "$json" -eq 1 ]; then
      jq . <<<"$all"
    elif [ "$(jq 'length' <<<"$all")" -eq 0 ]; then
      echo "No PROJ folder in $root"
    else
      printf '%-9s %-34s %-10s %-12s %-18s %s\n' PROJ Theme Status Run "Depends on" "Waits for"
      jq -r '.[] | [
          .proj, .theme,
          (if .state | not then "-" elif .lifecycle_recorded then .lifecycle else .lifecycle + "?" end),
          (if .state and (.phase != null or .status != null) then (.phase // "-") + ":" + (.status // "-") else "-" end),
          (if (.depends_on | length) > 0 then .depends_on | join(",") else "-" end),
          (if (.waits_for | length) > 0 then . as $p | [.waits_for[] | . + (if ($p.dropped_dependencies | index(.)) != null then "(dropped)" else "" end)] | join(",") else "-" end)
        ] | @tsv' <<<"$all" | while IFS=$'\t' read -r proj theme life run deps waits; do
        printf '%-9s %-34s %-10s %-12s %-18s %s\n' "$proj" "$theme" "$life" "$run" "$deps" "$waits"
      done
    fi
    doubled="$(jq -r '[group_by(.number)[] | select(length > 1) | map(.proj + "-" + .theme) | join(" = ")] | join("; ")' <<<"$all")"
    if [ -n "$missing" ]; then
      echo "factory projects: no state.json in: $missing (create it: factory state init <X> <theme> planned|concept, with <X> as the folder spells it)" >&2
    fi
    if [ -n "$doubled" ]; then
      echo "factory projects: one PROJ number on more than one folder: $doubled (give the later one the number 'factory projects next' prints)" >&2
    fi
    if [ "$check" -eq 1 ] && [ -n "$missing$doubled" ]; then exit 1; fi
    ;;
  *) usage ;;
esac
