#!/usr/bin/env bash
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/lib-portable.sh"
FIXTURES="$ROOT/scripts/fixtures/wave-plan-validator"
VALIDATOR="$ROOT/skills/beerfac_4-dev/scripts/validate-wave-plan.mjs"
CASE="$(mktemp -d)"
trap 'rm -rf "$CASE"' EXIT

prepare_case() {
  local plan_fixture="$1"
  local config_fixture="$2"
  rm -rf "$CASE/plan" "$CASE/2_PRDs"
  mkdir -p "$CASE/plan"
  cp "$FIXTURES/$plan_fixture" "$CASE/plan/PROJ-1-wave-1-plan.md"
  cp "$FIXTURES/$config_fixture" "$CASE/plan/wave-gate-config.json"
  mkdir -p "$CASE/2_PRDs"
  cp "$FIXTURES/prd-wording.md" "$CASE/2_PRDs/PROJ-1-PRD-1-wording.md"
}

run_validator() { node "$VALIDATOR" "$CASE/plan" "$CASE"; }

# A JSON plan can drive configured gates without hand-authored wave Markdown.
prepare_case plan-valid.md config-valid.json
rm "$CASE/plan/PROJ-1-wave-1-plan.md"
jq '.waves["1"].ac_commands[0].task="PROJ-1-PRD-1-US-1"' "$CASE/plan/wave-gate-config.json" >"$CASE/cfg"
mv "$CASE/cfg" "$CASE/plan/wave-gate-config.json"
jq '.waves["1"].ac_commands[0] as $a |
 {repos:[{id:"app",path:"/example",base:"main",checks:{build:{reason:"JS"},lint:{reason:"No lint"},typecheck:{reason:"JS"},regression:{command:"npm test"}}}],
 waves:[{id:"one",dependsOn:[],locks:[],stories:[{id:$a.task,repo:"app",files:$a.test_files,
 criteria:[{id:$a.id,command:$a.command,type:"unit",cwd:".",tests:["saves"],env:[],timeout:30}]}]}]}' "$CASE/plan/wave-gate-config.json" >"$CASE/plan/dev.json"
run_validator >/dev/null
sed 's/npm test/npm run wrong/g' "$CASE/plan/dev.json" >"$CASE/invalid"
mv "$CASE/invalid" "$CASE/plan/dev.json"
if run_validator >"$CASE/output" 2>&1; then echo "accepted dev.json command drift" >&2; exit 1; fi
grep -q "command differs" "$CASE/output"

# The dispatcher accepts a plan directory, never a PROJ-number/theme selector.
for provider in codex claude; do
  rc=0
  (cd "$CASE" && bash "$ROOT/skills/beerfac_factory/scripts/factory" check plan 6 varianten-finden) >"$CASE/output" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || { echo "$provider: invalid plan selector returned $rc" >&2; exit 1; }
  grep -qF '<projects>/PROJ-<X>-<theme>/3-4_plan' "$CASE/output" || { cat "$CASE/output" >&2; exit 1; }
  grep -qF 'not a PROJ number and theme' "$CASE/output" || { cat "$CASE/output" >&2; exit 1; }
done

expect_failure() {
  local expected="$1"
  if run_validator >"$CASE/output" 2>&1; then
    echo "expected validator failure containing: $expected" >&2
    exit 1
  fi
  if ! grep -F "$expected" "$CASE/output" >/dev/null; then
    echo "validator failed for the wrong reason; expected: $expected" >&2
    cat "$CASE/output" >&2
    exit 1
  fi
}

for expression in '.coverage_cmd="npm run coverage"' '.build_artifacts=[]' '.lint_cmd=42' '.complexity_cmd=""' '.arch_rules_cmd=7' '.mutation_cmd=[]' '.sonar_required="false"' '.sonar_required=null' '.sonar_required=1' '.app_root="/abs"' '.app_root="../up"' '.app_root=3' '.worktree_links=[]' '.worktree_links=[{path:"a",target:"../b"}]' '.worktree_links=[{path:"a"}]' '.resources={test_workers:0}' '.resources={max_parallel_commands:0}' '.resources=false' '.resources=null' '.resources={wait_seconds:-1}' '.resources={bogus:1}' '.resources=[]' '.resources={min_available_mb:"1g"}' '.coderabbit=false' '.coderabbit=null' '.coderabbit="off"' '.coderabbit=[]' '.coderabbit={enabled:"false"}' '.coderabbit={enabled:null}' '.coderabbit={enabled:0}' '.coderabbit={enabled:false,bogus:1}' '.ac_only_defer_after_red="true"' '.ac_only_defer_after_red=null' '.ac_only_defer_after_red=1' '.ac_only_defer_after_red=[]'; do
  prepare_case plan-valid.md config-valid.json
  jq "$expression" "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
  mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
  if run_validator >"$CASE/output" 2>&1; then echo "invalid quality config accepted: $expression" >&2; exit 1; fi
