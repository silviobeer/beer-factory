---
name: beerfac_delivery
description: "Run P8 delivery for a finished PROJ: probe merge conflicts against main in a throwaway worktree, render the PR body from state.json + findings.json, open the pull request (GitHub) or merge request (GitLab) via gh or glab, poll its CI with a bounded fix loop, and reconcile Checkpoint 2 review comments. Use when: (1) beerfac_documentation (7) is complete and committed on the PROJ branch, (2) CI turned red on an open PROJ PR and needs the bounded fix loop, (3) PR review comments came back and need the CP2 reconcile loop. Not for: implementing stories (use beerfac_implementing), QA (use beerfac_qa), writing docs (use beerfac_documentation), plan approval (use beerfac_implementing, which runs Checkpoint 1)."
---

# Delivery — P8: Conflict Probe, PR, CI, Checkpoint 2

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Every artifact path below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ; when the PROJ is not given, ask which one to use (existing or new) instead of guessing. Commit artifacts there (`git -C <projects> …`), apart from the code.

## External handoff inputs (conditional)

For `external-handoff.json`, read [the receiving input contract](../beerfac_2e_handoff-refinement/references/input-contract.md). Revalidate pinned inputs and applicable blockers before delivery. Record repository key, baseline/response revision, external dependencies, compatible implementation revisions, release order and integration evidence in the delivery evidence supplied to the existing renderer; PR bodies and reports still come only from template scripts.

Keep this run's state and PR local to its owning repository. Report repo delivery separately from integrated feature acceptance. The coordination location must account for every source requirement and required integration check across repos before claiming whole-feature completion; one green PR is insufficient. New upstream answers or concurrent changes require reconciliation and affected checks, not a last-write-wins approval. No automatic cross-repo merge or deployment is implied.

## Artifact Language

From `beerfac_write-prd` (Step 2) onward, write all newly authored artifacts
in English: PRDs, plans, decision records, handoff packages/prompts, findings,
worker reports, QA evidence summaries, documentation and PR descriptions.
Converse with the user in their language. Preserve identifiers, file paths,
verbatim source evidence and the product's required UI/localization language.
Concepts and discovery inputs may use another language; derive English artifacts
from them. Before CP1 approval, return non-English canonical PRD ACs to
`beerfac_write-prd` for an approved English revision before downstream
verbatim copying. On resume after CP1 is sealed, preserve approved PRD/plan ACs
verbatim; a newer language policy alone must not reopen approval. New records
remain English. Change sealed canonical ACs only through an explicit user-
authorized revision and the owning review; never silently translate them.
External received ACs are quoted evidence: preserve their source language even
before CP1; the local-authoring language revision rule above does not authorize
translation or rewriting of an immutable package.


Owns the P8 phase (CONCEPT.md §4): the last autonomous phase before the
second human checkpoint. Everything human-facing here is rendered from
data — the PR body comes from `state.json` + `findings.json` via a
template script, never freehand. The human's job at CP2 is reviewing
and merging; this skill's job is making that reviewable.

<!-- only:codex -->
## Codex Adaptation

This skill is aligned with the Claude variant. In Codex: use
`spawn_agent` roles (`worker` or default) for fix tasks named `micro-fixer` —
do not assume Claude's Agent tool, `subagent_type`, or
`run_in_background` exist. Reusable skill assets live under
`~/.agents/skills/...`.

<!-- /only -->
<!-- only:antigravity -->
## Antigravity Adaptation

This skill is aligned with the Claude variant. In Antigravity: start fix
tasks with `invoke_subagent` (`TypeName: "self"`, `Role: "micro-fixer"`,
`Workspace: "inherit"` — neither `branch` nor `share`, since each fix is
committed on the PROJ branch) — do not assume Claude's Agent tool or
`run_in_background` exist. Reusable skill assets live under `@SKILLS_HOME@/...`.

<!-- /only -->
## Delegation Contract

Whenever @AGENT@ subagents are available and permitted, every delivery-time
code, test, and defect edit MUST be worker-owned, including semantic-conflict
resolution, CI/CP2 fixes, trivial edits, and integration corrections. The
delivery lead owns decomposition, dispatch, integration, deterministic
verification, gates, and operational records. Dispatch independent tasks with
disjoint ownership concurrently; serialize dependent or overlapping work (or
give the overlap to one worker). Send failed verification or integration work
back as a narrowly scoped follow-up task. The lead may edit covered files
locally only when delegation is unavailable or prohibited, and MUST report
that reason explicitly. State, ledger, PR metadata, commits, and other
operational records remain lead-owned through their existing commands.

## Input

