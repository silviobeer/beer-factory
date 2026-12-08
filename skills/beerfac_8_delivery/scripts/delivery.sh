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
#   delivery.sh poll <pr-number> [timeout-seconds] [expected-head] [--proj <X> --theme <theme>]
#     Wait for the PR's CI (a GitHub pull request or a GitLab merge request) and surface red
#     runs with the verbatim logs of their failed jobs for fix agents. Resolves the PR's
#     head commit and requires, for every CI source that ran on it (GitLab: branch push,
#     merge request event, external status checks; GitHub: each check run and commit status,
#     such as a review bot), a finished and successful newest run. On GitLab a merged-results
#     pipeline runs on a merge commit, not on the head: it counts when the head is a parent
#     of that commit. "No run yet" is deliberately red: nothing verified this commit.
#     expected-head binds the poll to the exact local seal commit.
#     Exit:   0 all runs green · 1 at least one red · 2 timeout · 64 usage
#     Telemetry (best-effort, into <projects>/PROJ-<X>-<theme>/logs/events.jsonl via log.mjs): the PROJ is --proj/--theme,
#     else the current branch proj/PROJ-<X> and its single PROJ-<X>-* folder (whose recorded .pr.number, if any, must be
#     this PR); without one nothing is logged. Each verdict (green, red, timeout) emits check.completed per finished CI
#     run (data.check ci.<source>, name, run_id, ci_status; duration_ms = when the poll first saw it finished) and one
#     check.completed "ci" (result, exit_code, runs, red, unfinished, head), then loop.iteration kind p8_ci (one poll =
#     one round; blocking = red runs, plus unfinished ones on timeout). Green, timeout, or a red round at the cap
#     (the first poll + the SKILL.md fix loop's 3 attempts = 4 rounds) also emits loop.closed kind p8_ci: rounds since
#     the PR's last closed p8_ci loop, fixed = CI sources red earlier in the loop and green now, escalated = what is
#     still red (or unfinished at a timeout). FACTORY_LOG_STRICT=1 turns a failed event into exit 1.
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
# The event writer (log.mjs) and the factory settings sit next to this file in a synced repo, in their skills otherwise.
LOG_MJS="$_compat_dir/log.mjs"; [ -f "$LOG_MJS" ] || LOG_MJS="$_compat_dir/../../beerfac_5_implementing/scripts/log.mjs"
_factory_env="$_compat_dir/factory-env.sh"; [ -f "$_factory_env" ] || _factory_env="$_compat_dir/../../beerfac_factory/scripts/factory-env.sh"
P8_CI_FIX_ATTEMPTS=3 # the bounded CI fix loop of beerfac_8_delivery SKILL.md § 4