done

prepare_case plan-valid.md config-valid.json
jq '.app_root="app" | .worktree_links=[{path:"p/node_modules",target:"app/node_modules"}]' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
run_validator >"$CASE/output" 2>&1 || { cat "$CASE/output" >&2; echo "valid app_root/worktree_links rejected" >&2; exit 1; }

jq '.resources={min_available_mb:2048,max_memory_psi_full_avg10:10,wait_seconds:0,test_workers:2,max_parallel_commands:2}' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
run_validator >"$CASE/output" 2>&1 || { cat "$CASE/output" >&2; echo "valid resources rejected" >&2; exit 1; }

for defer in true false; do
  prepare_case plan-valid.md config-valid.json
  jq --argjson d "$defer" '.ac_only_defer_after_red=$d' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
  mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
  run_validator >"$CASE/output" 2>&1 || { cat "$CASE/output" >&2; echo "valid ac_only_defer_after_red rejected: $defer" >&2; exit 1; }
done
prepare_case plan-valid.md config-valid.json
jq '.ac_only_defer_after_red="yes"' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
run_validator >"$CASE/output" 2>&1 && { echo "non-boolean ac_only_defer_after_red accepted" >&2; exit 1; }
grep -F "ac_only_defer_after_red must be boolean" "$CASE/output" >/dev/null || { cat "$CASE/output" >&2; echo "ac_only_defer_after_red rejected for the wrong reason" >&2; exit 1; }

for coderabbit in '{}' '{"enabled":true}' '{"enabled":false}'; do
  prepare_case plan-valid.md config-valid.json
  jq --argjson cr "$coderabbit" '.coderabbit=$cr' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
  mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
  run_validator >"$CASE/output" 2>&1 || { cat "$CASE/output" >&2; echo "valid coderabbit switch rejected: $coderabbit" >&2; exit 1; }
done

prepare_case plan-valid.md config-valid.json
jq '.coderabbit={enabled:"no"}' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
run_validator >"$CASE/output" 2>&1 && { echo "invalid coderabbit switch accepted" >&2; exit 1; }
grep -F "coderabbit must be an object with an optional boolean 'enabled'" "$CASE/output" >/dev/null || { cat "$CASE/output" >&2; echo "coderabbit switch rejected for the wrong reason" >&2; exit 1; }

for required in true false; do
  prepare_case plan-valid.md config-valid.json
  jq --argjson required "$required" '.sonar_required=$required' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
  mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
  run_validator >/dev/null
done

prepare_case plan-valid.md config-valid.json
jq '.complexity_cmd="npm run complexity" | .arch_rules_cmd="npm run arch" | .mutation_cmd="npm run mutate"' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
run_validator >/dev/null

prepare_case plan-valid.md config-valid.json
jq '.waves["1"].ac_commands[0].external_dependency={reason:"review of seed revision abc",decided_by:"owner",decided_at:"2026-09-08T10:00:00Z",check_command:"node check-signoff.mjs"} | .waves["1"].regression_commands[0].selection_check_cmd="node scenarios.mjs --list"' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
run_validator >/dev/null
cp "$CASE/plan/wave-gate-config.json" "$CASE/dependency-valid.json"
for expression in 'del(.waves["1"].ac_commands[0].external_dependency.reason)' '.waves["1"].ac_commands[0].external_dependency.decided_by=""' '.waves["1"].ac_commands[0].external_dependency.decided_at="yesterday"' '.waves["1"].ac_commands[0].external_dependency=null' '.waves["1"].ac_commands[0].external_dependency.check_command=""'; do
  jq "$expression" "$CASE/dependency-valid.json" >"$CASE/plan/wave-gate-config.json"
  expect_failure external_dependency
done
jq '.waves["1"].regression_commands[0].selection_check_cmd=false' "$CASE/dependency-valid.json" >"$CASE/plan/wave-gate-config.json"
expect_failure selection_check_cmd
jq 'del(.waves["1"].ac_commands[0].command)' "$CASE/dependency-valid.json" >"$CASE/plan/wave-gate-config.json"
expect_failure "command must be a non-empty string"

prepare_case plan-valid.md config-valid.json
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null

prepare_case plan-valid.md config-valid.json
sed_i 's|npm test -- tests/validator.test.ts|npm test -- tests/validator.test.ts \&\& npx playwright test -g validator|' "$CASE/plan/PROJ-1-wave-1-plan.md"
jq '.waves["1"].ac_commands[0].command="npm test -- tests/validator.test.ts && npx playwright test -g validator"' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
expect_failure "must invoke exactly one test runner; split shell-chained commands"

prepare_case plan-valid.md config-valid.json
jq '.waves["1"].regression_commands[0].command="npm test -- tests && npx playwright test"' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
expect_failure "must invoke exactly one test runner; split shell-chained commands"

