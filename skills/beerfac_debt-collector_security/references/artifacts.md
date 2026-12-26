# Debt Collector: Security — Artifacts & Templates

Every Discovery run writes eight English files into one run folder:

```text
<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/
  threat-surface.md
  debt-collector-report.md
  pipeline-input.md
  adr-candidates.md
  fitness-functions.md
  evidence-index.md
  control-map.json
  control-map.html
```

**Hard safety rule across all eight files:** Never include raw secrets, credentials, session tokens, private keys, real PII, or weaponized exploit payloads in any artifact. Cite redacted identifiers, file paths, line numbers, verified reachability preconditions, and defensive verification criteria only. Keep raw tool dumps out of the report; cite concrete commands, report paths, and metrics in `evidence-index.md`.

---

## 1. `threat-surface.md`

Map the defensive security surface of the audited scope before ranking opportunities so every finding is grounded in real trust boundaries, entry points, and existing controls:

```markdown
# Threat Surface — SDEBT-YYYYMMDD-HHMM-<scope-slug>

## Entry Points Inventory
| Surface | Location / Routes | Auth / Caller Class | Input Shape & Parsers | Notes |
| --- | --- | --- | --- | --- |
| HTTP / API routes | `<paths or route files>` | public \| authenticated \| admin \| service | JSON / form / query / params | <key observation> |
| Server Actions / RPC / GraphQL | `<paths>` | <caller class> | <input validation boundary> | <key observation> |
| Webhooks & callbacks | `<paths>` | signed external caller | raw body + signature header | <replay / verification note> |
| Background jobs / queue consumers | `<paths>` | internal / async payload | job payload / DB row | <tenant-context propagation note> |
| File uploads & media handling | `<paths>` | <caller class> | multipart / signed URL / parser | <size / MIME / storage note> |
| Admin / internal / debug surfaces | `<paths>` | privileged / internal | <input shape> | <network / role gating note> |

## Trust Boundaries & Single Enforcement Points
- **Boundary 1 (<e.g., edge/middleware -> route handlers>):** <where authentication, authorization, tenant scoping, and input validation are enforced — and any bypass paths observed>
- **Boundary 2 (<e.g., app layer -> database / RLS>):** <how DB roles, service-role clients, and row-level security enforce tenancy>
- **Boundary 3 (<e.g., server -> outbound HTTP / storage / third-party APIs>):** <egress, SSRF, or webhook trust boundaries>

## Auth, Authorization & Tenancy / RLS Mechanisms
- **Authentication:** <session/JWT/OAuth mechanism, cookie flags, token verification point>
- **Authorization:** <RBAC/ABAC/ownership enforcement points, privileged/admin checks>
- **Tenancy & RLS:** <tenant identifier source, RLS policies, service-role or superuser bypass surfaces>

## Data Classification & PII Flows
| Data Class | Examples (No Real Values) | Entry & Storage Locations | Encryption / Masking / Log Handling |
| --- | --- | --- | --- |
| Credentials & secrets | API keys, signing secrets, session tokens | `<env/config/store names only>` | <how stored, rotated, excluded from logs> |
| Restricted PII / financial | email, address, tokens, payment metadata | `<tables/files/caches>` | <redaction, retention, export paths> |
| Tenant-private business data | `<domain entities>` | `<tables/buckets>` | <isolation and access-control notes> |

## External Integrations & Secret Storage Locations
*(Record variable names, secret-store paths, and file paths ONLY — NEVER secret values.)*
- `<integration name>`: `<env var name or secret manager path>` — used at `<file:line>`, rotation/scope notes

## Existing Security Controls & `docs/security-baseline.md` Gaps
- **HTTP headers, CSP & CORS:** <configured headers, directives, origins, or missing controls>
- **Rate limiting & abuse resistance:** <auth, public, upload, or webhook limits, or missing limits>
- **SAST / Sonar / dependency & secret scanning:** <configured CI checks, lockfile checks, pre-commit hooks>
- **Baseline gaps (`docs/security-baseline.md`):** <requirements in `docs/security-baseline.md` that are unverified, drifted, or absent — or note that no `docs/security-baseline.md` exists yet>
```

---

## 2. `debt-collector-report.md`

### Run Frame & Urgent Active Findings

Open `debt-collector-report.md` with the run frame, followed immediately by **Urgent Active Findings** so Critical/High active risks or exposed secrets are never buried behind medium-term hardening opportunities:

