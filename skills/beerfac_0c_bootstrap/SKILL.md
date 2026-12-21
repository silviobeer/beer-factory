---
name: beerfac_bootstrap
description: "Scaffold a new repository from approved product vision. Verify build and tests and commit the stack and baseline."
---

# Bootstrap — Stack, Scaffold, Baseline for a New Repo

**Projects folder.** `<projects>` is the folder `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects` prints (`FACTORY_PROJECTS_DIR`; `specs/` in the current repo only when none is configured). Bootstrap writes no PROJ folder; it only reads the `planned` PROJs (`factory projects list`). Commit artifacts there (`git -C <projects> …`), apart from the code.

## Boundary and handoff

Finish checks, required cross-review and user review here. If blocked, name the issue and owner. Otherwise give a copyable prompt for a new user-started session with the next skill, exact PROJ identifier when applicable, workspace and input paths. Stop there. Never auto-start another producing skill, use `/compact` for handoff or create a session-context file.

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

After installation, use [Stack and baseline templates](references/scaffold.md) to record the agreed stack and resolved versions in `docs/ARCHITECTURE.md`.

### 4. Seed the baseline

Follow the same checklist for every curated file. Keep durable rules in `AGENTS.md` and `CLAUDE.md` pointer-only. Verify commands against the scaffold before sealing.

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
