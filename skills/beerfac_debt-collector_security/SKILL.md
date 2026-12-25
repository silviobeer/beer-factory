---
name: beerfac_debt-collector_security
description: "Report current and proposed controls in a complete offline HTML review. Prioritize hardening and route urgent findings. Execute only approved bounded changes."
---

# Assess security debt

Use a defensive static audit to separate urgent defects from planned hardening. For a single reported defect, use `beerfac_bugfixing`. For feature verification, stay in `beerfac_4-dev`.

**Primary report.** Open `control-map.html` for the complete offline review. Retain Markdown and JSON as sources for follow-up work. Redact every source before rendering. Keep the report local and never publish or share it externally.

**Projects folder.** Resolve `<projects>` with `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo). Store English records in `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/`. Keep run records separate from code. No mode creates a PROJ or edits project state.

## Choose one mode

| Request | Action |
|---|---|
| Audit or unspecified | **Discover** by default. Read the target repository and write only the eight run artifacts. |
| Execute a selected opportunity | **Execute** only after eligibility checks and explicit package approval. |
| Promote a selected opportunity | **Promote** read-only. Hand off to `beerfac_tech-concept` for project allocation and joint review. |

For Execute or Promote, resolve the exact run and opportunity IDs. Ask if ambiguous. Recheck the cited evidence against the current revision. If it no longer supports the recommendation, stop and explain what changed.

## Protect the repository and its users

- **Surface urgent findings immediately.** Route verified active Critical/High flaws and exposed or committed secrets to `beerfac_bugfixing`. Tell the owner to revoke or rotate exposed credentials manually. Never execute or promote these findings, rotate credentials or rewrite history.
- **Keep evidence local and redacted.** Never probe live or external systems, build exploits or run brute-force tools. Never copy secrets, cookies, credentials, PII or tenant data into commands, logs, prompts, reports or chat. Cite only path, line, key name and `redacted` for sensitive values.
- **Preserve existing contracts.** Route changes to UX, role semantics, privacy policy or public API behavior to `beerfac_concept`. Send unrelated refactors to `beerfac_debt-collector_code` and general test debt to `beerfac_debt-collector_tests`.
- **Keep curated rules read-only.** Propose changes to `AGENTS.md`, `docs/security-baseline.md` or other baseline documents in the report and ADR candidates. Respect repository instructions and deployment constraints.

## Discover

### 1. Establish scope

Default to the whole repository. Ask only if exposure, tenancy, data classification or exclusions would change scope or severity. Check the following before assigning work.

- `AGENTS.md`, `README.md`, `docs/security-baseline.md`, `docs/ARCHITECTURE.md`, `docs/GUIDELINES.md`, `docs/review-checklist.md`, `docs/DECISIONS.md`, and `docs/TECHNICAL.md` (whichever exist)
- System docs via `bash @SKILLS_HOME@/beerfac_factory/scripts/factory config FACTORY_DOCS_DIR` if configured
- Manifests, lockfiles, auth/middleware/permission layers, schema/migration/RLS files, CI/CD workflows, Dockerfiles, and IaC/deployment configs
- Existing `<projects>/` folders and active worktrees (`git worktree list`) to avoid duplicating in-flight work
- Existing Sonar/SAST configuration if present (read-only; never force Sonar setup — follow `beerfac_sonar-cli` conventions when configured)

Choose a fresh run ID without overwriting any previous run. Create the run folder `<projects>/_debt-collector-security/SDEBT-YYYYMMDD-HHMM-<scope-slug>/`, write `threat-surface.md` (trust boundaries, entry points, identities/roles, tenancy model, sensitive/PII data stores, third-party integrations, existing controls), and write the **Run Frame** at the top of `debt-collector-report.md`.

Record the repository revision and exclusions in the Run Frame.

### 2. Gather and challenge evidence

Follow [discovery and evaluation](references/discovery.md) and the [scout briefs](references/scouts.md). Run the first read-only wave alongside local checks. Consolidate overlaps and verify reachability against actual controls. Skip unchanged known debt unless urgent. Record unavailable checks and unverified leads separately.

Have the second wave challenge impact, scope, reversibility and verification. Record dissent. Prefer three to five strong opportunities, fewer or none if the evidence is weak. Never turn an unverified lead into a package.

### 3. Record and report

Follow the [scoring rules and six Markdown templates](references/artifacts.md). Complete `threat-surface.md` and `debt-collector-report.md`. Write `pipeline-input.md`, `adr-candidates.md`, `fitness-functions.md` and `evidence-index.md`. If no opportunity qualifies, state why and omit the seed.

Follow the [offline control map guide](references/map.md). Use read-only subagents to compile documented control evidence and independently review the result. The lead writes `control-map.json` and runs `bash @SKILLS_HOME@/beerfac_factory/scripts/factory render debt-security <run-folder>` to generate `control-map.html`. Keep urgent items out of the graph and JSON. Show the redacted urgent handoff first in the local report. Have an independent read-only subagent check both views and every embedded section against its source. Resolve discrepancies and check redaction across all eight files before committing only the run folder with `git -C <projects>`.

Report urgent findings first, then the run path and direct HTML link, up to three recommendations, limitations and relevant handoffs. Give the exact next action for each eligible opportunity, such as `Execute Opportunity <N> from <run-folder>` or `Promote Opportunity <N> from <run-folder>`. Stop before edits.

## Execute

When `control-map.json` exists, rerender and verify `control-map.html` after each package or execution report update, including before approval. Commit the refreshed HTML with the execution records. Keep older Markdown-only runs usable.

Follow the [eight eligibility gates and execution procedure](references/execute.md). A request to execute starts planning only.

1. Require small, low-risk, reversible hardening that preserves behavior in one repository. Check active worktrees for overlap. Exclude urgent incidents, architecture changes, live tenant migrations, new security services, baseline overrides and breaking dependency upgrades. Stop on any failed gate.
2. Establish a green automated baseline in a new isolated worktree and branch. Write `packages.md` in the run folder with file boundaries, worker tiers, reviewers and positive and negative controls. Wait for **explicit user approval** of the packages. Never run unattended.
3. Assign approved packages only. Independently inspect every diff and rerun both controls. Require a different-model security review for every package. Fix or revert failed changes before committing. Keep one verified commit per package.
4. Rerun the full suite. Write a redacted `execution-report.md` and commit it with `packages.md` in the projects checkout. Report branch, verification, blockers and manual follow-ups. Open a PR/MR only with explicit authorization. Never auto-merge.

## Promote

Apply the [selection and handoff rules](references/promote.md) to behavior-preserving structural work. Confirm scope and exclusions. Give a copyable `beerfac_tech-concept` prompt for a new user-started session. Stop without writing artifacts, invoking another skill or using `/compact`.
