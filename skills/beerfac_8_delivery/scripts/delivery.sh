#!/usr/bin/env bash
# delivery.sh — the P8 gates that talk to git and the repository host: GitHub (gh) or GitLab (glab),
# chosen by FACTORY_FORGE or the host of `origin` (compat.sh, forge_kind).
#
#   delivery.sh probe <proj-x> <theme> [target-branch]   (default: main)
#     Probe the PROJ branch against the target WITHOUT touching any real branch.
#     Creates a throwaway detached worktree on the target branch, attempts
#     `git merge --no-commit --no-ff <proj-branch>` there, records the conflicted
#     files, aborts, and removes the worktree (trap-guarded). Classification is a
#     file-type heuristic: lockfiles and generated files are `trivial`
#     (auto-fixable); everything else is `semantic` (risk assessment into the PR
#     + escalate — CONCEPT.md §4 P8).
#     Output: JSON on stdout: {"branch","target","verdict":"none|trivial|semantic","conflicts":[{"file","class"}]}
#     Exit:   0 probe ran (read verdict from JSON) · 1 probe failed · 64 usage
#
#   delivery.sh poll <pr-number> [timeout-seconds] [expected-head]
#     Wait for the PR's CI (a GitHub pull request or a GitLab merge request) and surface red
#     runs with the verbatim logs of their failed jobs for fix agents. Resolves the PR's
#     head commit and requires, for every CI source that ran on it (GitLab: branch push,
#     merge request event, external status checks; GitHub: each check run and commit status,
#     such as a review bot), a finished and successful newest run. On GitLab a merged-results
#     pipeline runs on a merge commit, not on the head: it counts when the head is a parent
#     of that commit. "No run yet" is deliberately red: nothing verified this commit.
#     expected-head binds the poll to the exact local seal commit.
#     Exit:   0 all runs green · 1 at least one red · 2 timeout · 64 usage
#
#   delivery.sh create <source-branch> <target-branch> <title> <body-file>
#     Open the PR with the rendered body; the source branch is kept after the merge.
#     Output: "<number> <url>" on stdout.   Exit: 0 · 1 failed · 64 usage
#
#   delivery.sh view <pr-number>
#     Output: JSON {"sha": head commit, "state": opened|merged|closed|locked}.
#
#   delivery.sh comments <pr-number>
#     Print the PR's discussion for the Checkpoint 2 reconcile loop.
set -euo pipefail
_compat_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$_compat_dir/compat.sh" ]; then source "$_compat_dir/compat.sh"; else source "$_compat_dir/../../beerfac_5_implementing/scripts/compat.sh"; fi

# Each gate is a subshell function: its own variables, its own EXIT trap, its own exit code.
probe() (

  PROJ="${1:-}"; THEME="${2:-}"; TARGET="${3:-main}"
  if [ -z "$PROJ" ] || [ -z "$THEME" ]; then
    echo "Usage: delivery.sh probe <proj-x> <theme> [target-branch]" >&2
    exit 64
  fi

  BRANCH="proj/PROJ-${PROJ}"
  git rev-parse --verify --quiet "$BRANCH" >/dev/null || { echo "delivery.sh probe: branch $BRANCH not found" >&2; exit 1; }

  # Best-effort: refresh the target ref from its remote-tracking upstream before
  # probing, so a stale local main does not report a false "no conflicts". Not
  # fatal — some contexts (test fixtures, no remote) legitimately have none.
  if remote_ref="$(git rev-parse --abbrev-ref --symbolic-full-name "${TARGET}@{upstream}" 2>/dev/null)"; then
    remote="${remote_ref%%/*}"
    git fetch --quiet "$remote" "${TARGET}:${TARGET}" 2>/dev/null || echo "delivery.sh probe: could not refresh $TARGET from $remote (continuing with local ref)" >&2
  fi

  git rev-parse --verify --quiet "$TARGET" >/dev/null || { echo "delivery.sh probe: target $TARGET not found" >&2; exit 1; }

  WT="$(mktemp -d)/probe"
  cleanup() {
    git -C "$WT" merge --abort >/dev/null 2>&1 || true
    git worktree remove --force "$WT" >/dev/null 2>&1 || true
    rm -rf "$(dirname "$WT")"
  }
  trap cleanup EXIT

  if ! git worktree add --detach "$WT" "$TARGET" >/dev/null 2>"$(dirname "$WT")/worktree-add.err"; then
    echo "delivery.sh probe: failed to create probe worktree for $TARGET:" >&2
    cat "$(dirname "$WT")/worktree-add.err" >&2
    exit 1
  fi

  CONFLICTS=""
  if ! git -C "$WT" merge --no-commit --no-ff "$BRANCH" >/dev/null 2>&1; then
    CONFLICTS="$(git -C "$WT" diff --name-only --diff-filter=U)"
  fi

  # trivial: lockfiles + generated artifacts; everything else: semantic
  printf '%s\n' "$CONFLICTS" | jq -R -s \
    --arg branch "$BRANCH" --arg target "$TARGET" '
    [ split("\n")[] | select(length > 0)
      | { file: .,
          class: (if test("(^|/)(package-lock\\.json|pnpm-lock\\.yaml|yarn\\.lock|bun\\.lockb?|Cargo\\.lock|composer\\.lock|poetry\\.lock)$")
                     or test("\\.(generated|min)\\.")
                  then "trivial" else "semantic" end) }
    ] as $c
    | { branch: $branch,
        target: $target,
        verdict: (if ($c | length) == 0 then "none"
                  elif ([$c[] | select(.class == "semantic")] | length) > 0 then "semantic"
                  else "trivial" end),
        conflicts: $c }'
)

