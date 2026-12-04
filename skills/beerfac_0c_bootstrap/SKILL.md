---
name: beerfac_bootstrap
description: "Turn an approved product vision into a running, empty new repository: decide the stack and record it once in docs/ARCHITECTURE.md § Stack, run the real scaffold command, verify build and tests green, and seed the curated baseline (root AGENTS.md, CLAUDE.md pointer, GUIDELINES, review-checklist, test-conventions, security-baseline). Use when: (1) docs/PRODUCT.md exists (beerfac_product-vision) and the repository has no application code yet, (2) an external handoff names a new code repository that must be created. Not for: a repo that already has code (use beerfac_intake), product scope (use beerfac_product-vision), PROJ-level tech design (use beerfac_architecture), per-PROJ P0 setup (run by Step 5)."
---

# Bootstrap — Stack, Scaffold, Baseline for a New Repo

**Projects folder.** `<projects>` is the folder that
`bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints: the developer's
`FACTORY_PROJECTS_DIR`, in whatever repo or folder the skill runs (`specs/` in the current repo only when no folder is configured). Bootstrap
runs before any PROJ is built and writes no PROJ folder; it only reads the
`planned` PROJs (`factory projects list`). Commit artifacts in that folder's own
repository (`git -C <projects> …`), apart from the code.

## Session Boundary

Through Step 4, each producing skill runs in its own user-started session.
Complete this skill's checks, automatic cross-review, reconciliation and required
user review here, then stop at the handoff. Do not invoke the next producing
skill, including a prerequisite or another PROJ, in this session. Internal
helpers and cross-review remain in this session. `/compact` is not a new session.
End with a copyable start prompt naming the next skill, workspace, PROJ (if any),
actual input artifact paths and any blockers. The next session reads those
artifacts rather than relying on chat history. Do not create a separate session-context file.
If blocked, name the owning skill and issue in the prompt; do not claim readiness.
If the track is complete, report completion without inventing a next step.


Between "we know what we are building" and "we can build it" sits one step:
somebody decides the technology and stands up the empty project. Without it
`beerfac_frontend-design` (1c) has no component directory and no route to
render the showcase into, the component registry generates from a
`src/components/**` that does not exist, and the stack ends up asserted in
half a dozen places instead of stated once.

It runs ONCE per new repository, after `beerfac_product-vision` (0a) and before
`beerfac_concept` (1). It is the greenfield counterpart of `beerfac_intake` (0b):

| Repository | Skill | Method |
|---|---|---|
| New, no application code | **this skill** | decide the stack → scaffold → seed the baseline |
| Existing codebase | `beerfac_intake` (0b) | scan → provenance-marked drafts → interview → seal |

Both end with the same curated baseline; a bootstrapped repo never runs
intake afterwards (only a later, explicit drift audit).

**The stack is recorded in exactly one place: `docs/ARCHITECTURE.md`,
section `## Stack`.** Every skill that needs a stack fact reads it there.
`beerfac_architecture` (3) inherits it and documents consequences — it never
re-opens the choice. No skill hardcodes a framework or a CSS library.

<HARD-GATE>
Never scaffold into a repository that already has application code. A repo
with code is `beerfac_intake`'s job — extraction, not creation. Check first:
manifest files (`package.json`, `pyproject.toml`, `go.mod`, `Cargo.toml`, …)
or source folders beyond docs and config mean code exists — stop and route
to `beerfac_intake`.
</HARD-GATE>

<HARD-GATE>
Never run a scaffold or install command the user has not seen and approved.
Print the exact command, wait for the go-ahead, then run it.
</HARD-GATE>

<HARD-GATE>
A scaffold that does not build is not a scaffold. `build` and `test` must
exit 0 before this skill seals. Do not hand off a broken baseline "for later".
</HARD-GATE>

**One code repo per run.** Run inside the checkout of the new repository;
`<repo>` is its folder name. Never initialize the top folder of a multi-repo
workspace (the one with `WORKSPACE.md`), the checkout of `<projects>`, of the
system docs or of the factory. `bash @SKILLS_HOME@/beerfac_factory/scripts/factory mode`
shows the mode and both folders.

## Input

- `docs/PRODUCT.md` from `beerfac_product-vision` (0a) and the `planned` PROJs
  (`bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects list`). Without them, ask
  for the one-sentence product description before deciding anything — the
  stack follows from what is being built — and recommend `beerfac_product-vision`.
- Any constraint the user already stated: a hosting requirement, a language
  the team knows, an existing account, a customer's platform.
- Multi-repo: the system docs (`factory config FACTORY_DOCS_DIR`) — the repo's
  intended role and the stack decisions other repos already made.
- Optional external-workspace route: a new repository named by
  `beerfac_handoff-refinement` uses the approved scope and shared decisions it
  pinned as product input. Read the
  [workspace contract](../beerfac_2e_handoff-refinement/references/workspace-contract.md).
  Write this repo's `docs/PRODUCT.md` (its responsibility, not the whole
  product) from that scope without repeating product discovery or presenting
  future features as implemented; resolve actual missing product decisions
  with their owner. Ordinary greenfield starts need no workspace manifest.

## Workflow

### 1. Decide the stack

Go layer by layer. For each: propose a default with **one line** of reasoning
from the product, and ask only where the product genuinely leaves it open.
Most layers answer themselves once the first two are set — do not turn this
into twelve questions.

| Layer | Decide | Notes |
|---|---|---|
| Language + runtime | | follows from the product and the team |
| Package manager | | one, project-wide |
| Framework | | web app, service, CLI, library — the product decides |
| Styling | only if there is a UI | |
| Component library | only if there is a UI | `beerfac_frontend-design` (1c) themes it later, it does not pick it |
| Database + auth | only if state is persisted | |
| Tests | unit runner + e2e runner | e2e only if there is a UI |
| Lint + format | | one tool, no debate |
| Hosting | | may stay "not decided yet" — record it as open |

Rules:

- **Boring wins.** The factory reviews, gates, and QAs everything downstream;
  a stack nobody on the project knows makes every one of those steps slower.
- **A layer that is not needed is not chosen.** No database for a static
  site, no state library before there is state. "Not used" is a valid row.
- **Do not invent version numbers.** Decide majors; the exact versions get
  read out of the lockfile in step 3, after the install.
- **Undecidable is a valid outcome** for hosting or a provider — record it in
  the table as `open — decide before PROJ-<N>` rather than guessing.
- Multi-repo: a choice that diverges from what the system docs record for
  sibling repos needs a one-line reason.

### 2. Scaffold

1. Print the exact command(s) — the scaffold, then the install. Wait for approval.
2. Run them.
3. Add whatever the scaffold left out but the factory needs: the test runner,
   lint/format config, and **one trivial passing test**. A `test` script with
   no test proves nothing and the wave gate will trust it.
4. Verify, and show the real output:

```bash
<pm> run build     # must exit 0
<pm> test          # must exit 0
```

If a UI framework was chosen, also start the dev server once and confirm the
default page renders. A scaffold nobody looked at is a guess.

### 3. Record the stack

Create `docs/ARCHITECTURE.md` with `## Stack` as its FIRST section. Read the
versions from the manifest/lockfile — never from memory:

```markdown
# Architecture

## Stack
| Layer | Choice | Version | Notes |
|---|---|---|---|
| Runtime | Node | 22 | |
| Package manager | pnpm | 9 | project-wide, no npm/yarn |
| Framework | Next.js | 15 | App Router |
| Styling | Tailwind | 4 | tokens in `src/app/globals.css` |
| Components | shadcn/ui | | themed by `beerfac_frontend-design` |
| Database | Supabase Postgres | | RLS on by default |
| Auth | Supabase Auth | | |
| Tests | Vitest · Playwright | | unit · e2e |
| Lint/format | Biome | | |
| Hosting | open | | decide before PROJ-2 |

Commands: `pnpm dev` · `pnpm build` · `pnpm test` · `pnpm lint`

## System shape
<!-- parts, boundaries and external integrations, and how they talk -->

## Data ownership
<!-- which part owns which entity -->

## Invariants
<!-- auth, security and consistency rules every change must keep -->
```

The file is injected into every context bundle and **capped at 200 lines**
(`factory check caps`). The Stack table is never duplicated elsewhere. The other
three sections describe the system as it is NOW — after bootstrap that is the
scaffold, so they stay short or empty; from then on only P7 curation edits
them, by rewriting the affected section, never with per-PROJ sections. PROJ
architectures (`beerfac_architecture`) reference them and never edit `docs/`.

### 4. Seed the baseline

Only what is true today — the scaffold and the decisions of step 1. No
aspirations, no invented rules; P7 curation grows every file from here.

| File | Seed | Cap |
|---|---|---|
| `docs/PRODUCT.md` | exists from 0a — never rewritten here (external route: written as in Input) | ≤30 non-blank lines |
| `docs/ARCHITECTURE.md` | step 3 | ≤200 lines |
| `docs/GUIDELINES.md` | target-state rules the user states now, grouped by topic, plus an empty `## Traps` (≤10 top-level entries later; [trap test](../../../CONCEPT.md#trap-test-and-rule-placement)) | ≤120 lines |
| `docs/review-checklist.md` | `## Antipatterns` and `## Known Debt` headers, both may be empty | ≤80 lines |
| `docs/test-conventions.md` | the runners set up in step 2, test file layout and naming, the commands | ≤60 lines |
| `docs/security-baseline.md` | auth model (or "no auth"), secrets in a gitignored `.env.local` and never printed, the input validation floor | ≤60 lines |
| `docs/DESIGN-SYSTEM.md` | UI only: one line pointing at `beerfac_frontend-design` (1c), which owns it | ≤80 lines |
| `docs/components.md` | UI only: `bash @SKILLS_HOME@/beerfac_factory/scripts/factory render registry` once the component directory exists | — |

**Root `AGENTS.md`** — durable agent rules, **≤40 non-blank lines**
(`factory check caps`):

```markdown
# <Product> — Agent Instructions

<One sentence: what this product is.> Full context: `docs/PRODUCT.md`.

## Stack
Authoritative in `docs/ARCHITECTURE.md` § Stack. Never assume a library
that is not listed there; never add one without an architecture decision.

## Commands
- `<pm> dev` · `<pm> build` · `<pm> test` · `<pm> lint`

## Execution isolation
- P0–P8 run in the registered persistent PROJ worktree, not the control checkout.
- Dependencies are worktree-local. `.env.local`, the development database, and
  hosted-auth limits are shared resources; never print secrets and serialize
  migrations or auth-consuming gates through the configured lock.

## Curated context
- `docs/PRODUCT.md` — what the product is, and is not
- `docs/ARCHITECTURE.md` — stack + load-bearing architecture
- `docs/GUIDELINES.md` — target-state rules + project-specific Traps
- `docs/review-checklist.md` — reviewer/QA checks and Known Debt
- `docs/test-conventions.md` · `docs/security-baseline.md`
- `docs/DESIGN-SYSTEM.md` + `docs/components.md` — UI rules + registry (UI only)

## Rules
- <rules the user states now, or nothing — P7 curation grows this file>
```

If the stack uses Supabase, add one line under Execution isolation:
`factory check preflight` and `factory gate wave` guard migration drift between
worktrees (`factory check migrations`); `beerfac_supabase-local-dev` covers the
manual check.

**Root `CLAUDE.md`** — a pointer, never a second rulebook:

```markdown
# Claude Instructions

Must read and follow [AGENTS.md](./AGENTS.md) before making changes.
All durable agent instructions are curated in AGENTS.md only.
```

Codex reads `AGENTS.md` natively, so there is no third file. Two rule files
that drift are worse than one.

**Multi-repo:** when `factory config FACTORY_DOCS_DIR` prints a folder, add this
repo's entry to the repository map of `<docs>/ARCHITECTURE.md` — role, what
it owns, its neighbours with contract and direction, a link to its
`docs/ARCHITECTURE.md` — the same entry shape `beerfac_intake` keeps. Other
repos' entries stay untouched.

### 5. Seal

1. `git init` if the workspace is not a repo yet.
2. `bash @SKILLS_HOME@/beerfac_factory/scripts/factory check caps --require-baseline` —
   must exit 0. Red → fix, re-run; never seal past a red check.
3. Commit: `chore: project bootstrap — <framework> + <database or "no backend">`
   (multi-repo: the repository map entry as its own commit in the system docs repo).

→ NEXT ACTION: `beerfac_concept` (1) on the first `planned` PROJ that
`factory projects list` shows without open dependencies. The repo now has a real
component directory, so `beerfac_frontend-design` (1c) writes into it instead of
into a standalone HTML file.

## Completion Checklist

- [ ] The repo had no application code before; nothing was overwritten
- [ ] Every scaffold/install command was shown and approved before it ran
- [ ] `build` and `test` exit 0, output shown, not claimed
- [ ] At least one real test exists (an empty test script is a false gate)
- [ ] `docs/ARCHITECTURE.md` § Stack written with versions read from the lockfile
- [ ] Baseline seeded; `factory check caps --require-baseline` green; `CLAUDE.md` is a pointer only
- [ ] One bootstrap commit

## Failure Behavior

- The repo already has code → stop; route to `beerfac_intake` (0b).
- The scaffold command fails → stop and report it. Do NOT hand-assemble the
  project file by file; a scaffold you built yourself is a stack nobody else
  can regenerate.
- `build` or `test` red after the scaffold → fix it here. This is the
  cheapest moment in the project's life to fix a broken toolchain, and every
  later gate assumes it is green.
- The user cannot decide a layer → record it as `open — decide before
  PROJ-<N>` in the Stack table and continue. An open row is honest; a guessed
  row gets treated as a decision by every skill downstream.

## Rules

- **One stack, one place** — `docs/ARCHITECTURE.md` § Stack. Anything that
  needs a stack fact reads it there; nothing restates it.
- **No product decisions** — scope belongs to `beerfac_product-vision` (0a),
  features to `beerfac_concept` (1).
- **No feature code** — this skill produces an empty, running project. Not a
  single screen, not a single route beyond what the scaffold generates.
- **English** — all documentation in English.
