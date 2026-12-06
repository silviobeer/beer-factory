# Operational excellence lens

**Scope:** how the PROJ is shipped, configured, enabled, rolled back, and operated. What
the code emits belongs to the observability lens.

**Read first:** the system docs on deployment, environments, configuration, and release
ordering between repositories, plus each touched repository's pipeline and config
conventions.

**Answer every question that the PROJ touches:**
- **Release order.** Which repositories ship in which order, and does each step work
  with the previous version of the others (old client with new API, new client with old
  API)?
- **Rollout.** Does the feature need a feature flag or progressive rollout (e.g., per
  tenant/account or cohort)? Who enables it, and in what order?
- **Rollback.** What does rolling back each deployable do to data written by the new
  version? Which steps are irreversible?
- **Configuration.** Which new environment variables, secrets, parameters, or
  tenant/account settings does the PROJ need, in which environments, and who sets them
  before release?
- **New deployables.** For a new service or worker: build, deploy, health check, scaling
  settings, and ownership.
- **Manual steps.** Which steps require a human (backfill run, DNS, store submission,
  third-party setup)? Each becomes an explicit, owned task, never an assumption.

**Red flags:** a release requiring two repositories to deploy simultaneously; a config
value existing only on a developer's machine; a rollback leaving unreadable data; a
manual step known only from chat.

**Preferred answers:** backward-compatible contract changes shipped provider first; the
existing flag or setting mechanism; configuration managed through the existing secrets
or parameter store. Return every step from merge to production as a proposed Release
Plan row: phase, where, action, owner, read-back verify, rollback.
