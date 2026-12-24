# Verify a criterion

Use a reviewed command from the repository. Run from the specified worktree-relative directory in Bash with pipefail. Supply required environment variables by name. Keep credentials out of command lines and reports. The timeout is in seconds. Configure a reporter to emit only the current run on stdout (up to 16 MiB). Send diagnostics to stderr.

For unit, integration or native tests, use flat TAP 13/14 with numbered `ok 1 - exact test name` lines and a complete plan, or emit a single JSON object like the following. Convert other runner formats with a reviewed repository adapter that propagates failures, skipped tests and the actual exit status. Never synthesize a passing report from requested names.

```json
{"tests":[{"name":"rejects invalid edits","status":"passed"}]}
```

Browser tests require JSON. Each selected test must identify its actual mode and proof and describe observed assertions. A page load alone cannot prove a journey.

```json
{"tests":[{"name":"stores edits","status":"passed","mode":"browser-live","proof":"persistence","observations":{"write":"Submitted edited label","readBack":"Fresh session returned edited label"}}]}
```

- For a journey include `action` and `outcome`. Use `browser-mocked` only for client behavior.
- For persistence include `write` and `readBack` against real storage. For authorization include `identity`, `request` and `decision` from the actual service. Both require `browser-live`.
- Inspect the tests and reporter during independent review. Ensure each observation comes from a checked assertion, including the claimed service boundary. The gate verifies report structure and selected results, and cannot authenticate a dishonest reporter.

A missing, duplicated, failed or skipped selection, nonzero exit, unavailable command, timeout or incomplete report blocks the gate. Inspect the failing criterion in its worktree, repair the underlying issue and repeat verification. Criteria sharing the same `cwd` and `command` execute once per gate pass using the strictest timeout in the group, while each criterion still validates its own selected tests and receives an individual receipt binding its selection to the SHA-256 digest of stdout.
