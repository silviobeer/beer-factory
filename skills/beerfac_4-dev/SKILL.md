---
name: beerfac_4-dev
description: "Start or resume development for a reviewed PROJ, from input approval and wave planning through independent QA, documentation and delivery."
---

# Develop one project

Run `beerfac_4-dev PROJ-<X>-<theme>` in the code checkout, in a new session after architecture or compact discovery. Use the same invocation after interruption. Discovery-only handoffs end outside this workflow.

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Keep artifacts in `<projects>/PROJ-<X>-<theme>/`. Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`.

## 1. Resolve one project

Keep selection, approval and launch in the user session. A worker with `FACTORY_DEV_ACTIVE` set follows only its assignment. Never launch a nested supervisor.

Run `factory dev next PROJ-<X>-<theme>` with the exact folder name. Check the returned `project` and `dir` against the requested workspace. The reviewed plan lives in `3-4_plan/dev.json` and delivery reports in `5_progress/`.

| Result | Decision |
|---|---|
| `checkpoint` | Follow [input review](subskills/checkpoint.md). Obtain explicit human approval for the current digest before launch. |
| `plan`, `setup`, `implement`, `gate`, `integrate`, `validate`, `document` or `delivery` | Resume the recorded action without reissuing approval. |
| `cleanup` | Wait for a human merge and updated base refs in every repository before resuming. Keep unmerged worktrees intact, including after local delivery. |
| `done` | Report the recorded result and stop. |
| Error or unknown action | Stop and report the reason. Keep records intact. Finish active legacy runs in the original checkout with the original version. |

Before CP1 approval, return non-English canonical acceptance criteria to the PRD owner for English revision. Preserve sealed criteria verbatim; a newer language policy alone must not reopen approval.

## 2. Launch or resume

Export `FACTORY_DEV_WRITER` and `FACTORY_DEV_REVIEWER` in the launching shell. Each accepts `claude`, `codex` or an absolute path to an executable adapter. Require independent sessions and a read-only reviewer. Stop if required tooling or review is unavailable.

Default to local reports with `FACTORY_DEV_PUBLISH` unset. For explicitly authorized hosted delivery, verify each origin and target branch and set this variable to the reviewed plan's `github` or `gitlab` destination.

- At checkpoint run `factory dev run PROJ-<X>-<theme> --approve DIGEST` with the approved digest. The supervisor validates the approved inputs and prerequisites before sealing CP1.
- For an eligible resume run `factory dev run PROJ-<X>-<theme>` without flags.

Stream stderr during the run. Relay each `[progress]` line immediately in the user's language, e.g. “35 von 50 Stories umgesetzt · US-12”. Include the assignment and any blocker. This counts implementation, not QA or release readiness. Keep stdout for the JSON result.

Read the returned action and any `waiting` message even on exit 0. On failure preserve evidence and worktrees. Resolve the reported blocker and repeat step 1. Never reset state, delete a lease, bypass a check or carry approval across changed inputs.

## 3. Check progress and hand off

The supervisor advances these phases in the same session. Never start a phase separately. Write new artifacts in English. Preserve identifiers, evidence, approved wording and product localization.

- **Plan** with the [planning contract](subskills/plan.md). For context compilation or configured wave gates use [wave planning details](references/planning.md). Require complete criterion coverage, structural validation and independent review before setup.
- **Setup** uses [owned worktrees](subskills/setup.md) for every affected repository. **Implement, gate and integrate** follow [wave execution](subskills/implement.md). Keep test evidence per criterion. Run the reviewed repository checks even without a wave configuration. Reserve separate integration review for critical risks and multi-repository work. Stop on exhausted repairs or missing required checks.
- **Validate** using [independent QA](subskills/validate.md). Record advice without blocking. Critical and High defects, unavailable verification and explicit reviewer rejection block progress. Reverify repairs before [documentation](subskills/document.md). Finish with [delivery and cleanup](subskills/delivery.md). Never merge automatically.

A dedicated read-only subagent derives before/after flows from each final diff. Link each delivery’s offline HTML change map (`map` in `factory dev status`) beside its report. Report the last verified action, evidence paths, blockers and any required human decision. Distinguish local results from observed remote checks. After a stop give the exact resume invocation and the condition for retry.

## Reference guide

- When planning a wave, use the [plan schema](references/wave-contract.md), [test guidance](references/writing-tests.md) and [test template](references/test-template.md). For configured waves consult the [configuration](references/wave-gate-config.md) and [wave gate](references/wave-gate.md).
- Before verification, check the [report format](references/gate.md), [QA coverage](references/qa.md), [evidence rules](references/review-evidence.md) and [testing antipatterns](references/testing-antipatterns.md).
- For integration use the [review checklist](references/code-reviewer.md) and configured [quality gate](references/quality-gate.md). For documentation use the [curation guide](references/documentation.md).
- When diagnosing a stop, consult [worker lifecycle](references/worker-lifecycle.md), [debugging](references/debugging.md), [escalation](references/escalation.md) and [telemetry](references/logging.md).
- For optional CodeRabbit setup use [the configuration template](references/coderabbit-template.yaml). For historical P6 evidence see [the controller protocol](references/p6-controller.md).
