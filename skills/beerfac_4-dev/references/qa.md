# QA reference

Use the applicable checks under the supervisor. Only the supervisor advances phases.

## Quality Gates And Review Sources

QA has seven release gates:
- Browser behavior: E2E acceptance criteria, edge cases, and regression checks in Playwright or the active agent browser.
- Runtime security: browser and network probes for leaks, auth bypass, injection, authorization, CSRF, and rate-limit risks.
- UI consistency: component registry, design-system, focus, spacing, typography, and visual regression checks.
- Simplicity: unnecessary implementation complexity that materially raises defect or maintenance risk.
- Standards: violations of the project's own rules in `docs/GUIDELINES.md` and `AGENTS.md`, checked rule by rule against the diff by the Gruber persona, plus its smell baseline as `low` judgement calls (the finder's `### Spec vs Standards` list is its best-effort view of the same rules).
- Sonar quality input: consume P5 Sonar results when present; never make QA rerun Sonar from scratch.
- Severity merge: all confirmed Critical/High bugs block release, regardless of which stream found them.

The opposite-provider persona review is a diff-level review source, not a separate QA workflow; the QA Profile above sets how many personas it runs. Its findings are normal QA bugs once deduplicated and severity-assigned. Retrospectives are advisory; bug findings are not.

### Independent QA coverage

Read the supervisor's risk decisions and reviewed base and head for each workspace. Use the stricter profile across repositories. Cover security, architecture, performance, reliability, cross-wave integration, testing and repository standards. For fast QA prioritize security, integration and tests. Escalate when a risk signal or serious finding appears. Follow any additional required project checks. Missing mandatory evidence blocks approval.

Inspect only. Return verified defects in the assigned JSON response with the canonical story_id, severity, file, line and a summary including reproduction and expected outcome. The supervisor records findings and launches repairs. Do not write reports or operate the state machine.

### 0. Check prerequisites

For browser work use the repository's documented verification service and recorded URL. Confirm ownership, access and isolation. If a required service is unavailable, stop with the missing prerequisite.

### 1. Review acceptance evidence

- Read the scoped PRDs, supplied receipts and applicable project gate configuration.
- Compare each test assertion with the accepted behavior and the actual changes.
- Focus on: browser E2E validation, edge cases, adversarial scenarios, security, regression
- Also inspect implementation shape for unnecessary complexity. QA must surface complexity that makes the feature harder to fix, test, or extend.
- QA covers the entire PROJ — all PRDs together
- Use `phase_commands` from `wave-gate-config.json`. Do not replay `ci` or
  `nightly` hosted-auth/browser suites locally. Verify their workflow wiring;
  P8 delivery owns the actual PR CI result. Missing wiring is a release gap,
  not permission to drain the shared provider from QA.

### 1b. Sonar Quality-Gate Input

Read the `SonarCloud` row of the `### Gate Status` table and the `### SonarCloud` block in `5_progress/PROJ-<X>-progress.md`.

- If P5 logged Sonar findings, treat confirmed BLOCKER/CRITICAL/MAJOR issues in touched files as QA bugs and include them in the severity merge.
- If the `SonarCloud` row reads `skipped (sonar CLI unavailable)` or `skipped (project not configured)`, record Sonar as skipped in the QA summary and continue. Missing Sonar tooling/config is not a QA blocker.
- Do not run `sonar-scanner` during QA. The scan belongs to P5's Quality Gate; QA consumes its result and verifies any unresolved high-signal findings.
- Treat MINOR/INFO findings as non-blocking unless manual verification shows real user, security, or maintainability impact.

### 1c. Mutation Input

During test-evidence review, apply [testing antipatterns](testing-antipatterns.md).

Read the `Mutation` row of the `### Gate Status` table in `5_progress/PROJ-<X>-progress.md` (rendered from the evidence records).

- `ran (N survivors carried forward)`: surviving mutants in files touched by the PROJ are **Medium** QA bugs; on a security or authorization path they are **High**. Cite file, mutant and the tests the last round added.
- `ran`: the tool's own threshold was met; record it and continue.
- `skipped (not configured)`: record Mutation as skipped; not a QA blocker.
- Never run `mutation_cmd` during QA. The run belongs to P5's Quality Gate; QA consumes its result.
- Document it under `### Mutation Quality Input` (§7): the status with the survivor count, and the survivors promoted to QA bugs with BUG-IDs and severity.

