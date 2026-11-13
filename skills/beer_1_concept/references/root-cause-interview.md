# Root-Cause Interview

How beer_concept's [Clarification](../SKILL.md#clarification) pass reaches the original problem. Treat the seed as a **symptom** until proven otherwise: the idea it brings is one candidate answer to a problem nobody has written down yet.

## Interview

Interview the user, who speaks for the problem owner (or relays your questions), in the spirit of *The Mom Test*:

- **One question per message**, open-ended and short. Wait for the answer.
- **Anchor on the last real time** it happened: "Tell me about the last time ...", "What happened next?", "What did you do instead?". Past facts over opinions, hypotheticals and wishes ("would you use ...?").
- **Ladder down with "why?"** from what they asked for, to what they were trying to get done, to what it costs (time, risk, liability, compliance, money), to why the current product does not prevent it.
- **Listen for the persona**: who was hurt, in which moment of their work, and who else was involved. Map them to the personas and roles in `docs/PRODUCT.md`.
- **Stay neutral**: keep solutions out of your questions; park the seed's idea for [Opening](../SKILL.md#opening).
- **Check between questions**: verify each answer against the docs and the code before the next question, and bring the finding into the follow-up ("The app only syncs 30 days of history; is that the gap you hit?"). Ask only for what the user or the problem owner knows.
- **Play back** every few answers: two or three sentences of what you heard, then "what did I get wrong?".

The interview ends when another "why?" would leave the product's reach (it becomes the customer's organisation or regulation) and the chain from the seed to that cause holds without gaps.

## Problem statement

Write it into the concept's `Problem And Goal` and `Root Cause` sections:

- **Problem owner**: the persona and role who feels it.
- **Statement**: one or two sentences, with no solution in them.
- **Root cause**: the "why" chain from symptom to cause, each step with its evidence (answer, code path `repo/path:line`, ticket, number) or marked as an assumption.
- **Interview notes**: the answers the chain rests on, quoted or closely paraphrased, with the speaker's role (never a customer person's name).
- **Success** and **out of scope**: as beer_concept's Success Criteria and Out Of Scope.

Done when the statement names no solution, every claim has evidence or is marked as an assumption, and the user confirms it in their own words. "Yes, looks fine" is not confirmation: replay it as a choice between your statement and a sharper alternative.
