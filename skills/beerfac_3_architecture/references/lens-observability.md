# Observability lens

**Scope:** what the running code emits so a failure or slowdown is detected before a
user reports it: logs, metrics, traces, alerts, and audit records. How the team responds
to them belongs to the operational excellence lens.

**Read first:** the system docs on logging, monitoring, and alerting, and the existing
logging and metrics code on the paths System Fit located.

**Answer every question that the PROJ touches:**
- **Silent failures.** Which failures would no user notice or report (a stopped job, a
  dropped message, a sync skipping records, an integration returning empty results)?
  Each needs a signal.
- **Signals.** For each new flow, job, or integration: which log events, metrics (rate,
  errors, duration, queue depth), and trace spans are emitted—scoped by tenant/account
  where multi-tenant and free of personal data?
- **Alerts.** Which signal pages someone or opens a ticket, at what threshold, and who
  owns it?
- **Audit.** Which user actions must leave an audit record (permission changes,
  deletions, exports, sensitive data access) per the PRDs or system docs?
- **Correlation.** Can a single user action be traced across services and queue hops via
  a propagated request or correlation ID?

**Red flags:** a new job or consumer with no success or failure signal; logs carrying
personal data or secrets; an alert nobody owns; a metric missing tenant/account
attribution in a multi-tenant system.

**Preferred answers:** the existing logging, metrics, and tracing setup by path; one
signal per silent failure; audit entries through the existing audit mechanism.
