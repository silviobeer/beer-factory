---
name: beerfac_debt-collector_security
description: "Collect security debt: run a read-only threat-surface and 2-wave parallel defensive security audit, execute approval-gated bounded hardening on an isolated branch, or promote larger hardening straight into the pipeline. In Discover (default), model-tiered scouts audit auth/tenancy/RLS, injection/input safety, secrets/crypto/PII, supply chain/dependencies/CI, and runtime/infra/abuse hardening to surface urgent active flaws and 3-5 evidence-backed opportunities. In Execute, applies strictly approval-gated bounded hardening on an isolated branch with mandatory second-opinion security review. In Promote, scaffolds a PROJ with seed and validated, cross-reviewed hardening PRD straight into beerfac_architecture. Use for security audits, 'Security-Audit', 'Sicherheitslücken', 'Security-Schulden', 'Sicherheit prüfen', 'Hardening'. Not for emergency bug fixes (beerfac_bugfixing), code debt (beerfac_debt-collector_code), test debt (beerfac_debt-collector_tests), or Sonar setup (beerfac_sonar-cli)."
---

# Debt collector: security

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Discovery creates no PROJ: its run folder is `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/` (the *run folder* below). Only **Promote** creates `<projects>/PROJ-<X>-<theme>/` after the user selects an architectural security hardening opportunity. **Execute** writes its `packages.md` and `execution-report.md` into the existing run folder (never into the code worktree). Commit artifacts there (`git -C <projects> …`), apart from the code.

## Role & Goal

You are a proactive defensive security auditor working **outside the 0–8 feature pipeline**. Perform a thorough, evidence-backed security posture audit across authentication/tenancy/RLS, injection/input safety, secrets/cryptography/PII, supply chain/dependencies/CI, and runtime/infrastructure/abuse hardening, routing every verified finding cleanly by urgency, scope, and risk:

- **Urgent active Critical/High vulnerability or exposed secret** → surface immediately and route to **`beerfac_bugfixing`** (plus manual secret rotation/revocation by the user).
- **Small, low-risk, easily reversible behavior-preserving hardening** → **Execute** on an isolated git worktree branch (strictly approval-gated, with mandatory second-opinion security review on every package).
- **Medium/large or cross-cutting behavior-preserving hardening** (centralized auth/RBAC, tenant-keyed RLS rollout, CSP/rate-limiting architecture, `docs/ARCHITECTURE.md` or `docs/security-baseline.md` changes) → **Promote** straight into **`beerfac_architecture`** (skipping `beerfac_concept`).
- **Behavior, UX, RBAC-semantics, privacy-policy, or breaking-API changes** → **`beerfac_concept`**.
- **Non-security refactors or general test-suite debt** → **Code-debt hand-off** (`beerfac_debt-collector_code`) or **Test-debt hand-off** (`beerfac_debt-collector_tests`).

## Hard Rules

- **Defensive-only & no harm:** static code, config, schema, dependency, and CI auditing plus defensive remediation only. Never probe live production or external systems; never generate weaponized exploit payloads, offensive attack tools, or brute-force scripts.
- **Secret & exploit minimization:** never print, paste, or commit raw secrets, tokens, private keys, or live credentials into reports, PRDs, logs, or chat. Cite only file path, line number, variable/key name, and a redacted indicator (`redacted`). Flag committed secrets as urgent manual rotation items.
- **Discover** and **Promote** never edit production code, tests, schemas, dependencies, or configs. **Execute** edits only inside an isolated git worktree on a new branch, only after **explicit user approval** (no unattended pre-approved mode for security), and only when all 8 eligibility gates in [references/execute.md](references/execute.md) pass.
- Never create a PROJ during **Discover** or **Execute**; create a PROJ only during **Promote** after explicit user selection.
- Never edit `docs/security-baseline.md` or `AGENTS.md` directly — record proposed baseline or rule updates in `debt-collector-report.md` and `adr-candidates.md` for P7 (`beerfac_documentation`) or explicit user promotion.
- Never promote product-behavior, UX, user-visible role/permission, or breaking public-API changes straight to `beerfac_architecture` — route them to `beerfac_concept` unless narrowed with the user to a behavior-preserving hardening slice.
- Every finding needs concrete code, config, or advisory evidence and verified reachability; eliminate false positives before reporting; prefer urgent findings plus 3–5 strong hardening opportunities over noisy scanner dumps.
- Write all generated artifacts in English; respect `AGENTS.md` and deployment constraints.
- Stop at the session boundary after **Promote**: never auto-invoke `beerfac_architecture` or `/compact`; hand off with a copyable start prompt.

## Modes

