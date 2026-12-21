#!/usr/bin/env bash
# render-skills.mjs: tokens, only-blocks (single and comma-list), provider-only files, --skills-home, and every error
# path (the real skills/ tree only hits them when it is broken), on a small fixture tree.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RENDER="$ROOT/scripts/render-skills.mjs"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-render-skills: $*" >&2; exit 1; }

SRC="$TMP/src"; mkdir -p "$SRC/demo/scripts"
cat >"$SRC/provider-only.txt" <<'EOF'
# comment
claude demo/claude-only.json
EOF
echo '{"k":1}' >"$SRC/demo/claude-only.json"
cat >"$SRC/demo/SKILL.md" <<'EOF'
---
name: demo
---
Run @SKILLS_HOME@/demo for @AGENT@ (@PROVIDER@).
<!-- only:claude -->
claude line
<!-- /only -->
<!-- only:codex -->
codex line
<!-- /only -->
<!-- only:codex,antigravity -->
codex or antigravity line
<!-- /only -->
<!-- only:claude,antigravity -->
claude or antigravity line
<!-- /only -->
shared line
EOF
printf '#!/usr/bin/env bash\necho @PROVIDER@\n' >"$SRC/demo/scripts/run.sh"; chmod +x "$SRC/demo/scripts/run.sh"
printf '\x89PNG\xff\xfe@PROVIDER@' >"$SRC/demo/logo.png"

render() { node "$RENDER" "$@"; }

# --- claude ---
render claude "$TMP/c" --src "$SRC"
md="$TMP/c/demo/SKILL.md"
grep -qxF 'Run ~/.claude/skills/demo for Claude (claude).' "$md" || fail "claude tokens: $(cat "$md")"
grep -qx 'claude line' "$md" || fail "claude block dropped"
! grep -q 'codex line' "$md" || fail "codex block kept for claude"
grep -qx 'claude or antigravity line' "$md" || fail "claude,antigravity block dropped for claude"
! grep -q 'codex or antigravity line' "$md" || fail "codex,antigravity block kept for claude"
! grep -q 'only:' "$md" || fail "only marker left in output"
grep -qx 'shared line' "$md" || fail "shared line lost"
[ -f "$TMP/c/demo/claude-only.json" ] || fail "claude-only file missing for claude"
grep -qx 'echo claude' "$TMP/c/demo/scripts/run.sh" || fail "tokens not replaced in a script"
[ -x "$TMP/c/demo/scripts/run.sh" ] || fail "executable bit lost"
cmp -s "$SRC/demo/logo.png" "$TMP/c/demo/logo.png" || fail "binary file changed"
[ ! -e "$TMP/c/provider-only.txt" ] || fail "manifest rendered"

# --- codex ---
render codex "$TMP/x" --src "$SRC"
md="$TMP/x/demo/SKILL.md"
grep -qxF 'Run ~/.agents/skills/demo for Codex (codex).' "$md" || fail "codex tokens: $(cat "$md")"
grep -qx 'codex line' "$md" && ! grep -q 'claude line' "$md" || fail "codex only-blocks wrong"
grep -qx 'codex or antigravity line' "$md" && ! grep -q 'claude or antigravity line' "$md" || fail "codex list blocks wrong"
[ ! -e "$TMP/x/demo/claude-only.json" ] || fail "claude-only file rendered for codex"

# --- antigravity: its own home and name; a comma list keeps the block for every provider listed ---
render antigravity "$TMP/a" --src "$SRC"
md="$TMP/a/demo/SKILL.md"
grep -qxF 'Run ~/.gemini/config/skills/demo for Antigravity (antigravity).' "$md" || fail "antigravity tokens: $(cat "$md")"
grep -qx 'codex or antigravity line' "$md" && grep -qx 'claude or antigravity line' "$md" || fail "antigravity list blocks dropped: $(cat "$md")"
! grep -qx 'claude line' "$md" && ! grep -qx 'codex line' "$md" || fail "single-provider blocks kept for antigravity"
! grep -q 'only:' "$md" || fail "only marker left in antigravity output"
[ ! -e "$TMP/a/demo/claude-only.json" ] || fail "claude-only file rendered for antigravity"

# --- --skills-home ---
cat >>"$SRC/demo/SKILL.md" <<'EOF'
F=@SKILLS_HOME@/beerfac_factory/scripts/factory
bash @SKILLS_HOME@/beerfac_factory/scripts/factory --list
EOF
custom="$TMP/Pat's skills "'$local'
mkdir -p "$custom/beerfac_factory/scripts"
echo 'echo "$1"' >"$custom/beerfac_factory/scripts/factory"
render codex "$TMP/spaces" --src "$SRC" --skills-home "$custom"
example="$TMP/spaces/demo/SKILL.md"
run="$(grep '^bash ' "$example" | bash -eu)"
[ "$run" = --list ] || fail "custom dispatcher path split in command"
assigned="$( { grep '^F=' "$example"; echo 'echo "$F"'; } | bash -eu)"
[ "$assigned" = "$custom/beerfac_factory/scripts/factory" ] || fail "custom dispatcher path split in assignment"
render codex "$TMP/default" --src "$SRC"
assigned="$( { grep '^F=' "$TMP/default/demo/SKILL.md"; echo 'echo "$F"'; } | HOME="$TMP" bash -eu)"
[ "$assigned" = "$TMP/.agents/skills/beerfac_factory/scripts/factory" ] || fail "default dispatcher path did not expand"
render codex "$TMP/h" --src "$SRC" --skills-home /work/proj/.agents/skills
grep -qxF 'Run /work/proj/.agents/skills/demo for Codex (codex).' "$TMP/h/demo/SKILL.md" || fail "--skills-home ignored"
render claude "$TMP/h2" --skills-home /a/b --src "$SRC" # option order is free
grep -qF 'Run /a/b/demo' "$TMP/h2/demo/SKILL.md" || fail "--skills-home before --src ignored"

