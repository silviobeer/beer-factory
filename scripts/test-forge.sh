#!/usr/bin/env bash
# Repository host (forge) layer in compat.sh and delivery.sh: forge_kind detection (FACTORY_FORGE, origin
# host, installed CLI), and the GitHub path (gh stub): PR view, PR create, CI runs normalised from check
# runs and commit statuses, the poll verdicts. The GitLab path is covered by test-worktree.sh.
set -euo pipefail
export FACTORY_ENV=/dev/null
unset FACTORY_FORGE
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPAT="$ROOT/skills/beerfac_4-dev/scripts/compat.sh"
DELIVERY="$ROOT/skills/beerfac_4-dev/scripts/delivery.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "ok - $*"; }
export FACTORY_POLL_SECONDS=0.02

# --- forge_kind -------------------------------------------------------------------------------------
repo="$TMP/repo"; mkdir -p "$repo"; git -C "$repo" init -q
kind() { (cd "$repo" && env "$@" bash -c 'source "$1"; forge_kind' _ "$COMPAT"); }
git -C "$repo" remote add origin git@github.com:acme/app.git
[ "$(kind)" = github ] || fail "github.com origin not detected"
git -C "$repo" remote set-url origin https://gitlab.example.com/acme/app.git
[ "$(kind)" = gitlab ] || fail "gitlab host origin not detected"
[ "$(kind FACTORY_FORGE=github)" = github ] || fail "FACTORY_FORGE must override the origin host"
printf 'FACTORY_FORGE=github\n' >"$TMP/forge.env"
[ "$(kind FACTORY_ENV="$TMP/forge.env")" = github ] || fail "FACTORY_FORGE from the factory .env not read"
git -C "$repo" remote set-url origin https://git.example.org/acme/app.git # unknown host: the installed CLI decides
mkdir -p "$TMP/only-glab" "$TMP/only-gh"; for t in git jq bash dirname; do ln -s "$(command -v $t)" "$TMP/only-glab/$t"; ln -s "$(command -v $t)" "$TMP/only-gh/$t"; done
printf '#!/bin/sh\n' >"$TMP/only-glab/glab"; chmod +x "$TMP/only-glab/glab"
printf '#!/bin/sh\n' >"$TMP/only-gh/gh"; chmod +x "$TMP/only-gh/gh"
[ "$(cd "$repo" && PATH="$TMP/only-glab" bash -c 'source "$1"; forge_kind' _ "$COMPAT")" = gitlab ] || fail "unknown host with only glab must be gitlab"
[ "$(cd "$repo" && PATH="$TMP/only-gh" bash -c 'source "$1"; forge_kind' _ "$COMPAT")" = github ] || fail "unknown host with only gh must be github"
ok "forge_kind: FACTORY_FORGE, factory .env, origin host, installed CLI"

# --- gh stub ----------------------------------------------------------------------------------------
BIN="$TMP/bin"; mkdir -p "$BIN"
cat >"$BIN/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
case "$1 $2" in
  "pr view") printf '{"headRefOid":"%s","state":"%s"}\n' "$GH_HEAD" "${GH_STATE:-OPEN}" ;;
  "pr create") printf 'https://github.com/acme/app/pull/17\n' ;;
  "api repos/{owner}/{repo}/commits/"*) ;;
  *) ;;
