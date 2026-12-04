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

for platform in claude codex; do
  # (a) only an explicit enabled:true makes coderabbit a hard tool
  run_case "$platform" '{"coderabbit":{"enabled":true}}' no
  [[ "$RC" -eq 1 ]] && grep -q 'coderabbit MISSING (hard)' <<<"$OUT" || fail "$platform: opted-in coderabbit missing was not a hard stop (rc=$RC)"
  run_case "$platform" '{"coderabbit":{"enabled":true}}' broken-auth
  [[ "$RC" -eq 1 ]] && grep -q 'coderabbit auth BROKEN' <<<"$OUT" || fail "$platform: opted-in broken coderabbit auth was not a hard stop (rc=$RC)"
  run_case "$platform" '{"coderabbit":{"enabled":true}}' yes
  grep -q '✓ coderabbit auth' <<<"$OUT" && ! cr_hard || fail "$platform: opted-in working coderabbit rejected: $OUT"

  # (b) default (no config / key absent / {} / enabled:false) -> neither tool nor auth is required; logged skip
  for config in - '{"waves":{}}' '{"coderabbit":{}}' '{"coderabbit":{"enabled":false}}'; do
    for cr in no broken-auth; do
      run_case "$platform" "$config" "$cr"
      ! cr_hard || fail "$platform: default preflight hard-stopped on coderabbit for config $config ($cr): $OUT"
      grep -q 'coderabbit + auth skipped: opt-in, not enabled' <<<"$OUT" || fail "$platform: skip not logged for config $config ($cr)"
      ! grep -q 'coderabbit MISSING\|coderabbit auth BROKEN' <<<"$OUT" || fail "$platform: default preflight still flagged coderabbit for config $config ($cr)"
    done
  done

  # (c) invalid value -> hard stop on the config itself (never a silent skip)
  for invalid in '"false"' 'false' 'null' '[]' '{"enabled":"false"}' '{"enabled":false,"bogus":1}'; do
    run_case "$platform" "{\"coderabbit\":$invalid}" no
    [[ "$RC" -eq 1 ]] && grep -q 'coderabbit must be an object' <<<"$OUT" && cr_hard || fail "$platform: invalid coderabbit $invalid was not a hard stop (rc=$RC)"
  done

  # (h) an existing .coderabbit.yaml without the evidence path filters -> WARNING only; the exit code never changes
  FULL_YAML=$'reviews:\n  path_filters:\n    - "!specs/**/5_progress/**"\n    - "!specs/**/findings.json"'
  HALF_YAML=$'reviews:\n  path_filters:\n    - "!specs/**/5_progress/**"'
  OLD_YAML=$'reviews:\n  path_filters:\n    - "!**/dist/**"'
  ENABLED='{"coderabbit":{"enabled":true}}'
  for cr in yes no; do
    YAML_FILE='' run_case "$platform" "$ENABLED" "$cr"; base_rc=$RC
    YAML_FILE=.coderabbit.yaml YAML_BODY="$FULL_YAML" run_case "$platform" "$ENABLED" "$cr"
    ! grep -q 'WARNING: .coderabbit.yaml' <<<"$OUT" && [[ "$RC" -eq "$base_rc" ]] || fail "$platform: complete filters warned or changed the exit code ($cr): $OUT"
    YAML_FILE=.coderabbit.yaml YAML_BODY="$OLD_YAML" run_case "$platform" "$ENABLED" "$cr"
    grep -q 'WARNING: .coderabbit.yaml lacks the path filter(s) "!specs/\*\*/5_progress/\*\*" "!specs/\*\*/findings.json"' <<<"$OUT" && [[ "$RC" -eq "$base_rc" ]] || fail "$platform: missing filters not warned about, or exit code changed ($cr, rc=$RC vs $base_rc): $OUT"
    ! grep -q 'hard tools missing:.*yaml' <<<"$OUT" || fail "$platform: warning became a hard stop"
    YAML_FILE=.coderabbit.yaml YAML_BODY="$HALF_YAML" run_case "$platform" "$ENABLED" "$cr"
    grep -q 'WARNING: .coderabbit.yaml lacks the path filter(s) "!specs/\*\*/findings.json" under' <<<"$OUT" && ! grep -q 'lacks the path filter(s) .*5_progress' <<<"$OUT" || fail "$platform: only the missing filter should be named ($cr): $OUT"
    YAML_FILE=.coderabbit.yml YAML_BODY="$OLD_YAML" run_case "$platform" "$ENABLED" "$cr"
    grep -q 'WARNING: .coderabbit.yml lacks' <<<"$OUT" || fail "$platform: .coderabbit.yml not checked ($cr)"
  done
  # no yaml at all (setup copies the template) and CodeRabbit off: no warning
  YAML_FILE='' run_case "$platform" "$ENABLED" yes
  ! grep -q 'WARNING: .coderabbit' <<<"$OUT" || fail "$platform: warned without any .coderabbit.yaml"
  YAML_FILE=.coderabbit.yaml YAML_BODY="$OLD_YAML" run_case "$platform" '{"coderabbit":{"enabled":false}}' no
  ! grep -q 'WARNING: .coderabbit' <<<"$OUT" || fail "$platform: warned while CodeRabbit is off"
  YAML_FILE=
done

echo 'preflight coderabbit switch tests (claude + codex): PASS'
