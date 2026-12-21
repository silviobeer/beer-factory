# Package contents and templates

### 3. Write `00-what-changed-since-last-handoff.md`

This is the first file in the reading order. It is a curated delta for repeat recipients, not a raw git diff and not the whole history.

If a previous run exists, compare the current source artifacts against that run's `handoff-manifest.md` (it lists the included artifacts; do not open the run folder). Prefer git history when the workspace is a git repository; otherwise compare file presence, modified times, and manifest contents. File presence and modification times alone do not establish semantic equivalence. Use pinned source history, manifest evidence and review decision records to identify changed shared rules and affected requirements, including unchanged PRDs whose meaning or applicability changed. Distinguish document edits from semantic impacts; cite source IDs and approved decisions. If the prior content cannot be established, state the comparison limitation rather than claiming no material changes. Packaging reports unresolved contradictions and routes them to `beerfac_review-reconcile`; it does not decide or repair product rules.

Summarize only material handoff changes:

```markdown
# What Changed Since Last Handoff

Previous handoff: `YYYY-MM-DD-handoff` (identifier only; not a link) (or "none — first handoff")
Current handoff: `YYYY-MM-DD-handoff/`
Generated: YYYY-MM-DD

## Executive Delta
[3-6 bullets: what a returning UI/UX expert or developer must know before acting.]

## Requirements Changes
- [new/changed/removed PRDs or user stories, with file references]

## Decision Changes
- Resolved since last handoff: [IDs and outcomes]
- Newly open or still open: [IDs, owner, impact, next decision point]
- Shared-rule changes: [approved decision/source IDs, old-to-new meaning, affected requirement IDs including unchanged PRDs, and reconciliation status]

## Review Rounds Since Last Handoff
- [review-changelog round labels and why they matter]

## Mockup / Design Reference Changes
- [changed screens, sitemap, design language, or implementation handoff notes]

## Impact By Audience
- UI/UX expert: [what to revisit, proceed with, or wait on]
- Developers: [what to implement differently, block on, or import into Linear]
```

If there are no material changes since the previous run, say that clearly and still point to the current package as the complete source of truth. For a first handoff, write a short "Initial package" delta that tells readers this is the first shareable baseline.

### Package identity and prototype provenance

Include the stable source/package identity and version, product decision owner, source revision when available, and exact SHA-256 values for packaged source artifacts in the manifest. Preserve source requirement IDs. Hash final payload files after package-relative links are finalized; do not attempt to hash the manifest inside itself. Record whether the package is approved, proposed or blocked and cite its actual readiness evidence; product discovery completion is distinct from engineering implementation readiness.

Prefer a pinned prototype source revision or an already available runnable bundle with start instructions and a list of simulated behavior. The static export rules above remain the default for component mockups: do not build or copy an application just to satisfy packaging. A supplied runnable bundle is an additional reference included according to the user’s Step 1 decision, with its exact revision/hash and prerequisites, never production architecture. Static-only references may be sufficient; label their interaction limits honestly.

Product-side `beerfac_review-reconcile` updates source artifacts; only a new `beerfac_handoff-package` run distributes those changes.

### 4. Write `handoff-manifest.md`

Record enough metadata for the next run to build a reliable delta:

```markdown
# Handoff Manifest

Run folder: `YYYY-MM-DD-handoff/`
Generated: YYYY-MM-DD
Previous handoff: `YYYY-MM-DD-handoff` (identifier only; not a link) or `none`
Git commit: `<sha>` or `not available`
Source/package identity and version: `<stable identity>@<version>`
Product decision owner: `<owner>`
Approval status and evidence: `<approved | proposed | blocked; source evidence>`
Readiness basis: approved concept + PRDs; no unreconciled scope/behavior iterations (cite the checked log or state no iterations)
Audiences: UI/UX expert | developers | both
Interactive prototype: included | excluded — user decision and actual format

## Included Artifacts
| Package path | Source path | SHA-256 of final payload | Notes |
|--------------|-------------|-------------------------|-------|
| `03-requirements/<file>` | `2_PRDs/<file>` | `<hash>` | PRD |

## Source Snapshot
| Source path | Last modified / commit | Purpose |
|-------------|------------------------|---------|

## Open Items At Handoff
| ID | Owner | Impact | Next Decision Point |
|----|-------|--------|---------------------|
```

Use this file as an internal package index; keep `README.md` reader-facing.

### 5. Write `README.md` (Index)

This is the entry point. It must let an outside reader orient in one read:

