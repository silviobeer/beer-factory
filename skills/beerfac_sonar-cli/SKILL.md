---
name: beerfac_sonar-cli
description: "Configure optional Sonar scans, verify analysis and coverage, troubleshoot authentication and triage findings."
---

# Sonar CLI

Use Sonar when requested or configured. If required, missing credentials, unavailable analysis or an unverified gate block completion. Obtain authorization before uploading code or changing a shared gate.

## Choose the command

Use the two Sonar CLIs for different jobs:

- `sonar-scanner`: whole-project analysis upload. Use for CI, quality gates, coverage import, `sonar-project.properties`, and final source scans.
- `sonar`: developer/operator CLI. Use for `sonar auth status`, creating/listing projects, listing issues, calling Sonar APIs, scanning one file, and generating one-off tokens.

If the user is confused about the two tools, read `references/cli-distinction.md`.

For configured `sonar_cmd`, require a fresh `.scannerwork/report-task.txt` after `sonar-scanner`. Confirm the compute task and gate for the intended revision. A zero exit from `sonar analyze` or `sonar verify` alone can reflect an empty analysis.

## Project Setup Workflow

1. Inspect the repo before writing config:
   - package/build system: `package.json`, lockfiles, test runner config.
   - existing Sonar config: `rg --files -g 'sonar-project.properties' -g '.sonar*'`.
   - coverage output paths.
2. Create or update `sonar-project.properties` with stable project metadata:
   - `sonar.host.url`
   - `sonar.organization` for SonarQube Cloud
   - `sonar.projectKey`
   - `sonar.sources`
   - `sonar.tests`
   - language coverage path, such as `sonar.javascript.lcov.reportPaths=coverage/lcov.info`
3. Add `.scannerwork/` to `.gitignore`; coverage output should normally already be ignored.
4. Add local scripts only when they match the repo:
   - `test:coverage` should generate the report referenced by Sonar.
   - `sonar` can call `sonar-scanner`.
5. Run coverage before the scanner.
6. Run `sonar-scanner` with an analysis token, normally through `SONAR_TOKEN`, never committed. Use the repository’s approved secret source and check availability in the actual worktree without printing the token.
7. Wait for the compute task, then pull issue and measure data through `sonar api` or `sonar list issues`.
8. Keep project measured state separate from quality gate status. Clean measures do not mean an enforced gate exists.

## Verify access, scope and results

Use [Sonar operations](references/operations.md) for authentication, quality gate assignment, issue triage and coverage merging. Validate coverage paths before scanning. Prioritize security findings and check for false positives before changing code or suppressing a warning.

## Final Verification Bundle

Run this bundle before declaring Sonar clean:

```bash
sonar api get "/api/issues/search?componentKeys=<project-key>&resolved=false&ps=500"
sonar api get "/api/hotspots/search?projectKey=<project-key>&ps=500"
sonar api get "/api/measures/component?component=<project-key>&metricKeys=bugs,vulnerabilities,code_smells,security_hotspots,coverage"
sonar api get "/api/qualitygates/project_status?projectKey=<project-key>"
```

Report the revision, task result, gate, unresolved issues and coverage gaps. A missing task or gate leaves required analysis unverified.

## Common Failure Modes

- `sonar.organization` missing: SonarQube Cloud scanner config is incomplete.
- `Project not found`: wrong `sonar.projectKey`, wrong `sonar.organization`, missing project, or token lacks access.
- Scanner 403 while `sonar auth status` is connected: the scanner is not using the `sonar` CLI login token; pass `SONAR_TOKEN`.
- Coverage warning about unresolved paths: LCOV references files outside indexed `sonar.sources`/`sonar.tests`, or test helper files are not included in `sonar.test.inclusions`.
- Missing blame warnings are expected with dirty/uncommitted files and do not necessarily affect quality gate conditions.
- Quality gate status remains `NONE` after assignment: run a fresh `sonar-scanner`; gate assignment is not retroactive.

## Official References

- SonarScanner CLI: https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/scanners/sonarscanner-cli
- SonarQube CLI command reference: https://docs.sonarsource.com/sonarqube-developer-tools/sonarqube-cli/using-sonarqube-cli/commands
- Sonar Web API: https://docs.sonarsource.com/sonarqube-server/extension-guide/web-api
