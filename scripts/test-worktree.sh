#!/usr/bin/env bash
# Deterministic behavior tests for the persistent PROJ worktree helper.
set -euo pipefail
export FACTORY_FORGE="${FACTORY_FORGE-gitlab}" # these harnesses fake glab; test-forge.sh covers GitHub
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results
export FACTORY_ENV=/dev/null # the developer's factory .env must not change the results
export FACTORY_POLL_SECONDS=0.02 # stubs return instantly; production default stays

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/skills/beerfac_5_implementing/scripts/compat.sh"
HELPER="$ROOT/skills/beerfac_5_implementing/scripts/worktree.sh"
STATE_SOURCE="$ROOT/skills/beerfac_5_implementing/scripts/state.sh"
FACTORY_SOURCE="$ROOT/skills/beerfac_factory/scripts/factory"
PLAN_FIXTURES="$ROOT/scripts/fixtures/wave-plan-validator"
TMP_ROOT="$(cd -P "$(mktemp -d)" && pwd)" # physical path: macOS /var -> /private/var
cleanup_tmp() { rm -rf "$TMP_ROOT"; }
trap cleanup_tmp EXIT

PASS=0
fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { PASS=$((PASS + 1)); echo "ok $PASS - $*"; }

init_repo() { # path proj theme env-mode [remote]
  local repo="$1" proj="$2" theme="$3" env_mode="$4" remote="${5:-}"
  mkdir -p "$repo/specs/PROJ-${proj}-${theme}/3-4_plan" "$repo/scripts"
  cp "$STATE_SOURCE" "$repo/scripts/state.sh"
  cp "$(dirname "$STATE_SOURCE")/compat.sh" "$repo/scripts/compat.sh"
  cp "$FACTORY_SOURCE" "$repo/scripts/factory"
  cp "$PLAN_FIXTURES/plan-valid.md" "$repo/specs/PROJ-${proj}-${theme}/3-4_plan/PROJ-${proj}-wave-1-plan.md"
  cp "$PLAN_FIXTURES/config-valid.json" "$repo/specs/PROJ-${proj}-${theme}/3-4_plan/wave-gate-config.json"
  mkdir -p "$repo/specs/PROJ-${proj}-${theme}/2_PRDs"
  cp "$PLAN_FIXTURES/prd-wording.md" "$repo/specs/PROJ-${proj}-${theme}/2_PRDs/PROJ-1-PRD-1-wording.md"
  chmod +x "$repo/scripts/state.sh" "$repo/scripts/factory"
  git -C "$repo" init -q -b main
  git -C "$repo" config user.name Test
  git -C "$repo" config user.email test@example.invalid
  case "$env_mode" in
    ignored)
      printf '.env.local\nnode_modules/\n' >"$repo/.gitignore"
      printf 'SECRET=not-logged\n' >"$repo/.env.local"
      ;;
    example)
      printf '.env.local\n' >"$repo/.gitignore"
      : >"$repo/.env.local.example"
      ;;
    unignored) printf 'SECRET=not-logged\n' >"$repo/.env.local" ;;
    absent) : ;;
    *) fail "unknown env mode $env_mode" ;;
  esac
  printf '.state.lock\n' >>"$repo/.gitignore"
  (cd "$repo" && bash scripts/factory state init "$proj" "$theme" >/dev/null)
  (cd "$repo" && bash scripts/factory state transition "$proj" "$theme" CP1 running >/dev/null)
  (cd "$repo" && bash scripts/factory state transition "$proj" "$theme" CP1 approved >/dev/null)
  git -C "$repo" add -A
  git -C "$repo" commit -qm "CP1 approved"
  if [ -n "$remote" ]; then
    git init -q --bare "$remote"
    git -C "$repo" remote add origin "$remote"
    git -C "$repo" push -q -u origin main
  fi
}

advance_to_p8_done() { # worktree proj theme
  local wt="$1" proj="$2" theme="$3" phase
  for phase in P0 P5 P6 P7 P8; do
    (cd "$wt" && bash scripts/factory state transition "$proj" "$theme" "$phase" running >/dev/null)
    if [ "$phase" = P8 ]; then
      (cd "$wt" && bash scripts/factory state set "$proj" "$theme" .pr '{"number":1,"url":"https://example.invalid/pr/1","ci":"green"}' >/dev/null)
      (cd "$wt" && bash scripts/factory state set "$proj" "$theme" .worktree.cleanup_status '"removed"' >/dev/null)
      (cd "$wt" && bash scripts/factory state set "$proj" "$theme" .worktree.cleanup_reason '"removed after final CI, upstream-head, and clean-tree verification"' >/dev/null)
    fi
    (cd "$wt" && bash scripts/factory state transition "$proj" "$theme" "$phase" done >/dev/null)
  done
  git -C "$wt" add -A
  git -C "$wt" commit -qm "P8 seal"
  git -C "$wt" push -q -u origin "proj/PROJ-${proj}"
}

