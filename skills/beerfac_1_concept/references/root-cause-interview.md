# Root-Cause Interview

How beerfac_concept's [Clarification](../SKILL.md#clarification) pass reaches the original problem. Treat the seed as a **symptom** until proven otherwise: the idea it brings is one candidate answer to a problem nobody has written down yet.

## Hypothesis first

Do the work yourself and let the user correct it; do not interrogate them.

1. **Draft the chain.** From the seed, the stakeholder brief if any, the Explore answer and your own look at the docs and the code, write the "why" chain yourself: what was asked for → what the user is trying to get done → what it costs them (time, risk, money, compliance) → why the current product does not prevent it. Name the problem owner (a persona or role from `docs/PRODUCT.md`).
2. **Mark each step's source:** `seed`, `brief`, `you said`, `code: repo/path:line`, `docs: <file>`, or `my guess`. Facts the docs or code can settle are yours to look up, never a question.
3. **Present it in one message** as a short numbered round ([Clarifying Questions](../SKILL.md#clarifying-questions) format): the job to be done and the problem ([format](../SKILL.md#clarification)) as Q1, the chain as Q2, "yes" accepting each, plus one question per `my guess` step that would change the problem if wrong, each with your recommended reading. Skip guesses that would not change anything.
4. **Fold in the answers** and repeat only while a step that matters is still a guess. Usually one or two rounds; when the seed or brief already states problem and cause clearly, one confirming round is enough.

## What not to ask

- **No proof.** What the user says is the source for that step (`you said`). Do not ask for numbers, tickets, screenshots or data they would have to dig up; if a number would matter, note it as an assumption or an open question for whoever has it.
- **No "tell me about the last time".** Ask for a concrete example only when the description stays so general that two different problems would fit it, and then once, plainly: "Can you give me an example?"
- **No guessing on the user's behalf either.** If nobody in the session knows a step, mark it `my guess` in the concept (or as an `## Open Questions` item if it blocks a decision) and move on instead of digging.
- **No solution in your questions.** If the user answers with a solution, ask once what it would fix, then park the solution for [Opening](../SKILL.md#opening).

The interview ends when the user accepts the chain, or when another "why?" would leave the product's reach (it becomes the customer's organisation or regulation).

## Problem statement

Write it into the concept's `Problem And Goal` and `Root Cause` sections:

- **Problem owner**: the persona and role who feels it.
- **Job to be done**, **Problem** and **Goal**: the three lines that open `Problem And Goal`, in the [format](../SKILL.md#clarification) the skill fixes.
- **Root cause**: the "why" chain from symptom to cause, each step with its source as above; a remaining `my guess` stays visible as an assumption. Quote the user (with their role, never a customer person's name) only where the exact wording matters.
- **Success** and **out of scope**: as beerfac_concept's Success Criteria and Out Of Scope.

Done when the job and the problem name no solution, every step has a source or is visibly a guess, and the user has accepted both (a "yes" to the Q1 and Q2 you stated counts).
