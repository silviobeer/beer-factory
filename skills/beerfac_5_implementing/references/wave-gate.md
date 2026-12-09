# Wave gate and wave-scoped Outer Ralph

The binding rules behind SKILL.md items 3, 6 and 7. `factory gate wave` enforces them; this file says what it checks and how the lead recovers when it is red.

## Wave gate

Before spawning ANY worker for wave N+1, `factory gate wave` MUST exit 0 for wave N.

Doc-input collection is owned by Skill 7. Do not fill documentation summaries or Post-Wave-Notes blocks during Step 5. Keep `progress.md`, commit messages, and `agent.md` accurate; Skill 7 harvests those sources after QA.

```bash
bash scripts/factory gate wave <N> <PROJ-X> <theme>
```

Exit code ≠ 0 → STOP. For `blocked_external` / exit 76, retain the AC and
wait for its declared prerequisite (see § Outer Ralph below); do not dispatch a code repair.
For other failures, fix the failing check and rerun until green. Only then
spawn the next wave's workers.

For a provider signature only (`over_request_rate_limit`, `Request rate limit reached`, or HTTP/status 429), the gate pauses and retries that AC once. For auth-consuming browser commands, `auth_budget.rate_limit_evidence_cmd` may establish the same fact from server/provider evidence outside the Playwright stream; its output is retained. A second occurrence is red infrastructure, not a reason to widen limits. Other failures — including a test name containing “rate limit” — are ordinary red ACs.

Before P0 seals an auth-budget project, `bash scripts/factory gate wave --auth-budget-negative-control 1 <PROJ-X> <theme>` must return the configured exhausted exit code and persist `infrastructure_failed`. It exercises the configured hooks with `FACTORY_AUTH_BUDGET_NEGATIVE_CONTROL=1` and never drains a real hosted bucket.

The script validates:
1. **Current wave ACs** — every structured `ac_commands` entry exits 0 and reports a non-empty selected-test count. A cached pass requires the same command, test files, auth classification, gate-config fingerprint, positive selection, and committed `verified_head`; equivalent commands may share execution across AC IDs, with evidence recorded for each ID. Changed or uncommitted code cannot be certified.
2. **Declared targeted regressions** — every `regression_commands` entry covers shared behavior affected by this wave and runs after the current ACs and before smoke; selection-aware entries must prove that they selected tests. Broad hosted-auth/browser suites belong in `phase_commands`, not every wave.
3. **Smoke Test** — the configured dev server is reused or started by the gate. Anonymous routes must match URL and characteristic content; redirects are failures. Protected routes require auth state or authenticated E2E coverage.
4. **Component registry** — `factory render registry --check` passes where applicable.
5. **Static checks (optional)** — `complexity_cmd` and `arch_rules_cmd`, run last in the AC pass (`--ac-only` and the full gate) once the ACs are green; contract in `beerfac_4_plan-implementation/references/wave-gate-config.md`. Absent keys are skipped and noted in the PASSED block.
6. **Build** — `build_cmd` from config exits 0; runs in parallel with CodeRabbit as the last phase.
7. **CodeRabbit (opt-in, off by default)** — runs only when `wave-gate-config.json` sets `coderabbit.enabled=true`; set it only on explicit user request. When on, every attempt archives raw and normalized evidence, validates the finding count, ingests it, and then requires zero cumulative open blocking findings in the ledger. When off (key absent, `{}` or `false`) the review is skipped loudly: the gate logs `CodeRabbit: DISABLED (opt-in, ...)`, the PASSED block says the same instead of `attempt N ingested`, and the build still runs. No automatic code review then runs in the wave gate; ACs, regressions, smoke, static checks, build and the PROJ-end Quality Gate remain.

   **Pre-checks (seconds, before any test stage; not with `--ac-only`).** The gate first fails on what the committed HEAD and the ledger already decide: any open ledger finding not listed in the wave's `advisory_severities` (CodeRabbit on or off), and, with CodeRabbit on, a missing `coderabbit` tool, a missing wave base and a review scope above 150 files (generated evidence under `5_progress/` and the findings ledgers is not counted). The ledger check runs again after review ingestion, since the review can add findings.

   **Review range.** The first review of a wave covers `WAVE_BASE..HEAD`. After a completed, ingested review the gate records the reviewed commit in `5_progress/coderabbit-wave-<N>-reviewed.json`; a retry reviews only the fix diff `<last reviewed commit>..HEAD` when that commit is an ancestor of HEAD and the wave base, gate config, `.coderabbit.yaml` and scope rules are unchanged. A failed, timed-out, unauthenticated or half-ingested review is never recorded, and anything doubtful (broken record, rewritten history, changed config, no ledger) means a full review with a `FULL WAVE` line saying why. The 150-file limit stays wave-wide and the verdict stays the cumulative ledger, so earlier findings keep blocking. The gate output and the PASSED block state the range reviewed; do not edit the record by hand. Preflight warns when an existing `.coderabbit.yaml` lacks the path filters `!specs/**/5_progress/**` and `!specs/**/findings.json`: add them.

