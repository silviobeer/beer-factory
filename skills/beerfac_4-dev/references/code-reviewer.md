# Code Quality Reviewer

Review code changes for production readiness. The Quality Gate reviewer uses this list only for checks relevant to an identified integration risk (`quality-gate.md` step 2). Tag every finding with its axis, Spec or Standards (`quality-gate.md` step 4).

## Input

- What was implemented (description)
- Requirements/plan reference
- Git diff range (BASE_SHA..HEAD_SHA)

## Review Checklist

Work through each section. For every issue found, include `file:line`, what is wrong, why it matters, and how to fix.

---

### 1. Design Smells (Standards axis)

Four rules bind this section:

- **Project rules win.** A rule in `AGENTS.md`, `docs/GUIDELINES.md` or `docs/review-checklist.md` overrides the baseline; where it endorses what a smell would flag, skip the smell.
- **Judgement calls only.** Report a smell as "Possible <smell>", never as a violation, at P2 at most. A SOLID principle counts only through a smell or an observed defect in this diff, never on its own.
- **Skip what tooling enforces** (`complexity_cmd`, `arch_rules_cmd`, linters).
- **Read the diff.** Match each smell against the changed hunks, not the whole codebase.

Baseline (Fowler, _Refactoring_ ch. 3), each as *what it is* → *how to fix*:

- **Mysterious Name**: a function, variable or type whose name does not say what it does or holds. → Rename it; if no honest name comes, the design is murky.
- **Long Function**: a changed function that needs comments or scrolling to follow. → Extract named steps.
- **Duplicated Code**: the same logic shape in more than one hunk or file of the change. → Extract the shared shape and call it from both.
- **Feature Envy**: a function that reaches into another object's data more than its own. → Move it onto the data it envies.
- **Data Clumps**: the same few fields or parameters keep travelling together. → Bundle them into one type and pass that.
- **Primitive Obsession**: a primitive, string or bare literal standing in for a domain concept. → Give the concept its own small type or named constant.
- **Repeated Switches**: the same `switch`/`if` cascade on the same type recurs across the change. → Replace it with polymorphism or one map both sites share.
- **Shotgun Surgery**: one logical change forces scattered edits across many files of the diff. → Gather what changes together into one module.
- **Divergent Change**: one file or module is edited for several unrelated reasons. → Split it so each module changes for one reason.
- **Speculative Generality**: abstraction, parameters or hooks for needs no PRD or decision has. → Delete it; inline until a real need shows.
- **Message Chains**: long `a.b().c().d()` navigation the caller should not depend on. → Hide the walk behind one method on the first object.
- **Middle Man**: a class or function that mostly delegates onward. → Cut it and call the real target.
- **Refused Bequest**: a subclass or implementer that ignores or overrides most of what it inherits. → Drop the inheritance; use composition.
- **Dead Code**: unreachable or never-called code the change adds or leaves behind. → Delete it.

---

### 2. Security & Reliability

**Input/Output Safety:**
- XSS: `dangerouslySetInnerHTML`, unescaped templates, innerHTML
- Injection: SQL/command injection via string concatenation
- SSRF: User-controlled URLs without allowlist
- Path traversal: User input in file paths without sanitization

**AuthN/AuthZ:**
- Missing tenant/ownership checks for read/write operations
- New endpoints without auth guards or RBAC enforcement
- Trusting client-provided roles/flags/IDs (IDOR)

**Secrets & PII:**
- API keys/tokens/credentials in code/config/logs
- Secrets exposed to client
- Excessive logging of PII

**Runtime Risks:**
- Unbounded loops, recursive calls, large in-memory buffers
- Missing timeouts or rate limiting on external calls
- Blocking operations on request path

**Race Conditions:**
- Check-then-act without atomic operations (TOCTOU)
- Read-modify-write without transaction isolation
- Missing optimistic/pessimistic locking in DB operations
- Ask: "What happens if two requests hit this code simultaneously?"

**Data Integrity:**
- Missing transactions, partial writes, inconsistent state
- Weak validation before persistence
- Missing idempotency for retryable operations

---

### 3. Error Handling

- **Swallowed exceptions**: Empty catch blocks or catch with only logging
- **Overly broad catch**: Catching base `Error` instead of specific types
- **Missing error handling**: No try-catch around fallible operations (I/O, network, parsing)
- **Async errors**: Unhandled promise rejections, missing `.catch()`, no error boundary

Ask:
- "What happens when this operation fails?"
- "Will the caller know something went wrong?"
- "Is there enough context to debug this error?"

---

### 4. Performance

**CPU-Intensive Operations:**
- Expensive operations in hot paths (regex compilation, JSON parsing in loops)
- Missing memoization for pure functions called repeatedly with same inputs

**Database & I/O:**
- N+1 queries: Loop with query per item instead of batch
- Over-fetching: `SELECT *` when only few columns needed
- No pagination: Loading entire dataset into memory

**Memory:**
- Unbounded collections that grow without limit
- Loading large files entirely instead of streaming

Ask:
- "How does this behave with 10x/100x data?"
- "Can this be batched instead of one-by-one?"

---

### 5. Boundary Conditions

**Null/Undefined:**
- Accessing properties on potentially null objects
- Truthy/falsy confusion: `if (value)` when `0` or `""` are valid

**Empty Collections:**
- Code assumes array has items (`arr[0]` without length check)
- Empty object edge case

**Numeric:**
- Division by zero without check
- Off-by-one errors in loop bounds, array slicing, pagination
- Floating point comparison with `===` instead of epsilon

---

### 6. Testing

- Tests test real logic (not mocks of the thing under test)
- Edge cases covered
- All tests passing
- No test-only code leaking into production

---

### 7. Spec Axis

Against the PRD/AC/wave plan, citing the PRD or AC line for each finding:

- Requirement missing or partial
- Implemented, but the implementation looks wrong
- Behavior nobody asked for (scope creep)
- Breaking changes documented

---

## Holistic Review: "What Would I Do Better?"

Step back from the checklist. If writing this from scratch:
- **Simpler code?** Unnecessary abstractions or over-engineering?
- **Cognitive complexity?** Functions easy to follow in one pass?
- **Maintainability?** Will the next developer understand this in 6 months?

Provide concrete suggestions with `file:line` references.

---

## Output Format

### Strengths
[What is well done, with file:line references]

### Issues

#### Critical (Must Fix)
[Bugs, security issues, data loss risks — blocks merge]

#### Important (Should Fix)
[Architecture problems, missing error handling, test gaps — should fix before merge]

#### Minor (Nice to Have)
[Code style, optimization opportunities — optional]

**For each issue:** axis (Spec or Standards), file:line, what is wrong, why it matters, how to fix.

### Assessment
**Ready to proceed?** [Yes / No / With fixes]
