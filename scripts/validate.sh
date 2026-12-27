#!/usr/bin/env bash
set -euo pipefail
unset FACTORY_PROJECTS_DIR FACTORY_DOCS_DIR FACTORY_WORKSPACE_DIR FACTORY_DEV_PUBLISH FACTORY_LAB_SPECS
export FACTORY_ENV=/dev/null # the developer's factory .env must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORE_SKILLS=(
  beerfac_0_guide
  beerfac_0a_product-vision
  beerfac_0b_intake
  beerfac_0c_bootstrap
  beerfac_1a_clarification
  beerfac_1_concept
  beerfac_1_tech-concept
  beerfac_1b_wireframing
  beerfac_2_write-prd
  beerfac_1c_frontend-design
  beerfac_1d_prototyping
  beerfac_1e_concept-sync
  beerfac_2b_handoff-package
  beerfac_2c_review-reconcile
  beerfac_3_architecture
  beerfac_4-dev
  beerfac_stakeholder-questions
  beerfac_status
  beerfac_cross-review
)
OPTIONAL_SKILLS=(
  beerfac_4-dev-one_shot
  beerfac_factory
  beerfac_bugfixing
  beerfac_debt-collector_code
  beerfac_debt-collector_design
  beerfac_debt-collector_tests
  beerfac_debt-collector_security
  beerfac_setup
  beerfac_sonar-cli
  beerfac_supabase-local-dev
  beerfac_update
  beerfac_vibecoder
)
EXPECTED=("${CORE_SKILLS[@]}" "${OPTIONAL_SKILLS[@]}")

fail() {
  echo "validate: $*" >&2
  exit 1
}

# skills/ is one source tree; each provider gets a rendered copy (scripts/render-skills.mjs).
RENDERED="$(mktemp -d)"; trap 'rm -rf "$RENDERED"' EXIT
export FACTORY_RENDERED="$RENDERED"
CPUS="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
render_pids=(); render_platforms=(claude codex antigravity)
for platform in "${render_platforms[@]}"; do
  node "$ROOT/scripts/render-skills.mjs" "$platform" "$RENDERED/$platform/skills" &
  render_pids+=($!)
done
for i in "${!render_pids[@]}"; do
  wait "${render_pids[$i]}" || fail "render failed for ${render_platforms[$i]}"
done
leftover="$(grep -rlE '@(SKILLS_HOME|PROVIDER|AGENT)@|^<!-- (only:[a-z,]+|/only) -->$' "$RENDERED" || true)"
[ -z "$leftover" ] || fail "render left tokens or only-markers in: $leftover"
# Frontmatter limits (name/description) and other-provider leaks, on the rendered copies.
node "$ROOT/scripts/check-rendered-skills.mjs" "$RENDERED" || fail "rendered skills violate the skill rules"

check_skill_set() {
  local platform="$1"
  local dir="$RENDERED/$platform/skills"

  [ -d "$dir" ] || fail "missing $dir"

  # Every skill, a new one included, is skills/beerfac_<folder>/ with `name: beerfac_<name>` (AGENTS.md).
  local unprefixed
  unprefixed="$(find "$dir" -mindepth 1 -maxdepth 1 -type d ! -name 'beerfac_*' -exec basename {} \; | tr '\n' ' ')"
  [ -z "$unprefixed" ] || fail "$platform: skill folders without the beerfac_ prefix: ${unprefixed}(rename to beerfac_<folder> and set name: beerfac_<name>)"

  local count
  count="$(find "$dir" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')"
  [ "$count" = "${#EXPECTED[@]}" ] || fail "$platform has $count skill folders, expected ${#EXPECTED[@]}"

  for skill in "${EXPECTED[@]}"; do
    local file="$dir/$skill/SKILL.md"
    [ -f "$file" ] || fail "missing $file"
    head -n 1 "$file" | grep -qx -- "---" || fail "$file missing YAML frontmatter opener"
    grep -q '^name: beerfac_' "$file" || fail "$file: name frontmatter missing or without the beerfac_ prefix"
    grep -q '^description: ' "$file" || fail "$file missing description frontmatter"
  done
}

