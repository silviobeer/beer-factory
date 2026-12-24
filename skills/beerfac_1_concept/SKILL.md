---
name: beerfac_concept
description: "Discover the problem, agree a direction and write a reviewed concept. Include PRD and architecture for eligible compact changes."
---

# Decide what the product should do

Turn an idea, problem or stakeholder brief into one approved concept per project at `<projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md`. Explain the root cause, who benefits, what changes on each UI, and what stays out of scope. For an eligible compact change, also produce the PRD and architecture.

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Every artifact path below is inside it, one `PROJ-<X>-<theme>/` folder per PROJ. Commit artifacts there (`git -C <projects> …`), apart from the code.

## Session Boundary

Finish this skill's checks, cross-review and user review in this session, then stop: do not start another producing skill (`/compact` is not a new session). End with a copyable start prompt naming the next skill, the PROJ, its input artifact paths and any blockers; when blocked, name the owning skill and issue instead of claiming readiness. The [draft concept](references/scope.md#draft-concept) is the session's memory; write no separate context file.

## Boundary

Check the request before interviewing and again after reading the evidence.

- A reported defect goes to `beerfac_bugfixing`. Engineering work that preserves settled behavior goes to `beerfac_tech-concept`. Confirm the route, leave any planned project untouched and hand off the evidence without allocating a new project.
- Stay here when the solution could change a workflow, domain rule, permission, external contract or user experience. Own the scenarios, success criteria, scope, trade-offs, constraints, risks and dependencies. For UI work include vocabulary, high-level states, content examples, rough sketches and behavior to preserve.
- Leave layout variants to `beerfac_wireframing`, visual design to `beerfac_frontend-design` and detailed interactions to `beerfac_prototyping`. Outside the [compact track](references/compact-track.md), leave stories and acceptance criteria to `beerfac_write-prd` and technical decisions to `beerfac_architecture`. Only `beerfac_4-dev` plans waves or implements the project.

## Workflow

Use the [interview rules](references/interview.md) for every round. When the decision maker is away, use `beerfac_stakeholder-questions` for a written follow-up. Resume with reconciled evidence and leave disputed items open.

**Start or resume.** Use `factory` below for `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`.

1. Run `factory projects pull` before reading or numbering projects. If it fails, show the error and wait for the user to decide whether to use local state. Then run `factory projects list`.
2. Reuse a matching planned project's identity, seed and dependencies. For a draft, read its direction log, `Not Yet Specified` and `Open Questions`, then resume at the first unfinished item.
3. Confirm revisions before changing an approved concept. If development has begun, stop and report the affected approvals and evidence. Never reset a run or reuse approval for changed inputs.

Create a task for each item and complete them in order:

