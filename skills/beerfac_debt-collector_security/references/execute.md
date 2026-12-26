# Debt Collector: Security — Execute Mode

Execute runs a user-selected, **small, low-risk, behavior-preserving security hardening** opportunity directly from `<projects>/_debt-collector-security/SDEBT-.../` on an isolated git worktree branch — **without creating a PROJ**.

Trigger Execute **only** when the user explicitly asks to execute an opportunity from an existing run folder (for example, `"execute Opportunity 3"`). **There is no unattended or pre-approved mode:** every Execute run requires explicit user approval of the work-package plan before any code edit happens. Never use Execute to bypass the pipeline for urgent active incidents, architectural security changes, or behavior-changing work.

**Hard rules in Execute Mode:**
- Create **no PROJ** and never touch `state.json`.
- Enforce all 8 hard eligibility criteria in Step 1 strictly; if **any** criterion fails, stop immediately and route to `beerfac_bugfixing`, **Promote → `beerfac_tech-concept`**, or **`beerfac_concept`**.
- Never edit the main checkout or another active worktree. All code, config, and test edits happen on a newly created isolated git worktree branch.
- Write all execution notes and reports (`packages.md`, `execution-report.md`) inside `<projects>/_debt-collector-security/SDEBT-.../`, **never** inside the code worktree.
- Never spawn an editing worker before the user explicitly approves the work-package plan (no silent or pre-approved execution).
- Every hardening package must include both **positive-control** and **negative-control** verification, and every package must pass a **mandatory second-opinion security review** on a different model.
- Never weaken, skip, or delete existing tests or assertions to make verification pass.
- Never print, log, or commit raw secrets, tokens, real PII, or weaponized exploit payloads.
- Never merge automatically; open a PR/MR **only** if the user explicitly asked for one.
- Write `packages.md` and `execution-report.md` in English.

---

## Step 1 — Hard Eligibility Gate & Active-Worktree Check

1. Locate the target run folder under `<projects>/_debt-collector-security/SDEBT-.../`. If multiple runs exist and the user did not name one, list them and ask which run to execute from.
2. Read the run folder's source artifacts:
   - `debt-collector-report.md`
   - `threat-surface.md`
   - `fitness-functions.md`
   - `evidence-index.md`
3. Verify that **all 8 hard eligibility criteria** pass for the selected opportunity:
   1. `Product behavior change: none (behavior-preserving hardening)` — no UX/UI flow change, no breaking public API or auth-scheme change
   2. `Effort: small`, `Risk: low`, and `Reversibility: easy`
   3. Single repository with a bounded, disjoint file set (disjoint from active worktrees/branches via `git worktree list`)
   4. Not an active Critical/High incident requiring emergency `beerfac_bugfixing` or manual secret rotation/revocation
   5. No auth-architecture redesign, no multi-tenant RLS/schema migration across live data, no new external security service, and no `docs/ARCHITECTURE.md` or `docs/security-baseline.md` baseline override
   6. No breaking major dependency upgrade
   7. Automated verification commands (tests, typecheck, lint, build) are available in the repo (verified green inside the isolated worktree before editing)
   8. Every hardening package includes both positive-control and negative-control verification (proving the tightened control blocks the unsafe case while preserving legitimate callers)
4. **Hard stop on any failure:** If **any** of the 8 criteria fails, stop immediately before creating a worktree or drafting packages. State which criterion failed and route the opportunity to:
   - **`beerfac_bugfixing`** when it is an active Critical/High incident or exposed secret needing immediate remediation (plus manual rotation/revocation),
   - **Promote → `beerfac_tech-concept`** when it is a behavior-preserving hardening initiative that exceeds Execute bounds (medium/large effort, moderate/high risk, auth/RLS/service/baseline design, or major dependency migration), or
   - **`beerfac_concept`** when it changes observable UX/UI, user-visible roles/permissions, privacy flows, or breaking public API/auth contracts.
