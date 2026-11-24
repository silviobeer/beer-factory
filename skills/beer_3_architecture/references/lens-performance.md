# Performance lens

**Scope:** latency and resource use of the paths users wait on, at realistic data
size today. Growth over time belongs to the scalability lens.

**Read first:** the PRDs' response-time or freshness expectations, the existing
code on the hot paths System Fit located (queries, serializers, sync endpoints,
screens), and any performance budget in the system docs or the repositories'
guidelines.

**Answer every question that the PROJ touches:**
- **Hot paths.** Which user-facing paths does the PROJ add or change (lists, search,
  dashboards, reports, mobile sync, app start), and what is the expected latency?
- **Data access.** Which new query or access pattern runs on those paths, which index
  or existing query it relies on, and where an N+1 or a full scan could appear.
- **Payload.** What does the API return or the client load: size, fields that only
  some screens need, images and files, mobile and offline constraints.
- **Caching.** Is a cache needed, where (client, API, database), keyed by tenant, and
  what invalidates it? Reuse an existing cache before adding one.
- **Client cost.** New frontend dependency, bundle growth, heavy rendering, large
  lists without virtualization.

**Red flags:** a computed value recalculated per row on read; a synchronous call to
a third party on a hot path; a cache without an invalidation rule; a sync endpoint
response that grows with the new data.

**Preferred answers:** compute on write or in a job when reads dominate; select only
what the screen needs; the existing cache layer with tenant-keyed entries; a target
latency stated as a product question when the PRDs give none.
