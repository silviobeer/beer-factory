---
name: beerfac_supabase-local-dev
description: "Diagnose local Supabase migration drift, grants and row-level security across worktrees."
---

# Diagnose a local Supabase failure

Use this when a local request fails with an unexpected permission error, missing function or incorrect row visibility. Identify the affected stack and cause, then report the evidence and next safe action. Keep diagnosis local. Stop if the target could be a hosted database.

## 1. Confirm the target

From the affected checkout, record the branch, failing operation, expected behavior and application role. Compare `supabase/config.toml`’s `project_id` and ports with `supabase status` and the application’s actual endpoint. Redact keys, tokens and connection strings.

Use `git worktree list` to identify other users of the stack. Check other repositories for overlapping IDs and ports. Worktrees on the same instance share schema, grants, policies and data.

## 2. Compare migration history

Run the factory check and inspect its messages as well as its exit code.

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check migrations
```

| Result | Next action |
|---|---|
| Drift reported, exit 1 | Match each reported version against sibling migration filenames or branch history. Confirm which change explains the failure before proposing a reset. |
| Skip message or missing `supabase/migrations/`, exit 0 | Mark the check unverified. Confirm the checkout, CLI availability, JSON support and running stack. Retry before claiming a match. |
| Completed without drift | Check pending files, effective privileges and running settings below. Matching version numbers alone cannot establish identical schemas. |

For the underlying comparison, run `supabase migration list --local --output-format json`. If the global CLI returns a text table, use the project’s installed pinned CLI via `npx supabase`. In `.migrations[]`, `remote` means applied to the **local instance** in this command. A version only in `remote` indicates drift. A version only in `local` is pending and may require an approved local migration, never a reset on that evidence alone.

## 3. Verify permissions and configuration

- **Grants and row-level security (RLS).** Reproduce through the same client or API with a local test identity. Check the active role, object privileges and applicable policies separately. A privileged SQL session may bypass RLS. If simulating claims in SQL, use a transaction with a transaction-local role and claims, then roll back.
- **Configuration.** Compare the running setting with the file using status, a read-only query or local Studio. After any approved configuration or grant change, read back the effective value.

## 4. Coordinate recovery and verify

For `beerfac_4-dev`, include required checks in the reviewed verification plan. Serialize shared database changes with `bash @SKILLS_HOME@/beerfac_factory/scripts/factory worktree with-shared-lock -- <command>`. On lock timeout (73), the command did not run. Coordinate across repositories separately. A lock prevents concurrent changes but cannot undo earlier drift.

For confirmed drift, consider rebuilding from the intended worktree with `supabase db reset --local`. **This wipes local data, including test accounts.** Obtain explicit approval for the reset and confirm everyone sharing the stack is ready first. Otherwise stop and report the pending decision.

After recovery, rerun the migration check and the original request with the same role. Report the branch, stack, versions, supporting evidence, actions taken, verification results and any unresolved blocker.
