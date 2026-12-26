---
name: beerfac_factory
description: "Find and run factory helpers, inspect settings, locate project artifacts and list project status."
---

# Find and run a factory command

Use this dispatcher when a user or another skill needs a helper, a setting or a project path. Run from the intended workspace. For advice about the next step use `beerfac_guide`. For development use `beerfac_4-dev`.

## 1. Locate the helper

```bash
FACTORY=@SKILLS_HOME@/beerfac_factory/scripts/factory
bash "$FACTORY" --list
bash "$FACTORY" --where state
bash "$FACTORY" --where check prds
```

In a repository that ran `factory sync`, set `FACTORY=scripts/factory` instead. Below, `factory` means `bash "$FACTORY"`. Use `--list` to find the verb and optional subcommand. Use `--where` with both when applicable to verify the helper without running it. If the path is unexpected, check `FACTORY_SCRIPTS_DIR` for an override and resolve the mismatch before proceeding.

## 2. Confirm the workspace and project

**Projects folder.** `factory projects` prints `<projects>` (`FACTORY_PROJECTS_DIR`, otherwise `specs/` in the current repository). Keep project artifacts under `<projects>/PROJ-<X>-<theme>/`.

| Read-only command | What to check |
|---|---|
| `factory mode` | Single repository or multi-repository workspace |
| `factory config` or `factory config KEY` | Active settings file and effective values, or one value |
| `factory projects list` | Project numbers, themes, lifecycle, run and unmet dependencies. Add `--json` for structured output. |
| `factory projects list --check` | Duplicate numbers or missing or unreadable state. Resolve errors before allocation. |
| `factory projects next` | Next available number below 900. This reserves nothing. |

Match the exact number and theme before acting on an existing project. If ambiguous, show the matches and ask which one to use.

## 3. Run only the requested operation

- **Settings.** A global install links the developer's checkout `.env` next to the installed skills. Confirm the file before using `factory config set KEY VALUE` or `factory config unset KEY`. Recheck the effective value.
- **Allocation.** When preparing to allocate, `factory projects pull` fast-forwards the configured projects checkout when possible. Report a failed pull before continuing locally. The producing skill takes the number from `factory projects next`, creates the empty `<projects>/PROJ-<X>-<theme>/` folder and immediately runs `factory state init <X> <theme> planned|concept`, choosing one lifecycle.
- **Records.** Use `factory state`, `factory findings` and `factory log` for their respective writes. Event logs are telemetry only.

The dispatcher preserves the working directory, output and helper exit status. Verify the result against the requested operation. On failure report the command, resolved helper path, exit status and blocker. Redact sensitive values.
