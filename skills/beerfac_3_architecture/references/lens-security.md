# Security lens

**Scope:** the trust boundaries, identities, and data the PROJ creates or moves.
Code-level checks (injection, escaping, dependency advisories) stay with QA; this lens
decides where the architecture places controls.

**Read first:** the system docs' security guidelines and tenancy rules, each touched
repository's `docs/security-baseline.md`, and the auth and permission code on the paths
System Fit located.

**Answer every question that the PROJ touches:**
- **Trust boundaries.** Which new or changed entry points does input cross (endpoint,
  message consumer, webhook, file upload, deep link, import)? Where is it authenticated,
  authorized, and validated, and is that the same layer used for that entry point type?
- **Tenancy and isolation.** Where multi-tenant, can any new path read, write, cache,
  queue, or store one tenant's data in another's scope (database, auth realm/namespace,
  storage prefix, queue/cache key, search index, log)? Shared components must key every
  operation by tenant.
- **Authorization model.** Which roles and permissions do the PRDs imply? Do they fit
  the existing model, or add a role, permission, or ownership rule? Name the single
  enforcement point.
- **Data classification.** Which personal or sensitive fields are new or newly exposed
  (API response, export, log, analytics, third party)? Name their retention policy and
  how deletion or anonymization on offboarding or user request reaches them.
- **Secrets and integrations.** Which credentials does the PROJ need, where are they
  stored, who rotates them, and what data does each third party receive?
- **Abuse.** Which operations are expensive, enumerable, or bulk (export, search,
  invite, upload), and what limits them per user (and per tenant/account)?

**Red flags:** authorization decided in the client; a tenant ID trusted from the request
body; storage outside the tenant/account prefix; personal data in logs or URLs; a second
auth mechanism beside the existing one; secrets committed with code or config.

**Preferred answers:** reuse existing auth middleware, permission checks, and tenant
resolution by path; one enforcement point per rule; least data sent to third parties;
rate and size limits enforced at the entry point.