prepare_case plan-valid.md config-valid.json
jq '.waves["1"].ac_commands=["npm test -- tests/validator.test.ts"]' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
expect_failure "legacy string entries are unsupported; replace each with {id, task, command, test_files, auth_consuming}"

prepare_case plan-valid.md config-valid.json
jq 'del(.sonar_cmd)' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
expect_failure "sonar_cmd must be a non-empty top-level string"

prepare_case plan-valid.md config-config-extra-test.json
expect_failure "test_files differ"

prepare_case plan-valid.md config-command-drift.json
expect_failure "command differs"

prepare_case plan-valid.md config-duplicate-ac.json
expect_failure "more than one configured command"

prepare_case plan-duplicate-fulfills.md config-valid.json
expect_failure "must be fulfilled by exactly one task (found 2)"

prepare_case plan-undeclared-fulfills.md config-valid.json
expect_failure "Fulfills references undeclared AC"

prepare_case plan-extra-gate-command.md config-valid.json
expect_failure "Gate command PROJ-1-PRD-1-US-1-AC-99 is absent from Fulfills"

prepare_case plan-missing-gate-command.md config-valid.json
expect_failure "missing Gate command for PROJ-1-PRD-1-US-1-AC-1"

prepare_case plan-extra-test.md config-valid.json
expect_failure "test_files differ"

prepare_case plan-valid.md config-missing-regression.json
expect_failure "broad regression suite"

prepare_case plan-valid.md config-missing-auth-budget.json
expect_failure "require config.auth_budget"

prepare_case plan-valid.md config-protected-without-auth.json
expect_failure "protected routes require auth_state or authenticated_e2e_test_files"

prepare_case plan-valid.md config-protected-e2e-valid.json
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null

prepare_case plan-valid.md config-protected-e2e-unmapped.json
expect_failure "is absent from wave 1 AC/regression test_files"

prepare_case plan-valid.md config-protected-e2e-valid.json
jq '.frontend.routes[0].authenticated_e2e_test_files=["tests/validator.test.ts"]' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null

prepare_case plan-valid.md config-valid.json
jq '.waves["1"].regression_commands[0].reuse_passed=true' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null
jq '.waves["1"].regression_commands[0].reuse_passed="true"' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
expect_failure "reuse_passed must be boolean when present"
jq '.waves["1"].regression_commands[0] |= (.reuse_passed=true | .auth_consuming=true)' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
expect_failure "reuse_passed cannot cache auth-consuming commands"

prepare_case plan-valid.md config-readiness-float.json
expect_failure "readiness.timeout_seconds must be a positive integer"

prepare_case plan-narrow-command.md config-regression-repeats-ac.json
expect_failure "duplicates an AC command and test_files set"

prepare_case plan-narrow-command.md config-regression-same-file-broader.json
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null

prepare_case plan-valid.md config-valid.json
jq '.auth_budget={"preflight_cmd":"true","exhausted_exit_code":75,"rate_limit_evidence_cmd":"true"} | .waves["1"].ac_commands[0].auth_consuming=true' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
expect_failure "wave_required_reason must explain why hosted auth is needed before CI"

prepare_case plan-valid.md config-valid.json
jq '.phase_commands=[{"label":"hosted browser regression","phase":"nightly","command":"npm run test:e2e","test_files":["e2e/auth.spec.ts"],"auth_consuming":true}]' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
expect_failure "nightly phase command requires workflow_file"

prepare_case plan-valid.md config-valid.json
printf 'e2e:\n  script:\n    - npm run test:e2e\n' >"$CASE/.gitlab-ci.yml"
jq '.phase_commands=[{"label":"assembled regression","phase":"quality","command":"npm test","test_files":["tests/validator.test.ts"],"auth_consuming":false},{"label":"hosted browser regression","phase":"nightly","command":"npm run test:e2e","test_files":["e2e/auth.spec.ts"],"auth_consuming":true,"workflow_file":".gitlab-ci.yml"}]' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null

# Projects folder outside the code repo (FACTORY_PROJECTS_DIR, its own repository): workflow_file resolves
# against the code repo the check runs in, not against the plan folder's parents.
EXT="$CASE/ext"; EXT_PLAN="$EXT/projects/PROJ-1-ext/3-4_plan"
mkdir -p "$EXT/code" "$EXT_PLAN"
git -C "$EXT/code" init -q; git -C "$EXT/projects" init -q
cp "$CASE/.gitlab-ci.yml" "$EXT/code/.gitlab-ci.yml"
cp "$CASE/plan/"* "$EXT_PLAN/"
cp -r "$CASE/2_PRDs" "$EXT/projects/PROJ-1-ext/2_PRDs"
(cd "$EXT/code" && node "$VALIDATOR" "$EXT_PLAN") | grep -F "1 wave(s), 1 AC(s)" >/dev/null
if (cd "$EXT/projects" && node "$VALIDATOR" "$EXT_PLAN") >"$CASE/output" 2>&1; then echo "workflow_file resolved outside the code repo" >&2; exit 1; fi
grep -F "workflow_file does not exist" "$CASE/output" >/dev/null

