## Interview Rules

<HARD-GATE>
Do NOT write code, scaffold a project, edit production files, or create a wave plan until you have presented a feature concept and the user has approved it. Never invoke beerfac_4-dev, beerfac_architecture or any other implementation skill from concept, not even after approval: the concept ends at the handoff.
</HARD-GATE>

<HARD-GATE>
Do NOT fill gaps with assumptions. If you catch yourself thinking "I assume the user means X", ask the user instead. Probable is not certain.
</HARD-GATE>

<HARD-GATE>
A vague "yes" is not clarification. An answer only counts when it points at one concrete decision. "Yes" (or "yes to Q1-Q3") to a numbered question whose recommended answer you stated is concrete: it accepts that recommendation. "Yes", "looks fine", "should work", "probably", "I think so", or "mostly" given to a whole section, a summary, or a question without a stated recommendation are non-answers. Re-ask with specific alternatives.
</HARD-GATE>

**Rounds.** Ask in numbered rounds: every question you can ask now in one message, each with your recommended answer, then wait. Word each question so that "yes" accepts your recommendation; prefer multiple-choice when helpful, open-ended when options would bias useful context. In the text the user reads, call a question by its title, not only by its number or `Q-<X>-<nn>` ID. The [root-cause interview](root-cause-interview.md), the [Clarifying Questions](scope.md#clarifying-questions) and the [Closing Round](scope.md#closing-round) all use this format:

```
❓ **Q1** - **<title>**: <question, with choices when they help>

➡️ <your recommended answer and why>
```

**Facts are yours, decisions are the user's.** Look up anything the docs or code can answer (or send a read-only search or [research](scope.md#research) subagent) instead of asking; only questions downstream of that lookup wait. Never answer the user's side of a decision yourself.

**Open Questions instead of blocking.** A question the user cannot answer now, because it needs someone else, a prototype or a task first, becomes an `## Open Questions` item with its `via:` ([format](concept-template.md#open-questions)) instead of blocking the round. Do not push the user to decide questions whose answers they do not have yet.
