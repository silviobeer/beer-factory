---
name: beerfac_factory
description: "Find and run factory helpers, inspect settings, locate project artifacts and list project status."
---

# Factory

`factory <verb> [<sub>] [args…]` finds the helper script behind a verb and runs it
unchanged: same arguments, working directory, output and exit code.

## Inspect before changing anything

Use `--list` and `--where` to confirm the command and actual helper path. Use `beerfac_4-dev` for development. Stop on an ambiguous project or unexpected helper location.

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

## Run and verify

Use the requested verb and check its exit status and output. Report a failed prerequisite with the actual helper path. Keep state, findings and event writes in their respective commands. Change settings only for the requested workspace configuration.

Inside a project that ran `factory sync`, use its own copy, `bash scripts/factory …`;
it runs the synced helpers next to it.

The settings live in the developer's factory checkout, in `.env` (template
`.env.example`), linked next to the installed skills by a global install;
`factory config` reads them.
