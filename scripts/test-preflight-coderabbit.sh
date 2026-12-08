#!/usr/bin/env bash
# Behavior tests for P0 preflight's coderabbit.enabled opt-in (default off) (both platform copies).
set -euo pipefail
export FACTORY_FORGE="${FACTORY_FORGE-gitlab}" # these harnesses fake glab; test-forge.sh covers GitHub
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }

# Fake bin: every hard tool present EXCEPT coderabbit (added per case).
FAKE_BIN="$TMP/bin"
mkdir -p "$FAKE_BIN"
for command_name in glab claude; do
  printf '#!/usr/bin/env bash\nexit 0\n' >"$FAKE_BIN/$command_name"
  chmod +x "$FAKE_BIN/$command_name"
done
printf '#!/usr/bin/env bash\nexit 1\n' >"$FAKE_BIN/npx"
chmod +x "$FAKE_BIN/npx"
# PATH minus every directory providing a real coderabbit
CLEAN_PATH=$(IFS=:; out=""; for d in $PATH; do [[ -x "$d/coderabbit" ]] || out+="${out:+:}$d"; done; printf '%s' "$out")

# The plan folder in these fixtures is empty, so the unrelated worker-context check always fails;
# assertions therefore look at the coderabbit lines and the hard-tools verdict, not the bare exit code.
cr_hard() { grep -E 'hard tools missing:' <<<"$OUT" | grep -q coderabbit; }

# run_case <platform> <config-json|-> <with-coderabbit:yes|no|broken-auth> ; sets RC and OUT
run_case() {
  local platform="$1" config="$2" cr="$3" work
  work="$(mktemp -d "$TMP/case.XXXXXX")"
  mkdir -p "$work/specs/PROJ-1-cr/3-4_plan" "$work/bin"
  [[ "$config" == - ]] || printf '%s\n' "$config" >"$work/specs/PROJ-1-cr/3-4_plan/wave-gate-config.json"
  [[ -z "${YAML_FILE:-}" ]] || printf '%s\n' "${YAML_BODY:-}" >"$work/$YAML_FILE"
  case "$cr" in
    yes) printf '#!/usr/bin/env bash\nexit 0\n' >"$work/bin/coderabbit"; chmod +x "$work/bin/coderabbit" ;;
    broken-auth) printf '#!/usr/bin/env bash\n[ "${1:-}" = auth ] && exit 1\nexit 0\n' >"$work/bin/coderabbit"; chmod +x "$work/bin/coderabbit" ;;
  esac
  set +e
  OUT=$(cd "$work" && PATH="$work/bin:$FAKE_BIN:$CLEAN_PATH" PREFLIGHT_SKIP_LIVE_PROBE=1 PREFLIGHT_CODEX_INACTIVE=1 \
    bash "$ROOT/skills/beerfac_5_implementing/scripts/preflight.sh" 1 cr 2>&1)
  RC=$?
  set -e
}

# preflight.sh is single-source (byte-identical across providers); run its independent groups concurrently.
check_group() {
  local name="$1"; shift
  ( "$@" ) >"$TMP/$name.log" 2>&1 &
  PIDS+=($!); NAMES+=("$name")
}
PIDS=(); NAMES=()

# (a) only an explicit enabled:true makes coderabbit a hard tool
group_a() {
  run_case shared '{"coderabbit":{"enabled":true}}' no
  [[ "$RC" -eq 1 ]] && grep -q 'coderabbit MISSING (hard)' <<<"$OUT" || fail "opted-in coderabbit missing was not a hard stop (rc=$RC)"
  run_case shared '{"coderabbit":{"enabled":true}}' broken-auth
  [[ "$RC" -eq 1 ]] && grep -q 'coderabbit auth BROKEN' <<<"$OUT" || fail "opted-in broken coderabbit auth was not a hard stop (rc=$RC)"
  run_case shared '{"coderabbit":{"enabled":true}}' yes
  grep -q '✓ coderabbit auth' <<<"$OUT" && ! cr_hard || fail "opted-in working coderabbit rejected: $OUT"
}

# (b) default (no config / key absent / {} / enabled:false) -> neither tool nor auth is required; logged skip
group_b_one() {
  local config="$1" cr
  for cr in no broken-auth; do
    run_case shared "$config" "$cr"
    ! cr_hard || fail "default preflight hard-stopped on coderabbit for config $config ($cr): $OUT"
    grep -q 'coderabbit + auth skipped: opt-in, not enabled' <<<"$OUT" || fail "skip not logged for config $config ($cr)"
    ! grep -q 'coderabbit MISSING\|coderabbit auth BROKEN' <<<"$OUT" || fail "default preflight still flagged coderabbit for config $config ($cr)"
  done
}