shard_prepare() {
# Create + resume: exact sibling path, isolated env/dependencies, and state.
repo="$TMP_ROOT/create/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 3 alpha ignored
fake_bin="$TMP_ROOT/fake-bin"
mkdir -p "$fake_bin"
apply_fake_npm="$fake_bin/npm"
printf '#!/usr/bin/env bash\n[ "$1" = ci ] || exit 9\nif [ -e .env.local ] || [ -L .env.local ]; then echo ENV_WAS_VISIBLE >&2; exit 8; fi\nmkdir -p node_modules\nprintf installed > node_modules/.proof\n' >"$apply_fake_npm"
chmod +x "$apply_fake_npm"
printf '{"name":"fixture","private":true}\n' >"$repo/package.json"
printf '{"name":"fixture","lockfileVersion":3,"packages":{}}\n' >"$repo/package-lock.json"
git -C "$repo" add package.json package-lock.json
git -C "$repo" commit -qm "add lockfile"
wt="$(cd "$repo" && PATH="$fake_bin:$PATH" "$HELPER" prepare 3 alpha)"
[ "$wt" = "$TMP_ROOT/create/control-proj3" ] || fail "unexpected default worktree path: $wt"
[ "$(git -C "$wt" branch --show-current)" = proj/PROJ-3 ] || fail "wrong worktree branch"
[ -L "$wt/.env.local" ] || fail ".env.local is not a symlink"
[ "$(readlink "$wt/.env.local")" = "$repo/.env.local" ] || fail ".env.local link source is wrong"
[ -d "$wt/node_modules" ] && [ ! -L "$wt/node_modules" ] || fail "node_modules is not isolated"
jq -e --arg c "$repo" --arg w "$wt" '
  .base_sha and .branch == "proj/PROJ-3"
  and .worktree.control_path == $c and .worktree.path == $w
  and .worktree.env_link_status == "linked"
  and .worktree.database_mode == "shared"
  and .worktree.dependency_install == "installed"
  and .worktree.cleanup_status == "pending"
' "$wt/specs/PROJ-3-alpha/state.json" >/dev/null || fail "worktree state metadata invalid"
# The PROJ event log is telemetry, never a code change: an uncommitted append in the control checkout does not block P0.
mkdir -p "$repo/specs/PROJ-3-alpha/logs"; printf '{}\n' >>"$repo/specs/PROJ-3-alpha/logs/events.jsonl"
resume_output="$(cd "$repo" && PATH="$fake_bin:$PATH" "$HELPER" prepare 3 alpha 2>&1)"
wt_again="$(tail -n 1 <<<"$resume_output")"
[ "$wt_again" = "$wt" ] || fail "resume did not return the same path"
if grep -F 'SECRET=not-logged' <<<"$resume_output" >/dev/null; then fail "secret value leaked in prepare output"; fi
if (cd "$wt" && bash scripts/factory state set 3 alpha .worktree.dev_port '"bad"' >/dev/null 2>&1); then fail "state.sh accepted invalid worktree metadata"; fi
[ "$(jq -r .worktree.dev_port "$wt/specs/PROJ-3-alpha/state.json")" = null ] || fail "invalid state mutation changed worktree metadata"
ok "prepare creates and idempotently resumes an isolated persistent worktree"

fail_install_bin="$TMP_ROOT/fail-install-bin"
mkdir -p "$fail_install_bin"
printf '#!/usr/bin/env bash\nif [ -e .env.local ] || [ -L .env.local ]; then echo ENV_WAS_VISIBLE >&2; exit 43; fi\nexit 42\n' >"$fail_install_bin/npm"
chmod +x "$fail_install_bin/npm"
if (cd "$repo" && PATH="$fail_install_bin:$PATH" "$HELPER" prepare 3 alpha >"$TMP_ROOT/install-fail.out" 2>&1); then fail "failing dependency installer was accepted"; fi
[ -L "$wt/.env.local" ] && [ "$(readlink "$wt/.env.local")" = "$repo/.env.local" ] || fail "failed installer did not restore managed env link"
if grep -F 'SECRET=not-logged' "$TMP_ROOT/install-fail.out" >/dev/null; then fail "failing installer output leaked secret value"; fi
if grep -F 'ENV_WAS_VISIBLE' "$TMP_ROOT/install-fail.out" >/dev/null; then fail "managed env was visible to failing installer"; fi
ok "failed dependency install restores validated env state without exposing secrets"

rm -f "$repo/.env.local"
if (cd "$repo" && PATH="$fake_bin:$PATH" "$HELPER" prepare 3 alpha >"$TMP_ROOT/env-resume.out" 2>&1); then fail "resume accepted a stale env symlink"; fi
grep -F "stale or unmanaged" "$TMP_ROOT/env-resume.out" >/dev/null || fail "stale env refusal was not explicit"
[ "$(jq -r .worktree.env_link_status "$wt/specs/PROJ-3-alpha/state.json")" = linked ] || fail "failed resume wrote false env state"
ok "resume rejects a stale env symlink instead of recording not_present"

# Occupied target and env safety checks fail before a worktree is registered.
repo="$TMP_ROOT/occupied/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 4 beta absent
mkdir -p "$TMP_ROOT/occupied/control-proj4"
if (cd "$repo" && "$HELPER" prepare 4 beta >/dev/null 2>&1); then fail "occupied target was accepted"; fi
[ -z "$(git -C "$repo" worktree list --porcelain | awk '$1=="branch" && $2=="refs/heads/proj/PROJ-4"')" ] || fail "occupied target left a worktree"
ok "prepare rejects an occupied unregistered target"

repo="$TMP_ROOT/example/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 5 gamma example
if (cd "$repo" && "$HELPER" prepare 5 gamma >/dev/null 2>&1); then fail "example-only env was accepted"; fi
ok "prepare blocks when only .env.local.example exists"

repo="$TMP_ROOT/unignored/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 6 delta unignored
if (cd "$repo" && "$HELPER" prepare 6 delta >/dev/null 2>&1); then fail "unignored env was accepted"; fi
ok "prepare rejects an unignored .env.local"

repo="$TMP_ROOT/invalid-plan/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 11 invalid absent
cp "$PLAN_FIXTURES/config-missing-regression.json" "$repo/specs/PROJ-11-invalid/3-4_plan/wave-gate-config.json"
git -C "$repo" add specs/PROJ-11-invalid/3-4_plan/wave-gate-config.json
git -C "$repo" commit -qm "introduce plan drift"
if (cd "$repo" && "$HELPER" prepare 11 invalid >/dev/null 2>&1); then fail "invalid wave plan was accepted"; fi
git -C "$repo" show-ref --verify --quiet refs/heads/proj/PROJ-11 && fail "plan failure created the PROJ branch"
ok "prepare runs the wave-plan validator before creating anything"

repo="$TMP_ROOT/not-approved/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 21 rho absent
(cd "$repo" && bash scripts/factory state transition 21 rho P0 running >/dev/null)
git -C "$repo" add specs/PROJ-21-rho/state.json && git -C "$repo" commit -qm "state already advanced"
if (cd "$repo" && "$HELPER" prepare 21 rho >/dev/null 2>&1); then fail "non-CP1-approved state was accepted"; fi
git -C "$repo" show-ref --verify --quiet refs/heads/proj/PROJ-21 && fail "state failure created the PROJ branch"
ok "prepare requires CP1:approved in the committed control HEAD"

repo="$TMP_ROOT/tag-conflict/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 23 sigma absent
old_head="$(git -C "$repo" rev-parse HEAD)"
git -C "$repo" commit -q --allow-empty -m "new CP1 head"
git -C "$repo" tag proj-PROJ-23-base "$old_head"
if (cd "$repo" && "$HELPER" prepare 23 sigma >/dev/null 2>&1); then fail "conflicting base tag was accepted"; fi
git -C "$repo" show-ref --verify --quiet refs/heads/proj/PROJ-23 && fail "tag conflict left a branch"
[ ! -e "$TMP_ROOT/tag-conflict/control-proj23" ] || fail "tag conflict left a target path"
ok "base-tag conflicts fail before branch/worktree creation"

repo="$TMP_ROOT/lockfile-conflict/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 24 upsilon absent
printf '{"name":"fixture","private":true}\n' >"$repo/package.json"
printf '{"name":"fixture","lockfileVersion":3,"packages":{}}\n' >"$repo/package-lock.json"
: >"$repo/yarn.lock"
git -C "$repo" add package.json package-lock.json yarn.lock && git -C "$repo" commit -qm "conflicting lockfiles"
if (cd "$repo" && "$HELPER" prepare 24 upsilon >/dev/null 2>&1); then fail "multiple lockfiles were accepted"; fi
git -C "$repo" show-ref --verify --quiet refs/heads/proj/PROJ-24 && fail "lockfile conflict left a branch"
ok "prepare rejects ambiguous reproducible dependency installers"

# Nested app: install runs in app_root; declared ignored symlinks are created and survive cleanup.
repo="$TMP_ROOT/nested-app/control"
remote="$TMP_ROOT/nested-app/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 25 phi absent "$remote"
mkdir -p "$repo/app" "$repo/proto"
printf '{"name":"fixture","private":true}\n' >"$repo/app/package.json"
printf '{"name":"fixture","lockfileVersion":3,"packages":{}}\n' >"$repo/app/package-lock.json"
: >"$repo/proto/index.js"
printf 'node_modules\n' >>"$repo/.gitignore"
cfg="$repo/specs/PROJ-25-phi/3-4_plan/wave-gate-config.json"
jq '.app_root="app" | .worktree_links=[{path:"proto/node_modules",target:"app/node_modules"}]' "$cfg" >"$cfg.tmp" && mv "$cfg.tmp" "$cfg"
git -C "$repo" add -A && git -C "$repo" commit -qm "nested app"
nested_bin="$TMP_ROOT/nested-bin"; mkdir -p "$nested_bin"
printf '#!/usr/bin/env bash\n[ "$1" = ci ] || exit 9\n[ "$(basename "$PWD")" = app ] || exit 7\nmkdir -p node_modules\n' >"$nested_bin/npm"
chmod +x "$nested_bin/npm"
wt="$(cd "$repo" && PATH="$nested_bin:$PATH" "$HELPER" prepare 25 phi)"
[ "$(jq -r .worktree.dependency_install "$wt/specs/PROJ-25-phi/state.json")" = installed ] || fail "nested app dependencies were not installed"
[ -d "$wt/app/node_modules" ] && [ ! -e "$wt/node_modules" ] || fail "dependencies landed outside app_root"
[ "$(readlink "$wt/proto/node_modules")" = ../app/node_modules ] || fail "declared worktree link missing or wrong"
(cd "$repo" && PATH="$nested_bin:$PATH" "$HELPER" prepare 25 phi >/dev/null) || fail "prepare is not idempotent with declared links"
merged_pr_bin="$TMP_ROOT/merged-pr-nested"; mkdir -p "$merged_pr_bin"
printf '#!/usr/bin/env bash\n[ "$1 $2" = "mr view" ] || exit 9\nprintf "{\\"state\\":\\"merged\\"}\\n"\n' >"$merged_pr_bin/glab"; chmod +x "$merged_pr_bin/glab"
advance_to_p8_done "$wt" 25 phi
head="$(git -C "$wt" rev-parse HEAD)"
(cd "$repo" && PATH="$merged_pr_bin:$PATH" "$HELPER" cleanup 25 phi --ci-verified-head "$head" >"$TMP_ROOT/c.out" 2>&1) || { cat "$TMP_ROOT/c.out" >&2; jq -r .worktree.cleanup_reason "$wt/specs/PROJ-25-phi/state.json" >&2; fail "declared worktree link blocked cleanup"; }
ok "app_root installs in the nested app and worktree_links are created, idempotent and cleanup-safe"

repo="$TMP_ROOT/bad-link/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 26 chi absent
cfg="$repo/specs/PROJ-26-chi/3-4_plan/wave-gate-config.json"
jq '.worktree_links=[{path:"proto/node_modules",target:"missing"}]' "$cfg" >"$cfg.tmp" && mv "$cfg.tmp" "$cfg"
git -C "$repo" add -A && git -C "$repo" commit -qm "bad link"
if (cd "$repo" && "$HELPER" prepare 26 chi >/dev/null 2>&1); then fail "worktree link to a missing target was accepted"; fi
ok "worktree_links refuse non-ignored paths and missing targets"

repo="$TMP_ROOT/dirty-root/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 25 phi absent
printf dirty >"$repo/untracked.txt"
if (cd "$repo" && "$HELPER" prepare 25 phi >/dev/null 2>&1); then fail "dirty control checkout was accepted"; fi
rm -f "$repo/untracked.txt"
mkdir -p "$repo/subdir"
if (cd "$repo/subdir" && "$HELPER" prepare 25 phi >/dev/null 2>&1); then fail "non-root prepare was accepted"; fi
ok "prepare requires a clean control-checkout root"

# Explicit root and shared-resource lock default/override.
repo="$TMP_ROOT/custom/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 7 epsilon absent
custom_root="$TMP_ROOT/custom-worktrees"
wt="$(cd "$repo" && FACTORY_WORKTREE_ROOT="$custom_root" "$HELPER" prepare 7 epsilon)"
[ "$wt" = "$custom_root/control-proj7" ] || fail "FACTORY_WORKTREE_ROOT was ignored"
(cd "$wt" && "$HELPER" with-shared-lock -- sh -c 'printf locked > lock-proof')
[ -f "$wt/lock-proof" ] || fail "locked command did not run"
common="$(git -C "$wt" rev-parse --git-common-dir)"
case "$common" in /*) : ;; *) common="$wt/$common" ;; esac
[ -f "$(abspath "$common")/factory-shared-resources.lock" ] || fail "default common-dir lock missing"
override="$TMP_ROOT/custom-locks/auth.lock"
(cd "$wt" && FACTORY_SHARED_RESOURCE_LOCK="$override" "$HELPER" with-shared-lock -- true)
[ -f "$override" ] || fail "override lock missing"
shared_lock="$(abspath "$common")/factory-shared-resources.lock"
lock_acquire 7 exclusive 0 "$shared_lock"
set +e
(cd "$repo" && "$HELPER" with-shared-lock --timeout 0 -- true >/dev/null 2>&1)
lock_rc=$?
set -e
if command -v flock >/dev/null 2>&1; then flock -u 7; else rm -rf "$shared_lock.d"; fi
[ "$lock_rc" -eq 73 ] || fail "control/worktree callers did not contend on the common-dir lock"
if (cd "$wt" && FACTORY_SHARED_RESOURCE_LOCK=relative.lock "$HELPER" with-shared-lock -- true >/dev/null 2>&1); then fail "relative shared-lock override was accepted"; fi
ok "custom worktree root and shared-resource lock contract work"
}

shard_cleanup1() {
# An open PR must retain the ready worktree for review follow-up and bug fixes.
repo="$TMP_ROOT/open-pr/control"
remote="$TMP_ROOT/open-pr/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 30 beta absent "$remote"
printf 'app/dist/\n' >>"$repo/.gitignore"
git -C "$repo" add .gitignore && git -C "$repo" commit -qm "ignore build outputs"
wt="$(cd "$repo" && "$HELPER" prepare 30 beta)"
advance_to_p8_done "$wt" 30 beta
head="$(git -C "$wt" rev-parse HEAD)"
open_pr_bin="$TMP_ROOT/open-pr/bin"
mkdir -p "$open_pr_bin"
printf '#!/usr/bin/env bash\n[ "$1 $2" = "mr view" ] || exit 9\nprintf "{\\"state\\":\\"opened\\"}\\n"\n' >"$open_pr_bin/glab"
chmod +x "$open_pr_bin/glab"
mkdir -p "$wt/app/dist"; printf sentinel >"$wt/app/dist/retained.txt"
cp "$wt/specs/PROJ-30-beta/state.json" "$TMP_ROOT/open-state-before.json"
real_git="$(command -v git)"
cat >"$open_pr_bin/git" <<EOF
#!/usr/bin/env bash
case "\$*" in *"ls-files --others --ignored"*) touch "$TMP_ROOT/open-ignored-scan" ;; esac
exec "$real_git" "\$@"
EOF
chmod +x "$open_pr_bin/git"
rc=0
(cd "$repo" && PATH="$open_pr_bin:$PATH" "$HELPER" cleanup 30 beta --ci-verified-head "$head" >/dev/null 2>&1) || rc=$?
[ "$rc" -eq 2 ] || fail "open PR cleanup expected merge-wait exit 2, got $rc"
cmp "$TMP_ROOT/open-state-before.json" "$wt/specs/PROJ-30-beta/state.json" || fail "open PR cleanup changed state bytes"
[ ! -e "$TMP_ROOT/open-ignored-scan" ] || fail "open PR cleanup scanned ignored payloads"
[ -f "$wt/app/dist/retained.txt" ] || fail "open PR cleanup removed ignored evidence"
[ -d "$wt" ] || fail "open PR cleanup removed the worktree directory"
[ "$(jq -r '.phase + ":" + .status' "$wt/specs/PROJ-30-beta/state.json")" = P8:done ] || fail "open PR cleanup changed the sealed lifecycle"
ok "cleanup retains the worktree until the PR is merged"

# Successful cleanup: P8 seal, identical upstream and CI head, clean tree.
repo="$TMP_ROOT/cleanup/control"
remote="$TMP_ROOT/cleanup/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 8 zeta ignored "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 8 zeta)"
advance_to_p8_done "$wt" 8 zeta
mkdir -p "$wt/packages/example/node_modules/pkg"
printf generated >"$wt/packages/example/node_modules/pkg/index.js"
head="$(git -C "$wt" rev-parse HEAD)"
merged_pr_bin="$TMP_ROOT/merged-pr/bin"
mkdir -p "$merged_pr_bin"
printf '#!/usr/bin/env bash\n[ "$1 $2" = "mr view" ] || exit 9\nprintf "{\\"state\\":\\"merged\\"}\\n"\n' >"$merged_pr_bin/glab"
chmod +x "$merged_pr_bin/glab"
(cd "$repo" && PATH="$merged_pr_bin:$PATH" "$HELPER" cleanup 8 zeta --ci-verified-head "$head")
[ ! -e "$wt" ] || fail "successful cleanup kept worktree directory"
git -C "$repo" show-ref --verify --quiet refs/heads/proj/PROJ-8 || fail "cleanup deleted the PROJ branch"
[ "$(git -C "$repo" show proj/PROJ-8:specs/PROJ-8-zeta/state.json | jq -r .worktree.cleanup_status)" = removed ] || fail "durable removed status missing"
ok "cleanup removes only a clean, pushed, final-CI-verified worktree and keeps the branch"

repo="$TMP_ROOT/ignored-payload/control"
remote="$TMP_ROOT/ignored-payload/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 22 tau absent "$remote"
printf '.cache/\n' >>"$repo/.gitignore"
git -C "$repo" add .gitignore && git -C "$repo" commit -qm "ignore build cache"
wt="$(cd "$repo" && "$HELPER" prepare 22 tau)"
advance_to_p8_done "$wt" 22 tau
mkdir -p "$wt/.cache" && printf evidence >"$wt/.cache/result.bin"
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && PATH="$merged_pr_bin:$PATH" "$HELPER" cleanup 22 tau --ci-verified-head "$head" >/dev/null 2>&1); then fail "unexpected ignored payload was deleted"; fi
[ -f "$wt/.cache/result.bin" ] || fail "unexpected ignored payload was lost"
jq -e '.worktree.cleanup_reason | contains("unexpected ignored payloads") and contains(".cache/")' "$wt/specs/PROJ-22-tau/state.json" >/dev/null || fail "ignored payload retention reason missing"
ok "cleanup permits dependency/state-lock artifacts but retains unexpected ignored evidence"

# A caller-provided SHA cannot substitute for state-backed green CI evidence.
repo="$TMP_ROOT/ci-red/control"
remote="$TMP_ROOT/ci-red/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 10 theta absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 10 theta)"
advance_to_p8_done "$wt" 10 theta
(cd "$wt" && bash scripts/factory state set 10 theta .pr.ci '"red"' >/dev/null)
git -C "$wt" add specs/PROJ-10-theta/state.json
git -C "$wt" commit -qm "record red CI"
git -C "$wt" push -q
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && "$HELPER" cleanup 10 theta --ci-verified-head "$head" >/dev/null 2>&1); then fail "cleanup accepted red CI state"; fi
[ "$(jq -r .worktree.cleanup_status "$wt/specs/PROJ-10-theta/state.json")" = retained ] || fail "red CI did not retain worktree"
[ "$(jq -r .worktree.cleanup_reason "$wt/specs/PROJ-10-theta/state.json")" = "state does not record final CI as green" ] || fail "red CI reason missing"
ok "cleanup requires both a verified head argument and green CI state"

# Remaining cleanup protection classes: lifecycle/intent, verified head,
# upstream identity, and recorded topology. Each must preserve the worktree
# and write an exact retained reason through state.sh when the path is known.
repo="$TMP_ROOT/not-p8/control"
remote="$TMP_ROOT/not-p8/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 13 iota absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 13 iota)"
(cd "$wt" && bash scripts/factory state set 13 iota .pr '{"number":1,"url":"https://example.invalid/pr/1","ci":"green"}' >/dev/null)
(cd "$wt" && bash scripts/factory state set 13 iota .worktree.cleanup_status '"removed"' >/dev/null)
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && "$HELPER" cleanup 13 iota --ci-verified-head "$head" >/dev/null 2>&1); then fail "non-P8 state was cleaned"; fi
[ "$(jq -r .worktree.cleanup_reason "$wt/specs/PROJ-13-iota/state.json")" = "state is not P8:done" ] || fail "non-P8 reason missing"
ok "cleanup refuses lifecycle state other than P8:done"

repo="$TMP_ROOT/pending-intent/control"
remote="$TMP_ROOT/pending-intent/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 14 kappa absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 14 kappa)"
advance_to_p8_done "$wt" 14 kappa
(cd "$wt" && bash scripts/factory state set 14 kappa .worktree.cleanup_status '"pending"' >/dev/null)
git -C "$wt" add specs/PROJ-14-kappa/state.json && git -C "$wt" commit -qm "remove cleanup intent" && git -C "$wt" push -q
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && "$HELPER" cleanup 14 kappa --ci-verified-head "$head" >/dev/null 2>&1); then fail "pending cleanup intent was accepted"; fi
[ "$(jq -r .worktree.cleanup_reason "$wt/specs/PROJ-14-kappa/state.json")" = "cleanup was not sealed as removed in the final P8 commit" ] || fail "intent reason missing"
ok "cleanup requires removed intent in the sealed state"

repo="$TMP_ROOT/head-mismatch/control"
remote="$TMP_ROOT/head-mismatch/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 15 lambda absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 15 lambda)"
advance_to_p8_done "$wt" 15 lambda
if (cd "$repo" && "$HELPER" cleanup 15 lambda --ci-verified-head 0000000000000000000000000000000000000000 >/dev/null 2>&1); then fail "mismatched CI head was accepted"; fi
jq -e '.worktree.cleanup_reason | startswith("final CI verified 000000")' "$wt/specs/PROJ-15-lambda/state.json" >/dev/null || fail "CI-head mismatch reason missing"
ok "cleanup binds final CI evidence to the exact local HEAD"

repo="$TMP_ROOT/no-upstream/control"
remote="$TMP_ROOT/no-upstream/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 16 mu absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 16 mu)"
advance_to_p8_done "$wt" 16 mu
git -C "$wt" branch --unset-upstream
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && "$HELPER" cleanup 16 mu --ci-verified-head "$head" >/dev/null 2>&1); then fail "missing upstream was accepted"; fi
[ "$(jq -r .worktree.cleanup_reason "$wt/specs/PROJ-16-mu/state.json")" = "PROJ branch has no remote-tracking upstream" ] || fail "missing-upstream reason missing"
ok "cleanup refuses a branch without upstream"

repo="$TMP_ROOT/local-upstream/control"
remote="$TMP_ROOT/local-upstream/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 26 chi absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 26 chi)"
advance_to_p8_done "$wt" 26 chi
git -C "$wt" config branch.proj/PROJ-26.remote .
git -C "$wt" config branch.proj/PROJ-26.merge refs/heads/proj/PROJ-26
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && "$HELPER" cleanup 26 chi --ci-verified-head "$head" >/dev/null 2>&1); then fail "local upstream was accepted as pushed evidence"; fi
[ "$(jq -r .worktree.cleanup_reason "$wt/specs/PROJ-26-chi/state.json")" = "PROJ branch has no remote-tracking upstream" ] || fail "local-upstream reason missing"
ok "cleanup rejects local upstreams as proof of a pushed commit"

repo="$TMP_ROOT/upstream-mismatch/control"
remote="$TMP_ROOT/upstream-mismatch/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 17 nu absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 17 nu)"
advance_to_p8_done "$wt" 17 nu
printf local >"$wt/local-only.txt"
git -C "$wt" add local-only.txt && git -C "$wt" commit -qm "local only"
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && "$HELPER" cleanup 17 nu --ci-verified-head "$head" >/dev/null 2>&1); then fail "mismatched upstream was accepted"; fi
jq -e '.worktree.cleanup_reason | startswith("upstream ") and contains("does not match local HEAD")' "$wt/specs/PROJ-17-nu/state.json" >/dev/null || fail "upstream mismatch reason missing"
ok "cleanup requires upstream to equal the verified local HEAD"
}

shard_cleanup2() {
merged_pr_bin="$TMP_ROOT/merged-pr/bin"
mkdir -p "$merged_pr_bin"
printf '#!/usr/bin/env bash\n[ "$1 $2" = "mr view" ] || exit 9\nprintf "{\\"state\\":\\"merged\\"}\\n"\n' >"$merged_pr_bin/glab"
chmod +x "$merged_pr_bin/glab"

repo="$TMP_ROOT/stale-tracking/control"
remote="$TMP_ROOT/stale-tracking/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 29 aleph absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 29 aleph)"
advance_to_p8_done "$wt" 29 aleph
head="$(git -C "$wt" rev-parse HEAD)"
stale_tracking="$(git -C "$wt" rev-parse '@{upstream}')"
[ "$stale_tracking" = "$head" ] || fail "fixture upstream was not initially current"
git --git-dir="$remote" update-ref refs/heads/proj/PROJ-29 "$(git -C "$repo" rev-parse main)"
[ "$(git -C "$wt" rev-parse '@{upstream}')" = "$head" ] || fail "fixture did not preserve a stale local tracking ref"
if (cd "$repo" && "$HELPER" cleanup 29 aleph --ci-verified-head "$head" >/dev/null 2>&1); then fail "stale remote-tracking cache hid authoritative remote drift"; fi
jq -e '.worktree.cleanup_reason | startswith("upstream ") and contains("does not match local HEAD")' "$wt/specs/PROJ-29-aleph/state.json" >/dev/null || fail "authoritative remote mismatch reason missing"
ok "cleanup compares FETCH_HEAD instead of trusting stale remote-tracking state"

repo="$TMP_ROOT/path-mismatch/control"
remote="$TMP_ROOT/path-mismatch/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 18 xi absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 18 xi)"
advance_to_p8_done "$wt" 18 xi
(cd "$wt" && bash scripts/factory state set 18 xi .worktree.path '"/definitely/not/the/registered/path"' >/dev/null)
git -C "$wt" add specs/PROJ-18-xi/state.json && git -C "$wt" commit -qm "corrupt topology" && git -C "$wt" push -q
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && "$HELPER" cleanup 18 xi --ci-verified-head "$head" >/dev/null 2>&1); then fail "mismatched recorded path was accepted"; fi
[ "$(jq -r .worktree.cleanup_reason "$wt/specs/PROJ-18-xi/state.json")" = "registered path does not match state.worktree.path" ] || fail "path mismatch reason missing"
ok "cleanup validates recorded path/registration topology"

repo="$TMP_ROOT/branch-mismatch/control"
remote="$TMP_ROOT/branch-mismatch/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 19 omicron absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 19 omicron)"
advance_to_p8_done "$wt" 19 omicron
(cd "$wt" && bash scripts/factory state set 19 omicron .worktree.branch '"proj/PROJ-999"' >/dev/null)
git -C "$wt" add specs/PROJ-19-omicron/state.json && git -C "$wt" commit -qm "corrupt branch metadata" && git -C "$wt" push -q
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && "$HELPER" cleanup 19 omicron --ci-verified-head "$head" >/dev/null 2>&1); then fail "mismatched recorded branch was accepted"; fi
[ "$(jq -r .worktree.cleanup_reason "$wt/specs/PROJ-19-omicron/state.json")" = "registered branch does not match state.worktree.branch" ] || fail "branch mismatch reason missing"
ok "cleanup validates recorded branch topology"

repo="$TMP_ROOT/registration-conflict/control"
remote="$TMP_ROOT/registration-conflict/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 20 pi absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 20 pi)"
advance_to_p8_done "$wt" 20 pi
git -C "$wt" checkout -q --detach
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && "$HELPER" cleanup 20 pi --ci-verified-head "$head" >"$TMP_ROOT/registration.out" 2>&1); then fail "detached registration was accepted"; fi
[ -d "$wt" ] || fail "registration conflict removed the worktree"
grep -F "worktree retained: proj branch is not registered" "$TMP_ROOT/registration.out" >/dev/null || fail "registration conflict was not explicit"
[ "$(jq -r .worktree.cleanup_status "$wt/specs/PROJ-20-pi/state.json")" = retained ] || fail "detached registration did not mark retained"
[ "$(jq -r .worktree.cleanup_reason "$wt/specs/PROJ-20-pi/state.json")" = "proj branch is not registered to its recorded worktree (detached or conflicting registration)" ] || fail "detached registration reason missing"
ok "cleanup retains contradictory worktree registration with exact state-backed reason"

# Dirty cleanup is retained with a state.sh-authored exact reason.
repo="$TMP_ROOT/retained/control"
remote="$TMP_ROOT/retained/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 9 eta absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 9 eta)"
advance_to_p8_done "$wt" 9 eta
head="$(git -C "$wt" rev-parse HEAD)"
mkdir -p "$wt/specs/PROJ-9-eta/logs"; printf '{}\n' >>"$wt/specs/PROJ-9-eta/logs/events.jsonl" # telemetry alone is no dirt
printf dirty >"$wt/untracked.txt"
if (cd "$repo" && "$HELPER" cleanup 9 eta --ci-verified-head "$head" >/dev/null 2>&1); then fail "dirty cleanup succeeded"; fi
[ -d "$wt" ] || fail "dirty worktree was removed"
[ "$(jq -r .worktree.cleanup_status "$wt/specs/PROJ-9-eta/state.json")" = retained ] || fail "retained status missing"
[ "$(jq -r .worktree.cleanup_reason "$wt/specs/PROJ-9-eta/state.json")" = "worktree has tracked or untracked changes" ] || fail "retained reason is not exact"
[ "$(jq -r '.phase + ":" + .status' "$wt/specs/PROJ-9-eta/state.json")" = P8:blocked ] || fail "retained P8 cleanup was not made resumable"
ok "cleanup retains dirty worktrees and records the exact reason through state.sh"

if (cd "$repo" && "$HELPER" prepare 9 eta >/dev/null 2>&1); then fail "late P0 prepare reset an advanced retained worktree"; fi
[ "$(jq -r .worktree.cleanup_status "$wt/specs/PROJ-9-eta/state.json")" = retained ] || fail "late prepare erased retained status"
[ "$(jq -r .worktree.cleanup_reason "$wt/specs/PROJ-9-eta/state.json")" = "worktree has tracked or untracked changes" ] || fail "late prepare erased retained reason"
ok "late P0 resume cannot erase retained cleanup evidence"

# Simulated final git-remove refusal must also flip the durable local state.
rm -f "$wt/untracked.txt"
(cd "$wt" && bash scripts/factory state transition 9 eta P8 running >/dev/null)
(cd "$wt" && bash scripts/factory state set 9 eta .worktree.cleanup_status '"removed"' >/dev/null)
(cd "$wt" && bash scripts/factory state set 9 eta .worktree.cleanup_reason '"removed after final CI, upstream-head, and clean-tree verification"' >/dev/null)
(cd "$wt" && bash scripts/factory state transition 9 eta P8 done >/dev/null)
if [ -n "$(git -C "$wt" status --porcelain)" ]; then
  git -C "$wt" add specs/PROJ-9-eta/state.json
  git -C "$wt" commit -qm "reseal cleanup"
  git -C "$wt" push -q
fi
head="$(git -C "$wt" rev-parse HEAD)"
real_git="$(command -v git)"
fail_bin="$TMP_ROOT/fail-bin"
mkdir -p "$fail_bin"
printf '#!/usr/bin/env bash\nif [ "$1" = -C ] && [ "$3" = worktree ] && [ "$4" = remove ]; then exit 1; fi\nexec "$REAL_GIT" "$@"\n' >"$fail_bin/git"
chmod +x "$fail_bin/git"
if (cd "$repo" && PATH="$fail_bin:$merged_pr_bin:$PATH" REAL_GIT="$real_git" "$HELPER" cleanup 9 eta --ci-verified-head "$head" >/dev/null 2>&1); then fail "simulated git remove failure succeeded"; fi
[ "$(jq -r .worktree.cleanup_status "$wt/specs/PROJ-9-eta/state.json")" = retained ] || fail "remove failure did not retain state"
jq -e '.worktree.cleanup_reason | startswith("git refused to remove")' "$wt/specs/PROJ-9-eta/state.json" >/dev/null || fail "remove failure reason missing"
ok "git worktree remove failure falls back to retained state"
}

shard_runner() {
# P0 runner integration: the writer creates/seals the worktree, then the
# runner re-execs exactly once in that path. A forged guard in the control
# checkout is rejected instead of recursing.
repo="$TMP_ROOT/runner/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 12 runner absent
runner_bin="$TMP_ROOT/runner-bin"
mkdir -p "$runner_bin"
printf '#!/usr/bin/env bash\nif [ "${1:-}" = login ] && [ "${2:-}" = status ]; then exit 0; fi\nexit 0\n' >"$runner_bin/codex"
printf '#!/usr/bin/env bash\nset -euo pipefail\nwt="$(cd "$RUNNER_TEST_CONTROL" && "$RUNNER_TEST_HELPER" prepare "$FACTORY_PROJ" "$FACTORY_THEME")"\ncp "$RUNNER_TEST_HELPER" "$wt/scripts/worktree.sh"\ncp "$RUNNER_TEST_VALIDATOR" "$wt/scripts/validate-wave-plan.mjs"\ncp "$(dirname "$RUNNER_TEST_VALIDATOR")/document-parser.mjs" "$wt/scripts/document-parser.mjs"\nchmod +x "$wt/scripts/worktree.sh" "$wt/scripts/validate-wave-plan.mjs"\n(cd "$wt" && bash scripts/factory state transition "$FACTORY_PROJ" "$FACTORY_THEME" P0 running >/dev/null)\n(cd "$wt" && bash scripts/factory state transition "$FACTORY_PROJ" "$FACTORY_THEME" P0 done >/dev/null)\ngit -C "$wt" add -A\ngit -C "$wt" commit -qm "seal P0"\n' >"$runner_bin/claude"
chmod +x "$runner_bin/codex" "$runner_bin/claude"
runner_out="$TMP_ROOT/runner.out"
(cd "$repo" && \
  PATH="$runner_bin:$PATH" \
  RUNNER_TEST_CONTROL="$repo" \
  RUNNER_TEST_HELPER="$HELPER" \
  RUNNER_TEST_VALIDATOR="$ROOT/skills/beerfac_4_plan-implementation/scripts/validate-wave-plan.mjs" \
  "$ROOT/runner/run-phase.sh" P0 12 runner --timeout 30 >"$runner_out" 2>&1) || { cat "$runner_out" >&2; fail "runner P0 exited non-zero"; }
[ "$(grep -c 're-entering persistent PROJ worktree exactly once' "$runner_out")" -eq 1 ] || { cat "$runner_out" >&2; fail "runner did not re-exec exactly once"; }
wt="$TMP_ROOT/runner/control-proj12"
[ "$(jq -r '.phase + ":" + .status' "$wt/specs/PROJ-12-runner/state.json")" = P0:done ] || fail "runner worktree state is not P0:done"
if (cd "$repo" && FACTORY_WORKTREE_REEXEC=1 "$ROOT/runner/run-phase.sh" P0 12 runner >"$TMP_ROOT/guard.out" 2>&1); then
  fail "forged re-exec guard in control checkout was accepted"
fi
grep -F "re-exec guard" "$TMP_ROOT/guard.out" >/dev/null || fail "guard refusal was not explicit"
ok "runner re-enters the P0 worktree exactly once and rejects guard recursion/path mismatch"

restart_out="$TMP_ROOT/runner-restart.out"
(cd "$repo" && \
  PATH="$runner_bin:$PATH" \
  RUNNER_TEST_CONTROL="$repo" \
  RUNNER_TEST_HELPER="$HELPER" \
  RUNNER_TEST_VALIDATOR="$ROOT/skills/beerfac_4_plan-implementation/scripts/validate-wave-plan.mjs" \
  "$ROOT/runner/run-phase.sh" P0 12 runner --timeout 30 >"$restart_out" 2>&1)
grep -F "registered PROJ worktree is already P0:done before runner restart" "$restart_out" >/dev/null || { cat "$restart_out" >&2; fail "P0 crash-window restart launched another writer"; }
ok "runner restart discovers an already sealed P0 target before spawning"

repo="$TMP_ROOT/runner-auto/control"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 27 omega absent
auto_bin="$TMP_ROOT/runner-auto-bin"
mkdir -p "$auto_bin"
printf '#!/usr/bin/env bash\nif [ "${1:-}" = login ] && [ "${2:-}" = status ]; then exit 0; fi\nexit 0\n' >"$auto_bin/codex"
printf '#!/usr/bin/env bash\nset -euo pipefail\nif [ "$(pwd -P)" = "$(cd -P "$RUNNER_TEST_CONTROL" && pwd)" ]; then\n  wt="$(cd "$RUNNER_TEST_CONTROL" && "$RUNNER_TEST_HELPER" prepare "$FACTORY_PROJ" "$FACTORY_THEME")"\n  cp "$RUNNER_TEST_HELPER" "$wt/scripts/worktree.sh"\n  cp "$RUNNER_TEST_VALIDATOR" "$wt/scripts/validate-wave-plan.mjs"\ncp "$(dirname "$RUNNER_TEST_VALIDATOR")/document-parser.mjs" "$wt/scripts/document-parser.mjs"\n  printf "process.exit(0)\\n" >"$wt/scripts/quality.mjs"\n  chmod +x "$wt/scripts/worktree.sh" "$wt/scripts/validate-wave-plan.mjs" "$wt/scripts/quality.mjs"\n  (cd "$wt" && bash scripts/factory state transition "$FACTORY_PROJ" "$FACTORY_THEME" P0 running >/dev/null)\n  (cd "$wt" && bash scripts/factory state transition "$FACTORY_PROJ" "$FACTORY_THEME" P0 done >/dev/null)\n  git -C "$wt" add -A && git -C "$wt" commit -qm "seal P0"\n  exit 0\nfi\nphase="$(bash scripts/factory state get "$FACTORY_PROJ" "$FACTORY_THEME" .phase)"\nif [ "$phase" = P0 ]; then\n  printf "%%s\\n" "$PWD" >"$RUNNER_TEST_P5_PWD"\n  bash scripts/factory state transition "$FACTORY_PROJ" "$FACTORY_THEME" P5 running >/dev/null\n  bash scripts/factory state transition "$FACTORY_PROJ" "$FACTORY_THEME" P5 done >/dev/null\n  git add -A && git commit -qm "seal P5"\n  exit 0\nfi\nexit 42\n' >"$auto_bin/claude"
chmod +x "$auto_bin/codex" "$auto_bin/claude"
set +e
(cd "$repo" && \
  PATH="$auto_bin:$PATH" \
  RUNNER_TEST_CONTROL="$repo" \
  RUNNER_TEST_HELPER="$HELPER" \
  RUNNER_TEST_VALIDATOR="$ROOT/skills/beerfac_4_plan-implementation/scripts/validate-wave-plan.mjs" \
  RUNNER_TEST_P5_PWD="$TMP_ROOT/p5-pwd" \
  "$ROOT/runner/run-phase.sh" auto 27 omega --timeout 30 >"$TMP_ROOT/runner-auto.out" 2>&1)
auto_rc=$?
set -e
[ "$auto_rc" -eq 1 ] || { cat "$TMP_ROOT/runner-auto.out" >&2; fail "runner auto fixture should stop deliberately at P6"; }
p5_actual="$(cat "$TMP_ROOT/p5-pwd" 2>/dev/null || echo missing)"
[ "$p5_actual" = "$TMP_ROOT/runner-auto/control-proj27" ] || { cat "$TMP_ROOT/runner-auto.out" >&2; fail "P5 did not launch in the persistent worktree (actual=$p5_actual expected=$TMP_ROOT/runner-auto/control-proj27)"; }
[ "$(grep -c 're-entering persistent PROJ worktree exactly once' "$TMP_ROOT/runner-auto.out")" -eq 1 ] || fail "auto runner re-exec count was not one"
ok "runner launches the following P5 phase inside the re-entered worktree"

set +e
(cd "$repo" && \
  PATH="$auto_bin:$PATH" \
  RUNNER_TEST_CONTROL="$repo" \
  RUNNER_TEST_HELPER="$HELPER" \
  RUNNER_TEST_VALIDATOR="$ROOT/skills/beerfac_4_plan-implementation/scripts/validate-wave-plan.mjs" \
  RUNNER_TEST_P5_PWD="$TMP_ROOT/p5-pwd" \
  "$ROOT/runner/run-phase.sh" auto 27 omega --timeout 30 >"$TMP_ROOT/runner-advanced-restart.out" 2>&1)
advanced_rc=$?
set -e
[ "$advanced_rc" -eq 1 ] || fail "advanced restart fixture should stop deliberately in P6"
grep -E "registered PROJ worktree is already P[5-8]:" "$TMP_ROOT/runner-advanced-restart.out" >/dev/null || { cat "$TMP_ROOT/runner-advanced-restart.out" >&2; fail "advanced control-checkout restart relaunched P0"; }
ok "auto restart re-enters an advanced PROJ lifecycle without relaunching P0"

# Pending receipts are shared by both checkouts: route state writes to the
# registered PROJ worktree before reconciling a killed supervisor.
wt="$TMP_ROOT/runner-auto/control-proj27"
control_before="$(cd "$repo" && bash scripts/factory state get 27 omega '.phase + ":" + .status')"
(cd "$wt"
 if [ "$(bash scripts/factory state get 27 omega .phase)" = P5 ]; then
   bash scripts/factory state transition 27 omega P5 running >/dev/null
   bash scripts/factory state transition 27 omega P5 done >/dev/null
 fi
 bash scripts/factory state transition 27 omega P6 running >/dev/null
 bash scripts/factory state transition 27 omega P6 done >/dev/null)
journal_dir="$repo/.git/factory-runs/PROJ-27-omega"
sleep 30 & stale_owner=$!
node "$ROOT/runner/lane-journal.mjs" start "$journal_dir" stale-routing "$stale_owner" P6 claude writer fixture.out >/dev/null
kill "$stale_owner"; wait "$stale_owner" 2>/dev/null || true
routing_rc=0
(cd "$repo" && "$ROOT/runner/run-phase.sh" P6 27 omega --timeout 1 >"$TMP_ROOT/routing.out" 2>&1) || routing_rc=$?
[ "$routing_rc" -ne 0 ] || fail "stale worktree receipt was skipped"
[ "$(cd "$wt" && bash scripts/factory state get 27 omega '.phase + ":" + .status')" = P6:blocked ] || { cat "$TMP_ROOT/routing.out" >&2; fail "stale receipt parked control instead of registered PROJ worktree"; }
[ "$(cd "$repo" && bash scripts/factory state get 27 omega '.phase + ":" + .status')" = "$control_before" ] || fail "receipt reconciliation changed the control checkout lifecycle"
ok "stale-receipt restart routes to registered worktree before parking state"


PREFLIGHT="$ROOT/skills/beerfac_5_implementing/scripts/preflight.sh"
grep -F 'git "$FORGE_CLI" claude node jq coderabbit unlink' "$PREFLIGHT" >/dev/null || fail "preflight hard-tool list lacks worktree lifecycle tools"
jq -e '[.frontend.routes[]?] | length > 0' "$PLAN_FIXTURES/config-protected-e2e-valid.json" >/dev/null || fail "frontend routes were not detected"
grep -F '[.frontend.routes[]?] | length > 0' "$PREFLIGHT" >/dev/null || fail "preflight does not use frontend route detection"
ok "preflight hard-checks worktree tools and detects frontend routes"

grep -F 'FACTORY_RUNNER_DIR' "$ROOT/skills/beerfac_5_implementing/scripts/render.mjs" >/dev/null || fail "report resume command does not resolve the actual runner"
if grep -F 'git -C "${s.worktree.control_path}" worktree remove' "$ROOT/skills/beerfac_5_implementing/scripts/render.mjs" >/dev/null; then fail "report still recommends raw worktree removal"; fi
ok "reports render a target-cwd P8 resume through the actual runner path"
}

shard_delivery_pressure() {
CI_POLL="$ROOT/skills/beerfac_8_delivery/scripts/delivery.sh"
ci_bin="$TMP_ROOT/ci-bin"
mkdir -p "$ci_bin"
# glab stub: `mr view` answers the head GL_HEAD_FIRST on its first call and GL_HEAD_SECOND afterwards, with
# state GL_MR_STATE; `api …/pipelines` prints GL_PIPELINES_FILE; `api …/repository/commits/<sha>` prints
# the parents listed for that sha in GL_PARENTS_FILE (none listed: no parents).
cat >"$ci_bin/glab" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
if [ "$1 $2" = "mr view" ]; then
  count=0; [ ! -f "$GL_MR_COUNT" ] || count="$(cat "$GL_MR_COUNT")"
  count=$((count + 1)); printf "%s" "$count" >"$GL_MR_COUNT"
  if [ "$count" -eq 1 ]; then head="$GL_HEAD_FIRST"; else head="$GL_HEAD_SECOND"; fi
  printf '{"state":"%s","sha":"%s"}\n' "${GL_MR_STATE:-merged}" "$head"
elif [ "$1" = api ]; then
  case "$2" in
    */merge_requests/*/pipelines) cat "$GL_PIPELINES_FILE" ;;
    */repository/commits/*) jq -c --arg s "${2##*/}" '{parent_ids: (.[$s] // [])}' "${GL_PARENTS_FILE:-/dev/null}" 2>/dev/null || printf '{"parent_ids":[]}\n' ;;
    *) exit 9 ;;
  esac
