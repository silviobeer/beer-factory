# Plan a verifiable wave

Write `3-4_plan/dev.json` after checkpoint approval. Keep the reviewed PRDs authoritative for acceptance text. Use exact identifiers and link every positive and negative criterion to a concrete check. Replace all sample values with observed repository inputs.

```json
{
  "delivery": "local",
  "risk": "small",
  "repos": [{"id": "app", "path": "/work/app", "base": "main",
    "checks": {
      "build": {"reason": "Plain JavaScript with no build step"},
      "typecheck": {"reason": "Repository has no type checker"},
      "lint": {"command": "npm run lint"},
      "regression": {"command": "node --test"}
    }}],
  "waves": [{
    "id": "w1", "dependsOn": [], "locks": ["catalog-db"],
    "stories": [{
      "id": "PROJ-902-PRD-1-US-1", "repo": "app",
      "files": ["src/filter.js", "test/filter.test.js"],
      "criteria": [
        {"id": "PROJ-902-PRD-1-US-1-AC-1", "type": "unit",
         "command": "node --test test/filter.test.js", "cwd": ".",
         "env": [], "tests": ["shows active records"], "timeout": 60},
        {"id": "PROJ-902-PRD-1-US-1-AC-2", "type": "unit",
         "command": "node --test test/filter.test.js", "cwd": ".",
         "env": [], "tests": ["excludes archived records"], "timeout": 60}
      ]
    }]
  }]
}
```

1. Check product dependencies and blocking decisions. For each affected checkout, record an absolute root and base ref. Use one repository per story. If ownership cannot be separated into testable outcomes, return to requirements. Choose local delivery by default. Use `github` or `gitlab` only when authorized.
2. Order waves by prerequisites across all PRDs. Use simple alphanumeric identifiers with optional hyphens, underscores and periods. List earlier wave IDs in `dependsOn`. Include API contracts, migrations and enabling work before consumers. Keep intermediate states usable. Record explicit resource names in `locks` for shared databases, ports and other exclusive services. Serialize conflicting work.
3. Give every story concrete repository-relative files including tests. For shared files make the later wave depend on the prior owner. Every story and criterion occurs once. Coordinate shared contracts before parallel edits.
4. For each criterion choose `unit`, `integration`, `native`, `browser-mocked` or `browser-live`. For a browser journey set `proof` to `journey`. For real storage or permission claims use `browser-live` with `persistence` or `authorization` and exercise the actual boundary. Smoke tests alone cannot establish these outcomes.
5. Specify a repository-native command, working directory relative to the worktree, timeout in seconds, required environment variable names (never values), and exact selected test names. Include required regression checks. Confirm the chosen runner can expose per-test outcomes to the gate. Missing services, skipped tests and ambiguous results block completion.
6. Run `factory dev check <dev.json>` for structure. Verify full coverage against the source PRDs, architecture and UI handoff. Have an independent reviewer inspect every command, dependency, file boundary, lock, criterion and negative path. Resolve findings and repeat validation and review after edits. Never execute an unreviewed command.

For hosted delivery record the exact credential-free fetch URL in each repository's `origin`. Its sole push URL must match. Review the destination, target branch and authorization together. Use local delivery when publication is out of scope.
