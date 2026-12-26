# Discovery and evaluation

### Phase 2: Wave 1 — Parallel Lens Scouts (`standard` tier)

<!-- only:claude -->
Delegation is the default. Spawn the four Wave 1 lens scouts in parallel as independent read-only subagents (and repeat for the two Wave 2 evaluation scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited structured findings following [references/scouts.md](scouts.md).
<!-- /only -->
<!-- only:codex -->
Delegation is the default when active Codex instructions allow subagents. Spawn the four Wave 1 lens scouts in parallel via `spawn_agent` (and repeat for the two Wave 2 evaluation scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited structured findings following [references/scouts.md](scouts.md).
<!-- /only -->
<!-- only:antigravity -->
Delegation is the default when active Antigravity instructions allow subagents. Launch the four Wave 1 lens scouts in parallel via `invoke_subagent` (and repeat for the two Wave 2 evaluation scouts after Phase 3). Tell every scout it is read-only, is not alone in the codebase, and must return concise, path-cited structured findings following [references/scouts.md](scouts.md).
<!-- /only -->

Share the [test map guide](map.md) with each scout. Batch independent scouts within available slots. If subagents are unavailable, execute the same scout streams locally and record that limitation in the report.

Pass `orientation.md`, `baseline.md`, and the initial protected-item list to the four **Wave 1 Lens Scouts** in [references/scouts.md](scouts.md) (`standard` tier):

1. **Structure & Time Scout** — parallelism, per-file isolation, repeated setup/DB/server/seeding, fixed sleeps/timeouts/retries, rarer gates, duplicate layers, sequential commands, CI sharding.
2. **Worthless Tests Scout** — tautologies, mock-only tests, named duplicates, dead targets, frozen history replays, brittle snapshots, unreasoned skips, with coverage-diff evidence.
3. **Merge & Refactor Scout** — table-driven folds (with before/after case counts), shared fixtures/helpers, splitting huge serialising files, naming, brittle E2E selectors.
4. **Coverage & AC Gaps Scout** — risk-ranked uncovered branches, `AC -> tests` mapping from `<projects>/PROJ-*/2_PRDs/` or specs when present, and escapes (`fixme`/`skip`, bug fixes lacking regression tests, flakes).

### Phase 3: Synthesize Opportunities & Protected Items

Merge Wave 1 findings into **up to five concrete opportunities** plus a consolidated **protected-item list** using the judgement calls in [references/scouts.md](scouts.md). Keep findings without evidence as `unverified` (never in a package). Classify every candidate explicitly as:

- **`test-only bounded`** — edits tests, test config, fixtures, or helpers only, fits a single repo disjoint from active worktrees, and requires no runner/framework replacement, new external test service, or `docs/ARCHITECTURE.md` override → eligible for **Execute**.
- **`architectural test initiative`** — runner/framework replacement, containerized DB/contract harness, multi-repo test architecture, or `docs/ARCHITECTURE.md` baseline change → eligible for **Promote** straight into `beerfac_tech-concept`.
- **`product bug / code debt / behavior change`** — route product bugs to `beerfac_bugfixing`, production-code testability debt to **Code-debt hand-off** (`beerfac_debt-collector_code`), and product/AC changes to `beerfac_concept`.

Verify observed assertions and dependencies locally. Draft both maps against the baseline. Include unaffected context and protected cases. If no change is supported, reuse the current map.

### Phase 4: Wave 2 — Parallel Evaluation Scouts (`strong` tier)

Pass both maps, the Phase 3 candidate list, `baseline.md`, and consolidated protected-item list to the two **Wave 2 Evaluation Scouts** in [references/scouts.md](scouts.md) in parallel (`strong` tier):

5. **Protection & Regression Reviewer** — audits deletes/merges/parallelism changes for lost unique coverage, protected-item violations, new shared-state/port/DB flake risks, required 3–5x stress-run commands, fitness functions, and one-line `beerfac_debt-collector_code` hand-off notes.
6. **Suite Impact Strategist** — challenges wall-clock savings vs. protection gain vs. effort/reversibility, orders cheap/safe/high-saving work first and gap-filling last, verifies classification, and assigns exact `Recommended pipeline entry` (`direct execute (via Execute) | beerfac_tech-concept (via Promote) | beerfac_architecture (existing PROJ) | beerfac_4-dev | beerfac_bugfixing | beerfac_debt-collector_code | beerfac_concept | documentation owner | none`).

Score every surviving opportunity 1–5 across the 7 criteria in [references/artifacts.md](artifacts.md) and finalize rankings.
