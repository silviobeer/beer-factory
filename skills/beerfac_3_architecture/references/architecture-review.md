# Check architecture

After writing and after every edit, run the structure gate (failure blocks review and handoff):

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory check architecture \
  <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md \
  <projects>/PROJ-<X>-<theme>/2_PRDs
```

Technical soundness, baseline-override need, and the lens triage and answers (§ 5) remain review judgments: the lenses produce the content, cross-review checks it. Once it passes, run cross-review without asking:

```bash
bash @SKILLS_HOME@/beerfac_factory/scripts/factory review architecture <X> <theme> \
  --artifacts <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md \
    <projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-migration-design.md \
  --ground-truth <projects>/PROJ-<X>-<theme>/1_concept/PROJ-<X>-concept.md \
    <projects>/PROJ-<X>-<theme>/2_PRDs/PROJ-<X>-PRD-*.md docs/ARCHITECTURE.md docs/GUIDELINES.md \
    <projects>/PROJ-<X>-<theme>/1d_prototypes/implementation-handoff.md \
    <design-language file read as input, local or shared> \
    <sibling PROJ files read as input> \
    <system docs pages read in Step 1> \
<!-- only:claude,codex -->
  --author-provider <current-writer> --persist --round 1
<!-- /only -->
<!-- only:antigravity -->
  --author-provider antigravity --author-model "<session-model>" --persist --round 1
<!-- /only -->
```

- Drop nonexistent paths (missing files fail the call), never drop a PRD. If the context cap rejects the call, tell the user which non-PRD inputs you left out.
- `--persist` is mandatory (Checkpoint 1 reads the persisted round and ledger).
- Reconcile and re-review through round 3 while findings remain, keeping revised `**Summary:**` lines in sync and re-running the structure gate after edits. Further rounds only on user request.