5. Check active branches and worktrees (`git worktree list`) so this execution stays completely disjoint from any in-flight PROJ or parallel work. If target files overlap with an active worktree or in-flight branch, warn the user and stop rather than colliding with ongoing work.

---

## Step 2 — Worktree Isolation & Clean Baseline

1. Create an isolated git worktree on a new branch cut from the default branch (`chore/security-debt-<YYYYMMDD>-<slug>`). Never edit the main checkout or another active worktree:

```bash
git worktree add -b chore/security-debt-<YYYYMMDD>-<slug> <worktree-path> <default-branch>
```

2. Keep all execution working notes and reports (`packages.md`, `execution-report.md`) inside the existing run folder `<projects>/_debt-collector-security/SDEBT-.../`, **never** inside `<worktree-path>`.
3. Run the repository's verification commands (build, typecheck, lint, and relevant test suites) once inside the clean worktree and record the exact commands and baseline pass/fail counts.
4. **Green-baseline gate:** If the clean baseline is already red on touched areas (or on repo-wide build, typecheck, or lint), stop immediately, remove the unused worktree and branch (`git worktree remove <worktree-path>` and `git branch -D chore/security-debt-<YYYYMMDD>-<slug>`), and report the pre-existing failure instead of hardening on a broken baseline.

---

## Step 3 — Work Packages, Model Tiers & Mandatory Explicit Approval

### 3a. Package Format (`<run-folder>/packages.md`)

Split the selected opportunity into **1–4 surgical, independently revertable work packages** and write them to `<run-folder>/packages.md` in execution order (`SP-01`..`SP-04`). Each package covers one security control area and one hardening action, with exclusive file ownership, explicit positive-control and negative-control verification, an assigned model tier, and mandatory second-opinion security review. Keep each package small enough to review thoroughly and revert cleanly without losing sibling packages.

```markdown
## SP-01: <Short imperative package title>
- **Action:** pin-ci-action | restrict-ci-permissions | harden-headers-cookies | add-input-bound | fix-crypto-random | redact-pii-log | patch-minor-advisory | add-security-guard | add-fitness-check
- **Area:** <module, route, config, or workflow>
- **Opportunity:** Opportunity <N>
- **Files owned:** `<path-1>`, `<path-2>` *(exclusive write scope)*
- **Change:** <concrete behavior-preserving security hardening edit>
- **Positive & negative controls:** <negative control proving unsafe/unauthorized/malformed case is blocked; positive control proving legitimate callers continue to succeed>
- **Risk:** low (<what could regress and why it stays bounded>)
- **Verification:** `<exact build/typecheck/lint/test/security-check command(s)>`
- **Model tier:** light | standard | strong — <one-line rationale>
- **Second-opinion review:** required (mandatory for all security packages)
- **Reviewer model:** `<different model / opposite provider>`
- **Depends on:** none | SP-01
```

### 3b. Model Tier Rules

Assign the lowest tier that can complete the package reliably without compromising security judgment: lean up whenever subtle bypass paths, parsing edge cases, or permission semantics are involved.

| Tier | Typical security hardening packages |
| --- | --- |
| `light` | Mechanical, low-judgment hardening with immediate deterministic proof: pinning CI action SHAs, restricting CI workflow `permissions:`, redacting a logged PII field, adding a straightforward static lint rule |
| `standard` | Localized control hardening with moderate logic: hardening HTTP headers or cookie flags, adding strict input/payload bounds, replacing `Math.random` with a CSPRNG, switching to constant-time HMAC comparison, applying a backwards-compatible minor advisory patch with regression tests |
| `strong` | Subtle boundary or policy hardening where bypasses or caller regressions could hide: tightening auth/permission guards, adding SSRF allowlists or path-traversal containment, hardening concurrency/idempotency guards, or tightening RLS/SQL grants |

