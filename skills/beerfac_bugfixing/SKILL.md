---
name: beerfac_bugfixing
description: "Reproduce one reported defect, prove a regression test fails, fix it and verify the original user path."
---

# Bugfixing

Choose the [working mode](#working-modes), reproduce the reported failure and prove the repair with a failing-then-passing regression test. Route new behavior to discovery.

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Use the existing PROJ when the defect belongs to it. Otherwise use the standalone folder below. Commit artifacts there (`git -C <projects> …`), apart from the code.


This is an optional workflow outside the numbered 0-to-8 feature pipeline. Do not
create a PROJ, PRD, architecture document, or wave plan for an ordinary bugfix.

## Mandatory Delegation Contract

When subagents are available and permitted, workers own all product-source,
regression-test, defect-fix, and human-documentation edits. The lead owns
decomposition, dispatch, integration, deterministic verification, gates, and
operational records. Dispatch independent tasks with disjoint file ownership in
parallel; serialize dependent or overlapping work. Send integration corrections
to a follow-up worker. The lead may edit covered files locally only when
delegation is unavailable or prohibited, and must report the reason explicitly.

## Reuse The Existing Pipeline

Reuse the repository's established machinery rather than defining parallel
versions:

- Reuse `beerfac_4-dev`'s deterministic evidence principles: actual commands,
  verbatim failures, and positive controls. This skill retains its own cap of
  at most three repair attempts.
- Dispatch one `micro-fixer` from `beerfac_4-dev/manifests/roles/micro-fixer.md` for
  the implementation when delegation is available and permitted. If delegation
  is unavailable or prohibited, report why, apply the same narrow prompt, and
  implement locally.
- Follow the browser procedure in step 3 for UI reproduction and final verification.
- Reuse the existing `.coderabbit.yaml` or `.coderabbit.yml` and the CodeRabbit
  review conventions from `beerfac_4-dev`.
- Use the optional `beerfac_sonar-cli` skill only when the project is already configured
  for Sonar and both CLIs are available.
- In a framework PROJ, write findings only through `scripts/factory findings` and read
  or change machine state only through `scripts/factory state`. Never edit
  `state.json` or `findings.json` directly.

Keep standalone repairs outside the development supervisor. Any repair in an active project invalidates affected gate and review evidence. Resume through `beerfac_4-dev PROJ-<X>-<theme>` for fresh checks.

## Working Modes

### Standalone bugfix

Use this mode when no matching active framework PROJ exists. Create one run
folder:

```text
<projects>/_bugfixing/BUGFIX-YYYYMMDD-HHMM-<slug>/
├── bugfix-report.md
└── evidence/                  # only when screenshots, traces, or concise logs exist
```

Copy `references/bugfix-report.md.tmpl` into `bugfix-report.md` and update it as
the run progresses. Keep raw noisy logs out of the report; link to evidence or
quote only the decisive lines.

### Framework-owned bug

Use this mode only when the report clearly belongs to an existing
`<projects>/PROJ-<X>-<theme>/` and its framework files are present.

- Record a confirmed defect as one JSON line through:

  ```bash
  bash scripts/factory findings add <X> <theme>
  ```

  Use `source: "qa"` for reproduced behavioral defects and include a stable file
  plus symbol anchor when known.
- Reuse the PROJ progress file for human-readable evidence; do not create a
  second fix queue.
- If a development supervisor owns the project, stop after evidence and ledger intake.
  The supervisor owns triage, attempt counting, micro-fixer dispatch, status
  updates, and fresh re-verification.
- If the user explicitly started an interactive fix and no runner owns the
  PROJ, use the same workflow below, dispatch `micro-fixer`, and update finding
  status only with `factory findings` after fresh verification.
- Re-run the existing wave or quality gate when the bug belongs to an unsealed
  wave. Do not invent a synthetic wave merely to use `factory gate wave`.

This skill never transitions framework phase state.

## Workflow

### 1. Establish a safe baseline

Read `AGENTS.md`, the repository status, relevant project documentation, and the
bug report before editing anything. Record the starting commit and preserve
unrelated user changes.

Separate an ordinary repair from incident mitigation. A request to fix code does
not authorize production deployment, rollback, destructive data repair, or
probing an external system with unsafe inputs. Reproduce against local or staging
state whenever possible. For security-sensitive defects, minimize stored secrets
and exploit detail.

### 2. Normalize the report

Extract what is already known instead of interviewing the user again:

- concise symptom and user impact;
- expected and actual behavior;
- exact reproduction steps;
- environment: version/commit, browser or client, OS, viewport, account role,
  feature flags, locale/timezone, and relevant data state;
- screenshots, traces, console/network output, logs, or stack traces;
- first known occurrence and whether it is a regression.

Ask only for information that cannot be discovered locally and materially blocks
safe reproduction. Do not guess credentials, production data, or intended
behavior.

### 3–4. Reproduce and diagnose

Follow [reproduction and diagnosis](references/diagnosis.md) before proposing a fix. For browser flows reproduce the real journey when safe. Preserve the trigger and expected versus actual outcome. Stop on unsafe actions, missing access, a different failure or no reproduction. Trace both the code cause and why existing tests missed it.

### 5. Write the executable fix plan

Before implementation, update the report with:

- confirmed reproduction and evidence;
- trigger, code-cause hypothesis, and confidence;
- primary test-escape classification with evidence;
- files or boundaries expected to change;
- the smallest behavior-preserving fix;
- regression-test location and layer;
- deterministic acceptance checks and exact commands;
- explicit non-goals, especially nearby refactors;
- rollback or compatibility concern when relevant.

Once the reported defect is reproduced, the user has authorized its
implementation by asking for a fix. Do not add a separate approval pause unless
the plan reveals a materially broader change, data migration, public contract
decision, or risky external action.

### 6. Prove the regression test is red

Add or repair the smallest test at the lowest layer that reliably captures the
defect, while preserving a real-browser test when the failure only appears in the
assembled UI.

Run the regression test before changing production code and record:

- exact command;
- non-zero result and selected-test count;
- assertion or failure line that corresponds to the reproduced symptom.

A test that fails for setup errors, unrelated assertions, or because zero tests
were selected is not red proof. Include a positive control when a silent no-op,
authorization failure, polling matcher, or missing fixture could create a false
positive.

If an emergency fix necessarily preceded the test, prove the test against the
pre-fix code in a throwaway worktree based on the recorded start commit. Never
temporarily damage the user's working tree to manufacture red evidence.

### 7. Dispatch the narrow fix

Give the implementer or `micro-fixer` only:

- the reproduced finding and user impact;
- trigger and current code-cause hypothesis;
- the red regression-test command and verbatim failure;
- allowed files or subsystem boundary;
- acceptance checks;
- explicit instruction to avoid unrelated refactors and dependency additions;
- the two micro-fixer rules: trace the flow end to end before the smallest
  diff, and grep every caller of the touched function, fixing once where they
  all route through, not only the path the report names.

The implementer fixes one defect, runs the targeted test, and returns the changed
files plus command output. The orchestrator remains responsible for independent
verification.

### 8. Verify and bound repairs

Immediately after implementation, verify every fix-plan acceptance criterion:

```text
while any criterion fails and attempts < 3:
  run every deterministic check
  preserve the exact failure output
  dispatch one narrowly scoped correction
  re-run every criterion, including previously green checks
```

Required criteria:

1. the regression test passes and selects at least one test;
2. the nearest relevant existing tests pass;
3. the original reproduction no longer fails;
4. when silent failure or inactive setup could produce a false green, a positive
   control proves the tested path is active;
5. no acceptance criterion relies only on code inspection.

The original implementation dispatch is attempt 1; each correction dispatch is
the next attempt. After attempt 3 fails the same criterion, stop and report the
exact remaining failure and all attempts. Do not broaden the patch by guesswork.

### 9. Run proportionate quality gates

Run once after the Ralph criteria are green:

- relevant test suite, then full suite when its cost is reasonable;
- lint/typecheck/build commands affected by the change;
- one initial CodeRabbit review against the recorded start commit when the CLI
  and repository configuration are available. If it requests changes, fix
  blocking findings, re-run every Ralph criterion, then run CodeRabbit again only
  on the review-fix diff;
- Sonar only when `sonar`, `sonar-scanner`, and project configuration already
  exist. Follow `beerfac_sonar-cli`; do not create Sonar infrastructure just for a
  routine bugfix.

In a framework wave, the existing wave gate owns build, CodeRabbit, and smoke
checks; run it instead of duplicating those commands. Record unavailable
standalone tools as explicit skips. A Sonar skip is non-blocking. A missing
browser remains a verification gap for browser-facing bugs.

### 10. Close the learning loop

Complete the report with:

- final root cause and trigger;
- code change summary;
- red and green regression-test proof;
- original-path verification evidence;
- why the bug passed the previous test system;
- which test or process guard now prevents recurrence;
- CodeRabbit and Sonar dispositions;
- remaining risks and skipped checks;
- one concise `AGENTS.md` candidate only when the lesson is repeatable,
  project-wide, and expressible as a short rule.

Do not edit the root `AGENTS.md` directly. Present the candidate for user approval or include it in the project’s internal documentation review.

## Completion Gate

Declare the bug fixed only when all are true:

- reproduction is confirmed and the same path is green after the change;
- trigger and code cause are supported by evidence;
- the regression test demonstrably failed before the fix and passes after it;
- the primary test escape is named and corrected or consciously mitigated;
- Ralph acceptance checks are green within three attempts;
- proportionate suites and static gates pass, with explicit skips recorded;
- unrelated user changes remain untouched;
- the report is complete and contains no unsupported claims.

If any item is missing, report `partially verified`, `not reproduced`, or
`blocked` instead of `fixed`.
