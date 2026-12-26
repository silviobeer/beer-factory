# Event log: what the lead records

Every PROJ has one append-only telemetry stream,
`<projects>/PROJ-<X>-<theme>/logs/events.jsonl`. Its only writer is `factory log`:
never append, edit or `jq`-rewrite the file. It is telemetry, never
gate evidence: every code fingerprint and clean-worktree check excludes `logs/`.
Contract of one line: `runner/schemas/events.schema.json`.

**One log per PROJ, in every layout.** `bash scripts/factory log path <X> <theme>`
prints the file every write and read uses. Multi-repo: the projects checkout's
file, the same from every code checkout; commit it there with the other PROJ
artifacts (`git -C <projects> add PROJ-<X>-<theme>/logs`). Single-repo: inside the
PROJ worktree (`.worktree.path` in the `state.json` of the PROJ that owns it) the
log of every PROJ is the control checkout's file (`.worktree.control_path`), so the
events before P0, during P0 to P8 and after the P8 seal stay in one file that
outlives the worktree.
It is never on the PROJ branch: commit it in the control checkout with the
next artifact commit on main. `factory worktree cleanup` first absorbs any
worktree-local copy (`bash scripts/factory log absorb <X> <theme> --from <file>`:
the events the log lacks, scrubbed and validated as on emit, idempotent) and retains the worktree
when that fails or when the worktree holds another PROJ's log.

Writing never blocks: a bad call (a `data` payload its type's schema rejects
included) or a failed write warns on stderr, records nothing and exits 0.
`FACTORY_LOG_STRICT=1` makes it fail (exit 1, usage errors 64; tests set it),
`FACTORY_LOG=off` makes every write a no-op, `FACTORY_RUN_ID` tags the events
(`runner/run-phase.sh` exports it to all child lanes and scripts).
Phase, step and (in P5) wave are filled from `state.json` when not given.
Concurrent writes serialize through an owner-checked lock (`logs/.events.lock`,
same mechanism as `factory findings`'s `.findings.lock`: a live writer's lock
is never stolen; atomic takeover runs only on a dead local PID or a 2-minute
orphan fallback when liveness cannot be checked).

## Emitted by the scripts — do not duplicate

| Script | Events |
|---|---|
| `factory state transition` | `phase.changed`, `step.changed` |
| `factory check concept\|prds\|architecture\|plan\|preflight\|caps`, `factory check migrations <X> <theme>` | `check.completed` |
| `factory render context compile` | `context.compiled` per wave (with `compile_id` as `span_id` and `wave_id`), snapshot `5_progress/context-load.json` |
| `factory gate wave` (also `--ac-only`) | `gate.round` (with `round_id` as `span_id`, `wave_id`, and explicit AC verdict lists `passed`, `failed`, `blocked_external`, `untested`, measured over one wall-clock boundary from invocation start including early Pre-check/Selection/Migration-drift failures) and `gate.friction` per round (linked via `parent_span_id` and `refs.round_id`); closes the `outer_ralph` and `wave_gate` loops (`loop.closed` with outcomes `first_pass \| resolved \| blocked_external \| escalated`, `start_reason`, `end_reason`, `round_ids` — the only loops logged) |
| `factory worktree with-shared-lock` | `gate.friction` (`lock_wait`) when `FACTORY_PROJ` and `FACTORY_THEME` are set (the gate sets them and exports `FACTORY_GATE_ROUND_ID`, linking `lock_wait` via `parent_span_id` and `refs.round_id`; `WAVE` adds the wave; threshold `FACTORY_LOG_LOCK_WAIT_MS`, default 1000) |
| `factory quality` | `quality.run` per action (records carry `started_at`, `ended_at`, `duration_seconds`, `reused`, `attempt`); `seal` logs nothing |
| `factory findings` | `finding.lifecycle` per changed finding |
| `factory review` | `review.completed` per call |
| `factory check ci <pr> … --proj <X> --theme <theme>` | `check.completed` per CI run and per poll |
| `runner/run-phase.sh` | exports `FACTORY_RUN_ID` and emits `lane.completed` per lane (with `session_id` when reported) |

## The lead's calls

All take `[--wave N] [--duration-ms MS] [--span ID] [--parent ID] [--run-id ID] [--refs JSON] [--actor JSON] [--echo]`.

**Workers** (every story, fix, diagnosis and review worker). `--id` is the
worker file's name without `.md` (story) or the finding id (fix), the same id
its report starts with (`Brief: <ID>`), so lifecycle and usage events join.

```bash
bash scripts/factory log worker <X> <theme> start --wave N --id <ID> --role <role> \
  --tier standard|strong --provider claude|codex|gemini --model <model> --mode parallel|sequential \
  [--kind story|fix|diagnosis|review] [--attempt <id>] [--session-id <id>]
bash scripts/factory log worker <X> <theme> end --wave N --id <ID> --role <role> --outcome ok|failed|escalated \
  [--attempt <id>] [--session-id <id>] [--files-owned N --files-touched N]
bash scripts/factory log worker <X> <theme> replaced --wave N --id <ID> --role <role> \
  [--attempt <id>] [--session-id <id>] --reason "<why>"
bash scripts/factory log worker <X> <theme> local-fallback --wave N --id <ID> --role <role> --reason "<why>"
```

