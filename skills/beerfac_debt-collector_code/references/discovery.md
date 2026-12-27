# Discovery and evaluation

### Phase 1: Reuse existing evidence

The lead checks for Sonar by default, once before briefing scouts. This is optional evidence for Discovery. It never changes a project's quality gate.

1. Identify the repository, revision, local changes and branch or PR. Check configured Sonar project metadata and relevant existing project evidence under `<projects>/PROJ-<X>-<theme>/5_progress/`. Pair saved `sonar-issues.json` with its scan and revision records. A filename alone proves no match.
2. Where configured and accessible, use the read-only results workflow in `beerfac_sonar-cli` to fill gaps. Reuse matching issues, complexity, duplication and available dependency data. Verify project, revision, branch or PR, source scope and metric granularity. Exclude locally changed paths and aggregates affected by them. Never assign a project metric to a function.
3. Pass scouts a redacted summary with locations, provenance and gaps. Reuse verified measurements. For missing, stale, inaccessible or unverified data, inspect the affected code locally and mark unavailable measures. Continue without setup, credential requests, uploads, gate changes or writes to project evidence.

### Phase 2: Wave 1 — Parallel Discovery Scouts & Local Evidence Pass

<!-- only:claude -->
Delegation is the default. Spawn the four Wave 1 scouts in parallel as independent read-only subagents (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited findings following [references/scouts.md](scouts.md).
<!-- /only -->
<!-- only:codex -->
Delegation is the default when active Codex instructions allow subagents. Spawn the four Wave 1 scouts in parallel via `spawn_agent` (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited findings following [references/scouts.md](scouts.md).
<!-- /only -->
<!-- only:antigravity -->
Delegation is the default when active Antigravity instructions allow subagents. Launch the four Wave 1 scouts in parallel via `invoke_subagent` (and repeat for the two Wave 2 scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited findings following [references/scouts.md](scouts.md).
<!-- /only -->

Pass the Run Frame and [architecture guide](architecture.md) to each scout. Run independent scouts in batches if slots are limited. If delegation is unavailable, perform those passes locally and disclose which checks lacked independent review.

Use the **standard** tier for Wave 1. Divide responsibility as follows.

1. **Codebase Cartographer** — module map, boundary smells, coupling, ownership, high-fan-in files.
2. **Feature Flow Tracer** — user and data flows, caller → callee contracts and interface complexity.
3. **Architecture Historian** — docs, specs, ADRs, and git history; strained past decisions and ADR candidates.
4. **Simplicity Refactorer** — unnecessary data structures, competing sources of truth and redundant abstractions.

While Wave 1 runs, execute a concise **local evidence pass**:

- File tree and major directories: `rg --files`
- Manifests, scripts, lockfiles, and framework configs
- Repeated names or duplicated domain concepts via focused `rg`
- Debt markers: `rg -n "TODO|FIXME|HACK|deprecated|legacy|temporary|workaround"`
- Reported hotspots and their callers, using local measurements only for gaps
- Git churn hotspots (`git log`, `git diff --stat`, `git ls-files`)
- Existing test coverage of candidate production areas (strictly for refactor risk, not test-suite quality)

### Phase 3: Synthesize Candidate Opportunities

Verify reported calls against definitions and consumers after Wave 1. Cross-check data models against actual reads, writes and conversions, including internal state that never crosses a module boundary. Before ranking, flag every evidenced behavior-preserving simplification in the observed map. Require a source location, concrete cost or risk and a specific remedy. Include local, deferred and already tracked work. Confirm tool signals in code. Exclude speculation, taste preferences, behavior changes and complexity justified by domain rules, isolation, compatibility, audit history or measured performance. Document the reason in the evidence index. Give each distinct problem one flag, retaining all affected locations.

Select **up to five buildable candidate opportunities** from the full evidence using the [research baseline](scouts.md).

- Group symptoms by root cause. Require a concrete change scenario or failure risk tied to ownership, data representation, interface coupling or duplicated business rules. When a data model causes interface complexity, rank the underlying problem once. Keep isolated lint or Sonar findings out of the shortlist. Count a finding confirmed by several tools only once.
- Apply the baseline classification to each candidate and record the protected behavior.

Use the [architecture guide](architecture.md) to draft the observed graph from verified paths, including healthy context and clearly marked gaps. Trace questionable links to callers and check metric definitions and design token sources. Sketch a compatible proposed graph, tying each change to a candidate. Preserve unaffected boundaries. Without a supported target, keep both graphs identical.

### Phase 4: Wave 2 — Parallel Evaluation Scouts

Even with no candidates, pass both maps, the full draft register, evidence for necessary complexity, the [routing table](artifacts.md), the Run Frame and the Phase 3 candidate list (with evidence and initial classification) to the two **Wave 2 Evaluation Scouts** in [references/scouts.md](scouts.md) in parallel using the **strong** model tier defined there:

5. **Refactor Safety Reviewer** — check both maps, contracts and every flag for hidden behavior changes and duplication. Assess verification and rollback.
6. **Delivery Impact Strategist** — compare maps and register for omissions and unjustified flags. Challenge coupling, payoff and classification. Recommend a route or deferral.

Return both reviews to the lead for reconciliation and ranking in Discover step 4.
