# Data migration lens

**Scope:** every change to existing data: schema changes on live tables, backfills,
moving data between stores or services, format changes of stored values, and the order
of code and data changes during release.

**Read first:** the system docs on database topology and tenancy (shared database,
per-tenant databases, or single-tenant), each touched repository's migration tool and
conventions, and the current schema of affected tables.

**Answer every question that the PROJ touches:**
- **What changes.** Which tables, columns, files, or messages change shape or meaning,
  and how much data do they hold (total and per tenant where multi-tenant)?
- **Execution scope.** How does the migration run across all affected databases or
  tenants, how long does it take on the largest dataset, and what happens on failure?
- **Expand and contract.** Can old and new code run against the migrated data together?
  If not, which steps (add, backfill, switch reads, remove) make it safe?
- **Locks and downtime.** Which statements lock large tables, and how are locks avoided
  or scheduled?
- **Verification.** How are backfill completeness and accuracy verified (row counts,
  checksums, validation queries)?
- **Rollback.** Which steps can be undone, which are irreversible, and what must be
  retained to enable rollback?
- **Retention and deletion.** What retention, deletion, and anonymization rules do the
  system docs and PRDs require? Dropping or irreversibly transforming data needs an
  explicit product decision.

**Red flags:** a destructive change in the same release as code that stops using the
data; an unbounded backfill in a request path or deploy step; a migration crossing
tenant boundaries; no verification step.

**Preferred answers:** expand and contract across releases; backfills as resumable,
batched jobs (scoped per tenant where multi-tenant); verification queries named per
decision. DDL-level detail goes to `3-4_plan/PROJ-<X>-migration-design.md`, organized
by decision. Return each step as a proposed Release Plan row: migration/backfill code
as `code`, running and verifying the backfill as `post-deploy`, each with its rollback.
