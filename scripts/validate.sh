#!/usr/bin/env bash
set -euo pipefail
export FACTORY_ENV=/dev/null # the developer's factory .env must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORE_SKILLS=(
  beer_0_chain-guide
  beer_0a_product-vision
  beer_0b_intake
  beer_0c_bootstrap
  beer_1a_clarification
  beer_1_concept
  beer_1b_visual-companion
  beer_2_requirements-engineer
  beer_1c_frontend-design
  beer_1d_prototyping
  beer_1d_fac_prototyping
  beer_1e_concept-sync
  beer_2b_handoff-package
  beer_2c_review-reconcile
  beer_2e_handoff-refinement
  beer_3_architecture
  beer_4_writing-plans
  beer_5_executing
  beer_5b_executing-large-model
  beer_6_qa
  beer_7_documentation
  beer_8_delivery
  beer_cross-review
)
OPTIONAL_SKILLS=(
  beer_chain
  beer_bugfixing
  beer_debt-collector_code
  beer_debt-collector_tests
  beer_sonar-cli
  beer_supabase-local-dev
  beer_update-chain
  beer_vibecoder
)
EXPECTED=("${CORE_SKILLS[@]}" "${OPTIONAL_SKILLS[@]}")

fail() {
  echo "validate: $*" >&2
  exit 1
}

# skills/ is one source tree; each provider gets a rendered copy (scripts/render-skills.mjs).
RENDERED="$(mktemp -d)"; trap 'rm -rf "$RENDERED"' EXIT
export SKILLCHAIN_RENDERED="$RENDERED"
for platform in claude codex; do
  node "$ROOT/scripts/render-skills.mjs" "$platform" "$RENDERED/$platform/skills" || fail "render failed for $platform"
done
leftover="$(grep -rlE '@(SKILLS_HOME|PROVIDER|AGENT)@|^<!-- (only:[a-z]+|/only) -->$' "$RENDERED" || true)"
[ -z "$leftover" ] || fail "render left tokens or only-markers in: $leftover"
# Frontmatter limits (name/description) and other-provider leaks, on the rendered copies.
node "$ROOT/scripts/check-rendered-skills.mjs" "$RENDERED" || fail "rendered skills violate the skill rules"

check_skill_set() {
  local platform="$1"
  local dir="$RENDERED/$platform/skills"

  [ -d "$dir" ] || fail "missing $dir"

  # Every skill, a new one included, is skills/beer_<folder>/ with `name: beer_<name>` (AGENTS.md).
  local unprefixed
  unprefixed="$(find "$dir" -mindepth 1 -maxdepth 1 -type d ! -name 'beer_*' -exec basename {} \; | tr '\n' ' ')"
  [ -z "$unprefixed" ] || fail "$platform: skill folders without the beer_ prefix: ${unprefixed}(rename to beer_<folder> and set name: beer_<name>)"

  local count
  count="$(find "$dir" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')"
  [ "$count" = "${#EXPECTED[@]}" ] || fail "$platform has $count skill folders, expected ${#EXPECTED[@]}"

  for skill in "${EXPECTED[@]}"; do
    local file="$dir/$skill/SKILL.md"
    [ -f "$file" ] || fail "missing $file"
    head -n 1 "$file" | grep -qx -- "---" || fail "$file missing YAML frontmatter opener"
    grep -q '^name: beer_' "$file" || fail "$file: name frontmatter missing or without the beer_ prefix"
    grep -q '^description: ' "$file" || fail "$file missing description frontmatter"
  done
}

check_skill_set codex
check_skill_set claude

# CP1 + P0 are subskills of executing: instruction files, not discoverable skills
for sub in checkpoint setup; do
  file="$ROOT/skills/beer_5_executing/subskills/$sub.md"
  [ -f "$file" ] || fail "missing $file"
  head -n 1 "$file" | grep -qx -- "---" && fail "$file must not carry skill frontmatter"
done

[ -f "$ROOT/CLAUDE.md" ] || fail "missing CLAUDE.md"
grep -q 'AGENTS.md' "$ROOT/CLAUDE.md" || fail "CLAUDE.md must point to AGENTS.md"

stale_candidates="$(mktemp)"
if grep -R -n 'CLAUDE\.md Candidates\|CLAUDE-PROJ' "$ROOT/skills" "$ROOT/docs" >"$stale_candidates"; then
  cat "$stale_candidates" >&2
  rm -f "$stale_candidates"
  fail "stale CLAUDE.md candidate convention found"
fi
rm -f "$stale_candidates"

if find "$ROOT/skills" -maxdepth 1 -type d -name autonomous-execution | grep -q .; then
  fail "autonomous-execution must not be included"
fi

