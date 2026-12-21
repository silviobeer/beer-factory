---
name: beerfac_supabase-local-dev
description: "Diagnose local Supabase migration drift, grants and row-level security across worktrees."
---

# Supabase local dev

Use only for local Supabase projects. Check the effective `project_id`, ports and running instance first. Worktrees sharing a stack also share migrations, policies and data. A schema change from another branch can break local queries.

## First move: is this drift?

A Supabase-backed action fails with a permission, grant, RLS, or "function does not exist" error that the current branch's own code and `supabase/migrations/*.sql` don't explain:

```bash
supabase migration list --local --output-format json | jq -r \
  '.migrations[] | select(.local == "" and .remote != "") | .remote'
```

Any output = the local DB has migrations this worktree's `supabase/migrations/` doesn't have a file for — almost certainly applied by another worktree of the same repo. Confirm by checking a sibling from `git worktree list` (or its branch, if the worktree was deleted) for a file starting with that timestamp.

**Fix:** `supabase db reset` from THIS worktree — rebuilds the local DB from this worktree's own migration files. This wipes local dev data (test accounts, seeded rows); obtain explicit approval for the reset and confirm other users of the shared stack are ready first. Recheck migrations and the original failing request afterwards.

**Not drift:** a worktree having local migration files not yet applied (`local` set, `remote` empty) is the normal pending-migration case — `supabase migration up` handles it, no action needed here.

If a global `supabase` binary is older than the CLI version the project pins in `package.json`, `--output-format json` may silently fall back to a text table — prefer `npx supabase` (resolves the pinned version) if the JSON above doesn't parse.

## In the factory

Run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory check migrations` from the affected checkout. For `beerfac_4-dev`, include required migration checks in the reviewed verification plan and serialize access to shared services. Report the affected branch, offending versions, evidence and any pending reset.

## Other shared-local-Supabase gotchas

- **RLS looks broken (or looks fine) in a raw psql/SQL-editor session:** both connect as the `postgres` superuser, which bypasses Row Level Security entirely — a query that returns rows there can still be denied for real users, and vice versa. Only a request that actually goes through the API (PostgREST) assumes the `authenticated` role a JWT's claims grant it. Reproduce RLS-sensitive failures through the actual Supabase client/API path, or simulate the role explicitly (`set role authenticated; set request.jwt.claims = '...';`) — never trust a superuser session's result.
- **`config.toml` says one thing, the running stack does another:** `supabase start`/`db reset` only re-applies config on that call. After editing `config.toml` or grants, read the setting back from the running project (`supabase status`, a direct query, or the Studio UI) — never assume the file is what's live.
- Verify unique project IDs and ports across repositories before assuming isolation.
