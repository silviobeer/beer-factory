# Sonar operations

## Authentication Workflow

Check `sonar auth status` for the developer CLI. Verify the scanner's separate credentials in the intended worktree without printing values. For a token supplied through the environment use `test -n "${SONAR_TOKEN:-}"`. This checks presence only. If unavailable, obtain access through the approved secret source. Never generate tokens automatically or pass secrets as command arguments.

If the organization from `sonar auth status` differs from `sonar.organization`, either log into the correct org/account or change the project config only if that matches the user's intent.

## Quality Gate Workflow

Measured project state and quality gate status are separate. A project can have clean measures while `/api/qualitygates/project_status` returns `NONE` because no gate is assigned or no new analysis has run since assignment.

After explicit authorization choose only the necessary operations below. Inspect existing gates first. Create or copy one only if needed. The coverage threshold is an example. Confirm it before changing any condition.

```bash
sonar api get "/api/qualitygates/list?organization=<org>"
sonar api post "/api/qualitygates/create" --data "name=<gate-name>&organization=<org>"
# or copy an existing gate:
sonar api post "/api/qualitygates/copy" --data "id=<source-gate-id>&name=<gate-name>&organization=<org>"
sonar api post "/api/qualitygates/create_condition" --data "gateName=<gate-name>&metric=coverage&op=LT&error=80&organization=<org>"
sonar api post "/api/qualitygates/select" --data "organization=<org>&projectKey=<project-key>&gateName=<gate-name>"
```

Gate assignment is not retroactive. After assigning or changing a gate, the previous analysis may still show `NONE`; run a fresh `sonar-scanner` analysis before expecting `project_status` to become `OK` or `ERROR`.

Always check both assignment and evaluated status:

```bash
sonar api get "/api/qualitygates/get_by_project?organization=<org>&project=<project-key>"
sonar api get "/api/qualitygates/project_status?projectKey=<project-key>"
```

Do not use `security_hotspots` directly as a quality-gate metric through `create_condition`; check hotspots separately:

```bash
sonar api get "/api/hotspots/search?projectKey=<project-key>&ps=500"
```

## Read-only revision and file queries

For existing results, check the configured server's `/web_api` for supported parameters. URL-encode values. On the main branch, omit the branch parameter. For a named branch query the latest analysis without category filters before and after retrieving evidence.

```bash
sonar api get "/api/project_analyses/search?project=<project-key>&branch=<branch>&ps=1"
sonar api get "/api/measures/component_tree?component=<project-key>&branch=<branch>&strategy=leaves&qualifiers=FIL&metricKeys=complexity,cognitive_complexity,duplicated_lines_density,ncloc&ps=100&p=1"
```

Compare the newest analysis key and revision in both responses from the analysis endpoint. Require the same key and the requested Git SHA. Page through file measures and match paths to the reviewed sources. Missing metrics are unknown.

For PRs use `/api/project_pull_requests/list?project=<project-key>` to identify the PR and `pullRequest=<key>` instead of `branch` on supported issue and measure queries. Branch history cannot establish the analyzed PR revision. Require PR-specific analysis ID and revision evidence before and after live reads. If unavailable, use verified saved evidence or local inspection. Never infer a match from the branch name, date or PR head alone.

## Triage Workflow

After a successful scan:

```bash
sonar api get "/api/ce/task?id=<task-id>"
sonar list issues --project <project-key> --page-size 500
sonar api get "/api/measures/component?component=<project-key>&metricKeys=bugs,vulnerabilities,code_smells,security_hotspots,coverage,duplicated_lines_density,ncloc,complexity,cognitive_complexity"
sonar api get "/api/qualitygates/project_status?projectKey=<project-key>"
```

Prioritize fixes in this order:

1. Real bugs and vulnerabilities.
2. Security hotspots with actual exploitability.
3. Accessibility issues that affect users.
4. Cognitive-complexity and readability issues in recently touched files.
5. Mechanical style issues only when they are low-risk and broad enough to justify churn.

Use `NOSONAR` sparingly and only with a precise inline reason when the finding is a confirmed false positive or an intentional local-only prototype artifact.

## Coverage Workflow

Sonar's `coverage` metric combines line and branch/condition coverage. An LCOV line coverage value such as 85% can become Sonar coverage around 79.3% if branch/condition coverage is lower.

Use coverage exclusions sparingly. Exclude boundary wrappers only when justified, such as:

- Next.js `page`/`layout` wrappers.
- Server-action wrappers with no domain logic.
- Generated Supabase types.
- Supabase client factories.

Keep domain logic, repositories, services, validation, and UI components in coverage scope.

For separate unit and DB Jest configs, use a clean output directory and the repository’s installed merger. Include only reports generated for the current revision. For example, with empty coverage directories and configured test scripts:

```bash
npm run test:unit -- --coverage --coverageDirectory=coverage/unit
npm run test:db -- --coverage --coverageDirectory=coverage/db
./node_modules/.bin/lcov-result-merger "coverage/**/lcov.info" "coverage/lcov.info"
```

If the repo uses different scripts or reporters, preserve the same shape: produce one merged `coverage/lcov.info`, point `sonar.javascript.lcov.reportPaths` at it, then scan.
