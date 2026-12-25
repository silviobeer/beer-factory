# Discovery and evaluation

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

Launch the four **Wave 1 Discovery Scouts** from [references/scouts.md](scouts.md) in parallel using the **standard** model tier defined there:

1. **Codebase Cartographer** — module map, boundary smells, coupling, ownership, high-fan-in files.
2. **Feature Flow Tracer** — end-to-end user/data flows, redundant layers, duplicated validation, hard-to-reason paths.
3. **Architecture Historian** — docs, specs, ADRs, and git history; strained past decisions and ADR candidates.
4. **Simplicity Refactorer** — unnecessary abstractions, single-caller wrappers, parallel sources of truth, dead scaffolding.

While Wave 1 runs, execute a concise **local evidence pass**:

- File tree and major directories: `rg --files`
- Manifests, scripts, lockfiles, and framework configs
- Repeated names or duplicated domain concepts via focused `rg`
- Debt markers: `rg -n "TODO|FIXME|HACK|deprecated|legacy|temporary|workaround"`
- Oversized files (line counts or language tooling)
- Git churn hotspots (`git log`, `git diff --stat`, `git ls-files`)
- Existing test coverage of candidate production areas (strictly for refactor risk, not test-suite quality)

### Phase 3: Synthesize Candidate Opportunities

Merge Wave 1 findings and local evidence into **up to five buildable candidate opportunities** using the research baseline in [references/scouts.md](scouts.md):

- Cluster overlapping smells into coherent structural themes rather than isolated nitpicks.
- Drop speculative, taste-only, or unverifiable ideas.
- Classify every candidate explicitly as:
  - **pure refactor** — preserves observable user-facing behavior, UI, and public contracts → eligible for **Execute** (when small, low-risk, and easily reversible) or **Promote** directly into `beerfac_tech-concept`.
  - **behavior-changing** — changes UX, product behavior, or external contracts → must route to `beerfac_concept`.

Use the [architecture guide](architecture.md) to draft the observed graph from verified paths, including healthy context and clearly marked gaps. Trace questionable links to callers and check metric definitions and design token sources. Sketch a compatible proposed graph, tying each change to a candidate. Preserve unaffected boundaries. Without a supported target, keep both graphs identical.

### Phase 4: Wave 2 — Parallel Evaluation Scouts

Pass both graphs, the Run Frame and the Phase 3 candidate list (with evidence and initial classification) to the two **Wave 2 Evaluation Scouts** in [references/scouts.md](scouts.md) in parallel using the **strong** model tier defined there:

5. **Refactor Safety Reviewer** — characterization tests, rollback risks, fitness functions, validation commands, and optional one-line `beerfac_debt-collector_tests` and `beerfac_debt-collector_security` hand-off notes.
6. **Delivery Impact Strategist** — delivery velocity impact, risk/effort/reversibility trade-offs, verification of the pure-refactor vs. behavior-changing classification, recommended pipeline entry (`direct execute (via Execute)`, `beerfac_tech-concept (via Promote)`, `beerfac_architecture (existing PROJ)`, `beerfac_concept`, `beerfac_4-dev`, `documentation owner`, `beerfac_debt-collector_security`, or `none`), and what to postpone.

Resolve disagreements against code. Score each surviving opportunity 1–5 across the seven criteria in [references/artifacts.md](artifacts.md). Finalize rankings, remove unsupported changes and reconcile both graphs with the final IDs.
