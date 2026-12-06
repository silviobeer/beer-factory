# Discovery & Evaluation Scouts

Read the section assigned to your scout role before exploring the repository.

## Delegation Contract

Every scout obeys these rules:

- **Defensive-only & read-only:** static code, config, schema, dependency, and CI auditing only. Never edit, create, or delete files in the code repo or `<projects>`; never probe live production or external systems; never generate weaponized exploit payloads, offensive attack tools, or brute-force scripts.
- **Not alone:** other scouts and the lead agent are inspecting the codebase concurrently. Stay within your assigned security domain or evaluation role and do not duplicate another scout's deliverable.
- **Secret & exploit minimization:** never print, paste, or log raw secrets, API keys, tokens, passwords, private keys, or live credentials. Cite only file path, line number, variable/key name, and a redacted indicator (`redacted`). Describe attack preconditions and control gaps abstractly rather than crafting weaponized payloads.
- **Evidence-first & verified reachability:** every finding must cite concrete file paths (with line numbers or symbol names), config keys, or advisory IDs, and trace how attacker-controlled input or an unauthorized principal reaches the sink or control gap (after checking upstream routers, auth middleware, framework defaults, and deployment guards). Any lead without verified reachability must be marked `confidence: low` / `unverified` and never enters an action package.
- **Structured findings (Wave 1):** return findings as a concise list of objects with these 12 fields (plus any role-specific fields below) — not prose walls or raw scanner/command dumps:
  `id`, `scout`, `category`, `severity` (`critical | high | medium | low | info`), `confidence` (`high | medium | low`), `area`, `files`, `claim`, `evidence`, `preconditions_reachability`, `blast_radius`, `recommended_action`.
- **Scope boundary:** security controls, trust boundaries, secrets/privacy, supply chain/CI, and runtime/abuse hardening only. Do not audit general code cleanliness or test-suite speed; note accidental non-security findings in one line for the `beerfac_debt-collector_code` or `beerfac_debt-collector_tests` hand-off.

### Scout Model Tiers

Route scouts by wave so broad read-only security inspection stays fast while exploitability verification, false-positive elimination, and remediation strategy receive the strongest reasoning:

| Wave | Scouts | Model Tier | Rationale |
| --- | --- | --- | --- |
| Wave 1 (Discovery) | AuthN, AuthZ & Tenancy Boundary Scout; Input, Injection & Output Safety Scout; Secrets, Cryptography & Data Privacy Scout; Supply Chain, Dependencies & CI/CD Security Scout; Infrastructure, Runtime Hardening & Abuse Resistance Scout | **standard** | Broad read-only code, schema, config, dependency, CI, and runtime security exploration |
| Wave 2 (Evaluation) | Exploitability, Blast-Radius & False-Positive Reviewer; Remediation & Risk Strategist | **strong** | Reachability verification, false-positive elimination, blast-radius calibration, gate validation, and remediation sequencing |

<!-- only:claude -->
Pass the tier as the subagent's `model`: standard `sonnet`, strong `opus` (or the strongest model the session offers).
<!-- /only -->
<!-- only:codex -->
Spawn the scout on the matching model the session offers: standard the default model, strong the strongest model with high reasoning effort.
<!-- /only -->
<!-- only:antigravity -->
Start the scout subagent on the matching model: standard `inherit`, strong `pro` (or the strongest model the session offers).
<!-- /only -->

---

## Security Audit Baseline & Judgement Calls

All scouts and the lead judge findings against the same defensive principles:

