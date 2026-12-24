# wave-gate-config.json

Feeds `factory gate wave` (`beerfac_4-dev`, P5); its commands are the ones the outer Ralph verification loop runs.
Structure is enforced by `factory check plan` — write from the example below, run the validator, and fix what it reports.
This reference covers the schema, judgment rules, and hook/resource contracts the validator cannot infer on its own.

## Example

```json
{
  "build_cmd": "npm run build",
  "sonar_cmd": "npm run sonar",
  "timeouts": {
    "ac_seconds": 300,
    "ralph_stall_seconds": 300,
    "build_seconds": 600,
    "browser_seconds": 120
  },
  "auth_provider_rate_limited": true,
  "auth_budget": {
    "preflight_cmd": "npm run auth:budget-check",
    "rate_limit_evidence_cmd": "npm run auth:rate-limit-check",
    "exhausted_exit_code": 75
  },
  "frontend": {
    "dev_cmd": "npm run dev",
    "dev_url": "http://localhost:3000",
    "readiness": { "path": "/health", "timeout_seconds": 60, "interval_seconds": 2 },
    "routes": [
      {
        "wave": "1",
        "path": "/account",
        "expected_url": "http://localhost:3000/account",
        "expected_text": "Your account",
        "protected": true,
        "auth_state": "tests/e2e/.auth/user.json"
      }
    ]
  },
  "phase_commands": [
    {
      "label": "hosted browser auth regression",
      "phase": "nightly",
      "command": "npm run test:e2e -- tests/e2e/auth.spec.ts",
      "test_files": ["tests/e2e/auth.spec.ts"],
      "auth_consuming": true,
      "workflow_file": ".gitlab-ci.yml"
    }
  ],
  "waves": {
    "1": {
      "codex_effort": "high",
      "advisory_severities": ["medium", "low"],
      "ac_commands": [
        {
          "id": "PROJ-1-PRD-1-US-1-AC-1",
          "task": "PROJ-1-PRD-1-US-1",
          "command": "npm test -- src/auth/password.test.ts",
          "test_files": ["src/auth/password.test.ts"],
          "auth_consuming": false
        },
        {
          "id": "PROJ-1-PRD-1-US-1-AC-2",
          "task": "PROJ-1-PRD-1-US-1",
          "command": "npm run test:e2e -- tests/e2e/login-callback.spec.ts",
          "test_files": ["tests/e2e/login-callback.spec.ts"],
          "auth_consuming": true,
          "wave_required_reason": "Verifies hosted OAuth callback state that cannot be mocked locally before CI"
        }
      ],
      "regression_commands": [
        {
          "label": "auth regression suite",
          "command": "npm test -- src/auth",
          "test_files": ["src/auth/password.test.ts", "src/auth/session.test.ts"],
          "auth_consuming": false,
          "require_non_empty_selection": true,
          "reuse_passed": true,
          "inputs": ["src/auth", "packages/auth-core/**"]
        }
      ]
    }
  }
}
```

Optional top-level keys (`lint_cmd`, `build_artifacts`, `build_final_wave_only`, `coverage_cmd` + `coverage_artifacts`, `complexity_cmd`, `arch_rules_cmd`, `mutation_cmd`, `coderabbit`, `ac_only_defer_after_red`, `sonar_required`, `resources`, `app_root`, `worktree_links`) are omitted until needed. `resources.test_workers` has no default and is omitted deliberately so it is not copied blindly.

## Schema Reference

### Top-level keys

