# Inspect the workspace

## Step 1 — Detect (read-only)

Use the active file printed by `factory config`. An explicit `FACTORY_ENV` or a different provider's link may take precedence over the link beside the installed skills.

```bash
bash "$FACTORY" config
bash "$FACTORY" mode
```

If the file exists, set `FILE` to the exact path after `# file: `. Resolve the target before deciding which checkout or workspace to use.

```bash
TARGET="$FILE"
if [ -L "$FILE" ]; then
  TARGET="$(readlink "$FILE")"
  case "$TARGET" in /*) ;; *) TARGET="$(dirname "$FILE")/$TARGET" ;; esac
fi
CHECKOUT="$(cd "$(dirname "$TARGET")" && pwd)"
BASE="$(bash "$FACTORY" config FACTORY_WORKSPACE_DIR)"
BASE="${BASE:-$(dirname "$CHECKOUT")}"
```

Verify `CHECKOUT` is the intended factory checkout before running `bash "$CHECKOUT/scripts/check-setup.sh"`. For an intentionally separate settings file, confirm its owner and the actual factory checkout first. Relative workspace settings resolve against the parent of the directory holding the target settings file.

- **No factory checkout linked** (the skills came from a project install or a
  copy): stop. The developer clones the factory repository where the workspace
  will live (in multi-repo, its parent folder becomes the workspace) and runs
  `./install.sh` there once; it creates the `.env` and the link. Then
  run this skill again.
<!-- only:antigravity -->
  `./install.sh` adds the Antigravity skills (global
  `~/.gemini/config/skills`) when Antigravity is on the machine;
  `./scripts/install-antigravity.sh` installs them alone.
<!-- /only -->
- **`check-setup.sh` reports a problem** (a tool below its minimum, installed
  skills that differ from the checkout): report it with the command it names
  (`./install.sh`). Settings work without it, so continue unless a
  required tool is missing outright.
- **A setting comes from the shell** (`factory mode` says "set in the shell", or
  `factory config` differs from the `.env`): the shell wins over the file. Say
  where it is likely exported (shell profile, direnv) before changing the file.

Then survey the folder the session started in (`$PWD`) and, when it differs,
the **base** (`$BASE`): the workspace folder `FACTORY_WORKSPACE_DIR`, else
the folder holding the factory checkout:

```bash
git -C "$PWD" rev-parse --show-toplevel 2>/dev/null   # inside one repo?
for d in "$PWD"/*/ "$BASE"/*/; do [ -e "$d.git" ] && echo "$d"; done | sort -u
```

Classify every repository found, and show the result as a table before asking
anything:

| Role | How it is recognised |
|---|---|
| factory | `$CHECKOUT` |
| projects | the folder `factory projects` prints, when it exists; or a repo holding `PROJ-<X>-<theme>/` folders |
| system docs | the folder `factory config FACTORY_DOCS_DIR` prints; or a repo with `ARCHITECTURE.md` and no application code |
| code, baselined | has application code, a complete curated baseline and root agent instructions |
| code, no baseline | has application code and missing or incomplete baseline files, even if `docs/PRODUCT.md` exists |
| new code repo | a repository without application code |

Also note `WORKSPACE.md` in the base (a marked workspace) and the `origin` of
each repo (`git -C <repo> remote get-url origin`).
