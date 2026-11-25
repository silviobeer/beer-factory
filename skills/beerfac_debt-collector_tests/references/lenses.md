# Analysis lenses

Read the section for your lens. Every finding needs evidence and a protected-item check:
if the test is named in a decision record, is a regression guard, or is the only test
mapped to an acceptance criterion, flag it `protected: true` instead of recommending
removal.

Return findings as a list of objects: `id`, `lens`, `area`, `files`, `claim`,
`evidence`, `action`, `est_time_saved_s`, `protection_effect` (none | risk | gain),
`protected` (bool), `confidence` (high | medium | low).

## 1. Structure and time

Find where wall-clock goes, then the cheapest structural fix. Look for:

- Worker count and parallelism well below the machine's cores; per-file isolation turned
  on where tests do not need it (isolation re-imports modules per file and can dominate
  runtime in large suites); e2e running serially or with one worker when specs are
  independent.
- Heavy setup repeated per test or per file: building a database per file instead of
  cloning one template, booting a server per spec, re-seeding data that is read-only.
- Tests that wait with fixed sleeps instead of conditions; very long timeouts masking
  slow code; retries hiding flakiness.
- Everything running in every loop: slow volume/load tests, full-browser coverage of
  cases a unit test covers, suites that only need to run before release.
- Duplicate layers: the same behaviour asserted in unit, integration and e2e. Keep it at
  the cheapest layer that can fail for the right reason, and keep one thin e2e path.
- Test commands that run suites sequentially which could run side by side; CI sharding
  that is unbalanced (use per-file durations from the baseline to rebalance).
- Typecheck or lint running inside test commands when CI already does it.

Always say what the change risks (new shared-state flakes, port clashes, DB contention)
and how it will be verified.

## 2. Worthless tests

A test is a removal candidate when one of these holds and you can show it:

- **Tautology or no assertion**: asserts a constant, a mock's own return value, that a
  function was called when the call is the implementation, or never asserts at all.
- **Mock-only**: everything real is mocked away, so only the mock is tested.
- **Duplicate**: another test makes the same assertion on the same behaviour; name it.
- **Dead target**: tests code, a route, a component or a flag that no longer exists.
- **Frozen history replay**: replays an already-applied migration or one-time data
  change against an old state, when every environment is past it and a fresh-path test
  of the resulting state remains.
- **Implementation-coupled snapshot**: large snapshots nobody reads that break on every
  harmless change and are always updated blindly.
- **Permanently skipped** with no reason and no ticket.

Not a reason to remove: "it is slow" (fix or move it), "it is flaky" (diagnose it; a
flaky test of real behaviour is a bug in the test), "I do not understand it".

For each candidate, state what uniquely-covered lines or behaviours would be lost
(coverage diff by running the suite without it when feasible) and what else covers the
same behaviour.

## 3. Merge and refactor

- Near-identical tests differing in input: fold into a table-driven / parameterised test.
- Several files that each build the same fixture: extract one helper or fixture.
- One enormous file that serialises a parallel run: split along its natural seams.
- Test helpers duplicated across areas: one shared helper.
- Naming and structure: tests whose names do not say what behaviour they protect.
- Brittle selectors/locators and test-id usage in e2e that causes churn.

A merge must keep every distinct case; count the cases before and after.

## 4. Gaps

- **Coverage**: from the coverage report take files and branches with no coverage, then
  rank by risk: business rules, calculations, permission checks, data mutations,
  parsing/formatting and error paths first; generated code, type definitions, trivial
  getters and pure wiring last. Say which uncovered lines matter and which do not, so no
  one writes tests to chase a percentage.
- **Acceptance criteria**: where the repo has requirements (PRDs, specs, issue AC lists,
  feature files), build a table AC -> tests that prove it. An AC with no test, or whose
  only test would pass if the feature were broken, is a gap. If the repo has no
  requirements, state that and skip this part.
- **Escapes**: `fixme`/`skip` tests with a reason, recent bug-fix commits without a
  regression test, and known flakes are inputs for repair or new tests.

For each gap give: the behaviour to protect, the cheapest layer to test it at, the file
to put the test in, and the model tier it needs.
