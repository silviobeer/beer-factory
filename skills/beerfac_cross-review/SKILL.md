---
name: beerfac_cross-review
description: "Independently review a concept, PRDs, architecture, wave plan, QA evidence or documentation and record actionable findings."
---

# Cross-review

Give the producing skill an independent, read-only assessment. Identify the author and mode, review the current revision against source evidence, and return findings to the owner. Never count self-review as independent. If a required independent reviewer or mandatory provider is unavailable, stop.

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Every artifact path below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ; when the PROJ is not given, ask which one to use (existing or new) instead of guessing. Commit artifacts there (`git -C <projects> …`), apart from the code.

## Artifact Language

In requirements, architecture, plan, QA and documentation mode, write finding
summaries and review records in English, even for non-English source material.
Flag newly authored non-English prose in artifacts from Step 2 onward; preserve
paths, identifiers, quoted evidence and intended product localization. Concept
reviews keep the concept's chosen language. Preserve already CP1-sealed
PRD/plan ACs verbatim on resume; a later language-policy update alone must not
reopen approval. New records remain English; changing sealed canonical ACs
requires explicit user authorization and the owning review. User-facing
explanations may use the user's language.

## Modes

| Mode | Artifact | Review focus |
|---|---|---|
| `concept` | `1_concept/PROJ-<X>-concept.md` | product coherence, buildability, boundaries, grounding |
| `requirements` | the complete `2_PRDs/PROJ-<X>-PRD-*.md` set | concept and UI traceability, positive and negative ACs for each story, edge behavior, cross-PRD consistency, architecture leakage |
| `architecture` | `3-4_plan/PROJ-<X>-architecture.md` | decisions, feasibility, traceability, risk, baseline changes, module design, quality-lens triage and answers, Release Plan completeness, Summary fidelity |
| `plan` | dev.json, wave plans and gate config | executability, coverage, sequencing, scope |
| `qa` | QA summary/evidence plus implementation diff | evidence integrity, adversarial coverage, finding quality, release decision; `--personas` runs seven isolated discipline reviewers (or the subset named by `--personas <list>`) |
| `docs` | curated documentation | factual truth, staleness, cap-gaming, durable-rule quality, whether each new Trap prevents a likely, costly or hard-to-detect mistake and gives the safer alternative |

Supply source artifacts that establish truth through `--ground-truth`; the
script embeds both artifacts and ground truth with `cat -n` line numbers. A
`--diff-base` embeds that git diff. Add `--diff-paths` with normal Git
pathspecs for large PROJs; the prompt names every changed path omitted by that
scope. Embedded material defaults to a 900,000-byte ceiling and fails before
the provider call rather than truncating. The reviewer has no need or
permission to run commands, making read-only behaviour independent of sandbox
support.

## Run it

If `scripts/factory review` has not been installed in the project yet, use
`@SKILLS_HOME@/beerfac_factory/scripts/factory review` in the commands below.
Run from the project root so artifact paths resolve correctly.

Before P0, pass the author explicitly. In an existing PROJ directory, findings
are saved through `factory findings add --stage <mode>` even without state.json.
Outside a PROJ structure (no `<projects>/PROJ-<X>-<theme>/`), report findings only;
never create a project directory, ledger or runtime state for a free-standing review.
A clean review creates no findings file.

Storage inside a PROJ:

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

## Run and reconcile

Follow [review commands and failure recovery](references/review-commands.md) for the selected mode. Supply the exact artifacts, ground truth, author identity and round. When state already records authorship, use `--author-key`. For explicit authorship and a persistent review, use `--author-provider` and `--persist`. Pin a required provider with `--require-provider`. Inspect actual attribution and disclose any degraded fallback. Failed attempts do not count as rounds.

Exit codes: `0` clean or non-blocking only; `3` Critical/High findings;
`1` infrastructure failure; `64` invalid use. Critical/High findings block the
current handoff.

The producing skill automatically reconciles findings and re-reviews with
`--round 2`, then `--round 3` while findings remain, including Medium/Low.
No confirmation is needed for another round or fixes within approved scope;
ask only when resolving a finding requires a product decision. Stop early
when there are no findings. Exit `0` alone does not mean zero findings: inspect
the emitted findings or the persisted round's `findings_added` count.
Each script invocation runs one read-only review; the producing skill applies
fixes between calls (QA returns repairs to the supervisor). On persistent
runs, update finding status through `factory findings` before re-review.
Three rounds is the automatic maximum: remaining Critical/High findings block handoff
and go to the human; remaining Medium/Low findings are reported or deferred
as debt. Additional manually requested rounds have no limit: continue with
`--round 4`, `--round 5`, and so on, preserving the same finding and handoff
gates. A manual request authorizes the requested rounds, not an unbounded
automatic loop. Infrastructure failures are not completed review rounds.

**Applying a finding: reconcile, don't narrate.** Rewrite the affected section of
the artifact as if it were correct the first time. Never leave "Correction
(post-review)," "Post-cross-review addition," "an earlier draft said X," or similar
narrated-diff scaffolding in the artifact itself — that turns every future reader
into an archaeologist who has to reconstruct current truth from a change log. The
round's findings and the fix are already recorded in the cross-review output
consumed at handoff time; the artifact only needs to be correct, not annotated with
its own history.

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