poll() (

  MR="${1:-}"; TIMEOUT="${2:-1800}"; EXPECTED_HEAD="${3:-}"
  if [ -z "$MR" ]; then
    echo "Usage: delivery.sh poll <pr-number> [timeout-seconds] [expected-head]" >&2
    exit 64
  fi
  case "$TIMEOUT" in (*[!0-9]*|'') echo "delivery.sh poll: timeout must be a positive integer" >&2; exit 64 ;; esac

  PR_REF="$(forge_pr_noun) $(forge_pr_ref "$MR")"
  mr_head() { forge_pr_view "$MR" | jq -r '.sha // empty'; }
  HEAD_SHA="$(mr_head)"
  [ -n "$HEAD_SHA" ] || { echo "delivery.sh poll: could not resolve the head commit of ${PR_REF}" >&2; exit 1; }
  if [ -n "$EXPECTED_HEAD" ] && [ "$HEAD_SHA" != "$EXPECTED_HEAD" ]; then
    echo "delivery.sh poll: ${PR_REF} head $HEAD_SHA does not match expected sealed head $EXPECTED_HEAD" >&2
    exit 1
  fi
  echo "→ [$(now_iso)] polling ${PR_REF} at ${HEAD_SHA:0:7} (timeout ${TIMEOUT}s)"

  # Sets RUNS: the CI runs of this PR that verify HEAD_SHA, the newest per source as the verdict (a
  # newest canceled or failed run never inherits an older success); see forge_runs in compat.sh.
  RUNS='[]'
  latest_pipelines() { RUNS="$(forge_runs "$MR" "$HEAD_SHA")" || RUNS='[]'; [ -n "$RUNS" ] || RUNS='[]'; }
  UNFINISHED='select(.status | IN("created","waiting_for_resource","preparing","pending","running","scheduled"))'
  RED='select((.status | IN("success","skipped")) | not)' # failed, canceled, or manual (blocked on a manual job)

  DEADLINE=$(( $(date +%s) + TIMEOUT ))
  while :; do
    latest_pipelines
    TOTAL=$(jq 'length' <<<"$RUNS")
    PENDING=$(jq "[.[] | $UNFINISHED] | length" <<<"$RUNS")
    [ "$TOTAL" -gt 0 ] && [ "$PENDING" -eq 0 ] && break
    if [ "$(date +%s)" -ge "$DEADLINE" ]; then
      if [ "$TOTAL" -eq 0 ]; then
        echo "❌ TIMEOUT: no CI run appeared for ${HEAD_SHA:0:7}; nothing verified this commit." >&2
      else
        echo "❌ TIMEOUT after ${TIMEOUT}s — still running:" >&2
        jq -r ".[] | $UNFINISHED | \"   run \(.id) (\(.source)): \(.status)\"" <<<"$RUNS" >&2
      fi
      exit 2
    fi
    echo "   [$(date +%H:%M:%S)] ${TOTAL} run(s), ${PENDING} not finished — waiting"
    sleep 30
  done

  FAILED=$(jq -r ".[] | $RED | \"\(.id) \(.source) \(.status)\"" <<<"$RUNS")
  if [ -z "$FAILED" ]; then
    CURRENT_HEAD="$(mr_head)"
    if [ "$CURRENT_HEAD" != "$HEAD_SHA" ]; then
      echo "delivery.sh poll: ${PR_REF} head changed during polling ($HEAD_SHA -> $CURRENT_HEAD); result is stale" >&2
      exit 1
    fi
    echo "✓ every CI run completed successfully on ${HEAD_SHA:0:7}"
    jq -r '.[] | "   run \(.id) (\(.source)): \(.status)"' <<<"$RUNS"
    exit 0
  fi

  echo "❌ CI runs that did not succeed on ${HEAD_SHA:0:7}:" >&2
  sed 's/^/   /' <<<"$FAILED" >&2
  for run_id in $(jq -r ".[] | $RED | .id" <<<"$RUNS"); do
    forge_failed_logs "$MR" "$run_id" "${HEAD_SHA:0:7}"
  done

  echo "→ NEXT ACTION: hand the verbatim output above to a fix agent (max 3 attempts, then stop condition §8)." >&2
  exit 1
)

create() {
  [ "$#" -eq 4 ] || { echo "Usage: delivery.sh create <source-branch> <target-branch> <title> <body-file>" >&2; exit 64; }
  [ -f "$4" ] || { echo "delivery.sh create: body file $4 not found" >&2; exit 1; }
  forge_pr_create "$@"
}

view() {
  [ "$#" -eq 1 ] || { echo "Usage: delivery.sh view <pr-number>" >&2; exit 64; }
  forge_pr_view "$1"
}

comments() {
  [ "$#" -eq 1 ] || { echo "Usage: delivery.sh comments <pr-number>" >&2; exit 64; }
  forge_pr_comments "$1"
}

case "${1:-}" in
  probe) shift; probe "$@" ;;
  poll) shift; poll "$@" ;;
  create) shift; create "$@" ;;
  view) shift; view "$@" ;;
  comments) shift; comments "$@" ;;
  *) echo "Usage: delivery.sh probe <proj-x> <theme> [target-branch] | poll <pr-number> [timeout-seconds] [expected-head] | create <source> <target> <title> <body-file> | view <pr-number> | comments <pr-number>" >&2; exit 64 ;;
esac