<!-- only:claude -->
Pass the tier as the subagent's `model`: `light` `haiku`, `standard` `sonnet`, `strong` `opus` (or the strongest model the session offers).
<!-- /only -->
<!-- only:codex -->
Spawn the worker on the matching model the session offers: `light` the smallest/fastest model, `standard` the default model, `strong` the strongest model with high reasoning effort.
<!-- /only -->
<!-- only:antigravity -->
Start the worker subagent on the matching model: `light` `flash`, `standard` `inherit`, `strong` `pro` (or the strongest model the session offers).
<!-- /only -->

### 3c. Mandatory Explicit User Approval Gate

Present a concise package table in chat, linking the refreshed HTML (or `packages.md` for Markdown-only runs):

```markdown
| id | action | files | controls (neg / pos) | risk | model tier | reviewer | verification |
| --- | --- | --- | --- | --- | --- | --- | --- |
| SP-01 | <action> | `<paths>` | <neg / pos summary> | low | light | required | `<cmd>` |
```

**Wait for explicit user approval** (all packages, a chosen subset, or requested adjustments) before spawning any editing worker. **Never** run security hardening edits unattended or pre-approved.

---

## Step 4 — Subagent Execution, Lead Verification & Mandatory Second-Opinion Security Review

### 4a. Dispatch Approved Packages

Run approved packages sequentially by default, or in parallel **only** when their `Files owned` lists are strictly disjoint and no package depends on another. Dispatch each worker on the model tier assigned in Step 3 using the brief below.

### 4b. Worker Brief Template

```text
You are executing one small, behavior-preserving security hardening package in worktree <worktree-path> on branch <branch>.

Package:
<full SP-xx package block from packages.md>

Exact file ownership (edit ONLY these files):
- <path-1>
- <path-2>

Verification commands:
- <exact command(s)>

Hard rules:
- Behavior-preserving hardening only: legitimate callers, public contracts, and non-security behavior must remain unchanged.
- Include both negative-control verification (proving the tightened control blocks the unsafe/unauthorized/malformed case) and positive-control verification (proving legitimate callers still succeed).
- Never weaken, skip, or delete existing tests or assertions to make verification pass.
- Never print, log, or commit raw secrets, credentials, tokens, real PII, or weaponized exploit payloads.
- Make no out-of-scope edits and leave no untracked notes or temporary files in the worktree.
- Run every verification command before finishing; a red result means fix within scope or revert all changes — never commit a red package.
- Create one git commit for this package whose message describes what security control changed and why, so it can be reverted independently.

Return:
- Commit SHA (or "reverted" with reason)
- Files changed and `git diff --stat`
- Negative-control and positive-control verification output (tail)
- Anything uncertain, edge cases checked, or follow-up security risks noticed
```

### 4c. Lead Verification After Every Worker

Never trust a worker's summary alone. After every worker finishes:

1. Inspect `git diff --stat` and read the actual diff hunks of the package commit line by line.
2. Confirm strict file ownership (no out-of-scope files modified, no raw secrets introduced, and no temporary artifacts left in `<worktree-path>`).
3. Re-run the package's verification commands yourself inside `<worktree-path>`, confirming both negative-control and positive-control tests pass.
   - If the package touches database grants, queries, or RLS policies, verify with a **role-switched non-superuser role** (never trust `postgres` superuser results, which bypass RLS).
4. Red means fix cleanly or revert the package commit immediately — never keep a broken package or carry failures into the next package.

### 4d. Mandatory Second-Opinion Security Review (Every Package)

**Every single security package (`SP-01`..`SP-04`, regardless of tier)** must receive a **second-opinion security review** before proceeding:

