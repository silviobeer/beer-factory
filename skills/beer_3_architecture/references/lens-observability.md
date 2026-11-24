# Observability lens

**Scope:** what the running code emits so that a failure or a slowdown is seen
before a user reports it: logs, metrics, traces, alerts, audit records. How the
team acts on them belongs to the operational excellence lens.

**Read first:** the system docs on logging, monitoring and alerting, and the logging
and metric code already used on the paths System Fit located.

**Answer every question that the PROJ touches:**
- **Silent failures.** Which failure would no user notice or report (a job that stops,
  a message that is dropped, a sync that skips records, an integration that returns
  empty)? Each one needs a signal.
- **Signals.** For each new flow, job or integration: which log events, metrics
  (rate, errors, duration, queue depth) and trace spans, with the tenant as a
  dimension and without personal data.
- **Alerts.** Which signal pages someone or opens a ticket, at what threshold, and who
  owns it?
- **Audit.** Which user actions must leave an audit record (permission changes,
  deletions, exports, data access) per the PRDs or the system docs?
- **Correlation.** Can one user action be followed across services and queue hops
  (request or correlation ID carried through)?

**Red flags:** a new job or consumer with no success or failure signal; logs that
carry personal data or secrets; an alert nobody owns; a metric without the tenant.

**Preferred answers:** the existing logger, metric and tracing setup by path; one
signal per silent failure; audit through the existing audit mechanism.