- **Defense-in-depth & single enforcement point per trust boundary:** inspect every entry point where untrusted input crosses a trust boundary (HTTP/RPC/GraphQL endpoints, webhooks, message/queue consumers, file uploads, deep links, imports, background jobs). Prefer one shared authentication, authorization, and validation layer per entry-point type over ad-hoc per-handler checks or a second parallel auth mechanism.
- **Tenant isolation across every layer:** where multi-tenant, verify tenant scoping across database queries, RLS policies, auth realm/namespace, storage prefix, cache/queue key, search index, and logs. Never trust client-supplied tenant, user, or role IDs from request bodies, query strings, or unverified headers. Remember that Postgres/Supabase superuser and service-role connections bypass RLS — RLS verification must test with `authenticated` and `anon` roles and check both `USING` and `WITH CHECK` policies.
- **Reachability over theoretical noise:** trace upstream middleware, framework auto-escaping, ORM parameterization, and runtime boundaries before raising a finding. Drop theoretical scanner alerts that cannot be reached in this codebase; explicitly separate `confirmed` findings from `unverified` leads.
- **Urgent active flaw vs. systemic security debt:**
  - Confirmed Critical/High exploitable flaws (auth bypass, cross-tenant exposure, RCE/SQLi, committed live secrets) route immediately to **`beerfac_bugfixing`** (plus manual user secret rotation/revocation).
  - Small, low-risk, easily reversible behavior-preserving hardening routes to **Execute** (only when all 8 eligibility gates pass, always strictly approval-gated — never unattended).
  - Medium/large or cross-cutting behavior-preserving hardening (centralized auth/RBAC, tenant-keyed RLS rollout, CSP/rate-limiting architecture, baseline overrides) routes to **Promote** straight into **`beerfac_architecture`**.
  - Changes that alter UX, product flows, user-visible RBAC semantics, privacy policy, or breaking public APIs route to **`beerfac_concept`**.
- **Secret & exploit minimization:** redact every discovered credential (`redacted`), never persist raw secret values or real PII samples in artifacts, and describe attack paths strictly as defensive preconditions and control gaps.
- **Curated baseline discipline:** treat `docs/security-baseline.md` (kept concise, ≤60 lines), `docs/review-checklist.md`, and `AGENTS.md` as curated durable baselines — never edit them directly during Discover. Record proposed additions or baseline gaps as ADR/baseline candidates for P7 (`beerfac_documentation`) or explicit user promotion.

---

## Wave 1: Deep Security Discovery Scouts (run in parallel, standard tier)

Launch all five scouts together in Phase 2. Every Wave 1 scout receives the Run Frame and the Phase 1 threat surface (trust boundaries, entry points, identities, tenancy model, sensitive data stores, third-party integrations, existing controls).

### 1. AuthN, AuthZ & Tenancy Boundary Scout

**Mission:**
Audit authentication, session/token handling, authorization, and multi-tenant isolation end-to-end across every entry point:

- **Entry-point auth coverage:** enumerate HTTP routes, RPC/GraphQL resolvers, server actions, webhooks, websockets, and job/queue triggers; flag missing auth middleware, default-allow routes, or a second auth mechanism bypassing the single enforcement point.
- **Authorization & object/function access (BOLA/IDOR/BFLA):** check object-level ownership checks, function-level role/permission checks, mass-assignment of privileged attributes (`role`, `isAdmin`, `tenantId`, `orgId`, `ownerId`), and authorization decided only in the client UI without server-side enforcement.
- **Multi-tenant & RLS isolation:** verify tenant keying across database queries, Postgres/Supabase RLS (`ENABLE ROW LEVEL SECURITY`, `FORCE ROW LEVEL SECURITY` where required, `USING` + `WITH CHECK` policies, `SECURITY DEFINER` functions missing a safe `search_path`, service-role/superuser clients used on user-facing paths), auth realm/namespace, storage bucket prefixes, cache/queue keys, search indexes, and logs. Flag any tenant, user, or role ID trusted from client input.
- **Session, token & webhook integrity:** inspect JWT verification (algorithm pinning, signature verification vs. unverified decode, `iss`/`aud`/`exp` checks), cookie flags (`HttpOnly`, `Secure`, `SameSite`), CSRF defenses on cookie-authenticated mutations, OAuth/OIDC redirect-URI and `state`/PKCE validation, password-reset/invite/magic-link token expiry and single-use guarantees, and webhook signature verification (constant-time compare, replay window).

**Required Return Format:**
- **Trust-boundary & enforcement summary:** concise map of entry-point classes, their shared auth/authz enforcement layer(s), and any paths bypassing the single enforcement point.
- **Structured findings (12-field objects):** include `boundary_type` (`authn | authz | tenancy-rls | session-token | webhook`) and `enforcement_point` (expected shared layer vs. actual check) on every item.
- **Verified safe controls:** brief note of critical auth/tenancy seams inspected and confirmed sound.