### 2. Browser E2E Testing (Playwright Or Agent Browser)

For every user-facing story implemented, test the changed flow **once in a real browser** using Playwright or the active agent browser/browser automation tools. This is the primary behavioral method — not code review, not reading tests. Reuse authenticated state when auth is only setup; create identities here only when auth itself changed or no cheaper proof exists.

**For each user story:**

1. **Navigate** to the relevant page: `browser_navigate` → app URL
2. **Take a snapshot** to understand the current UI state: `browser_snapshot`
3. **Execute the user story flow** step by step:
   - Fill forms: `browser_fill_form` or `browser_type`
   - Click buttons/links: `browser_click`
   - Wait for results: `browser_wait_for`
   - Take snapshots after each action to verify state changes
4. **Verify acceptance criteria** against what the browser actually shows — not what the code says
5. **Take a screenshot** of the final state as evidence: `browser_take_screenshot`
6. **Check console for errors**: `browser_console_messages` (level: "error")
7. **Check network requests** for failed API calls: `browser_network_requests`

**Do not replay one browser journey per AC.** One observed flow may prove several ACs; record that mapping. Wave-level unit/integration evidence remains valid for behavior that does not require a browser.

### 3. Adversarial & Edge Case Testing

Test these **in the browser** using Playwright or the active agent browser:

- Try unexpected inputs, malformed data, boundary values via `browser_type`
- Submit empty forms, double-click submit buttons, navigate back mid-flow
- Test responsive behavior by resizing: `browser_resize`
  - Mobile: 375×812
  - Tablet: 768×1024
  - Desktop: 1440×900
- Verify error messages display correctly (snapshot after invalid input)
- Test rapid interactions (click same button multiple times quickly)
- Navigate directly to deep URLs to test route guards

### 4. Security Audit

Scale checks to the feature — not every feature needs all of these:

- **Console leaks**: `browser_console_messages` — check for exposed secrets, tokens, or PII
- **Network inspection**: `browser_network_requests` — check for sensitive data in API responses
- **Auth bypass**: Navigate directly to protected pages without login
- **Input injection**: Type XSS payloads (`<script>alert(1)</script>`) into form fields via `browser_type`, check if they render
- **Authorization**: Use `browser_evaluate` to inspect stored tokens/cookies
- Rate limiting on sensitive endpoints
- CSRF protection on state-changing operations

### 5. UI Consistency Check

