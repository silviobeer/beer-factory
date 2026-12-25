# Test map for Discovery

Write `test-map.json` in the run folder. The lead verifies the evidence and owns both snapshots. The renderer visualizes the supplied model and cannot determine whether a test proves an assertion.

## Map the protection

1. Start with the critical behaviors or acceptance criteria. Group related cases into suites where the same evidence applies. Name important fixtures and shared resources. List representative relative paths. Explain grouping, exclusions and unavailable measurements in `limitations`.
2. Draw **behavior → proof** only after reading the assertion. Cite the test and line. Execution coverage alone cannot establish proof. For a missing check, show the gap on the behavior and cite the search scope. Draw **caller → dependency** for setup and fixture use. Label each relationship, combining repeated links in one direction.
3. Surface named regression guards, sole proofs, decision records and reasoned skips in descriptions. Keep protected decisions visible in both views. Show measured durations, failure counts, retries, case counts or branch coverage with units and baseline references. Record methods and uncertainty in the evidence index. Never infer a flake rate from one rerun.
4. Build one compatible proposed snapshot. Keep stable IDs, order, protected items and unaffected findings. Explain each addition, replacement or removal in `changes` against a numbered opportunity. Mark unverified new checks as unknown. Preserve unresolved problems. Distinguish estimates from measurements. A projection grants no approval to edit tests.
5. Prefer local design tokens. Cite a repository source and supply available literal values for a dark accent with white contrast ≥ 4.5, local font stack with system fallback and corner radius in pixels. Omit `theme` for the built-in design. Never import CSS, fonts, scripts or assets.

## Example

Replace these illustrative values with run evidence. The matching report heading is `## Opportunity 1: Check expired discounts`.

```json
{
  "title":"Checkout · Discount protection",
  "scope":"Cart unit tests and discount rules",
  "limitations":"Browser flows were outside this scan.",
  "theme":{"accent":"#21547a","font":"Inter, system-ui","radius":8,"source":"ui/theme.css:12"},
  "current":{
    "nodes":[
      {"id":"discount","label":"Discount expiry","description":"Reject expired discounts.","files":["cart.ts"],"severity":"high",
       "issues":[{"category":"Missing proof","problem":"An expired discount could reduce the order total without failing the suite.","evidence":"cart.ts:21 and cart.test.ts:10–34 · only valid discounts asserted","action":"Assert unchanged total after expiry.","opportunity":1}]},
      {"id":"cart","label":"Cart tests","description":"Protects valid discounts.","files":["cart.test.ts"],"metrics":[{"label":"Duration","value":"0.4 s · baseline.md"}],"severity":"healthy"}
    ],
    "edges":[]
  },
  "proposed":{
    "nodes":[
      {"id":"discount","label":"Discount expiry","description":"Reject expired discounts.","files":["cart.ts"],"severity":"unknown"},
      {"id":"cart","label":"Cart tests","description":"Retain valid cases and check expiry.","files":["cart.test.ts"],"severity":"unknown"}
    ],
    "edges":[{"from":"discount","to":"cart","label":"Assert unchanged total","evidence":"Opportunity 1 · add case beside cart.test.ts:34","severity":"unknown"}]
  },
  "changes":[{"opportunity":1,"summary":"Add an expiry case to Cart tests and verify that accepting an expired discount fails the new assertion."}]
}
```

- Use unique lowercase IDs starting with a letter, followed by letters, digits, underscores or hyphens. Use short labels and plain text. Files, metrics and issues default to empty arrays. Metric values are strings.
- Use `high` for major demonstrated impact, `medium` for recurring friction and `low` for bounded concerns. Each flagged node or link requires issues with category, problem, evidence and action. Link the numeric opportunity where applicable. Use `healthy` for reviewed items without supported problems and `unknown` for unassessed items. Neither takes issues.
- Without a supported change omit `proposed` and use `"changes":[]`. Both views will show the current map. Without mappable evidence use empty node and edge arrays and explain why. Counts describe mapped items, links, unassessed and flagged elements and findings. They do not measure suite coverage.

## Generate and verify the complete report

Run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory render debt-tests <run-folder>` in the analyzed repository. Supply the run directory under `<projects>/_debt-collector-tests/`. Fix rejected input in the source report or JSON and regenerate. Leave `test-map.html` unedited.

Check both views against the baseline, protected list and report. Trace a critical behavior to its assertion or documented gap. With an available browser, check offline loading, filters, zoom, details and narrow-screen readability. Disclose unverified checks.

The HTML embeds every standard Markdown document and any `packages.md` and `execution-report.md` present. Check all sources for redaction first. Keep each `## Opportunity <N>: <Name>` heading unique and stable so map findings can open the right details.

Have the independent reviewer compare the offline sections with the source files, especially the baseline, protected tests and proposed checks. Check search, navigation and links from findings to opportunities. Verify unmapped items remain accessible, even with an empty graph. Record any local fallback or unverified checks. Fix omissions at the source and regenerate before committing.