### 2. Input, Injection & Output Safety Scout

**Mission:**
Trace untrusted input from all entry points (params, headers, cookies, request bodies, file uploads, webhooks, imports, external responses) to dangerous sinks:

- **SQL & query injection:** raw SQL interpolation or concatenation, unsafe ORM raw fragments, dynamic `ORDER BY`/column/table names, NoSQL operator injection (unvalidated filter objects or `$where`), LDAP/GraphQL/template query injection.
- **Command, code & template injection:** shell execution (`exec`, `spawn` with `shell: true`, `subprocess(..., shell=True)`, `system`) with untrusted arguments, `eval`/`new Function`/dynamic imports, unsafe deserialization (`pickle`, unsafe YAML load, unvalidated revivers), and server-side template injection (SSTI).
- **XSS, DOM & output encoding:** `dangerouslySetInnerHTML`, `innerHTML`, `v-html`, unescaped server templates, unvalidated `javascript:`/`data:` URLs in href/src/redirects, permissive HTML/Markdown sanitizers, reflected unsanitized errors, and CSV/spreadsheet formula injection in exports.
- **SSRF, path traversal & upload safety:** outbound requests using user-influenced URLs/hosts without scheme, hostname, and IP allowlisting (blocking loopback, RFC1918 private networks, and cloud metadata `169.254.169.254`), open redirects, `path.join`/`fs` traversal (`../`, symlink escape), zip-slip in archive extraction, and file uploads lacking content-type/magic-byte verification, size limits, or isolated storage outside the webroot.
- **Boundary validation & parser safety:** missing strict schema validation at entry points, prototype pollution (`__proto__`/`constructor` deep merges), catastrophic-backtracking regexes (ReDoS) on unbounded input, XXE/XML entity expansion, and HTTP header/CRLF injection.

**Required Return Format:**
- **Sink & validation summary:** concise inventory of boundary validation layers and high-risk sinks inspected.
- **Structured findings (12-field objects):** include `sink_type` (`sqli | cmdi | xss | ssrf | path-traversal | deserialization | upload | validation | redirect | prototype-pollution`) and `taint_path` (ordered source → transform/guard → sink path) on every item.
- **Mitigated sinks (false-positive exclusions):** high-risk sinks inspected and confirmed safe via verified parameterization, escaping, or allowlisting.

### 3. Secrets, Cryptography & Data Privacy Scout

**Mission:**
Audit credential handling, cryptographic primitives, and sensitive/PII data lifecycle (strictly redacting any discovered secret):

- **Hardcoded & exposed secrets:** API keys, signing secrets, DB passwords, private keys, OAuth client secrets, or service-role tokens committed in source, tests, fixtures, Dockerfiles, CI configs, `.env*` files, or leaked into client-side bundles (`NEXT_PUBLIC_*`, `VITE_*`, `PUBLIC_*`). Check secret storage location and rotation ownership.
- **Cryptography & randomness:** weak/obsolete password hashing (`MD5`, `SHA-1`, unsalted `SHA-256` instead of `Argon2id`/`scrypt`/`bcrypt`), non-cryptographic randomness (`Math.random()`, standard `random`) used for tokens, session IDs, OTPs, or nonces, hardcoded IVs/salts, ECB or unauthenticated encryption, non-constant-time secret/MAC comparison (`===` instead of `timingSafeEqual`), and disabled TLS verification (`rejectUnauthorized: false`, `verify=False`, `InsecureSkipVerify`).
- **Data classification & PII leakage:** personal, financial, health, or credential data leaked into application logs, error/stack responses, URLs/query strings, browser storage (`localStorage` for sensitive tokens), analytics/telemetry payloads, or over-broad API/export DTOs.
- **Retention, deletion & third-party minimization:** sensitive fields lacking retention/TTL rules, deletion/offboarding/anonymization flows that miss storage buckets/search indexes/caches/replicas, or unnecessary PII forwarded to third-party APIs, webhooks, or external processors.

