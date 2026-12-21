# Prepare the reviewed repositories (P0)

Start only after checkpoint approval, plan validation and independent plan review. The supervisor uses `dev-worktree.mjs` for each reviewed repository. Confirm the control checkout, approved base ref, resolved commit, branch and worktree path. Use a sibling checkout on `proj/PROJ-<X>-<theme>`. Keep project records and telemetry in the original projects folder even when the repository contains a copy.

1. Verify each repository root and base. Never move or clean the user's working copy. Stop for mismatched ownership, missing refs, inaccessible repositories or a path/branch already in use.
2. Resume with the same project ID and plan. The Git common directory stores independent ownership receipts. Reuse each successfully registered worktree at its recorded base. If interruption left a tree without a receipt, stop and report its branch and path for inspection. Never adopt it automatically.
3. In each managed worktree check the repository's toolchain, lockfile, required services, environment and commands. Use repository setup instructions. Never copy credentials. Missing mandatory checks block the run. Report the missing input and affected repository. Start no story until all repositories are ready.

Keep the worktrees on failure and through review. After a human merge, require the verified head in the updated target history. Retain trees with unmatched history, local files or unabsorbed logs. Never force removal or delete a branch.

For projects using the context compiler, synchronize reviewed helpers first. Stop on conflicts or role drift. In the target checkout run these in order.

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory sync
bash scripts/factory render context check <X> <theme>
bash scripts/factory render context compile <X> <theme>
```