else
  exit 9
fi
STUB
chmod +x "$ci_bin/glab"
head_a=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
head_b=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
pipelines() { jq -cn --arg sha "$1" --arg status "${2:-success}" --arg source "${3:-push}" '[{id:1,sha:$sha,status:$status,source:$source}]'; } # one pipeline on <sha>
ci_poll() { PATH="$ci_bin:$PATH" GL_PIPELINES_FILE="$TMP_ROOT/gl-pipelines.json" GL_MR_COUNT="$TMP_ROOT/gl-count-$1" GL_HEAD_FIRST="$2" GL_HEAD_SECOND="$3" bash "$CI_POLL" poll 1 "$4" "$5"; }
pipelines "$head_a" >"$TMP_ROOT/gl-pipelines.json"
if ci_poll 1 "$head_b" "$head_b" 1 "$head_a" >/dev/null 2>&1; then fail "ci-poll accepted a pre-poll expected-head mismatch"; fi
if ci_poll 2 "$head_a" "$head_b" 1 "$head_a" >/dev/null 2>&1; then fail "ci-poll accepted a PR-head change during polling"; fi
ci_poll 3 "$head_a" "$head_a" 0 "$head_a" >/dev/null 2>&1 || fail "ci-poll rejected a green pipeline on the expected head"
ok "final CI polling binds and rechecks the exact expected PR head"

