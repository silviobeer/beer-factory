---
name: beerfac_status
description: "Report project progress, dependencies, recorded checks and blockers without starting work or changing records."
---

# Inspect project status

Read the saved project records. Never pull, initialize, repair, start a supervisor, clear a lease, refresh CI or change a file.

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the code repository). Below, `factory` means `bash @SKILLS_HOME@/beerfac_factory/scripts/factory`.

1. Run `factory projects list --json` for lifecycle, phase and unmet dependencies. Without a selected project summarize the list and stop. Flag missing records, ambiguous numbers and dropped prerequisites.
2. For one exact identifier run `factory dev status PROJ-<X>-<theme>`. Report any error verbatim. Keep legacy history intact. An active incompatible run must finish on its original version.
3. Give the recorded phase, wave, repair count, pending action and delivery report paths where available. A lease may be stale. Its presence alone proves no progress. Reports describe recorded results, and telemetry never proves a gate passed. A local report carries no hosted CI verdict.
4. At checkpoint confirm the delivery track and reviewed architecture exist before recommending development. Use `beerfac_guide` for earlier work or discovery-only projects. For interrupted development name the blocker and the same new-session invocation `beerfac_4-dev PROJ-<X>-<theme>` once resolved. Cleanup waits for human merge. Stop after reporting.
