---
name: beerfac_factory
description: "The factory command, one entry point for the factory helper scripts (state, findings, event log, gates, renderers, worktree, sync, settings, reviews), and the developer's factory settings. Use when a skill or the user needs to run a factory verb, list the verbs, find which script a verb runs, or print the factory settings, the projects folder, the next free PROJ number or the list of PROJs with their status. Not a pipeline step: the other skills call it."
---

# Factory

`factory <verb> [<sub>] [args…]` finds the helper script behind a verb and runs it
unchanged: same arguments, working directory, output and exit code.

```bash
FACTORY=@SKILLS_HOME@/beerfac_factory/scripts/factory
bash "$FACTORY" --list              # every verb, its script and kind
bash "$FACTORY" --where state       # the script a verb runs
bash "$FACTORY" config [KEY]        # the factory .env settings in effect
bash "$FACTORY" config set KEY VALUE   # write one setting into the .env (unset KEY comments it out)
bash "$FACTORY" projects            # the projects folder every artifact goes to
bash "$FACTORY" projects pull       # fast-forward the repository that holds the projects folder
bash "$FACTORY" projects next       # the next free PROJ number, read from the PROJ folders
bash "$FACTORY" projects list       # every PROJ: project status, run, dependencies (--json, --check)
```

Inside a project that ran `factory sync`, use its own copy, `bash scripts/factory …`;
it runs the synced helpers next to it.

The settings live in the developer's factory checkout, in `.env` (template
`.env.example`), linked next to the installed skills by a global install;
`factory config` reads them.
