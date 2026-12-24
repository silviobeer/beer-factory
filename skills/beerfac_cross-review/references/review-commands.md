# Review commands and failure recovery

## Concept and requirements

Replace placeholders and use the actual author. The examples assume the current provider wrote the artifacts. Include only existing optional sources. Add `--persist` to explicit-author calls that must record a round in existing state.

Supply source artifacts that establish truth through `--ground-truth`; the
script embeds both artifacts and ground truth with `cat -n` line numbers. A
`--diff-base` embeds that git diff. Add `--diff-paths` with normal Git
pathspecs for large PROJs; the prompt names every changed path omitted by that
scope. Embedded material defaults to a 900,000-byte ceiling and fails before
the provider call rather than truncating. The reviewer has no need or
permission to run commands, making read-only behaviour independent of sandbox
support.

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review concept <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md \
  --ground-truth <projects>/PROJ-<X>-<theme>/0_context/existing-state.md \
  --author-provider @PROVIDER@ --author-model "<writer-model>" --round 1
```

For requirements, review the complete PRD set against the concept and the
compact UI contracts that exist. Prefer `implementation-handoff.md`, sitemap,
layout decision, and design language over embedding every mockup HTML file:

```bash
BASE="<projects>/PROJ-<X>-<theme>"
PRDS=()
for file in "$BASE"/2_PRDs/PROJ-<X>-PRD-*.md; do
  case "$file" in *-review-decisions.md) continue ;; esac
  [ ! -f "$file" ] || PRDS+=("$file")
done
TRUTH=("$BASE/1_concept/PROJ-<X>-concept.md")
for file in "$BASE"/1d_prototypes/{implementation-handoff.md,sitemap.html} \
  "$BASE/1b_visual-companion/layout-decision.md" "$BASE/1c_design/design-language.md"; do
  [ ! -f "$file" ] || TRUTH+=("$file")
done
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review requirements <X> <theme> \
  --artifacts "${PRDS[@]}" --ground-truth "${TRUTH[@]}" \
  --author-provider @PROVIDER@ --author-model "<writer-model>" --round 1
```

Verify the PRD set is complete. Include shared design files and local deltas when applicable. For technical work, put the concept under `--artifacts` with the PRDs, supply baseline evidence under `--ground-truth` and add `--also-focus concept --persist`.

## Architecture, plans and combined reviews

Use `architecture` with the concept, every PRD in `2_PRDs/`, and the curated
`docs/ARCHITECTURE.md` and `docs/GUIDELINES.md` as ground truth; `plan` takes
the architecture and the same PRDs. Feasibility and traceability are only
checked against what is supplied, so a PRD left out is a requirement nobody
reviews. If an optional input does not exist, omit it; do not invent a
replacement.

`--also-focus <concept|requirements|architecture|plan,...>` appends the review
focus of further artifact kinds to the primary mode's, so one run reviews a
combined set (used by beerfac_concept's compact track: `architecture --also-focus
concept,requirements`). The mode stays the primary one: it picks the ledger
folder and the `.cross_review[]` record for persistent runs. Not valid
for `qa` or `docs`.

## QA panels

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

## Authorship and recovery

When authorship is in state, omit `--author-provider` and use `--author-key` to resolve authorship
from state.json. That is the persistent gate path: findings are added only via
`factory findings`, and the round is appended only via `factory state`.

When the caller knows the author but must persist the review, pass both
`--author-provider <claude|codex|antigravity>` and `--persist`. `--require-provider codex`
or `claude` makes an unavailable/opposite fallback fail rather than silently
replacing the required reviewer. QA normally uses one fresh reviewer. When explicitly requested, the optional Claude-authored `qa --personas` mode works as follows.
it launches seven separate Codex reviews (the first alone as a quota probe, the other six in parallel batches of `resources.max_parallel_commands`, default 2). If Codex is unavailable,
the script prints a degraded-mode warning, records `degraded_fallback: true`,
and runs the same seven personas on the strongest Claude model, even when that is
the author model (`CLAUDE_MODEL_RANK`, default `fable opus sonnet`; override with
`CLAUDE_REVIEW_MODEL`); the QA caller must tell the user
that independent-provider review was unavailable. The optional Codex-authored panel launches
seven separate Claude reviews; when Claude is missing, unauthenticated or runtime quota-exhausted it runs seven
separate Codex reviews instead, flagged degraded. Other Codex-authored modes
still fail closed without Claude. Keep `--require-provider`
for handoffs where a fallback must instead stop the gate.

Authentication is not an inference-capacity probe. Adapters return exit 75 for
recognized failed quota/rate-limit/capacity responses; other failures stay closed.
Every failed adapter emits a sanitized `cross-review-failed-attempt` JSON record
on stderr (mode, round, actual provider/model, classification, exit code and time).
Retain the command log. Failed attempts never append a completed review round.
Unpinned `qa --personas` may restart the selected panel once on the other available
provider, recording actual reviewer attribution and fallback status;
discard the partial failed panel. Stop at the first failed worker, with no
same-provider retries or retry fan-out. Required-provider pins and non-QA modes,
including documentation truth gates, fail closed on runtime unavailability.
The existing pre-launch model-opposite fallback for Claude-authored non-QA
reviews remains explicit and must differ from the author model.

## Documentation

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review docs <X> <theme> \
  --artifacts docs/ARCHITECTURE.md docs/PRODUCT.md docs/GUIDELINES.md \
  --author-key docs-delta \
  --diff-base "$(bash @SKILLS_HOME@/beerfac_factory/scripts/factory state get <X> <theme> .base_sha)" \
  --diff-paths . ':(exclude)specs/**' ':(exclude)**/*.test.*' \
    ':(exclude)**/*.spec.*' ':(exclude)tests/**' ':(exclude)e2e/**' \
  --round 1
```

