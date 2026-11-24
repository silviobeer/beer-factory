# Reliability lens

**Scope:** what the PROJ does when something fails: a dependency, a step of a
multi-step operation, a message, a device that is offline. Detecting the failure
belongs to the observability lens; recovering by an operator belongs to the
operational excellence lens.

**Read first:** the system docs on messaging, sync and integrations, and the existing
error handling, retry and transaction code on the paths System Fit located.

**Answer every question that the PROJ touches:**
- **Failure points.** List every external call, queue hop and multi-system write in
  the key flows. For each: what happens on timeout, error and partial success?
- **Consistency.** Which writes must be atomic, and what is the transaction boundary?
  Where two systems are written, which is the source of truth and how does the other
  catch up (outbox, retry, reconciliation job)?
- **Idempotency.** Which operations can run twice (retry, double click, redelivered
  message, re-sync), and what makes the second run harmless?
- **Degradation.** When a dependency is down, what still works for the user, and what
  do they see?
- **Offline and sync.** For mobile or desktop clients: conflicting edits, replay
  order, and what the existing sync contract allows.
- **Data loss.** Which data could be lost or duplicated, and which guarantee the PRDs
  require.

**Red flags:** a retry without idempotency; a write to two systems without a recovery
path; a timeout left to the library default on a user path; an error swallowed into
a success response.

**Preferred answers:** the existing retry, outbox and dead-letter mechanisms by path;
an idempotency key derived from the business operation; explicit timeouts; a
degraded state the PRDs describe, raised as a product question when they do not.
