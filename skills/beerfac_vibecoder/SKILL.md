---
name: beerfac_vibecoder
description: "Start, resume or wrap up an exploratory coding spike with a scratch branch, live journal and discovery seed."
---

# Vibe Spike

Explore an idea on a scratch branch. Capture evidence in a live journal and hand off a concise seed to `beerfac_concept`. For reviewed work use `beerfac_4-dev`. Route confirmed defects to `beerfac_bugfixing`.

**Projects folder.** Use the folder printed by `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` (`FACTORY_PROJECTS_DIR`, otherwise local `specs/`). Store only spike records under `<projects>/_vibecoder/`. This optional exploration creates no PROJ.

## Mandatory Delegation Contract

- When subagents are available, exploratory code edits are worker-owned; dispatch each with narrow, explicit file ownership. The lead retains the journal, `pipeline-input.md`, and other operational records.
- The lead owns decomposition, dispatch, integration, deterministic verification, gates, and operational records.
- Dispatch independent tasks with disjoint ownership concurrently. Serialize dependencies and overlapping files.
- Delegate integration corrections to a follow-up worker; the lead must not patch exploratory code directly.
- Edit locally only when subagents are unavailable or delegation is prohibited, and report that reason explicitly.

## Working Modes

### Start a spike

Use this mode when the user wants to begin exploring an idea in code.

1. Ask one short question if not already clear: what idea or problem is being
   explored? One or two sentences is enough — this is not a requirements
   interview.
2. Confirm the branch. If the user is already on a fresh scratch branch, reuse
   it. Otherwise propose `spike/<slug>` off the current base branch and create
   it after confirmation — branch creation is cheap and reversible, but still
   ask rather than assume.
3. Create the run folder and seed the journal:

   ```text
   <projects>/_vibecoder/VIBE-YYYYMMDD-HHMM-<slug>/
   └── journal.md
   ```

   Seed `journal.md` with the spike question, the start commit
   (`git rev-parse HEAD`), the base branch, and the start timestamp.
4. Tell the user the journal is live and that entries will be appended
   automatically at pivots — they don't need to ask for it.

### Resume a spike

Live documentation only holds while this skill's instructions stay loaded in
the active conversation. A new session, a compacted context, or a plain
"let's keep going with the spike" after a break means that duty was dropped
and must be picked back up explicitly — never assume silent continuity.

Use this mode whenever the user wants to continue a spike that isn't backed
by an unbroken live-documented session: starting a new chat on a `spike/*`
branch, saying "resume the spike", or pointing at an existing run folder.

1. Find the run folder. If the current branch matches a `journal.md`'s
   recorded branch, use it. Otherwise list `<projects>/_vibecoder/VIBE-*/` and ask
   which one, or offer to start a new spike if none fits.
2. Read the full `journal.md` to reconstruct context — question, prior
   entries, last recorded state.
3. Compare the journal's last entry against `git log <base>..HEAD --oneline`.
   If commits exist beyond the last entry (work done while this skill wasn't
   watching), do not silently treat that gap as covered:
   - Best-effort reconstruct it from `git log`/`git diff` into one entry,
     and explicitly label it `(reconstructed from git — not live-captured)`
     so wrap-up can weigh it as lower-fidelity than a real-time entry.
   - Ask the user for the missing intent/reasoning only if the commits look
     ambiguous enough that a wrong guess would mislead the eventual
     `pipeline-input.md`.
4. Append a resume marker entry (timestamp, "resumed after a session break")
   so the timeline stays honest about the gap.
5. Confirm to the user that live documentation duty is back on, then continue
   in "During the spike" mode below for the rest of the session.

### During the spike (live documentation)

This is the core of the skill and runs continuously through the session
(after either Start or Resume), not just at the start or the end.

After each meaningful pivot, experiment, or decision — not after every
trivial edit — append a short, timestamped entry to `journal.md`:

- what was tried;
- the outcome (worked / didn't / partial);
- why it was kept or discarded;
- the new question or direction that followed, if any.

Keep entries short and chronological. They are raw material for the wrap-up
distillation, not documentation — write for later, not for polish. Do not
clean up code, add tests, or worry about quality during the spike itself;
holding that bar defeats the point of a spike. If the user pivots hard enough
that earlier experiments become irrelevant, still keep their journal entries
— an abandoned direction is evidence too.

### Wrap up a spike

Use this mode when the user says they're done exploring, want to wrap up, or
want to distill the spike into something usable.

1. Read the full `journal.md` — it is the primary source.
2. Read `git log <base>..HEAD --oneline` and
   `git diff <base>...HEAD --stat` as corroborating evidence only, to fill
   gaps the journal didn't capture. Do not re-derive the essence from the diff
   alone; a vibe-coding diff without the journal's reasoning is misleading.
3. Ask clarifying questions only where the journal leaves the essence
   ambiguous. Do not re-interview what is already documented.
4. Write `pipeline-input.md` using the [spike templates](references/spike-templates.md) into the same run folder.
5. Ask explicitly what should happen to the branch: keep it as reference,
   delete it now, or decide after concept. Do not assume or act without
   an answer — the branch may hold context worth returning to.
6. Report: the run folder path, a one-line essence, the recommended next
   skill (`beerfac_concept`), and the recorded branch decision.

## Output Location

```text
<projects>/_vibecoder/VIBE-YYYYMMDD-HHMM-<slug>/
├── journal.md        # written live during the spike
└── pipeline-input.md    # written at wrap-up
```

Use the [spike templates](references/spike-templates.md) when starting the journal and when writing the seed.

## Hard Rules

- Never delete or overwrite the spike branch without an explicit answer from
  the user at wrap-up.
- Do not edit application code during wrap-up; wrap-up only reads the branch
  and writes into `<projects>/_vibecoder/`.
- Do not create a PROJ, PRD, or architecture doc from this skill directly.
- `pipeline-input.md` must stay concise — if it grows past what fits in a
  concept intake message, cut detail rather than let it become a second
  concept document.
- Never treat a session gap as fully documented. If commits exist that no
  live entry covers, reconstruct and label them at resume time rather than
  presenting the journal as complete.

## Final Response

Keep it short:

- Run folder path.
- One-line essence.
- Recommended next skill: `beerfac_concept`.
- Branch decision recorded.

End with a copyable prompt for a new session. Substitute the actual path.

> Use beerfac_concept in <workspace> with <run folder>/pipeline-input.md as exploratory evidence. Recheck scope and assumptions before proposing a solution.
