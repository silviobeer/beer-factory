# Performance lens

**Scope:** latency and resource use of paths users wait on, at realistic current data
size. Growth over time belongs to the scalability lens.

**Read first:** the PRDs' response-time or freshness expectations, existing code on the
hot paths System Fit located (queries, serializers, sync endpoints, screens), and any
performance budgets in the system docs or repository guidelines.

**Answer every question that the PROJ touches:**
- **Hot paths.** Which user-facing paths does the PROJ add or change (lists, search,
  dashboards, reports, client sync, app start), and what is the expected latency?
- **Data access.** Which new queries or access patterns run on those paths, which
  indexes or existing queries do they rely on, and where could an N+1 query or full scan
  appear?
- **Payload.** What does the API return or the client load: payload size, fields needed
  only by certain screens, images and files, and bandwidth or offline constraints?
- **Caching.** Is a cache needed, at which layer (client, API, database), how is it
  scoped (e.g., keyed by tenant where multi-tenant), and what invalidates it? Reuse an
  existing cache before adding one.
- **Client cost.** New frontend dependencies, bundle growth, heavy rendering, or large
  lists without virtualization.

**Red flags:** a computed value recalculated per row on read; a synchronous third-party
call on a hot path; a cache without an invalidation rule; a sync or list response that
grows unboundedly with new data.

**Preferred answers:** compute on write or in a background job when reads dominate;
select only what the screen needs; the existing cache layer (tenant-keyed where
multi-tenant); a target latency raised as a product question when PRDs omit one.
