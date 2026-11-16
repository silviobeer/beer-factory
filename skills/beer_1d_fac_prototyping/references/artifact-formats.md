# Artifact formats

The files this skill writes next to the screens. Their names and headings are a contract: `beer_concept-sync`,
`beer_requirements-engineer`, `beer_handoff-package` and `beer_cross-review` read them unchanged, and `chain check proto`
verifies them. Do not rename, merge or reorder headings, and add no fields. The hub's conventions
(`<projects>/docs/conventions/sitemap.md`, `prototype-files.md`, `open-questions.md`) are the full rules.

## Contents

1. `sitemap.json`
2. `implementation-handoff.md`
3. `iteration-log.md`
4. The `## Open Questions` block
5. Generated: `sitemap.html`

## 1. `sitemap.json`

```json
{
  "version": 1,
  "proj": 903,
  "theme": "demo-full",
  "nodes": [
    { "id": "web-orders-area", "title": "Orders area", "kind": "group", "parent": null,
      "platform": "web", "roles": [], "states": [] },
    { "id": "web-order-dialog", "title": "New order dialog", "parent": "web-orders-area",
      "source": "web/OrderDialog.tsx", "route": "/orders/new", "platform": "web",
      "roles": ["office"], "states": ["normal", "error", "success"],
      "conceptRef": "key-behaviors-and-flows" },
    { "id": "mobile-order-detail", "title": "Order on the device", "parent": null,
      "source": "mobile/OrderDetail.tsx", "route": "/orders/:orderId", "platform": "mobile",
      "roles": ["technician"], "states": ["normal"] }
  ],
  "edges": [
    { "from": "web-order-dialog", "to": "mobile-order-detail", "label": "synchronised",
      "fromState": "success", "toState": "normal", "flow": "create-order" }
  ],
  "flows": [
    { "id": "create-order", "title": "Create an order on the web, see it on the device" }
  ]
}
```

- `proj` and `theme` equal the folder. All objects are closed: no extra properties.
- Screens need `source` (file below the platform folder, must exist), `route` (starts with `/`, unique per
  platform, `:name` for parameters), `roles` (at least one product role such as `office`, `technician`,
  `admin`; not the `ask:` roles of open questions) and `states` (at least `normal`). Groups need neither
  `source` nor `route`.
- `conceptRef` is the slug of a heading in the PROJ concept (`Key Behaviors And Flows` becomes
  `key-behaviors-and-flows`); it makes the screen's source label link to the concept. It must resolve.
- Edges: `from` and `to` differ, `fromState` and `toState` name declared states, the triple `from`, `to`, `label`
  is unique, `flow` names a declared flow. A change inside a screen is a state, not an edge.

## 2. `implementation-handoff.md`

Written at the end, updated in every iteration round. The H1 and the 13 H2 headings below, in this order, each
non-empty (`None.` counts). Extra H2 sections may follow the last required one. The em dash is U+2014.

```markdown
# PROJ-<X> UI Implementation Handoff — <theme>

## Project Mode
greenfield | brownfield | hybrid

## Mockup Runtime
- Execution mode: components
- Start command and working directory: `chain proto dev` (runs the host app in `<projects>/app`)
- Local preview URL: `http://127.0.0.1:5193/PROJ-<X>-<theme>/proto/both`
- Development entrypoints/configuration outside the PROJ folder: none (the host app mounts the screens)
- Development-only verification: not applicable (the screens are served by the hub only)
- Runtime blockers / fallback reason: none

## Screen References
| Screen / state | Source file | Preview URL or HTML file | Screenshot (external component handoff) |
|----------------|-------------|--------------------------|----------------------------------------|
| `web-order-dialog` — dialog open | `web/OrderDialog.tsx` | `/PROJ-<X>-<theme>/proto/web?web=web-order-dialog` | not required |
| `mobile-order-detail` — order on the device | `mobile/OrderDetail.tsx` | `/PROJ-<X>-<theme>/proto/mobile?mobile=mobile-order-detail` (phone frame) | not required |
| Sitemap | `sitemap.html` | open the file | not required |

## Source References
- Concept: `1_concept/PROJ-<X>-concept.md`
- Visual Companion decision: `1b_visual-companion/layout-decision.md`
- Mockups: `web/`, `mobile/`, `shared/`
- Design language: <path | none>
- Upstream: web-app@<sha>, app-worker@<sha>
- Screen sources: `<node-id>`: `source: <repo>/<path>@<sha>` (one per template) or `source: none (New candidate: <reason>)`, one line per screen
- Drift check: compared <N> of <N> source references against `upstream.lock`, skipped <0>

## Selected UI Direction
<one paragraph: the selected container or model, and which part runs on which platform>

## Reuse
- Reuse: <Name> — `source: web-app/<path>@<sha>` — <intended use>
- Kit: <Name> — `source: app-worker/<path>@<sha>` — <intended use>

## New Component Candidates
- New candidate: <Name> — <why no existing component fits>

## Design Tokens And Styling
- Use: <web-app theme on the web, app-worker tokens on the device>
- Avoid: <MUI inside mobile screens, and so on>
- Existing app components and design tokens take precedence over standalone mockup approximations: yes

## Flow Descriptions
### <Flow title exactly as in sitemap.json>
<starting screen and state, user action, resulting screen and state, simulated outcome; link the Screen
References rows by node id; say where the flow crosses platforms>

## Interaction Contract
- Interaction:
- Required states:
- Responsive/mobile behavior:

## Implementation Tolerance
- Mockups define the approved interface structure and interactions; importing real components does not make simulated business behavior production-ready.
- Existing app components and design tokens take precedence over standalone mockup approximations.
- Preserve the selected layout direction and interaction contract unless the user approves a change.