1. **Explore project context** - [Project Context](references/context.md#project-context).
2. **Clarify the problem** - [Clarification](#clarification): the root-cause interview, then the problem statement the user confirms.
3. **Open the solution space** - [Opening](#opening).
4. **Cut the PROJ** - [Project Decomposition Gate](references/scope.md#project-decomposition-gate): the split, the discovery-size check, the user's approval, then the PROJ number, folder and state.
5. **Write the draft** - [Draft Concept](references/scope.md#draft-concept) and [Direction Log](references/scope.md#direction-log); commit.
6. **Question rounds on problem and scope** - [Clarifying Questions](references/scope.md#clarifying-questions), until the design tree's frontier is empty.
7. **Converge on a direction** - [Exploration](references/scope.md#exploration).
8. **Grill the chosen direction** - [Closing Round](references/scope.md#closing-round), ending with the clarity question.
9. **Present, choose the track, write and self-review** - [Concept Document](#concept-document); commit.
10. **Automatic cross-review** - [Automatic Cross-Review](#automatic-cross-review).
11. **User review and handoff** - [User Review And Transition](#user-review-and-transition).

## Clarification

Confirm a recent example, who experiences the pain, how often it happens and the impact per occurrence. Record source and uncertainty in Current Workflow Or Pain. Ask the owner to confirm missing facts before choosing a direction.

Treat the seed as a symptom: its idea is one candidate answer to a problem nobody has written down yet. The first result of the whole skill is the **job and the problem**, carved out so sharply that everything after it can be checked against them:

- **Job to be done:** `When <situation>, <who> wants <goal>, so that <benefit>.` One job per PROJ, in the user's terms, with no product, screen or feature in it. Two jobs that do not share a situation and a benefit are a [decomposition](references/scope.md#project-decomposition-gate) signal; a stakeholder brief's job is taken over in its wording.
- **Problem:** what stops them from getting the job done today, in one or two sentences, with no solution in it ("there is no X" is a missing solution, not a problem; say what goes wrong without X).
- **Goal:** what is true when the job gets done well, in the job's terms (the measurable signals go to `Success Criteria`).

Find them with the [root-cause interview](references/root-cause-interview.md), which also writes the root cause. Also establish the problem owner (and deputy if relevant), current pain, outcome/adoption/guardrail success factors with known baselines and targets, non-goals, and constraints; what no source covers you propose yourself in the same rounds (a baseline or target nobody knows is left out or recorded as an assumption, not asked for again). They land in `Problem And Goal`, `Success Criteria`, `Out Of Scope` and `Data, Permissions, And Constraints`. Keep success factors in business terms; measurement implementation belongs later. Do not choose scope, solution direction, UI, or technology in this pass.

**Stakeholder brief.** Use a supplied clarification artifact or `<projects>/_clarification/<slug>-stakeholder_brief.md` from `beerfac_clarification`. No separate brief or gate record is required.

- Cite the source in every sibling concept. Reuse confirmed facts, wording, use cases and examples. Ask only for missing scenario context.
- Check whether open questions have since been answered. A remaining `Blocks concept? yes` stops direction selection. Report it with its owner. Put other unresolved decisions in `Open Questions` and risks in `Risks And Trade-Offs`.
- Flag contradictions for the problem owner. Request a revision via `beerfac_clarification` if needed. Never change the source.

## Opening

After confirmation of the problem, explore before choosing scope. Skip this pass for an explicitly fixed solution and log why. Reopen it only on request or if the problem changes.

1. Present 3–6 genuinely different ways to do the job. Include the seed as one option. Consider defaults, process or policy changes, reuse, manual service, new screens or channels, automation and the cost of doing nothing. Include one option that challenges a stated constraint when applicable.
2. Give each option one line on the idea, what it adds, the assumption and what it would teach us. For self-service onboarding, for example, compare a wizard, chat support, a combination and removing steps through defaults. Leave container choices to wireframing. Defer ranking and feasibility.
3. Ask which options to keep, merge or add. Take survivors to [Exploration](references/scope.md#exploration) and record dropped options with reasons in the [direction log](references/scope.md#direction-log).
4. During comparison, contrast a quick win with a thorough solution. Explain the costs and remaining gaps. Record the owner's decision in Selected Direction or alongside live UI candidates. A quick win still needs every compact eligibility check.

## Concept Document

Use the [template and question format](references/concept-template.md) for both draft and final concept.

The template is the output contract: downstream skills must be able to proceed from it without repeating discovery. Keep it product-level and decision-rich, written from the user's side; no PRDs, architecture, or implementation plan. Cap: 150 lines, not counting fenced blocks (sketches and diagrams); cut while over it, never by removing scope, success criteria or constraints.

1. **Present** the feature concept from the draft in template order, scaled to complexity; present one coherent draft and ask only about consequential open choices. Describe the experience on every UI the solution touches, with [sketches](references/sketches.md) for the screens it adds or changes. Do not over-specify implementation.
2. **Choose the track.** For in-repo builds only, run the [compact track](references/compact-track.md) fit gate automatically. Default to compact when eligible and explain any reason for the full track. On the compact track also write the PRD and architecture as that file says.
3. **Finish** the concept and the direction log: set `Delivery track` to `full pipeline (in-repo build)` by default, or `discovery (Linear handoff)` when the user says the PRD goes to an external developer; run the [Self-Review](references/concept-template.md#self-review); outside compact work commit with `feat(PROJ-<X>): add concept for <theme>`. Status stays `Draft` until the [user review](#user-review-and-transition). Git is optional on the discovery track: without a repository, skip the commits (or suggest an optional `git init` for a history of concept and mockup iterations); the file itself is the durable artifact.

## Automatic Cross-Review

Before user review, run the structural check on the saved draft. Replace placeholders with actual values. Fix errors before handoff. Treat `CONCEPT-LINE-CAP` as editorial advice.

```bash
F=@SKILLS_HOME@/beerfac_factory/scripts/factory
P="$(bash "$F" projects)/PROJ-<X>-<theme>"
C="$P/1_concept/PROJ-<X>-concept.md"
bash "$F" check concept "$C" --profile proj --strict-template
```

**Compact** uses only the [combined review](references/compact-track.md#gates-and-one-cross-review). For settled in-repo work without changes to trust, data migration, shared contracts or system boundaries, defer independent review to the combined architecture review. Report this explicitly. For discovery, uncertainty or elevated risk invoke `beerfac_cross-review` immediately in this same turn, without asking. Include verified sources such as the stakeholder brief and product docs from the configured docs checkout. Disclose when no ground truth was available.

```bash
artifacts=("$C")
log="$P/1_concept/PROJ-<X>-direction-log.md"
if [ -f "$log" ]; then artifacts+=("$log"); fi
truth=()
for file in "$P/0_context/existing-state.md" docs/PRODUCT.md; do
  if [ -f "$file" ]; then truth+=("$file"); fi
done
args=()
if [ "${#truth[@]}" -gt 0 ]; then args=(--ground-truth "${truth[@]}"); fi
bash "$F" review concept <X> <theme> --artifacts "${artifacts[@]}" "${args[@]}" \
  --author-provider @PROVIDER@ --author-model "<session-model>" --persist --round 1
```

When reviewed here, inspect `factory findings list <X> <theme> --stage concept` even on exit 0. Use `factory findings set-status` for dispositions in `1_concept/findings.json`. Reconcile every severity and repeat checks and review through round 3 after blocking fixes or material changes. Stop early when clean. Failed reviews and unresolved Critical/High findings block transition. Report remaining lower-severity findings. Ask only about unresolved product decisions. Additional user-requested rounds have no limit.

## User Review And Transition

Present the actual paths, review outcome and any remaining decisions. Ask for approval or changes. For compact work request joint approval of all three artifacts. After revisions repeat self-review, checks and automatic review in the same turn before presenting again.

Only after approval set Status to `Approved concept` and commit where Git is available. For compact work use the [joint commit and handoff](references/compact-track.md#handoff).

| Condition | Next action |
|---|---|
| Unmet prerequisite | Record `wait for PROJ-<N>`. Name the dependency and owner. |
| Another approved sibling needs discovery | Start its own `beerfac_concept` session in dependency order. |
| Compact | Start `beerfac_4-dev` with all reviewed inputs. |
| UI change | Start `beerfac_wireframing`. Carry every live candidate forward for prototyping. |
| Backend or API only | Start `beerfac_write-prd`. |

End with a [new-session prompt](#session-boundary) using actual values.

> Run `<next skill> PROJ-<X>-<theme>` in `<workspace>`. Read `<concept path>` and `<other inputs>`. Continue with `<next action>`. Blockers: `<none or issue and owner>`.
