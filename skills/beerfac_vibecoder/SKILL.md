---
name: beerfac_vibecoder
description: "Start, resume or wrap up an exploratory coding spike with a scratch branch, live journal and discovery seed."
---

# Explore an idea on a scratch branch

Start, resume or wrap up an experiment before committing to a concept. Keep a live `journal.md` and distill it into `pipeline-input.md` for `beerfac_concept`. The experiment establishes no scope or approval. Leave PROJs, PRDs, architecture and wave plans to the pipeline. Route reviewed development to `beerfac_4-dev` and confirmed defects to `beerfac_bugfixing`.

**Projects folder.** Run `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` to resolve `<projects>` (`FACTORY_PROJECTS_DIR`, otherwise local `specs/`). Keep both records in `<projects>/_vibecoder/VIBE-YYYYMMDD-HHMM-<slug>/`. Write new records and slugs in English. Preserve existing identifiers, quoted evidence and product localization.

## 1. Choose the entry point

| Request | Start here |
|---|---|
| Explore a new idea | Confirm the question and branch below. |
| Continue after a break, new session or context compaction | Recover the run in step 2 before editing. |
| Distill the results | Recover any gaps in step 2, then go directly to step 4. Leave application code untouched. |

For a new spike, ask only for the missing question or hypothesis. One or two sentences suffice.

1. Check `git status --short --branch` and `git rev-parse HEAD`. Identify the base branch and any pre-existing work. Stop if unrelated changes cannot be isolated safely.
2. Confirm a fresh scratch branch or propose `spike/<slug>` from the current base. Create it only after confirmation. Never overwrite an existing branch.
3. Create a fresh run folder and use the [journal template](references/spike-templates.md#journalmd-shape). Record the repository, base, scratch branch, starting commit and timestamp. Continue to step 3.

## 2. Recover a previous run

Read the full journal from the requested folder. Otherwise match the repository and current branch against `<projects>/_vibecoder/VIBE-*/journal.md`. Ask if the match is ambiguous or an older journal lacks branch details. Verify the checkout before resuming. If no run fits, offer a new spike.

Compare journal entries with `git log <start-sha>..HEAD --oneline`, `git diff <start-sha> --stat` and `git status --short`. Inspect relevant untracked files separately. Exclude unrelated work and the run records themselves. If evidence is unavailable, disclose the gap.

Append uncovered changes as a timestamped entry labeled `(reconstructed from git — not live-captured)`. Separate observed changes from inferred intent. Ask about intent only if it would change the seed. When continuing, append a “resumed after a session break” marker.

## 3. Explore and log decisions

Tell the user live journaling is active. The lead owns the journal, seed, coordination, integration and verification. Delegate exploratory code and corrections to workers with explicit file ownership. Parallelize disjoint experiments and serialize dependencies. Edit code locally only when delegation is unavailable or prohibited and disclose why.

After each meaningful experiment, pivot or decision, append the timestamp, what was tried, the observed outcome, why it was kept or discarded and the next question. Include the current commit and relevant uncommitted changes. Preserve dead ends. Verify the experiment enough to support the observation. Leave production hardening and test-suite expansion for later.

## 4. Distill and hand off

1. Read the full journal and corroborate it with the Git evidence from step 2. Give live entries more weight than reconstructions. Clarify only gaps that affect the conclusion.
2. Write the [seed template](references/spike-templates.md#pipeline-inputmd-template) in the same run folder. Keep it short enough for one concept intake message. Cite journal entries so the evidence survives branch deletion.
3. Ask whether to keep the branch, delete it now or decide after concept. Preserve it without an explicit decision. Before authorized deletion, ensure the records will remain accessible on the destination branch or in the separate projects checkout. Stop if switching would lose changes or records. Never discard uncommitted work. Record the actual outcome, including any pending action.
4. Report the run path, one key lesson and branch status. End with a copyable prompt for a new user-started session. Substitute the actual workspace and seed path. Never start the next skill here.

> Use beerfac_concept in <workspace> with <run folder>/pipeline-input.md as exploratory evidence. Recheck scope and assumptions before proposing a solution.