# projects_root: the projects folder (factory-env.sh), resolved in a subshell so the settings stay out of this one.
projects_root() {
  local root=""
  [ ! -f "$_factory_env" ] || root="$(bash -c 'source "$1"; load_factory_env; factory_projects_root' _ "$_factory_env" 2>/dev/null || true)"
  printf '%s\n' "${root:-${FACTORY_PROJECTS_DIR:-specs}}"
}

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

  LOG_PROJ=""; LOG_THEME=""; POSITIONAL=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --proj|--theme)
        [ $# -ge 2 ] && [ -n "$2" ] || { echo "delivery.sh poll: $1 needs a value" >&2; exit 64; }
        if [ "$1" = --proj ]; then LOG_PROJ="$2"; else LOG_THEME="$2"; fi; shift 2 ;;
      *) POSITIONAL+=("$1"); shift ;;
    esac
  done
  set -- ${POSITIONAL[@]+"${POSITIONAL[@]}"}
  MR="${1:-}"; TIMEOUT="${2:-1800}"; EXPECTED_HEAD="${3:-}"
  if [ -z "$MR" ]; then
    echo "Usage: delivery.sh poll <pr-number> [timeout-seconds] [expected-head] [--proj <X> --theme <theme>]" >&2
    exit 64
  fi
  case "$LOG_PROJ" in ''|*[!0-9]*) [ -z "$LOG_PROJ" ] || { echo "delivery.sh poll: --proj takes the PROJ number" >&2; exit 64; } ;; esac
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

  # --- telemetry (best-effort) ---
  POLL_START_MS="$(now_ms)"; FIRST_DONE='{}'; CI_LOG=0
  ci_target() { # sets LOG_PROJ/LOG_THEME to the PROJ this PR belongs to; fails when there is none
    [ -f "$LOG_MJS" ] && command -v node >/dev/null 2>&1 || return 1
    local branch root found=() dir pr
    if [ -z "$LOG_PROJ" ]; then
      branch="$(git symbolic-ref --short -q HEAD 2>/dev/null || true)"
      [[ "$branch" =~ ^proj/PROJ-([0-9]+)$ ]] || return 1
      LOG_PROJ="${BASH_REMATCH[1]}"
    fi
    root="$(projects_root)"
    if [ -z "$LOG_THEME" ]; then
      for dir in "$root/PROJ-${LOG_PROJ}-"*/; do [ -f "${dir}state.json" ] && found+=("$dir"); done
      [ "${#found[@]}" -eq 1 ] || return 1
      dir="${found[0]%/}"; LOG_THEME="${dir##*/PROJ-"${LOG_PROJ}"-}"
    fi
    [ -d "$root/PROJ-${LOG_PROJ}-${LOG_THEME}" ] || return 1
    pr="$(jq -r '.pr.number // empty' "$root/PROJ-${LOG_PROJ}-${LOG_THEME}/state.json" 2>/dev/null || true)"
    [ -z "$pr" ] || [ "$pr" = "$MR" ]
  }
  if ci_target; then CI_LOG=1; fi
  ci_log() { # <log.mjs args…>
    node "$LOG_MJS" "$@" >/dev/null && return 0
    if [ "${FACTORY_LOG_STRICT:-}" = 1 ]; then echo "delivery.sh poll: event not recorded (FACTORY_LOG_STRICT=1)" >&2; exit 1; fi
    return 0
  }
  CI_ACTOR='{"kind":"script","provider":"local"}'
  # note_finished: remember when the poll first saw each CI source finished (its observed duration).
  note_finished() {
    [ "$CI_LOG" = 1 ] || return 0
    FIRST_DONE="$(jq -c --argjson runs "$RUNS" --argjson now "$(( $(now_ms) - POLL_START_MS ))" \
      "reduce (\$runs[] | ${UNFINISHED_NOT} | .source) as \$s (.; .[\$s] //= \$now)" <<<"$FIRST_DONE" 2>/dev/null || echo "$FIRST_DONE")"
  }
  # ci_events <green|red|timeout> <exit-code>: check.completed per finished run + "ci", loop.iteration, loop.closed.
  ci_events() {
    [ "$CI_LOG" = 1 ] || return 0
    local result="$1" rc="$2" duration refs run status events plan
    duration=$(( $(now_ms) - POLL_START_MS ))
    refs="$(jq -cn --arg pr "$MR" --arg c "$HEAD_SHA" '{pr: $pr, commit: $c}')"
    while IFS= read -r run; do
      ci_log emit "$LOG_PROJ" "$LOG_THEME" check.completed --status "$(jq -r .status <<<"$run")" --duration-ms "$(jq -r .ms <<<"$run")" \
        --refs "$refs" --actor "$CI_ACTOR" --data "$(jq -c .data <<<"$run")"
    done < <(jq -c --argjson done "$FIRST_DONE" --argjson total "$duration" "
      .[] | ${UNFINISHED_NOT}
      | {status: (if .status == \"success\" then \"ok\" elif .status == \"skipped\" then \"skipped\" else \"failed\" end),
         ms: (\$done[.source] // \$total),
         data: {check: (\"ci.\" + (.source | ascii_downcase | gsub(\"[^a-z0-9_.-]+\"; \"-\") | sub(\"^[^a-z0-9]+\"; \"\") | if . == \"\" then \"run\" else . end)),
                name: .source, run_id: (.id | tostring), ci_status: .status}}" <<<"$RUNS")
    status=ok; [ "$result" = green ] || status=failed
    ci_log emit "$LOG_PROJ" "$LOG_THEME" check.completed --status "$status" --duration-ms "$duration" --refs "$refs" --actor "$CI_ACTOR" \
      --data "$(jq -c --arg result "$result" --argjson rc "$rc" --arg head "$HEAD_SHA" --arg pr "$MR" --argjson timeout "$TIMEOUT" \
        "{check: \"ci\", result: \$result, exit_code: \$rc, runs: length, red: [.[] | ${UNFINISHED_NOT} | ${RED}] | length,
          unfinished: [.[] | ${UNFINISHED}] | length, head: \$head, pr: \$pr, timeout_s: \$timeout}" <<<"$RUNS")"
    events="$(node "$LOG_MJS" query "$LOG_PROJ" "$LOG_THEME" --type loop.iteration,loop.closed,check.completed --json 2>/dev/null || echo '[]')"
    [ -n "$events" ] || events='[]'
    # plan[0] = this round, plan[1] = its blocking runs, plan[2…] = the loop close flags when this round ends the loop.
    mapfile -t plan < <(jq -rn --argjson ev "$events" --argjson runs "$RUNS" --arg pr "$MR" --arg result "$result" \
      --argjson cap "$(( P8_CI_FIX_ATTEMPTS + 1 ))" "
      [\$ev[] | select(.refs.pr == \$pr and ((.type != \"check.completed\" and .data.kind == \"p8_ci\")
         or (.type == \"check.completed\" and (.data.check | startswith(\"ci.\")))))] as \$mine
      | ([\$mine | to_entries[] | select(.value.type == \"loop.closed\") | .key] | max // -1) as \$last
      | \$mine[\$last + 1:] as \$loop
      | ([\$loop[] | select(.type == \"loop.iteration\")] | group_by(.data.iteration) | map(last) | sort_by(.data.iteration)) as \$iters
      | ((\$iters | map(.data.iteration) | max // 0) + 1) as \$round
      | [\$runs[] | select((${UNFINISHED_TEST}) | not) | select(${RED_TEST})] as \$red
      | (if \$result == \"timeout\" then \$red + [\$runs[] | select(${UNFINISHED_TEST})] else \$red end) as \$open
      | (\$open | length) as \$blocking
      | (\$round | tostring), (\$blocking | tostring),
        (if \$result == \"green\" or \$result == \"timeout\" or \$round >= \$cap then
          ([\$open[] | .source]) as \$still
          | ([\$loop[] | select(.type == \"check.completed\" and .status == \"failed\") | .data.name] | unique
             | map(select(. as \$n | \$still | index(\$n) | not)) | length) as \$fixed
          | \"--kind\", \"p8_ci\", \"--cap\", (\$cap | tostring), \"--iterations\", (\$round | tostring),
            \"--outcome\", (if \$result == \"green\" then (if \$round == 1 then \"first_pass\" else \"resolved\" end) else \"escalated\" end),
            \"--convergence\", ([(\$iters[] | .data.blocking // 0), \$blocking] | map(tostring) | join(\",\")),
            \"--entered-blocking\", ((\$iters[0].data.blocking // \$blocking) | tostring),
            \"--fixed\", (\$fixed | tostring),
            \"--leftover-json\", ([\$open[] | {bucket: \"escalated\", id: .source, summary: (\"CI run \" + (.id | tostring) + \": \" + .status),
              reason: (if \$result == \"timeout\" then \"CI timeout\" else \"fix attempt cap reached\" end)}] | tojson)
        else empty end)" 2>/dev/null)
    if [ "${#plan[@]}" -lt 2 ]; then
      [ "${FACTORY_LOG_STRICT:-}" != 1 ] || { echo "delivery.sh poll: p8_ci loop could not be derived" >&2; exit 1; }
      return 0
    fi
    ci_log loop "$LOG_PROJ" "$LOG_THEME" iteration --kind p8_ci --iteration "${plan[0]}" --blocking "${plan[1]}" --refs "$refs" --actor "$CI_ACTOR"
    [ "${#plan[@]}" -le 2 ] || ci_log loop "$LOG_PROJ" "$LOG_THEME" close "${plan[@]:2}" --refs "$refs" --actor "$CI_ACTOR"
    return 0
  }

  # Sets RUNS: the CI runs of this PR that verify HEAD_SHA, the newest per source as the verdict (a
  # newest canceled or failed run never inherits an older success); see forge_runs in compat.sh.
  RUNS='[]'
  latest_pipelines() { RUNS="$(forge_runs "$MR" "$HEAD_SHA")" || RUNS='[]'; [ -n "$RUNS" ] || RUNS='[]'; }
  UNFINISHED_TEST='.status | IN("created","waiting_for_resource","preparing","pending","running","scheduled")'
  RED_TEST='(.status | IN("success","skipped")) | not' # failed, canceled, or manual (blocked on a manual job)
  UNFINISHED="select(${UNFINISHED_TEST})"
  UNFINISHED_NOT="select((${UNFINISHED_TEST}) | not)"
  RED="select(${RED_TEST})"

  DEADLINE=$(( $(date +%s) + TIMEOUT ))
  while :; do
    latest_pipelines
    note_finished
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
      ci_events timeout 2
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
    ci_events green 0
    exit 0
  fi

  echo "❌ CI runs that did not succeed on ${HEAD_SHA:0:7}:" >&2
  sed 's/^/   /' <<<"$FAILED" >&2
  for run_id in $(jq -r ".[] | $RED | .id" <<<"$RUNS"); do
    forge_failed_logs "$MR" "$run_id" "${HEAD_SHA:0:7}"
  done

  echo "→ NEXT ACTION: hand the verbatim output above to a fix agent (max 3 attempts, then stop condition §8)." >&2
  ci_events red 1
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