## Demo-Only In Mockup
- <things shown only to explain the flow>

## Open UI Risks
- <ambiguities and component gaps for Architecture and Writing Plans; or None.>
```

Rules the gate enforces:

- `Screen References`: the first cell of every row starts with the sitemap node id in backticks (free text for
  the state may follow); the `Source file` equals the node's `source`; every screen node has at least one row
  (one per reviewed state is fine); rows whose `Source file` is `sitemap.html` or `sitemap.json` are exempt.
  Screenshot names, when captured, are `screenshots/<node-id>--<state>.png`.
- `Source References`: one `Screen sources` line per screen with `source: <repo>/<path>@<sha>` (the same as in the
  screen's header) or `New candidate`, and the drift result of the last `chain check proto` run; a skipped
  comparison is an error and is fixed, not reported as a note.
- `Reuse` and `New Component Candidates`: every bullet that starts with `Reuse:` or `Kit:` carries a
  `source: <repo>/<path>@<sha>` reference; `Kit:` cites `app-worker` or `server-app`, never `web-app`. Bullets
  starting with `New candidate:` need a name and a reason; a source reference is optional and recommended for
  mobile and legacy. A bullet in the original form (`- Component: path — intended use`) stays valid.
- `Flow Descriptions`: one `###` heading per flow of `sitemap.json`, titled exactly like the flow (a missing one
  is a warning).
- Decisions that stay open are written as questions in the optional `## Open Questions` block of this file
  (section 4), and summarised in `Open UI Risks`.

## 3. `iteration-log.md`

Create it with the first build as Iteration 1. Append one entry per round; never reorder, renumber or edit old
entries. The H1 and the six fields, in this order, are the contract of `beer_concept-sync`:

```markdown
# Mockup Iteration Log — PROJ-<X> <theme>

## Iteration <N> — <YYYY-MM-DD>
- Question: <what this round had to answer>
- Finding: <the answer and the deciding reason>
- Change: <what changed in the mockup; for mobile or legacy also the reference image and code files used>
- Driver: <stakeholder feedback | own decision | open question resolved>
- Affects concept: <yes (scope) | yes (behavior) | no (presentation-only)>
- Screen(s): <changed files relative to 1d_prototypes/, or node ids in backticks, or none>
```

- Heading: `## Iteration <N> — <YYYY-MM-DD>` (em dash, ISO date, numbers 1, 2, 3 in file order).
- `Driver` starts with one of the three values; `Affects concept` starts with one of the three values and may
  continue after a dash or full stop with a reason. Classify honestly: only scope and behavior changes flow back
  through `beer_concept-sync`; presentation-only tweaks stay in the mockups.
- A value may continue on the following lines until the next field line.
- A round that resolves an open question uses `Driver: open question resolved`, names the ID in `Finding`
  (`Resolves Q-<X>-<nn>.`) and then closes the question with `ref` pointing to
  `1d_prototypes/iteration-log.md#iteration-<N>--<YYYY-MM-DD>`. The hub links questions to iterations through
  these IDs, so no field is added.
- Never edit the concept from this skill. Reconciliation belongs to `beer_concept-sync`.

## 4. The `## Open Questions` block

Unresolved product decisions live in one fixed block per carrier document: the concept, `layout-decision.md`,
`implementation-handoff.md` and the PRDs (also the seed). This skill writes to the handoff block, and closes
questions of the other documents only by changing their line, never by deleting it.

```markdown
## Open Questions
- [ ] Q-17-01 · ask: product-owner · Does the field list show the function column?
- [x] Q-17-02 · ask: ux · Is the list sorted by name? · answered: 2026-11-14 · ref: 1d_prototypes/iteration-log.md#iteration-2--2026-11-14
```

- Heading exactly `## Open Questions`, at most once per file. Lines: items, blank lines, HTML comments, `###`
  subheadings, or the single line `None.`. Nothing else (prose goes into a normal section).
- Item: `- [ ] Q-<proj>-<nn> · ask: <role> · <text>`; the separator is the middle dot U+00B7 with one space on each
  side, so the text itself contains no middle dot. `<nn>` has at least two digits (`01`). Roles are a closed
  list: `product-owner`, `stakeholder`, `customer-success`, `developer`, `ux`, `qa`, `security`, `ops`. One role
  per question.
- Answered: `[x]` plus ` · answered: YYYY-MM-DD · ref: <target>`; `ref` is a path relative to the PROJ folder
  with an optional `#anchor` that exists, another question ID, an `https://` URL, or `withdrawn`. The answer
  itself lives at `ref`, not in the question line. An answered question is never reopened.
- IDs are unique across all documents of the PROJ and never reused or deleted. Allocate the next number as one
  above the highest `Q-<X>-<nn>` in the PROJ's documents and in the history of the PROJ folder
  (`git -C <projects> log --all -p -G 'Q-<X>-[0-9]+' --format= -- 'PROJ-<X>-*'`, removed lines count). The `chain`
  dispatcher has no verb for this yet; the gate reports duplicates and malformed lines, so run it after writing.
- Anchors: the question `Q-17-04` is `#q-17-04` in its file. A heading that is the target of a `ref` or a
  `conceptRef` is never renamed.

## 5. Generated: `sitemap.html`

`bash $CHAIN proto sitemap <projects>/PROJ-<X>-<theme>` writes it from `sitemap.json` (deterministic, no
timestamp, a hash of the JSON in a meta tag, readable from disk without a server). It is linked from the
handoff (`Screen References` row `Sitemap`). Never edit it: a stale or hand-edited file fails the gate and the
next generation overwrites it.