# A pipeline of another commit proves nothing about this head. A merged-results pipeline is the exception:
# it runs on a merge commit whose parents are the target and the head.
merge_sha=cccccccccccccccccccccccccccccccccccccccc
pipelines "$merge_sha" success merge_request_event >"$TMP_ROOT/gl-pipelines.json"
jq -cn --arg m "$merge_sha" --arg h "$head_a" '{($m): ["dddddddddddddddddddddddddddddddddddddddd", $h]}' >"$TMP_ROOT/gl-parents.json"
GL_PARENTS_FILE="$TMP_ROOT/gl-parents.json" ci_poll 4 "$head_a" "$head_a" 0 "$head_a" >/dev/null 2>&1 || fail "ci-poll ignored a merged-results pipeline of the head"
rc=0; ci_poll 5 "$head_a" "$head_a" 0 "$head_a" >/dev/null 2>"$TMP_ROOT/ci-poll-foreign.out" || rc=$?
[ "$rc" -eq 2 ] && grep -q "no CI run appeared" "$TMP_ROOT/ci-poll-foreign.out" || fail "ci-poll counted a pipeline of another commit (rc $rc)"
pipelines "$head_a" failed >"$TMP_ROOT/gl-pipelines.json"
rc=0; ci_poll 6 "$head_a" "$head_a" 0 "$head_a" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 1 ] || fail "ci-poll did not report a failed pipeline as red (rc $rc)"
ok "ci-poll counts only pipelines of the head, merged-results pipelines included, and reports a failed one"