**Required Return Format:**
- **Data-classification & secret-handling summary:** where credentials live, cryptographic primitives in use, and sensitive/PII flows inspected.
- **Structured findings (12-field objects):** include `finding_kind` (`exposed-secret | weak-crypto | weak-randomness | tls-bypass | pii-leak | retention-deletion | third-party-exposure`) and `rotation_required` (`bool`, true for any committed or exposed credential) on every item. Every secret reference must use `redacted` — never raw values.
- **Verified safe controls:** secret-management, cryptographic, or PII-redaction controls inspected and confirmed sound.

### 4. Supply Chain, Dependencies & CI/CD Security Scout

**Mission:**
Inspect dependency posture, build integrity, and CI/CD pipeline trust boundaries:

- **Known advisories & dependency hygiene:** inspect manifests, lockfiles, and read-only audit findings (`npm audit`, `pnpm audit`, `cargo audit`, `pip-audit`, etc.); identify reachable Critical/High CVEs, abandoned security-critical packages (auth, crypto, parsers, HTTP clients/servers), missing or out-of-sync lockfiles, and unpinned/wildcard version ranges.
- **Install & third-party supply-chain risks:** risky `postinstall`/`prepare` lifecycle scripts, unverified external script/CDN loads (missing Subresource Integrity `integrity=` or pinned versions), dependency-confusion risks on internal scopes, and unverified `curl | sh` installers in Dockerfiles or setup scripts.
- **CI/CD workflow hardening:** overly broad job/token `permissions` (missing least-privilege `permissions: read-only`), unpinned third-party CI actions (floating `@main` or mutable tags instead of full commit SHAs), unsafe `pull_request_target` or `workflow_run` checking out untrusted fork code with secret access, shell/script injection via `${{ github.event.* }}` in `run:` blocks, and secrets exposed to logs or build artifacts.
- **Build & artifact integrity:** non-frozen lockfile installs in CI (missing `--frozen-lockfile`/`npm ci`), debug/dev packages bundled into production images, or unsigned/unverified release outputs.

**Required Return Format:**
- **Supply-chain & CI posture summary:** package managers/lockfiles, audit tool results, and CI/CD workflows inspected.
- **Structured findings (12-field objects):** include `supply_chain_kind` (`cve | unpinned-action | ci-injection | ci-permissions | lifecycle-script | lockfile-drift | unverified-cdn | artifact-leak`), `package_or_workflow` (exact package/version or workflow path), and `upgrade_breaking` (`none | minor | major | unknown`) on every item.
- **Unreachable or dev-only advisories:** CVEs explicitly reviewed and downgraded or excluded because the vulnerable path is unreachable in production (with proof).

### 5. Infrastructure, Runtime Hardening & Abuse Resistance Scout

**Mission:**
Audit HTTP/edge defenses, runtime/container/IaC posture, error handling, observability, and abuse/DoS resistance:

- **HTTP security headers & CORS:** wildcard or dynamically reflected CORS origins combined with credentials (`Access-Control-Allow-Credentials: true`), missing or weak `Content-Security-Policy` (`unsafe-inline`/`unsafe-eval`), missing `Strict-Transport-Security`, `X-Content-Type-Options: nosniff`, `X-Frame-Options`/`frame-ancestors`, `Referrer-Policy`, and `Permissions-Policy`.
- **Abuse resistance & resource bounds:** missing rate limiting, throttling, or cost/concurrency caps per user and per tenant on expensive, enumerable, or bulk operations (login, password reset, OTP/MFA, registration, invite, search, export, file upload, AI/LLM calls, webhook ingestion); missing request body-size, pagination, query-depth, or upstream timeout caps; account-enumeration oracles (status/message/timing discrepancies).
- **Containers, IaC & runtime configuration:** Dockerfiles running as `root` (missing `USER`), privileged flags or unnecessary Linux capabilities, mutable `:latest` base images, secrets baked into `ENV`/`ARG` or image layers, exposed debug/admin/metrics endpoints, verbose stack traces or debug modes enabled in production, permissive cloud/storage/bucket ACLs, and unsafe proxy trust (`trust proxy: true` enabling IP/rate-limit spoofing).
- **Security logging & incident readiness:** missing audit logs for privileged or security-critical mutations (auth failures, role/permission changes, data exports, account/tenant deletions) or unsanitized log injection.

