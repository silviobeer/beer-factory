---
name: beerfac_update
description: "Preview and reinstall factory skills from a linked local checkout at a selected branch or tag."
---

# Update the Factory

Update the developer's factory checkout and reinstall the skills from it.
Use the requested branch or tag, defaulting to `main`. Check the status of active projects first. Finish incompatible active runs with the original install before upgrading.

## 1. Check the installation

This copy was rendered for @AGENT@, so it installs to `@SKILLS_HOME@`.

The checkout is found through the `factory.env` link that its installer put next
to the skills folder; it points at the checkout's `.env`, which stays untouched.
Only the installed skill folders are replaced.

## 2. Preview changes and install

Run in a dedicated shell. Review the diff before installation and preserve any local edits first. A failed checkout, fetch, render or fast-forward blocks installation.

```bash
set -e
PROVIDER=@PROVIDER@
REF="${REF:-main}"
<!-- only:claude,codex -->
DEST="${CLAUDE_HOME:-$HOME/.claude}/skills"; [ "$PROVIDER" = codex ] && DEST="${AGENTS_HOME:-$HOME/.agents}/skills"
<!-- /only -->
<!-- only:antigravity -->
DEST="${ANTIGRAVITY_HOME:-$HOME/.gemini/config}/skills"
<!-- /only -->
TARGET="$(readlink "$(dirname "$DEST")/factory.env" || true)"
CHECKOUT="$(dirname "${TARGET:-/nonexistent/.env}")"
[ -d "$CHECKOUT/.git" ] || { echo "update: no factory checkout linked from $(dirname "$DEST")/factory.env" >&2; exit 1; }
[ -z "$(git -C "$CHECKOUT" status --porcelain --untracked-files=no)" ] || { echo "update: $CHECKOUT has uncommitted changes" >&2; exit 1; }
git -C "$CHECKOUT" fetch --quiet --tags origin
git -C "$CHECKOUT" switch --quiet "$REF" 2>/dev/null || git -C "$CHECKOUT" switch --quiet --detach "$REF"
if git -C "$CHECKOUT" symbolic-ref -q HEAD >/dev/null; then git -C "$CHECKOUT" pull --quiet --ff-only; fi
git -C "$CHECKOUT" log -1 --format='Installing %h %s (%cd)' --date=short
# What will change (read-only); no output means already up to date
<!-- only:claude,codex -->
# a custom CLAUDE_HOME/AGENTS_HOME is named in the installed text, so render the comparison the same way
DEFAULT="$HOME/.${PROVIDER/codex/agents}/skills" # the provider's default skills folder
<!-- /only -->
<!-- only:antigravity -->
# a custom ANTIGRAVITY_HOME is named in the installed text, so render the comparison the same way
DEFAULT="$HOME/.gemini/config/skills" # the provider's default skills folder
<!-- /only -->
HOME_ARG=(); [ "$DEST" = "$DEFAULT" ] || HOME_ARG=(--skills-home "$DEST")
RENDERED="$(mktemp -d)"
node "$CHECKOUT/scripts/render-skills.mjs" "$PROVIDER" "$RENDERED" ${HOME_ARG[@]+"${HOME_ARG[@]}"}
for d in "$RENDERED"/*/; do diff -rq "$d" "$DEST/$(basename "$d")" || true; done
rm -rf "$RENDERED"
```

After reviewing the preview, install in the same shell.

```bash
bash "$CHECKOUT/scripts/install-$PROVIDER.sh"
```

The installer replaces every skill folder shipped by the repo, so local edits
inside those folders are overwritten. Skills not shipped by the repo are left
alone. This updates the global install; a project install is updated by running
`bash "$CHECKOUT/scripts/install-$PROVIDER.sh" --project <project>` afterwards.
<!-- only:codex,antigravity -->
Codex and Antigravity share `<project>/.agents/skills`, so a project holds the
copy of only one of them; the installer refuses to overwrite the other's copy.
<!-- /only -->

## 3. Verify and report

Report the installed commit and changed or retired skills. Project helper copies are separate. Preview their drift from each code repository with `bash @SKILLS_HOME@/beerfac_factory/scripts/factory sync --check`. Resolve local edits before running the installed synchronizer.

Stop and report the error, installing nothing, when:

- no checkout is linked: the skills were installed some other way. Ask the
  developer to clone this repository from GitHub where they
  keep it and run `./install.sh` there once (it creates the `.env`);
- the checkout has uncommitted changes to tracked files: the developer commits
  or stashes them first;
- the fetch, the switch to the ref, or the fast-forward pull fails (offline, no
  repository access, unknown ref, a local branch that diverged from `origin`).
