# Architecture map for Discovery

Write `architecture.json` in the current code debt run. The lead owns the model and reconciles the reviewers' evidence. The renderer draws exactly that model. It cannot infer missing imports or verify a proposed design against source code.

## Tell one readable story

1. Start with entry points and the domains, services, stores and external systems they depend on. Order by flow. Group by responsibility when a large tree would obscure the important links. Keep meaningful internal problems on the owning module. List the underlying files and document what the map leaves out.
2. Draw **caller → dependency**. Trace imports, runtime calls, events and data access to source lines. Combine repeated links in one direction, preserve reverse links and distinguish confirmed cycles from legitimate callbacks. Omit speculative connections and explain gaps in `limitations`.
3. Describe impact and a concrete next step on each affected module or link. Use consistent categories such as Coupling, Cycle, Boundary, Cohesion, Complexity, Duplication and Hotspot. Distinguish the severity of today's problem from the risk of implementing a change.
4. Build one compatible proposed snapshot. Preserve stable IDs, order, scope and unaffected findings. Show new ownership, removed dependencies and remaining risks. Cite the report opportunity for each changed path, including deletions. Keep mutually exclusive options in the report. Never claim projected benefits as observed results.
5. Prefer local tokens from the repository's design guide, CSS variables or component theme. Resolve values to literals. Cite the source, use a dark brand shade with white contrast ≥ 4.5, local font names with a system fallback and the repository corner radius. Omit unavailable tokens. Without a design system omit `theme`. Never load application code, CSS, remote fonts or assets.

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
      {"id":"cart","label":"Cart","description":"Builds the order and applies discounts.","files":["cart.ts"],"severity":"healthy"},
      {"id":"pricing","label":"Pricing","description":"Calculates order totals.","files":["pricing.ts"],"metrics":[{"label":"Discount branches","value":"4 · pricing.ts:21–39"}],"severity":"healthy"}
    ],
    "edges": [
      {"from":"cart","to":"pricing","label":"Calculate total","evidence":"cart.ts:30","severity":"healthy"},
      {"from":"pricing","to":"cart","label":"Read discount","evidence":"pricing.ts:21","severity":"high",
       "issues":[{"category":"Cycle","problem":"Pricing reads mutable cart state during calculation.","evidence":"pricing.ts:21 calls cart.ts:44","action":"Pass the discount as an input.","opportunity":1}]}
    ]
  },
  "proposed": {
    "nodes": [
      {"id":"cart","label":"Cart","description":"Supplies discount inputs.","files":["cart.ts"],"severity":"healthy"},
      {"id":"pricing","label":"Pricing","description":"Owns discount rules and totals.","files":["pricing.ts"],"severity":"unknown"}
    ],
    "edges": [
      {"from":"cart","to":"pricing","label":"Calculate with discount","evidence":"Opportunity 1 · replace call at cart.ts:30","severity":"unknown"}
    ]
  },
  "changes":[{"opportunity":1,"summary":"Remove Pricing → Cart by passing the discount directly. Check that rounding and totals stay identical."}]
}
```

- Use unique lowercase IDs starting with a letter, followed by letters, digits, underscores or hyphens. Use short labels. Files, metrics and issues default to empty arrays. Use plain text for metric values, repository-relative paths and redacted citations.
- Use `high` for demonstrated major impact, `medium` for recurring friction and `low` for bounded concerns. Each requires issues with category, problem, evidence and action. Link to the numeric opportunity where applicable. Use `healthy` only for inspected boundaries without a supported problem and `unknown` for unassessed or unverified ones. Neither takes issues.
- Include measured complexity, cohesion, duplication, change frequency and oversized responsibilities where useful. Give method, scope, command and evidence in the index. Prefer concrete observations over uncalibrated scores. The page derives incoming/outgoing counts, cyclic groups (including self-links) and depth (longest path in hops after collapsing cycles) from the displayed model. These describe mapped dependencies only.
- With no supported change, set `changes` to `[]` and omit `proposed`. The renderer repeats the current graph. With no mappable source use empty node and edge arrays and explain the gap.

## Render and check the complete report

Run `factory render debt-code <run-folder>` with the run directory under `<projects>/_debt-collector-code/`. Fix rejected input in the JSON or source report. Regenerate after every change. Keep the HTML unedited.

Check both views against the report and evidence index. Trace at least one critical path through both, verify the direction of changed links, check filtering, zoom, file details and narrow-screen readability in an available browser. Confirm the page works offline. Disclose any unverified interactions.

The HTML embeds every standard Markdown document and any `packages.md` and `execution-report.md` present. Check all sources for redaction first. Keep each `## Opportunity <N>: <Name>` heading unique and stable so map findings can open the right details.

Have the independent reviewer compare the offline sections with the source files, especially the ranking, migration steps and rollback plans. Check search, navigation and links from findings to opportunities. Verify unmapped items remain accessible, even with an empty graph. Record any local fallback or unverified checks. Fix omissions at the source and regenerate before committing.