# An external status check (a review bot) runs no CI job of the project: GitLab shows it as a pipeline of
# source "external" on the head. ci-poll must keep waiting on it instead of declaring green.
jq -cn --arg sha "$head_a" '[{id:1,sha:$sha,status:"success",source:"push"},{id:2,sha:$sha,status:"pending",source:"external"}]' >"$TMP_ROOT/gl-pipelines.json"
if ci_poll 7 "$head_a" "$head_a" 0 "$head_a" >/dev/null 2>"$TMP_ROOT/ci-poll-pending.out"; then
  fail "ci-poll declared green while an external status check was still pending"
fi
grep -q "TIMEOUT" "$TMP_ROOT/ci-poll-pending.out" || fail "ci-poll did not report the pending external check as the wait reason"
ok "ci-poll waits on pending external status checks, not just the project's own pipelines"

# P8 crash-window resume: durable P8:done+removed with a live registered path
# must not be skipped by either run_one_phase or the outer auto loop.
repo="$TMP_ROOT/p8-resume/control"
remote="$TMP_ROOT/p8-resume/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 28 psi absent "$remote"
wt="$(cd "$repo" && "$HELPER" prepare 28 psi)"
cp "$HELPER" "$wt/scripts/worktree.sh"
cp "$(dirname "$HELPER")/compat.sh" "$wt/scripts/compat.sh"
cp "$CI_POLL" "$wt/scripts/delivery.sh"
cp "$ROOT/skills/beerfac_factory/scripts/factory" "$wt/scripts/factory"
chmod +x "$wt/scripts/worktree.sh" "$wt/scripts/delivery.sh" "$wt/scripts/factory"
advance_to_p8_done "$wt" 28 psi
head="$(git -C "$wt" rev-parse HEAD)"
pipelines "$head" >"$TMP_ROOT/gl-pipelines.json"
resume_out="$TMP_ROOT/p8-resume.out"
set +e
(cd "$wt" && \
  PATH="$ci_bin:$PATH" \
  GL_PIPELINES_FILE="$TMP_ROOT/gl-pipelines.json" \
  GL_MR_STATE=opened GL_MR_COUNT="$TMP_ROOT/gl-count-open" GL_HEAD_FIRST="$head" GL_HEAD_SECOND="$head" \
  "$ROOT/runner/run-phase.sh" auto 28 psi --timeout 30 >"$resume_out" 2>&1)
