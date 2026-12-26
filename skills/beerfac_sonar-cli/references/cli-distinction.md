# Sonar CLI Distinction

## Decision Table

| Need | Use | Why |
| --- | --- | --- |
| Upload full project analysis | `sonar-scanner` | It reads `sonar-project.properties`, analyzes source, imports coverage, uploads a report, and creates a compute-engine task. |
| CI pipeline scan | `sonar-scanner` | CI should use an explicit analysis token and deterministic config. |
| Check authenticated account/org | `sonar auth status` | The developer CLI owns its login state. |
| List projects or issues | `sonar list projects`, `sonar list issues` | The developer CLI returns API data in terminal-friendly formats. |
| Call Sonar APIs | `sonar api <method> <endpoint>` | Useful for project creation, compute-task polling, measures, and token generation. |
| Scan one local file interactively | `sonar verify --file <file>` | File-level developer feedback; not a substitute for project analysis. |

## Mental Model

`sonar-scanner` is the build/analysis uploader.

`sonar` is the operator console.

They may point at the same SonarCloud/SonarQube instance, but their authentication flows are separate in practice. Do not assume the scanner can use the `sonar` CLI's stored login. Prefer `SONAR_TOKEN` for scanner runs.

## Minimal TypeScript/Next Pattern

```properties
sonar.host.url=https://sonarcloud.io
sonar.organization=<org-key>
sonar.projectKey=<org-or-owner>_<repo-or-project>
sonar.projectName=<display name>

sonar.sources=src
sonar.tests=tests
sonar.sourceEncoding=UTF-8

sonar.exclusions=src/lib/supabase/types.ts
sonar.test.inclusions=tests/**/*.test.ts,tests/**/*.test.tsx,tests/**/*.dbtest.ts
sonar.javascript.lcov.reportPaths=coverage/lcov.info
```