# exported parsers: pure functions on plan text
node --input-type=module -e '
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const { parseStoryTable, parseStories } = await import(process.argv[1]);
const read = (name) => readFileSync(`${process.argv[2]}/${name}`, "utf8");

const rows = parseStoryTable(read("stories-valid.md"));
assert.deepEqual(rows, [
  { id: "`PROJ-1-PRD-1-US-1`", scope: "backend", agentType: "backend-implementer", complexity: "sonnet", canStart: "immediately", line: 7 },
  { id: "PROJ-1-PRD-1-US-2", scope: "full-stack", agentType: "`fullstack-implementer`", complexity: "opus (migration)", canStart: "US-1 merged", line: 8 },
]); // raw cells, fenced row ignored
assert.equal(parseStoryTable(read("plan-valid.md")), null);
const noAgentType = parseStoryTable(read("stories-duplicate.md"));
assert.deepEqual(noAgentType.map((row) => [row.id, row.agentType, row.line]), [["PROJ-1-PRD-1-US-1", undefined, 7], ["PROJ-1-PRD-1-US-1", undefined, 8]]);

const [one, two] = parseStories(read("stories-valid.md"));
assert.deepEqual([one.id, one.heading, one.line, one.scope, one.agent, one.split], ["PROJ-1-PRD-1-US-1", "PROJ-1-PRD-1-US-1: One", 14, "backend", "backend-implementer", "none"]);
assert.deepEqual(one.acs, [
  { id: "PROJ-1-PRD-1-US-1-AC-1", text: "single line", line: 19 },
  { id: "PROJ-1-PRD-1-US-1-AC-2", text: "first line\n  continues here\n\n  and ends after a gap", line: 20 },
]); // [x] accepted, multi-line kept, fenced AC ignored
assert.deepEqual([two.scope, two.agent, two.split, two.acs.length], ["full-stack", null, "fan-out", 1]);
const plain = parseStories(read("plan-valid.md"));
assert.deepEqual([plain[0].scope, plain[0].agent, plain[0].split], [null, null, null]);
assert.deepEqual(parseStories(read("stories-duplicate.md")).map((story) => [story.id, story.line]), [["PROJ-1-PRD-1-US-1", 10], ["PROJ-1-PRD-1-US-1", 11]]);
' "file://$(dirname "$VALIDATOR")/document-parser.mjs" "$FIXTURES"

# --stories: role per story from the Agent Type column, fail-closed (exit 2 naming story and plan)
stories_fail() { # fixture expected-message
  if node "$VALIDATOR" --stories "$FIXTURES/$1" >"$CASE/output" 2>&1; then echo "--stories accepted $1" >&2; exit 1; fi
  node "$VALIDATOR" --stories "$FIXTURES/$1" >/dev/null 2>&1 || [ $? -eq 2 ] || { echo "--stories $1: exit must be 2" >&2; exit 1; }
  grep -F "$1: PROJ-1-PRD-1-US-" "$CASE/output" | grep -F "$2" >/dev/null || { echo "--stories $1: expected '$2' with story and plan" >&2; cat "$CASE/output" >&2; exit 1; }
}
stories_fail stories-duplicate-row.md "duplicate row in the story table"
stories_fail stories-row-without-section.md "has no story section"
stories_fail stories-section-without-row.md "story section has no row"
stories_fail stories-unsupported-agent.md "unsupported Agent Type"
stories_fail stories-scope-conflict.md "table Scope 'frontend' contradicts"
stories_fail stories-agent-conflict.md "contradicts the section's **Scope:** agent"
stories_fail stories-split-conflict.md "Split: contract contradicts"
stories_fail stories-split-invalid.md "unsupported **Split:**"
stories_fail stories-duplicate.md "duplicate story section"
printf '# PROJ-1 Wave 1\n\nNo stories.\n' >"$CASE/empty.md"
if node "$VALIDATOR" --stories "$CASE/empty.md" >/dev/null 2>&1 || [ $? -ne 2 ]; then echo "--stories accepted a plan without table and stories" >&2; exit 1; fi
node "$VALIDATOR" --stories "$FIXTURES/stories-aliases.md" | jq -e '
  map([.id, .role, .split]) == [
    ["PROJ-1-PRD-1-US-1", "backend-implementer", "none"],
    ["PROJ-1-PRD-1-US-2", "implementer", "contract"],
    ["PROJ-1-PRD-1-US-3", "implementer", "none"],
    ["PROJ-1-PRD-1-US-4", "implementer", "none"]]
  and .[1].agentType == "full-stack-implementer" and .[0].scope == "backend (test-only)"' >/dev/null \
  || { echo "--stories alias normalization wrong" >&2; exit 1; }
