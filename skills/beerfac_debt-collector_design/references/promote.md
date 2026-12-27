# Selection and handoff

Resolve only explicitly selected IDs in the named design run. Ask about ambiguity. Never substitute the highest-ranked seed.

1. Read `debt-collector-report.md`, `evidence-index.md`, `fitness-functions.md`, `adr-candidates.md` and `pipeline-input.md`.
2. Compare revisions, actual consumers, protected exceptions and active work against current code. Stop on stale evidence, conflicting requirements or unresolved decisions.
3. Preserve appearance, layouts, readability, semantics, public component contracts, events and product behavior. Route confirmed defects to `beerfac_bugfixing` and product or visual changes to `beerfac_concept`. Isolate a structural slice only with agreement.

For promotion confirm the fields below. Return the completed prompt without allocating a project, writing artifacts, launching another skill or using `/compact`.

```text
Use beerfac_tech-concept in <workspace> for Opportunity <N>.
Run: <projects>/_debt-collector-design/<run-id>/
Selection rules: @SKILLS_HOME@/beerfac_debt-collector_design/references/promote.md
Evidence: <paths and revisions>
Preserve: <contracts, states, themes, layouts and exceptions>
Scope and exclusions: <bounds>
New components if applicable: <name, owner, interface, existing alternatives and callers>
Migration order: <steps>
Parity checks: <commands and expected results>
Rollback: <steps>
Suggested theme or existing project: <theme or ID>
```
