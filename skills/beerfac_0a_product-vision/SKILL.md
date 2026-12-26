---
name: beerfac_product-vision
description: "Interview the product owner about a new product or changed direction. Record the vision and sequence planned PROJs."
---

# Product vision

Use this for a new product or a change in direction. Interview the product owner, record the vision in the workspace’s `docs/PRODUCT.md` and create a planned seed for each approved PROJ. A Git repository is optional. For a baseline derived from existing code, use `beerfac_intake` (0b).

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`, falling back to `specs/` in the current workspace). Each PROJ lives in `<projects>/PROJ-<X>-<theme>/`. Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Confirm the workspace and any ambiguous project identity before writing.

## Boundaries

- Keep the vision at product level. Leave stack decisions to bootstrap, feature scope to concept and stories, screens and acceptance criteria to later skills.
- Converse in the user’s language. Write documentation, new theme slugs and commit messages in English. Preserve existing identifiers, verbatim evidence and product localization.
- Merge changes into existing documents. Preserve every statement unless the owner explicitly retires it. Never reset an existing PROJ.

## 1. Establish the starting point

Read the supplied idea, notes, research and existing `docs/PRODUCT.md`. Run `factory projects pull` once before allocation. If it fails, show the message and let the user decide whether to continue locally. Run `factory projects list --check` and read the relevant seeds. Resolve duplicate numbers or missing state before allocating.

For a revision or interrupted session, resume from the last agreed decisions. Interview only about changes and gaps. Reuse existing PROJ folders for previously approved outcomes.

## 2. Interview one topic at a time

Skip topics the inputs already settle. Seek a concrete answer in one or two sentences. For ambiguous answers, offer two or three alternatives and recommend one. A vague affirmation leaves the question open.

<!-- only:claude -->
Use `AskUserQuestion` for multiple-choice decisions (alternatives, the cut);
ask open-ended topics as single questions in the conversation.
<!-- /only -->
<!-- only:codex -->
Ask each topic as a single question in the conversation and wait for the
answer before the next one; offer alternatives as a numbered list.
<!-- /only -->
<!-- only:antigravity -->
Use `ask_question` for multiple-choice decisions (alternatives, the cut);
ask open-ended topics as single questions in the conversation.
<!-- /only -->

1. **Product** — How would you describe it to a stranger in one sentence?
2. **Users** — Which roles use it? Distinguish roles with different needs.
3. **Problem** — How do people solve it today, and where does that fail?
4. **Non-goals** — Which two concrete outcomes are deliberately excluded?
5. **Success** — What observable change would show the product works?
6. **Constraints** — Which deadlines, obligations, platforms or customer commitments are fixed?

After two inconclusive rounds on non-goals, or if the user wants to move ahead immediately, carry unresolved decisions into the affected seeds as questions with owners. Still obtain approval for the PROJ boundaries before allocation.

## 3. Agree on the PROJs

Give each candidate a temporary label such as `PROJ-A` and one sentence describing an independently deliverable, verifiable user outcome. Keep pieces together when they only deliver value together. Split when at least two factors differ — outcome, audience, risk, independent release or downstream path (UI-heavy versus backend-only). Size alone is insufficient.

Show the dependencies and recommend the first unblocked PROJ with a reason. Omit estimates and scheduling dates. Put deferred scope under `## Non-Goals` in the vision. **Wait for approval before assigning real numbers.**

For revisions, identify splits, dependency changes and retirements explicitly. Preserve the scope and history of building or shipped PROJs. If the owner retires one, record the reason in its seed, use `factory state set <X> <theme> .lifecycle dropped` and create any successor separately. Revisit dependents with the owner. Keep dropped folders and never reuse their numbers.

## 4. Write the vision and seeds

Follow the [vision and seed templates](references/vision-templates.md) for the document sections, question format and state commands.

1. Merge the approved vision into `docs/PRODUCT.md` in the product workspace.
2. For each **new** PROJ, take the number from `factory projects next`. Create the empty `<projects>/PROJ-<X>-<theme>/` only if absent and immediately run `factory state init <X> <theme> planned`. Confirm initialization before requesting another number. Stop on failure and report which folders already exist.
3. Replace temporary labels with actual IDs. Write or update each `0_context/seed.md` with its outcome, sibling boundaries and open questions.
4. Set `.depends_on` through `factory state set` using the complete approved prerequisite list. Only shipped prerequisites unblock a PROJ. Keep the map in project state, without a separate roadmap.

## 5. Verify, confirm and commit

- Run `factory check caps` before committing. Aim for 30 non-blank lines in `docs/PRODUCT.md`. If the check cannot run before setup, count the lines manually. Preserve important decisions even when this exceeds the target.
- Run `factory projects list --check` again. Match the output against the approved map. Check for missing, dropped or circular prerequisites and confirm the recommended first PROJ has no outstanding dependencies.
- Show the vision, PROJs and remaining questions to the owner. Resolve discrepancies and repeat checks after edits. If blocked, state the issue and owner and stop.
- Use the existing map approval unless the vision or boundaries changed materially. Commit only the approved files in each Git repository. Use `git -C <projects> …` for a separate projects checkout. A suitable initial message is `docs: product vision — PRODUCT.md + N planned PROJs`. For revisions, commit each decision separately and name any retirements. Where Git is absent, report the saved paths.

## 6. Hand off

Provide one copyable prompt for a **new user-started session**. Replace placeholders with the exact workspace, vision path, PROJ identifier and seed path where applicable.

| Situation | Next prompt |
|---|---|
| New code repository | `beerfac_bootstrap in <workspace> using <vision> for PROJ-<X>-<theme> (<seed>)` |
| Existing codebase needing baseline reconciliation | `beerfac_intake in <workspace> preserving <vision> for PROJ-<X>-<theme> (<seed>)` |
| Baseline ready or discovery-only Linear handoff | `beerfac_concept PROJ-<X>-<theme> in <workspace> using <vision> and <seed>` |

Stop here. Never invoke the next producing skill, use `/compact` for handoff or create a session-context file.