## Routing and output integrity

- Claude-authored artifacts go to Codex; Codex-authored artifacts go to Claude.
  An `antigravity` author routes by `--author-model`: a Claude model
  (`claude`, `opus`, `sonnet`, `haiku`, `fable` in the id) like a Claude author;
  any other model (Gemini, or none given) to the strongest Claude model, or to
  Codex when Claude is unavailable, both another vendor and so not degraded
  (also for a QA panel restarted on the other provider). Pass the model.
  `--joint` runs both independently. If Codex is unavailable, the strongest
  Claude model that is not the author model is chosen automatically (QA personas
  take the strongest model even when it is the author model; rank
  `fable opus sonnet`, alias or full id compared by substring); that is marked
  as a degraded persistent review. Any route that selects Claude verifies CLI
  availability and authentication before launching the review.
- `qa --personas` starts seven independent workers (security, principal
  engineering, performance, reliability, architecture, minimalism, and standards), rather
  than asking one reviewer to impersonate a panel. The Claude-authored route
  prefers Codex and falls back loudly to seven Claude workers only when Codex is
  unavailable.
- The Claude adapter requests validated `--output-format json` plus a JSON
  Schema, then normalizes `structured_output.findings` to the shared JSON Lines
  contract. Both adapters reject zero findings, `review-blocked`, recognizable
  Bubblewrap or user-namespace failures, and any output that mixes
  `review-clean` with a finding.
- Findings are deduplicated by `category + file + line + summary` before they
  reach stdout or the ledger. `review-clean` is a liveness marker, never a
  finding.
- Review prompts stream to both provider CLIs with a default 900,000-byte
  embedded-material ceiling. Set `CROSS_REVIEW_MAX_CONTEXT_BYTES` when the
  selected provider has a different verified limit (`0` means consciously
  unlimited). `--diff-paths` scopes large diffs and always tells both operator
  and reviewer which changed paths were omitted.
  Claude Code itself imposes a 10 MB stdin transport ceiling; the Claude
  adapter detects it before launch and fails with the exact cause rather than
  truncating or silently narrowing review scope.

For QA, `--diff-base` also embeds a current status-plus-diff snapshot with its
exact command/pathspecs, matched tracked-path count and HEAD. Distinguish a
clean change stream from zero selected paths; endpoint matching proves only
no net selected status/diff change. It does not certify unrecorded earlier endpoints,
transient reverted writes, untracked-file content changes, ignored/excluded paths or HEAD movement.

## Finding locations

| Review | Ledger |
|---|---|
| Concept | `1_concept/findings.json` |
| Requirements | `2_PRDs/findings.json` |
| Architecture and plans | `3-4_plan/findings.json` |
| Implementation, CodeRabbit, Sonar and debt | `5_progress/findings.json` |
| QA | `6_qa/findings.json` |
| Documentation | `7_documentation/findings.json` |
| Delivery | `8_delivery/findings.json` |

`factory findings list` aggregates these files without writing a central copy.
IDs remain unique per PROJ; status and attempt updates find the owning file
automatically. Use `list --stage <mode>` for one stage. Review the aggregated
ledger when reconciling open findings. Retain fixed and deferred records in
their original folder.
