# Cost lens

**Scope:** what the PROJ adds to the running cost of the system: infrastructure,
storage, data transfer, third-party and model usage, and the operating effort
per tenant. Build effort is not this lens.

**Read first:** the system docs on hosting and infrastructure, the pricing pages of
any paid third party or model API the PROJ uses (from the vendor, never from
memory), and the volumes the scalability lens estimated.

**Answer every question that the PROJ touches:**
- **New resources.** Which deployable, database, queue, bucket, cache or scheduled job
  is new, and what is its monthly order of magnitude?
- **Usage-priced calls.** Which third-party, messaging (email, SMS, push) or model API
  calls does the PROJ make, how many per user action and per tenant per month, and
  at what price?
- **Storage and transfer.** How fast stored data grows (files, history, logs, backups)
  and what retention applies; egress to clients and third parties.
- **Per-tenant cost.** Does the cost grow per tenant, per user or per action, and does
  a large tenant change the picture?
- **Cheaper equivalent.** Does an existing resource or a smaller form cover it (a
  module instead of a service, a job instead of an always-on worker, batching calls)?

**Red flags:** a usage-priced call on every page view; an always-on resource for a
rare job; unbounded retention of files or history; a cost that only shows at the
largest tenant.

**Preferred answers:** reuse of existing resources; batching and caching of paid
calls; retention stated per data kind; a monthly estimate with its assumptions, and
a product question when the cost needs a pricing or plan decision.