```markdown
# Security Debt Report — SDEBT-YYYYMMDD-HHMM-<scope-slug>

[Open the complete offline report](control-map.html)

## Run Frame

- **Scope:** <whole repository | specific modules, routes, workflows, or subsystems>
- **Assumptions:** <deployment model, internet exposure, tenancy model, threat assumptions>
- **Protected Constraints:** <observable UX, public API/auth contracts, data/migration invariants, and zero-downtime requirements that must hold>
- **Secret-Redaction & Defensive-Only Policy:** No raw secrets, tokens, real PII, or weaponized exploit payloads appear in this run; all evidence is redacted and restricted to defensive audit and verification.
- **Evidence Sources:** <repo instructions, `docs/security-baseline.md`, `docs/ARCHITECTURE.md`, static searches, dependency/CI/config inspection, SAST/audit outputs, scouts run>
- **What This Run Will Not Do:** <no code/config/workflow/schema/doc edits, no active exploitation against live systems, no automatic PROJ creation, no general code/test refactoring outside security scope>

## Urgent Active Findings

*(List only verified Critical/High active vulnerabilities or committed secrets requiring immediate `beerfac_bugfixing` or manual secret rotation/revocation. Redact all secret material and omit weaponized exploit scripts. If none exist, write `None observed.`)*

- **[CRITICAL|HIGH] <Short Title>** (`<file:line>`): <verified impact & preconditions> — **Immediate action:** <route to `beerfac_bugfixing` and/or manual secret rotation/revocation checklist; do NOT defer to a slow refactor>.
```

### Prioritization Rubric

Score each candidate opportunity from **1 to 5** across all seven security-calibrated dimensions (higher is always better):

| Dimension | 1 (Weakest) | 3 (Moderate) | 5 (Strongest) |
| --- | --- | --- | --- |
| **Risk reduction** | Marginal hygiene improvement | Closes a real defense-in-depth gap or localized weakness | Eliminates a high-impact boundary, privilege, injection, or supply-chain exposure |
| **Exploitability / exposure** | Requires unlikely insider access or multiple broken controls | Reachable by authenticated users or constrained untrusted input | Directly reachable from untrusted/public surfaces or CI/supply-chain triggers |
| **Blast radius** | Confined to a single user or non-sensitive local state | Affects a tenant, subsystem, or sensitive subset of data | Cross-tenant compromise, full-system takeover, or supply-chain/CI compromise |
| **Evidence & reachability confidence** | Pattern observed, reachability only partially traced | Confirmed in code/config with clear entry path and missing guard | Traced end-to-end from entry point to sink/policy with verified preconditions |
| **Verifiability** | Hard to prove without manual checks | Verifiable with targeted positive/negative security tests | Straightforward automated negative-control + positive-control tests and fitness check |
| **Effort** *(lower is better)* | Large multi-phase architectural/security migration | Medium bounded subsystem hardening | Small, tightly scoped hardening change |
| **Reversibility** *(easier is better)* | Hard or costly to roll back (e.g., live schema/token cutover) | Reversible with coordinated revert or dual-validation phase | Trivial or single-commit rollback |

Include a summary scoring table right after `## Urgent Active Findings`. Mark an opportunity `recommended` only when Wave 2 confirmed reachability (not mitigated upstream), the remediation path is safe and verifiable with both positive and negative controls, and the pipeline entry fits the risk/scope boundary. Reject findings that cannot be verified or are already mitigated upstream (record rejected items in **False Positives & Mitigated Items Rejected**).

### Opportunity Template (PRD-Ready)

Every opportunity must carry enough evidence, verification design, and story structure to enter **Execute**, **Promote -> `beerfac_tech-concept`**, **`beerfac_bugfixing`**, or **`beerfac_concept`**:

