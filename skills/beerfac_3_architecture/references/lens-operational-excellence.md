# Operational excellence lens

**Scope:** how the PROJ is shipped, configured, switched on, rolled back and
operated. What the code emits belongs to the observability lens.

**Read first:** the system docs on deployment, environments, configuration and
release order between repositories, and each touched repository's pipeline and
config conventions.

**Answer every question that the PROJ touches:**
- **Release order.** Which repositories ship in which order, and does every step
  work with the previous version of the others (old client with new API, new
  client with old API)?
- **Rollout.** Does the feature need a feature flag or a per-tenant switch? Who turns
  it on, and in what order across tenants?
- **Rollback.** What does rolling back each deployable do to data written by the new
  version? Which step is irreversible?
- **Configuration.** Which new environment variables, secrets, parameters or tenant
  settings does the PROJ need, in which environments, and who sets them before
  release?
- **New deployables.** For a new service or worker: build, deploy, health check,
  scaling settings, ownership.
- **Manual steps.** Which step needs a person (backfill run, DNS, store submission,
  third-party setup)? Each becomes an explicit, owned task, never an assumption.

**Red flags:** a release that needs two repositories deployed at the same moment; a
config value that exists only on a developer's machine; a rollback that leaves
unreadable data; a manual step known only from chat.

**Preferred answers:** backward-compatible contract changes shipped provider first;
the existing flag or tenant-setting mechanism; config through the existing
parameter store. Return every step from merge to production as a proposed
Release Plan row: phase, where, action, owner, read-back verify, rollback.
