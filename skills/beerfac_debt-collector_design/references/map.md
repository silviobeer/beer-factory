# Report and component map

Write these nonempty Markdown sources. State why a section has no candidates when appropriate.

- `debt-collector-report.md` records scope, revision, exclusions, strong examples, state coverage, dissent, sibling handoffs and ranked findings.
- `evidence-index.md` links IDs to relative paths and lines, consumer counts with counting method, reproduction conditions, observations and unknowns.
- `fitness-functions.md` lists repeatable checks and expected outcomes by ID, distinguishing existing checks from proposed ones.
- `adr-candidates.md` records proposed ownership or component boundary decisions and trade-offs.
- `pipeline-input.md` gives the recommended next action, scope, exclusions, prerequisites and unresolved questions with IDs. A recommendation grants no approval.

Rank by demonstrated impact first, then affected independent consumers, evidence strength and lower migration risk. Use high for widespread or blocking impact, medium for recurring maintenance problems and low for bounded friction. Keep speculative concerns outside the ranked list.

## Report order and template

Place the summary and ranked shortlist before the first opportunity. The renderer shows them above the map. Subsequent level-two sections appear below it. End with handoffs. Without opportunities all report sections stay in the summary.

Use the exact heading `## Opportunity <N>: <Name>` with a unique, stable positive integer. Map links use this number. Use level-three headings inside the section.

```markdown
## Opportunity 1: Extract RetryNotice

**Effort** small · **Risk** low · **Reversibility** easy · **Route** Execute

### Problem and evidence
Orders.tsx:42 and Returns.tsx:31 independently group an error message and retry button. Both must track the same layout and pending state.

### Proposed change
Add a feature-local RetryNotice(message, pending, onRetry) composed with Button. Button alone cannot group a message with its action. Migrate Orders then Returns. Keep fetching, wording and retry policy in each caller.

### Verification and rollback
Compare both lists at narrow widths. Verify unchanged announcements, focus and one callback per attempt. Restore the inline groups before removing RetryNotice.
```

For each new component proposal include a name, owner, minimal interface, cited consumers, shared responsibility, deliberate differences and why existing options fall short. Link it to a ranked opportunity. Include migration and checks in the pipeline input when selected.

## Execution records

Use one section per package in each file. Keep IDs aligned with the opportunity.

| File | Section | Fields in order |
|---|---|---|
| `packages.md` | `## Package <ID>` | Opportunity, disjoint files, owner, reviewer, baseline, commands, rollback, approval status |
| `execution-report.md` | `## Package <ID>` | Opportunity, branch, revisions, actual results vs baseline, independent review, rollback if needed, residual risks |

## component-map.json

Use only the fields shown below. Unknown keys fail validation. Omit optional `theme` for the factory default. For a custom theme cite its source, use a six-digit hex accent with at least 4.5:1 contrast against white, a local font stack with system fallback and a radius of 0–24 pixels. Never fetch assets.

Optional node `metrics` have text labels and string values. Include units and evidence where applicable. Omit unsupported measurements.

Map consumer → component → primitive or token. Combine repeated directed links and cite representative uses. Keep stable IDs and unaffected findings across views. Explain each proposed change by report number. Mark unverified outcomes unknown. Show a new component only in `proposed`. Connect the actual consumers to it and show which primitives it reuses. Cite the opportunity instead of inventing file paths.

```json
{
  "title": "Retry notices",
  "scope": "Orders and returns lists",
  "limitations": "Light theme only",
  "current": {
    "nodes": [
      {
        "id": "orders",
        "label": "Orders",
        "description": "Builds a local retry group.",
        "files": [
          "Orders.tsx"
        ],
        "severity": "low",
        "issues": [
          {
            "category": "Duplication",
            "problem": "Retry grouping is maintained twice.",
            "evidence": "Orders.tsx:42 and Returns.tsx:31",
            "action": "Extract RetryNotice.",
            "opportunity": 1
          }
        ]
      },
      {
        "id": "returns",
        "label": "Returns",
        "description": "Builds a local retry group.",
        "files": [
          "Returns.tsx"
        ],
        "severity": "low",
        "issues": [
          {
            "category": "Duplication",
            "problem": "Retry grouping is maintained twice.",
            "evidence": "Orders.tsx:42 and Returns.tsx:31",
            "action": "Extract RetryNotice.",
            "opportunity": 1
          }
        ]
      },
      {
        "id": "button",
        "label": "Button",
        "description": "Provides compact density.",
        "files": [
          "Button.tsx"
        ],
        "severity": "healthy",
        "metrics": [
          {
            "label": "Density variants",
            "value": "2 · Button.tsx:12"
          }
        ]
      }
    ],
    "edges": [
      {
        "from": "orders",
        "to": "button",
        "label": "Renders retry action",
        "evidence": "Orders.tsx:42",
        "severity": "healthy"
      },
      {
        "from": "returns",
        "to": "button",
        "label": "Renders retry action",
        "evidence": "Returns.tsx:31",
        "severity": "healthy"
      }
    ]
  },
  "proposed": {
    "nodes": [
      {
        "id": "orders",
        "label": "Orders",
        "description": "Uses RetryNotice.",
        "files": [
          "Orders.tsx"
        ],
        "severity": "unknown"
      },
      {
        "id": "returns",
        "label": "Returns",
        "description": "Uses RetryNotice.",
        "files": [
          "Returns.tsx"
        ],
        "severity": "unknown"
      },
      {
        "id": "retry",
        "label": "RetryNotice",
        "description": "Proposed shared message and retry action.",
        "severity": "unknown"
      },
      {
        "id": "button",
        "label": "Button",
        "description": "Provides compact density.",
        "files": [
          "Button.tsx"
        ],
        "severity": "healthy",
        "metrics": [
          {
            "label": "Density variants",
            "value": "2 · Button.tsx:12"
          }
        ]
      }
    ],
    "edges": [
      {
        "from": "orders",
        "to": "retry",
        "label": "Shows retry group",
        "evidence": "Opportunity 1 · Orders.tsx:42",
        "severity": "unknown"
      },
      {
        "from": "returns",
        "to": "retry",
        "label": "Shows retry group",
        "evidence": "Opportunity 1 · Returns.tsx:31",
        "severity": "unknown"
      },
      {
        "from": "retry",
        "to": "button",
        "label": "Reuses retry action",
        "evidence": "Opportunity 1",
        "severity": "unknown"
      }
    ]
  },
  "changes": [
    {
      "opportunity": 1,
      "summary": "Extract RetryNotice for Orders and Returns while retaining Button and caller-owned retry policies."
    }
  ],
  "theme": {
    "accent": "#235aac",
    "font": "system-ui",
    "radius": 8,
    "source": "Example theme · tokens.css:8"
  }
}
```

Use unique lowercase IDs beginning with a letter, then letters, digits, hyphens or underscores. Each high, medium or low node or edge needs issues as above. Use healthy for reviewed items without findings and unknown for unassessed items, both without issues. Without supported changes omit proposed and set changes to an empty array. With no UI evidence also leave nodes and edges empty and explain the limitation.

Verify the offline HTML against every source, including optional packages and execution results. Trace a finding to its opportunity and a real consumer. Check both views, filters, details and narrow layouts in an available browser. Disclose unchecked items. Fix source files and regenerate, never edit the HTML.