`--tier`: `standard` for the plan's default tier, `strong` where the
`Complexity` column asks for the strongest. `--provider` (`claude|codex|gemini`,
where `gemini` is Antigravity) records provider coverage even without a
transcript. `--kind` defaults from the id (`F-…` fix, `…-US-…` story). On
`start`, omitting `--attempt` auto-generates an `attempt_id`
(`att_<ms>_<8hex>`) and sets both `span_id` and `refs.attempt_id` (pass
`--echo` or generate one yourself to reuse the same `--attempt <id>` on `end`
or `replaced`, and include `Attempt: <id>` in the worker prompt/report for
exact transcript binding; pass `--session-id <id>` whenever the host exposes
the worker's session/transcript ID). `local-fallback` is the required report of
a lead edit (SKILL.md item 4).

**Outer Ralph stages.** One call per recovery stage after its rerun; the gate
itself closes the loop.

```bash
bash scripts/factory log recovery <X> <theme> --wave N --stage 1|2|3|4 --trigger <slug> --failed AC-1,AC-3 \
  [--same-failure] [--root-cause <slug>] [--resolved true|false] [--commits <sha,sha>]
```

`--trigger`: `ac_red`, `static_check`, `regression`, `build` or `smoke`.
`--same-failure`: the rerun failed with the previous output ("previous fix had
no effect"). `--root-cause` (stage 3/4, from the diagnosis): preferably
`concept|prd|architecture|plan|implementation|tooling_env`.

No other loop is logged as a `loop.closed`: Inner Ralph stays in the worker's
report, cross-review rounds in `.cross_review` and the stage's findings ledger,
the Quality Gate in its `5_progress/quality-*.json` records, the P6 fix loop in
the QA findings ledger, the P8 CI fix loop in `check.completed` per poll.

**Findings attribution** (optional, on `factory findings add` and `set-status`):
`--story <ID> --author-role <role> --author-model <model>
--axis spec|standards|security|performance|test_quality
--root-cause concept|prd|architecture|plan|implementation|tooling_env`.
On `add` it fills every record that lacks the field; on `set-status` it sets
it once the fix shows the cause. Raw records may carry `story_id`,
`author_role`, `author_model`, `review_axis`, `root_cause_phase` themselves.

**Usage and queries.** `bash scripts/factory log collect-usage <X> <theme> [--wave N]`
is a manual diagnostic: no gate, runner or phase calls it. Run it when you want
the workers' real usage; it records `worker.usage` (real turn-1, post-brief and
peak context, totals, `attempt_id`, `session_id`) per worker transcript, once
per transcript; nothing found is a clean no-op. Transcript binding runs in
order: `session-id` (matching `worker.lifecycle` `session_id`/`transcript_id`) →
`attempt-id` (`Attempt: <id>` matching `worker.lifecycle` `attempt_id`) →
verified heuristic fallback (`worker-file` → `role-file` → `brief`, rejecting
brief-file reads whose tool call errored); heuristic attribution only accepts
IDs of this PROJ (`PROJ-<X>-…`, `F-PROJ-<X>-…`), and a worker whose transcript
matches none of these is missed. `collectUsage` also returns per-provider
counts (`by_provider`).
`bash scripts/factory log query <X> <theme> [--type loop.*,recovery.stage] [--wave N] [--phase P] [--json]` reads the log.
`bash scripts/factory timeline <X> <theme>` renders it (initial load and token
usage with per-provider `matched`/`partial`/`missing` coverage, duplicated
Claude preamble tokens when present, separate-scope reconciliation of runner
lanes vs worker transcripts without summing them, explicit story first-pass
verdicts from script evidence, `outer_ralph`/`wave_gate` loops with
`end_reason`, gate breakdown separating top-level sequential stages from nested
work and non-additive waits, attribution case by case; terminal phases close
for `done`, `P8:done`, and `lifecycle: shipped|dropped`; evidence-file
fallbacks are labelled);
`factory timeline --all [--last N] [--format md|json]` lists one row per PROJ.

<!-- only:claude -->
**Claude:** worker usage comes from the subagent transcripts under
`~/.claude/projects/<encoded worktree>/` (`$CLAUDE_CONFIG_DIR/projects` when
set), cost included. Pass `--provider claude` and `--model` as given on the
spawn (`sonnet`, `opus`).
<!-- /only -->
<!-- only:codex -->
**Codex:** worker usage comes from the session rollouts under
`$CODEX_HOME/sessions` whose working directory is the worktree; rollouts
report no cost (`null`). Pass `--provider codex` and `--model` as the model the
worker runs.
<!-- /only -->
<!-- only:antigravity -->
**Antigravity:** subagents export no usage, so `collect-usage` finds nothing
for them and their token and cost fields stay `null` (never estimated).
Pass `--provider gemini` and `--model` as the model the worker runs
(`inherit` → the session model).
<!-- /only -->