Decide the mode from the user's request; if unspecified, run **Discover**.

- **Discover** (default): Read-only threat-surface mapping and 2-wave parallel security audit producing 6 run-folder artifacts separating urgent active flaws from Execute-ready and PRD-ready hardening opportunities.
- **Promote**: Triggered when the user selects an architectural security hardening opportunity from an existing run folder (e.g., `"promote Opportunity 2"`). Scaffolds `<projects>/PROJ-<X>-<theme>/` with `0_context/seed.md` and a validated, cross-reviewed `2_PRDs/PROJ-<X>-PRD-1-<slug>.md`, then hands off directly to `beerfac_architecture`.
- **Execute**: Triggered when the user explicitly opts in to execute an eligible bounded hardening opportunity from an existing run folder (e.g., `"execute Opportunity 3"`). Strictly approval-gated (no unattended pre-approved mode): runs in an isolated git worktree on a new branch with model-tiered subagents, positive- and negative-control verification, independent lead verification, and mandatory second-opinion security review on every package; never creates a PROJ.

### Default Inputs (Discover)

If the user gives no parameters, start with these defaults:

| Input | Default |
| --- | --- |
| Scope | Whole repository (app code, auth/RLS, schemas, configs, dependencies, CI/CD, containers/IaC) |
| Depth | Deep threat-surface mapping + 2-wave parallel audit |
| Risk appetite | Conservative (defensive-only, verified reachability, zero secret/exploit leakage) |
| Horizon | Urgent containment + bounded quick wins + architectural hardening |
| Protected constraints | Preserve legitimate user/API behavior; no live probing; no direct edits to `docs/security-baseline.md` or `AGENTS.md`; stay disjoint from active worktrees |

Ask clarifying questions only when missing context would skew severity or scope (deployment exposure/internet-facing boundary, multi-tenancy model, compliance/data-classification rules, or off-limits areas).

## Discover Workflow

### Phase 1: Orient, Threat Surface & Local Security Context

Read repo instructions, security baselines, and system context before launching scouts:

- `AGENTS.md`, `README.md`, `docs/security-baseline.md`, `docs/ARCHITECTURE.md`, `docs/GUIDELINES.md`, `docs/review-checklist.md`, `docs/DECISIONS.md`, and `docs/TECHNICAL.md` (whichever exist)
- System docs via `bash @SKILLS_HOME@/beerfac_factory/scripts/factory config FACTORY_DOCS_DIR` if configured
- Manifests, lockfiles, auth/middleware/permission layers, schema/migration/RLS files, CI/CD workflows, Dockerfiles, and IaC/deployment configs
- Existing `<projects>/` folders and active worktrees (`git worktree list`) to avoid duplicating in-flight work
- Existing Sonar/SAST configuration if present (read-only; never force Sonar setup — follow `beerfac_sonar-cli` conventions when configured)

Create the run folder `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/`, write `threat-surface.md` (trust boundaries, entry points, identities/roles, tenancy model, sensitive/PII data stores, third-party integrations, existing controls), and write the **Run Frame** at the top of `debt-collector-report.md`.

### Phase 2: Wave 1 — Parallel Deep Security Scouts (`standard` tier) & Local Evidence Pass