check_skill_set codex
check_skill_set claude
check_skill_set antigravity

# Step 4 phases are internal instructions: instruction files, not discoverable skills
for sub in checkpoint plan setup implement validate document delivery; do
  file="$ROOT/skills/beerfac_4-dev/subskills/$sub.md"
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
  "$ROOT/skills/beerfac_4-dev/references/p6-controller.md"
bash "$ROOT/scripts/check-portability.sh" || fail "portability check failed"
# Removed duplicates and folded scripts must stay gone (a second copy would drift silently).
for dup in beerfac_4-dev/scripts/plan.mjs beerfac_0b_intake/scripts/curation-caps.sh beerfac_4-dev/scripts/curation-caps.sh beerfac_0b_intake/scripts/intake-seal-check.sh \
         beerfac_4-dev/scripts/compile-context-bundles.mjs \
         beerfac_4-dev/scripts/render-pr-body.mjs beerfac_4-dev/scripts/ci-poll.sh beerfac_4-dev/scripts/conflict-probe.sh \
         beerfac_4-dev/scripts/ledger.mjs beerfac_4-dev/scripts/harvest-debt.sh beerfac_4-dev/scripts/quality-evidence.mjs beerfac_4-dev/scripts/quality-gate-proof.sh; do
  [ ! -e "$ROOT/skills/$dup" ] || fail "duplicate helper copy must stay deleted: skills/$dup"
done

# Step 4 stays lean: procedure lives in beerfac_4-dev/references/, not in its SKILL.md
for platform in claude codex antigravity; do
  [ "$(wc -l <"$RENDERED/$platform/skills/beerfac_4-dev/SKILL.md")" -le 350 ] || \
    fail "beerfac_4-dev/SKILL.md exceeds 350 lines: move procedure to its references/ or drop it (every line is an invariant or a lead-only decision)"
done

# Every beerfac_4-dev reference must be cited somewhere (catches orphans); templates
# that scripts copy or read by path are cited by those scripts, so no allow-list.
for platform in claude codex antigravity; do
  for ref in "$RENDERED/$platform/skills/beerfac_4-dev/references/"*; do
    name="$(basename "$ref")"
    grep -rqF --exclude="$name" -- "$name" "$RENDERED/$platform/skills/beerfac_4-dev" "$ROOT/runner" || \
      fail "orphan reference, cited by nothing: $platform: beerfac_4-dev/references/$name"
  done
done
for f in beerfac_factory/scripts/factory beerfac_factory/scripts/projects.sh beerfac_4-dev/scripts/preflight.sh beerfac_4-dev/scripts/sync-framework.mjs beerfac_4-dev/templates/decisions.md.tmpl \
         beerfac_4-dev/scripts/validate-wave-plan.mjs \
         beerfac_2_write-prd/scripts/validate-prds.mjs beerfac_3_architecture/scripts/validate-architecture.mjs \
         beerfac_1_concept/scripts/validate-concept.mjs \
         beerfac_4-dev/scripts/compile-context.mjs beerfac_4-dev/scripts/story-slice.mjs \
         beerfac_4-dev/scripts/migration-drift-check.sh \
         beerfac_4-dev/manifests/roles/micro-fixer.md beerfac_4-dev/manifests/roles/implementer.md \
         beerfac_4-dev/manifests/roles/frontend-implementer.md beerfac_4-dev/manifests/roles/backend-implementer.md \
         beerfac_4-dev/manifests/roles/reviewer.md beerfac_4-dev/manifests/roles/explore.md \
         beerfac_4-dev/scripts/curation.sh \
         beerfac_cross-review/scripts/cross-review.sh beerfac_cross-review/scripts/review-with-claude.sh \
         beerfac_cross-review/scripts/review-with-codex.sh beerfac_cross-review/templates/cross-review-prompt.md.tmpl \
         beerfac_4-dev/templates/agent-md-entry.md.tmpl \
         beerfac_4-dev/scripts/gen-component-registry.mjs beerfac_4-dev/scripts/quality.mjs \
         beerfac_4-dev/scripts/findings.mjs beerfac_4-dev/scripts/risk-check.sh beerfac_4-dev/scripts/log.mjs \
         beerfac_4-dev/scripts/delivery.sh beerfac_4-dev/scripts/render.mjs \
         beerfac_4-dev/templates/morning-report.md.tmpl beerfac_4-dev/templates/stop-report.md.tmpl \
         beerfac_4-dev/templates/pr-body.md.tmpl; do
  [ -f "$ROOT/skills/$f" ] || fail "missing shared helper skills/$f"