The wave gate does not run Sonar. The top-level `sonar_cmd` runs once, at the PROJ-end Quality Gate (SKILL.md item 8) after all waves pass — not per wave.

A green wave gate proves the current wave's ACs plus its declared broad
regression suite. It does not claim that every earlier AC command was rerun.

On success the script appends a `### Wave N Gate — PASSED` block with timestamp to `progress.md`. This is the canonical proof that the wave is done — no manual checkbox editing.

**Framework runs (state.json exists):** after every green gate, update the machine state too — `bash scripts/factory state set <X> <theme> .waves '{"current": <N>, "total": <M>, "stories": {…per-US status…}}'` (merge with the existing block). The gate pipes its normalized CodeRabbit findings into the ledger when `scripts/factory findings` is present; Sonar evidence remains in the configured system — never re-enter either by hand.

**If a framework helper is missing:** run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory sync` to restore the managed inventory, resolve any reported conflicts, and commit before running the gate. Standalone runs use the same synchronization before their first wave.

**If jq, coderabbit, or agent-browser are missing:** the script prints a clear error and exits non-zero. Install them, do not work around the gate. (`coderabbit` is only required when `coderabbit.enabled=true`.)

<!-- only:claude -->
**Optional external enforcement (Claude only, not shipped with this repo or its installers):** if you keep a personal global PreToolUse hook at `~/.claude/hooks/wave-gate-enforcer.js`, it can inspect every `Agent` spawn. When `subagent_type` is a `factory-*implementer` type and the prompt mentions Wave N with N > 1, it refuses the spawn unless `### Wave N-1 Gate — PASSED` exists in `5_progress/PROJ-<X>-progress.md`. The script (`factory gate wave`) is the primary and binding gate; without that hook there is no second fail-safe, so the lead must not start wave N+1 before the gate exited 0.
<!-- /only -->
<!-- only:codex,antigravity -->
**Belt-and-braces enforcement:** In @AGENT@, enforce this in the main orchestration loop: before starting any Wave N with N > 1, verify `### Wave N-1 Gate — PASSED` exists in `5_progress/PROJ-<X>-progress.md`. The `factory gate wave` script is the primary gate.
<!-- /only -->

### CodeRabbit findings (when enabled)

CodeRabbit runs only inside `factory gate wave`; never as a separate pre-gate command, and no manual review replaces it when it is off. When enabled and it cannot run (not installed, auth error), the gate exits non-zero: fix the tool, rerun the gate.

The base commit must be either `WAVE_BASE_SHA` or tag `wave-${WAVE}-start-PROJ-${PROJ}`. Missing base = hard fail. No fallback is allowed.

**How to handle findings:**
- Each gate attempt retains `coderabbit-wave-<N>-attempt-<M>.jsonl` and its normalized sibling; never overwrite earlier review evidence. A retry after a completed review covers only the fix diff, but the cumulative ledger still decides: earlier findings stay open and block until fixed, deferred or accepted.
- Any cumulative open ledger severity not listed in the wave's `advisory_severities` blocks, with CodeRabbit on or off (checked at gate start and again after ingestion). Fix immediately — spawn a fix worker before the next wave.
- Listed advisory severities do not block; they stay in the ledger and are revisited at the PROJ-end Quality Gate if still relevant.

## Outer Ralph

After ALL workers of the wave reported and their changes are integrated, run one wave-scoped Outer Ralph pass (never a story-scoped one), and do not run the wave gate before its bounded recovery passes or reaches the blocked path.

**Wave closure checklist, parallel and sequential modes alike:**
1. Collect all story `Smoke Test` blocks and match each route/behavior to gate
   smoke or the current wave's authenticated scenario coverage.
2. If scenarios are missing, dispatch their implementation to the named browser
   owner after DB workers release the shared resource. Reuse an existing story
   worker when appropriate; a separate browser worker is not mandatory.
3. Integrate and commit scenario files, exact command/route mappings and any
   selection-only hook. Do not append unrelated waves to a growing shared suite.
4. Only then run AC-only Ralph below; Phase 0 checks declared selection hooks.
   A successful route load alone does not prove the story's interaction.

The lead starts the pass through the gate's AC-only mode so evidence is written in the canonical cache schema:

```bash
bash scripts/factory gate wave --ac-only <N> <X> <theme>
```