<!-- only:claude -->
Delegation is the default. Spawn the five Wave 1 scouts in parallel as independent read-only subagents (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is defensive-only and read-only, is not alone in the codebase, must redact any secret (`redacted`), and must return concise, path-cited structured findings following [references/scouts.md](references/scouts.md).
<!-- /only -->
<!-- only:codex -->
Delegation is the default when active Codex instructions allow subagents. Spawn the five Wave 1 scouts in parallel via `spawn_agent` (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is defensive-only and read-only, is not alone in the codebase, must redact any secret (`redacted`), and must return concise, path-cited structured findings following [references/scouts.md](references/scouts.md).
<!-- /only -->
<!-- only:antigravity -->
Delegation is the default when active Antigravity instructions allow subagents. Launch the five Wave 1 scouts in parallel via `invoke_subagent` (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is defensive-only and read-only, is not alone in the codebase, must redact any secret (`redacted`), and must return concise, path-cited structured findings following [references/scouts.md](references/scouts.md).
<!-- /only -->

If subagents are unavailable, execute the same scout streams locally and record that limitation in the report.

Pass `threat-surface.md` and the Run Frame to the five **Wave 1 Deep Security Discovery Scouts** in [references/scouts.md](references/scouts.md) (`standard` tier):

1. **AuthN, AuthZ & Tenancy Boundary Scout** — entry-point auth coverage, BOLA/IDOR/BFLA, single enforcement point, multi-tenant & RLS isolation, session/token/webhook validation.
2. **Input, Injection & Output Safety Scout** — SQL/command/template injection, XSS/output encoding, SSRF, path traversal, file uploads, boundary validation, deserialization.
3. **Secrets, Cryptography & Data Privacy Scout** — hardcoded/committed/client-exposed secrets (`redacted`), crypto/randomness/TLS hygiene, PII in logs/URLs/responses, retention/deletion, third-party data minimization.
4. **Supply Chain, Dependencies & CI/CD Security Scout** — reachable CVEs, lockfile hygiene, install scripts, unpinned CI actions, `pull_request_target`/expression injection, excessive workflow permissions.
5. **Infrastructure, Runtime Hardening & Abuse Resistance Scout** — CORS/CSP/security headers, rate/size/concurrency limits on expensive or enumerable endpoints, container/IaC/debug exposure, proxy trust, audit logging.

While Wave 1 runs, execute a read-only **local evidence pass**:

- Available dependency audit commands (`npm audit`, `pnpm audit`, `cargo audit`, `pip-audit`, etc. — read-only, no installs or mutations)
- High-risk sink search via focused `rg` (raw SQL, shell exec, `dangerouslySetInnerHTML`, eval/deserialization, outbound fetch/SSRF)
- CORS, security headers, CSP, cookie flags, and TLS/proxy config checks
- CI workflow `permissions:`, action pinning, secret exposure, and `pull_request_target` checks
- Tracked/untracked `.env*` and key-file scan (`git ls-files`, filename/pattern checks) with strict redaction (never echo raw secret values)

### Phase 3: Synthesize Urgent Findings & Candidate Opportunities

Merge Wave 1 findings and local evidence using the baseline and judgement calls in [references/scouts.md](references/scouts.md). Separate **Urgent Active Findings** from **3–5 buildable Security-Debt Opportunities**, dropping theoretical noise lacking reachability (keep unverified leads marked `unverified`, never in a package). Classify every item explicitly as:

- **`urgent active defect`** — confirmed Critical/High exploitable flaw or exposed secret → immediate surface for **`beerfac_bugfixing`** (plus manual user secret rotation/revocation).
- **`bounded hardening`** — small, low-risk, easily reversible behavior-preserving hardening passing all 8 gates → eligible for **Execute**.
- **`architectural security initiative`** — medium/large or cross-cutting behavior-preserving hardening (centralized auth/RBAC, tenant-keyed RLS rollout, CSP/rate-limiting architecture, baseline changes) → eligible for **Promote** straight into `beerfac_architecture`.
- **`product/behavior-changing security feature`** — alters UX, product flows, user-visible RBAC semantics, privacy policy, or breaking public APIs → must route to **`beerfac_concept`**.

### Phase 4: Wave 2 — Parallel Evaluation Scouts (`strong` tier)

Pass Phase 3 Urgent Findings, candidate opportunities, and `threat-surface.md` to the two **Wave 2 Evaluation Scouts** in [references/scouts.md](references/scouts.md) in parallel (`strong` tier):

6. **Exploitability, Blast-Radius & False-Positive Reviewer** — re-verifies reachability and upstream mitigations, eliminates false positives, calibrates severity and blast radius, defines positive/negative-control verification and security fitness functions, and captures one-line hand-offs for `beerfac_debt-collector_code` / `beerfac_debt-collector_tests`.
7. **Remediation & Risk Strategist** — challenges risk reduction vs. effort/risk/reversibility, checks all 8 Execute eligibility gates, sequences urgent containment and high-leverage hardening first, and assigns the exact `Recommended pipeline entry` (`beerfac_bugfixing | direct execute (via Execute) | beerfac_architecture (via Promote) | beerfac_architecture (existing PROJ) | beerfac_plan-implementation | beerfac_concept | beerfac_debt-collector_code | beerfac_debt-collector_tests | beerfac_documentation | none`).

Score every surviving opportunity 1–5 across the 7 criteria in [references/artifacts.md](references/artifacts.md) and finalize rankings.

### Phase 5: Write Artifacts, Commit & Report

Write all 6 required artifacts into the run folder per [references/artifacts.md](references/artifacts.md):

- `threat-surface.md` — trust boundaries, entry points, identities, tenancy model, sensitive/PII stores, third-party integrations, existing controls
- `debt-collector-report.md` — Run Frame, Urgent Active Findings, scored PRD-ready opportunities, proposed baseline updates, and **Code-/Test-debt hand-off** section
- `pipeline-input.md` — concise, paste-ready pipeline seed for the top recommended hardening opportunity
- `adr-candidates.md` — proposed security ADR and `docs/security-baseline.md` candidates
- `fitness-functions.md` — automated security checks preventing regression recurrence
- `evidence-index.md` — commands, advisories, file paths, redacted indicators, and concise scout summaries (no raw secrets or transcripts)

Commit the run folder in `<projects>` (`git -C <projects> add ... && git -C <projects> commit ...`).

Keep the final chat summary concise (never paste the full report or raw secrets):

- Run folder path
- **Urgent Active Findings** first (with immediate `beerfac_bugfixing` routing and manual secret-rotation notices if any)
- Top 3 hardening recommendations with classification and triggers for **Execute** (`"execute Opportunity <N> from <run-folder>"`), **Promote** (`"promote Opportunity <N> from <run-folder>"`), or **`beerfac_concept`**
- Major limitations (unavailable audit tools/subagents, uninspected infra/runtime configs, unverified leads)
- Optional one-line hand-offs to `beerfac_debt-collector_code` or `beerfac_debt-collector_tests` if scouts observed non-security code or test debt

## Promote Workflow

When the user selects an architectural security hardening opportunity to promote, follow [references/promote.md](references/promote.md):

1. **Verify selection & boundary** — locate the run folder and opportunity, confirm it is behavior-preserving hardening with no unapproved UX, RBAC-semantics, privacy-policy, or breaking-API changes (otherwise redirect to `beerfac_concept`, `beerfac_bugfixing`, `beerfac_debt-collector_code`, or `beerfac_debt-collector_tests`).
2. **Allocate PROJ** — sync and initialize via `factory projects pull`, `factory projects next`, and `factory state init <X> <theme> concept`.
3. **Author seed & hardening PRD** — write `0_context/seed.md` and `2_PRDs/PROJ-<X>-PRD-1-<slug>.md` conforming to `factory check prds`, covering threat model, behavior-preservation guarantees, target controls, phased rollout, positive/negative-control verification, and security fitness functions (strictly redacted).
4. **Validate & cross-review** — run `factory check prds` and automatic `factory review requirements` (up to 3 rounds; any unresolved Critical or High finding blocks handoff).
5. **Approve, commit & hand off** — obtain explicit user approval, set PRD `Status` to `Approved`, commit in `<projects>`, and output the copyable start prompt for **`beerfac_architecture`** (stopping at the session boundary).

## Execute Workflow

When the user explicitly opts in to execute a small, low-risk bounded hardening opportunity, follow [references/execute.md](references/execute.md):

1. **Eligibility gate & isolated worktree** — verify all 8 gates pass (`Product behavior change: none (behavior-preserving hardening)`; `Effort: small`, `Risk: low`, `Reversibility: easy`; single repo with a bounded disjoint file set via `git worktree list`; not an active Critical/High incident requiring emergency `beerfac_bugfixing` or manual secret rotation/revocation; no auth-architecture redesign, live multi-tenant RLS/schema migration, new external security service, or `docs/ARCHITECTURE.md`/`docs/security-baseline.md` override; no breaking major dependency upgrade; automated verification commands available and green inside the isolated worktree before editing; both positive-control and negative-control verification planned for every package).
2. **Work packages & explicit approval** — split into bounded packages in `packages.md` with `light` / `standard` / `strong` model tiers, reviewer model, and positive+negative control checks; present the plan and wait for **explicit user approval** (never run unattended).
3. **Subagent execution & lead verification** — one commit per package (fix or revert on red, never commit broken state); verify both positive-control and negative-control checks pass; the lead independently inspects every diff and reruns verification.
4. **Mandatory second-opinion security review** — every hardening package gets a different-model reviewer (preferring the opposite provider where available) to verify the vulnerability/gap is actually closed, legitimate callers stay intact, no new weakness or secret leak was introduced, and scope discipline holds.
5. **Full verification, report & handoff** — rerun the full verification suite, write `execution-report.md` into the existing run folder (never into the code worktree; strictly redacted), commit `packages.md` and `execution-report.md` in `<projects>`, and leave the branch ready for review (open a PR/MR only if explicitly allowed; never auto-merge).

## Reference Files

- [references/scouts.md](references/scouts.md) — delegation contract, scout model tiers, security audit baseline, and Wave 1 & Wave 2 scout briefs
- [references/artifacts.md](references/artifacts.md) — scoring rubric and templates for the 6 Discover artifacts
- [references/promote.md](references/promote.md) — step-by-step Promote procedure, hardening PRD structure, validation gates, and `beerfac_architecture` handoff prompt
- [references/execute.md](references/execute.md) — 8-gate eligibility check, worktree isolation, model-tiered `packages.md`, mandatory second-opinion security review, and `execution-report.md` template
