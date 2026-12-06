---
name: beerfac_intake
description: "Bootstrap the curated context baseline for a brownfield repo (existing code): scan the code and draft ALL curated docs with per-statement provenance markers, interview the developer through every gap/assumption/inconsistency, reconcile via the checkpoint loop, then seal as the initial curation baseline commit. Use when: (1) a repo has code but no curated docs/ baseline (docs/PRODUCT.md missing), (2) an explicit drift audit of the curated docs is requested. Not for: a new repo without code (use beerfac_bootstrap), per-PROJ documentation (use beerfac_documentation), ongoing doc updates (P7 curation owns those), plan approval (use beerfac_implementing, which runs Checkpoint 1)."
---

# Intake — Bootstrap the Curated Context Baseline

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Intake runs before any PROJ exists and writes no PROJ folder. Commit artifacts there (`git -C <projects> …`), apart from the code.

**One code repo per run.** Run intake inside the checkout of the code repo it
documents; `<repo>` is the folder name of `git rev-parse --show-toplevel`. Stop
and ask which code repo is meant when there is no git top level (the top folder
of a multi-repo workspace, the one with `WORKSPACE.md`), or when it is the checkout
of `<projects>`, of the system docs or of the factory. Never guess a repo name.
`bash @SKILLS_HOME@/beerfac_factory/scripts/factory mode` shows the mode and both folders:

| | Single repo | Multi-repo |
|---|---|---|
| Working space `<intake>` (drafts, `decisions.md`) | `specs/intake/` in the repo | `<projects>/intake/<repo>/` |
| Sealed baseline | the repo's `docs/` and root `AGENTS.md` | the same, in the code repo |
| System docs entry | none | this repo's entry in the system docs (see [System docs entry](#system-docs-entry-multi-repo)) |
| Seal commits | one, in the repo | one per repo touched (see Seal step 3) |

`factory check intake` looks for `<intake>` in the same place. The baseline always
stays in the code repo, also in multi-repo: every later phase reads it from the
checkout it works in. The system docs (`factory config FACTORY_DOCS_DIR`) describe
the product across repos and get only this repo's entry.

## Session Boundary

Finish this skill's checks, cross-review and user review in this session, then stop: do not start another producing skill (`/compact` is not a new session). End with a copyable start prompt naming the next skill, the PROJ, its input artifact paths and any blockers; when blocked, name the owning skill and issue instead of claiming readiness. Write no separate session-context file.


Owns the brownfield bootstrap of the agent workflow (CONCEPT.md §3).
Produces the ONE curated docs baseline that every later phase injects
into implementers — as early as possible, while the codebase is small
and the interview is cheap. After the seal, P7 curation owns ALL
updates; this skill is re-run only as a deliberate drift audit, never
automatically.

**The core principle: extraction and interview are two different
sources, and this skill needs both.** Code tells what IS. Only the
developer tells what is INTENDED — product scope and non-goals, security
requirements, which of two inconsistent conventions is the rule going
forward. This is a collaborative session, not a batch job.
<!-- only:codex -->

## Codex Adaptation

This skill is aligned with the Claude variant. In Codex:

- Reusable skill assets live under `~/.agents/skills/...` instead of
  `~/.claude/skills/...`.
- No AskUserQuestion tool and no Explore subagents: run the prepare step
  (the three scan passes and the drafting) and the apply step inline, and
  run the interview as numbered question blocks in the conversation (one topic per block, wait for the
  answers before the next block).
- Everything else — provenance markers, the interview queue, the
  checkpoint reconcile, the seal check — is identical.
<!-- /only -->
<!-- only:antigravity -->

## Antigravity Adaptation

This skill is aligned with the Claude variant. In Antigravity:

- Reusable skill assets live under `@SKILLS_HOME@/...`.
- Start the prepare and apply subagents with `invoke_subagent` (`TypeName: "self"`,
  fresh context) and wait for each result; the scan passes may use the built-in
  `research` subagent to locate code. Inline where subagents are unavailable.
- Use `ask_question` for multiple-choice choices and numbered question blocks
  in the conversation for open-ended items (one topic per block, wait for the
  answers before the next block).
- Everything else — provenance markers, the interview queue, the
  checkpoint reconcile, the seal check — is identical.
<!-- /only -->

## Output (the baseline — all nine files)