It runs each uncached AC sequentially under the gate's timeout, auth-budget, pacing, and rate-limit controls. Ordinary AC failures are all evidenced before the pass exits non-zero so disjoint repairs can be batched; the pass ends with one `✗ Round failed: AC-1 (log …), AC-3 (log …)` line naming every red AC with its own log, and says `Static checks … NOT evaluated: ACs are red` when configured static checks were skipped for that reason (a skipped check is never a passed check). Infrastructure and exhausted auth budgets still stop immediately. Each evidence record binds the canonical AC ID, task, exact command, test files, positive selected-test count, and committed `HEAD`.

```
run bash scripts/factory gate wave --ac-only <N> <X> <theme>
for normal_fix_round in 1..2:
  cluster failures by disjoint ownership
  dispatch correction workers concurrently where safe
  commit corrections, then rerun the same --ac-only command
if failures remain:
  dispatch one fresh diagnostic worker that makes no edits
  dispatch a different implementer to apply the diagnosis
  commit the correction, then rerun the same --ac-only command
if failures still remain: use the existing blocked-run evidence path
```

**Rules for wave-scoped Ralph:**
- Checks must be **deterministic** — run actual test commands, read actual output. No subjective judgment ("this looks like it works").
- Test-evidence rules (positive control, external state, polling matchers, shared-lock descriptor caveat): `writing-tests.md` § Evidence Rules.
- Failure output is passed **verbatim** to correction and diagnostic workers — not summarized or interpreted.
- **Recovery handover: facts and diffs, never the previous worker's conclusions.** Stage 2 (fresh workers) receives the verbatim output of the newest rerun, the paths of every `ralph-wave-<N>-ac-<I>-attempt-*.log` of its failing ACs, and the SHAs of the stage-1 commits to read (`git show <sha>`); not the stage-1 worker's report or theory. If the new failure log equals the previous one (same failing output apart from timestamps and durations), the lead states it in the handover: "previous fix had no effect". Stage 3 (the diagnostic worker, no edits) receives all attempt logs of every failing AC, the stage-1 and stage-2 diffs, the AC definition (`command`, `test_files`) and the test files, and writes a structured diagnosis to `5_progress/ralph-wave-<N>-diagnosis.md` (root cause, files, change, "AC invalid?"). Stage 4 (the different implementer) receives that file verbatim. The four stages stay exactly four and sequential; this only defines what each one is handed.
- Reuse requires identical committed code and the complete gate-config fingerprint (the config file's content plus the Node version `node -v`: a runtime change reruns every AC, regression and static check). "Identical code" is a content fingerprint of the committed tree without the PROJ's generated artifacts (`5_progress/`, `context/`, `state.json`, the findings ledgers), so a commit that only adds gate evidence, a ledger entry, a state update or compiled context does not invalidate anything. Identical AC commands with matching `test_files` and `auth_consuming` share successful execution across AC IDs, with separate evidence for every ID. Identical failed/empty/timed-out commands also share their result within one AC-only invocation, but failures are retried on the next invocation; infrastructure and auth exhaustion still stop immediately. Every correction commit that changes code invalidates reuse; no impact inference between code versions is supported (the declared `inputs` below are explicit, never inferred). Remove cached Ralph evidence after dependency, runtime, or environment changes.
- Recovery has exactly four stages: normal fix round 1, normal fix round 2 with fresh workers, fresh diagnosis, then a different diagnosis-driven implementer. Do not add retries or silently weaken an AC.
- A static-check failure is a red AC: same four stages, tool output verbatim; the rerun re-proves the ACs on the new `HEAD`. Gate failure, not a ledger finding.
- If diagnosis finds an invalid or contradictory AC, record the evidence and use the existing blocked/escalation path.
- Exit 76 with `blocked_external` is a missing declared prerequisite, not a
  code defect and not a green AC. Keep the test and plan scope; no repair rounds,
  invented approval, PASSED block or next-wave unlock. Use `factory state` for the
  blocked phase/stop reason and render the stop report. Rerun the unchanged gate
  when the prerequisite arrives: readiness is rechecked and its AC is not cached.
  PR, stop and morning renderers include declared prerequisites; final summaries
  must name each unresolved AC, reason, decision author/date and evidence path.
- The normal wave gate reuses matching AC-only passes. Regression reuse requires explicit `reuse_passed: true` and is limited to deterministic, non-auth commands whose state does not depend on anything outside the repository (a suite that provisions its own throwaway database qualifies; a shared or remote one does not). Other regressions and remaining gate phases still run. Any code change or non-evidence uncommitted change prevents same-code reuse.
- **Reuse across waves, by declared inputs.** A regression with `reuse_passed: true` may also declare `inputs` (repo-relative files or directories, no globs). The gate fingerprints those paths plus the root-level lockfiles, `package.json`, `tsconfig*`, test-runner config and `.nvmrc`/`.node-version`, together with the command, selection and Node version, and skips the suite when an earlier wave already passed it for the same fingerprint; the reused log and wave are named in the output and in the PASSED block. The final wave never takes a result over from an earlier wave, an input matching no committed file fails the gate, and any dependency not listed in `inputs` is the plan author's responsibility.
- **Concurrent suites.** Regressions with the same `parallel_group` run side by side (at most `resources.max_parallel_commands`, each in its own host slot with the usual admission limits) and are recorded individually even if one of them fails. Only for independent, non-auth suites that share no mutable state, for example a web suite next to an API suite.
- **Timings and headroom.** The gate times every stage and adds one `Timings:` line (stage durations and the total) to the PASSED block and the console. Each executed AC and regression records `duration_seconds` in `ralph-wave-N.json`; a reused result records `0` with `reused: true`. A command or build that used 80% or more of its timeout prints a `⚠ ... raise the timeout before it flips to a failure` warning: act on it before a slower machine turns it into a failure. `factory timeline` lists the slowest gate commands.
- **Deferral after a red AC (opt-in, default off).** With `ac_only_defer_after_red: true` in the gate config, a `--ac-only` rerun whose previously red AC is red again records the remaining ACs that are not cached for this code as `deferred` (printed `deferred, NOT run`, never run, never passed) and fails the round; cached passes are still reused, other previously red ACs still run, static checks stay unevaluated. Round 1, the full gate, unreadable history and an AC whose id or command changed never defer; a deferred AC never satisfies the cache, is not counted as passed anywhere and can never end a round green. The pass that clears the previously red ACs runs the rest in the same invocation. Contract: `beerfac_4_plan-implementation/references/wave-gate-config.md`.
- **Fail-first order.** From the second round on, the gate processes the ACs that were red in an earlier round first, then ACs without a record, then ACs that were green (each group in plan order) and says so in one `↳ fail-first order:` line. Records are matched on AC id and exact command, so an edited or reordered config cannot take over another AC's history; unreadable history falls back to plan order with a warning. This is an order, never a selection: every AC still runs or is reused exactly as before, so it cannot change a verdict, and on its own it saves no wall time (a round still runs every AC after a code change). It only puts the red ACs at the top of the log. The record indexes and the `ralph-wave-N-ac-<index+1>-attempt-*.log` names keep the plan position, and `rounds[].order` records the order that ran.
- **Round metrics.** Every gate invocation past config validation, clean-tree check, and Ralph lock claim (`--ac-only` or full) opens a round with one wall-clock boundary from invocation start (including early Pre-check, Selection, or Migration-drift failures), exports `FACTORY_GATE_ROUND_ID` so shared-lock waits link to the round, and appends one record to `rounds` in `ralph-wave-N.json` when it ends, also after a failure, an infrastructure stop or an interruption: `round`, `round_id`, `wave_id`, `mode`, `pass_id`, `started_at`/`ended_at`/`duration_seconds`, `head`, `code_fp`, `config_hash`, `outcome` (`passed`, `failed`, `blocked_external`, `infrastructure_failed`, `interrupted`), `exit_code`, `order` (the ACs in the order they were processed), `previously_failed`, `acs` (`total`, `run`, `reused`, `shared_failed`, explicit verdict lists `passed`, `failed`, `deferred`, `blocked_external`, `untested`, and `runs` with each executed AC's status and duration), `static_checks` (`run`, `reused`, `failed`, `skipped_reason`, `duration_seconds`, `runs`), `regressions` (`total`, `run`, `reused`, same-code and cross-wave reuse, `failed`, `runs`), `coderabbit` (mode, files in scope, duration, raw findings), `friction` (auth pacing, rate-limit retries and backoff, timeout-headroom warnings) and `stages` (seconds per gate stage); a value this invocation did not measure is `null`. Each recorded round also emits `gate.round` (with `span_id: round_id`) and one `gate.friction` per friction (linked via `parent_span_id` and `refs.round_id`) to the event log, and the round that ends a loop closes it there (`loop.closed` with outcomes `first_pass | resolved | blocked_external | escalated`, `start_reason`, `end_reason`, `round_ids`): `outer_ralph` over the `--ac-only` rounds (cap 5: the first run plus the four recovery stages) and `wave_gate` over the full rounds; `loop_closures` in `ralph-wave-N.json` keeps a loop from closing twice (`logging.md`). `record_ac` overwrites the per-AC record, so `rounds[].acs.runs` is the only complete duration history across rounds. `factory timeline` reads it: rounds, top-level sequential stage durations vs nested work and non-additive waits per wave, AC counts per round, and exact first-pass yield from `acs.passed` in round 1 (older evidence without `acs.passed` or `rounds` keeps the fallback reading).

Update `progress.md` after the initial pass, each recovery stage, each reuse or invalidation decision, and the final result.
