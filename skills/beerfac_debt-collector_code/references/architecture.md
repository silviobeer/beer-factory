# Architecture map for Discovery

Write `architecture.json` in the current code debt run. The lead owns the model and reconciles the reviewers' evidence. The renderer draws exactly that model. It cannot infer missing imports or verify a proposed design against source code.

## Tell one readable story

1. Start with entry points and the domains, services, stores and external systems they depend on. Order by flow. Group by responsibility when a large tree would obscure the important links. Keep meaningful internal problems on the owning module. List the underlying files and document what the map leaves out.
2. Draw **caller → dependency**. Trace imports, runtime calls, events and data access to source lines. Combine repeated links in one direction, preserve reverse links and distinguish confirmed cycles from legitimate callbacks. Omit speculative connections and explain gaps in `limitations`.
3. Describe impact and a concrete next step on each affected module or link. Use consistent categories such as Coupling, Cycle, Boundary, Cohesion, Complexity, Interface complexity, Data structure complexity, Duplication and Hotspot. Distinguish the severity of today's problem from the risk of implementing a change.
4. Build one compatible proposed snapshot. Preserve stable IDs, order, scope and unaffected findings. Show new ownership, removed dependencies and remaining risks. Cite the report opportunity for each changed path, including deletions. Keep mutually exclusive options in the report. Never claim projected benefits as observed results.
5. Prefer local tokens from the repository's design guide, CSS variables or component theme. Resolve values to literals. Cite the source, use a dark brand shade with white contrast ≥ 4.5, local font names with a system fallback and the repository corner radius. Omit unavailable tokens. Without a design system omit `theme`. Never load application code, CSS, remote fonts or assets.

## Refactoring flags

Set `refactor` to a unique run-local ID (`R1`, `R2`, …) on each verified refactoring issue. Keep justified complexity unflagged and document the rationale in the evidence index. Use `healthy` only if the inspected item has no other problem. Anchor each flag once on the responsible module or dependency. Use the same ID for the same remaining problem in the proposal. Omit the field for observations without a supported refactor and for behavior changes. Retain unselected flags without an `opportunity` number. Match IDs exactly to the report register. Only remove a flag in the proposal when its linked opportunity occurs in `changes`. Never introduce new flag IDs in the proposal. A flag never authorizes execution.

## Function interfaces

For each traced flow, include representative calls and every supported interface hotspot. Put cross-module `calls` on the directed edge and internal calls on the owning node. Keep distinct functions and materially different call patterns separate. Group equivalent sites and cite the inventory in the evidence index. No self-edge is needed for an internal call. Document untraced paths in limitations.

Each call records qualified `caller` and `callee`, `inputs`, `outputs` (including errors), `effects` (including mutations and ordering) and `evidence` for both ends. Mark unknowns explicitly. For a complex contract add an issue with category `Interface complexity` on that same node or edge and set `finding` to its one-based position in `issues`. Explain the measured burden and the consequence for callers. Omit the pointer for unaffected calls. Preserve unaffected calls in the proposal, update changed contracts and pointers, and cite their opportunities.

## Data structures

Use a `Data structure complexity` issue on the owning module. For a problem specific to a conversion between modules, use the directed edge instead. Cite the definition and relevant writers and readers. Explain the avoidable work and the invariant the simpler design must protect.

Show the affected fields or collection type in a named module metric in both snapshots. Use the same label for comparison. Update related call inputs or outputs where needed. Keep the observed shape when no safe alternative is supported. Use the evidence index for detailed mappings and justified complexity.

## Example model

This illustrative example corresponds to a report heading `## Opportunity 1: Centralize pricing`. Replace every example value with run evidence.

