# Deliver for human review

Proceed only when all repositories have current gate, independent QA and documentation evidence. Check release prerequisites, open findings and rollback risk. Keep reports and request bodies generated from the reviewed records.

- **Local** is the default. Report the exact revision and generated report path for each repository. No remote checks ran. Never imply publication, merge or successful hosted CI.
- **Hosted** requires explicit authorization for the reviewed destination, with `FACTORY_DEV_PUBLISH=github` or `FACTORY_DEV_PUBLISH=gitlab`. Confirm the intended origin and target branch before launch. The supervisor checks the remote target against the reviewed base, publishes the verified revision, reuses the matching draft and requires green CI on that revision. Prepare every repository before marking requests ready.
- **On failure**, keep the drafts and worktrees. Resume with the same project identifier after an interruption. A changed revision or failed check requires renewed evidence and independent review before readiness. Never force-push or reset repair budgets.
- **Checkpoint 2** belongs to the human. Present the request URLs and revisions, outstanding release tasks and deferred debt. Read comments with `factory pr comments <number>` in the corresponding repository and reconcile each with the user. Track accepted repairs, debt and rejected findings with reasons. Revalidate changes. Never merge. Cleanup requires confirmed human merge of the verified revisions.
