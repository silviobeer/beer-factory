#!/usr/bin/env bash
# check-rendered-skills.mjs: a clean tree passes; each rule fails on its own violation with a message
# naming it: frontmatter limits, other-provider leaks (with the exact-count allowlist), and second-level
# references. A too-large name+description total only warns.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/lib-portable.sh"
CHECK="$ROOT/scripts/check-rendered-skills.mjs"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-check-rendered-skills: $*" >&2; exit 1; }
export SKILLCHAIN_LEAK_ALLOWLIST="$TMP/allow.txt"; : >"$SKILLCHAIN_LEAK_ALLOWLIST"

mk() { # mk <root>: a clean rendered tree with one skill and one reference
  local r="$1" p
  for p in claude codex; do
    mkdir -p "$r/$p/skills/demo/references"
    printf -- '---\nname: demo\ndescription: "Does a demo thing."\n---\nSee `references/a.md`.\n' >"$r/$p/skills/demo/SKILL.md"
    echo 'reference a' >"$r/$p/skills/demo/references/a.md"
  done
}
expect() { # expect <label> <message part> <root>: the check fails and names the problem
  local rc=0 err
  err="$(node "$CHECK" "$3" 2>&1)" || rc=$?
  [ "$rc" = 1 ] || fail "$1: expected exit 1, got $rc: $err"
  case "$err" in *"$2"*) ;; *) fail "$1: expected '$2' in: $err" ;; esac
}
fresh() { rm -rf "$TMP/t"; mk "$TMP/t"; }

fresh; node "$CHECK" "$TMP/t" >/dev/null 2>&1 || fail "a clean tree must pass"
rc=0; node "$CHECK" >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "no argument should exit 64, got $rc"

# --- frontmatter ---
fresh; sed_i 's/^name: demo/name: Demo_Skill/' "$TMP/t/claude/skills/demo/SKILL.md"
expect name-chars "must be lowercase letters, digits, hyphens and underscores only" "$TMP/t"
fresh; sed_i 's/^name: demo/name: my-claude-helper/' "$TMP/t/codex/skills/demo/SKILL.md"
expect reserved "contains a reserved word" "$TMP/t"
fresh; sed_i "s/^name: demo/name: $(printf 'a%.0s' $(seq 65))/" "$TMP/t/claude/skills/demo/SKILL.md"
expect name-long "name longer than 64" "$TMP/t"
fresh; sed_i "s/^description:.*/description: \"$(printf 'x%.0s' $(seq 1025))\"/" "$TMP/t/claude/skills/demo/SKILL.md"
expect desc-long "description longer than 1024" "$TMP/t"
fresh; sed_i 's/^description:.*/description: "use <tags> here"/' "$TMP/t/codex/skills/demo/SKILL.md"
expect desc-angle 'contains "<" or ">"' "$TMP/t"
fresh; sed_i 's/^description:.*/description: ""/' "$TMP/t/claude/skills/demo/SKILL.md"
expect desc-empty "description empty" "$TMP/t"
fresh; printf 'no frontmatter\n' >"$TMP/t/claude/skills/demo/SKILL.md"
expect no-frontmatter "no frontmatter" "$TMP/t"
# a folded multi-line description counts as one string
fresh; printf -- '---\nname: demo\ndescription: >\n  first part\n  second part\n---\nSee `references/a.md`.\n' >"$TMP/t/claude/skills/demo/SKILL.md"
node "$CHECK" "$TMP/t" >/dev/null 2>&1 || fail "folded description rejected"

# --- other-provider leaks and the exact-count allowlist ---
fresh; echo 'run ~/.claude/skills/x' >>"$TMP/t/codex/skills/demo/references/a.md"
expect leak-codex "Claude-specific reference(s) in demo/references/a.md" "$TMP/t"
fresh; echo 'run ~/.agents/skills/x' >>"$TMP/t/claude/skills/demo/references/a.md"
expect leak-claude "Codex-specific reference(s) in demo/references/a.md" "$TMP/t"
fresh; echo 'run ~/.claude/skills/x' >>"$TMP/t/codex/skills/demo/references/a.md"
echo 'codex demo/references/a.md 1' >"$SKILLCHAIN_LEAK_ALLOWLIST"
node "$CHECK" "$TMP/t" >/dev/null 2>&1 || fail "an allowlisted leak must pass"
echo 'run ~/.claude/skills/y' >>"$TMP/t/codex/skills/demo/references/a.md"
expect leak-more "allowlist says 1" "$TMP/t"
fresh; echo 'codex demo/references/a.md 1' >"$SKILLCHAIN_LEAK_ALLOWLIST"
expect stale "allowlist says 1" "$TMP/t"
fresh; echo 'codex gone/SKILL.md 1' >"$SKILLCHAIN_LEAK_ALLOWLIST"
expect stale-file "stale entry" "$TMP/t"
echo 'gemini demo/SKILL.md 1' >"$SKILLCHAIN_LEAK_ALLOWLIST"
expect bad-allow "bad line" "$TMP/t"
: >"$SKILLCHAIN_LEAK_ALLOWLIST"
# a scripts/ file may name both providers (cross-review, preflight): only markdown is scanned
fresh; mkdir -p "$TMP/t/codex/skills/demo/scripts"; echo 'codex exec ~/.claude/x' >"$TMP/t/codex/skills/demo/scripts/run.sh"
node "$CHECK" "$TMP/t" >/dev/null 2>&1 || fail "scripts must not be scanned for leaks"

# --- references one level deep ---
fresh; echo 'also read `references/b.md`' >>"$TMP/t/claude/skills/demo/references/a.md"; echo b >"$TMP/t/claude/skills/demo/references/b.md"
expect deep "references/b.md is only reachable through references/a.md" "$TMP/t"
fresh; echo 'also read `references/b.md`' >>"$TMP/t/claude/skills/demo/references/a.md"; echo b >"$TMP/t/claude/skills/demo/references/b.md"
echo 'and `references/b.md`' >>"$TMP/t/claude/skills/demo/SKILL.md"
node "$CHECK" "$TMP/t" >/dev/null 2>&1 || fail "a file named in SKILL.md is level one even if another reference cites it too"
fresh; echo 'see `references/a.md` and `nowhere/else.md`' >>"$TMP/t/claude/skills/demo/references/a.md"
node "$CHECK" "$TMP/t" >/dev/null 2>&1 || fail "a citation of a file that is not shipped must be ignored"

# --- the size of name+description only warns ---
fresh; for i in 1 2 3 4 5 6 7 8 9; do
  mkdir -p "$TMP/t/codex/skills/s$i"
  printf -- '---\nname: s%s\ndescription: "%s"\n---\nx\n' "$i" "$(printf 'y%.0s' $(seq 1000))" >"$TMP/t/codex/skills/s$i/SKILL.md"
done
out="$(node "$CHECK" "$TMP/t" 2>&1)" || fail "an oversized total must not fail: $out"
case "$out" in *"warning"*"codex"*) ;; *) fail "no budget warning: $out" ;; esac

echo "test-check-rendered-skills: ok"