| Key | Type / Required | Purpose |
| --- | --- | --- |
| `build_cmd` | string (required by gate) | Project build command run in the build/review phase. |
| `build_final_wave_only` | boolean (optional, default `false`) | Defer `build_cmd` to the final wave when `true`, skipping redundant builds on intermediate waves. |
| `sonar_cmd` | non-empty string (required) | Real Sonar entry point for the PROJ-end Quality Gate; keep non-empty even when unconfigured. |
| `sonar_required` | boolean (optional) | Forces mandatory Sonar analysis (`false` never overrides root `sonar-project.properties`). |
| `timeouts` | object (required by gate) | Required: `ac_seconds`, `build_seconds`, `browser_seconds` (+ `coderabbit_seconds` if CodeRabbit enabled; enforced by gate, not validator). Optional: `ralph_stall_seconds`, `complexity_seconds`, `arch_rules_seconds` (default `ac_seconds`), `mutation_seconds`. |
| `lint_cmd` | non-empty string (optional) | Lint command (default `npm run lint`). |
| `build_artifacts` | non-empty string[] (optional) | Output paths for final-wave build reuse (deterministic builds only). |
| `coverage_cmd` | non-empty string (optional) | Standalone coverage command keeping `sonar_cmd` scanner-only. Requires `coverage_artifacts`; must not duplicate a `phase: "quality"` command. |
| `coverage_artifacts` | non-empty string[] (with `coverage_cmd`) | Coverage report paths produced by `coverage_cmd`. |
| `complexity_cmd` | non-empty string (optional) | Static complexity/duplication check run last in the AC pass (`WAVE_BASE_SHA` in env). |
| `arch_rules_cmd` | non-empty string (optional) | Static dependency-direction check run last in the AC pass (`WAVE_BASE_SHA` in env). |
| `mutation_cmd` | non-empty string (optional) | Mutation test wrapper run once at PROJ-end Quality Gate (never per wave). |
| `coderabbit` | `{ "enabled"?: boolean }` (optional) | Opt-in CodeRabbit switch (default off; invalid shape → gate exits `64`, validator/preflight reject). |
| `ac_only_defer_after_red` | boolean (optional, default `false`) | Opt-in fast-fail deferral for slow `--ac-only` reruns (non-boolean → gate exits `64`, validator rejects). |
| `auth_provider_rate_limited` | boolean (optional) | Marks hosted auth rate-limited; requires `auth_budget` with `rate_limit_evidence_cmd`. |
| `auth_budget` | object (required if any `auth_consuming: true` or `auth_provider_rate_limited: true`) | `{ preflight_cmd, exhausted_exit_code, rate_limit_evidence_cmd? }`. `exhausted_exit_code` is a required explicit integer `1..255` (conventionally `75`). |
| `frontend` | object (optional) | Dev server, readiness probe, and smoke routes. Omit for backend-only PROJs. |
| `phase_commands` | object[] (optional) | Post-wave `quality` suites and CI/nightly deferred suites. |
| `resources` | object (optional) | Host admission thresholds and concurrency caps (`min_available_mb`, `max_memory_psi_full_avg10`, `wait_seconds`, `max_parallel_commands`, `test_workers`). |
| `app_root` | relative path (optional, default `.`) | Directory without `..` holding `package.json` and lockfile in nested-app repos. |
| `worktree_links` | `{ path, target }[]` (optional) | Non-empty array of relative paths without `..` recreating ignored dev-asset symlinks. |
| `waves` | object (required) | Map of wave number strings (`"1"`, `"2"`, …) matching one-based `dev.json` wave positions or legacy Markdown wave numbers. |

### Wave keys (`waves.<N>`)

| Key | Type / Required | Purpose |
| --- | --- | --- |
| `ac_commands` | non-empty object[] (required) | Structured AC proofs, one per declared wave AC. |
| `regression_commands` | non-empty object[] (required) | Broad regression suites covering shared behaviour touched by wave `<N>` (at least one). |
| `advisory_severities` | string[] (required if CodeRabbit enabled) | Open ledger severities that do not block the gate (e.g. `["medium", "low"]`). |
| `codex_effort` | string (optional) | Review effort level: default `"high"`, `"medium"` for polish waves. |

**Structured entry schemas:**