stale_refs="$(mktemp)"
if grep -R -n 'autonomous-execution' "$ROOT/skills" "$ROOT/docs" "$ROOT/README.md" >"$stale_refs"; then
  cat "$stale_refs" >&2
  rm -f "$stale_refs"
  fail "stale autonomous-execution reference found"
fi
rm -f "$stale_refs"

# Framework helpers must stay byte-identical across all their copies
check_identical() {
  local first="$1"; shift
  [ -f "$first" ] || fail "missing $first"
  for other in "$@"; do
    [ -f "$other" ] || fail "missing $other"
    cmp -s "$first" "$other" || fail "helper copies differ: $first vs $other"
  done
}
check_identical "$ROOT/runner/prompts/p6-controller.md" \
  "$ROOT/skills/beer_5_executing/references/p6-controller.md"
bash "$ROOT/scripts/check-portability.sh" || fail "portability check failed"
# Removed duplicates and folded scripts must stay gone (a second copy would drift silently).
for dup in beer_5_executing/scripts/plan.mjs beer_0b_intake/scripts/curation-caps.sh beer_7_documentation/scripts/curation-caps.sh beer_0b_intake/scripts/intake-seal-check.sh beer_8_delivery/scripts/worktree.sh \
         beer_5_executing/scripts/validate-wave-plan.mjs beer_5_executing/scripts/compile-context-bundles.mjs \
         beer_8_delivery/scripts/render-pr-body.mjs beer_8_delivery/scripts/ci-poll.sh beer_8_delivery/scripts/conflict-probe.sh \
         beer_6_qa/scripts/ledger.mjs beer_6_qa/scripts/harvest-debt.sh beer_5_executing/scripts/quality-evidence.mjs beer_5_executing/scripts/quality-gate-proof.sh; do
  [ ! -e "$ROOT/skills/$dup" ] || fail "duplicate helper copy must stay deleted: skills/$dup"
done

# 5b stays lean: shared rules live in beer_5_executing/references/, not in 5b
for platform in claude codex; do
  [ "$(wc -l <"$RENDERED/$platform/skills/beer_5b_executing-large-model/SKILL.md")" -le 350 ] || \
    fail "5b exceeds 350 lines: move procedure to beer_5_executing/references/ or drop it (every line is an invariant or a lead-only decision)"
done

# Every beer_5_executing reference must be cited somewhere (catches orphans); templates
# that scripts copy or read by path are cited by those scripts, so no allow-list.
for platform in claude codex; do
  for ref in "$RENDERED/$platform/skills/beer_5_executing/references/"*; do
    name="$(basename "$ref")"
    grep -rqF --exclude="$name" -- "$name" "$RENDERED/$platform/skills/beer_5_executing" "$RENDERED/$platform/skills/beer_5b_executing-large-model" "$ROOT/runner" || \
      fail "orphan reference, cited by nothing: $platform: beer_5_executing/references/$name"
  done
done
for f in beer_chain/scripts/chain beer_5_executing/scripts/preflight.sh beer_5_executing/scripts/sync-framework.mjs beer_5_executing/templates/decisions.md.tmpl \
         beer_4_writing-plans/scripts/validate-wave-plan.mjs \
         beer_2_requirements-engineer/scripts/validate-prds.mjs beer_3_architecture/scripts/validate-architecture.mjs \
         beer_1_concept/scripts/validate-concept.mjs beer_1d_fac_prototyping/scripts/validate-prototypes.mjs \
         beer_1d_fac_prototyping/scripts/proto-sitemap.mjs beer_1d_fac_prototyping/scripts/sitemap-schema.mjs \
         beer_1d_fac_prototyping/scripts/sitemap.schema.json beer_1d_fac_prototyping/scripts/proto-host.sh \
         beer_5_executing/scripts/compile-context.mjs beer_5_executing/scripts/story-slice.mjs \
         beer_5_executing/scripts/migration-drift-check.sh \
         beer_5_executing/manifests/roles/micro-fixer.md beer_5_executing/manifests/roles/implementer.md \
         beer_5_executing/manifests/roles/frontend-implementer.md beer_5_executing/manifests/roles/backend-implementer.md \
         beer_5_executing/manifests/roles/reviewer.md beer_5_executing/manifests/roles/explore.md \
         beer_7_documentation/scripts/curation.sh \
         beer_cross-review/scripts/cross-review.sh beer_cross-review/scripts/review-with-claude.sh \
         beer_cross-review/scripts/review-with-codex.sh beer_cross-review/templates/cross-review-prompt.md.tmpl \
         beer_5_executing/templates/agent-md-entry.md.tmpl \
         beer_5_executing/scripts/gen-component-registry.mjs beer_5_executing/scripts/quality.mjs \
         beer_6_qa/scripts/findings.mjs beer_6_qa/scripts/risk-check.sh \
         beer_8_delivery/scripts/delivery.sh beer_5_executing/scripts/render.mjs \
         beer_5_executing/templates/morning-report.md.tmpl beer_5_executing/templates/stop-report.md.tmpl \
         beer_8_delivery/templates/pr-body.md.tmpl; do
  [ -f "$ROOT/skills/$f" ] || fail "missing shared helper skills/$f"