```markdown
# <Product> Handoff Package

## What This Is
[One paragraph: the product, who this package is for, and that it is standalone.]

## Reading Order
1. `00-what-changed-since-last-handoff.md` — start here, especially if you saw a previous handoff
2. `01-product-brief.md` — product framing
3. `02-scope-and-decisions.md` — vocabulary, rules, scope, decisions (canonical)
4. `03-requirements/` — binding PRDs
5. `04-ui-handoff.md` — for the UI/UX expert
6. `05-developer-handoff.md` — for developers
7. `06-mockups/` — reference only: standalone interactive HTML, or static component screenshots and flow descriptions; state the actual mode
8. `07-review-changelog.md` — full review changelog, if present
9. `08-review-decisions/` — audit appendix for detailed review rationale, if present

## Change Scope
- `00-what-changed-since-last-handoff.md` is the curated delta for returning readers.
- The rest of this package is the complete current handoff baseline.
- `handoff-manifest.md` records package metadata for future handoff runs.

## Source Of Truth And Conflict Rules
- Cross-cutting definitions (vocabulary, invariant rules, scope matrix, decisions) are canonical in `02-scope-and-decisions.md`.
- Binding product behavior is defined by the PRDs in `03-requirements/`.
- Mockups in `06-mockups/` are reference only. If a mockup conflicts with a PRD, the PRD wins.

## Deliverables Expected From The Reader
- UI/UX expert: [e.g. complete Figma design + reusable components for the target product].
- Developers: [e.g. implementation per PRD; architecture is the developer's to design].

## Distribution
This folder is self-contained. Zip it and share it; no other repo access is required.
```

### 6. Write `01-product-brief.md`

Product-level reading frame so PRDs are not read as prototype instructions: product summary, the primary product promise, in-scope vs. out-of-scope boundaries, product areas, and user groups (short — full personas go in the UI handoff).

If `0_context/existing-state.md` exists (brownfield discovery), summarize the as-is starting point here and copy `0_context/references/` (screenshots, style-guide exports, saved links) into `06-mockups/references/` so external readers see what already exists. Feed the captured vocabulary into `02-scope-and-decisions.md` and the existing invariants into `05-developer-handoff.md` rather than restating them.

### 7. Write `02-scope-and-decisions.md` (Single Source Of Truth)

The one canonical file for cross-cutting facts:

- **Vocabulary:** a table of domain terms with meanings. Preserve product-specific or non-English terms exactly; note spelling conventions. These are product terms, not incidental labels — they must not be renamed silently.
- **Invariant rules that must not drift:** product rules that hold across all phases and surfaces, enforced in domain/server logic, not just UI.
- **Scope matrix:** what is in scope vs. explicitly out of scope; if phased, which feature lands in which delivery phase.
- **Decisions register:** resolved decisions and open questions with stable IDs. Every open item must name an owner/decision-maker, describe the downstream impact, and define the next decision point (for example, "before Figma starts", "before sprint planning", "developer meeting", or a dated review).

```markdown
## Decisions Register
| ID | Status | Decision / Question | Rationale / Impact | Owner | Next Decision Point |
|----|--------|---------------------|--------------------|-------|---------------------|
| R1 | Resolved | <decision made during discovery> | <why this is binding> | <who decided> | n/a |
| D1 | Open | <question the downstream team must resolve> | <what is blocked or at risk until decided> | <who decides> | <when/where it must be decided> |
```

Other package files reference these sections by name instead of restating them. If an open item affects UI/UX work, reference its ID from `04-ui-handoff.md` and state whether the designer may proceed with an assumption or must wait. If an open item affects engineering, reference its ID from `05-developer-handoff.md` and state whether implementation is blocked, can proceed behind an assumption, or belongs on the developer meeting agenda.

When review decision records exist, read them as source material but do not make external readers reconstruct the current state from them. Distill their outcomes into `02-scope-and-decisions.md`: resolved items become resolved decisions; deferred or still-open items become open decisions with owner, impact, and next decision point. `07-review-changelog.md` remains the reader-facing "what changed" narrative. `08-review-decisions/` is only the detailed audit trail for readers who need the full rationale.

### 8. Write `04-ui-handoff.md` (UI/UX Expert)

For the external designer. Include: project context, personas, screen families and workflow contracts, mandatory states, **red lines** (product rules the design must preserve) vs. **design latitude** (UX, visuals, navigation, components the expert owns), the role of the existing mockups (explore-only, not the final direction unless stated), and the explicit assignment + expected deliverables.

Be clear that the mockups communicate structure and flows, not final visual design — especially for greyscale wireframes.

### 9. Write `05-developer-handoff.md` (Developers)

For engineering. Include: the functional contract they must preserve (domain rules, multi-tenant/permission invariants, lifecycle rules), implementation phasing if any, and an explicit **out-of-scope** list so scope can't expand silently. State plainly that architecture, schema, framework, and sequencing are the developer's decisions; this package owns product behavior, not technical design.