# --- the destination is replaced, not merged ---
render claude "$TMP/r" --src "$SRC"
echo stale >"$TMP/r/demo/old-file.md"; mkdir -p "$TMP/r/gone-skill"; echo stale >"$TMP/r/gone-skill/SKILL.md"
render claude "$TMP/r" --src "$SRC"
[ ! -e "$TMP/r/demo/old-file.md" ] && [ ! -e "$TMP/r/gone-skill" ] || fail "stale files survived a re-render"
grep -qx 'shared line' "$TMP/r/demo/SKILL.md" || fail "re-render lost content"
[ -f "$TMP/r/.render-skills" ] || fail "marker missing"
mkdir "$TMP/empty"; render claude "$TMP/empty" --src "$SRC"; [ -f "$TMP/empty/demo/SKILL.md" ] || fail "an existing empty folder was refused"
# a folder somebody else owns is never cleared
mkdir -p "$TMP/mine"; echo precious >"$TMP/mine/notes.txt"
rc=0; err="$(node "$RENDER" claude "$TMP/mine" --src "$SRC" 2>&1)" || rc=$?
[ "$rc" != 0 ] && case "$err" in *"refusing to clear"*) true ;; *) false ;; esac || fail "foreign folder not refused: $err"
[ "$(cat "$TMP/mine/notes.txt")" = precious ] && [ ! -e "$TMP/mine/demo" ] || fail "foreign folder was touched"

# --- usage errors exit 2 ---
for bad in "" "bogus $TMP/o" "claude" "claude $TMP/o extra" "claude $TMP/o --skills-home"; do
  rc=0; # shellcheck disable=SC2086
  node "$RENDER" $bad >/dev/null 2>&1 || rc=$?
  [ "$rc" = 2 ] || fail "usage error '$bad' should exit 2, got $rc"
done

# --- content errors: each makes the render fail with a message naming the problem ---
expect_error() { # expect_error <label> <expected message part> <SKILL.md body>
  local label="$1" part="$2" bad="$TMP/bad-$1"
  rm -rf "$bad"; mkdir -p "$bad/demo"; : >"$bad/provider-only.txt"
  printf '%s\n' "$3" >"$bad/demo/SKILL.md"
  local rc=0 err
  err="$(node "$RENDER" claude "$TMP/bad-out-$label" --src "$bad" 2>&1)" || rc=$?
  [ "$rc" != 0 ] || fail "$label: render succeeded"
  case "$err" in *"$part"*) ;; *) fail "$label: expected '$part' in: $err" ;; esac
}
expect_error nested "nested only block" $'<!-- only:claude -->\n<!-- only:codex -->\nx\n<!-- /only -->\n<!-- /only -->'
expect_error unclosed "unclosed only block" $'<!-- only:claude -->\nx'
expect_error stray "stray /only" $'x\n<!-- /only -->'
expect_error provider 'unknown provider "gemini"' $'<!-- only:gemini -->\nx\n<!-- /only -->'
expect_error list-unknown 'unknown provider "gemini"' $'<!-- only:codex,gemini -->\nx\n<!-- /only -->'
expect_error list-space 'unknown provider " antigravity"' $'<!-- only:codex, antigravity -->\nx\n<!-- /only -->'
expect_error list-empty "empty provider in only:codex,,antigravity" $'<!-- only:codex,,antigravity -->\nx\n<!-- /only -->'
expect_error list-trailing "empty provider in only:codex," $'<!-- only:codex, -->\nx\n<!-- /only -->'
expect_error list-none "empty provider in only:" $'<!-- only: -->\nx\n<!-- /only -->'
expect_error list-dup "duplicate provider in only:codex,antigravity,codex" $'<!-- only:codex,antigravity,codex -->\nx\n<!-- /only -->'
expect_error token "unknown token @SKILL_HOME@" 'path @SKILL_HOME@/demo'

# --- manifest errors ---
bad="$TMP/bad-manifest"; mkdir -p "$bad/demo"; echo x >"$bad/demo/SKILL.md"
echo 'gemini demo/SKILL.md' >"$bad/provider-only.txt"
! node "$RENDER" claude "$TMP/o1" --src "$bad" >/dev/null 2>&1 || fail "bad provider in manifest accepted"
echo 'claude demo/missing.md' >"$bad/provider-only.txt"
! node "$RENDER" claude "$TMP/o2" --src "$bad" >/dev/null 2>&1 || fail "missing manifest file accepted"

# --- the real tree renders for every provider without error ---
for p in claude codex antigravity; do node "$RENDER" "$p" "$TMP/real-$p" || fail "real skills/ failed for $p"; done

echo "test-render-skills: ok"