done

check_identical "$ROOT/skills/beer_6_qa/scripts/findings-store.mjs" \
  "$ROOT/skills/beer_5_executing/scripts/findings-store.mjs"
check_identical "$ROOT/skills/beer_6_qa/scripts/projects-root.mjs" \
  "$ROOT/skills/beer_5_executing/scripts/projects-root.mjs"

# Shared pure readers must match every adjacent import copy.
check_identical "$ROOT/skills/beer_4_writing-plans/scripts/document-parser.mjs" \
  "$ROOT/skills/beer_2_requirements-engineer/scripts/document-parser.mjs" \
  "$ROOT/skills/beer_3_architecture/scripts/document-parser.mjs" \
  "$ROOT/skills/beer_5_executing/scripts/document-parser.mjs" \
  "$ROOT/skills/beer_1_concept/scripts/document-parser.mjs" \
  "$ROOT/skills/beer_1d_fac_prototyping/scripts/document-parser.mjs"
check_identical "$ROOT/skills/beer_1_concept/scripts/proj-questions.mjs" \
  "$ROOT/skills/beer_1d_fac_prototyping/scripts/proj-questions.mjs"
check_identical "$ROOT/skills/beer_3_architecture/scripts/architecture-parser.mjs" \
  "$ROOT/skills/beer_5_executing/scripts/architecture-parser.mjs"

# One input resolver serves installed gates and synchronized project helpers.
resolver="$ROOT/skills/beer_2e_handoff-refinement/scripts/resolve-inputs.mjs"
while IFS= read -r copy; do
  [ "$copy" = "$resolver" ] || check_identical "$resolver" "$copy"
done < <(find "$ROOT/skills" -name resolve-inputs.mjs -type f | sort)

check_identical "$ROOT/skills/beer_2e_handoff-refinement/scripts/integration-status.mjs" \
  "$ROOT/skills/beer_5_executing/scripts/integration-status.mjs"


# Schemas must parse; every shell script must be syntactically valid;
# every node script must compile.
for schema in "$ROOT/runner/schemas/state.schema.json" "$ROOT/runner/schemas/findings.schema.json" "$ROOT/runner/schemas/context-manifest.schema.json"; do
  jq empty "$schema" 2>/dev/null || fail "schema does not parse: $schema"
done
jq empty "$ROOT/skills/beer_bugfixing/evals/evals.json" 2>/dev/null || \
  fail "beer_bugfixing evals do not parse"
while IFS= read -r sh; do
  bash -n "$sh" || fail "bash syntax error: $sh"
done < <(find "$ROOT/skills" "$ROOT/runner" "$ROOT/scripts" -name '*.sh' -type f)
if command -v node >/dev/null; then
  while IFS= read -r mjs; do
    node --check "$mjs" 2>/dev/null || fail "node syntax error: $mjs"
  done < <(find "$ROOT/skills" "$ROOT/runner" "$ROOT/scripts" -name '*.mjs' -type f)
fi

