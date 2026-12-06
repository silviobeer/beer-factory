# Scalability lens

**Scope:** what happens as data, users, traffic, and (where multi-tenant)
tenants/accounts grow over the lifetime of the feature. Single-request latency at
today's size belongs to the performance lens; surviving failure belongs to the
reliability lens.

**Read first:** the system docs on deployment and data (how services scale, database
topology—shared or per-tenant—queues, workers), and the PRDs' volumes and limits. When
PRDs omit volumes, estimate from the existing data model and mark it as an estimate.

**Answer every question that the PROJ touches:**
- **Growth axis.** What grows: records per tenant/account, number of tenants or users,
  events per day, file sizes, or fan-out per action? Give the order of magnitude now and
  in two years.
- **Unbounded work.** Which operations scale with that axis: unpaginated lists, full
  exports, loops over all tenants/accounts, jobs reloading entire tables, or messages
  fanning out one message per record?
- **Shared bottlenecks.** Which shared resources take added load (a single queue, global
  lock, cron iterating all tenants/accounts, shared cache, third-party rate limit), and
  what are their ceilings?
- **Async boundary.** Which work must move off the request path (bulk writes, imports,
  exports, reports, notification fan-out), and how is it partitioned so one heavy
  tenant/account cannot starve others?
- **Limits.** Which product limits are needed (max rows per import, max file size, max
  items per page), and are they specified in the PRDs?

**Red flags:** an O(all data) operation inside a request; a single-process loop over all
tenants/accounts; a shared queue without fairness isolation; a limit enforced only in
the UI.

**Preferred answers:** cursor or keyset pagination; the existing job and queue mechanism
(keyed by tenant/account where multi-tenant); fixed-size batches; limits enforced
server-side, raised as product questions when missing from PRDs.
