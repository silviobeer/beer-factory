#!/usr/bin/env bash
# factory check conflicts (delivery.sh probe): verdicts none / trivial / semantic, no side effects
# on real branches, usage and missing-branch exits. The poll's telemetry (check.completed only, no loop event) is
# covered at the end; its gate behaviour by test-worktree.sh.
set -euo pipefail
export FACTORY_FORGE="${FACTORY_FORGE-gitlab}" # these harnesses fake glab; test-forge.sh covers GitHub
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results
export FACTORY_LOG_STRICT=1 # every CI event must be valid and written

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-delivery: $*" >&2; exit 1; }

git_in() { git -C "$REPO" -c user.name=T -c user.email=t@example.invalid "$@"; }
new_repo() { # name -> $REPO with main holding app.txt and package-lock.json
  REPO="$TMP/$1"; mkdir -p "$REPO"; git init -q -b main "$REPO"
  printf 'base\n' >"$REPO/app.txt"; printf '{"v":1}\n' >"$REPO/package-lock.json"
  git_in add -A; git_in commit -qm base; git_in branch proj/PROJ-1
}
probe() { (cd "$REPO" && bash "$FACTORY" check conflicts 1 demo "$@"); }

for provider in claude codex; do
  FACTORY="$ROOT/skills/beerfac_factory/scripts/factory"

  new_repo "$provider-none"
  git_in checkout -q proj/PROJ-1; printf 'feature\n' >"$REPO/new.txt"; git_in add -A; git_in commit -qm feat; git_in checkout -q main
  [ "$(probe | jq -r .verdict)" = none ] || fail "$provider: clean branch should be verdict none"

  new_repo "$provider-trivial"
  git_in checkout -q proj/PROJ-1; printf '{"v":2}\n' >"$REPO/package-lock.json"; git_in commit -qam lock; git_in checkout -q main
  printf '{"v":3}\n' >"$REPO/package-lock.json"; git_in commit -qam lock-main
  out="$(probe)"; [ "$(jq -r .verdict <<<"$out")" = trivial ] && [ "$(jq -r '.conflicts[0].file' <<<"$out")" = package-lock.json ] || fail "$provider: lockfile conflict should be trivial: $out"

  new_repo "$provider-semantic"
  git_in checkout -q proj/PROJ-1; printf 'proj\n' >"$REPO/app.txt"; git_in commit -qam proj; git_in checkout -q main
  printf 'main\n' >"$REPO/app.txt"; git_in commit -qam main-side
  head_before="$(git_in rev-parse main proj/PROJ-1)"
  out="$(probe)"; [ "$(jq -r .verdict <<<"$out")" = semantic ] || fail "$provider: source conflict should be semantic: $out"
  [ "$(git_in rev-parse main proj/PROJ-1)" = "$head_before" ] || fail "$provider: probe moved a real branch"
  [ -z "$(git_in status --porcelain)" ] || fail "$provider: probe dirtied the checkout"
  [ "$(git_in worktree list | wc -l | tr -d " ")" = 1 ] || fail "$provider: probe left its worktree behind"

  rc=0; probe nobranch >/dev/null 2>&1 || rc=$?; [ "$rc" = 1 ] || fail "$provider: missing target should exit 1, got $rc"
  git_in branch -q -D proj/PROJ-1; rc=0; probe >/dev/null 2>&1 || rc=$?; [ "$rc" = 1 ] || fail "$provider: missing PROJ branch should exit 1, got $rc"
  rc=0; (cd "$REPO" && bash "$FACTORY" check conflicts) >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "$provider: usage should exit 64, got $rc"
  rc=0; (cd "$REPO" && bash "$FACTORY" check ci) >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "$provider: poll usage should exit 64, got $rc"
done

