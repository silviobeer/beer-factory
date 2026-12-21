# Stack and baseline templates

## Record the stack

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

## Seed the baseline

Only what is true today — the scaffold and the approved stack decisions. No
aspirations, no invented rules; P7 curation grows every file from here.

| File | Seed | Cap |
|---|---|---|
| `docs/PRODUCT.md` | exists from 0a — never rewritten here | ≤30 non-blank lines |
| `docs/ARCHITECTURE.md` | Stack table above | ≤200 lines |
| `docs/GUIDELINES.md` | target-state rules the user states now, grouped by topic, plus an empty `## Traps` (≤10 top-level entries later; trap test (include pitfalls that are likely, expensive or invisible to QA, with an alternative and reason)) | ≤120 lines |
| `docs/review-checklist.md` | `## Antipatterns` and `## Known Debt` headers, both may be empty | ≤80 lines |
| `docs/test-conventions.md` | the verified test runners, test file layout and naming, the commands | ≤60 lines |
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
