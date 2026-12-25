# Offline control map

Use only existing, redacted documentation of defensive controls, policies and verification records. The map summarizes the run. It introduces no additional assessments. Route urgent items immediately through the report's bugfixing handoff. Exclude them from the graph and JSON, including map counts, citations and proposals. Confirm the local HTML presents the redacted `## Urgent Active Findings` section before planned work.

## Divide the work

1. Assign a read-only subagent to compile the documented control areas, their policy relationships and existing verification evidence from the sanitized run material. Ask for source citations and any coverage limits. Supply only the relevant non-urgent excerpts.
2. As lead, reconcile this inventory with the threat surface, evidence index and numbered non-urgent opportunities. Write the model below. Keep labels short, group by control responsibility and use stable IDs and ordering across views.
3. Have a different read-only subagent compare both snapshots and rendered totals with that material. Ask it to check direction, evidence, proposal IDs, omissions and redaction. Resolve discrepancies and regenerate before committing. When delegation is unavailable, perform both passes locally and record the limitation.

## Example model

Replace this illustrative example with the run's evidence. Its report heading is `## Opportunity 1: Document the review cadence`.

```json
{
  "title": "Policy review · Control records",
  "scope": "Review policy and approval records",
  "limitations": "Only the current quarter is documented. Urgent handoffs are separate.",
  "theme": {"accent":"#21547a","font":"Inter, system-ui","radius":8,"source":"ui/theme.css:12"},
  "current": {
    "nodes": [
      {"id":"policy","label":"Review policy","description":"Describes the review process.","files":["docs/review.md"],"severity":"low",
       "issues":[{"category":"Documentation","problem":"The cadence is recorded only in the checklist.","evidence":"docs/checklist.md:8 and docs/review.md:12","action":"Reference the existing schedule in the policy.","opportunity":1}]},
      {"id":"records","label":"Approval records","description":"Records completed reviews.","files":["docs/approvals.md"],"metrics":[{"label":"Recorded reviews","value":"3 · docs/approvals.md:4–6"}],"severity":"healthy"}
    ],
    "edges": [
      {"from":"policy","to":"records","label":"Requires","evidence":"docs/review.md:12","severity":"healthy"}
    ]
  },
  "proposed": {
    "nodes": [
      {"id":"policy","label":"Review policy","description":"References the existing schedule.","files":["docs/review.md"],"severity":"unknown"},
      {"id":"records","label":"Approval records","description":"Records completed reviews.","files":["docs/approvals.md"],"metrics":[{"label":"Recorded reviews","value":"3 · docs/approvals.md:4–6"}],"severity":"healthy"}
    ],
    "edges": [
      {"from":"policy","to":"records","label":"Requires","evidence":"docs/review.md:12","severity":"healthy"}
    ]
  },
  "changes":[{"opportunity":1,"summary":"Reference the existing review cadence without changing the schedule."}]
}
```

- Give each area a unique lowercase ID starting with a letter, then letters, digits, underscores or hyphens. Link areas only where a source says A requires or supports B. Use one link per ordered pair. Files, metrics and issues default to empty arrays. Use repository-relative paths and plain text.
- Use `high`, `medium` or `low` only for documented non-urgent concerns. Supply category, problem, evidence, action and the applicable numeric opportunity. Use `healthy` for documented satisfactory evidence within scope and `unknown` for unassessed or unverified items. Neither takes issues. A proposed change remains unverified. Preserve unrelated concerns.
- Explain each proposed change with its report ID. With no supported change, use `"changes":[]` and omit `proposed`. With no documented controls, use empty node and edge arrays and explain why in `limitations`.
- Prefer repository design tokens. Cite their source, use a dark accent with white contrast of at least 4.5, local fonts and a numeric radius in pixels. Omit unavailable tokens or the entire theme for defaults. Never load remote assets or application code.

## Render and verify the complete report

Run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory render debt-security <run-folder>` in the installed environment. Correct rejected source data and regenerate. Never edit the HTML manually.

Check items, links, unassessed and flagged elements and findings in each view against the displayed subset. A finding can refer to the same opportunity as another finding. Keep missing evidence visible and never interpret fewer flags as proof of improved protection. Check both views, filtering and file details offline when a browser is available. Record any unchecked interactions.

The HTML embeds every standard Markdown document and any `packages.md` and `execution-report.md` present. Check all sources for redaction first. Keep each `## Opportunity <N>: <Name>` heading unique and stable so map findings can open the right details.

Have the independent reviewer compare the offline sections with the source files, especially the redacted urgent handoff, control evidence and verification steps. Check search, navigation and links from findings to opportunities. Verify unmapped items remain accessible, even with an empty graph. Record any local fallback or unverified checks. Fix omissions at the source and regenerate before committing.
