#!/usr/bin/env bash
# check-factory-refs.mjs must accept factory-only prose and reject script names, dead paths and unknown verbs.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-factory-refs: $*" >&2; exit 1; }

mkdir -p "$TMP/skills/beerfac_factory/scripts" "$TMP/skills/beerfac_5_implementing/scripts" "$TMP/skills/beerfac_6_qa/scripts" "$TMP/docs"
cp "$ROOT/skills/beerfac_factory/scripts/factory" "$TMP/skills/beerfac_factory/scripts/factory"
touch "$TMP/skills/beerfac_5_implementing/scripts/state.sh" "$TMP/skills/beerfac_6_qa/scripts/findings.mjs" "$TMP/README.md"
DOC="$TMP/skills/beerfac_5_implementing/SKILL.md"

check() { node "$ROOT/scripts/check-factory-refs.mjs" "$TMP" >"$TMP/out" 2>&1; }
accepts() { printf '%s\n' "$2" >"$DOC"; check || { cat "$TMP/out" >&2; fail "rejected valid prose: $1"; }; }
rejects() { printf '%s\n' "$3" >"$DOC"; if check; then fail "accepted: $1"; fi; grep -qF -- "$2" "$TMP/out" || { cat "$TMP/out" >&2; fail "wrong reason for: $1 (wanted '$2')"; }; }

accepts "factory verbs"            'Run `bash scripts/factory state get 1 x .phase`, then `factory gate wave 2 1 x` and `factory findings add 1 x`.'
accepts "script names in a table" '| `beerfac_5_implementing/scripts/state.sh`, `findings.mjs` | `scripts/` |'
accepts "retired backup path"    'Review `scripts/plan.mjs.pre-split` before removing the backup.'
accepts "new document gates"     'Run `factory check prds input`, then `factory check architecture arch input`.'
accepts "plain prose"            'Nothing here calls a helper.'
rejects "script name in prose"   "names script 'state.sh'"          'Run `bash scripts/state.sh get 1 x`.'
rejects "bare script name"       "names script 'findings.mjs'"          'Findings go through `findings.mjs`.'
rejects "removed skill copy"     "beerfac_6_qa/scripts/gone.sh does not exist" 'See `beerfac_6_qa/scripts/gone.sh`.'
rejects "unknown project script" "scripts/gone.sh does not exist"    'Run `bash scripts/gone.sh`.'
rejects "unknown verb"           "'factory bogus' is not a factory verb"  'Run `factory bogus x`.'
rejects "unknown sub"            "'factory check nope' is not in the dispatcher table" 'Run `factory check nope`.'
rejects "unknown sub in a table row" "'factory check nonexistent' is not in the dispatcher table" '| Gate | `factory check nonexistent` |'
rejects "bare command in a fence" "'factory check nonexistent' is not in the dispatcher table" '```bash
factory check nonexistent
```'
rejects "FACTORY variable in a fence" "'factory check nonexistent' is not in the dispatcher table" '```bash
bash "$FACTORY" check nonexistent
```'
accepts "valid fenced commands" '```bash
factory check plan x
bash "$FACTORY" state get 1 x .phase
```'
rejects "verb without its required sub" "'factory check' needs a sub" 'Run `factory check` first.'
rejects "table names a missing script" "table names gone.sh, which does not exist" '| `gone.sh` | `scripts/` |'

# the how-it-works page must cover every verb of the table
printf 'Nothing here.\n' >"$DOC"
printf 'Only `factory state` is described.\n' >"$TMP/docs/how-it-works.md"
if check; then fail "accepted a how-it-works page that misses verbs"; fi
grep -qF "does not mention 'factory worktree'" "$TMP/out" || { cat "$TMP/out" >&2; fail "page coverage reported the wrong verbs"; }
bash "$TMP/skills/beerfac_factory/scripts/factory" --list | awk -F'|' '{ printf "`factory %s%s%s`\n", $1, ($2 == "" ? "" : " "), $2 }' >"$TMP/docs/how-it-works.md"
check || { cat "$TMP/out" >&2; fail "rejected a page that mentions every verb"; }
echo "test-factory-refs: ok"
