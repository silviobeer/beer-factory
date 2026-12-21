---
name: beerfac_update
description: "Preview and reinstall factory skills from a linked local checkout at a selected branch or tag."
---

# Update the factory installation

Use this skill to preview or update the global @AGENT@ skills from a linked factory checkout. Default to `main` unless the user names a branch or tag. The preview changes the checkout. It leaves installed skills, developer settings and project helpers untouched.

## 1. Identify the target

- Confirm the global destination and requested ref. This copy was rendered for `@SKILLS_HOME@`. A project copy can differ from the global target. Never update global skills for a project-only request.
- Check active projects with `bash @SKILLS_HOME@/beerfac_factory/scripts/factory projects list`. Finish incompatible active runs with the original installation first.
- Use a dedicated Bash session for all commands. Set `REF` to the requested name before running. Stop on errors. If the checkout link is missing, report its path and explain that the checkout's global installer creates it. Never guess a checkout or overwrite local changes.

```bash
set -euo pipefail
PROVIDER=@PROVIDER@
REF="${REF:-main}"
<!-- only:claude -->
HOME_KEY=CLAUDE_HOME
DEFAULT="$HOME/.claude/skills"
<!-- /only -->
<!-- only:codex -->
HOME_KEY=AGENTS_HOME
DEFAULT="$HOME/.agents/skills"
<!-- /only -->
<!-- only:antigravity -->
HOME_KEY=ANTIGRAVITY_HOME
DEFAULT="$HOME/.gemini/config/skills"
<!-- /only -->
DEST="${!HOME_KEY:-${DEFAULT%/skills}}/skills"
LINK="$(dirname "$DEST")/factory.env"
echo "Checking $LINK for $DEST"
TARGET="$(readlink "$LINK")"
CHECKOUT="$(dirname "$TARGET")"
[[ "$TARGET" = /*/.env && -e "$CHECKOUT/.git" ]]
git -C "$CHECKOUT" status --short --branch
[[ -z "$(git -C "$CHECKOUT" status --porcelain)" ]]
```

## 2. Select the revision

Fetch first. Use a branch from `origin` or a detached tag. Resolve ambiguous names with the user. Stop on an unknown ref, a diverged branch or unpublished local commits. Never reset or stash work automatically.

```bash
git -C "$CHECKOUT" fetch --quiet --tags origin
if git -C "$CHECKOUT" show-ref --verify --quiet "refs/remotes/origin/$REF"; then
  git -C "$CHECKOUT" switch "$REF"
  git -C "$CHECKOUT" pull --ff-only origin "$REF"
  [[ "$(git -C "$CHECKOUT" rev-parse HEAD)" = "$(git -C "$CHECKOUT" rev-parse "refs/remotes/origin/$REF")" ]]
else
  git -C "$CHECKOUT" switch --detach "refs/tags/$REF"
fi
REV="$(git -C "$CHECKOUT" rev-parse HEAD)"
git -C "$CHECKOUT" log -1 --format='Previewing %h %s (%cd)' --date=short
```

## 3. Preview replacements and removals

For a project-only request, skip to **Project installation** below. For a global update, build a temporary copy with the same installer and embedded paths as the target. This includes the bundled runner. Check retired names separately. Review all differences and preserve any local edits before proceeding.

```bash
INSTALL="$CHECKOUT/scripts/install-$PROVIDER.sh"
PREVIEW="$(mktemp -d)"
trap 'rm -rf "$PREVIEW"' EXIT
EMBED="$DEST"
if [[ "$DEST" = "$DEFAULT" ]]; then EMBED="~${DEFAULT#"$HOME"}"; fi
env "$HOME_KEY=$PREVIEW" FACTORY_SKILLS_HOME="$EMBED" bash "$INSTALL" --global
source "$CHECKOUT/scripts/requirements.sh"
compare_skills() {
  local dir name changed=0
  for dir in "$PREVIEW"/skills/beerfac_*; do
    name="${dir##*/}"
    if [[ ! -d "$DEST/$name" ]]; then
      echo "Add $name"
      changed=1
    else
      diff -rq "$dir" "$DEST/$name" || { [[ $? = 1 ]] || exit 2; changed=1; }
    fi
  done
  for name in $RETIRED_SKILLS; do
    if [[ -e "$DEST/$name" ]]; then echo "Retire $name"; changed=1; fi
  done
  return "$changed"
}
if compare_skills; then echo "Already current"; exit 0; fi
```

Stop for a preview-only request, unreadable files or unresolved local edits. The installer replaces shipped folders, removes retired folders and leaves unrelated skills alone.

## 4. Install and verify

For an authorized global update, verify that the preview still applies. If the revision or working tree changed, restart the preview.

```bash
[[ "$(git -C "$CHECKOUT" rev-parse HEAD)" = "$REV" ]]
[[ -z "$(git -C "$CHECKOUT" status --porcelain)" ]]
env -u FACTORY_SKILLS_HOME bash "$INSTALL" --global
compare_skills
bash "$DEST/beerfac_factory/scripts/factory" --list
```

Report the revision, destination, additions, replacements, removals and verification result. If installation or verification fails, report any partial changes and the failed command. Never claim success from installer output alone.

- **Project installation.** For an explicitly requested project, verify the linked checkout and revision and inspect the project's own skills and provider marker before replacing anything. Use `bash "$CHECKOUT/scripts/install-$PROVIDER.sh" --project "<project>"` and verify the dispatcher in that project's installed folder. Skip the global install for a project-only request.
<!-- only:claude -->
  Verify the project copy under `.claude/skills`.
<!-- /only -->
<!-- only:codex,antigravity -->
  Codex and Antigravity share the project's `.agents/skills` directory. Respect the installer's refusal to replace the other provider's copy.
<!-- /only -->
- **Repository helpers.** From each code repository, use the updated dispatcher with `sync --check` to report drift. Resolve local edits before a separately requested synchronization.
