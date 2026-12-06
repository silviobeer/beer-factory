# Work packages, model routing, report

## Package format (`packages.md`)

One section per package, ordered by execution order.

```
## WP-03: Rebalance API test sharding and drop per-file isolation
- Lever: structure | remove | merge | refactor | add
- Area: apps/api test config
- Findings: S-02, S-05
- Change: <what exactly will change, concrete enough to review>
- Expected time saved: ~45 s per run (baseline file durations in baseline.md)
- Protection effect: none | risk (<what could be lost>) | gain
- Protected items touched: none | <list> (these wait for the user)
- Verification: <command(s) the worker runs>, plus the stress runs in phase 5
- Model tier: light | standard | strong, because <one line>
- Depends on: WP-01
```

Prefer packages small enough to review in a few minutes. Split one that mixes levers
(for example "delete tests" and "change parallelism") so a revert stays surgical.

## Model tier rules

Assign the lowest tier that can do the package reliably; a wrong cheap choice costs a
redo, a wrong expensive choice costs tokens, so lean up only when the package needs
judgement.

| Tier | Typical packages |
| --- | --- |
| light | mechanical edits with a clear verification: delete named files already proven dead, rename, move, config value changes with a before/after measurement |
| standard | merge near-duplicate tests into table-driven ones, extract helpers, split big files, restructure setup, write tests for simple pure logic |
| strong | diagnose and fix flakes, change shared fixtures or DB/test infrastructure, write tests for subtle business rules, permission or calculation logic, anything where "does this still protect the same thing" needs judgement |

<!-- only:claude -->
Pass the tier as the subagent's `model`: light `haiku`, standard `sonnet`, strong
`opus` (or the strongest model the session offers).
<!-- /only -->
<!-- only:codex -->
Spawn the worker on the matching model the session offers: light the smallest/fastest
model, standard the default model, strong the strongest model with high reasoning
effort.
<!-- /only -->
<!-- only:antigravity -->
Start the worker subagent on the matching model: light `flash`, standard `inherit`,
strong `pro` (or the strongest model the session offers).
<!-- /only -->

Reviewer for delete/merge packages: a different model from the worker; at least standard,
strong when the deleted tests touched business rules. Prefer the opposite provider
<!-- only:claude,codex -->
(Claude ↔ Codex) for diversity of judgement, and state in the package which one.
<!-- /only -->
<!-- only:antigravity -->
(a Claude ↔ a Gemini model, where the session offers both) for diversity of
judgement, and state in the package which one.
<!-- /only -->

## Worker brief template

```
You are changing tests only, in the worktree <path> on branch <branch>.
Package: <package text>
Verify with: <commands>. Run them before you finish; a red result means fix or revert,
never commit it.
Rules: no product-code changes (a failing test caused by a product bug becomes
fixme/skip with the reason, and you report it); never weaken or delete an assertion to
get green; one commit with a message that says what changed and why.
Return: files changed, diff stat, verification output (tail), time before/after if the
package is about speed, anything you were unsure about.
```

## Report template (`report.md`)

```
# Test debt report <date>
## Result
| Suite | Time before | Time after | Tests before | Tests after | Coverage before | after |
## Packages
WP-xx <title>: done | reverted | skipped; commit <sha>; effect; reviewer verdict
## Protected items waiting for you
<item, why it is protected, the question to answer>
## Product bugs found (marked fixme)
## Decisions I made without asking
## Not done and why
```

Numbers in the report must come from runs you did, not from the workers' claims.