for plan in stories-no-table.md stories-table-without-agent-type.md; do
  if node "$VALIDATOR" --stories "$FIXTURES/$plan" >"$CASE/output" 2>&1 || [ $? -ne 2 ]; then echo "--stories accepted $plan" >&2; exit 1; fi
  grep -qF "no story table with an Agent Type column" "$CASE/output" || { echo "--stories $plan: missing Agent Type message" >&2; exit 1; }
done
stories_fail stories-empty-table.md "story section has no row" # Agent Type header, no rows
stories_fail stories-short-row.md "unsupported Agent Type '(missing cell)'"
stories_fail stories-ascii-arrow.md "contradicts the section's **Scope:** agent 'frontend-implementer'"
node --input-type=module -e '
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const { parseStories } = await import(process.argv[1]);
const [story] = parseStories(readFileSync(process.argv[2], "utf8"));
assert.deepEqual([story.scope, story.agent], ["full-stack", "frontend-implementer"]); // ASCII arrow splits like →
' "file://$(dirname "$VALIDATOR")/document-parser.mjs" "$FIXTURES/stories-ascii-arrow.md"
node "$VALIDATOR" --stories "$FIXTURES/stories-agent-trailing.md" | jq -e 'map(.role) == ["implementer", "frontend-implementer", "backend-implementer"]' >/dev/null \
  || { echo "--stories: prose after the section agent (or no role token) must not be compared" >&2; exit 1; }
node "$VALIDATOR" --stories "$FIXTURES/stories-valid.md" | jq -e 'map(.role) == ["backend-implementer", "implementer"] and .[1].split == "fan-out"' >/dev/null \
  || { echo "--stories valid fixture wrong" >&2; exit 1; }

# AC wording, plan against ../2_PRDs (byte-exact after the checkbox/ID prefix)
PLAN="$CASE/plan/PROJ-1-wave-1-plan.md"
PRD="$CASE/2_PRDs/PROJ-1-PRD-1-wording.md"
prepare_prd() { prepare_case plan-valid.md config-valid.json; }
expect_output() { for text in "$@"; do grep -F -- "$text" "$CASE/output" >/dev/null || { echo "missing in output: $text" >&2; cat "$CASE/output" >&2; exit 1; }; done; }

prepare_prd # same wording; PRD checkbox [x] vs plan [ ] is prefix, not wording
run_validator >"$CASE/output" 2>&1
expect_output "1 wave(s), 1 AC(s)"
if grep -F "note:" "$CASE/output" >/dev/null; then echo "2_PRDs present but wording check skipped" >&2; exit 1; fi

prepare_prd # changed wording: ID, both texts, both paths
sed_i 's/AC-1: The plan is validated\./AC-1: The plan is checked./' "$PRD"
expect_failure "PROJ-1-PRD-1-US-1-AC-1: plan wording differs from the PRD"
expect_output "plan $PLAN:6: \"The plan is validated.\"" "PRD  $PRD:13: \"The plan is checked.\""

prepare_prd # AC without PRD entry; the QA section's AC-1 does not count
sed_i '1,/AC-1:/s/AC-1:/AC-3:/' "$PRD"
expect_failure "PROJ-1-PRD-1-US-1-AC-1: no PRD entry (AC-1 under US-1)"
expect_output "PRD  $PRD: (missing)"
rm "$PRD"
expect_failure "no PRD entry, expected one $CASE/2_PRDs/PROJ-1-PRD-1-*.md (titled # PROJ-1-PRD-1 if several), found 0"

prepare_prd # multi-line AC: continuation up to the next heading/bold line, wrapping is wording
sed_i 's/AC-1: The plan is validated\./AC-1: The plan\
  is validated./' "$PLAN" "$PRD"
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null
sed_i 's/^- \[x\] AC-1: The plan$/- [x] AC-1: The plan is/; s/^  is validated\.$/  validated./' "$PRD"
expect_failure "plan wording differs"
expect_output '"The plan\n  is validated."' '"The plan is\n  validated."'

continue_ac() { # snippet-file files...: insert the snippet after the AC-1 line
  local snippet="$1"; shift
  sed_i "/AC-1: The plan is validated\.\$/r $snippet" "$@"
}
printf '**Fett** stays part of the AC\n  and so does this line.\n' >"$CASE/bold.txt"
prepare_prd # a bold (non-label) line continues the AC: a change after it is wording
continue_ac "$CASE/bold.txt" "$PLAN" "$PRD"
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null
sed_i 's/and so does this line\./and so does that line./' "$PRD"
expect_failure "plan wording differs"
printf '  ```\n  code line\n  ```\n' >"$CASE/indented-fence.txt"
prepare_prd # a fence indented into the list item is AC text
continue_ac "$CASE/indented-fence.txt" "$PLAN" "$PRD"
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null
sed_i 's/^  code line$/  other line/' "$PRD"
expect_failure "plan wording differs"
printf '**Smoke Test:** not AC text\n' >"$CASE/label.txt"
printf '```\nnot AC text\n```\n' >"$CASE/fence.txt"
for snippet in label fence; do # a **Label:** line and an unindented fence still end the AC
  prepare_prd
  continue_ac "$CASE/$snippet.txt" "$PRD"
  run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null || { echo "$snippet must end the AC" >&2; exit 1; }