- Launch a **read-only reviewer subagent** on a **different model** from the worker (at least `standard`; `strong` for `strong` packages or auth/SSRF/path/RLS changes). Prefer the opposite provider
<!-- only:claude,codex -->
(Claude ↔ Codex) for diversity of judgment, and record the reviewer model in `packages.md` and `execution-report.md`.
<!-- /only -->
<!-- only:antigravity -->
(a Claude ↔ a Gemini model, where the session offers both) for diversity of judgment, and record the reviewer model in `packages.md` and `execution-report.md`.
<!-- /only -->
- Provide the reviewer with the `SP-xx` package block, protected invariants from `debt-collector-report.md`, relevant trust-boundary context from `threat-surface.md`, and the exact commit diff (`git show <sha>`).
- Instruct the reviewer specifically to audit:
  1. **Bypasses or incomplete edge cases** in the tightened control (encoding, alternate paths, case/path normalization, header spoofing, fail-open fallbacks)
  2. **Unintended breakage of legitimate callers** (contract shifts, false denies, missing valid inputs, error-handling regressions)
  3. **Secret or PII leakage** (in diffs, error responses, test fixtures, or logs)
  4. **Positive + negative control proof strength** (whether the tests genuinely prove the unsafe case is blocked and legitimate callers succeed, without tautological mocks or superuser RLS bypasses)
- Record the reviewer model in `packages.md` and `execution-report.md`, and record the verdict in `execution-report.md`. If the reviewer identifies any real issue, fix and re-verify (with a follow-up check) or revert the package before continuing.

---

## Step 5 — Final Verification, Report & Branch Handoff

1. **Final verification:** Re-run the full verification suite inside `<worktree-path>` (build, typecheck, lint, tests, positive/negative security checks, plus any new security fitness function added by the packages) and compare every result against the Step 2 baseline. All numbers in the report must come from runs you executed yourself.
2. **Write `<run-folder>/execution-report.md`** (with zero raw secrets or exploit scripts):

```markdown
# Security Debt Execution Report — <run-id>

- **Opportunity Executed:** Opportunity <N> — <Name>
- **Date:** <YYYY-MM-DD>
- **Branch:** `<branch>`
- **Worktree:** `<worktree-path>`
- **Base Commit:** `<base-sha>`

## Baseline vs. After Checks

| Check | Command | Baseline | After | Status |
| --- | --- | --- | --- | --- |
| Build | `<cmd>` | <pass/count> | <pass/count> | pass |
| Typecheck | `<cmd>` | <pass/count> | <pass/count> | pass |
| Lint | `<cmd>` | <pass/count> | <pass/count> | pass |
| Tests (incl. pos/neg controls) | `<cmd>` | <pass/fail/skip> | <pass/fail/skip> | pass |
| Security fitness check *(if added)* | `<cmd>` | n/a | <pass> | pass |

## Package Outcomes

| Package | Title | Status | Commit | Model Tier | Reviewer Verdict |
| --- | --- | --- | --- | --- | --- |
| SP-01 | <title> | done \| reverted \| skipped | `<sha>` | light \| standard \| strong | n/a \| pass \| fixed-after-review \| reverted (<reviewer model>) |

## Manual Security Follow-Ups
- <human-only operational follow-up such as secret rotation, env/config rollout, or CI secret updates — never raw values — or `None.`>

## Decisions Made
- <scoped judgment call made during execution or second-opinion review reconciliation, or `None.`>

## Deferred / Out-of-Scope Items
- <out-of-scope observations, deferred packages, or follow-ups for Discover/Promote/`beerfac_bugfixing`, or `None.`>
```

3. **Commit the updated run folder in `<projects>`:**

```bash
run="_debt-collector-security/<run-id>"
files=("$run/packages.md" "$run/execution-report.md")
if [ -f "<projects>/$run/control-map.json" ]; then
  files+=("$run/control-map.html")
fi
git -C "<projects>" add -- "${files[@]}" &&
  git -C "<projects>" commit -m "docs(debt-collector-security): record execution report for <run-id>" -- "${files[@]}"
```

4. **Branch handoff:**
   - Leave the isolated branch ready for review (open a PR/MR **only** if the user explicitly asked for one; **never** merge automatically).
   - Print a concise chat summary with:
     - Branch name and worktree path
     - Commits created (one per package)
     - Baseline vs. after verification status (including positive/negative controls)
     - Second-opinion reviewer verdict(s) and reviewer model(s)
     - Any manual security follow-ups
     - Path to the updated `control-map.html` (or `execution-report.md` for Markdown-only runs)
