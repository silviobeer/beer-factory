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
`FACTORY_LOG=off` makes every write a no-op, `FACTORY_RUN_ID` tags the events.
Phase, step and (in P5) wave are filled from `state.json` when not given.

## Emitted by the scripts — do not duplicate

| Script | Events |
|---|---|
| `factory state transition` | `phase.changed`, `step.changed`; P6 done/blocked closes the `p6_qa_fix` loop |
| `factory check concept\|prds\|architecture\|plan\|preflight\|caps`, `factory check migrations <X> <theme>` | `check.completed` |
| `factory render context compile` | `context.compiled` per wave, snapshot `5_progress/context-load.json` |
| `factory gate wave` (also `--ac-only`) | `gate.round` and `gate.friction` per round; closes the `outer_ralph` and `wave_gate` loops; then `collect-usage` for the wave |
| `factory worktree with-shared-lock` | `gate.friction` (`lock_wait`) when `FACTORY_PROJ` and `FACTORY_THEME` are set (the gate sets them; `WAVE` adds the wave; threshold `FACTORY_LOG_LOCK_WAIT_MS`, default 1000) |
| `factory quality` | `quality.run` per action (records carry `started_at`, `ended_at`, `duration_seconds`, `reused`, `attempt`); `seal` closes the `quality_mutation`, `quality_sonar`, `quality_review_build_lint` loops |
| `factory findings` | `finding.lifecycle` per changed finding |
| `factory review` | `review.completed`, `loop.iteration`; closes `cross_review` (qa mode: `p6_qa_fix` iterations) |
| `factory check ci <pr> … --proj <X> --theme <theme>` | `check.completed` per CI run, the `p8_ci` loop |
| `runner/run-phase.sh` | `lane.completed` per lane; `collect-usage` after P5 and P6 |

## The lead's calls

All take `[--wave N] [--duration-ms MS] [--refs JSON] [--actor JSON] [--echo]`.

**Workers** (every story, fix, diagnosis and review worker). `--id` is the
worker file's name without `.md` (story) or the finding id (fix), the same id
its report starts with (`Brief: <ID>`), so lifecycle and usage events join.

```bash
bash scripts/factory log worker <X> <theme> start --wave N --id <ID> --role <role> \
  --tier standard|strong --model <model> --mode parallel|sequential [--kind story|fix|diagnosis|review]
bash scripts/factory log worker <X> <theme> end --wave N --id <ID> --role <role> --outcome ok|failed|escalated \
  [--files-owned N --files-touched N] [--inner-found N --inner-fixed N --inner-unresolved N]
bash scripts/factory log worker <X> <theme> replaced --wave N --id <ID> --role <role> --reason "<why>"
bash scripts/factory log worker <X> <theme> local-fallback --wave N --id <ID> --role <role> --reason "<why>"
```

`--tier`: `standard` for the plan's default tier, `strong` where the
`Complexity` column asks for the strongest. `--kind` defaults from the id
(`F-…` fix, `…-US-…` story). `local-fallback` is the required report of a
lead edit (SKILL.md item 4).

**Inner Ralph** is closed by `worker end` itself: pass the worker's self-review
counts (`--inner-found/--inner-fixed/--inner-unresolved`) and `factory log` also writes
the worker's `loop.closed` (`inner_ralph`, cap 1): `first_pass` (found 0),
`resolved` (unresolved 0), else `carried_forward` (the rest goes to Outer Ralph).
Never close `inner_ralph` by hand.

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

**Other loops** a script cannot see: `loop close` with `--kind`, `--cap`,
`--iterations`, `--outcome first_pass|resolved|resolved_with_deferred|carried_forward|blocked_external|escalated`
and optionally `--convergence 5,3,1,0` (blocking items per round),
`--entered-blocking/--entered-advisory`, `--fixed`, `--false-positive`,
`--deferred`, `--carried-forward`, `--blocked-external`, `--escalated`,
`--reopened`, `--leftover-json '[{"bucket":"deferred","id":"…"}]'`;
`loop iteration --kind K --iteration N [--blocking N] [--advisory N]` per round.

**Quality Gate review.** Bind the report with its counts per axis and severity
(only the ones given; never gate evidence):
`bash scripts/factory quality <X> <theme> review <report> --spec-p0 N … --spec-p3 N --standards-p0 N … --standards-p3 N`.

**Findings attribution** (optional, on `factory findings add` and `set-status`):
`--story <ID> --author-role <role> --author-model <model>
--axis spec|standards|security|performance|test_quality
--root-cause concept|prd|architecture|plan|implementation|tooling_env`.
On `add` it fills every record that lacks the field; on `set-status` it sets
it once the fix shows the cause. Raw records may carry `story_id`,
`author_role`, `author_model`, `review_axis`, `root_cause_phase` themselves.

**Usage and queries.** `bash scripts/factory log collect-usage <X> <theme> [--wave N]`
records `worker.usage` (real turn-1, post-brief and peak context, totals) per
worker transcript, once per transcript; nothing found is a clean no-op. The
gate and the runner call it; without the runner call it once more before
`P5 done` (Quality Gate fix workers) and before `P6 done` (P6 fixers).
`bash scripts/factory log query <X> <theme> [--type loop.*,recovery.stage] [--wave N] [--phase P] [--json]` reads the log.
`bash scripts/factory timeline <X> <theme>` renders it (initial load, loops, gate breakdown, attribution);
`factory timeline --all --last N --format md|json|csv` compares PROJs in the factory scorecard.

<!-- only:claude -->
**Claude:** worker usage comes from the subagent transcripts under
`~/.claude/projects/<encoded worktree>/` (`$CLAUDE_CONFIG_DIR/projects` when
set), cost included. Pass `--model` as given on the spawn (`sonnet`, `opus`).
<!-- /only -->
<!-- only:codex -->
**Codex:** worker usage comes from the session rollouts under
`$CODEX_HOME/sessions` whose working directory is the worktree; rollouts
report no cost (`null`). Pass `--model` as the model the worker runs.
<!-- /only -->
<!-- only:antigravity -->
**Antigravity:** subagents export no usage, so `collect-usage` finds nothing
for them and their token and cost fields stay `null` (never estimated).
Pass `--model` as the model the worker runs (`inherit` → the session model).
<!-- /only -->