esac
if [ "$1" = api ]; then
  case "$*" in
    */check-runs*) jq -c ".check_runs[]" "$GH_CHECKS_FILE" ;; # what --jq would print
    */status*) jq -c ".statuses" "$GH_STATUS_FILE" ;;
    */actions/jobs/*/logs) printf 'line 1\nBOOM: assertion failed\n' ;;
    *) exit 9 ;;
  esac
fi
STUB
chmod +x "$BIN/gh"
export FACTORY_FORGE=github GH_HEAD=aaaaaaaa11111111111111111111111111111111
gh_env() { PATH="$BIN:$PATH" GH_CHECKS_FILE="$TMP/checks" GH_STATUS_FILE="$TMP/status" "$@"; }
head_sha="$GH_HEAD"

[ "$(gh_env bash "$DELIVERY" view 17 | jq -r '.sha + " " + .state')" = "$head_sha opened" ] || fail "gh pr view not normalised"
[ "$(GH_STATE=MERGED gh_env bash "$DELIVERY" view 17 | jq -r .state)" = merged ] || fail "merged state not normalised"
printf 'body\n' >"$TMP/body.md"
[ "$(gh_env bash "$DELIVERY" create proj/PROJ-1 main "PROJ-1: demo" "$TMP/body.md")" = "17 https://github.com/acme/app/pull/17" ] || fail "gh pr create: number and URL not printed"
ok "GitHub: view and create"

# --- poll over check runs and statuses ---------------------------------------------------------------
checks() { jq -cn --arg a "$1" --arg b "$2" '{check_runs: [{id:1,name:"build",status:"completed",conclusion:$a},{id:2,name:"review-bot",status:($b|if .=="" then "in_progress" else "completed" end),conclusion:(if $b=="" then null else $b end)}]}'; }
poll() { gh_env bash "$DELIVERY" poll 17 "$1" "$head_sha"; }
echo '{"statuses":[]}' >"$TMP/status"
checks success success >"$TMP/checks"; poll 5 >/dev/null 2>&1 || fail "all check runs green must pass"
checks success "" >"$TMP/checks"; rc=0; poll 0 >/dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || fail "an unfinished check run must time out (rc $rc)"
checks failure success >"$TMP/checks"; rc=0; poll 5 >"$TMP/out" 2>&1 || rc=$?
[ "$rc" = 1 ] && grep -q 'BOOM: assertion failed' "$TMP/out" || fail "a failed check run must be red with its log (rc $rc)"
echo '{"check_runs":[]}' >"$TMP/checks"; rc=0; poll 0 >/dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || fail "no run at all must not pass (rc $rc)"
checks success success >"$TMP/checks"; echo '{"statuses":[{"id":9,"context":"ci/external","state":"pending"}]}' >"$TMP/status"
rc=0; poll 0 >/dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || fail "a pending commit status must be waited on (rc $rc)"
echo '{"statuses":[{"id":9,"context":"ci/external","state":"success"}]}' >"$TMP/status"; poll 5 >/dev/null 2>&1 || fail "green commit status must pass"
rc=0; gh_env bash "$DELIVERY" poll 17 5 bbbbbbbb >/dev/null 2>&1 || rc=$?; [ "$rc" = 1 ] || fail "expected-head mismatch must fail (rc $rc)"
ok "GitHub: poll verdicts over check runs and commit statuses"
echo "test-forge: ok"

# Different apps may share a check name. A newer green app cannot replace a red one.
checks failure success | jq '.check_runs |= map(.name="build" | .app.id=.id)' >"$TMP/checks"
rc=0; FACTORY_DEV_STRICT_CI=1 poll 0 >"$TMP/strict" 2>&1 || rc=$?
[ "$rc" = 1 ] || fail "strict CI lost a failed app ($rc)"
checks skipped success >"$TMP/checks"
rc=0; FACTORY_DEV_STRICT_CI=1 poll 0 >"$TMP/strict" 2>&1 || rc=$?
[ "$rc" = 1 ] || fail "strict CI accepted skipped check ($rc)"
(
  source "$COMPAT"
  export FACTORY_FORGE=gitlab FACTORY_DEV_STRICT_CI=1
  glab() {
    case "$*" in
      */pipelines*) echo '[{"id":1,"source":"push","status":"success","sha":"head"},{"id":2,"source":"merge_request_event","status":"failed","sha":"unknown"}]' ;;
      *) return 1 ;;
    esac
  }
  if forge_runs 17 head; then fail "missing GitLab merge commit metadata accepted"; fi
)
ok "strict CI fails closed on incomplete evidence"
