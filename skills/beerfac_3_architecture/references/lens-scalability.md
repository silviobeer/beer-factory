# Scalability lens

**Scope:** what happens when data, users, tenants and traffic grow, over the
lifetime of the feature. Latency of one request at today's size belongs to the
performance lens; surviving a failure belongs to the reliability lens.

**Read first:** the system docs' deployment and data pages (how services scale,
per-tenant databases, queues, workers), and the PRDs' volumes and limits. Where the
PRDs give no volume, estimate one from the existing data model and say it is an
estimate.

**Answer every question that the PROJ touches:**
- **Growth axis.** What grows: rows per tenant, number of tenants, events per day,
  file sizes, fan-out per action? Give the order of magnitude now and in two years.
- **Unbounded work.** Which operation's cost grows with that axis: a list without
  pagination, an export of everything, a loop over all tenants, a job that reloads a
  whole table, a message that triggers one message per record?
- **Shared bottlenecks.** Which shared resource does the PROJ add load to (a single
  queue, a global lock, a cron that iterates tenants, a shared cache, a third-party
  rate limit), and what is its ceiling?
- **Async boundary.** Which work must leave the request (bulk, import, export, report,
  notification fan-out), and how is it partitioned so one large tenant cannot starve
  the others?
- **Limits.** Which limits does the product need (max rows per import, max file size,
  max items per page), and are they in the PRDs?

**Red flags:** an operation that is O(all data) in a request; a per-tenant loop in a
single process; a queue without per-tenant fairness; a limit only the UI enforces.

**Preferred answers:** pagination and cursors; the existing job and queue mechanism,
keyed by tenant; batches of fixed size; limits enforced server-side, raised to the
user as product questions when the PRDs lack them.
