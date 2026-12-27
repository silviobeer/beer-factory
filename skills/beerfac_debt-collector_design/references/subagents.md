# Dividing a design review

The lead owns scope, ranking, approvals, report writes, verification and commits. Use the available subagent mechanism. Respect concurrency limits and batch independent tasks when necessary. Do not delegate a second time from a child.

## Choose the smallest useful team

For a single component with one usage path, inspect locally. For several families or independent questions, keep one workstream with the lead and launch read-only scouts in parallel for the others. Select only roles with distinct evidence to collect.

| Role | Assign when | Return |
|---|---|---|
| Composition | Repeated inline UI, wrappers, duplicated families or variant flags obscure ownership | Independent source locations, existing alternatives, shared responsibility, proposed component API and exceptions |
| Styling | Multiple themes, tokens or consumer overrides affect shared styles | Token and selector paths, affected callers and propagation risks |
| Readability | Dense content, typography or contrast needs measurement | Foreground/background pairs, text enlargement and reflow observations, clipped content and affected tasks |
| Interaction | Stateful controls or keyboard paths need independent checks | Reproduction steps, roles, focus transitions, event behavior and missing state coverage |

For example, when reviewing a shared data table, the lead can trace its column API while a readability scout checks long localized cells and an interaction scout checks sorting and keyboard focus. Give browser workers separate contexts and fixtures. Serialize checks that would interfere with each other.

## Brief and reconcile

- Give each child the repository, revision, scope, assigned question, exclusions, protected behavior, relevant checks and redaction rules. Scouts and reviewers may inspect only. Never grant them report writes or code edits.
- Request concise results with component, consumer, path and line, observation, evidence type, impact, counterexample, smallest remedy and unchecked cases. For rendered evidence include reproduction conditions. Return a negative result when evidence is insufficient.
- Wait for assigned results before ranking. Verify claims against the same revision, compare repeated patterns across scout scopes, combine duplicates by cause and reproduce disagreements. Record coverage, dissent and missing checks in the report. Retry a failed scout or complete the pass locally and disclose the gap.
- After rendering, give a fresh reviewer the report sources, HTML and repository. Ask them to challenge the highest-ranked remedy against real callers, test each new component proposal against existing alternatives and caller differences, check evidence links and flag omissions. Resolve objections and recheck affected sections before delivery.

## Approved implementation

Delegate only explicitly approved packages. Give each worker an exclusive file list in the isolated worktree, the baseline and verification commands. Parallelize only disjoint packages with independent fixtures and checks. Keep shared files or coupled changes sequential. Workers return changed paths, check results and blockers. They must stop at scope conflicts and leave staging and commits to the lead.

A fresh read-only reviewer must compare the actual diff and parity evidence with the approved scope. Require a verdict per package, concrete blockers and any unverified cases. Recheck repairs before committing. A worker cannot review its own changes. Local self-review cannot replace this gate.