- `<projects>/PROJ-<X>-<theme>/state.json` at `P7:done` (or `P8:*` when resuming)
- `factory findings list <X> <theme>` — the aggregate of stage-local ledgers (debt section source)
- The PROJ branch `proj/PROJ-<X>` with all commits including docs
- `.worktree` metadata from P0: dependencies are isolated in the persistent
  PROJ worktree; `.env.local`, development database, hosted-auth limits, and
  any configured dev port remain deliberately shared as recorded

## Workflow

### 0. Gate + phase transition

`bash scripts/factory state get <X> <theme> '.phase + ":" + .status'` must be
`P7:done` (or an interrupted `P8` state when resuming). Then:
`bash scripts/factory state transition <X> <theme> P8 running`

### 1. Conflict probe against main

Run `bash scripts/factory check conflicts <X> <theme>` (throwaway worktree —
it never touches real branches) and read the JSON verdict:

- `none` → continue.
- `trivial` (lockfiles/generated only) → merge `main` into the PROJ
  branch, regenerate the trivial files (e.g. re-run the package
  manager), commit, re-run the probe. It must now report `none`.
- `semantic` → ONE bounded resolution attempt using
  `api-contracts.md`/the PROJ architecture as the reference. Resolved →
  commit + re-probe. Unresolved → record the affected files as a risk
  assessment in state (`.merge_danger.notes`, step 3) so it renders into the
  PR body, and continue to PR creation — the human decides at CP2. A
  semantic conflict is a planning signal; note it for the retrospective.

### 2. Complete the ledger before rendering

1. `bash scripts/factory findings harvest <X> <theme> --stage delivery` — collect `debt:` markers
2. `bash scripts/factory findings auto-defer <X> <theme>` — open Medium/Low → debt (§8)
3. `bash scripts/factory findings stats <X> <theme>` — **open_blocking MUST be 0.**
   If not, P8 must not deliver: route back to the P6 fix loop; after
   three failed repairs on the same finding it is a stop condition.

### 3. Create the PR — body rendered, never freehand

The PR is a GitHub pull request or a GitLab merge request, whichever host
`origin` is on (`FACTORY_FORGE` overrides; `gh` or `glab` must be signed in).
Create, view, poll and read it only through `scripts/factory pr create`, `scripts/factory pr view` and `scripts/factory pr comments`, which
speaks both. `state.json` (`.pr`), `factory render pr` and this skill keep the
name PR for it; `.pr.number` is the pull request number or merge request iid.

<HARD-GATE>
1. Record the reviewer-facing data in state (the ONLY place free text enters;
   the three sections below open the PR body, so a reviewer can judge the
   merge without reading the rest). Use the user's domain language, skip
   preambles, keep prose brief:
   - **Summary:** `bash scripts/factory state set <X> <theme> .summary "<2–4 sentences: what was built, notable decisions>"`.
     The renderer adds the tree of changed files from `base_sha`. Add
     `.summary_visual` only when one picture says more than the tree: ONE
     fenced code block of at most 40 lines — the smallest view that makes the
     point (pseudocode for logic, a call tree for control flow, a component
     tree for UI structure, a file tree for a broad refactor, mermaid for
     interaction or data flow, or a `diff`-marked version of one of these when
     the point is what changes).
   - **Evidence:** `.evidence` is a JSON array of
     `{"claim": "…", "before": "<exact test or command and its failing result>", "after": "<the same, passing>", "ref": "<optional path in the PROJ folder>"}`,
     one entry per behavior change that matters, taken from the TDD red/green
     runs, the Ralph evidence and QA. Test or command output only: no screenshots
     in the PR. Nothing to show (a pure refactor) → leave it unset; the PR then
     says so instead of implying proof.
   - **Merge Danger:** `.merge_danger` is
     `{"door": "one-way|two-way", "blast_radius": "<one word>", "notes": "<optional ramifications, semantic-conflict risk from step 1>"}`.
     Two-way: cheap to roll back. One-way: destructive or hard to reverse
     (data migrations, dropped columns, removed public API, published
     artifacts). Blast radius is who or what breaks if it goes wrong
     (consumers, layout, mobile, billing …). The renderer lists diff signals
     (migrations, API contracts, dependency manifests, pipeline/env config) and
     warns when a migration meets `two-way`; weigh them, do not copy them.
   Optionally record doc changes: `bash scripts/factory state set <X> <theme> .docs_changed '["docs/ARCHITECTURE.md", …]'`