resume_rc=$?
set -e
[ "$resume_rc" -eq 0 ] || { cat "$resume_out" >&2; fail "open-PR P8 wait failed with $resume_rc"; }
[ -d "$wt" ] || { cat "$resume_out" >&2; fail "runner removed the open-PR worktree"; }
[ "$(jq -r '.phase + ":" + .status' "$wt/specs/PROJ-28-psi/state.json")" = P8:done ] || fail "open-PR runner wait changed the sealed lifecycle"
grep -F "persistent worktree retained until merge" "$resume_out" >/dev/null || fail "runner did not report the successful open-PR wait"
set +e
(cd "$wt" && \
  PATH="$ci_bin:$PATH" \
  GL_PIPELINES_FILE="$TMP_ROOT/gl-pipelines.json" \
  GL_MR_COUNT="$TMP_ROOT/gl-count-resume" GL_HEAD_FIRST="$head" GL_HEAD_SECOND="$head" \
  "$ROOT/runner/run-phase.sh" auto 28 psi --timeout 30 >>"$resume_out" 2>&1)
resume_rc=$?
set -e
[ "$resume_rc" -eq 0 ] || { cat "$resume_out" >&2; fail "post-merge P8 resume failed with $resume_rc"; }
[ ! -e "$wt" ] || { cat "$resume_out" >&2; fail "auto skipped unfinished post-seal P8 cleanup"; }
grep -F "P8 seal already exists but worktree cleanup is unfinished" "$resume_out" >/dev/null || fail "P8 finalization resume was not explicit"
ok "auto waits with an open PR and removes the worktree on a later post-merge rerun"

