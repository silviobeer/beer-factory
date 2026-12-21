# Review commands and failure recovery

Example:

```bash
bash scripts/factory review concept <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md \
  --ground-truth <projects>/PROJ-<X>-<theme>/0_context/existing-state.md \
  --author-provider claude --author-model <writer-model> --round 1
```

For requirements, review the complete PRD set against the concept and the
compact UI contracts that exist. Prefer `implementation-handoff.md`, sitemap,
layout decision, and design language over embedding every mockup HTML file:

```bash
bash scripts/factory review requirements <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-*.md \
  --ground-truth <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md \
    <projects>/PROJ-<X>-<theme>/1d_prototypes/implementation-handoff.md \
  --author-provider <current-writer> --round 1
```

Use `architecture` with the concept, every PRD in `2_PRDs/`, and the curated
`docs/ARCHITECTURE.md` and `docs/GUIDELINES.md` as ground truth; `plan` takes
the architecture and the same PRDs. Feasibility and traceability are only
checked against what is supplied, so a PRD left out is a requirement nobody
reviews. If a referenced input does not exist, omit it; do not invent a
replacement.

`--also-focus <concept|requirements|architecture|plan,...>` appends the review
focus of further artifact kinds to the primary mode's, so one run reviews a
combined set (used by beerfac_concept's compact track: `architecture --also-focus
concept,requirements`). The mode stays the primary one: it picks the ledger
folder and the `.cross_review[]` record that CP1's fast path reads. Not valid
for `qa` or `docs`.

`--personas [chen,weber,...]` (QA only, never with `--joint`) takes an optional
comma list of the seven personas, by last or first name, case-insensitive: `chen`,
`weber`, `sharma`, `mueller`, `rodriguez`, `takahashi`, `gruber`. No list runs all seven.
`gruber` (standards) checks the diff against the project rules passed as `--ground-truth`
(`docs/GUIDELINES.md`, `AGENTS.md`), and always against a fixed smell baseline (Fowler) whose
findings are `low` judgement calls that a project rule overrides; without a rules file it
also reports a `missing-baseline` finding. With `--diff-base`, a panel over an empty diff
exits 1 before any provider probe or worker (a wrong `.base_sha` costs nothing). A subset runs in canonical order (the first chosen persona is the
quota probe), keeps the batching by `resources.max_parallel_commands`, and adds a
`personas` array to the `.cross_review[]` record (absent = all seven). An unknown or
empty name exits 64 before any worker starts. The internal QA profile chooses the
subset for compact-track PROJs.

After P0, omit `--author-provider` and use `--author-key` to resolve authorship
from state.json. That is the persistent gate path: findings are added only via
`factory findings`, and the round is appended only via `factory state`.

When the caller knows the author but must persist the review, pass both
`--author-provider <claude|codex|antigravity>` and `--persist`. `--require-provider codex`
or `claude` makes an unavailable/opposite fallback fail rather than silently
replacing the required reviewer. For Claude-authored QA, use `qa --personas`:
it launches seven separate Codex reviews (the first alone as a quota probe, the other six in parallel batches of `resources.max_parallel_commands`, default 2). If Codex is unavailable,
the script prints a degraded-mode warning, records `degraded_fallback: true`,
and runs the same seven personas on the strongest Claude model, even when that is
the author model (`CLAUDE_MODEL_RANK`, default `fable opus sonnet`; override with
`CLAUDE_REVIEW_MODEL`); the QA caller must tell the user
that independent-provider review was unavailable. Codex-authored QA launches
seven separate Claude reviews; when Claude is missing, unauthenticated or runtime quota-exhausted it runs seven
separate Codex reviews instead, flagged degraded. Other Codex-authored modes
still fail closed without Claude. Keep `--require-provider`
for handoffs where a fallback must instead stop the gate.

Authentication is not an inference-capacity probe. Adapters return exit 75 for
recognized failed quota/rate-limit/capacity responses; other failures stay closed.
Every failed adapter emits a sanitized `cross-review-failed-attempt` JSON record
on stderr (mode, round, actual provider/model, classification, exit code and time).
Retain the command log. Failed attempts never append a completed review round.
Unpinned `qa --personas` may restart all seven personas once on the other available
provider, recording genuine reviewer attribution and `degraded_fallback: true`;
discard the partial failed panel. Stop at the first failed worker, with no
same-provider retries or retry fan-out. Required-provider pins and non-QA modes,
including documentation truth gates, fail closed on runtime unavailability.
The existing pre-launch model-opposite fallback for Claude-authored non-QA
reviews remains explicit and must differ from the author model.

```bash
bash scripts/factory review docs <X> <theme> \
  --artifacts docs/ARCHITECTURE.md docs/PRODUCT.md docs/GUIDELINES.md \
  --author-key docs-delta \
  --diff-base "$(bash scripts/factory state get <X> <theme> .base_sha)" \
  --diff-paths . ':(exclude)specs/**' ':(exclude)**/*.test.*' \
    ':(exclude)**/*.spec.*' ':(exclude)tests/**' ':(exclude)e2e/**' \
  --round 1
```