```markdown
## Opportunity <N>: <Name>

**Status:** candidate | recommended | postpone
**Category:** auth-tenancy | injection-input | secrets-crypto-pii | supply-chain-ci | infra-runtime-abuse
**Severity:** Critical | High | Medium | Low
**Confidence:** high | medium | low
**Blast radius:** single-user | cross-tenant | full-system | supply-chain
**Product behavior change:** none (behavior-preserving hardening) | yes (product/UX/contract change)
**Scope:** <modules/routes/workflows/policies>
**Effort:** small | medium | large
**Risk:** low | medium | high
**Reversibility:** easy | moderate | hard
**Recommended pipeline entry:** `beerfac_bugfixing` | `direct execute (via Execute)` | `beerfac_tech-concept (via Promote)` | `beerfac_architecture (existing PROJ)` | `beerfac_4-dev` | `beerfac_concept` | `beerfac_debt-collector_code` | `beerfac_debt-collector_tests` | `documentation owner` | `none`

### Problem & Attack Surface
<What security control is missing, bypassed, or inconsistently enforced, which trust boundary is crossed, and what risk this creates.>

### Evidence & Reachability
- `<path>:<line>`: <verified entry-to-sink or policy-gap evidence, preconditions, and redacted identifiers — NEVER raw secrets or weaponized PoCs>
- `<path>:<line>`: <corroborating config, route, middleware, migration, or workflow evidence>

### Target Security Control
<The simplest, centralized defensive control or invariant that closes the gap while preserving legitimate callers.>

### Remediation / Migration Strategy
1. <Add negative-control and positive-control regression tests proving the gap and locking legitimate behavior>
2. <Introduce or enforce the target security control at the single enforcement point>
3. <Migrate or clean up bypassed paths incrementally and add a drift-preventing fitness check>

### PRD-Ready Story & AC Draft

#### US-1: <Security hardening story title>
**Given** <current trust boundary, caller class, and legitimate workflow>
**When** <an untrusted, unauthorized, malformed, or cross-tenant request reaches the boundary — and when a legitimate caller invokes the same path>
**Then** <the unsafe request is rejected safely without leaking sensitive details>
**And** <legitimate callers continue to succeed with unchanged observable behavior>

**Acceptance Criteria:**
- [ ] AC-1: Negative — Negative-control verification — automated security test proves the unsafe/unauthorized/malformed input is blocked at `<enforcement point>`
- [ ] AC-2: Positive — Positive-control verification — automated regression test proves legitimate callers continue to succeed with unchanged contract and error semantics
- [ ] AC-3: Negative — Drift guard — automated fitness check fails if the hardened control is bypassed or removed

*(Add `US-2`, `US-3`, … when hardening cleanly separates safety net, centralized control enforcement, phased cutover/rollback, and fitness checks.)*

- **Edge Cases:** <auth expiry, missing/spoofed headers, cross-tenant IDs, partial failure, fail-closed defaults, rollback behavior>
- **Dependencies:** <internal modules, auth/DB roles, CI workflows, sibling PROJs, or `None.`>
- **Technical Requirements:** <protected invariants, fail-closed expectations, compliance/baseline constraints, fitness expectations — WHAT/WHY only, no implementation code>

### Safety Net
- **Negative-control security tests:** <tests proving unauthorized, cross-tenant, injected, forged, or abusive requests are blocked>
- **Positive-control regression tests:** <tests proving legitimate callers, valid inputs, and authorized roles remain unaffected>
- **RLS role-switched checks *(when DB/RLS is involved)*:** <verify with non-superuser application/authenticated roles — never trust `postgres` superuser results, which bypass RLS>
- **Fitness functions:** <concrete SAST, lint, CI, route-inventory, or header checks>
- **Rollback:** <how to revert safely at each phase without widening exposure>

### Success Criteria
- <Measurable risk-reduction and verification outcome>
```

### False Positives & Mitigated Items Rejected

Record Wave 1 leads that Wave 2 ruled out so future security audits do not re-investigate already-mitigated paths:

```markdown
## False Positives & Mitigated Items Rejected

| Wave 1 Lead | Location | Why Ruled Out / Upstream Mitigation Path |
| --- | --- | --- |
| <short lead title> | `<file:line>` | <exact upstream middleware, sanitizer, RLS policy, or unreachable condition at `<path:line>`> |
```

If none were rejected, write `None.` under `## False Positives & Mitigated Items Rejected`.

### Security-Baseline & Rule Candidates

Record proposed additions or updates for `docs/security-baseline.md`, `docs/review-checklist.md`, or `AGENTS.md`. Never edit those files directly during Discover:

```markdown
## Security-Baseline & Rule Candidates

- **`docs/security-baseline.md`:** <proposed baseline requirement and rationale>
- **`docs/review-checklist.md`:** <proposed recurring review check>
- **`AGENTS.md`:** <proposed durable repo rule, or omit if none>
```

If no baseline or rule additions are needed, write `None observed.` under `## Security-Baseline & Rule Candidates`.

### Sibling Hand-Offs

End `debt-collector-report.md` with two concise hand-off sections so non-security code debt and general test-suite debt are routed cleanly to sibling skills rather than inflating security opportunities:

