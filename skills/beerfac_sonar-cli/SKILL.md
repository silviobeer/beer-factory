---
name: beerfac_sonar-cli
description: "Configure optional Sonar scans, verify analysis and coverage, troubleshoot authentication and triage findings."
---

# Verify a Sonar analysis

Use this skill for existing results, Sonar setup, a requested scan or a configured project quality gate. Return the analyzed revision, task result, gate status, findings and coverage gaps. For an existing analysis, inspect its evidence before considering a new upload.

**Projects folder.** Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`. Resolve `<projects>` with `factory projects` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repo). Keep project evidence in `<projects>/PROJ-<X>-<theme>/5_progress/`.

## 1. Choose the scope

| Request | Action |
|---|---|
| Inspect results or troubleshoot | Start with read-only checks. Use `sonar` for account status, issues, measures and task details. |
| Code debt discovery | Use existing access only. Go directly to step 4 for read-only results. Skip setup, scanning and gate enforcement. |
| Set up analysis | Agree on the host, organization, project key and source scope. Configure the repository in step 2. |
| Standalone scan | Use the approved repository command or `sonar-scanner` for a whole-project upload. |
| Project quality gate | Follow the [quality gate](../beerfac_4-dev/references/quality-gate.md) after all waves. Use `factory quality <X> <theme> run sonar` in the persistent worktree to run the configured `sonar_cmd`. |
| QA or bugfix | QA consumes existing evidence without rescanning. For bugfixes use only existing configuration and both CLIs. Explain any optional skip. |

For the project gate, `sonar_required: true` or a root `sonar-project.properties` makes analysis mandatory. An explicit `false` cannot override that file. A command alone does not require a scan. Record permitted skips through the quality gate. Stop on invalid policy or missing required tools, credentials or evidence.

## 2. Prepare the worktree

Use the [CLI comparison and example configuration](references/cli-distinction.md) when choosing a tool or setting up a repository. For authentication, coverage merging, gate administration or issue classification, follow [Sonar operations](references/operations.md).

1. Confirm the intended worktree, revision, branch or pull request, server and project. Note local changes that affect the scan. Inspect existing scripts, lockfiles, test configuration, source roots and coverage reports.
2. **Setup only.** Set `sonar.host.url`, `sonar.projectKey`, Cloud's `sonar.organization`, source and test roots and the language-specific coverage path in `sonar-project.properties`. Ignore `.scannerwork/` and generated coverage. Add scripts only when consistent with the build.
3. Before uploading code, creating credentials or changing a shared gate, confirm authorization for that action. Verify scanner access in this worktree through the approved secret source. Keep tokens out of commands, logs and commits.
4. Before each scan generate fresh coverage and verify that the configured report exists and resolves to indexed files. Avoid repeating coverage already generated for this revision by the gate.

## 3. Verify the exact analysis

Record the start time and run the selected command. Require a successful exit and a fresh `.scannerwork/report-task.txt` written at or after that time. A successful `sonar analyze` or `sonar verify` alone proves no project upload.

Read the task ID from that file. Wait for the matching compute task to succeed within the available timeout. Stop on failure, cancellation or timeout. Use the returned analysis ID to verify the gate. Confirm the project and revision before attributing results.

```bash
sonar api get "/api/ce/task?id=<task-id>"
sonar api get "/api/qualitygates/project_status?analysisId=<analysis-id>"
```

## 4. Report findings and hand back control

For code debt discovery, follow the [read-only revision and file queries](references/operations.md). Read only relevant issues and measures. Verify the latest scoped analysis against the requested revision before and after reading live results. Discard results if the analysis changed or its revision is uncertain. Use the relevant file component key for file measures. Return redacted evidence, scope and gaps to the collector, then stop before gate reporting or repair coordination.

For the default branch use these queries. For other branches or pull requests select the matching scope on each query. Fetch every page and compare totals. If the branch has advanced or scope cannot be verified, report the gap.

```bash
sonar api get "/api/issues/search?componentKeys=<project-key>&resolved=false&ps=500"
sonar api get "/api/hotspots/search?projectKey=<project-key>&ps=500"
sonar api get "/api/measures/component?component=<project-key>&metricKeys=bugs,vulnerabilities,code_smells,security_hotspots,coverage,duplicated_lines_density,ncloc,complexity,cognitive_complexity"
```

Report measures separately from the gate. A missing gate or `NONE` leaves required analysis unverified. Report a failed gate as failed even if no open issues appear. Review hotspots separately.

For each project scan save the complete issue response as `sonar-issues.json` under the project's `5_progress/`. Record it with `factory quality <X> <theme> sonar-issues "<absolute issue file>"`. Return confirmed BLOCKER, CRITICAL and MAJOR findings in changed files to the coordinator. It owns the three repair rounds and any carry-forward evidence. Never launch a competing repair loop.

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
