---
name: beerfac_chain
description: "The chain command, one entry point for the factory helper scripts (state, findings, gates, renderers, worktree, sync, settings, reviews), and the developer's factory settings. Use when a skill or the user needs to run a chain verb, list the verbs, find which script a verb runs, or print the factory settings, the projects folder, the next free PROJ number or the list of PROJs with their status. Not a chain step: the other skills call it."
---

# Chain

`chain <verb> [<sub>] [args…]` finds the helper script behind a verb and runs it
unchanged: same arguments, working directory, output and exit code.

```bash
CHAIN=@SKILLS_HOME@/beerfac_chain/scripts/chain
bash "$CHAIN" --list              # every verb, its script and kind
bash "$CHAIN" --where state       # the script a verb runs
bash "$CHAIN" config [KEY]        # the factory .env settings in effect
bash "$CHAIN" config set KEY VALUE   # write one setting into the .env (unset KEY comments it out)
bash "$CHAIN" projects            # the projects folder every artifact goes to
bash "$CHAIN" projects pull       # fast-forward the repository that holds the projects folder
bash "$CHAIN" projects next       # the next free PROJ number, read from the PROJ folders
bash "$CHAIN" projects list       # every PROJ: project status, run, dependencies (--json, --check)
```

Inside a project that ran `chain sync`, use its own copy, `bash scripts/chain …`;
it runs the synced helpers next to it.

The settings live in the developer's factory checkout, in `.env` (template
`.env.example`), linked next to the installed skills by a global install;
`chain config` reads them.