```markdown
## Code-Debt Hand-Off

- `<path or module>`: <one-line structural/maintainability observation for `beerfac_debt-collector_code`>

## Test-Debt Hand-Off

- `<path or suite>`: <one-line general test-suite observation — slow, flaky, redundant, or missing non-security coverage — for `beerfac_debt-collector_tests`>
```

If scouts noticed no issues for either section, write `None observed.` under that heading.

---

## 3. `pipeline-input.md`

`pipeline-input.md` is the concise, actionable handoff summary for the next step. Keep it short enough to read in one glance or paste directly into the next skill.

### Recommended Next Action Rules

| Condition | Recommended Pipeline Entry | Action |
| --- | --- | --- |
| Verified Critical/High active vulnerability, broken live auth/tenancy control, or committed secret needing urgent fix (plus manual secret rotation/revocation) | `beerfac_bugfixing` | Fix immediately with `beerfac_bugfixing` (and remind the owner to rotate or revoke exposed credentials manually); do not wait for a planned hardening PROJ. |
| Small, low-risk, easily reversible behavior-preserving security hardening passing all 8 Execute criteria (single repo, disjoint files, no active Critical/High incident, no auth/RLS/service/baseline redesign, no major dependency bump, green baseline, positive+negative controls) | `direct execute (via Execute)` | Say `Execute Opportunity <N>` to run explicitly approved, model-tiered hardening packages with mandatory second-opinion security review on an isolated git worktree branch without PROJ overhead. |
| Medium/large or architectural behavior-preserving security hardening (**default** for structural security work) | `beerfac_tech-concept (via Promote)` | Confirm eligibility and hand off the selected evidence for joint concept and PRD review. |
| Existing PROJ already has approved PRDs and the security finding changes cross-cutting technical or trust-boundary decisions | `beerfac_architecture (existing PROJ)` | Feed the finding into `beerfac_architecture` for that PROJ. |
| Existing PROJ already has approved PRDs and approved architecture, and the hardening fits cleanly into wave planning | `beerfac_4-dev` | Feed the security control and verification tasks into wave planning for that PROJ. |
| Security work changes observable UX/UI, user-visible roles/permissions, privacy/deletion flows, or breaking public APIs/auth schemes, or needs product trade-off approval | `beerfac_concept` | Start `beerfac_concept` with the Concept Seed below. |
| Primary issue uncovered is non-security structural or maintainability debt | `beerfac_debt-collector_code` | Hand off via the Code-Debt Hand-Off list to `beerfac_debt-collector_code`. |
| Primary issue uncovered is general test-suite fragility, slowness, or missing non-security coverage | `beerfac_debt-collector_tests` | Hand off via the Test-Debt Hand-Off list to `beerfac_debt-collector_tests`. |
| Main gap is missing or outdated security documentation, runbooks, or `docs/security-baseline.md` alignment | `documentation owner` | Ask the documentation owner to bring security docs in sync. |
| Risk is already mitigated upstream or evidence does not justify action | `none` | Do not pursue; record the rationale in `debt-collector-report.md`. |

**Urgent active finding note:** If `debt-collector-report.md` lists any Critical/High item under `## Urgent Active Findings`, lead `pipeline-input.md` with a short `beerfac_bugfixing` hand-off block (redacted location, verified impact, positive/negative test requirement, and manual secret-rotation reminder if credentials were exposed) before presenting Template A or Template B for planned hardening work.

Use **Template A** for `direct execute (via Execute)` or `beerfac_tech-concept (via Promote)` (adjusting `Recommended Next Action` to match `Execute Opportunity <N>` or `Promote Opportunity <N>`), or **Template B** when the top recommended opportunity changes product behavior and routes to `beerfac_concept`.

### Template A — Security Hardening Seed (for Execute or Promote -> `beerfac_tech-concept`)