2. `git push -u origin proj/PROJ-<X>`
3. `bash scripts/factory render pr <X> <theme> > /tmp/pr-body.md` (its Release plan section is the architecture's `## Release Plan`: the `code` steps listed as shipped, every other step a checkbox for whoever merges and deploys)
4. `bash scripts/factory pr create proj/PROJ-<X> main "PROJ-<X>: <theme>" /tmp/pr-body.md`
   It prints `<N> <url>`: the pull request number or merge request iid and its URL. The source
   branch must outlive the merge: the post-merge cleanup verifies the worktree against it.
5. Record it: `bash scripts/factory state set <X> <theme> .pr '{"number": <N>, "url": "<url>", "ci": "pending"}'`

Never write the PR description by hand and never edit the rendered body
— fix the data (state/ledger) and re-render instead. Mode B (Jira)
sync-back is Stage 3 — do not improvise ticket comments.
</HARD-GATE>

### 4. CI polling with a bounded fix loop

Run `bash scripts/factory check ci <pr-number>`:

Record every poll result so the run's CI cycles stay measurable:
`bash scripts/factory state append <X> <theme> .pr.ci_rounds '{"at":"<iso>","result":"green|red|timeout","failing":["<check>"]}'`
(`failing` only on red).

- Exit 0 (green) → `bash scripts/factory state set <X> <theme> .pr.ci green`, continue.
- Exit 1 (red) → the script printed every pipeline that did not succeed and, per failed job (the
  "check" below), the
<!-- only:claude -->
  last 200 verbatim lines of its log in one pass. Dispatch a `micro-fixer` per
  failing check immediately, concurrently (disjoint ownership — §5 spawn
  tiering, no context pack), with EXACTLY that check's verbatim output +
  affected file paths. Each fixer commits its own fix. **Push once, only
  after every fixer in this round has committed** — a push before the
  round is complete starts new pipelines (and external status checks such as
  a review bot) for jobs that already finished, restarting the wait for no reason.
  Then re-poll once. **Max 3 attempts** (one attempt = one
  dispatch-fix-push-repoll round); the 4th red on the same check is a
  stop condition (§8).
<!-- /only -->
<!-- only:codex,antigravity -->
  last 200 verbatim lines of its log in one pass. Dispatch a fix task named
  `micro-fixer` per failing check immediately, concurrently (disjoint
  ownership — §5 spawn tiering, no context pack), with EXACTLY that
  check's verbatim output + affected file paths. Each fix task commits
  its own fix. **Push once, only after every fix task in this round has
  committed** — a push before the round is complete starts new pipelines
  (and external status checks such as a review bot) for jobs that already
  finished, restarting the wait for no reason. Then re-poll once. **Max 3
  attempts** (one attempt = one dispatch-fix-push-repoll round); the 4th
  red on the same check is a stop condition (§8).
<!-- /only -->
- Exit 2 (timeout) → stop condition; record `.pr.ci timeout`.

### 5. Seal the autonomous part

The P8 seal changes the PR head, so the earlier green result no longer proves
the final commit. Transition, commit, and push the seal, then poll CI again:

```bash
bash scripts/factory state set <X> <theme> .worktree.cleanup_status removed
bash scripts/factory state set <X> <theme> .worktree.cleanup_reason \
  '"removed after final CI, upstream-head, and clean-tree verification"'
bash scripts/factory state transition <X> <theme> P8 done
git -C <projects> add PROJ-<X>-<theme>/state.json
git -C <projects> commit -m "chore(PROJ-<X>): seal P8 delivery"
git -C <projects> push # with <projects> outside the repo, the PR head stays as it was
FINAL_CI_HEAD=$(git rev-parse HEAD)
bash scripts/factory check ci <pr-number> 1800 "$FINAL_CI_HEAD"
[ "$(git rev-parse HEAD)" = "$FINAL_CI_HEAD" ]
[ "$(bash scripts/factory pr view <pr-number> | jq -r .sha)" = "$FINAL_CI_HEAD" ]
```

Only exit 0 from that final poll makes `P8:done` valid. A red/timeout reopens
delivery work; immediately run
`scripts/factory worktree retain <X> <theme> "<exact final-CI reason>"` so the
preserved worktree records why cleanup was refused. Do not claim the previous
head's CI as evidence for this one.

After exit 0, keep the persistent worktree while the PR is open so review
follow-up can use it. After the human merges, rerun P8 (or `auto`) to repeat
the exact-head checks and remove the worktree only through the safety helper:

```bash
scripts/factory worktree cleanup <X> <theme> --ci-verified-head "$FINAL_CI_HEAD"
```

The helper exits 2 without changing `P8:done` while the authoritative
`factory pr view` state is `opened`; runner-managed P8 treats that as a successful
waiting state and prints the post-merge rerun command. Cleanup proceeds only
when the authoritative state is `merged`.

The poll is bound to the pre-poll local/PR head and rechecks the PR head after
all workflows finish; the two explicit comparisons above also reject a local
or remote head change between poll and cleanup. The helper additionally
requires `.pr.ci == "green"`, `P8:done`, authoritative `MERGED` PR state, the sealed
`removed` intent, the expected branch/registration, an identical pushed
upstream commit, and a clean tree. It removes only the registered worktree
(including its reproducible ignored dependencies and managed env symlink) and
keeps the branch. On any failed predicate it changes the retained worktree to
`cleanup_status: "retained"` via `factory state`, records the exact reason, moves a
sealed P8 to `P8:blocked`, and prints the safe P8-resume action. Resume P8 so it
reseals, pushes, and re-polls the new exact HEAD; a direct cleanup retry against
the now-dirty retained state is intentionally impossible. Never substitute
`git worktree remove --force` by hand.

When `FACTORY_RUNNER_MANAGED=1`, do not call cleanup in the writer lane.
The runner repeats the final CI poll after the lane exits and performs this
same guarded cleanup; this avoids deleting the runner's current filesystem
before it has verified the P8 seal.

The run is then waiting on the human. A runner-managed run emits the final PR,
CI head, open-PR waiting status, and post-merge rerun command from the sealed
state/helper result; nothing further happens autonomously.

→ NEXT ACTION: human reviews and merges the PR (Checkpoint 2 — for
overnight runs, in the morning from the run summary and the PR body). After the merge,
set this PROJ's project status to `shipped`:
`bash @SKILLS_HOME@/beerfac_factory/scripts/factory state set <X> <theme> .lifecycle shipped`, committed in the projects folder —
it is what tells `beerfac_guide` (0) that dependent PROJs are unblocked.

### 6. Checkpoint 2 — reconcile PR review comments (when they arrive)

Apply the reconcile loop of the **checkpoint** subskill
(`beerfac_5_implementing/subskills/checkpoint.md`, CP2 Variant; this skill is its
orchestrator) to the PR comments, via
`bash scripts/factory pr comments <pr-number>`:

1. Classify each comment, point by point: **fix now** / **debt** /
   **reject with rationale**.
<!-- only:claude -->
2. `fix now` → dispatch a `micro-fixer` per comment immediately,
   concurrently for disjoint files (comment verbatim + file paths each),
   verify, commit. Do not push per comment.
<!-- /only -->
<!-- only:codex,antigravity -->
2. `fix now` → dispatch a fix task named `micro-fixer` per comment
   immediately, concurrently for disjoint files (comment verbatim + file
   paths each), verify, commit. Do not push per comment.
<!-- /only -->
3. `debt` → `debt:` marker + ledger record
   (`bash scripts/factory findings add <X> <theme> --stage delivery` with status `deferred`),
   reply on the comment with the finding id.
4. `reject` → reply on the PR with the rationale — never silently ignore.
5. Append each classification to `<projects>/PROJ-<X>-<theme>/decisions.md`
   (decisions template frame) as soon as it is decided, before the next
   comment. Once every comment in the round is classified and its
   `fix now` work committed, push once and re-request review.
6. Principle-level feedback ("I never want to see this again") →
   AGENTS.md/GUIDELINES candidate through the existing approval
   pipeline (beerfac_documentation skill owns the merge).

Repeat per review round until merge. `state.json` stays `P8:done`; the
merge itself transitions nothing. After merge, first rerun P8 for the worktree
cleanup (section 5): the safety helper removes a worktree only from `P8:done`.
Only once the worktree is gone may `done:done` be set for bookkeeping:
`bash scripts/factory state transition <X> <theme> done done`.

## Completion Checklist

- [ ] Conflict probe verdict handled (`none` reached, or semantic risk rendered into the PR)
- [ ] Debt harvested + Medium/Low auto-deferred; `open_blocking` = 0
- [ ] PR body rendered from data; no hand-written or hand-edited description
- [ ] `.summary`, `.evidence` (or a deliberate none) and `.merge_danger` set before rendering; no "not assessed" in the Merge Danger section
- [ ] PR created; `.pr` block in state.json
- [ ] CI green, or bounded fix loop / stop condition recorded truthfully
- [ ] state.json `P8:done`
- [ ] final CI verified the exact pushed seal commit
- [ ] Open PR retains the PROJ worktree; merged PR removes it safely, or records an exact failure reason and retry command
- [ ] CP2 comment rounds reconciled point by point with decision-log entries

## Git Commit Format

```text
chore(PROJ-<X>): P8 delivery — conflict probe, PR #<N>, CI green
fix(PROJ-<X>): CP2 round <NN> — <short summary of applied fixes>
```