# Syntax-only checks cannot prove gate behavior. These deterministic harnesses
# use temporary repositories/fixtures and never contact external services.
# Each harness owns its own mktemp fixtures, so they run concurrently (capped, see
# MAX_JOBS); the slowest one is the wall clock. Output is replayed in order.
HARNESS_LOGS=$(mktemp -d); trap 'rm -rf "$HARNESS_LOGS" "$RENDERED"' EXIT
HARNESS_NAMES=(); HARNESS_PIDS=()
# At most VALIDATE_JOBS harnesses run at once (default: CPU count). All 39 at once oversubscribes the
# cores: every harness spawns many short processes, so the long ones ran about a fifth slower than alone.
CPUS="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
MAX_JOBS="${VALIDATE_JOBS:-$CPUS}"
harness() {
  local name="$1"; shift
  while [ "$(jobs -rp | wc -l | tr -d ' ')" -ge "$MAX_JOBS" ]; do sleep 0.2; done
  # The harness records its own exit code in <name>.rc. `wait <pid>` alone loses it: bash forgets a finished
  # job's status once a later child of this shell reuses its pid, and the polling above forks thousands
  # (pids wrap below 100000 on macOS), so a harness that passed was reported as failed.
  (
    env SKILLCHAIN_RESOURCE_LOCK_DIR="$HARNESS_LOGS/$name.resources" "$@" >"$HARNESS_LOGS/$name.log" 2>&1 & child=$!
    trap 'kill "$child" 2>/dev/null' TERM
    rc=0; wait "$child" || rc=$?
    echo "$rc" >"$HARNESS_LOGS/$name.rc"
  ) &
  HARNESS_NAMES+=("$name"); HARNESS_PIDS+=($!)
}
# Slowest first (measured): a capped run must start the long ones at once, or they become the tail.
harness portability         bash "$ROOT/scripts/test-portability.sh"
harness wave-gate           bash "$ROOT/scripts/test-wave-gate.sh"
harness quality             node "$ROOT/scripts/test-quality.mjs"
harness worktree            bash "$ROOT/scripts/test-worktree.sh"
harness preflight-coderabbit bash "$ROOT/scripts/test-preflight-coderabbit.sh"
harness preflight-workers bash "$ROOT/scripts/test-preflight-workers.sh"
harness external-inputs node "$ROOT/scripts/test-external-inputs.mjs"
harness document-validators node "$ROOT/scripts/test-document-validators.mjs"
harness cross-review        bash "$ROOT/scripts/test-cross-review.sh"
harness cross-review-routing bash "$ROOT/scripts/test-cross-review-routing.sh"
harness mutation-file-list  node "$ROOT/scripts/test-mutation-file-list.mjs"
harness refinement-package node "$ROOT/scripts/test-refinement-package.mjs"
harness delivery-workspace node "$ROOT/scripts/test-delivery-workspace.mjs"
harness wave-plan-validator bash "$ROOT/scripts/test-wave-plan-validator.sh"
harness chain-dispatcher    bash "$ROOT/scripts/test-chain-dispatcher.sh"
harness chain-refs          node "$ROOT/scripts/check-chain-refs.mjs"
harness chain-refs-test     bash "$ROOT/scripts/test-chain-refs.sh"
harness delivery            bash "$ROOT/scripts/test-delivery.sh"
harness forge               bash "$ROOT/scripts/test-forge.sh"
harness curation            bash "$ROOT/scripts/test-curation.sh"
harness install             bash "$ROOT/scripts/test-install.sh"
harness uninstall           bash "$ROOT/scripts/test-uninstall.sh"
harness check-setup         bash "$ROOT/scripts/test-check-setup.sh"
harness factory-env         bash "$ROOT/scripts/test-factory-env.sh"
harness render              bash "$ROOT/scripts/test-render.sh"
harness render-skills       bash "$ROOT/scripts/test-render-skills.sh"
harness check-rendered      bash "$ROOT/scripts/test-check-rendered-skills.sh"
harness install-scope       bash "$ROOT/scripts/test-install-scope.sh"
harness story-slice         bash "$ROOT/scripts/test-story-slice.sh"
harness context-bundles     bash "$ROOT/scripts/test-compile-context-bundles.sh"
harness runner-context      bash "$ROOT/scripts/test-runner-context-recovery.sh"
harness runner-interruption bash "$ROOT/scripts/test-runner-interruption.sh"
harness unattended-handoff  bash "$ROOT/scripts/test-unattended-handoff.sh"
harness p7-runner-gate      bash "$ROOT/scripts/test-p7-runner-gate.sh"
harness in-session-driver   bash "$ROOT/scripts/test-in-session-driver.sh"
harness sync-framework      node "$ROOT/scripts/test-sync-framework.mjs"
harness stage-findings node "$ROOT/scripts/test-stage-findings.mjs"
harness findings            bash "$ROOT/scripts/test-findings.sh"
harness preflight-biome     bash "$ROOT/scripts/test-preflight-biome.sh"
harness migration-drift     bash "$ROOT/scripts/test-migration-drift-check.sh"
harness shared-lock         bash "$ROOT/scripts/test-shared-lock.sh"
harness resource-run        bash "$ROOT/scripts/test-resource-run.sh"
harness risk-check           bash "$ROOT/scripts/test-risk-check.sh"
harness review-with-claude  bash "$ROOT/scripts/test-review-with-claude.sh"
harness review-with-codex   bash "$ROOT/scripts/test-review-with-codex.sh"
harness component-registry  node "$ROOT/skills/beer_5_executing/scripts/gen-component-registry.mjs" --selftest
for i in "${!HARNESS_PIDS[@]}"; do
  wait "${HARNESS_PIDS[$i]}" 2>/dev/null || true # blocks until that harness is done; its verdict is the .rc file
  if [ "$(cat "$HARNESS_LOGS/${HARNESS_NAMES[$i]}.rc" 2>/dev/null)" != 0 ]; then
    kill "${HARNESS_PIDS[@]}" 2>/dev/null || true
    cat "$HARNESS_LOGS/${HARNESS_NAMES[$i]}.log" >&2
    fail "harness failed: ${HARNESS_NAMES[$i]}"
  fi
done
for name in "${HARNESS_NAMES[@]}"; do cat "$HARNESS_LOGS/$name.log"; done

echo "validate: ok"