done

for helper in findings-store.mjs projects-root.mjs log.mjs state.sh; do
  [ "$(find "$ROOT/skills" -name "$helper" | wc -l)" -eq 1 ] || fail "expected one authoritative $helper"
  [ -f "$ROOT/skills/beerfac_4-dev/scripts/$helper" ] || fail "missing $helper"
done

# Shared pure readers must match every adjacent import copy.
check_identical "$ROOT/skills/beerfac_4-dev/scripts/document-parser.mjs" \
  "$ROOT/skills/beerfac_2_write-prd/scripts/document-parser.mjs" \
  "$ROOT/skills/beerfac_3_architecture/scripts/document-parser.mjs" \
  "$ROOT/skills/beerfac_1_concept/scripts/document-parser.mjs"
check_identical "$ROOT/skills/beerfac_3_architecture/scripts/architecture-parser.mjs" \
  "$ROOT/skills/beerfac_4-dev/scripts/architecture-parser.mjs"


# Schemas must parse; every shell script must be syntactically valid;
# every node script must compile.
for schema in "$ROOT/runner/schemas/state.schema.json" "$ROOT/runner/schemas/findings.schema.json" "$ROOT/runner/schemas/context-manifest.schema.json" "$ROOT/runner/schemas/events.schema.json"; do
  jq empty "$schema" 2>/dev/null || fail "schema does not parse: $schema"
done
jq empty "$ROOT/skills/beerfac_bugfixing/evals/evals.json" 2>/dev/null || \
  fail "beerfac_bugfixing evals do not parse"
while IFS= read -r sh; do
  bash -n "$sh" || fail "bash syntax error: $sh"
done < <(find "$ROOT/install.sh" "$ROOT/uninstall.sh" "$ROOT/skills" "$ROOT/runner" "$ROOT/scripts" -name '*.sh' -type f)
if command -v node >/dev/null; then
  find "$ROOT/skills" "$ROOT/runner" "$ROOT/scripts" -name '*.mjs' -type f -print0 \
    | xargs -0 -P "$CPUS" -n 1 node --check 2>/dev/null || fail "node syntax error in .mjs files"
fi

