---
name: beerfac_4-dev
description: "Start or resume development for a reviewed PROJ, from input approval and wave planning through independent QA, documentation and delivery."
---

# Develop one project

Run `beerfac_4-dev PROJ-<X>-<theme>` in the code checkout, in a new session after architecture or compact discovery. Use the same invocation after interruption. Discovery-only handoffs end outside this workflow.

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Keep artifacts in `<projects>/PROJ-<X>-<theme>/`. Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`.

## Start or resume

1. Require the exact project identifier. Run `factory dev next PROJ-<X>-<theme>`. Report any error and stop. Never guess the project, launch a second supervisor or reset state. For a completed project report the recorded result.
2. At `checkpoint`, follow [input review](subskills/checkpoint.md). Obtain explicit user approval of the reviewed inputs before planning. Never carry approval across a change.
3. Select `FACTORY_DEV_WRITER` and `FACTORY_DEV_REVIEWER` (supported CLI names `claude`, `codex` or absolute adapter executables). Require distinct independent sessions and a read-only reviewer. If required tooling or independent review is unavailable, report the missing capability and stop.
4. Run `factory dev run PROJ-<X>-<theme> --approve DIGEST` with the approved digest. On resume use `factory dev run PROJ-<X>-<theme>` without reissuing approval. The supervisor advances internal phases in this session. Never start a phase separately, hand-edit records or bypass failed checks.

## Follow the recorded action

Write new artifacts in English. Preserve identifiers, evidence, approved wording and product localization.

- **Plan** with the [planning contract](subskills/plan.md). For context compilation or configured wave gates use [wave planning details](references/planning.md). Require complete criterion coverage, structural validation and independent review before setup.
- **Setup** uses [owned worktrees](subskills/setup.md) for every affected repository. **Implement, gate and integrate** follow [wave execution](subskills/implement.md). Keep test evidence per criterion. Stop on exhausted repairs or missing required checks.
- **Validate** using [independent QA](subskills/validate.md). Reverify repairs before [documentation](subskills/document.md). Finish with [delivery and cleanup](subskills/delivery.md). Never merge automatically.

Report the last verified action, evidence paths, blockers and any required human decision. Distinguish local results from observed remote checks. After a stop give the exact resume invocation and the condition for retry.

## Reference guide

- When planning a wave, use the [plan schema](references/wave-contract.md), [test guidance](references/writing-tests.md) and [test template](references/test-template.md). For Markdown waves consult the [configuration](references/wave-gate-config.md) and [wave gate](references/wave-gate.md).
- Before verification, check the [report format](references/gate.md), [QA coverage](references/qa.md), [evidence rules](references/review-evidence.md) and [testing antipatterns](references/testing-antipatterns.md).
- For integration use the [review checklist](references/code-reviewer.md) and configured [quality gate](references/quality-gate.md). For documentation use the [curation guide](references/documentation.md).
- When diagnosing a stop, consult [worker lifecycle](references/worker-lifecycle.md), [debugging](references/debugging.md), [escalation](references/escalation.md) and [telemetry](references/logging.md).
- For optional CodeRabbit setup use [the configuration template](references/coderabbit-template.yaml). For historical P6 evidence see [the controller protocol](references/p6-controller.md).

Before CP1 approval, return non-English canonical acceptance criteria to the PRD owner for English revision. Preserve sealed criteria verbatim; a newer language policy alone must not reopen approval.