**Required Return Format:**
- **Runtime & abuse-defense summary:** edge/middleware headers, CORS, rate-limiting layers, container/IaC configs, and audit logging inspected.
- **Structured findings (12-field objects):** include `hardening_kind` (`cors | headers-csp | rate-limit | resource-bound | enumeration | container-iac | debug-exposure | proxy-trust | audit-logging`) and `entry_point_or_runtime` (exact middleware, endpoint, Dockerfile, or IaC resource) on every item.
- **Verified safe controls:** runtime, edge, or abuse defenses inspected and confirmed effective.

---

## Wave 2: Evaluation Scouts (run in parallel after Phase 3 synthesis, strong tier)

Do **not** launch Wave 2 until Phase 3 has separated Urgent Active Findings from the 3–5 candidate security-debt opportunities. Pass both Wave 2 scouts the full **Phase 3 Urgent Findings & Candidate List**, the Phase 1 threat surface, and the Run Frame.

### 6. Exploitability, Blast-Radius & False-Positive Reviewer

**Mission:**
- Independently re-verify every Phase 3 Urgent Finding and candidate opportunity against the actual codebase, middleware chain, framework defaults, and deployment boundary — aggressively eliminate false positives, unreachable CVEs, and theoretical issues already mitigated upstream.
- Calibrate `severity` (`critical | high | medium | low`), realistic exploit preconditions, and **blast radius** (single user, cross-tenant, full database/secret compromise, CI/supply-chain compromise, availability/cost DoS). Never produce weaponized exploit payloads; document defensive preconditions and control gaps only.
- Assess breakage and rollback risks of each proposed fix (breaking legitimate clients, CORS/CSP lockouts, RLS blocking migrations or background workers, session invalidation, rollback hazards).
- Specify concrete **positive-control and negative-control verification** for every candidate (proving the tightened control blocks the unsafe case while preserving legitimate callers) plus automated **security fitness functions** (CI audit gates, lint/SAST rules, RLS role tests, header/CORS contract tests, CI workflow checks) fitting existing tooling wherever possible.
- Do **not** propose non-security code refactors or general test-suite cleanup as security opportunities; capture any noticed non-security debt in one line per item for the `beerfac_debt-collector_code` or `beerfac_debt-collector_tests` hand-off.

**Required Return Format:**
- **Urgent findings audit:** for each urgent item, provide `id`, `verdict` (`confirmed-urgent | downgrade-to-debt | false-positive | unverified`), calibrated `severity`, `blast_radius`, `rotation_or_containment` (manual user actions if any), and `evidence_check`.
- **Per-candidate security review:** for each Opportunity `N`, provide:
  - `verdict` (`confirmed | narrow | reject-false-positive | unverified`), calibrated `risk_level` (`low | medium | high`), and `reversibility` (`easy | moderate | hard`)
  - `reachability_and_blast_radius`: verified preconditions, affected principals/tenants, and upstream mitigations checked
  - `breakage_and_rollback_risks`: legitimate-caller impact, RLS/migration/session hazards, and safe rollback approach
  - `positive_and_negative_controls`: exact test cases/assertions proving unsafe-case rejection and legitimate-caller preservation
  - `validation_commands`: existing repo commands that prove zero regression
- **Fitness function candidates:** for each proposed guard, give `target_opportunity`, `regression_prevented`, `mechanism` (CI audit gate, lint/SAST rule, RLS role test, header/CORS contract test, workflow check), and `tooling_fit` (uses existing stack vs. small addition).
- **Code-/Test-debt hand-off notes (optional):** one-line observations for `beerfac_debt-collector_code` or `beerfac_debt-collector_tests`, with file paths, strictly separated from security opportunities.

### 7. Remediation & Risk Strategist