# Syntax-only checks cannot prove gate behavior. These deterministic harnesses
# use temporary repositories/fixtures and never contact external services.
# Each harness owns its own mktemp fixtures, so they run concurrently (capped, see
# MAX_JOBS); the slowest one is the wall clock. Output is replayed in order.
HARNESS_LOGS=$(mktemp -d); trap 'rm -rf "$HARNESS_LOGS" "$RENDERED"' EXIT
HARNESS_NAMES=(); HARNESS_PIDS=()
# At most VALIDATE_JOBS harnesses run at once (default: CPU count). All harnesses at once oversubscribes
# the cores: every harness spawns many short processes, so capping at CPU count maximizes throughput.
MAX_JOBS="${VALIDATE_JOBS:-$CPUS}"
ACTIVE_JOBS=0
harness() {
  local name="$1"; shift
  while [ "$ACTIVE_JOBS" -ge "$MAX_JOBS" ]; do
    if (( BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 3) )); then
      wait -n 2>/dev/null || true
      ACTIVE_JOBS=$((ACTIVE_JOBS - 1))
    else
      sleep 0.2
      ACTIVE_JOBS="$(jobs -rp | wc -l | tr -d ' ')"
    fi
  done
  # The harness records its own exit code in <name>.rc. `wait <pid>` alone loses it: bash forgets a finished
  # job's status once a later child of this shell reuses its pid.
  (
    env FACTORY_RESOURCE_LOCK_DIR="$HARNESS_LOGS/$name.resources" "$@" >"$HARNESS_LOGS/$name.log" 2>&1 & child=$!
    trap 'kill "$child" 2>/dev/null' TERM
    rc=0; wait "$child" || rc=$?
    echo "$rc" >"$HARNESS_LOGS/$name.rc"
  ) &
  HARNESS_NAMES+=("$name"); HARNESS_PIDS+=($!); ACTIVE_JOBS=$((ACTIVE_JOBS + 1))
}
# Slowest first (measured): a capped run must start the long ones at once, or they become the tail.
harness dev-github node "$ROOT/scripts/test-dev-run.mjs" github
harness dev-gitlab node "$ROOT/scripts/test-dev-run.mjs" gitlab
harness tech-concept bash "$ROOT/scripts/test-tech-concept.sh"
harness dev-run node "$ROOT/scripts/test-dev-run.mjs"
harness dev-next node "$ROOT/scripts/test-dev-next.mjs"
harness dev-plan node "$ROOT/scripts/test-dev-plan.mjs"
harness dev-worktree node "$ROOT/scripts/test-dev-worktree.mjs"
harness dev-gate node "$ROOT/scripts/test-dev-gate.mjs"
harness dev-evidence node "$ROOT/scripts/test-dev-evidence.mjs"
harness pr-map node "$ROOT/scripts/test-pr-map.mjs"
harness dev-delivery node "$ROOT/scripts/test-dev-delivery.mjs"
harness dev-status node "$ROOT/scripts/test-dev-status.mjs"
harness wave-gate-range2       bash "$ROOT/scripts/test-wave-gate.sh" --shard range2
harness debt-markdown node "$ROOT/scripts/test-debt-markdown.mjs"
harness debt-graph node "$ROOT/scripts/test-debt-graph.mjs"
harness debt-maps node "$ROOT/scripts/test-debt-maps.mjs"
harness document-validators    node "$ROOT/scripts/test-document-validators.mjs"
harness wave-gate-reuse-browser bash "$ROOT/scripts/test-wave-gate.sh" --shard reuse-browser
harness wave-gate-static-timings bash "$ROOT/scripts/test-wave-gate.sh" --shard static-timings
harness wave-gate-order-defer  bash "$ROOT/scripts/test-wave-gate.sh" --shard order-defer
harness wave-gate-core2a       bash "$ROOT/scripts/test-wave-gate.sh" --shard core2a
harness cross-review-routing   bash "$ROOT/scripts/test-cross-review-routing.sh"
harness wave-gate-fp           bash "$ROOT/scripts/test-wave-gate.sh" --shard fp
harness wave-gate-coderabbit   bash "$ROOT/scripts/test-wave-gate.sh" --shard coderabbit
harness wave-gate-core1        bash "$ROOT/scripts/test-wave-gate.sh" --shard core1
harness portability            bash "$ROOT/scripts/test-portability.sh"
harness cross-review           bash "$ROOT/scripts/test-cross-review.sh"
harness wave-gate-range1       bash "$ROOT/scripts/test-wave-gate.sh" --shard range1
harness check-setup            bash "$ROOT/scripts/test-check-setup.sh"
harness install                bash "$ROOT/scripts/test-install.sh"
harness quality-sonar          node "$ROOT/scripts/test-quality.mjs" --shard sonar
harness quality-mutation       node "$ROOT/scripts/test-quality.mjs" --shard mutation
harness quality-core           node "$ROOT/scripts/test-quality.mjs" --shard core
harness worktree-cleanup1      bash "$ROOT/scripts/test-worktree.sh" --shard cleanup1
harness worktree-cleanup2      bash "$ROOT/scripts/test-worktree.sh" --shard cleanup2
harness worktree-eventlog      bash "$ROOT/scripts/test-worktree.sh" --shard eventlog
harness wave-gate-core2b       bash "$ROOT/scripts/test-wave-gate.sh" --shard core2b
harness wave-gate-rounds       bash "$ROOT/scripts/test-wave-gate.sh" --shard rounds
harness p7-runner-gate         bash "$ROOT/scripts/test-p7-runner-gate.sh"
harness uninstall              bash "$ROOT/scripts/test-uninstall.sh"
harness curation               bash "$ROOT/scripts/test-curation.sh"
harness preflight-biome        bash "$ROOT/scripts/test-preflight-biome.sh"
harness runner-interruption    bash "$ROOT/scripts/test-runner-interruption.sh"
harness install-scope          bash "$ROOT/scripts/test-install-scope.sh"
harness wave-plan-validator    bash "$ROOT/scripts/test-wave-plan-validator.sh"
harness mutation-file-list     node "$ROOT/scripts/test-mutation-file-list.mjs"
harness factory-dispatcher     bash "$ROOT/scripts/test-factory-dispatcher.sh"
harness worktree-runner        bash "$ROOT/scripts/test-worktree.sh" --shard runner
harness risk-check             bash "$ROOT/scripts/test-risk-check.sh"
harness context-bundles        bash "$ROOT/scripts/test-compile-context-bundles.sh"
harness render                 bash "$ROOT/scripts/test-render.sh"
harness migration-drift        bash "$ROOT/scripts/test-migration-drift-check.sh"
harness in-session-driver      bash "$ROOT/scripts/test-in-session-driver.sh"
harness worktree-prepare       bash "$ROOT/scripts/test-worktree.sh" --shard prepare
harness review-with-claude     bash "$ROOT/scripts/test-review-with-claude.sh"
harness factory-env            bash "$ROOT/scripts/test-factory-env.sh"
harness worktree-delivery      bash "$ROOT/scripts/test-worktree.sh" --shard delivery-pressure
harness preflight-coderabbit   bash "$ROOT/scripts/test-preflight-coderabbit.sh"
harness sync-framework-claude  node "$ROOT/scripts/test-sync-framework.mjs" claude
harness sync-framework-codex   node "$ROOT/scripts/test-sync-framework.mjs" codex
harness sync-framework-ag      node "$ROOT/scripts/test-sync-framework.mjs" antigravity
harness resource-run           bash "$ROOT/scripts/test-resource-run.sh"
harness preflight-workers      bash "$ROOT/scripts/test-preflight-workers.sh"
harness unattended-handoff     bash "$ROOT/scripts/test-unattended-handoff.sh"
harness projects               bash "$ROOT/scripts/test-projects.sh"
harness review-with-codex      bash "$ROOT/scripts/test-review-with-codex.sh"
harness check-rendered         bash "$ROOT/scripts/test-check-rendered-skills.sh"
harness findings               bash "$ROOT/scripts/test-findings.sh"
harness log                    node "$ROOT/scripts/test-log.mjs"
harness log-collect-usage      node "$ROOT/scripts/test-log-collect-usage.mjs"
harness telemetry-replay       node "$ROOT/scripts/test-telemetry-replay.mjs"
harness stage-findings         node "$ROOT/scripts/test-stage-findings.mjs"
harness render-skills          bash "$ROOT/scripts/test-render-skills.sh"
harness delivery               bash "$ROOT/scripts/test-delivery.sh"
harness factory-refs-test      bash "$ROOT/scripts/test-factory-refs.sh"
harness shared-lock            bash "$ROOT/scripts/test-shared-lock.sh"
harness forge                  bash "$ROOT/scripts/test-forge.sh"
harness runner-context         bash "$ROOT/scripts/test-runner-context-recovery.sh"
harness story-slice            bash "$ROOT/scripts/test-story-slice.sh"
harness component-registry     node "$ROOT/skills/beerfac_4-dev/scripts/gen-component-registry.mjs" --selftest
harness factory-refs           node "$ROOT/scripts/check-factory-refs.mjs"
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