# SC-10: install pressure never launches npm and preserves the infrastructure exit.
fake_bin="$TMP_ROOT/fake-bin"; mkdir -p "$fake_bin"
pressure_repo="$TMP_ROOT/pressure/control"
mkdir -p "$(dirname "$pressure_repo")"
init_repo "$pressure_repo" 91 pressure absent
printf '{"name":"resource-fixture","private":true}\n' >"$pressure_repo/package.json"
printf '{"lockfileVersion":3,"packages":{}}\n' >"$pressure_repo/package-lock.json"
pressure_config="$pressure_repo/specs/PROJ-91-pressure/3-4_plan/wave-gate-config.json"
jq '.resources={min_available_mb:1024,wait_seconds:0}' "$pressure_config" >"$TMP_ROOT/config-new"
mv "$TMP_ROOT/config-new" "$pressure_config"
git -C "$pressure_repo" add .
git -C "$pressure_repo" commit -qm "pressure fixture"
printf 'MemAvailable: 100 kB\n' >"$TMP_ROOT/meminfo"
printf '#!/usr/bin/env bash\necho called >"$RESOURCE_INSTALL_MARKER"\nexit 0\n' >"$fake_bin/npm"
export RESOURCE_INSTALL_MARKER="$TMP_ROOT/install-child"
rc=0
(cd "$pressure_repo" && PATH="$fake_bin:$PATH" FACTORY_MEMINFO_FILE="$TMP_ROOT/meminfo" FACTORY_CGROUP_DIR="$TMP_ROOT/no-cgroup" FACTORY_RESOURCE_LOCK_DIR="$TMP_ROOT/resources" "$HELPER" prepare 91 pressure >"$TMP_ROOT/pressure.log" 2>&1) || rc=$?
[ "$rc" -eq 77 ] || fail "install pressure must return 77, got $rc: $(cat "$TMP_ROOT/pressure.log")"
[ ! -e "$RESOURCE_INSTALL_MARKER" ] || fail "install pressure launched npm"
ok "dependency installer refuses pressure before launch"
}

shard_eventlog() {
# The PROJ event log survives the PROJ worktree. Single-repo: one log in the control checkout before prepare, during
# P0..P8 and after cleanup (a worktree-local copy is absorbed, never deleted); a failed absorb retains the worktree.
# Multi-repo: the shared projects folder holds the one log of every checkout.
export FACTORY_LOG_STRICT=1
LOG_SOURCE="$ROOT/skills/beerfac_5_implementing/scripts/log.mjs"
TIMELINE="$ROOT/skills/beerfac_5_implementing/scripts/timeline.mjs"
merged_pr_bin="$TMP_ROOT/eventlog-merged/bin"
mkdir -p "$merged_pr_bin"
printf '#!/usr/bin/env bash\n[ "$1 $2" = "mr view" ] || exit 9\nprintf "{\\"state\\":\\"merged\\"}\\n"\n' >"$merged_pr_bin/glab"
chmod +x "$merged_pr_bin/glab"
add_log_helper() { # repo — the synced log.mjs next to state.sh (state transitions log through it)
  cp "$LOG_SOURCE" "$(dirname "$LOG_SOURCE")/projects-root.mjs" "$1/scripts/"
  git -C "$1" add scripts && git -C "$1" commit -qm "sync log helper"
  [ -z "$(git -C "$1" remote)" ] || git -C "$1" push -q
}
ids() { jq -r .id "$@" | sort; } # the event ids of the given log files
emit() { (cd "$1" && bash scripts/factory log emit "${@:2}" >/dev/null) || fail "factory log emit in $1 failed"; }
stray_events() { # proj theme out — valid events of the PROJ written elsewhere (an old or early worktree-local write)
  local scratch="$TMP_ROOT/eventlog-scratch-$1"
  mkdir -p "$scratch/specs/PROJ-$1-$2"
  (cd "$scratch" && for i in 1 2; do node "$LOG_SOURCE" emit "$1" "$2" check.completed --data "{\"check\":\"stray-$i\"}" --echo; done) >"$3"
}

# --- single-repo: the canonical log lives in the control checkout ---
repo="$TMP_ROOT/eventlog/control"; remote="$TMP_ROOT/eventlog/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 40 log absent "$remote"
add_log_helper "$repo"
canon="$repo/specs/PROJ-40-log/logs/events.jsonl"
emit "$repo" 40 log check.completed --data '{"check":"concept"}'
(cd "$repo" && bash scripts/factory log loop 40 log close --kind cross_review --cap 3 --iterations 1 --outcome first_pass >/dev/null)
[ "$(wc -l <"$canon")" -ge 1 ] || fail "control events before prepare were not written"
wt="$(cd "$repo" && "$HELPER" prepare 40 log)" || fail "prepare refused a control checkout with an untracked event log"
[ "$(cd "$wt" && bash scripts/factory log path 40 log)" = "$canon" ] || fail "factory log path in the worktree must name the control checkout's log"
[ "$(cd "$repo" && bash scripts/factory log path 40 log)" = "$canon" ] || fail "factory log path in the control checkout"
emit "$wt" 40 log gate.round --wave 1 --data '{"round":1}'
advance_to_p8_done "$wt" 40 log # state.sh transitions in the worktree log through log.mjs
[ ! -e "$wt/specs/PROJ-40-log/logs" ] || fail "the worktree must not hold its own event log"
git -C "$wt" ls-tree -r --name-only HEAD | grep -q '/logs/' && fail "the PROJ branch must not carry the event log"
jq -e -s 'map(select(.type == "phase.changed" and .data.to == "P8:done")) | length == 1' "$canon" >/dev/null \
  || fail "worktree transitions must reach the control checkout's log"
emit "$wt" 40 log check.completed --phase P8 --data '{"check":"ci"}' # after the P8 seal (the final CI poll)
total="$(wc -l <"$canon")"
for dir in "$wt" "$repo"; do
  [ "$(cd "$dir" && bash scripts/factory log query 40 log --json | jq length)" = "$total" ] || fail "query in $dir must see all $total events"
  [ "$(cd "$dir" && node "$TIMELINE" 40 log --format json --now 2030-01-01T00:00:00Z | jq .telemetry.events)" = "$total" ] \
    || fail "timeline in $dir must read all $total events"
done
# A stray worktree-local log (written before this change or while the control checkout was gone): absorbed, no duplicates.
stray="$TMP_ROOT/eventlog/stray.jsonl"
stray_events 40 log "$stray"
head -n 1 "$canon" >>"$stray" # one event the log already has
mkdir -p "$wt/specs/PROJ-40-log/logs"; cp "$stray" "$wt/specs/PROJ-40-log/logs/events.jsonl"
expected="$(ids "$canon" "$stray" | sort -u)"
head="$(git -C "$wt" rev-parse HEAD)"
(cd "$repo" && PATH="$merged_pr_bin:$PATH" "$HELPER" cleanup 40 log --ci-verified-head "$head" 2>/dev/null) || fail "cleanup with a worktree-local event log failed"
[ ! -e "$wt" ] || fail "cleanup kept the worktree"
[ "$(ids "$canon")" = "$expected" ] || fail "cleanup lost or duplicated events"
[ "$(ids "$canon" | uniq -d)" = "" ] || fail "duplicate event ids after cleanup"
for _ in 1 2; do
  [ "$(cd "$repo" && bash scripts/factory log absorb 40 log --from "$stray" 2>/dev/null)" = 0 ] || fail "absorb must be idempotent"
done
[ "$(wc -l <"$canon")" = $((total + 2)) ] || fail "the control log must hold every event: $total + 2 stray"
jq -e -s 'map(select(.data.check == "ci" or .data.check == "stray-1" or .data.check == "stray-2")) | length == 3' "$canon" >/dev/null \
  || fail "the post-seal and stray events must survive cleanup"
ok "single-repo: one event log in the control checkout across prepare, P0..P8 and cleanup; stray copy absorbed once"

# --- single-repo, log committed on main before prepare: the worktree's base copy is absorbed (nothing new), the PROJ
# branch never changes it, and pulling the merged main into the control checkout keeps its uncommitted appends ---
repo="$TMP_ROOT/eventlog-base/control"; remote="$TMP_ROOT/eventlog-base/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 41 base absent "$remote"
add_log_helper "$repo"
canon="$repo/specs/PROJ-41-base/logs/events.jsonl"
emit "$repo" 41 base check.completed --data '{"check":"plan"}'
git -C "$repo" add specs/PROJ-41-base/logs && git -C "$repo" commit -qm "CP1 artifacts with the event log" && git -C "$repo" push -q
wt="$(cd "$repo" && "$HELPER" prepare 41 base)"
advance_to_p8_done "$wt" 41 base
[ "$(git -C "$wt" diff --name-only "$(git -C "$repo" rev-parse main)" HEAD -- specs/PROJ-41-base/logs)" = "" ] || fail "the PROJ branch changed the event log"
total="$(wc -l <"$canon")"
merger="$TMP_ROOT/eventlog-base/merger"
git clone -q -b main "$remote" "$merger"
git -C "$merger" -c user.name=T -c user.email=t@example.invalid merge -q --no-ff -m "merge PROJ-41" origin/proj/PROJ-41
git -C "$merger" push -q origin main
head="$(git -C "$wt" rev-parse HEAD)"
(cd "$repo" && PATH="$merged_pr_bin:$PATH" "$HELPER" cleanup 41 base --ci-verified-head "$head" 2>/dev/null) || fail "cleanup with a committed base log failed"
[ ! -e "$wt" ] && [ "$(wc -l <"$canon")" = "$total" ] || fail "absorbing the base copy must add nothing"
git -C "$repo" pull -q --no-rebase origin main || fail "pulling the merged main failed next to the uncommitted event log"
[ "$(wc -l <"$canon")" = "$total" ] && [ "$(ids "$canon" | uniq -d)" = "" ] || fail "the pull changed the control log"
git -C "$repo" add specs/PROJ-41-base/logs && git -C "$repo" commit -qm "PROJ-41 event log" || fail "the log cannot be committed on main"
ok "single-repo: a committed log stays off the PROJ branch, so pulling main keeps the control checkout's appends"

# --- a failed absorb retains the worktree with its events ---
repo="$TMP_ROOT/eventlog-retain/control"; remote="$TMP_ROOT/eventlog-retain/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 42 keep absent "$remote"
add_log_helper "$repo"
wt="$(cd "$repo" && "$HELPER" prepare 42 keep)"
advance_to_p8_done "$wt" 42 keep
mkdir -p "$wt/specs/PROJ-42-keep/logs"; stray_events 42 keep "$wt/specs/PROJ-42-keep/logs/events.jsonl"
mkdir "$repo/specs/PROJ-42-keep/logs/.events.lock" # a live writer holds the control log
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && PATH="$merged_pr_bin:$PATH" FACTORY_LOG_LOCK_TIMEOUT_MS=200 FACTORY_LOG_STRICT= "$HELPER" cleanup 42 keep --ci-verified-head "$head" \
  >"$TMP_ROOT/eventlog-retain.out" 2>&1); then fail "cleanup removed a worktree whose event log could not be absorbed"; fi