| File | Content | Cap |
|---|---|---|
| `docs/PRODUCT.md` | what the product is, for whom, non-goals | ½ page (≤30 non-blank lines) |
| `docs/ARCHITECTURE.md` | the load-bearing architecture truths as current state, in the sections `Stack` (first; a `Layer | Choice | Version | Notes` table with versions read from the lockfile, never from memory, plus the project commands) · `System shape` · `Data ownership` · `Invariants`; details → `docs/architecture/` | ≤200 lines |
| `docs/GUIDELINES.md` | target-state rules by topic + `## Traps` (≤10 top-level list entries, each `Don’t X → instead Y — why it happens here`; use the [trap test](../../../CONCEPT.md#trap-test-and-rule-placement)) | ≤120 lines |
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

## System docs entry (multi-repo)

Only when `factory config FACTORY_DOCS_DIR` prints a folder (`<docs>` below).
Intake also keeps this repo's entry in the repository map of
`<docs>/ARCHITECTURE.md`, so the product-wide picture knows the repo:

- **Role:** one line, what this repo is responsible for.
- **Owns:** the data and services it is the source of truth for.
- **Neighbours:** every repo it talks to, with the contract (API, events, sync,
  shared database) and the direction.
- **Baseline:** a link to the repo and its `docs/ARCHITECTURE.md`.

Draft it as `<intake>/system-docs-entry.md`, with provenance markers like
every baseline draft; its markers and gaps join the interview queue. A neighbour
contract that the code shows but the system docs contradict is an inconsistency
for the queue too. Intake adds or updates this repo's entry only: other repos'
entries and every other system docs page stay untouched, and a contradiction
in them is recorded in `decisions.md` for the system docs' owner instead. When
`<docs>/ARCHITECTURE.md` has no repository map, ask the developer where the
entry goes; never restructure the system docs. A drift audit updates the
existing entry the same way.

## External workspace context (optional)

When routed by `beerfac_handoff-refinement`, use its [workspace contract](../beerfac_2e_handoff-refinement/references/workspace-contract.md). This lifecycle is per code repository, independent of incoming features. Reuse a complete team-accepted baseline at its recorded commit; check visible intake branches/PRs and coordinate with their owner before starting another. Resume incomplete/interrupted intake even when `docs/PRODUCT.md` already exists, preserving the interview, merge and seal rules below. Missing documents alone do not authorize overwriting existing ones. A new handoff never triggers a fresh intake or drift audit; suspected drift requires an explicit audit request.

Read external product requirements as proposed future context only. Never document unimplemented requirements as current code truth. The repo's `docs/PRODUCT.md` states its responsibility and may reference shared product context without rewriting product-owned feature requirements. When `bash @SKILLS_HOME@/beerfac_factory/scripts/factory config FACTORY_DOCS_DIR` prints a folder, read the system docs there on this repo's role and its neighbours as shared context: cite them, never copy them into `docs/`, and the code stays the current truth. The only thing intake writes there is this repo's own entry (previous section). Coordination-only repositories are exempt from application intake. A planned code repository is stood up by `beerfac_bootstrap` (0c) once its checkout exists and never runs intake; until then it stays blocked.

At handoff, report the local seal commit/check evidence separately from any accepted team revision and its review evidence. An unmerged PR or local seal is not team acceptance. Return those facts to workspace onboarding with a copyable next-session prompt; do not update feature state or auto-run intake in another repo. These team rules add no PR gate to standalone linear intake.

## Workflow

### 0. Precondition

- No curated baseline yet (`docs/PRODUCT.md` missing), an existing incomplete/interrupted intake to resume, OR the user
  explicitly asked for a drift audit of the existing baseline.
- Working space: `<intake>/` (drafts + decision log). This is
  pre-PROJ — there is **NO state.json**; beerfac_concept (1) creates one per PROJ.
- Drift audit variant: draft the delta against the existing docs instead
  of from scratch; everything else (interview, checkpoint, seal) is the
  same path.

### 1. Prepare (subagent): scan, draft, build the queue

Spawn ONE prepare subagent (foreground; inline where subagents are
unavailable, as in the checkpoint **Roles**). It runs the scan and the
drafting below and returns only the numbered interview queue (≤ 300
tokens plus artifact paths) — scan output and drafts never sit in the
interview session.

Run three read passes over the repo (spawn Explore agents where useful —
they locate, the prepare subagent judges):

- **Arch Hat:** entry points, module boundaries, data flow, persistence,
  integrations → ARCHITECTURE draft (+ `docs/architecture/` for detail).
- **QA Hat:** test setup, error-handling patterns, validation, auth →
  test-conventions + security-baseline drafts.
- **component-scout:** run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory render registry` (it
  scans every outermost `components/` folder under `src/`; nested app root:
  `bash @SKILLS_HOME@/beerfac_factory/scripts/factory render registry <app> --out docs/components.md`), then
  write the missing doc blocks into the components it reports as
  undocumented (purpose + "not for" are interview material, not
  extractable) and regenerate → components.md registry;
  design tokens (tailwind config, CSS custom properties) →
  DESIGN-SYSTEM draft. If no real tokens exist, write a pointer to the
  **beerfac_frontend-design** skill (1c) instead of inventing a design system.

Draft the nine baseline files into `<intake>/` as applicable: the seven
core files, including `review-checklist.md`, are always required; the two UI
files follow the component-directory condition in the output table above.
With a system docs folder, also draft `system-docs-entry.md`
(see [System docs entry](#system-docs-entry-multi-repo)).
Put a provenance marker on EVERY statement:

- `[extracted: <file:line evidence>]` — derived from code/README/git
  history, with the evidence reference
- `[assumed]` — plausible inference that needs developer confirmation
- `[gap: <question>]` — cannot be derived from code; must be asked

While drafting, collect every detected **inconsistency** (e.g. "errors
via Result type in ~60% of modules, thrown exceptions in ~40%") into the
interview queue — never silently pick a winner.

No application code to scan → stop: a new repo is stood up and its baseline
seeded by `beerfac_bootstrap` (0c), not by intake.

### 2. Interview and reconcile (one pass)

<!-- only:claude -->
The orchestrator (this session) walks the queue ONCE with AskUserQuestion
— grouped by topic, never as one wall of questions. This is the
<!-- /only -->
<!-- only:codex -->
The orchestrator (this session) walks the queue ONCE as numbered question
blocks — grouped by topic, never as one wall of questions. This is the
<!-- /only -->
<!-- only:antigravity -->
The orchestrator (this session) walks the queue ONCE with `ask_question`
(for multiple-choice items) or numbered question blocks in chat — grouped
by topic, never as one wall of questions. This is the
<!-- /only -->
checkpoint loop (`references/bootstrap-reconcile.md`): every queue item
(`[gap]`, `[assumed]`, detected inconsistency) ends in exactly one of
adopt / change / reject / defer, recorded in `<intake>/decisions.md`
(`D-BOOTSTRAP-<NN>` ids, `templates/decisions.md.tmpl` frame) BEFORE the
next item. The apply subagent cascades each decision into the drafts;
the orchestrator edits no draft.

- Every answer becomes a GUIDELINES rule (or a PRODUCT/ARCHITECTURE
  statement, wherever it belongs).
- For inconsistencies: the developer picks the rule going forward; the
  LOSING pattern becomes a **Known Debt** note in the `review-checklist` draft
  in `<intake>/`; the seal step promotes it to `docs/review-checklist.md` —
  recorded, not silently rewritten.
- `[assumed]` items the developer confirms lose their marker; corrected
  ones are rewritten from the answer.

### 3. Seal

1. Move the reconciled drafts to their final locations (`docs/*`, root
   `AGENTS.md`) and STRIP all provenance markers — they are working
   syntax, the sealed baseline never carries them. With a system docs
   folder, write the reconciled entry into the repository map of
   `<docs>/ARCHITECTURE.md`, also without markers.
2. `bash scripts/factory check intake` (no `scripts/factory` yet: use
   `@SKILLS_HOME@/beerfac_factory/scripts/factory`, which finds the helpers in the
   installed skills). It verifies the nine baseline files subject to the
   output table’s UI condition: seven core files always exist (including
   `review-checklist.md`), plus both UI files when component directories exist;
   zero residual markers; `<intake>/decisions.md` carries
   `D-BOOTSTRAP` reconcile decisions (undiscussed drafts never seal),
   file caps hold. Red → fix, re-run; NEVER seal past a red check.
3. Commit, with the message `docs: intake baseline — initial curated docs`:
   - Single repo: one commit in the repo with `docs/`, root `AGENTS.md`
     and `specs/intake/`.
   - Multi-repo: one commit per repository, never one across them: the code
     repo (`docs/`, root `AGENTS.md`); `git -C <projects> …` for `<intake>/`;
     with a system docs folder, `git -C <docs> …` for `ARCHITECTURE.md`
     (message `docs: <repo> repository map entry`). Report every commit.

From here on, P7 curation owns every docs/ update.

→ NEXT ACTION: start the first PROJ through the pipeline (**beerfac_guide**
routes it); at P0 the setup subskill compiles this baseline into the
context bundles.

## Failure Behavior

- The interview cannot proceed (developer unavailable) → leave the
  marked drafts in `<intake>/`, write one line to `<intake>/README.md`
  noting the open queue — the drafts are resumable; nothing is
  half-sealed into `docs/` or the system docs.
- `factory check intake` red → the baseline stays uncommitted; fix and
  re-run. The check is idempotent.