- **`ac_commands[]`:** requires `id`, `task` (full story ID in JSON plans, task heading for legacy Markdown), `command` (match the criterion command; single test runner, no `&&`, `||`, or `;`), `test_files` (owned story paths for JSON, exact task `Files` `Test:` set for legacy Markdown), and `auth_consuming` (boolean). Requires `wave_required_reason` (non-empty string explaining why hosted auth is needed before CI) whenever `auth_consuming: true`. Optional `external_dependency` (`{ reason, decided_by, decided_at, check_command }`, `decided_at` ISO-8601 with `Z` or `±HH:MM`).
- **`regression_commands[]`:** requires `label`, `command` (single test runner, no `&&`, `||`, or `;`), `test_files` (non-empty; must not duplicate an AC's command + `test_files`), and `auth_consuming` (boolean). Requires `wave_required_reason` whenever `auth_consuming: true`. Optional: `require_non_empty_selection`, `reuse_passed` (forbidden with `auth_consuming: true`), `inputs` (non-empty repo-relative files/dirs, no `..` or globs except optional trailing `/**`; requires `reuse_passed: true`), `parallel_group` (non-empty string; forbidden with `auth_consuming: true`), `selection_check_cmd`.
- **`phase_commands[]`:** requires `label`, `phase` (`"quality" | "ci" | "nightly"`), `command`, `test_files`, `auth_consuming`. `quality` entries need unique `label`s and must not duplicate `coverage_cmd`. `ci`/`nightly` entries require `workflow_file` (`.gitlab-ci.yml`, a `.github/workflows/` file, or an included file) containing that exact `command` on a non-comment line.
- **`frontend`:** requires `routes` array; non-empty `routes` requires `dev_cmd`, `dev_url`, and `readiness` (`{ path, timeout_seconds > 0, interval_seconds > 0 }`). Each route needs `wave`, `path`, `expected_url` (pathname must match `path`), `expected_text`, `protected`. Protected routes require `auth_state` or `authenticated_e2e_test_files`; every file in `authenticated_e2e_test_files` must also appear in that wave's `ac_commands[].test_files` or `regression_commands[].test_files`.

## Judgment rules

- **AC commands:**
  - Pick the cheapest deterministic proof of the new behaviour using one test runner (no shell chaining).
  - Output must print a parseable selected-test count (`Running N tests`, `Tests N passed`, `# tests N`, `N passed`) — zero or unparseable counts block.
  - Set `auth_consuming: true` only when the story changes auth or nothing cheaper proves it, and justify it in `wave_required_reason`.
- **Regressions, caching & parallelism:**
  - Choose the smallest suite covering shared behaviour the wave touches — never a replay of prior ACs, auth suites, or the full E2E inventory, and never full-file AC coverage repeated inside a larger command.
  - Set `require_non_empty_selection: true` for runners that can silently select zero tests.
  - Use `reuse_passed: true` only for deterministic suites with no dependencies outside the repo — never auth, browser, or shared/remote-DB checks (a throwaway DB provisioned by the suite is fine). Clear cached Ralph evidence after dependency, runtime, or environment changes. Reuse keys on a content fingerprint of committed code, so evidence/ledger/state/context commits do not invalidate it.
  - Add `inputs` (with `reuse_passed: true`) so later waves skip a suite when its declared inputs, root lockfiles/`package.json`/`tsconfig*`/test-runner config, command, and Node version are unchanged since an earlier pass. List every imported workspace package (unlisted paths go unnoticed); trailing `/**` is allowed while other globs and `..` are rejected; the final wave always runs fresh; an input matching no committed file fails the gate.
  - Use `parallel_group` to run matching regressions concurrently up to `resources.max_parallel_commands` — only for independent, non-auth suites without shared mutable state (e.g. a DB-free web suite alongside an API suite).
  - Filtered browser suites add a read-only `selection_check_cmd` using the same selector, listing tests without browser/DB/auth and printing a supported positive count (e.g. `Running 3 tests`); the gate runs it in Phase 0 before ACs.
- **Making repeated suites cheap:**
  - Measure first from the runner's JSON or JUnit reporter and optimise the files that dominate, not the ones that feel slow.
  - Add `reuse_passed` + `inputs` for deterministic suites repeated across waves, and `parallel_group` for independent non-auth suites (`factory check plan` notes regressions repeating in 3+ waves without `reuse_passed`).
  - For DB-backed suites, provision one template database (keyed by migration-file hash + CLI/server version) and clone per test file instead of migrating from scratch every time; keep real replay for migration tests.
  - Set worker count (`resources.test_workers` or runner CLI flags) from host cores after measuring one suite at two settings; preflight prints host core count beside the configured value.
- **Phase commands:**
  - Move full hosted-auth and Playwright suites here (`quality` runs once after all waves; `ci`/`nightly` require a `workflow_file` running that exact command). Deferral never replaces the wave's own AC proof.
- **Frontend routes & browser files:**
  - Use `authenticated_e2e_test_files` instead of `auth_state` only when that scenario truly verifies the route. A redirect to login is never smoke success. Omit `frontend` for backend-only PROJs.
  - **Test file size:** the gate warns on any declared AC or regression test file above 800 lines without failing or auto-splitting; split only at a planned boundary and update task, config, and route mappings together.
  - **Browser suites:** keep one scenario file per wave or cohesive feature with a named owner (e.g. `tests/e2e/wave-<N>.test.mjs`) and colocate wave fixture cleanup; list shared proof helpers in both task `Test:` and `test_files`; use the project's runner (`node --test` only without inherited lock descriptors).
  - **Splits & helper refresh:** never split suites automatically — a deliberate split updates task/config/route mappings together, reruns affected suites, invalidates cached evidence, and keeps old certificates as historical proof only. Refresh helpers at a quiet setup/resume boundary before using new config fields, as older gates ignore them.
- **CodeRabbit, `advisory_severities` & `codex_effort`:**
  - `coderabbit: { "enabled": true }` is opt-in and **off by default** (absent, `{}`, or `enabled: false`). Never enable automatically — only on explicit user request. Invalid shapes (non-object, unknown key, non-boolean `enabled`) are config errors (gate exits `64`; validator and preflight reject), never silently skipping.
  - **When disabled:** the build still runs unchanged, while `coderabbit review`, the 150-file wave-scope cap, normalization, and CodeRabbit ledger ingest turn off; `timeouts.coderabbit_seconds` is optional (still validated if present), preflight skips CodeRabbit tool/auth hard checks, setup skips `.coderabbit.yaml`, and the gate writes `CodeRabbit: DISABLED (opt-in, coderabbit.enabled is not true in wave-gate-config)` in logs and the PASSED block. Cost of the default: no automatic code review runs in the wave gate (ACs, regressions, smoke, static checks, build, and PROJ-end Quality Gate/QA remain).
  - **When enabled:** `coderabbit` is a hard tool, `timeouts.coderabbit_seconds` and wave `advisory_severities` are required, and pre-checks enforce missing tool/wave base plus a 150-file wave-scope cap (`WAVE_BASE..HEAD`, excluding `5_progress/` evidence and findings ledgers). Incremental retry-range mechanics live in `beerfac_4-dev`'s `references/wave-gate.md`.
  - **Gate pre-checks & `advisory_severities`:** before tests (skipped on `--ac-only`), the gate fast-fails on any open ledger finding outside `advisory_severities`, with CodeRabbit on or off (absent = every open finding blocks). Normally `["medium", "low"]`; add `"high"` only for low-risk polish/doc/test waves; never `"critical"`, `"blocker"`, or `"error"` without explicit user acceptance.
  - **`codex_effort`:** default `"high"`; `"medium"` for polish waves.
- **`ac_only_defer_after_red`:**
  - Opt-in boolean (default `false`; non-boolean → gate exits `64`, validator rejects) for multi-minute waves.
  - In a `--ac-only` rerun where a prior round left a red record for an AC (same `id` and `command`), once a previously red AC fails again, uncached non-previously-red ACs are skipped as `deferred` (rc `-1`, 0 selected, empty log; printed `deferred, NOT run`) and the round fails (`ralph_status: failed`).
  - Cached passes for identical code are still reused for free; every other previously red AC still runs so failures stay bundled; static checks stay unevaluated.
  - Never defers round 1, full gate runs, runs with missing/unreadable history, or ACs whose `id` or `command` changed.
  - Deferred is never a pass (excluded from cache, first-pass yield, route coverage, round counts, `factory timeline`; round cannot succeed). Turning all previously red ACs green runs the remaining ACs in the same invocation. Trade-off: deferred failures appear one round later.
- **Sonar policy (`sonar_required`, `sonar_cmd`):**
  - Analysis is required when `sonar_required` is `true` or root `sonar-project.properties` exists (`false` never overrides). Set `sonar_required: true` for wrappers/alternate properties paths or explicit user requirements.
  - Keep a non-empty `sonar_cmd` even for unconfigured projects (its presence alone does not require analysis). P0 hard-fails missing scanner engine/auth when required, else records `sonar: project not configured`; the Quality Gate refuses both Sonar skip reasons when required.
- **`external_dependency`:**
  - Keep the AC's `command` and `test_files` unchanged and runnable once approved; record the real decision in `decisions.md` (never invent it).
  - Read-only `check_command` exits `0` only for a valid approval matching current scope/revision, `76` when absent (gate marks `blocked_external` and exits `76` without certifying or unlocking dependents), or any other code for checker failure. Replan independent dependencies instead of descoping the AC.
- **Nested apps (`app_root`, `worktree_links`):**
  - `app_root` (relative path without `..`, default `.`) holds `package.json` and the lockfile; used by `factory worktree prepare`, preflight, and registry scan (`<app_root>/src`).
  - `worktree_links` (`[{ "path": "1d_prototypes/x/node_modules", "target": "app/node_modules" }]`, both relative without `..`, `path` git-ignored, `target` existing after install) makes `factory worktree prepare` recreate ignored dev-asset symlinks; cleanup tolerates declared links while other ignored payloads still retain the worktree.
- **Legacy string `ac_commands`:**
  - Unsupported — convert each entry by hand to `{ id, task, command, test_files, auth_consuming }`, re-validate, and get approval again.

## Hook, Wrapper & Resource Contracts

### Static checks (`complexity_cmd`, `arch_rules_cmd`)

- Run last in the AC pass once ACs are green, with `WAVE_BASE_SHA` in env; absent → skipped. Optional `timeouts.complexity_seconds` and `timeouts.arch_rules_seconds` default to `ac_seconds`.
- Each must exit `0` and print a positive analysed-file count (`Analysed N files`, `N files checked`, `N modules cruised`); otherwise the gate fails it as a silent no-op. Wrap tools that omit file counts.
- `complexity_cmd` checks complexity/duplication on the wave's changed files; `arch_rules_cmd` enforces `beerfac_architecture` (Step 3) dependency direction. Thresholds live in the tool's own config — start looser than human defaults (agents hold more in short-term memory) and tighten based on observed run metrics.
- Failures are gate failures carrying verbatim tool output, not ledger findings.

### Mutation testing (`mutation_cmd`)

- Runs once at the PROJ-end Quality Gate, never per wave; set `timeouts.mutation_seconds` explicitly.
- Receives `BASE_SHA` (P0 base tag) and `CHANGED_FILES_FILE` (absolute path to a temp NUL-separated file list from `git diff -z --name-only --diff-filter=d BASE_SHA..HEAD`, deletions excluded). `CHANGED_FILES` is never exported, even if set in the parent shell — no whole-repo fallback.
- Must scope to listed files, filter unsupported types inside the wrapper (fail with an explanation if none remain; never widen scope), print `Mutants: N` (positive control) and `Survivors: N`, and exit `0` = threshold met, `1` = survivors (`Survivors: N` > 0; exit `1` without it = no evidence), other non-zero = failed run (wrap tools with different exit codes; gitignore temp/report dirs).
- Read NUL records without line splitting, shell expansion, or `eval`; an empty list must never mutate the whole repo. `CHANGED_FILES_FILE` is deleted on exit, failure, timeout, or handled signals (`SIGINT`, `SIGTERM`, `SIGHUP`, `SIGQUIT`); `SIGKILL` or a crash may leave its private temp dir behind. Never persist or reuse `CHANGED_FILES_FILE`.
- Node currently buffers Git path output up to 1 MiB; larger lists fail without invoking the wrapper or widening scope (stream the list if a project reaches this limit).

```bash
set -euo pipefail
: "${BASE_SHA:?missing mutation base}" "${CHANGED_FILES_FILE:?missing mutation file list}"
[[ -f "$CHANGED_FILES_FILE" && -r "$CHANGED_FILES_FILE" ]] || exit 2
mapfile -d '' -t changed_files < "$CHANGED_FILES_FILE"
((${#changed_files[@]} > 0)) || { echo 'No changed files; no mutation scope' >&2; exit 2; }
# Filter unsupported file types here; fail if none remain (never widen scope).
# Pass the array to the real tool's file-selection interface:
# project-mutation-tool -- "${changed_files[@]}"
# Normalize its exit status and print actual Mutants: N and Survivors: N counts.
```

### Auth budget hooks (`auth_budget`)

- **`preflight_cmd`:** exits `exhausted_exit_code` (explicit integer `1..255`, conventionally `75`) when hosted-auth budget is exhausted.
- **`rate_limit_evidence_cmd`:** runs after a failed auth-consuming command (required when `auth_provider_rate_limited: true`) to check provider/server state outside the test log. Receives `WAVE`, `WAVE_GATE_CONFIG`, `RALPH_STATE`, `AC_ID`, `AC_LOG`. Exit `0` + decisive evidence = rate-limited; `1` = not rate-limited; other = infrastructure failure.
- **Negative control:** with `FACTORY_AUTH_BUDGET_NEGATIVE_CONTROL=1`, `preflight_cmd` reports exhaustion without consuming an identity and `rate_limit_evidence_cmd` exits `0` with simulated evidence.

### Host resources (`resources`, `resource_run`, `resource_check`)

- **Defaults & validation:** optional `resources` defaults to `{ "min_available_mb": 1024, "max_memory_psi_full_avg10": 20, "wait_seconds": 300, "max_parallel_commands": 2 }` (`test_workers` has no default). Non-negative integers; `test_workers` and `max_parallel_commands` must be positive (`>= 1`); `0` is valid for memory/PSI thresholds and `wait_seconds` (`0` checks immediately). Invalid, unknown, or `null` values exit `64`.
- **Admission guard (`compat.sh`):** guards ACs, regressions, builds, reviews, static checks, and browser launches. Reads Linux `MemAvailable` capped by `/proc/self/cgroup` limiting ancestors + memory PSI `full avg10` (macOS: free + inactive + speculative via `vm_stat`, no PSI). Missing telemetry is reported while command-capacity admission continues.
- **Wait & failure:** waits at most `wait_seconds`, then exits `77` without launching (`infrastructure_failed`, uncertified). Never kills existing processes for headroom, and never treats timeouts or exit codes as proof of OOM.
- **Worker tuning (`test_workers`):** exports `VITEST_MAX_WORKERS` without overriding an explicit existing value (other runners use CLI flags). Unset uses the runner default; avoid small fixed caps like `2` — roughly half the host's cores is a sound starting point when `max_parallel_commands` is `1`–`2` and DB/connection limits allow. Measure one suite at two settings first.
- **Pool primitives:**
  - `resource_run CONFIG LABEL command args…` reserves one shared host slot until exit (default capacity `2` so build and review overlap); nested guarded calls with a live inherited lease recheck headroom and share that slot.
  - `resource_check CONFIG LABEL` performs admission only for orchestrators launching guarded tools.
  - Keep the same `max_parallel_commands` policy across participating commands on one host (does not control unrelated processes or nested tool parallelism, and is not an OOM guarantee). Locks live in a private per-user temp dir; without kernel locks, interrupted-process cleanup releases portable `mkdir` slots, but an uncatchable kill can leave a stale slot that must be removed after verifying its owner is gone.