done

prepare_prd # trailing whitespace on the first AC line is not wording
sed_i 's/AC-1: The plan is validated\.$/&  /' "$PLAN"
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null

prepare_prd # PRD file choice: 2c's review records never count, several candidates resolve by first H1
printf '# Review changelog\n\n### US-1: x\n- [ ] AC-1: Other.\n' >"$CASE/2_PRDs/review-changelog.md"
printf '# PROJ-1-PRD-1 Review Decisions\n\n### US-1: x\n- [ ] AC-1: Other.\n' >"$CASE/2_PRDs/PROJ-1-PRD-1-wording-review-decisions.md"
printf '# Notes\n\n# PROJ-1-PRD-1: not the first H1\n' >"$CASE/2_PRDs/PROJ-1-PRD-1-notes.md"
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null
sed 's/^# PROJ-1-PRD-1:/# PROJ-1 PRD-1 —/' "$PRD" >"$CASE/2_PRDs/PROJ-1-PRD-1-copy.md"
expect_failure "no PRD entry, expected one $CASE/2_PRDs/PROJ-1-PRD-1-*.md (titled # PROJ-1-PRD-1 if several), found 2"

prepare_prd # AC IDs with a hyphenated suffix map like the parsers read them
sed_i 's/US-1-AC-1/US-1-AC-1-a/g' "$PLAN" "$CASE/plan/wave-gate-config.json"
expect_failure "PROJ-1-PRD-1-US-1-AC-1-a: no PRD entry (AC-1-a under US-1)"
sed_i 's/AC-1: The plan/AC-1-a: The plan/' "$PRD"
run_validator | grep -F "1 wave(s), 1 AC(s)" >/dev/null

prepare_case plan-valid.md config-valid.json # 2_PRDs as a file fails like a missing directory
rm -rf "$CASE/2_PRDs"; touch "$CASE/2_PRDs"
expect_failure "$CASE/2_PRDs is not a directory"

prepare_case plan-valid.md config-valid.json # no 2_PRDs/: the AC wording cannot be checked
rm -rf "$CASE/2_PRDs"
expect_failure "$CASE/2_PRDs is not a directory"


echo "wave-plan validator tests passed"

# regression reuse by declared inputs and concurrent groups
set_regression() { # $1 = jq expression applied to wave 1's first regression command
  jq "$1" "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"; mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
}
prepare_case plan-valid.md config-valid.json
set_regression '.waves["1"].regression_commands[0] += {reuse_passed:true,inputs:["apps/web","packages/shared/**","package-lock.json"],parallel_group:"suites"}'
run_validator >"$CASE/output" 2>&1 || { cat "$CASE/output" >&2; echo "valid inputs/parallel_group rejected" >&2; exit 1; }

for bad in \
  '.waves["1"].regression_commands[0] += {inputs:["apps/web"]}|inputs only applies with reuse_passed' \
  '.waves["1"].regression_commands[0] += {reuse_passed:true,inputs:[]}|inputs must be a non-empty array' \
  '.waves["1"].regression_commands[0] += {reuse_passed:true,inputs:"apps/web"}|inputs must be a non-empty array' \
  '.waves["1"].regression_commands[0] += {reuse_passed:true,inputs:["../outside"]}|inputs[0] must be a repo-relative' \
  '.waves["1"].regression_commands[0] += {reuse_passed:true,inputs:["/abs/path"]}|inputs[0] must be a repo-relative' \
  '.waves["1"].regression_commands[0] += {reuse_passed:true,inputs:["apps/*/src"]}|inputs[0] must be a repo-relative' \
  '.waves["1"].regression_commands[0] += {reuse_passed:true,inputs:["apps/web",""]}|inputs[1] must be a repo-relative' \
  '.waves["1"].regression_commands[0] += {parallel_group:""}|parallel_group must be a non-empty string' \
  '.waves["1"].regression_commands[0] += {parallel_group:"g",auth_consuming:true}|parallel_group cannot run auth-consuming'; do
  prepare_case plan-valid.md config-valid.json
  set_regression "${bad%%|*}"
  run_validator >"$CASE/output" 2>&1 && { echo "invalid regression declaration accepted: ${bad%%|*}" >&2; exit 1; }
  grep -F "${bad##*|}" "$CASE/output" >/dev/null || { cat "$CASE/output" >&2; echo "rejected for the wrong reason: ${bad%%|*}" >&2; exit 1; }
