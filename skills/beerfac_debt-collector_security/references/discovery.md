# Discovery and evaluation

### Phase 2: Wave 1 — Parallel Deep Security Scouts (`standard` tier) & Local Evidence Pass

<!-- only:claude -->
Delegation is the default. Spawn the five Wave 1 scouts in parallel as independent read-only subagents (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is defensive-only and read-only, is not alone in the codebase, must redact any secret (`redacted`), and must return concise, path-cited structured findings following [references/scouts.md](scouts.md).
<!-- /only -->
<!-- only:codex -->
Delegation is the default when active Codex instructions allow subagents. Spawn the five Wave 1 scouts in parallel via `spawn_agent` (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is defensive-only and read-only, is not alone in the codebase, must redact any secret (`redacted`), and must return concise, path-cited structured findings following [references/scouts.md](scouts.md).
<!-- /only -->
<!-- only:antigravity -->
Delegation is the default when active Antigravity instructions allow subagents. Launch the five Wave 1 scouts in parallel via `invoke_subagent` (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is defensive-only and read-only, is not alone in the codebase, must redact any secret (`redacted`), and must return concise, path-cited structured findings following [references/scouts.md](scouts.md).
<!-- /only -->

If subagents are unavailable, execute the same scout streams locally and record that limitation in the report.

Pass `threat-surface.md` and the Run Frame to the five **Wave 1 Deep Security Discovery Scouts** in [references/scouts.md](scouts.md) (`standard` tier):

1. **AuthN, AuthZ & Tenancy Boundary Scout** — entry-point auth coverage, BOLA/IDOR/BFLA, single enforcement point, multi-tenant & RLS isolation, session/token/webhook validation.
2. **Input, Injection & Output Safety Scout** — SQL/command/template injection, XSS/output encoding, SSRF, path traversal, file uploads, boundary validation, deserialization.
3. **Secrets, Cryptography & Data Privacy Scout** — hardcoded/committed/client-exposed secrets (`redacted`), crypto/randomness/TLS hygiene, PII in logs/URLs/responses, retention/deletion, third-party data minimization.
4. **Supply Chain, Dependencies & CI/CD Security Scout** — reachable CVEs, lockfile hygiene, install scripts, unpinned CI actions, `pull_request_target`/expression injection, excessive workflow permissions.
5. **Infrastructure, Runtime Hardening & Abuse Resistance Scout** — CORS/CSP/security headers, rate/size/concurrency limits on expensive or enumerable endpoints, container/IaC/debug exposure, proxy trust, audit logging.

While Wave 1 runs, execute a read-only **local evidence pass**:

- Existing dependency reports and offline advisory data only. Skip checks that transmit dependency metadata, install tools or change files.
- High-risk sink search via focused `rg` (raw SQL, shell exec, `dangerouslySetInnerHTML`, eval/deserialization, outbound fetch/SSRF)
- CORS, security headers, CSP, cookie flags, and TLS/proxy config checks
- CI workflow `permissions:`, action pinning, secret exposure, and `pull_request_target` checks
- Tracked/untracked `.env*` and key-file scan (`git ls-files`, filename/pattern checks) with strict redaction (never echo raw secret values)

### Phase 3: Synthesize Urgent Findings & Candidate Opportunities

Merge Wave 1 findings and local evidence using the baseline and judgement calls in [references/scouts.md](scouts.md). Separate **Urgent Active Findings** from **up to five buildable Security-Debt Opportunities**, dropping theoretical noise lacking reachability (keep unverified leads marked `unverified`, never in a package). Classify every item explicitly as:

- **`urgent active defect`** — confirmed Critical/High exploitable flaw or exposed secret → immediate surface for **`beerfac_bugfixing`** (plus manual user secret rotation/revocation).
- **`bounded hardening`** — small, low-risk, easily reversible behavior-preserving hardening passing all 8 gates → eligible for **Execute**.
- **`architectural security initiative`** — medium/large or cross-cutting behavior-preserving hardening (centralized auth/RBAC, tenant-keyed RLS rollout, CSP/rate-limiting architecture, baseline changes) → eligible for **Promote** straight into `beerfac_tech-concept`.
- **`product/behavior-changing security feature`** — alters UX, product flows, user-visible RBAC semantics, privacy policy, or breaking public APIs → must route to **`beerfac_concept`**.

### Phase 4: Wave 2 — Parallel Evaluation Scouts (`strong` tier)

Pass Phase 3 Urgent Findings, candidate opportunities, and `threat-surface.md` to the two **Wave 2 Evaluation Scouts** in [references/scouts.md](scouts.md) in parallel (`strong` tier):

6. **Exploitability, Blast-Radius & False-Positive Reviewer** — re-verifies reachability and upstream mitigations, eliminates false positives, calibrates severity and blast radius, defines positive/negative-control verification and security fitness functions, and captures one-line hand-offs for `beerfac_debt-collector_code` / `beerfac_debt-collector_tests`.
7. **Remediation & Risk Strategist** — challenges risk reduction vs. effort/risk/reversibility, checks all 8 Execute eligibility gates, sequences urgent containment and high-leverage hardening first, and assigns the exact `Recommended pipeline entry` (`beerfac_bugfixing | direct execute (via Execute) | beerfac_tech-concept (via Promote) | beerfac_architecture (existing PROJ) | beerfac_4-dev | beerfac_concept | beerfac_debt-collector_code | beerfac_debt-collector_tests | documentation owner | none`).

Score every surviving opportunity 1–5 across the 7 criteria in [references/artifacts.md](artifacts.md) and finalize rankings.