**Mission:**
- Challenge every urgent item and candidate opportunity on real risk reduction vs. effort, operational risk, and reversibility; ruthlessly demote or reject low-impact hardening theater, noisy theoretical alerts, or invasive rewrites with weak security payoff.
- Verify or challenge each item's classification (`urgent active defect | bounded hardening | architectural security initiative | product/behavior-changing security feature`) against **all 8 Execute eligibility criteria** (every gate must pass; there is **no** unattended pre-approved mode for security):
  1. `Product behavior change: none (behavior-preserving hardening)` — no UX/UI flow change, no breaking public API or auth-scheme change
  2. `Effort: small`, `Risk: low`, and `Reversibility: easy`
  3. Single repository with a bounded, disjoint file set (disjoint from active worktrees/branches via `git worktree list`)
  4. Not an active Critical/High incident requiring emergency `beerfac_bugfixing` or manual secret rotation/revocation
  5. No auth-architecture redesign, no multi-tenant RLS/schema migration across live data, no new external security service, and no `docs/ARCHITECTURE.md` or `docs/security-baseline.md` baseline override
  6. No breaking major dependency upgrade
  7. Automated verification commands (tests, typecheck, lint, build) are available in the repo (verified green inside the isolated worktree before editing)
  8. Every hardening package includes both positive-control and negative-control verification (proving the tightened control blocks the unsafe case while preserving legitimate callers)
- Assign the exact pipeline entry point per item:
  - `beerfac_bugfixing` — urgent active Critical/High vulnerability or exposed secret needing immediate targeted remediation (plus manual user secret rotation/revocation where applicable)
  - `direct execute (via Execute)` — small, low-risk, easily reversible behavior-preserving hardening passing all 8 Execute eligibility gates (always strictly approval-gated)
  - `beerfac_architecture (via Promote)` — medium/large or cross-cutting behavior-preserving hardening (centralized auth/RBAC, tenant-keyed RLS rollout, CSP/rate-limiting architecture, baseline changes) with clear evidence and safe migration path
  - `beerfac_architecture (existing PROJ)` — changes cross-cutting security controls for an existing PROJ that already has approved PRDs
  - `beerfac_plan-implementation` — existing PROJ already has approved PRDs and approved security architecture
  - `beerfac_concept` — alters UX, product flows, user-visible RBAC semantics, privacy policy, or breaking public APIs needing concept approval (note if a smaller behavior-preserving hardening slice can be split out)
  - `beerfac_debt-collector_code` — primary root cause is non-security production-code coupling or drift
  - `beerfac_debt-collector_tests` — primary gap is general test-suite debt rather than a security control defect
  - `beerfac_documentation` — primary gap is missing or stale `docs/security-baseline.md`, `docs/review-checklist.md`, or security runbooks
  - `none` — false positive, unverified lead, low risk reduction, or premature right now

**Required Return Format:**
- **Ranked recommendation table:** ordered list of items with `id`, `classification` (`urgent active defect | bounded hardening | architectural security initiative | product/behavior-changing security feature`), `recommended_entry` (`beerfac_bugfixing | direct execute (via Execute) | beerfac_architecture (via Promote) | beerfac_architecture (existing PROJ) | beerfac_plan-implementation | beerfac_concept | beerfac_debt-collector_code | beerfac_debt-collector_tests | beerfac_documentation | none`), `risk_reduction` (`critical | high | medium | low`), `effort` (`small | medium | large`), and `rationale` (1–2 sentences).
- **Gate & classification challenges:** any Phase 3 candidate whose `bounded hardening` status fails one of the 8 Execute eligibility gates (hidden UX/API change, live RLS migration, breaking major dependency upgrade, baseline override, or missing positive/negative-control verifiability) and whether a safe bounded slice can be split out.
- **Postpone or reject list:** false positives, unverified leads, or low-value hardening items to drop or defer, with clear reasons.
- **Sequencing & baseline note:** order of execution (urgent containment first → highest blast-radius / lowest-friction hardening → foundational architectural controls that unlock downstream work) plus proposed updates for `docs/security-baseline.md`, `docs/review-checklist.md`, or `AGENTS.md` (for P7/user promotion, never edited directly).
