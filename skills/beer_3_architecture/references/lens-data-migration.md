# Data migration lens

**Scope:** every change to data that already exists: schema changes on live tables,
backfills, moving data between stores or services, format changes of stored
values, and the order of code and data changes during release.

**Read first:** the system docs on databases and tenancy (each tenant has its own
database), the existing migration tool and conventions of each touched repository,
and the current schema of the touched tables.

**Answer every question that the PROJ touches:**
- **What changes.** Which tables, columns, files or messages change shape or meaning,
  and how much data they hold per tenant (order of magnitude)?
- **Every tenant.** How the migration runs on every tenant database, how long it
  takes on the largest, and what happens to a tenant whose migration fails.
- **Expand and contract.** Can old and new code run against the migrated data at the
  same time? If not, which steps (add, backfill, switch reads, remove) make it so?
- **Locks and downtime.** Which statement locks a large table, and how is it avoided
  or scheduled?
- **Verification.** How does anyone know the backfill is complete and correct
  (counts, checksums, a validation query)?
- **Rollback.** Which step can be undone, which cannot, and what is kept so that it
  can be?
- **Retention.** Data is never deleted automatically; anonymisation and rollback of a
  failed provisioning are the only exceptions. A migration that drops data needs an
  explicit product decision.

**Red flags:** a destructive change in the same release as the code that stops using
the data; a backfill inside the request path or the deploy step without a time
bound; a migration that reads across tenant databases; no verification step.

**Preferred answers:** expand and contract over several releases; backfills as
resumable, batched jobs per tenant; verification queries named per decision. DDL
level detail goes to `3-4_plan/PROJ-<X>-migration-design.md`, organized by decision.
Return each migration step as a proposed Release Plan row: the migration and
backfill code as `code`, running and verifying the backfill per tenant as
`post-deploy`, each with its rollback.
