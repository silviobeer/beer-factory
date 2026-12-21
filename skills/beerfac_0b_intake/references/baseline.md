# Baseline checklist

## Output (the baseline — all nine files)

| File | Content | Cap |
|---|---|---|
| `docs/PRODUCT.md` | what the product is, for whom, non-goals | ½ page (≤30 non-blank lines) |
| `docs/ARCHITECTURE.md` | the load-bearing architecture truths as current state, in the sections `Stack` (first; a `Layer | Choice | Version | Notes` table with versions read from the lockfile, never from memory, plus the project commands) · `System shape` · `Data ownership` · `Invariants`; details → `docs/architecture/` | ≤200 lines |
| `docs/GUIDELINES.md` | target-state rules by topic + `## Traps` (≤10 top-level list entries, each `Don’t X → instead Y — why it happens here`; use the trap test (include pitfalls that are likely, expensive or invisible to QA, with an alternative and reason)) | ≤120 lines |
| `docs/review-checklist.md` | `## Antipatterns`: project-specific checks with detection signal and severity; `## Known Debt`: do not re-flag, do not spread | ≤80 lines |
| `docs/DESIGN-SYSTEM.md` | design **rules** extracted from code — tokens, scales, patterns, do/don't — or a pointer to **beerfac_frontend-design** (1c) if none exist; never invented. No component inventory (that's `components.md`) | ≤80 lines |
| `docs/components.md` | component registry — **generated** by `scripts/factory render registry` from the doc block above each component export | — |
| `docs/security-baseline.md` | auth model, secret handling, input validation floor | ≤60 lines |
| `docs/test-conventions.md` | test runner, layout, naming, what must be tested | ≤60 lines |
| `AGENTS.md` (root) | initial durable agent rules | ≤40 non-blank lines |

`docs/review-checklist.md` is required to seal; a thin file with both headers beats an absent one. Generic role rules stay in the pipeline manifests, never duplicated in project Traps.

`docs/DESIGN-SYSTEM.md` and `docs/components.md` are only required to seal
when the repo has a component directory (`src/components` or
`src/features/*/components`); backend-only repos skip both (see
`scripts/factory check intake`).

**Existing AGENTS.md (or other curated docs) are baseline truth, never
overwritten.** If a file already exists, the draft is a MERGE: every
existing rule/statement is kept unless an interview decision explicitly
retires it (recorded in `decisions.md`); new content is appended with
provenance markers like everything else. The drift-audit variant works
the same way — deltas, not rewrites.