**Component Registry hard check:**
- Run `factory render registry --check` (nested app root: `<app> --check --out docs/components.md`). Non-zero exit → file a Critical bug: either a component lacks its doc block or `docs/components.md` (or the showcase's `components.registry.json`) was not regenerated (registry desynced is a process failure). Do not fix it — report it.
- For every new component, search the registry for semantically similar existing components (Button/PrimaryButton, Card/Panel, Badge/Chip/Tag). Flag any that should have been reused instead.
- Discover the documented component-review surface and supported themes from `docs/ARCHITECTURE.md`, `docs/DESIGN-SYSTEM.md` and project instructions. Inspect registered components and patterns on that surface using the existing preview service, in the themes the product supports. Do not assume a showcase route, pattern anchors or a second theme. A missing documented surface is a verification gap, not a product defect by itself; report it and inspect the changed UI directly. Respect preview ownership and single-service constraints; never start Storybook or another service automatically.

Look for the design system baseline at `docs/DESIGN-SYSTEM.md` (rules) plus `docs/components.md` (inventory). If found, audit the implemented UI for violations:

- **Components:** Are existing components used? Check `docs/components.md` for the project-specific component inventory. Flag any one-off styled `<div>` that duplicates a registered component.
- **Colors:** Grep changed files for hardcoded hex values (`#[0-9A-Fa-f]{3,8}` in class names or inline styles). All colors must use the token classes listed in `docs/DESIGN-SYSTEM.md` § Tokens.
- **Radius:** Check border-radius usage matches `docs/DESIGN-SYSTEM.md`. Flag inconsistencies with the project's radius tokens.
- **Typography:** Verify text sizes follow the type scale in `docs/DESIGN-SYSTEM.md` § Scales — no size outside it, no arbitrary values.
- **Spacing:** Check spacing against the scale in `docs/DESIGN-SYSTEM.md` § Scales, not arbitrary pixel values.
- **Focus states:** Tab through interactive elements — verify focus states match `docs/DESIGN-SYSTEM.md`.

Compare against the discovered project review surface using Playwright or the active agent browser if needed.

### 6. Regression Testing

Using Playwright or the active agent browser, verify existing features still work:

- Navigate to core pages and take snapshots — do they render correctly?
- Execute key user flows of related features
- Check for visual regressions on shared components (compare snapshots)

### 6.4 Simplicity Gate

Read `docs/review-checklist.md` and [testing antipatterns](testing-antipatterns.md).
Use the latter also during test-evidence review. The checklist holds project-specific
checks; the generic catalog below stays here. Do not re-flag Known Debt as new;
flag a change that spreads it. If the checklist is missing in a pre-intake repo,
report the missing baseline and continue with the available evidence.

Framework runs may propose a new checklist entry (detection signal + severity)
or a project-specific Trap (alternative + reason, passing the
trap test (would a competent newcomer make this mistake because of a surprising property of this project?)) in the QA summary,
alongside AGENTS.md candidates. Keep the finder read-only; P7 curates proposals.

Before production-readiness is decided, run a focused maintainability pass on the implementation diff since BASE_SHA. This is not a style review; it is a buildability and long-term maintenance gate.

Ken Takahashi is the primary persona feeding this gate, but the gate itself belongs to QA. Marcus may contribute supporting findings, but Ken owns the minimalism lens. Do not run Ken as a second, separate gate; merge his concrete findings into the Simplicity Gate results.

P5's gates already enforce structural complexity, duplication and dependency direction through the project's `complexity_cmd` and `arch_rules_cmd` (check `wave-gate-config.json`). This gate is for what tools cannot decide: code that no PRD or architecture decision requires — scope creep, premature abstraction, speculative options. When a command is configured, do not re-flag what it measures (threshold breaches, mechanical duplicates, forbidden imports); otherwise judge them here.

Flag a QA bug when the implementation adds complexity that is not required by the PRDs, architecture, or visible product behavior:

- Premature abstractions: generic frameworks, factories, providers, registries, adapters, plugin systems, or configuration layers with one caller or no clear near-term second use.
- Overbuilt state: duplicated derived state, parallel sources of truth, unnecessary reducers/state machines, excessive context providers, or manual caches where framework/server state is enough.
- Excessive code paths: feature flags, modes, fallbacks, branches, compatibility paths, or options that were not requested and are not needed for safe rollout.
- Duplicated logic/components: new helpers or UI primitives that duplicate existing project utilities, registered components, framework APIs, or straightforward inline code.
- Reinvented or unapproved libraries: a hand-built generic capability (file export, date handling, parsing, upload, charts) that the architecture's `## Dependencies` does not record as hand-built with a reason, and any new dependency that section does not list.
- Unclear indirection: wrappers, mappers, service classes, barrel files, hooks, or utility layers that obscure the behavior they contain.
- Dead or speculative code: unused exports, unreachable branches, TODO scaffolding, mock-only pathways, unused props, unused types, or tests that encode behavior the product does not need.

Severity:
- **High:** Complexity materially increases defect risk, blocks confident review/testing, duplicates an established project primitive, or creates a hard-to-change contract.
- **Medium:** Complexity is not release-blocking but should be simplified soon because it adds maintenance cost.
- **Low:** Naming, small cleanup, or local readability issues that do not affect behavior.

For every simplicity bug, include:
- The smallest product requirement that justifies the code.
- The specific code that exceeds that requirement.
- A simplification sketch: delete, inline, merge, reuse existing primitive, collapse state, remove option, or replace custom code with framework/project API.

Critical/High simplicity findings gate production-readiness the same way functional and security bugs do. QA should not mark a PROJ ready while unnecessary complexity is carrying meaningful implementation risk.

### 7. Report evidence

Return the tested revisions, outcome of each applicable check, limitations, proposed documentation updates and evidence for every finding. Include the reasons for any excluded checks. Preserve localization and identifiers.
