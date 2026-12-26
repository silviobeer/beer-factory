# Timeline — PROJ-902 legacy

Status P7:running · wall 1d 7h 0m = running 13h 0m + blocked 30m + idle 17h 30m
_Idle = waiting between steps (human or handoff); blocked = parked by a stop. Open phases run to the report time._

| Phase | Started | Wall | Running | Blocked | Idle | Review rounds (findings added) | Commits | Lanes (time, failed, tokens) | Stops |
|---|---|---|---|---|---|---|---|---|---|
| CP1 | 2026-10-04 08:00 | 1h 10m | 1h 0m | 0m | 10m | plan r1: +3, plan r2: +0 | n/a | — | 0 |
| P0 | 2026-10-04 09:10 | 50m | 30m | 0m | 20m | — | n/a | — | 0 |
| P5 | 2026-10-04 10:00 | 5h 0m | 3h 30m | 30m | 1h 0m | — | n/a | 1 (2h 0m, 0 failed, 50,210) | 1 |
| P6 | 2026-10-04 15:00 | 18h 0m | 2h 0m | 0m | 16h 0m | — | n/a | 1 (40m, 0 failed, n/a) | 0 |
| P7 (open) | 2026-10-05 09:00 | 6h 0m | 6h 0m | 0m | 0m | — | n/a | — | 0 |
| P8 | — | — | — | — | — | — | — | — | — |

_Tokens: 1 of 2 lanes reported usage (codex prints it; claude -p text output does not) — totals cover those lanes only._

## Counter-metrics

- QA findings: 2 (0.67 per story, 3 stories)
- Findings by source: review 1 (0 open, 1 fixed, 0 deferred, 0 false-positive; 1 fix attempts); qa 2 (0 open, 1 fixed, 1 deferred, 0 false-positive; 1 fix attempts)
- Finding lifecycle: 2 fixed, median time to fix 1h 0m (over 2), 0 reopened after a fix
- Commits since base: n/a (no base_sha / git range)
- Rework commits after CP1 approval: n/a (needs CP1:approved in history and a git range)
- First-pass yield: 3/4 ACs passed in round 1 (waves with round evidence) or on attempt 1 (older evidence) (75%)
  - wave 1: 1/2 passed in round 1
  - wave 2: 2/2 first pass
- Outer Ralph rounds: 3 gate rounds (2 ac-only, 1 full), 22m00s in total
  - wave 1: 2 ac-only rounds (5m00s, 2m00s) + full 15m00s; ACs run/reused/failed 2/0/1 → 1/1/0
- Slowest gate commands: unit suite (wave 1) 3m30s, PROJ-902-PRD-1-US-1-AC-2 (wave 1) 1m15s, PROJ-902-PRD-1-US-1-AC-1 (wave 1) 40s
- CI (P8): 2 polls, 1 red, first poll to green 20m
- Human attention: 1 stops, 1 resumes, n/a CP1 decisions, 0 manually requested review rounds
- Review rounds on a degraded (same-provider) fallback: 0

## Stops

| Phase | At | Parked for | Reason |
|---|---|---|---|
| P5 | 2026-10-04 11:00 | 30m | flaky e2e environment |
