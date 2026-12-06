# Cost lens

**Scope:** what the PROJ adds to the running cost of the system: infrastructure,
storage, data transfer, third-party and model usage, and per-tenant or per-user
operating overhead. Build effort is not this lens.

**Read first:** the system docs on hosting and infrastructure, vendor pricing pages for
any paid third party or model API the PROJ uses (never from memory), and the volumes
estimated by the scalability lens.

**Answer every question that the PROJ touches:**
- **New resources.** Which deployable, database, queue, bucket, cache, or scheduled job
  is new, and what is its monthly order of magnitude?
- **Usage-priced calls.** Which third-party, messaging (email, SMS, push), or model API
  calls does the PROJ make, how many per user action (and per tenant/account per month),
  and at what price?
- **Storage and transfer.** How fast does stored data grow (files, history, logs,
  backups), what retention applies, and what egress goes to clients and third parties?
- **Unit economics.** Does cost grow per tenant/account, per user, or per action, and
  does an outlier customer change the picture?
- **Cheaper equivalent.** Does an existing resource or smaller form cover it (a module
  instead of a service, a scheduled job instead of an always-on worker, batched calls)?

**Red flags:** a usage-priced call on every page view; an always-on resource for a rare
job; unbounded retention of files or history; a cost spike that only appears at the
largest tenant/account.

**Preferred answers:** reuse of existing resources; batching and caching of paid calls;
retention stated per data kind; a monthly estimate with its assumptions, and a product
question when the cost requires a pricing or plan decision.
