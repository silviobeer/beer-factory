# Security lens

**Scope:** the trust boundaries, identities and data the PROJ creates or moves.
Code-level checks (injection, escaping, dependency advisories) stay with QA; this
lens decides where the design puts the controls.

**Read first:** the system docs' security guidelines and tenancy rules, each touched
repository's `docs/security-baseline.md`, and the auth and permission code on the
paths System Fit located.

**Answer every question that the PROJ touches:**
- **Trust boundaries.** Which new or changed entry points does input cross (endpoint,
  message consumer, webhook, file upload, deep link, import)? Where is it
  authenticated, authorized and validated, and is that the same layer the system
  already uses for the same kind of entry point?
- **Tenancy.** Can any new path read, write, cache, queue or store data of one tenant
  in the scope of another (DB, realm, storage prefix, queue key, cache key, search
  index, log line)? A shared component names how it keys every operation by tenant.
- **Authorization model.** Which roles and permissions do the PRDs imply, and do they
  map onto the existing model, or does the PROJ add a role, a permission or an
  ownership rule? Name the one place the rule is enforced.
- **Data classification.** Which personal or sensitive fields are new or newly
  exposed (API response, export, log, analytics, third party)? Name their retention
  and how anonymisation on termination or request reaches them.
- **Secrets and integrations.** Which credentials does the PROJ need, where are they
  stored, who rotates them, and what does a third party receive?
- **Abuse.** Which operation is expensive, enumerable or bulk (export, search, invite,
  upload), and what limits it per user and per tenant?

**Red flags:** authorization decided in the client; a tenant ID taken from the
request body; a new storage location outside the tenant's prefix; personal data in
logs or URLs; a second auth mechanism beside the existing one; a secret in config
committed with the code.

**Preferred answers:** reuse the existing auth middleware, permission check and
tenant resolution by path; one enforcement point per rule; least data to third
parties; limits at the entry point.