```json
{
  "title": "Checkout · Pricing ownership",
  "scope": "Checkout and pricing modules, including discount rules",
  "limitations": "Plugin callbacks were not traced.",
  "theme": {"accent":"#21547a","font":"Inter, system-ui","radius":8,"source":"ui/theme.css:12"},
  "current": {
    "nodes": [
      {"id":"cart","label":"Cart","description":"Builds the order and applies discounts.","files":["cart.ts"],"severity":"medium",
       "metrics":[{"label":"Cart discount state","value":"rate + cachedRate · cart.ts:8"}],
       "issues":[{"refactor":"R1","category":"Data structure complexity","problem":"Two mutable copies of the same rate require synchronized writes on every update.","evidence":"cart.ts:8 defines both, cart.ts:16 updates both, cart.ts:44 reads cachedRate.","action":"Keep one rate and pass it directly to pricing. Preserve rounding.","opportunity":1}]},
      {"id":"pricing","label":"Pricing","description":"Calculates order totals.","files":["pricing.ts"],"metrics":[{"label":"Discount branches","value":"4 · pricing.ts:21–39"}],"severity":"healthy"}
    ],
    "edges": [
      {"from":"cart","to":"pricing","label":"Calculate total","evidence":"cart.ts:30","severity":"healthy",
       "calls":[{"caller":"Cart.checkout","callee":"Pricing.total","inputs":"items","outputs":"rounded total or InvalidPrice","effects":"Reads cart discount","evidence":"cart.ts:30 → pricing.ts:18"}]},
      {"from":"pricing","to":"cart","label":"Read discount","evidence":"pricing.ts:21","severity":"high",
       "issues":[{"refactor":"R2","category":"Interface complexity","problem":"The reverse call creates a cycle. Pricing depends on cart initialization before every calculation.","evidence":"pricing.ts:21 calls cart.ts:44","action":"Pass the discount as an input.","opportunity":1}],
       "calls":[{"caller":"Pricing.total","callee":"Cart.discount","inputs":"none","outputs":"discount rate","effects":"Reads mutable cart state","evidence":"pricing.ts:21 → cart.ts:44","finding":1}]}
    ]
  },
  "proposed": {
    "nodes": [
      {"id":"cart","label":"Cart","description":"Supplies discount inputs.","files":["cart.ts"],"severity":"unknown",
       "metrics":[{"label":"Cart discount state","value":"rate only · Opportunity 1"}]},
      {"id":"pricing","label":"Pricing","description":"Owns discount rules and totals.","files":["pricing.ts"],"severity":"unknown"}
    ],
    "edges": [
      {"from":"cart","to":"pricing","label":"Calculate with discount","evidence":"Opportunity 1 · replace call at cart.ts:30","severity":"unknown",
       "calls":[{"caller":"Cart.checkout","callee":"Pricing.total","inputs":"items, discount rate","outputs":"rounded total or InvalidPrice","effects":"No cart lookup","evidence":"Opportunity 1 · cart.ts:30 → pricing.ts:18"}]}
    ]
  },
  "changes":[{"opportunity":1,"summary":"Keep one cart rate and pass it directly to remove Pricing → Cart. Check that rounding and totals stay identical."}]
}
```

- Use unique lowercase IDs starting with a letter, followed by letters, digits, underscores or hyphens. Use short labels. Files, metrics and issues default to empty arrays. The `calls` array is optional. Each entry requires six non-empty text fields as described above. Use `none` for verified absence and `unknown` for gaps. Use plain text for metric values, repository-relative paths and redacted citations.
- Use `high` for demonstrated major impact, `medium` for recurring friction and `low` for bounded concerns. Each requires issues with category, problem, evidence and action. Link to the numeric opportunity where applicable. Use `healthy` only for inspected boundaries without a supported problem and `unknown` for unassessed or unverified ones. Neither takes issues.
- Include measured complexity, cohesion, duplication, change frequency and oversized responsibilities where useful. Give method, scope, command and evidence in the index. Prefer concrete observations over uncalibrated scores. The page derives incoming/outgoing counts, cyclic groups (including self-links) and depth (longest path in hops after collapsing cycles) from the displayed model. These describe mapped dependencies only.
- With no supported change, set `changes` to `[]` and omit `proposed`. The renderer repeats the current graph. With no mappable source use empty node and edge arrays and explain the gap.

## Render and check the complete report

Run `factory render debt-code <run-folder>` with the run directory under `<projects>/_debt-collector-code/`. Fix rejected input in the JSON or source report. Regenerate after every change. Keep the HTML unedited.

Check both views against the report and evidence index. Filter to refactoring flags and match each observed ID to the register, including items without proposals. Check the flag counts and register links. Switch views with a shared module selected and compare changed metrics and contracts. Compare data structure labels, shapes and preserved invariants. Verify the Function interfaces index, input and return arrows, and links to findings for internal and cross-module calls. Trace at least one critical path through both, verify the direction of changed links, check filtering, zoom, file details and narrow-screen readability in an available browser. Confirm the page works offline. Disclose any unverified interactions.

The HTML embeds every standard Markdown document and any `packages.md` and `execution-report.md` present. Check all sources for redaction first. Keep each `## Opportunity <N>: <Name>` heading unique and stable so map findings can open the right details.

Have the independent reviewer compare the offline sections with the source files, especially the ranking, migration steps and rollback plans. Check search, navigation and links from findings to opportunities. Verify unmapped items remain accessible, even with an empty graph. Record any local fallback or unverified checks. Fix omissions at the source and regenerate before committing.
