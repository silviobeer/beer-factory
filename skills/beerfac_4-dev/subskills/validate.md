# Validate integrated work (P6)

Enter with verified integrated commits, the reviewed plan and current receipts for every affected repository. Missing evidence blocks documentation and delivery.

For an integration assignment, focus only on cross-repository contracts and the critical risks identified in the plan or diff. Check real boundary tests, rollback and failure handling. Leave full acceptance review to the independent QA session.

1. From each worktree run `factory check risk <X> <theme> --base <recorded SHA>` against the canonical projects folder. Apply the highest required profile. Treat ambiguity as full coverage. Read [QA checks](../references/qa.md) for the applicable security, browser, regression, quality, migration and standards checks. A fast profile still requires every AC and mandatory check.
2. Give a fresh independent finder the PRDs, architecture, UI contracts, base-to-head changes, test output and exact repository revisions. Use the [review procedure](../references/review-evidence.md). Require read-only inspection and a verified result for each claim. No writer may approve their own changes.
3. Confirm or dispute findings against the actual revision. Use `factory findings` for the QA ledger. A confirmed Critical or High defect goes to a bounded repair worker with a reproducer, affected story, allowed files and regression test. A failed or unavailable reviewer leaves the run blocked.
4. Repeat integration checks and independent review after every repair. Invalidate stale receipts, including any based on a changed head, command, test selection, configuration or required environment. Stop on an unresolved blocker, exhausted budget, missing required service or unexpected edit.
5. Report independent reviewer identity and session, exact commits, evidence per criterion, risk decisions, verified findings and residual limitations. Only reviewed passing work may proceed to documentation. Do not publish or merge.