# --- poll telemetry: check.completed per CI run + "ci" per poll and nothing else (no loop.iteration, no p8_ci
# loop.closed), whether the poll is red, green, red again and again, or times out. The PROJ comes from the branch.
ci_bin="$TMP/ci-bin"; mkdir -p "$ci_bin"
cat >"$ci_bin/glab" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
if [ "$1 $2" = "mr view" ]; then printf '{"state":"opened","sha":"%s"}\n' "$GL_HEAD"
elif [ "$1" = api ]; then
  case "$2" in
    */merge_requests/*/pipelines) cat "$GL_PIPELINES_FILE" ;;
    */pipelines/*/jobs) echo '[]' ;;
    *) exit 9 ;;
  esac
else exit 9; fi
STUB
chmod +x "$ci_bin/glab"
REPO="$TMP/ci"; mkdir -p "$REPO"; git init -q -b proj/PROJ-4 "$REPO"; mkdir -p "$REPO/specs/PROJ-4-shop"
(cd "$REPO" && bash "$ROOT/skills/beerfac_factory/scripts/factory" state init 4 shop >/dev/null)
EV="$REPO/specs/PROJ-4-shop/logs/events.jsonl"
HEAD_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
runs() { jq -cn --arg sha "$HEAD_SHA" --arg a "$1" --arg b "$2" '[{id:11,sha:$sha,status:$a,source:"push"},{id:12,sha:$sha,status:$b,source:"external"}]' >"$TMP/pipelines.json"; }
ci() { # <expected-rc> [poll args…]
  local want="$1" rc=0; shift
  (cd "$REPO" && PATH="$ci_bin:$PATH" GL_HEAD="$HEAD_SHA" GL_PIPELINES_FILE="$TMP/pipelines.json" bash "$ROOT/skills/beerfac_8_delivery/scripts/delivery.sh" poll 7 0 "$@") >"$TMP/ci.out" 2>&1 || rc=$?
  [ "$rc" = "$want" ] || { cat "$TMP/ci.out" >&2; fail "poll $* should exit $want, got $rc"; }
}
ev() { jq -se "$1" "$EV" >/dev/null || { cat "$EV" >&2; fail "telemetry: $2"; }; }

runs failed failed; ci 1
ev '[.[] | select(.type == "check.completed")] | length == 3
  and (map(.data.check) | sort) == ["ci", "ci.external", "ci.push"] and all(.[]; .status == "failed" and .refs == {pr: "7", commit: "'"$HEAD_SHA"'"} and .phase == "CP1")
  and (map(select(.data.check == "ci"))[0].data | .result == "red" and .exit_code == 1 and .runs == 2 and .red == 2 and .unfinished == 0)
  and (map(select(.data.check == "ci.push"))[0].data | .name == "push" and .run_id == "11" and .ci_status == "failed")' "red poll: per-run and summary checks"
runs success failed; ci 1
runs success success; ci 0
ev '[.[] | select(.type == "check.completed" and .data.check == "ci")][-1] | .status == "ok" and .data.result == "green" and (.duration_ms | type) == "number"' \
  "green poll: summary check"
runs failed success; for _ in 1 2 3 4; do ci 1; done # past the old fix-loop cap
runs running success; ci 2
ev '[.[] | select(.type == "check.completed" and .data.check == "ci")][-1].data | .result == "timeout" and .exit_code == 2 and .unfinished == 1' "timeout summary"
ev '[.[] | select(.type == "check.completed" and .data.check == "ci") | .data.result] == ["red", "red", "green", "red", "red", "red", "red", "timeout"]
  and all(.[]; .type == "check.completed")' "a poll writes check.completed only: no loop.iteration, no p8_ci loop.closed"
# No PROJ to log to: another PR than the recorded one, a branch that is no PROJ branch. Explicit flags win.
lines="$(wc -l <"$EV")"
(cd "$REPO" && bash "$ROOT/skills/beerfac_factory/scripts/factory" state set 4 shop .pr '{"number":8,"url":"u","ci":"pending"}' >/dev/null)
runs success success; ci 0
[ "$(wc -l <"$EV")" = "$lines" ] || fail "a poll of another PR than .pr.number must not log"
git -C "$REPO" checkout -q -b feature/x; mkdir -p "$REPO/specs/PROJ-5-other"
(cd "$REPO" && bash "$ROOT/skills/beerfac_factory/scripts/factory" state init 5 other >/dev/null)
ci 0
[ "$(wc -l <"$EV")" = "$lines" ] && [ ! -e "$REPO/specs/PROJ-5-other/logs" ] || fail "a poll outside a PROJ branch must not log"
ci 0 --proj 5 --theme other
[ "$(jq -s '[.[] | select(.type == "check.completed" and .data.check == "ci")] | length' "$REPO/specs/PROJ-5-other/logs/events.jsonl")" = 1 ] || fail "--proj/--theme must name the PROJ"
rc=0; (cd "$REPO" && bash "$ROOT/skills/beerfac_8_delivery/scripts/delivery.sh" poll 7 0 --proj x) >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "--proj needs a number ($rc)"
rc=0; (cd "$REPO" && bash "$ROOT/skills/beerfac_8_delivery/scripts/delivery.sh" poll 7 0 --theme) >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "--theme needs a value ($rc)"
echo "test-delivery: ok"