```markdown
# Pipeline Input — SDEBT-YYYYMMDD-HHMM-<scope-slug>

## Recommended Next Action

Promote Opportunity <N> into `beerfac_tech-concept` (or: Execute Opportunity <N> via Execute) because this is a behavior-preserving security hardening initiative with verified reachability and no product-behavior changes.
Include only the selected action and the exact run folder.

## Security Hardening Seed

- **Opportunity ID & Proposed PROJ Theme Slug:** Opportunity <N> — `<short-kebab-theme>`
- **Severity / Category / Blast Radius:** `<Severity>` / `<Category>` / `<Blast radius>`
- **Desired Security Outcome:** <what trust-boundary weakness or attack surface is closed and what invariant holds afterward>
- **Protected Behavioral Invariants:**
  - <observable UX, public API/auth contract, legitimate caller flow, or zero-downtime invariant that must not break>
- **Candidate Scope:**
  - **Include:** <routes, modules, workflows, policies>
  - **Exclude:** <explicit non-goals and untouched areas>
- **Story & AC Summary:**
  - `US-1`: <short summary + key negative-control, positive-control, and fitness ACs>
  - `US-2`: <short summary if applicable>
- **Positive & Negative Verification Requirements:**
  - **Negative control:** <unsafe/unauthorized/malformed case proven blocked>
  - **Positive control:** <legitimate caller/input case proven preserved>
- **Key Edge Cases & Dependencies:**
  - <fail-closed edge case, RLS role-switching requirement, or rollback constraint>
  - <internal/external/sibling-PROJ dependency, or `None.`>
- **Technical Constraints & Fitness Functions:**
  - <non-functional constraint, baseline requirement, or security drift check to enforce>
- **Open Security Architecture Questions:**
  - <technical design question for `beerfac_architecture` to settle, or `None.`>
- **Risks To Carry Forward:**
  - <migration, lockout, false-deny, or verification risk>
- **Source Artifacts:**
  - `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/threat-surface.md`
  - `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/debt-collector-report.md`
  - `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/adr-candidates.md`
  - `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/fitness-functions.md`
  - `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/evidence-index.md`
```

### Template B — Concept Seed (for `beerfac_concept`, when product behavior changes)

```markdown
# Pipeline Input — SDEBT-YYYYMMDD-HHMM-<scope-slug>

## Recommended Next Action

Use `beerfac_concept` next because Opportunity <N> changes observable UX/UI, user-visible roles/permissions, privacy/deletion UX, or breaking public APIs/auth schemes (or needs product-level scope/trade-off approval).

## Concept Seed

- **Desired Outcome:** <what security posture and user experience should be true after this project>
- **Problem:** <current security/privacy/access-control gap framed in user and business-risk terms>
- **Current Evidence (Redacted):**
  - `<path>:<line>`: <short verified evidence — no raw secrets or weaponized PoCs>
  - `<path>:<line>`: <short verified evidence>
- **Target State:** <plain-language description of the intended security and UX behavior>
- **Non-Goals:**
  - <what the pipeline must not expand into>
- **Protected Constraints:**
  - <backwards-compatibility, compliance, data-integrity, or deployment constraints>
- **Success Metrics:**
  - <measurable security risk-reduction and adoption/compatibility outcome>
- **Candidate Scope:**
  - **Include:** <areas in scope>
  - **Exclude:** <areas out of scope>
- **Suggested PRD Themes:**
  - <theme 1>
  - <theme 2>
- **Security Architecture Questions:**
  - <technical or trust-boundary question the pipeline should settle>
- **Risks To Carry Forward:**
  - <user disruption, migration, auth-cutover, or privacy risk>
- **Source Artifacts:**
  - `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/threat-surface.md`
  - `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/debt-collector-report.md`
  - `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/adr-candidates.md`
  - `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/fitness-functions.md`
  - `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/evidence-index.md`
```

---

## 4. `adr-candidates.md`

Record each cross-cutting or load-bearing security-architecture decision uncovered by the run (for example, centralized auth/tenancy enforcement, CSP/nonce architecture, token/session lifecycle, egress/SSRF policy, or secrets-management boundaries). If no durable decision is needed, write `No ADR candidates identified in this run.`

```markdown
# ADR Candidates — SDEBT-YYYYMMDD-HHMM-<scope-slug>

## ADR Candidate: <Title>

**Status:** proposed
**Context:** <why this security-architecture decision exists now and what threat-surface evidence triggered it>
**Decision:** <recommended security-architecture direction>
**Alternatives Considered:**
- <alternative 1 and its security/operational trade-off>
- <alternative 2 and its security/operational trade-off>
**Consequences:**
- Positive: <expected risk reduction or enforcement clarity>
- Negative: <cost, operational constraint, or migration overhead>
**Supersedes:** <existing ADR, `docs/security-baseline.md` section, or implicit convention, or `None`>
**Landing:** accepted candidates become D-<X>-<NN> entries via the checkpoint decision log, then docs/DECISIONS.md at P7 — no separate ADR files
**Related Opportunity:** Opportunity <N>
```

---

## 5. `fitness-functions.md`

Propose concrete, repeatable automated security drift guards so hardened controls do not silently regress in future PRs.