# (c) invalid value -> hard stop on the config itself (never a silent skip)
group_c() {
  local invalid
  for invalid in '"false"' 'false' 'null' '[]' '{"enabled":"false"}' '{"enabled":false,"bogus":1}'; do
    run_case shared "{\"coderabbit\":$invalid}" no
    [[ "$RC" -eq 1 ]] && grep -q 'coderabbit must be an object' <<<"$OUT" && cr_hard || fail "invalid coderabbit $invalid was not a hard stop (rc=$RC)"
  done
}

# (h) an existing .coderabbit.yaml without the evidence path filters -> WARNING only; the exit code never changes
group_h_one() {
  local cr="$1" base_rc
  local FULL_YAML=$'reviews:\n  path_filters:\n    - "!specs/**/5_progress/**"\n    - "!specs/**/findings.json"\n    - "!specs/**/logs/**"'
  local HALF_YAML=$'reviews:\n  path_filters:\n    - "!specs/**/5_progress/**"'
  local OLD_YAML=$'reviews:\n  path_filters:\n    - "!**/dist/**"'
  local ENABLED='{"coderabbit":{"enabled":true}}'
  YAML_FILE='' run_case shared "$ENABLED" "$cr"; base_rc=$RC
  YAML_FILE=.coderabbit.yaml YAML_BODY="$FULL_YAML" run_case shared "$ENABLED" "$cr"
  ! grep -q 'WARNING: .coderabbit.yaml' <<<"$OUT" && [[ "$RC" -eq "$base_rc" ]] || fail "complete filters warned or changed the exit code ($cr): $OUT"
  YAML_FILE=.coderabbit.yaml YAML_BODY="$OLD_YAML" run_case shared "$ENABLED" "$cr"
  grep -q 'WARNING: .coderabbit.yaml lacks the path filter(s) "!specs/\*\*/5_progress/\*\*" "!specs/\*\*/findings.json" "!specs/\*\*/logs/\*\*"' <<<"$OUT" && [[ "$RC" -eq "$base_rc" ]] || fail "missing filters not warned about, or exit code changed ($cr, rc=$RC vs $base_rc): $OUT"
  ! grep -q 'hard tools missing:.*yaml' <<<"$OUT" || fail "warning became a hard stop"
  YAML_FILE=.coderabbit.yaml YAML_BODY="$HALF_YAML" run_case shared "$ENABLED" "$cr"
  grep -q 'WARNING: .coderabbit.yaml lacks the path filter(s) "!specs/\*\*/findings.json" "!specs/\*\*/logs/\*\*" under' <<<"$OUT" && ! grep -q 'lacks the path filter(s) .*5_progress' <<<"$OUT" || fail "only the missing filter should be named ($cr): $OUT"
  YAML_FILE=.coderabbit.yml YAML_BODY="$OLD_YAML" run_case shared "$ENABLED" "$cr"
  grep -q 'WARNING: .coderabbit.yml lacks' <<<"$OUT" || fail ".coderabbit.yml not checked ($cr)"
  if [[ "$cr" == yes ]]; then
    YAML_FILE='' run_case shared "$ENABLED" yes
    ! grep -q 'WARNING: .coderabbit' <<<"$OUT" || fail "warned without any .coderabbit.yaml"
  else
    YAML_FILE=.coderabbit.yaml YAML_BODY="$OLD_YAML" run_case shared '{"coderabbit":{"enabled":false}}' no
    ! grep -q 'WARNING: .coderabbit' <<<"$OUT" || fail "warned while CodeRabbit is off"
  fi
}

check_group a group_a
check_group b1 group_b_one -
check_group b2 group_b_one '{"waves":{}}'
check_group b3 group_b_one '{"coderabbit":{}}'
check_group b4 group_b_one '{"coderabbit":{"enabled":false}}'
check_group c group_c
check_group h-yes group_h_one yes
check_group h-no group_h_one no

for i in "${!PIDS[@]}"; do
  wait "${PIDS[$i]}" || { cat "$TMP/${NAMES[$i]}.log" >&2; exit 1; }
done

echo 'preflight coderabbit switch tests: PASS'
