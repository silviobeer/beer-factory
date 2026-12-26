# Beer Factory design

Beer Factory turns a problem into reviewed requirements, architecture and independently verified changes. A project number identifies the work across repositories. The product owner chooses scope and approves reviewed inputs before planning. A human owns the final merge.

## Boundaries

- Discovery can end at a reviewed PRD or a dated expert handoff. Preserve original packages and reconcile answers in source artifacts.
- Technical changes begin with observable behavior and invariants. A product decision goes back to discovery.
- Architecture hands off to one new session. The development supervisor chooses its next action from the exact project record. Independent sessions review inputs, the plan and acceptance evidence. Add dedicated integration or documentation review for material risk.
- Repository commands supply evidence for each story. Worktrees isolate repositories. Approved scope, ownership, clean revisions and current verification must agree before delivery.
- Local delivery records what was verified locally. Hosted delivery additionally needs explicit authorization, current revisions and successful checks. Neither path merges automatically.

See [the pipeline](docs/skill-pipeline.md), [development and recovery](docs/implementing-skill.md), [script contracts](docs/how-it-works.md) and [installation](docs/installation.md).

### Event Log (`logs/events.jsonl`)
One append-only telemetry stream per PROJ, written only through `factory log`
(owner-checked `.events.lock`, contract:
[events.schema.json](runner/schemas/events.schema.json)). The scripts log what
they do with stable correlation IDs (`FACTORY_RUN_ID`, `compile_id`,
`round_id`) — phase and step changes, checks, compiled context load, gate
rounds (with explicit AC verdict lists) and round-linked friction, quality
runs, reviews, finding changes and the closing of the wave gate's two loops
(`outer_ralph`, `wave_gate`; outcomes `first_pass | resolved | blocked_external
| escalated`, with `start_reason`, `end_reason`, `round_ids`); the lead adds
only what no script sees: worker start/end (with `--attempt`, `--provider`,
optional `--session-id`) and the Outer Ralph recovery stages. Runner lanes
record `session_id` and the usage their provider reports (`.lanes[]`,
`lane.completed`). `factory log collect-usage` is a manual diagnostic that
reads the workers' real token usage from the Claude subagent transcripts and
Codex rollouts (Antigravity exports none), binding via `session_id` /
`attempt_id` first and falling back to verified brief-read heuristics; nothing
calls it automatically, and `factory timeline` keeps runner-lane and
worker-transcript usage as separate scopes rather than summing them. The log is
telemetry, never gate evidence: code fingerprints and clean-worktree checks
exclude `logs/`, and a failed write only warns. One log per PROJ in every
layout: in a single-repo layout the PROJ worktree writes the control checkout's
copy (`factory log path`), committed on main, never on the PROJ branch; the
worktree cleanup absorbs a worktree-local copy first (`factory log absorb`).

---

### Trap test and rule placement

> Would the model do it wrong without this sentence? If the wrong path is the
> model’s default, or the damage is expensive or invisible to QA, the Don’t belongs
> to the implementer, with the alternative and the reason. Otherwise it belongs to QA.

`docs/GUIDELINES.md` holds target-state rules grouped by topic and one `## Traps`
section (≤10 top-level Markdown list entries, each `Don’t X → instead Y — why it
happens here`; ≤120 lines for the whole file). Generic implementer Don’ts live only
in the pipeline role manifests; project-specific Traps live only in GUIDELINES.
Nothing appears in both. Use decision criteria rather than catalogs of artifacts.

`docs/review-checklist.md` (≤80 lines) holds `## Antipatterns` with project-specific
detection signals and severities, plus `## Known Debt`: do not re-flag, do not spread.
The generic antipattern catalog stays in QA §6.4. A thin checklist with both headers
is required to seal. At a cap, curate instead of appending or deleting load-bearing truth.