**Tooling rule (lightweight-first):** Do not invent heavy security platforms unless justified. Prefer the repository's existing test runner, linter, type checker, SAST/Sonar configuration, lockfile audit command, or a small dependency-free CI/pre-commit script; propose a dedicated new security scanner only when the repo already has a place for it or the prevented risk clearly outweighs the maintenance cost.

Draw from these categories as applicable:

- **SAST / lint sink bans** — forbid or require explicit review markers on dangerous sinks (`dangerouslySetInnerHTML`, `innerHTML`, `eval`, `new Function`, unsanitized raw SQL interpolation, unsafe shell execution).
- **Dependency advisory & lockfile CI gates** — enforce lockfile integrity and fail CI on Critical/High runtime advisories with documented exception expiry.
- **Pinned CI action SHA checks** — verify third-party CI workflow actions are pinned to immutable commit SHAs and run with least-privilege `permissions:`.
- **Secret-scanning pre-commit & CI checks** — block high-entropy tokens, private keys, and provider credential patterns before commit or merge.
- **RLS-enabled migration checks** — verify every new tenant-scoped table enables row-level security with explicit policies and role-switched test verification (never relying on `postgres` superuser).
- **Auth-guard route-inventory tests** — assert every registered route, Server Action, or RPC endpoint is explicitly classified as authenticated/authorized or deliberately allowlisted as public.
- **HTTP security-header smoke assertions** — verify CSP, HSTS, `X-Content-Type-Options`, `Referrer-Policy`, `Frame-Options`/`frame-ancestors`, and cookie flags (`HttpOnly`, `Secure`, `SameSite`) on responses.
- **PII-free log checks** — assert structured loggers and error handlers redact tokens, secrets, and restricted PII fields.

Use this entry structure:

```markdown
# Fitness Functions — SDEBT-YYYYMMDD-HHMM-<scope-slug>

## FF-<N>: <Check Name>

- **Category:** sast-sink-ban | dependency-advisory-gate | ci-action-pinning | secret-scanning | rls-migration-check | auth-route-inventory | security-header-smoke | pii-free-logs
- **Related Opportunity:** Opportunity <N>
- **Drift Prevented:** <exact security control bypass, unsafe sink, or regression this check catches>
- **Target Files / Scope:** `<paths or globs>`
- **Command / Enforcement:** `<concrete command or CI/lint/pre-commit hook>`
- **Tooling Fit:** <reuses existing runner/linter/CI, or explicit justification if new tooling is proposed>
```

---

## 6. `evidence-index.md`

Provide a compact, traceable index of everything supporting the security report. Do not dump raw transcripts, raw secrets, or full scanner logs — record report paths, commands, counts, and redacted summaries only.

```markdown
# Evidence Index — SDEBT-YYYYMMDD-HHMM-<scope-slug>

## Files Inspected
- `<path>` — <why it mattered to the threat surface or finding>

## Commands Run
- `<exact read-only audit/search/scanner command>` — <short takeaway or count>

## Audit & SAST Report Paths
- `<path to existing report or CI output, or "None">` — <scope & date; never copy raw secrets>

## Key Metrics
- <entry-point count, unguarded-route count, dependency advisory counts by severity, unpinned CI action count, RLS coverage count, rejected false-positive count>

## Scout Summaries
- **AuthN, AuthZ & Tenancy Boundary Scout:** <concise verified boundary findings and top paths>
- **Input, Injection & Output Safety Scout:** <concise validation/sink/SSRF/upload findings and top paths>
- **Secrets, Cryptography & Data Privacy Scout:** <concise redacted secret/crypto/PII findings and top paths>
- **Supply Chain, Dependencies & CI/CD Security Scout:** <concise dependency, lockfile, and workflow findings>
- **Infrastructure, Runtime Hardening & Abuse Resistance Scout:** <concise headers/CSP/CORS, rate-limit, and runtime hardening findings>
- **Exploitability, Blast-Radius & False-Positive Reviewer:** <concise reachability verdicts, blast-radius ratings, and rejected false positives>
- **Remediation & Risk Strategist:** <concise prioritization rationale, urgent bugfixing flags, and recommended pipeline entries>
- **Execution note:** <parallel subagents used | ran locally because subagents were unavailable>
```


## 7–8. Current and proposed controls

Follow the [control map guide](map.md) for the discovery graph in `control-map.json` and complete offline report in `control-map.html`. In the evidence index name the compiler and independent reviewer, coverage limits, unresolved differences and any local fallback. Reconcile the displayed counts with the mapped subset. Keep urgent handoffs in the report even if there are no planned opportunities.