done


# advisory note: the same regression in 3+ waves without reuse_passed (never changes the verdict)
prepare_repeat_case() { # $1 = number of waves that declare the identical regression
  local count="$1" wave
  prepare_case plan-valid.md config-valid.json
  { printf '# PROJ-1-PRD-1: Plan Validation\n\n## User Stories\n'
    for wave in $(seq 1 "$count"); do printf '\n### US-%s: story\n**Acceptance Criteria:**\n- [ ] AC-1: The plan is validated.\n' "$wave"; done
  } >"$CASE/2_PRDs/PROJ-1-PRD-1-wording.md"
  for wave in $(seq 2 "$count"); do
    sed "s/US-1/US-$wave/g; s/Wave 1/Wave $wave/" "$CASE/plan/PROJ-1-wave-1-plan.md" >"$CASE/plan/PROJ-1-wave-$wave-plan.md"
    jq --arg w "$wave" '.waves[$w] = (.waves["1"] | tostring | gsub("US-1"; "US-" + $w) | fromjson)' \
      "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
    mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
  done
}
REPEAT_NOTE='note: regression "validator regression" repeats in waves'

# A `code` step of the architecture's Release Plan must be cited by a task; other phases need no task.
prepare_case plan-valid.md config-valid.json
printf '%s\n' '# PROJ-1 Architecture — demo' '' '## Release Plan' '| Step | Phase | Where | Action | Owner | Verify | Rollback |' '|---|---|---|---|---|---|---|' \
  '| R1 | code | api | Add flag, default off | agent | flag test | remove flag |' '| R2 | post-deploy | prod | Turn flag on | ops | read flag back | turn it off |' >"$CASE/plan/PROJ-1-architecture.md"
expect_failure 'Release Plan R1 (phase code) is in no task'
grep -qF 'Release Plan R2' "$CASE/output" && { cat "$CASE/output" >&2; echo "post-deploy step demanded a task" >&2; exit 1; }
sed_i 's/^\*\*What to build:\*\* /**What to build:** per Release Plan R1, /' "$CASE/plan/PROJ-1-wave-1-plan.md"
run_validator >"$CASE/output" 2>&1 || { cat "$CASE/output" >&2; echo "cited Release Plan step rejected" >&2; exit 1; }
# Several steps in one citation all count; a fenced example table and an escaped pipe change nothing.
printf '%s\n' '| R3 | code | api | Pipe `a \| b` | agent | test | revert |' '' '## Notes' '```' '## Release Plan' '| R9 | code | x | example only | agent | test | revert |' '```' >>"$CASE/plan/PROJ-1-architecture.md"
expect_failure 'Release Plan R3 (phase code) is in no task'
grep -qF 'R9' "$CASE/output" && { cat "$CASE/output" >&2; echo "fenced example Release Plan read as real" >&2; exit 1; }
sed_i 's/per Release Plan R1, /per Release Plan R1, R3 /' "$CASE/plan/PROJ-1-wave-1-plan.md"
run_validator >"$CASE/output" 2>&1 || { cat "$CASE/output" >&2; echo "list citation Release Plan R1, R3 rejected" >&2; exit 1; }

prepare_repeat_case 3
run_validator >"$CASE/output" 2>&1 || { cat "$CASE/output" >&2; echo "3-wave repeat fixture failed validation" >&2; exit 1; }
grep -F "$REPEAT_NOTE 1, 2, 3 without reuse_passed — consider reuse_passed plus inputs (beerfac_4-dev/references/wave-gate-config.md)" "$CASE/output" >/dev/null \
  || { cat "$CASE/output" >&2; echo "missing repeat note for a 3-wave regression" >&2; exit 1; }

prepare_repeat_case 2
run_validator >"$CASE/output" 2>&1 || { cat "$CASE/output" >&2; echo "2-wave repeat fixture failed validation" >&2; exit 1; }
! grep -F "$REPEAT_NOTE" "$CASE/output" >/dev/null || { cat "$CASE/output" >&2; echo "repeat note for only 2 waves" >&2; exit 1; }

prepare_repeat_case 3
jq '.waves["2"].regression_commands[0].reuse_passed = true' "$CASE/plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$CASE/plan/wave-gate-config.json"
run_validator >"$CASE/output" 2>&1 || { cat "$CASE/output" >&2; echo "reuse_passed repeat fixture failed validation" >&2; exit 1; }
! grep -F "$REPEAT_NOTE" "$CASE/output" >/dev/null || { cat "$CASE/output" >&2; echo "repeat note despite reuse_passed" >&2; exit 1; }

echo "wave-plan validator repeat-note tests passed"