rmdir "$repo/specs/PROJ-42-keep/logs/.events.lock"
[ -d "$wt" ] && [ "$(jq -s length "$wt/specs/PROJ-42-keep/logs/events.jsonl")" = 2 ] || fail "the unabsorbed events were lost"
[ "$(jq -r .worktree.cleanup_status "$wt/specs/PROJ-42-keep/state.json")" = retained ] || fail "absorb failure did not retain"
jq -e '.worktree.cleanup_reason | contains("could not be absorbed")' "$wt/specs/PROJ-42-keep/state.json" >/dev/null || fail "absorb failure reason missing"
ok "cleanup retains the worktree when its event log cannot be absorbed"

# --- another PROJ's event log inside this worktree is never removed with it: cleanup retains ---
repo="$TMP_ROOT/eventlog-other/control"; remote="$TMP_ROOT/eventlog-other/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 44 own absent "$remote"
add_log_helper "$repo"
wt="$(cd "$repo" && "$HELPER" prepare 44 own)"
advance_to_p8_done "$wt" 44 own
mkdir -p "$wt/specs/PROJ-45-other/logs"; stray_events 45 other "$wt/specs/PROJ-45-other/logs/events.jsonl"
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && PATH="$merged_pr_bin:$PATH" "$HELPER" cleanup 44 own --ci-verified-head "$head" >"$TMP_ROOT/eventlog-other.out" 2>&1); then
  fail "cleanup removed a worktree holding another PROJ's event log"
fi
[ -d "$wt" ] && [ "$(jq -s length "$wt/specs/PROJ-45-other/logs/events.jsonl")" = 2 ] || fail "another PROJ's events were lost"
[ "$(jq -r .worktree.cleanup_status "$wt/specs/PROJ-44-own/state.json")" = retained ] || fail "another PROJ's log did not retain the worktree"
ok "cleanup retains a worktree that holds another PROJ's event log"

# --- a staged rename into this PROJ's logs/ is a code change, not telemetry: cleanup retains ---
repo="$TMP_ROOT/eventlog-rename/control"; remote="$TMP_ROOT/eventlog-rename/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 47 mv absent "$remote"
add_log_helper "$repo"
wt="$(cd "$repo" && "$HELPER" prepare 47 mv)"
printf 'code\n' >"$wt/code.txt"; git -C "$wt" add code.txt && git -C "$wt" commit -qm "PROJ-47 code"
advance_to_p8_done "$wt" 47 mv
mkdir -p "$wt/specs/PROJ-47-mv/logs"
git -C "$wt" mv code.txt specs/PROJ-47-mv/logs/code.txt && printf 'local edit\n' >>"$wt/specs/PROJ-47-mv/logs/code.txt"
head="$(git -C "$wt" rev-parse HEAD)"
if (cd "$repo" && PATH="$merged_pr_bin:$PATH" "$HELPER" cleanup 47 mv --ci-verified-head "$head" >"$TMP_ROOT/eventlog-rename.out" 2>&1); then
  fail "cleanup removed a worktree with a staged rename into logs/"
fi
[ -f "$wt/specs/PROJ-47-mv/logs/code.txt" ] || fail "the staged rename was lost"
[ "$(jq -r .worktree.cleanup_status "$wt/specs/PROJ-47-mv/state.json")" = retained ] || fail "a staged rename into logs/ did not retain"
ok "cleanup retains a worktree whose staged rename moves code into logs/"

# --- an event for another PROJ, emitted inside this PROJ's worktree, lands in that PROJ's control log ---
repo="$TMP_ROOT/eventlog-cross/control"; remote="$TMP_ROOT/eventlog-cross/remote.git"
mkdir -p "$(dirname "$repo")"
init_repo "$repo" 48 home absent "$remote"
add_log_helper "$repo"
mkdir -p "$repo/specs/PROJ-49-side"; printf '{}\n' >"$repo/specs/PROJ-49-side/state.json"
git -C "$repo" add specs/PROJ-49-side && git -C "$repo" commit -qm "PROJ-49 planned" && git -C "$repo" push -q
wt="$(cd "$repo" && "$HELPER" prepare 48 home)"
[ "$(cd "$wt" && bash scripts/factory log path 49 side)" = "$repo/specs/PROJ-49-side/logs/events.jsonl" ] \
  || fail "another PROJ's log inside a worktree must resolve to the control checkout"
emit "$wt" 49 side check.completed --data '{"check":"cross"}'
[ ! -e "$wt/specs/PROJ-49-side/logs" ] || fail "another PROJ's event split into the worktree"
jq -e -s '[.[] | .data.check] == ["cross"]' "$repo/specs/PROJ-49-side/logs/events.jsonl" >/dev/null \
  || fail "another PROJ's event is missing from its control log"
ok "single-repo: an event for another PROJ from inside a worktree joins that PROJ's control log"

# --- multi-repo: an absolute projects folder outside both checkouts is the one log of every checkout ---
projects="$TMP_ROOT/eventlog-multi/projects"; repo="$TMP_ROOT/eventlog-multi/control"; remote="$TMP_ROOT/eventlog-multi/remote.git"
mkdir -p "$projects" "$(dirname "$repo")"
init_repo "$repo" 43 multi absent "$remote"
add_log_helper "$repo"
mv "$repo/specs/PROJ-43-multi" "$projects/"; git -C "$repo" add -A
git -C "$repo" commit -qm "PROJ folder lives in the projects checkout" && git -C "$repo" push -q
export FACTORY_PROJECTS_DIR="$projects"
canon="$projects/PROJ-43-multi/logs/events.jsonl"
emit "$repo" 43 multi check.completed --data '{"check":"control"}'
wt="$(cd "$repo" && "$HELPER" prepare 43 multi)"
[ "$(cd "$wt" && bash scripts/factory log path 43 multi)" = "$canon" ] || fail "multi-repo: the shared projects folder holds the log"
emit "$wt" 43 multi check.completed --data '{"check":"worktree"}'
printf 'feature\n' >"$wt/feature.txt" # the code change of the PROJ (its state lives in the projects folder)
advance_to_p8_done "$wt" 43 multi
emit "$wt" 43 multi check.completed --phase P8 --data '{"check":"after-seal"}'
total="$(wc -l <"$canon")"
head="$(git -C "$wt" rev-parse HEAD)"
(cd "$repo" && PATH="$merged_pr_bin:$PATH" "$HELPER" cleanup 43 multi --ci-verified-head "$head" 2>/dev/null) || fail "multi-repo cleanup failed"
[ ! -e "$wt" ] && [ "$(wc -l <"$canon")" = "$total" ] || fail "multi-repo cleanup changed the shared log"
jq -e -s '[.[] | .data.check // empty] | index("control") and index("worktree") and index("after-seal")' "$canon" >/dev/null \
  || fail "multi-repo: events of both checkouts must be in the one log"
[ ! -e "$repo/specs/PROJ-43-multi" ] || fail "multi-repo: no log in the code checkout"
ok "multi-repo: one shared log for control and worktree that survives cleanup"
unset FACTORY_LOG_STRICT FACTORY_PROJECTS_DIR
}

SHARD=""
if [ "${1:-}" = --shard ]; then SHARD="${2:?missing shard name}"; fi
case "$SHARD" in
  "") shard_prepare; shard_cleanup1; shard_cleanup2; shard_eventlog; shard_runner; shard_delivery_pressure ;;
  prepare) shard_prepare ;;
  cleanup1) shard_cleanup1 ;;
  cleanup2) shard_cleanup2 ;;
  cleanup) shard_cleanup1; shard_cleanup2 ;;
  eventlog) shard_eventlog ;;
  runner) shard_runner ;;
  delivery-pressure) shard_delivery_pressure ;;
  *) fail "unknown shard '$SHARD'" ;;
esac
echo "PASS: $PASS worktree behavior groups${SHARD:+ ($SHARD)}"
