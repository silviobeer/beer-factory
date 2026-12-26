# Assess system fit

### 2. System Fit

Answer in order: does the current architecture fit this PROJ, and how should it be built? Docs show where to look; code is the evidence. Read [design-guidelines.md](design-guidelines.md) before judging fit.

1. **Locate:** For each PRD (per story if they diverge), inspect code read-only to locate touched repos, modules, endpoints, entities, screens, components, jobs, and messages (repos from `ARCHITECTURE.md` sit beside the docs folder). Keep file paths. Delegate the code reading: one subagent per repo, and within a repo one per PRD (or per story group) once the PROJ has 3 or more PRDs. Each returns, per requirement, the code paths found and its proposed classification (step 2) with evidence; you check and own the classification.
2. **Classify:** Tag each requirement `reuse` (as-is), `extend` (changes existing code), `new` (missing; name repo and layer), or `conflict` (breaks a documented invariant or cross-repo contract like tenancy, published API, or sync).
3. **Judge fit:** Give one verdict per PRD (or one for the PROJ if all agree) with code paths:
   - `fits`: built from `reuse`/`extend`/`new` following existing structure (fit, not work volume).
   - `strains`: in-place adds high complexity per [design-guidelines.md](design-guidelines.md) (second responsibility or PROJ-only branches, scattered edits across unrelated modules/repos, unsupported stack/runtime/store, shared entity or published/frozen contract changed for PROJ-only needs, or release-coupling independent repos).
   - `does not fit`: no home in current structure, or a load-bearing choice works against it (including a `conflict` avoided cleanly via decoupling).
4. **Choose approach:** Build `fits` in place. Default `strains`/`does not fit` to a decoupled module or service behind one narrow contract (API, message, or extension point):
   - Choose the smallest boundary: a module in an existing repo when stack/deployment suit it; a new service (own repo and deployable) only for separate runtime, scaling, release cycle, or data store.
   - Decoupled parts obey all system invariants (such as tenancy, where applicable) and reuse existing capabilities via contracts.
   - Building `strains` in place needs explicit justification (e.g., atomic transaction or indivisible ownership).
   - Record decoupling as a decision stating boundary, sole contract, and why in-place was rejected (`**Summary:**` names where new code lives and the sole change point in existing code; new services add `**Changes baseline:**` for the repo map).
   - Report verdict and approach in two lines before designing; ask the user to confirm before adding a new deployable.
5. **Stop on blocking conflicts or gaps:** An unavoidable `conflict` or requirement gap (too open/inconsistent to place) stops this skill until the PRD changes. Finish steps 1–4 across **all** PRDs first so every blocker surfaces in one pass; write no architecture or decision (leave existing files untouched). End with a stop report in the conversation language, worded for the user's level (§ 0; product terms at level 1): per finding, list IDs (PRD, story, AC), what is missing/inconsistent, why the system blocks it in plain words, the product decision needed, and one developer evidence line (doc page + code path). Route open product decisions to `beerfac_concept`, then require revised and approved PRDs before reassessment. Never plan around an invariant.
6. **Fix repository set:** Repos with `extend`/`new` are touched (read-only repos are not); new services are `new`; unchecked-out repos are `not verified` (noting what went unchecked); changed cross-repo contracts name both sides.

### 3. Library Scan (Build vs. Buy)

List generic PRD capabilities (Excel/CSV/PDF, dates/time zones, uploads, charts, rich text, i18n, validation, auth, payments, search, etc.) and settle coverage in order: (1) existing code, (2) installed dependency, (3) platform/framework, (4) new library. Hand-building needs a stated reason (`no fit`, `license`, `size`, `security`). Delegate multi-capability scans to one subagent. Verify candidates live against their registry (`npm view <pkg>`, PyPI, crates.io)—never from memory—checking exact name/source, license, last release, maintenance, advisories, server/client and bundle fit with § Stack, and AC coverage. Prefer the smallest fit; compare 2–3 options only when non-obvious. Raise a product question (adapt the AC or accept the heavier option) for the user only when no acceptable option meets an AC unchanged.

### 4. Draft Architecture and Deep Module Design

Read [output-template.md](output-template.md), then write `<projects>/PROJ-<X>-<theme>/3-4_plan/PROJ-<X>-architecture.md`.

Make every added or reshaped module **deep** (substantial behavior behind a small interface):
1. **Hide a design decision:** State what each `New`/`Extends` module encapsulates; merge shallow pass-throughs.
2. **Describe the interface first:** State operations, invariants, ordering, and error modes in 1–2 sentences; pull complexity downward instead of exposing flags or raw errors.
3. **Design it twice:** Compare two fundamentally different designs on depth, hidden information, and existing code changed; note the rejected option in one clause of the decision body. For a decoupled part (`strains`/`does not fit`), launch two independent subagents with the same PRDs, System Fit findings, and design-guidelines.md, each told to draft one design that differs fundamentally from the obvious one in its boundary or interface (they never see each other's draft). Each returns: boundary and repo, interface (operations, invariants, error modes), the decision it hides, existing code changed, and its main weakness. Choose or combine; for in-place parts, compare the two designs yourself.
4. **Run the red-flag check:** Audit against [design-guidelines.md](design-guidelines.md) before the structure gate; fix every hit or record why it stays.

**Output contract:** Follow [output-template.md](output-template.md) (template, section and Mermaid rules, the `PROJ-<X>-migration-design.md` DDL escape valve, render-context rules). Always write `Repositories Touched`, `Implementation on the Current System`, and `Quality Attributes`, and place everything an implementer must obey (hidden decisions, caller contract, reused parts not to duplicate, baseline overrides, `migration-design.md` pointer) in a `Decision N` or `Flow N` `**Summary:**` (the only line workers see).