# check.completed: one event per run in <projects>/PROJ-<X>-<theme>/logs/events.jsonl (strict logging, so a lost event
# fails); stdout, stderr and the exit code stay exactly those of a run with logging off. A plan outside the projects
# folder and a validator without a reachable log.mjs are silent no-ops.
PROJECTS="$CASE/projects"; PROJ_DIR="$PROJECTS/PROJ-1-demo"; EVENTS="$PROJ_DIR/logs/events.jsonl"
place_in_proj() { rm -rf "$PROJECTS"; mkdir -p "$PROJ_DIR"; cp -R "$CASE/plan" "$PROJ_DIR/3-4_plan"; cp -R "$CASE/2_PRDs" "$PROJ_DIR/2_PRDs"; }
logged_run() { # <expected-rc> <validator> <plan-dir> <repo> — compares the run with logging on and off
  local want="$1" on=0 off=0; shift
  FACTORY_PROJECTS_DIR="$PROJECTS" FACTORY_LOG=off node "$@" >"$CASE/off.out" 2>"$CASE/off.err" || off=$?
  FACTORY_PROJECTS_DIR="$PROJECTS" FACTORY_LOG_STRICT=1 node "$@" >"$CASE/on.out" 2>"$CASE/on.err" || on=$?
  [ "$on" -eq "$want" ] && [ "$off" -eq "$want" ] || { cat "$CASE/on.err" >&2; echo "check.completed: exit $on (logging on) / $off (off), expected $want" >&2; exit 1; }
  cmp -s "$CASE/on.out" "$CASE/off.out" && cmp -s "$CASE/on.err" "$CASE/off.err" \
    || { diff "$CASE/off.out" "$CASE/on.out" >&2; diff "$CASE/off.err" "$CASE/on.err" >&2; echo "check.completed: logging changed the validator output" >&2; exit 1; }
}
expect_event() { # <line> <jq filter that must hold>
  jq -e --slurp "length >= $1 and (.[$1 - 1] | .type == \"check.completed\" and .proj == \"PROJ-1\" and .theme == \"demo\" and .step == \"4\"
    and .data.check == \"wave-plan\" and .data.step == \"4\" and (.data.duration_ms | type == \"number\") and $2)" "$EVENTS" >/dev/null \
    || { cat "$EVENTS" >&2; echo "check.completed: event $1 does not match: $2" >&2; exit 1; }
}
prepare_case plan-valid.md config-valid.json; place_in_proj
logged_run 0 "$VALIDATOR" "$PROJ_DIR/3-4_plan" "$PROJ_DIR"
expect_event 1 '.status == "ok" and .data.ok == true and .data.exit_code == 0 and .data.errors == 0 and .data.warnings == 0'
prepare_repeat_case 3; place_in_proj
logged_run 0 "$VALIDATOR" "$PROJ_DIR/3-4_plan" "$PROJ_DIR"
expect_event 1 '.data.ok == true and .data.warnings == 1'
jq '.coverage_cmd="npm run coverage" | .lint_cmd=42' "$PROJ_DIR/3-4_plan/wave-gate-config.json" >"$CASE/config.tmp"
mv "$CASE/config.tmp" "$PROJ_DIR/3-4_plan/wave-gate-config.json"
logged_run 1 "$VALIDATOR" "$PROJ_DIR/3-4_plan" "$PROJ_DIR"
expect_event 2 '.status == "failed" and .data.ok == false and .data.exit_code == 1 and .data.errors == 2'
rm "$PROJ_DIR/3-4_plan/wave-gate-config.json"
logged_run 1 "$VALIDATOR" "$PROJ_DIR/3-4_plan" "$PROJ_DIR"
expect_event 3 '.status == "failed" and .data.errors == 1'
# --stories is a reader, not a check (this plan has no story table: exit 2); a usage error records nothing
logged_run 2 "$VALIDATOR" --stories "$PROJ_DIR/3-4_plan/PROJ-1-wave-1-plan.md"
logged_run 2 "$VALIDATOR"
[ "$(wc -l <"$EVENTS")" -eq 3 ] || { cat "$EVENTS" >&2; echo "check.completed: --stories or usage error logged" >&2; exit 1; }
# plan outside the projects folder, or no log.mjs next to (or reachable from) the validator: nothing, silently
prepare_case plan-valid.md config-valid.json; place_in_proj
logged_run 0 "$VALIDATOR" "$CASE/plan" "$CASE"
mkdir -p "$CASE/lone"; cp "$VALIDATOR" "$ROOT/skills/beerfac_4-dev/scripts/document-parser.mjs" "$CASE/lone/"
logged_run 0 "$CASE/lone/validate-wave-plan.mjs" "$PROJ_DIR/3-4_plan" "$PROJ_DIR"
[ ! -e "$EVENTS" ] || { cat "$EVENTS" >&2; echo "check.completed: logged without a reachable log.mjs or outside the projects folder" >&2; exit 1; }
echo "wave-plan validator check.completed tests passed"
