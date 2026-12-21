# Reproduce and diagnose

### 3. Reproduce before proposing a fix

For browser-facing reports, start the application using its documented command
and reproduce the exact user flow in a real browser. Capture the smallest useful
evidence: final screenshot plus a trace, console excerpt, or failed network
request when it explains the defect. Record browser, viewport, route, test data,
and account role.

For API, worker, CLI, data, or build defects, use the narrowest deterministic
command or request that demonstrates expected versus actual behavior. Do not
force a browser onto a non-browser bug.

Classify the outcome explicitly:

- `reproduced` — the observed failure matches the report;
- `different-failure` — a failure exists, but it is not the reported one;
- `not-reproduced` — the documented conditions were exercised without failure;
- `blocked` — credentials, environment, data, tooling, or safety constraints
  prevent a meaningful attempt.

Do not change production code for `different-failure`, `not-reproduced`, or
`blocked` reports. Record attempts, evidence, and the smallest next step that
would distinguish the leading hypotheses. A different observed failure is a
separate bug unless the user authorizes it. Instrumentation is a separate
proposed change, not a guessed fix.

For a UI bug, absence of real-browser verification is a release gap. If browser
automation is unavailable, report the degraded result and do not claim the bug is
fully verified unless the user explicitly accepts that gap.

### 4. Trace the code cause and test escape

Follow the reproduced path from the user-visible failure into the smallest
responsible code boundary. Distinguish:

- **trigger:** the input, state, timing, environment, or sequence that exposes the
  defect;
- **code cause:** the incorrect logic or contract that produces it;
- **test escape:** the property of the test system that allowed the code cause to
  ship.

Inspect existing tests before writing the plan. Run the nearest relevant tests
unchanged and read their assertions, fixtures, mocks, environment, and selection
rules. When the report asks why CI missed the defect, inspect the actual workflow,
test command, filters, and available historical result rather than inferring CI
coverage from local filenames. Classify the primary escape as one of:

1. `missing-coverage` — no test exercised the behavior;
2. `wrong-layer` — coverage existed, but not at the boundary where behavior broke;
3. `weak-oracle` — the test ran the path but asserted too little or the wrong result;
4. `unrepresentative-fixture` — data, permissions, flags, locale, viewport, or
   timing omitted the trigger;
5. `mock-bypass` — a mock replaced the faulty integration or behavior;
6. `not-selected` — the relevant test was disabled, quarantined, misnamed, or not
   run by CI;
7. `flaky-or-racy` — nondeterminism hid the failure;
8. `changed-contract` — intended behavior changed without updating the test
   contract.

Name one primary escape and any contributing escapes. Avoid blaming a person;
describe the missing or ineffective system guard.
